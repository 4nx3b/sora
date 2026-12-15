/// The Rust core, linked into the APK as `libsora_core.so`.
///
/// One C entry point (`sora_call`, see rust/src/ffi.rs) takes a method name
/// and JSON arguments and returns `{"ok": value}` or `{"err": message}`;
/// every reply is freed with `sora_free`. Queue, history, lyrics, cache,
/// sleep timer and tuning run in Rust.
///
/// Network requests and stream picking stay on the Dart YouTube Music client
/// (lib/net/innertube.dart): it carries sora-private's ANDROID_VR / IOS player
/// clients, which return directly playable audio URLs.
library;

import 'dart:convert';
import 'dart:ffi';
import 'dart:io' show Platform;

import 'package:ffi/ffi.dart';

import 'codec.dart';
import 'models.dart';
import 'sora_core.dart';

typedef _Call = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _FreeNative = Void Function(Pointer<Utf8>);
typedef _FreeDart = void Function(Pointer<Utf8>);

class NativeCoreError implements Exception {
  NativeCoreError(this.message);

  final String message;

  @override
  String toString() => 'NativeCoreError: $message';
}

class NativeCore implements SoraCore {
  NativeCore._(this._call, this._free, this._net);

  final _Call _call;
  final _FreeDart _free;

  /// Answers the network methods (search/player requests, stream picking).
  final SoraCore _net;

  /// Opens the library and checks it answers; null when it is not there
  /// (tests on the host, or an APK built without it).
  static NativeCore? tryOpen({required SoraCore network}) {
    if (!Platform.isAndroid && !Platform.isLinux) return null;
    try {
      final lib = DynamicLibrary.open('libsora_core.so');
      final call = lib.lookupFunction<_Call, _Call>('sora_call');
      final free = lib.lookupFunction<_FreeNative, _FreeDart>('sora_free');
      final core = NativeCore._(call, free, network);
      core._invoke('timecode', {'ms': 0});
      return core;
    } catch (_) {
      return null;
    }
  }

  Object? _invoke(String method, [Map<String, Object?> args = const {}]) {
    final m = method.toNativeUtf8();
    final a = jsonEncode(args).toNativeUtf8();
    try {
      final out = _call(m, a);
      try {
        final reply = (jsonDecode(out.toDartString()) as Map<Object?, Object?>)
            .cast<String, Object?>();
        final err = reply['err'];
        if (err != null) throw NativeCoreError(err as String);
        return reply['ok'];
      } finally {
        _free(out);
      }
    } finally {
      malloc.free(m);
      malloc.free(a);
    }
  }

  /// Raw access for features with no SoraCore method (the extension calls).
  Object? invokeRaw(String method, [Map<String, Object?> args = const {}]) =>
      _invoke(method, args);

  // engine
  @override
  Future<void> initEngine({required int cacheBudgetBytes}) async =>
      _invoke('init_engine', {'cache_budget_bytes': cacheBudgetBytes});

  // search
  @override
  Future<List<Track>> ingestSearchResults(String query, String body) =>
      _net.ingestSearchResults(query, body);

  @override
  Future<List<Track>> rankTracks(String query, List<Track> tracks) async =>
      tracksFromJson(_invoke('rank_tracks', {
        'query': query,
        'tracks': tracks.map(trackToJson).toList(),
      }));

  // queue and transport
  @override
  Future<void> setQueue(List<Track> tracks, int startIndex) async =>
      _invoke('set_queue', {
        'tracks': tracks.map(trackToJson).toList(),
        'start_index': startIndex,
      });

  @override
  Future<void> playNext(Track track) async =>
      _invoke('play_next', {'track': trackToJson(track)});

  @override
  Future<void> addToQueue(Track track) async =>
      _invoke('add_to_queue', {'track': trackToJson(track)});

  @override
  Future<void> removeFromQueue(int index) async =>
      _invoke('remove_from_queue', {'index': index});

  @override
  Future<void> moveInQueue(int from, int to) async =>
      _invoke('move_in_queue', {'from': from, 'to': to});

  @override
  Future<Track?> skipNext() async => trackOrNull(_invoke('skip_next'));

  @override
  Future<Track?> skipPrevious() async => trackOrNull(_invoke('skip_previous'));

  @override
  Future<void> setRepeatMode(RepeatMode mode) async =>
      _invoke('set_repeat_mode', {'mode': repeatToJson(mode)});

  @override
  Future<void> setShuffle(bool on, int seed) async =>
      _invoke('set_shuffle', {'on': on, 'seed': seed});

  @override
  Future<void> setPlaying(bool playing) async =>
      _invoke('set_playing', {'playing': playing});

  @override
  Future<void> setPosition(int positionMs) async =>
      _invoke('set_position', {'position_ms': positionMs});

  @override
  Future<PlayerSnapshot> playerSnapshot() async =>
      snapshotFromJson(_invoke('player_snapshot'));

  @override
  Future<List<Track>> upcoming(int max) async =>
      tracksFromJson(_invoke('upcoming', {'max': max}));

  @override
  Future<List<Track>> queueTracks() async =>
      tracksFromJson(_invoke('queue_tracks'));

  @override
  Future<Track?> playAt(int index) async =>
      trackOrNull(_invoke('play_at', {'index': index}));

  @override
  Future<void> clearQueue() async => _invoke('clear_queue');

  // streams and cache
  @override
  Future<void> setQuality(Quality quality) async {
    _invoke('set_quality', {'quality': qualityToJson(quality)});
    await _net.setQuality(quality);
  }

  @override
  Future<List<String>> chunkPlan(int total, int from, int chunkSize, int window) async =>
      stringsFromJson(_invoke('chunk_plan', {
        'total': total,
        'from': from,
        'chunk_size': chunkSize,
        'window': window,
      }));

  @override
  Future<int> bufferTarget({required bool metered, required bool screenOff}) async =>
      (_invoke('buffer_target', {'metered': metered, 'screen_off': screenOff}) as num)
          .toInt();

  @override
  Future<List<String>> cacheInsert(String key, int bytes, {bool pinned = false}) async =>
      stringsFromJson(
        _invoke('cache_insert', {'key': key, 'bytes': bytes, 'pinned': pinned}),
      );

  @override
  Future<int> cacheUsedBytes() async => (_invoke('cache_used_bytes') as num).toInt();

  @override
  Future<List<String>> cacheClearUnpinned() async =>
      stringsFromJson(_invoke('cache_clear_unpinned'));

  // lyrics
  @override
  Future<Lyrics> loadLyrics(String lrc) async =>
      lyricsFromJson(_invoke('load_lyrics', {'lrc': lrc}));

  @override
  Future<int?> activeLyricLine(int positionMs) async =>
      (_invoke('active_lyric_line', {'position_ms': positionMs}) as num?)?.toInt();

  @override
  Future<String> timecode(int ms) async => _invoke('timecode', {'ms': ms}) as String;

  @override
  Future<void> setOffline(bool offline) async {
    _invoke('set_offline', {'offline': offline});
    await _net.setOffline(offline);
  }

  // network: the Dart YouTube Music client
  @override
  Future<CoreRequest?> searchHttpRequest(String query) => _net.searchHttpRequest(query);

  @override
  Future<CoreRequest?> playerHttpRequest(String videoId) =>
      _net.playerHttpRequest(videoId);

  @override
  Future<AudioFormat?> resolveStream(String body) => _net.resolveStream(body);

  // session
  @override
  Future<bool> recordListen(Track track, int listenedMs, int nowMs) async =>
      _invoke('record_listen', {
        'track': trackToJson(track),
        'listened_ms': listenedMs,
        'now_ms': nowMs,
      }) as bool;

  @override
  Future<List<HistoryEntry>> history(int max) async =>
      (_invoke('history', {'max': max}) as List<Object?>)
          .map(historyFromJson)
          .toList(growable: false);

  @override
  Future<void> clearHistory() async => _invoke('clear_history');

  @override
  Future<List<TrackPlays>> topTracks(int max) async =>
      (_invoke('top_tracks', {'max': max}) as List<Object?>)
          .map(playsFromJson)
          .toList(growable: false);

  @override
  Future<void> rememberSearch(String query) async =>
      _invoke('remember_search', {'query': query});

  @override
  Future<List<String>> recentSearches() async =>
      stringsFromJson(_invoke('recent_searches'));

  @override
  Future<void> forgetSearch(String query) async =>
      _invoke('forget_search', {'query': query});

  @override
  Future<void> clearRecentSearches() async => _invoke('clear_recent_searches');

  @override
  Future<void> setSleepTimerMinutes(int minutes, int nowMs) async =>
      _invoke('set_sleep_timer_minutes', {'minutes': minutes, 'now_ms': nowMs});

  @override
  Future<void> setSleepAtEndOfTrack() async => _invoke('set_sleep_at_end_of_track');

  @override
  Future<void> cancelSleepTimer() async => _invoke('cancel_sleep_timer');

  @override
  Future<SleepTimerState> sleepTimer() async => sleepFromJson(_invoke('sleep_timer'));

  @override
  Future<SleepCheck> sleepCheck(int nowMs, {required bool trackEnded}) async =>
      sleepCheckFromJson(
        _invoke('sleep_check', {'now_ms': nowMs, 'track_ended': trackEnded}),
      );

  @override
  Future<Tuning> setTuning(double speed, double pitchSemitones) async =>
      tuningFromJson(
        _invoke('set_tuning', {'speed': speed, 'pitch_semitones': pitchSemitones}),
      );

  @override
  Future<Tuning> tuning() async => tuningFromJson(_invoke('tuning'));

  @override
  Future<String> saveSession() async => _invoke('save_session') as String;

  @override
  Future<bool> restoreSession(String json) async =>
      _invoke('restore_session', {'json': json}) as bool;
}
