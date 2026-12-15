/// The UI's view of playback.
///
/// One ValueNotifier for the whole snapshot rather than a notifier per field:
/// the player rebuilds from a single value, so a position tick costs one
/// comparison and one repaint of the bar, not a tree-wide rebuild.
///
/// The position ticker runs at 4Hz, not per frame. The seek bar interpolates
/// between ticks from its own animation, so it looks smooth at a sixteenth of
/// the bridge traffic.
///
/// With an [AudioSink] and a [ProviderClient] the controller also drives real
/// output: it resolves the current track to a stream (Rust picks the format)
/// or a local file, and reports the sink's position back to Rust. Without them
/// (tests, UI work) it is state only.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../audio/audio_sink.dart';
import '../bridge/models.dart';
import '../bridge/sora_core.dart';

import '../net/lyrics_multi.dart';
import '../net/provider_client.dart';
import 'downloads.dart';
import 'extensions_state.dart';
import 'profiles.dart' show DebugLog;
import 'scrobble_state.dart';
import 'stores.dart';

class PlayerController extends ChangeNotifier {
  PlayerController({
    SoraCore? core,
    AudioSink? sink,
    ProviderClient? client,
    MultiSourceLyrics? lyrics,
  })  : _core = core ?? SoraCore.instance,
        _sink = sink,
        _client = client,
        _lyricsClient = lyrics {
    _positionSub = sink?.position.listen((p) {
      _core.setPosition(p.inMilliseconds);
    });
  }

  final SoraCore _core;
  final AudioSink? _sink;
  final ProviderClient? _client;
  final MultiSourceLyrics? _lyricsClient;
  StreamSubscription<Duration>? _positionSub;
  Timer? _ticker;

  /// Which track the sink currently holds, so resume doesn't reload.
  String? _loadedId;

  PlayerSnapshot _snapshot = PlayerSnapshot.empty;
  PlayerSnapshot get snapshot => _snapshot;

  /// Time actually heard of the current track (seeks don't count), so the
  /// history threshold matches sora-private's listen rule.
  int _listenedMs = 0;

  /// Whether listens are recorded into history at all — the incognito
  /// switch (FEATURES.md, "Security / privacy"); the shell keeps it in sync
  /// with the setting.
  bool recordListens = true;

  SleepTimerState _sleep = SleepTimerState.none;
  SleepTimerState get sleep => _sleep;

  Tuning _tuning = const Tuning();
  Tuning get tuning => _tuning;

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  Future<void> setSleepMinutes(int minutes) async {
    await _core.setSleepTimerMinutes(minutes, _now());
    _sleep = await _core.sleepTimer();
    await _sink?.setVolume(1);
    notifyListeners();
  }

  Future<void> sleepAtEndOfTrack() async {
    await _core.setSleepAtEndOfTrack();
    _sleep = await _core.sleepTimer();
    notifyListeners();
  }

  Future<void> cancelSleep() async {
    await _core.cancelSleepTimer();
    _sleep = SleepTimerState.none;
    await _sink?.setVolume(1);
    notifyListeners();
  }

  Future<void> setTuning(double speed, double pitchSemitones) async {
    _tuning = await _core.setTuning(speed, pitchSemitones);
    await _sink?.setSpeed(_tuning.speed);
    await _sink?.setPitch(_tuning.pitchFactor);
    notifyListeners();
  }

  Future<List<HistoryEntry>> history([int max = 200]) => _core.history(max);

  // ── the equalizer (FEATURES.md, "Equalizer bands") ──

  /// The platform equalizer's bands, or empty where there is none.
  Future<List<EqBandInfo>> equalizerBands() async =>
      _sink?.equalizerBands() ?? const [];

  Future<void> setBandGain(int index, double gainDb) async =>
      _sink?.setBandGain(index, gainDb);

  /// A saved set of gains, applied on start and on change.
  Future<void> applyEqualizer(List<double> gains) async =>
      _sink?.setEqualizer(gains);
  Future<void> clearHistory() async {
    await _core.clearHistory();
    notifyListeners();
  }

  Future<List<TrackPlays>> topTracks([int max = 20]) => _core.topTracks(max);

  void _trackListen(PlayerSnapshot s) {
    final prev = _snapshot.current;
    if (prev != null && s.current?.id == prev.id) {
      final d = s.positionMs - _snapshot.positionMs;
      // Only steady forward progress while playing: a seek is a jump.
      if (s.playing && d > 0 && d < 2000) _listenedMs += d;
      return;
    }
    if (prev != null && _listenedMs > 0 && recordListens) {
      unawaited(
        _core.recordListen(prev, _listenedMs, _now()).then((recorded) {
          if (recorded) {
            // A listen that counts is a listen scrobbled (FEATURES.md,
            // "Last.fm / ListenBrainz") and a queue worth restarting into.
            unawaited(ScrobbleConfig.submit(prev, _now()));
            unawaited(_persistSession());
          }
        }),
      );
    }
    _listenedMs = 0;
    // The next tracks can start resolving (FEATURES.md, "Preload planner").
    _preload(s);
  }

  /// Which upcoming tracks have their stream resolved already, by track id.
  final _preloadedIds = <String>{};

  /// Resolve the upcoming tracks the preload planner calls for, so the
  /// hand-off to the next song costs no wait. Failures are quiet: preloading
  /// is best-effort, the real load happens in _driveSink anyway.
  void _preload(PlayerSnapshot s) {
    final client = _client;
    if (client == null || s.durationMs == 0) return;
    final position = s.positionMs;
    unawaited(() async {
      final steps = await _core.preloadPlan(s.durationMs, position);
      if (steps.isEmpty) return;
      final needed = steps
          .where((step) => step.atMs <= position + 500)
          .map((step) => step.queueOffset)
          .toSet();
      if (needed.isEmpty) return;
      for (final offset in needed) {
        final index = s.queueIndex + offset;
        if (index <= s.queueIndex || index >= s.queueLen) continue;
        final track = await _trackAt(index);
        if (track == null || _preloadedIds.contains(track.id)) continue;
        if (DownloadManager.instance.pathFor(track) != null) continue;
        final uri = await client.sourceFor(track);
        if (uri != null) {
          _preloadedIds.add(track.id);
          _resolved[track.id] = uri;
        }
      }
    }());
  }

  Future<Track?> _trackAt(int index) async {
    final tracks = await _core.queueTracks();
    return index < tracks.length ? tracks[index] : null;
  }

  /// Resolved stream URIs, kept for the next loads (the preload's cache).
  final _resolved = <String, Uri>{};

  /// The queue, position and history, written for the next start
  /// (FEATURES.md, "Queue persistence").
  Future<void> _persistSession() async {
    try {
      final json = await _core.saveSession();
      if (json.isNotEmpty) await AppStores.session.writeMap({'json': json});
    } on Object {
      // persisting is best-effort
    }
  }

  /// Restores a saved session at start: paused at its position.
  Future<void> restoreSession() async {
    final stored = await AppStores.session.read();
    final json = stored?['json'];
    if (json is! String || json.isEmpty) return;
    final ok = await _core.restoreSession(json);
    if (ok) {
      _loadedId = null;
      await _refresh();
      notifyListeners();
    }
  }

  Lyrics _lyrics = const Lyrics(lines: [], synced: false);
  Lyrics get lyrics => _lyrics;

  Track? get current => _snapshot.current;
  bool get playing => _snapshot.playing;

  Future<void> load(List<Track> tracks, {int startIndex = 0}) async {
    await _core.setQueue(tracks, startIndex);
    _loadedId = null;
    _resolved.clear();
    _preloadedIds.clear();
    await _refresh();
    if (_snapshot.playing) await _driveSink(true);
  }

  Future<void> togglePlay() async {
    final play = !_snapshot.playing;
    await _core.setPlaying(play);
    await _refresh();
    await _driveSink(play);
    _syncTicker();
  }

  /// Play without toggling — the media session's play control.
  Future<void> playNow() async {
    if (_snapshot.playing) return;
    await togglePlay();
  }

  /// Pause without toggling — an interruption (a call, headphones unplugged)
  /// and the media session's pause control.
  Future<void> pauseNow() async {
    if (!_snapshot.playing) return;
    await togglePlay();
  }

  /// The sink reported the current track's end: advance the queue state
  /// without reloading the next one, which a crossfade already started.
  Future<void> sinkEnded() async {
    await _core.skipNext();
    _loadedId = _snapshot.current?.id;
    await _refresh();
    _loadedId = _snapshot.current?.id;
    _preloadedIds.remove(_snapshot.current?.id);
    _handNextToSink();
    _syncTicker();
    notifyListeners();
  }

  /// The next track's resolved stream, for the sink's crossfade.
  Future<void> _handNextToSink() async {
    final sink = _sink;
    if (sink == null) return;
    final snapshot = _snapshot;
    final nextIndex = snapshot.queueIndex + 1;
    if (nextIndex >= snapshot.queueLen && snapshot.repeat != RepeatMode.all) {
      await sink.prepareNext(null);
      return;
    }
    final track = await _trackAt(nextIndex < snapshot.queueLen ? nextIndex : 0);
    if (track == null) {
      await sink.prepareNext(null);
      return;
    }
    final downloaded = DownloadManager.instance.pathFor(track);
    if (downloaded != null) {
      await sink.prepareNext(Uri.file(downloaded));
      return;
    }
    final uri = _resolved[track.id] ?? (await _sourceFor(track));
    await sink.prepareNext(uri);
  }

  Future<void> next() async {
    await _core.skipNext();
    await _refresh();
    if (_snapshot.playing) await _driveSink(true);
  }

  Future<void> previous() async {
    await _core.skipPrevious();
    await _refresh();
    if (_snapshot.playing) await _driveSink(true);
  }

  Future<void> seekTo(int positionMs) async {
    await _core.setPosition(positionMs);
    await _sink?.seek(Duration(milliseconds: positionMs));
    await _refresh();
  }

  Future<void> cycleRepeat() async {
    final next = switch (_snapshot.repeat) {
      RepeatMode.off => RepeatMode.all,
      RepeatMode.all => RepeatMode.one,
      RepeatMode.one => RepeatMode.off,
    };
    await _core.setRepeatMode(next);
    await _refresh();
  }

  Future<void> toggleShuffle() async {
    await _core.setShuffle(
      !_snapshot.shuffle,
      DateTime.now().millisecondsSinceEpoch & 0xffffffff,
    );
    await _refresh();
  }

  Future<void> playNext(Track track) => _core.playNext(track);

  Future<void> addToQueue(Track track) => _core.addToQueue(track);

  Future<List<Track>> upcoming([int max = 20]) => _core.upcoming(max);

  /// The whole queue in play order, for the queue screen.
  Future<List<Track>> queueTracks() => _core.queueTracks();

  /// Tapping a row in the queue.
  Future<void> playAt(int index) async {
    await _core.playAt(index);
    _loadedId = null;
    await _refresh();
    await _driveSink(true);
    _syncTicker();
  }

  Future<void> removeAt(int index) async {
    await _core.removeFromQueue(index);
    await _refresh();
    notifyListeners();
  }

  Future<void> moveInQueue(int from, int to) async {
    // ReorderableListView reports the target slot *before* the removal, so the
    // index has to be adjusted for a downward move.
    final target = from < to ? to - 1 : to;
    await _core.moveInQueue(from, target);
    await _refresh();
    notifyListeners();
  }

  Future<void> clearQueue() async {
    await _core.clearQueue();
    _loadedId = null;
    await _sink?.pause();
    await _refresh();
    _syncTicker();
    notifyListeners();
  }

  Future<void> setLyrics(String lrc) async {
    _lyrics = await _core.loadLyrics(lrc);
    notifyListeners();
  }

  /// Looks up lyrics for the current track through the priority list the
  /// settings hold (LRCLIB first by default, then KuGou, the two tokened
  /// sources, and the four token-less ones) and installs the first answer.
  /// False when there is no current track, no fetcher or no match.
  Future<bool> refreshLyrics() async {
    final track = _snapshot.current;
    final client = _lyricsClient;
    if (track == null || client == null) return false;
    final result = await client.lookup(track);
    if (result == null) return false;
    await setLyrics(result.lrc);
    return true;
  }

  /// A track's radio: the seed, then its watch-next queue from YouTube Music,
  /// loaded as one play order. Falls back to the seed alone offline.
  Future<void> startRadio(Track track) async {
    final related = await _client?.radio(track) ?? const <Track>[];
    final queue = [
      track,
      ...related.where((t) => t.id != track.id),
    ];
    await load(queue, startIndex: 0);
  }

  Future<void> _driveSink(bool play) async {
    final sink = _sink;
    if (sink == null) return;
    if (!play) {
      await sink.pause();
      return;
    }
    final track = _snapshot.current;
    if (track == null) return;
    if (_loadedId == track.id) {
      await sink.resume();
      return;
    }
    final uri = _resolved[track.id] ?? await _sourceFor(track);
    _preloadedIds.remove(track.id);
    if (uri == null) {
      // Nothing playable: say so through state instead of pretending to play.
      await _core.setPlaying(false);
      await _refresh();
      _syncTicker();
      return;
    }
    _loadedId = track.id;
    await sink.play(uri);
    unawaited(_handNextToSink());
  }

  Future<Uri?> _sourceFor(Track track) async {
    final local = track.localPath;
    if (local != null) return Uri.file(local);
    // A download or cached stream on disk plays from the file (offline too).
    final downloaded = DownloadManager.instance.pathFor(track);
    if (downloaded != null) return Uri.file(downloaded);
    // An extension's track: its plugin names the stream (getTrack → a
    // playable URL), with the plugin's network served on the way.
    if (track.id.startsWith('ext:')) {
      final extFormat = await ExtensionsController.instance.resolve(track);
      final extUrl = extFormat?.url;
      return extUrl == null ? null : Uri.tryParse(extUrl);
    }
    final uri = await _client?.sourceFor(track);
    if (uri == null) {
      DebugLog.instance.log('stream unresolved: ${track.title} (${track.provider})');
    }
    return uri;
  }

  Future<void> _refresh() async {
    final s = await _core.playerSnapshot();
    _trackListen(s);
    // Only notify when something actually changed: a 4Hz tick on a paused
    // player should cost nothing.
    if (s.positionMs != _snapshot.positionMs ||
        s.playing != _snapshot.playing ||
        s.current?.id != _snapshot.current?.id ||
        s.queueLen != _snapshot.queueLen ||
        s.queueIndex != _snapshot.queueIndex ||
        s.repeat != _snapshot.repeat ||
        s.shuffle != _snapshot.shuffle ||
        s.buffering != _snapshot.buffering) {
      _snapshot = s;
      notifyListeners();
    }
  }

  Future<void> _pollSleep() async {
    if (_sleep.mode == SleepMode.off) return;
    final s = _snapshot;
    final ended = s.durationMs > 0 && s.positionMs >= s.durationMs - 300;
    final check = await _core.sleepCheck(_now(), trackEnded: ended);
    await _sink?.setVolume(check.volume);
    if (!check.stop) return;
    _sleep = SleepTimerState.none;
    await _sink?.pause();
    // Back to full volume for the next time the user presses play.
    await _sink?.setVolume(1);
    await _refresh();
    _syncTicker();
    notifyListeners();
  }

  void _syncTicker() {
    _ticker?.cancel();
    if (!_snapshot.playing) return;
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      // The sink reports position into Rust; the snapshot is the single
      // source the UI reads either way.
      await _refresh();
      await _pollSleep();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _positionSub?.cancel();
    _sink?.dispose();
    _client?.close();
    _lyricsClient?.close();
    super.dispose();
  }
}
