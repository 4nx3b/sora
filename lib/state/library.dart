/// Local playlists (FEATURES.md, "Playlists: local, online, auto, top, cached")
/// and the local library's imported files ("Local files / music folders").
///
/// Playlists persist as JSON in the app's folder: `{"playlists": [{"id", "name",
/// "tracks": [Track…]}]}`. The auto and cached views are computed, not stored:
/// the top tracks come from the core's history, the cached ones from the
/// download manager.
library;

import 'dart:io' as io;

import '../bridge/models.dart';
import 'stores.dart';

class Playlist {
  const Playlist({required this.id, required this.name, required this.tracks});

  final String id;
  final String name;
  final List<Track> tracks;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'tracks': [for (final t in tracks) _trackJson(t)],
      };
}

Map<String, Object?> _trackJson(Track t) => {
      'id': t.id,
      'title': t.title,
      'artist': t.artist,
      'album': t.album,
      'duration_ms': t.durationMs,
      'artwork_url': t.artworkUrl,
      'provider': t.provider,
      'explicit': t.explicit,
      'local_path': t.localPath,
    };

Track _trackFromJson(Map<String, Object?> m) => Track(
      id: m['id'] as String? ?? '',
      title: m['title'] as String? ?? '',
      artist: m['artist'] as String? ?? '',
      album: m['album'] as String?,
      durationMs: (m['duration_ms'] as num?)?.toInt() ?? 0,
      artworkUrl: m['artwork_url'] as String?,
      provider: m['provider'] as String? ?? 'local',
      explicit: m['explicit'] as bool? ?? false,
      localPath: m['local_path'] as String?,
    );

/// The local playlists, persisted and restored.
class PlaylistStore {
  PlaylistStore._();
  static final PlaylistStore instance = PlaylistStore._();

  final _controllers = <void Function()>[];
  List<Playlist> _playlists = const [];

  List<Playlist> get playlists => _playlists;
  bool get isLoaded => _loaded;
  bool _loaded = false;

  void addListener(void Function() l) => _controllers.add(l);
  void _notify() {
    for (final l in _controllers) {
      l();
    }
  }

  Future<void> restore() async {
    if (_loaded) return;
    _loaded = true;
    final stored = await AppStores.playlists.readList();
    if (stored != null) {
      _playlists = [
        for (final entry in stored)
          if (entry is Map<String, Object?>)
            Playlist(
              id: entry['id'] as String? ?? '',
              name: entry['name'] as String? ?? 'Playlist',
              tracks: [
                for (final t in (entry['tracks'] as List<Object?>? ?? const []))
                  if (t is Map<String, Object?>) _trackFromJson(t),
              ],
            ),
      ];
    }
    _notify();
  }

  Future<void> _save() async => AppStores.playlists.writeList([
        for (final p in _playlists) p.toJson(),
      ]);

  Future<Playlist> create(String name) async {
    final playlist = Playlist(
      id: 'local-${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim().isEmpty ? 'Playlist' : name.trim(),
      tracks: const [],
    );
    _playlists = [..._playlists, playlist];
    await _save();
    _notify();
    return playlist;
  }

  Future<void> rename(Playlist playlist, String name) async {
    _playlists = [
      for (final p in _playlists)
        p.id == playlist.id ? Playlist(id: p.id, name: name.trim(), tracks: p.tracks) : p,
    ];
    await _save();
    _notify();
  }

  Future<void> remove(Playlist playlist) async {
    _playlists = _playlists.where((p) => p.id != playlist.id).toList();
    await _save();
    _notify();
  }

  Future<void> addTrack(Playlist playlist, Track track) async {
    if (playlist.tracks.any((t) => t.id == track.id)) return;
    _playlists = [
      for (final p in _playlists)
        p.id == playlist.id
            ? Playlist(id: p.id, name: p.name, tracks: [...p.tracks, track])
            : p,
    ];
    await _save();
    _notify();
  }

  Future<void> removeTrack(Playlist playlist, int index) async {
    _playlists = [
      for (final p in _playlists)
        p.id == playlist.id
            ? Playlist(
                id: p.id,
                name: p.name,
                tracks: [
                  ...p.tracks.take(index),
                  ...p.tracks.skip(index + 1),
                ],
              )
            : p,
    ];
    await _save();
    _notify();
  }

  Future<void> reorder(Playlist playlist, int from, int to) async {
    final target = from < to ? to - 1 : to;
    final tracks = [...playlist.tracks];
    final moved = tracks.removeAt(from);
    tracks.insert(target.clamp(0, tracks.length), moved);
    _playlists = [
      for (final p in _playlists)
        p.id == playlist.id ? Playlist(id: p.id, name: p.name, tracks: tracks) : p,
    ];
    await _save();
    _notify();
  }
}

/// Imported local files: picked with the file picker (Android's SAF has no
/// directory enumeration) or scanned from a real directory on desktop
/// (dart:io). Persisted as the same track JSON.
class LocalLibrary {
  LocalLibrary._();
  static final LocalLibrary instance = LocalLibrary._();

  final _controllers = <void Function()>[];
  List<Track> _tracks = const [];
  bool _loaded = false;

  List<Track> get tracks => _tracks;
  bool get isLoaded => _loaded;

  void addListener(void Function() l) => _controllers.add(l);
  void _notify() {
    for (final l in _controllers) {
      l();
    }
  }

  Future<void> restore() async {
    if (_loaded) return;
    _loaded = true;
    final stored = await AppStores.library.readList();
    if (stored != null) {
      _tracks = [
        for (final t in stored)
          if (t is Map<String, Object?>) _trackFromJson(t),
      ];
    }
    _notify();
  }

  static const _audioExtensions = {
    '.mp3', '.m4a', '.aac', '.flac', '.ogg', '.opus', '.wav', '.webm', '.aiff',
  };

  /// The files the picker handed over, as tracks.
  Future<List<Track>> importFiles(List<String> paths) async {
    final added = <Track>[];
    for (final path in paths) {
      final track = _trackFor(path);
      if (track != null && !_tracks.any((t) => t.localPath == path)) {
        added.add(track);
      }
    }
    if (added.isNotEmpty) {
      _tracks = [..._tracks, ...added];
      await _save();
      _notify();
    }
    return added;
  }

  /// A real directory scanned recursively — the desktop path, where the
  /// file system is visible to Dart.
  Future<int> scanDirectory(String path) async {
    final added = <Track>[];
    final directory = io.Directory(path);
    if (!directory.existsSync()) return 0;
    final stack = <io.Directory>[directory];
    while (stack.isNotEmpty) {
      final dir = stack.removeLast();
      try {
        for (final entity in dir.listSync(followLinks: false)) {
          if (entity is io.Directory) {
            stack.add(entity);
          } else if (entity is io.File) {
            final name = entity.path.split(io.Platform.pathSeparator).last;
            final dot = name.lastIndexOf('.');
            if (dot > 0 && _audioExtensions.contains(name.substring(dot).toLowerCase())) {
              final track = _trackFor(entity.path);
              if (track != null && !_tracks.any((t) => t.localPath == entity.path)) {
                added.add(track);
              }
            }
          }
        }
      } on io.FileSystemException {
        // one unreadable folder does not stop the scan
      }
    }
    if (added.isNotEmpty) {
      _tracks = [..._tracks, ...added];
      await _save();
      _notify();
    }
    return added.length;
  }

  Future<void> remove(Track track) async {
    _tracks = _tracks.where((t) => t.localPath != track.localPath).toList();
    await _save();
    _notify();
  }

  Future<void> _save() async => AppStores.library.writeList([
        for (final t in _tracks) _trackJson(t),
      ]);

  Track? _trackFor(String path) {
    final name = path.split(io.Platform.pathSeparator).last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0) return null;
    if (!_audioExtensions.contains(name.substring(dot).toLowerCase())) return null;
    final stem = name.substring(0, dot);
    // "Artist - Title" in the file name is the convention worth reading.
    final dash = stem.indexOf(' - ');
    final (artist, title) = dash > 0
        ? (stem.substring(0, dash).trim(), stem.substring(dash + 3).trim())
        : ('', stem.trim());
    return Track(
      id: 'local:$path',
      title: title.isEmpty ? stem : title,
      artist: artist,
      durationMs: 0,
      provider: 'local',
      localPath: path,
    );
  }
}
