/// The Dart face of the Rust core.
///
/// `flutter_rust_bridge_codegen generate` writes `frb_generated.dart` from
/// `rust/src/api.rs`; this file is the hand-written facade over it, so the rest
/// of the app depends on a stable interface and the UI never imports generated
/// code directly. Every call here is cheap: the expensive work happens inside
/// Rust on its own worker threads, not on the UI isolate.
library;

import 'dart:async';

import 'models.dart';

/// Set by `frb_generated.dart` once the dynamic library is loaded. Until the
/// codegen has been run the app falls back to [_FallbackCore] so the interface
/// can be built and inspected without the native library present.
abstract class SoraCore {
  static SoraCore _instance = _FallbackCore();
  static SoraCore get instance => _instance;

  /// Called from `main()` after `RustLib.init()`.
  static void register(SoraCore core) => _instance = core;

  Future<void> initEngine({required int cacheBudgetBytes});

  // search
  Future<List<Track>> ingestSearchResults(String query, String body);
  Future<List<Track>> rankTracks(String query, List<Track> tracks);

  // queue + transport
  Future<void> setQueue(List<Track> tracks, int startIndex);
  Future<void> playNext(Track track);
  Future<void> addToQueue(Track track);
  Future<void> removeFromQueue(int index);
  Future<void> moveInQueue(int from, int to);
  Future<Track?> skipNext();
  Future<Track?> skipPrevious();
  Future<void> setRepeatMode(RepeatMode mode);
  Future<void> setShuffle(bool on, int seed);
  Future<void> setPlaying(bool playing);
  Future<void> setPosition(int positionMs);
  Future<PlayerSnapshot> playerSnapshot();
  Future<List<Track>> upcoming(int max);

  /// The whole queue in play order, for the queue screen.
  Future<List<Track>> queueTracks();

  /// Jump to a position in the play order.
  Future<Track?> playAt(int index);
  Future<void> clearQueue();

  // streaming
  Future<void> setQuality(Quality quality);
  Future<List<String>> chunkPlan(int total, int from, int chunkSize, int window);
  Future<int> bufferTarget({required bool metered, required bool screenOff});

  // cache
  Future<List<String>> cacheInsert(String key, int bytes, {bool pinned = false});
  Future<int> cacheUsedBytes();
  Future<List<String>> cacheClearUnpinned();

  // lyrics
  Future<Lyrics> loadLyrics(String lrc);
  Future<int?> activeLyricLine(int positionMs);

  Future<String> timecode(int ms);
  Future<void> setOffline(bool offline);

  // network: Rust builds requests and parses responses; Dart moves bytes.
  Future<CoreRequest?> searchHttpRequest(String query);
  Future<CoreRequest?> playerHttpRequest(String videoId);
  Future<AudioFormat?> resolveStream(String body);
}

/// Used before the native library is wired up, and in widget tests. Keeps the
/// same contract with in-memory behaviour so the UI is never built against
/// null; it holds no catalogue, so searches come back empty.
class _FallbackCore implements SoraCore {
  final List<Track> _queue = [];
  int _index = 0;
  int _positionMs = 0;
  bool _playing = false;
  RepeatMode _repeat = RepeatMode.off;
  bool _shuffle = false;
  Lyrics _lyrics = const Lyrics(lines: [], synced: false);

  @override
  Future<void> initEngine({required int cacheBudgetBytes}) async {}

  @override
  Future<List<Track>> ingestSearchResults(String query, String body) async => const [];

  @override
  Future<List<Track>> rankTracks(String query, List<Track> tracks) async => tracks;

  @override
  Future<void> setQueue(List<Track> tracks, int startIndex) async {
    _queue
      ..clear()
      ..addAll(tracks);
    _index = startIndex.clamp(0, tracks.isEmpty ? 0 : tracks.length - 1);
    _positionMs = 0;
  }

  @override
  Future<void> playNext(Track track) async =>
      _queue.insert((_index + 1).clamp(0, _queue.length), track);

  @override
  Future<void> addToQueue(Track track) async => _queue.add(track);

  @override
  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    if (_index >= _queue.length) _index = _queue.isEmpty ? 0 : _queue.length - 1;
  }

  @override
  Future<void> moveInQueue(int from, int to) async {
    if (from < 0 || from >= _queue.length || to < 0 || to >= _queue.length) return;
    _queue.insert(to, _queue.removeAt(from));
  }

  @override
  Future<Track?> skipNext() async {
    if (_queue.isEmpty) return null;
    if (_repeat == RepeatMode.one) return _queue[_index];
    if (_index + 1 < _queue.length) {
      _index++;
    } else if (_repeat == RepeatMode.all) {
      _index = 0;
    } else {
      return null;
    }
    _positionMs = 0;
    return _queue[_index];
  }

  @override
  Future<Track?> skipPrevious() async {
    if (_queue.isEmpty) return null;
    if (_positionMs > 3000) {
      _positionMs = 0;
      return _queue[_index];
    }
    if (_index > 0) {
      _index--;
    } else if (_repeat == RepeatMode.all) {
      _index = _queue.length - 1;
    }
    _positionMs = 0;
    return _queue[_index];
  }

  @override
  Future<void> setRepeatMode(RepeatMode mode) async => _repeat = mode;

  @override
  Future<void> setShuffle(bool on, int seed) async => _shuffle = on;

  @override
  Future<void> setPlaying(bool playing) async => _playing = playing;

  @override
  Future<void> setPosition(int positionMs) async => _positionMs = positionMs;

  @override
  Future<PlayerSnapshot> playerSnapshot() async => PlayerSnapshot(
        current: _queue.isEmpty ? null : _queue[_index],
        positionMs: _positionMs,
        durationMs: _queue.isEmpty ? 0 : _queue[_index].durationMs,
        playing: _playing,
        buffering: false,
        queueLen: _queue.length,
        queueIndex: _index,
        repeat: _repeat,
        shuffle: _shuffle,
      );

  @override
  Future<List<Track>> upcoming(int max) async =>
      _queue.skip(_index + 1).take(max).toList(growable: false);

  @override
  Future<List<Track>> queueTracks() async => List.unmodifiable(_queue);

  @override
  Future<Track?> playAt(int index) async {
    if (index < 0 || index >= _queue.length) return null;
    _index = index;
    _positionMs = 0;
    return _queue[index];
  }

  @override
  Future<void> clearQueue() async {
    _queue.clear();
    _index = 0;
    _positionMs = 0;
    _playing = false;
  }

  @override
  Future<void> setQuality(Quality quality) async {}

  @override
  Future<List<String>> chunkPlan(int total, int from, int chunkSize, int window) async {
    if (total == 0 || from >= total || chunkSize == 0) return const [];
    final last = (from + window > total ? total : from + window) - 1;
    final out = <String>[];
    var start = from;
    while (start <= last) {
      final end = (start + chunkSize - 1) > last ? last : start + chunkSize - 1;
      out.add('bytes=$start-$end');
      start = end + 1;
    }
    return out;
  }

  @override
  Future<int> bufferTarget({required bool metered, required bool screenOff}) async =>
      metered ? 15000 : (screenOff ? 120000 : 50000);

  @override
  Future<List<String>> cacheInsert(String key, int bytes, {bool pinned = false}) async =>
      const [];

  @override
  Future<int> cacheUsedBytes() async => 0;

  @override
  Future<List<String>> cacheClearUnpinned() async => const [];

  @override
  Future<Lyrics> loadLyrics(String lrc) async {
    _lyrics = Lyrics.parseLrc(lrc);
    return _lyrics;
  }

  @override
  Future<int?> activeLyricLine(int positionMs) async => _lyrics.activeIndex(positionMs);

  @override
  Future<String> timecode(int ms) async => formatDuration(ms);

  @override
  Future<void> setOffline(bool offline) async {}

  // No native library: no provider, so the UI falls back to local data.
  @override
  Future<CoreRequest?> searchHttpRequest(String query) async => null;

  @override
  Future<CoreRequest?> playerHttpRequest(String videoId) async => null;

  @override
  Future<AudioFormat?> resolveStream(String body) async => null;
}
