/// The Dart face of the Rust core.
///
/// `flutter_rust_bridge_codegen generate` writes `frb_generated.dart` from
/// `rust/src/api.rs`; this file is the hand-written facade over it, so the rest
/// of the app depends on a stable interface and the UI never imports generated
/// code directly. Every call here is cheap: the expensive work happens inside
/// Rust on its own worker threads, not on the UI isolate.
library;

import 'dart:async';
import 'dart:math' as math;

import '../net/fallback_sources.dart' as local_sources;
import '../net/innertube.dart' as innertube;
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

  // session: history, recent searches, sleep timer, tuning, persistence
  /// Recorded only past the listen threshold; true when it was recorded.
  Future<bool> recordListen(Track track, int listenedMs, int nowMs);
  Future<List<HistoryEntry>> history(int max);
  Future<void> clearHistory();
  Future<List<TrackPlays>> topTracks(int max);
  Future<void> rememberSearch(String query);
  Future<List<String>> recentSearches();
  Future<void> forgetSearch(String query);
  Future<void> clearRecentSearches();
  Future<void> setSleepTimerMinutes(int minutes, int nowMs);
  Future<void> setSleepAtEndOfTrack();
  Future<void> cancelSleepTimer();
  Future<SleepTimerState> sleepTimer();

  /// Polled by the position ticker; a stop spends the timer and pauses.
  Future<SleepCheck> sleepCheck(int nowMs, {required bool trackEnded});

  /// Returns the clamped values actually applied.
  Future<Tuning> setTuning(double speed, double pitchSemitones);
  Future<Tuning> tuning();

  /// JSON for the app to write to disk, and back. A bad file returns false.
  Future<String> saveSession();
  Future<bool> restoreSession(String json);

  // ── the FEATURES.md backlog ──────────────────────────────────────────────

  // Search suggestions while typing; the provider order the user set.
  Future<CoreRequest?> suggestionsHttpRequest(String query);
  Future<List<String>> parseSuggestions(String body);
  Future<void> setProviderOrder(List<String> order);

  // JioSaavn.
  Future<CoreRequest?> jiosaavnSearchRequest(String query);
  Future<List<Track>> parseJiosaavnSearch(String body);
  Future<CoreRequest?> jiosaavnSongRequest(String songId);
  Future<String?> jiosaavnMediaUrl(String body);

  // SoundCloud, with its public client id from the settings.
  Future<void> setSoundcloudClientId(String clientId);
  Future<CoreRequest?> soundcloudSearchRequest(String query);
  Future<List<Track>> parseSoundcloudSearch(String body);
  Future<CoreRequest?> soundcloudStreamsRequest(String trackId);
  Future<String?> soundcloudParseStreams(String body);

  // Lyric sources beyond LRCLIB. The two that need a token take it here so
  // the user supplies their own (Settings > Lyrics).
  Future<void> setLyricsTokens({required String musixmatch, required String genius});
  Future<CoreRequest?> kugouSearchRequest(String keyword, int durationMs);
  Future<List<KuGouCandidate>> parseKugouCandidates(String xml);
  Future<CoreRequest?> kugouDownloadRequest(KuGouCandidate candidate, String keyword);
  Future<String?> kugouToLrc(String krcBase64);
  Future<CoreRequest?> musixmatchMatcherRequest(String title, String artist);
  Future<CoreRequest?> musixmatchRichsyncRequest(int trackId);
  Future<CoreRequest?> musixmatchLyricsRequest(String title, String artist);
  Future<int?> musixmatchTrackId(String body);
  Future<String?> musixmatchRichsync(String body);
  Future<String?> musixmatchPlainLyrics(String body);
  Future<CoreRequest?> geniusSearchRequest(String query);
  Future<List<GeniusHit>> geniusHits(String body);
  Future<CoreRequest?> geniusPageRequest(String url);
  Future<String?> geniusExtractLyrics(String html);

  // The token-less lyric sources: BetterLyrics, YouLyPlus, SimpMusic, Paxsenix.
  Future<CoreRequest?> betterlyricsLyricsRequest(String title, String artist, int durationSec);
  Future<String?> betterlyricsLyrics(String body);
  Future<List<String>> youlyplusMirrors();
  Future<CoreRequest?> youlyplusLyricsRequest(String mirror, String title, String artist, int durationSec);
  Future<String?> youlyplusLyrics(String body);
  Future<CoreRequest?> simpmusicSearchRequest(String query);
  Future<List<SimpMusicHit>> simpmusicHits(String body);
  Future<CoreRequest?> simpmusicLyricsRequest(String videoId);
  Future<String?> simpmusicLyrics(String body);
  Future<CoreRequest?> paxsenixLyricsRequest(String title, String artist);
  Future<String?> paxsenixLyrics(String body);

  // The preload planner: which upcoming tracks to resolve, and when.
  Future<List<PreloadStep>> preloadPlan(int durationMs, int positionMs);

  // The Audio Lab.
  ///
  /// Files on disk only (the app's own cache and download files); null when
  /// the file cannot be read or decoded.
  Future<AnalysisReport?> analyzeFile(String path);
  Future<List<EqBand>> parseAutoeq(String graphicEqLine);

  // Export: remux and tags, all on files the app already holds.
  ///
  /// Null when the remux or tagging fails (a file of the wrong shape).
  Future<bool> remuxWebmToOgg(String path, String outPath, ExportTags tags);
  Future<bool> flacFromMp4(String path, String outPath);
  Future<bool> tagMp4(String path, String outPath, ExportTags tags);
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

  Quality _quality = Quality.normal;

  @override
  Future<List<Track>> ingestSearchResults(String query, String body) async =>
      innertube.parseSearch(body);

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
  Future<void> setQuality(Quality quality) async => _quality = quality;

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

  // YouTube Music in Dart (lib/net/innertube.dart) until the Rust core is
  // linked: WEB_REMIX search, ANDROID_VR player, direct audio URLs.
  @override
  Future<CoreRequest?> searchHttpRequest(String query) async =>
      query.trim().isEmpty ? null : innertube.searchRequest(query.trim());

  @override
  Future<CoreRequest?> playerHttpRequest(String videoId) async =>
      innertube.playerRequest(videoId, innertube.InnerTubeClient.androidVr);

  @override
  Future<AudioFormat?> resolveStream(String body) async =>
      innertube.pickStream(body, _quality);

  // ── session: same rules as rust/src/session.rs ──
  final List<HistoryEntry> _history = [];
  final List<String> _recent = [];
  SleepTimerState _sleep = SleepTimerState.none;
  Tuning _tuning = const Tuning();

  @override
  Future<bool> recordListen(Track track, int listenedMs, int nowMs) async {
    if (listenedMs < listenThresholdMs(track.durationMs)) return false;
    if (_history.isNotEmpty &&
        _history.first.track.id == track.id &&
        nowMs - _history.first.playedAtMs < 60000) {
      return false;
    }
    _history.insert(0, HistoryEntry(track: track, playedAtMs: nowMs));
    if (_history.length > 500) _history.removeRange(500, _history.length);
    return true;
  }

  @override
  Future<List<HistoryEntry>> history(int max) async =>
      _history.take(max).toList(growable: false);

  @override
  Future<void> clearHistory() async => _history.clear();

  @override
  Future<List<TrackPlays>> topTracks(int max) async {
    final at = <String, int>{};
    final out = <TrackPlays>[];
    for (final e in _history) {
      final i = at[e.track.id];
      if (i == null) {
        at[e.track.id] = out.length;
        out.add(TrackPlays(track: e.track, plays: 1));
      } else {
        out[i] = TrackPlays(track: out[i].track, plays: out[i].plays + 1);
      }
    }
    // Most played first; ties keep recency order (List.sort is not stable).
    final indexed = [for (var i = 0; i < out.length; i++) (i, out[i])];
    indexed.sort((a, b) {
      final byPlays = b.$2.plays.compareTo(a.$2.plays);
      return byPlays != 0 ? byPlays : a.$1.compareTo(b.$1);
    });
    return [for (final p in indexed.take(max)) p.$2];
  }

  @override
  Future<void> rememberSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    final key = q.toLowerCase();
    _recent
      ..removeWhere((s) => s.toLowerCase() == key)
      ..insert(0, q);
    if (_recent.length > 20) _recent.removeRange(20, _recent.length);
  }

  @override
  Future<List<String>> recentSearches() async => List.unmodifiable(_recent);

  @override
  Future<void> forgetSearch(String query) async {
    final key = query.trim().toLowerCase();
    _recent.removeWhere((s) => s.toLowerCase() == key);
  }

  @override
  Future<void> clearRecentSearches() async => _recent.clear();

  @override
  Future<void> setSleepTimerMinutes(int minutes, int nowMs) async =>
      _sleep = SleepTimerState.after(nowMs, minutes);

  @override
  Future<void> setSleepAtEndOfTrack() async => _sleep = SleepTimerState.endOfTrack;

  @override
  Future<void> cancelSleepTimer() async => _sleep = SleepTimerState.none;

  @override
  Future<SleepTimerState> sleepTimer() async => _sleep;

  @override
  Future<SleepCheck> sleepCheck(int nowMs, {required bool trackEnded}) async {
    final check = _sleep.check(nowMs, trackEnded: trackEnded);
    if (check.stop) {
      _sleep = SleepTimerState.none;
      _playing = false;
    }
    return check;
  }

  @override
  Future<Tuning> setTuning(double speed, double pitchSemitones) async =>
      _tuning = Tuning.clamped(speed, pitchSemitones);

  @override
  Future<Tuning> tuning() async => _tuning;

  // The fallback has no file format of its own; the Rust core persists.
  @override
  Future<String> saveSession() async => '';

  @override
  Future<bool> restoreSession(String json) async => false;

  // ── the backlog, in-memory where it can be, empty where it cannot ──

  @override
  Future<CoreRequest?> suggestionsHttpRequest(String query) async =>
      local_sources.suggestionsRequest(query);

  @override
  Future<List<String>> parseSuggestions(String body) async =>
      local_sources.parseSuggestions(body);

  @override
  Future<void> setProviderOrder(List<String> order) async {}

  @override
  Future<CoreRequest?> jiosaavnSearchRequest(String query) async =>
      local_sources.jiosaavnSearchRequest(query);

  @override
  Future<List<Track>> parseJiosaavnSearch(String body) async =>
      local_sources.parseJiosaavnSearch(body);

  @override
  Future<CoreRequest?> jiosaavnSongRequest(String songId) async =>
      local_sources.jiosaavnSongRequest(songId);

  @override
  Future<String?> jiosaavnMediaUrl(String body) async =>
      local_sources.jiosaavnMediaUrl(body);

  @override
  Future<void> setSoundcloudClientId(String clientId) async {
    local_sources.FallbackSources.soundcloudClientId = clientId;
  }

  @override
  Future<CoreRequest?> soundcloudSearchRequest(String query) async =>
      local_sources.soundcloudSearchRequest(query);

  @override
  Future<List<Track>> parseSoundcloudSearch(String body) async =>
      local_sources.parseSoundcloudSearch(body);

  @override
  Future<CoreRequest?> soundcloudStreamsRequest(String trackId) async =>
      local_sources.soundcloudStreamsRequest(trackId);

  @override
  Future<String?> soundcloudParseStreams(String body) async =>
      local_sources.soundcloudParseStreams(body);

  @override
  Future<void> setLyricsTokens({required String musixmatch, required String genius}) async {
    local_sources.FallbackSources.musixmatchToken = musixmatch;
    local_sources.FallbackSources.geniusToken = genius;
  }

  @override
  Future<CoreRequest?> kugouSearchRequest(String keyword, int durationMs) async =>
      local_sources.kugouSearchRequest(keyword, durationMs);

  @override
  Future<List<KuGouCandidate>> parseKugouCandidates(String xml) async =>
      local_sources.parseKugouCandidates(xml);

  @override
  Future<CoreRequest?> kugouDownloadRequest(KuGouCandidate candidate, String keyword) async =>
      local_sources.kugouDownloadRequest(candidate, keyword);

  @override
  Future<String?> kugouToLrc(String krcBase64) async =>
      local_sources.kugouToLrc(krcBase64);

  @override
  Future<CoreRequest?> musixmatchMatcherRequest(String title, String artist) async =>
      local_sources.musixmatchMatcherRequest(title, artist);

  @override
  Future<CoreRequest?> musixmatchRichsyncRequest(int trackId) async =>
      local_sources.musixmatchRichsyncRequest(trackId);

  @override
  Future<CoreRequest?> musixmatchLyricsRequest(String title, String artist) async =>
      local_sources.musixmatchLyricsRequest(title, artist);

  @override
  Future<int?> musixmatchTrackId(String body) async =>
      local_sources.musixmatchTrackId(body);

  @override
  Future<String?> musixmatchRichsync(String body) async =>
      local_sources.musixmatchRichsync(body);

  @override
  Future<String?> musixmatchPlainLyrics(String body) async =>
      local_sources.musixmatchPlainLyrics(body);

  @override
  Future<CoreRequest?> geniusSearchRequest(String query) async =>
      local_sources.geniusSearchRequest(query);

  @override
  Future<List<GeniusHit>> geniusHits(String body) async =>
      local_sources.geniusHits(body);

  @override
  Future<CoreRequest?> geniusPageRequest(String url) async =>
      local_sources.geniusPageRequest(url);

  @override
  Future<String?> geniusExtractLyrics(String html) async =>
      local_sources.geniusExtractLyrics(html);

  @override
  Future<CoreRequest?> betterlyricsLyricsRequest(String title, String artist, int durationSec) async =>
      local_sources.betterlyricsLyricsRequest(title, artist, durationSec);

  @override
  Future<String?> betterlyricsLyrics(String body) async =>
      local_sources.betterlyricsLyrics(body);

  @override
  Future<List<String>> youlyplusMirrors() async =>
      local_sources.youlyplusMirrors;

  @override
  Future<CoreRequest?> youlyplusLyricsRequest(
      String mirror, String title, String artist, int durationSec) async {
    if (!local_sources.youlyplusMirrors.contains(mirror)) return null;
    return local_sources.youlyplusLyricsRequest(mirror, title, artist, durationSec);
  }

  @override
  Future<String?> youlyplusLyrics(String body) async =>
      local_sources.youlyplusLyrics(body);

  @override
  Future<CoreRequest?> simpmusicSearchRequest(String query) async =>
      local_sources.simpmusicSearchRequest(query);

  @override
  Future<List<SimpMusicHit>> simpmusicHits(String body) async =>
      local_sources.simpmusicHits(body);

  @override
  Future<CoreRequest?> simpmusicLyricsRequest(String videoId) async =>
      local_sources.simpmusicLyricsRequest(videoId);

  @override
  Future<String?> simpmusicLyrics(String body) async =>
      local_sources.simpmusicLyrics(body);

  @override
  Future<CoreRequest?> paxsenixLyricsRequest(String title, String artist) async =>
      local_sources.paxsenixLyricsRequest(title, artist);

  @override
  Future<String?> paxsenixLyrics(String body) async =>
      local_sources.paxsenixLyrics(body);

  @override
  Future<List<PreloadStep>> preloadPlan(int durationMs, int positionMs) async {
    if (durationMs == 0) {
      return [PreloadStep(queueOffset: 1, atMs: positionMs)];
    }
    final lookaheads = const [(30000, 1), (12000, 2)];
    return [
      for (final (lookahead, offset) in lookaheads)
        () {
          final window = math.max(1000, math.min(durationMs ~/ 3, lookahead));
          final at = durationMs - window;
          return PreloadStep(
            queueOffset: offset,
            atMs: at <= positionMs ? positionMs : at,
          );
        }(),
    ];
  }

  /// The fallback cannot decode audio files; the analysis of real files is the
  /// native core's (Symphonia lives there).
  @override
  Future<AnalysisReport?> analyzeFile(String path) async => null;

  @override
  Future<List<EqBand>> parseAutoeq(String graphicEqLine) async =>
      local_sources.parseAutoeqBands(graphicEqLine);

  @override
  Future<bool> remuxWebmToOgg(String path, String outPath, ExportTags tags) async => false;

  @override
  Future<bool> flacFromMp4(String path, String outPath) async => false;

  @override
  Future<bool> tagMp4(String path, String outPath, ExportTags tags) async => false;
}
