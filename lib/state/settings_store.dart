/// The settings file: JSON in the app's documents folder.
///
/// The controller (lib/state/settings_state.dart) writes it on every change
/// and reads it at start, so nothing resets on a restart. It is deliberately
/// its own small file: the format is stable across app versions (unknown
/// keys are ignored, missing keys keep their defaults), and tests can point
/// it at a temp directory.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// A JSON object store for the app's own preferences.
///
/// Writes coalesce: while one write is in flight, later writes only mark the
/// newer state and wait; every caller's future — including those whose data
/// was folded into an earlier write — completes when the file on disk holds
/// that caller's state or newer. A failed write is swallowed (the settings
/// are still in memory; the next change tries again) but still completes the
/// waiters, so nothing waits forever on a lost file.
class SettingsStore {
  SettingsStore({File? file}) : _fileOverride = file;

  final File? _fileOverride;
  File? _file;
  bool _writing = false;
  bool _dirty = false;
  Map<String, Object?>? _pending;
  final List<Completer<void>> _waiters = [];

  Future<File> _resolve() async {
    if (_fileOverride != null) return _fileOverride;
    if (_file != null) return _file!;
    final docs = await getApplicationDocumentsDirectory();
    _file = File('${docs.path}/settings.json');
    return _file!;
  }

  /// Reads the whole object; an empty map when the file is missing or bad
  /// (a corrupt file must not take the app down with it).
  Future<Map<String, Object?>> read() async {
    try {
      final file = await _resolve();
      if (!await file.exists()) return {};
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, Object?> ? decoded : {};
    } on Object {
      return {};
    }
  }

  /// Writes [json], replacing the file. Coalesced: one in-flight write,
  /// newer states folded into it; the returned future completes when the
  /// file holds [json] or something newer.
  Future<void> write(Map<String, Object?> json) {
    _pending = json;
    _dirty = true;
    final waiter = Completer<void>();
    _waiters.add(waiter);
    if (!_writing) {
      _flush();
    }
    return waiter.future;
  }

  Future<void> _flush() async {
    _writing = true;
    try {
      while (_dirty) {
        final json = _pending!;
        _pending = null;
        _dirty = false;
        final file = await _resolve();
        await file.writeAsString(jsonEncode(json));
      }
    } on Object {
      // The settings are still in memory; the next change tries again.
      debugPrint('settings write failed; will retry on the next change');
    } finally {
      _writing = false;
      for (final waiter in _waiters) {
        if (!waiter.isCompleted) waiter.complete();
      }
      _waiters.clear();
    }
  }
}
