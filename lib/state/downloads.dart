/// Pinned downloads and the disk-backed stream cache
/// (FEATURES.md, "Stream cache" and "Downloads").
///
/// The Rust core owns the accounting (cache.rs LRU with pinning); this module
/// owns the bytes: a resolved stream is fetched to the app's files, the
/// inserted key reports what eviction deleted, and playback prefers the file
/// on disk over the network. A pinned entry is a download — never evicted.
library;

import 'dart:io' as io;

import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../net/provider_client.dart';

class DownloadManager {
  DownloadManager._();

  static final DownloadManager instance = DownloadManager._();

  /// Set once from `main()` (path_provider's documents folder).
  String? baseDir;

  io.Directory? _dir;
  final Map<String, String> _byTrack = {};

  io.Directory get dir {
    if (_dir != null) return _dir!;
    final base = baseDir ?? io.Directory.systemTemp.path;
    final d = io.Directory('$base/sora-downloads');
    if (!d.existsSync()) d.createSync(recursive: true);
    for (final entity in d.listSync()) {
      final name = entity.path.split(io.Platform.pathSeparator).last;
      final dot = name.indexOf('.');
      if (dot > 0) _byTrack[name.substring(0, dot)] = entity.path;
    }
    _dir = d;
    return d;
  }

  /// The cached file for a track, when there is one.
  String? pathFor(Track track) => _byTrack[_key(track.id)];

  /// The extension the format's mime implies.
  String _extension(AudioFormat? format) {
    final mime = format?.mime ?? '';
    if (mime.contains('webm')) return '.opus';
    if (mime.contains('mp4')) return '.m4a';
    if (mime.contains('mpeg')) return '.mp3';
    return '.bin';
  }

  /// Fetch a track's stream to disk and insert its bytes as a pinned
  /// (download) or unpinned (cache) entry. Returns the file path, or null
  /// when the stream cannot be resolved or the fetch fails.
  Future<String?> download(
    Track track, {
    required ProviderClient client,
    bool pinned = true,
  }) async {
    final key = _key(track.id);
    if (pathFor(track) != null) return _byTrack[key];
    final format = await client.resolve(track);
    final url = format?.url;
    if (url == null) return null;

    final file = io.File('${dir.path}/$key${_extension(format)}');
    var bytes = 0;
    try {
      final request = await io.HttpClient().getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final sink = file.openWrite();
      await for (final chunk in response) {
        sink.add(chunk);
        bytes += chunk.length;
      }
      await sink.flush();
      await sink.close();
      if (bytes == 0) {
        try {
          file.deleteSync();
        } on io.FileSystemException {
          // nothing was written
        }
        return null;
      }
    } on Object {
      try {
        file.deleteSync();
      } on io.FileSystemException {
        // leave whatever is there; it will not be registered
      }
      return null;
    }

    _byTrack[key] = file.path;
    final evicted =
        await SoraCore.instance.cacheInsert('dl:$key', bytes, pinned: pinned);
    await _deleteFiles(evicted);
    return file.path;
  }

  /// The clear-cache action: the core hands back unpinned keys to drop.
  Future<void> clearUnpinned() async {
    final evicted = await SoraCore.instance.cacheClearUnpinned();
    await _deleteFiles(evicted);
  }

  Future<void> _deleteFiles(List<String> keys) async {
    for (final key in keys) {
      final file = io.File('${dir.path}/${key.replaceFirst('dl:', '')}');
      _byTrack.removeWhere((_, path) => path == file.path);
      try {
        if (await file.exists()) await file.delete();
      } on io.FileSystemException {
        // already gone
      }
    }
  }

  /// Delete one track's download outright.
  Future<void> remove(Track track) async {
    final path = pathFor(track);
    if (path == null) return;
    final file = io.File(path);
    try {
      if (await file.exists()) await file.delete();
    } on io.FileSystemException {
      // already gone
    }
    _byTrack.remove(_key(track.id));
  }

  /// Every downloaded track's cache key, for the library's cached view.
  List<String> get trackIds => _byTrack.keys.toList(growable: false);

  String _key(String trackId) {
    var h = 0;
    for (final code in trackId.codeUnits) {
      h = (h * 31 + code) & 0x7fffffff;
    }
    return h.toRadixString(16);
  }
}
