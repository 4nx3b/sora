/// Stores the app's own files (FEATURES.md, "Queue persistence", local
/// playlists, profiles, the debug log): JSON under one folder, written on
/// change, read back at start.
///
/// One class for all of them, because they share the shape — a folder
/// (set from `main()` with path_provider), a file name, and a JSON blob —
/// and nothing here needs more than that.
library;

import 'dart:convert';
import 'dart:io' as io;

class JsonFileStore {
  JsonFileStore(this.fileName);

  final String fileName;

  io.Directory? _base;
  set base(io.Directory value) => _base = value;

  io.Directory get base => _base ??= () {
        final fallback = io.Directory(
            '${io.Directory.systemTemp.path}/sora-files');
        if (!fallback.existsSync()) fallback.createSync(recursive: true);
        return fallback;
      }();

  io.File get _file => io.File('${base.path}/$fileName.json');

  /// The file's raw bytes, for backup and restore.
  Future<List<int>?> raw() async {
    try {
      if (!await _file.exists()) return null;
      return await _file.readAsBytes();
    } on Object {
      return null;
    }
  }

  Future<bool> writeRaw(List<int> bytes) async {
    try {
      if (!await base.exists()) base.createSync(recursive: true);
      await _file.writeAsBytes(bytes, flush: true);
      return true;
    } on Object {
      return false;
    }
  }

  /// Read the stored value, or null when there is no file or it is malformed.
  Future<Map<String, Object?>?> read() async {
    try {
      if (!await _file.exists()) return null;
      final text = await _file.readAsString();
      final value = jsonDecode(text);
      if (value is Map<String, Object?>) return value;
      return null;
    } on Object {
      return null;
    }
  }

  Future<List<Object?>?> readList() async {
    try {
      if (!await _file.exists()) return null;
      final text = await _file.readAsString();
      final value = jsonDecode(text);
      if (value is List<Object?>) return value;
      return null;
    } on Object {
      return null;
    }
  }

  Future<void> writeMap(Map<String, Object?> value) async {
    await _write(jsonEncode(value));
  }

  Future<void> writeList(List<Object?> value) async {
    await _write(jsonEncode(value));
  }

  Future<void> _write(String text) async {
    try {
      if (!await base.exists()) base.createSync(recursive: true);
      await _file.writeAsString(text, flush: true);
    } on io.FileSystemException {
      // The store is best-effort: a failed write loses one change, not the app.
    }
  }
}

/// The stores, one per file.
class AppStores {
  AppStores._();

  /// The queue, position, history, searches and tuning (Rust's own JSON).
  static final session = JsonFileStore('session');

  /// The local playlists.
  static final playlists = JsonFileStore('playlists');

  /// The user's profiles with their passcodes.
  static final profiles = JsonFileStore('profiles');

  /// The debug log's persisted tail.
  static final logs = JsonFileStore('logs');

  /// The imported local library (scanned and picked files).
  static final library = JsonFileStore('library');

  /// The home layout and onboarding state.
  static final layout = JsonFileStore('layout');

  /// Set once from `main()`.
  static io.Directory? base;

  static void init(io.Directory directory) {
    base = directory;
    for (final store in [session, playlists, profiles, logs, library, layout]) {
      store.base = directory;
    }
  }

  static final List<JsonFileStore> all = [
    session,
    playlists,
    profiles,
    logs,
    library,
    layout,
  ];
}
