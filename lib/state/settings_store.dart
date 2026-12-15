/// The settings file: JSON in the app's documents folder.
///
/// The controller (lib/state/settings_state.dart) writes it on every change
/// and reads it at start, so nothing resets on a restart. It is deliberately
/// its own small file: the format is stable across app versions (unknown
/// keys are ignored, missing keys keep their defaults), and tests can point
/// it at a temp directory.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// A JSON object store for the app's own preferences.
///
/// Writes are fire-and-forget with a guard against re-entry (a change that
/// arrives while the previous write is still in flight queues one more
/// write, never more).
class SettingsStore {
  SettingsStore({File? file}) : _fileOverride = file;

  final File? _fileOverride;
  File? _file;
  bool _writing = false;
  bool _dirty = false;

  Future<File> _resolve() async {
    if (_fileOverride != null) return _fileOverride!;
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

  /// Writes [json], replacing the file. Coalesced: one in-flight write, one
  /// queued behind it, nothing more.
  Future<void> write(Map<String, Object?> json) async {
    _pending = json;
    _dirty = true;
    if (_writing) return;
    await _flush();
  }

  Map<String, Object?>? _pending;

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
    }
  }
}
