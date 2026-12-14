/// The UI's view of playback.
///
/// One ValueNotifier for the whole snapshot rather than a notifier per field:
/// the player rebuilds from a single value, so a position tick costs one
/// comparison and one repaint of the bar, not a tree-wide rebuild.
///
/// The position ticker runs at 4Hz, not per frame. The seek bar interpolates
/// between ticks from its own animation, so it looks smooth at a sixteenth of
/// the bridge traffic.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../bridge/models.dart';
import '../bridge/sora_core.dart';

class PlayerController extends ChangeNotifier {
  PlayerController({SoraCore? core}) : _core = core ?? SoraCore.instance;

  final SoraCore _core;
  Timer? _ticker;

  PlayerSnapshot _snapshot = PlayerSnapshot.empty;
  PlayerSnapshot get snapshot => _snapshot;

  Lyrics _lyrics = const Lyrics(lines: [], synced: false);
  Lyrics get lyrics => _lyrics;

  Track? get current => _snapshot.current;
  bool get playing => _snapshot.playing;

  Future<void> load(List<Track> tracks, {int startIndex = 0}) async {
    await _core.setQueue(tracks, startIndex);
    await _refresh();
  }

  Future<void> togglePlay() async {
    await _core.setPlaying(!_snapshot.playing);
    await _refresh();
    _syncTicker();
  }

  Future<void> next() async {
    await _core.skipNext();
    await _refresh();
  }

  Future<void> previous() async {
    await _core.skipPrevious();
    await _refresh();
  }

  Future<void> seekTo(int positionMs) async {
    await _core.setPosition(positionMs);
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

  Future<void> setLyrics(String lrc) async {
    _lyrics = await _core.loadLyrics(lrc);
    notifyListeners();
  }

  Future<void> _refresh() async {
    final s = await _core.playerSnapshot();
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

  void _syncTicker() {
    _ticker?.cancel();
    if (!_snapshot.playing) return;
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) async {
      // The real build advances the position from the audio backend; the
      // snapshot is the single source the UI reads either way.
      await _refresh();
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
