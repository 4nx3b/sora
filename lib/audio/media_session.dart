/// Background playback and the OS media session (FEATURES.md, "Background
/// playback + media notification"), and pausing on a phone call
/// ("Pause on call").
///
/// `audio_service` carries the lock-screen controls and notification; the
/// handler here bridges them to the existing `PlayerController` (the sink is
/// untouched — the service drives the same controller the UI does).
/// `audio_session` reports interruptions (a call) and the becoming-noisy
/// event (headphones unplugged), both pausing playback.
library;

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';

import '../state/player_state.dart';

/// The OS-side face of playback. One instance, attached in `main()`.
class SoraAudioHandler extends BaseAudioHandler {
  SoraAudioHandler(this._player);

  final PlayerController _player;

  /// Bridge the controller's state into the service's broadcast state: the
  /// media item follows the current track, the playback state the transport.
  Future<void> attach() async {
    _player.addListener(_broadcast);
    _broadcast();
  }

  void _broadcast() {
    final snapshot = _player.snapshot;
    final track = snapshot.current;
    if (track != null) {
      mediaItem.add(MediaItem(
        id: track.id,
        title: track.title,
        artist: track.artist,
        album: track.album,
        duration: snapshot.durationMs > 0
            ? Duration(milliseconds: snapshot.durationMs)
            : null,
      ));
    }
    playbackState.add(PlaybackState(
      playing: snapshot.playing,
      processingState: snapshot.buffering
          ? AudioProcessingState.buffering
          : AudioProcessingState.ready,
      updatePosition: Duration(milliseconds: snapshot.positionMs),
      bufferedPosition: Duration(milliseconds: snapshot.positionMs),
    ));
  }

  @override
  Future<void> play() async => _player.playNow();

  @override
  Future<void> pause() async => _player.pauseNow();

  @override
  Future<void> skipToNext() async => _player.next();

  @override
  Future<void> skipToPrevious() async => _player.previous();

  @override
  Future<void> seek(Duration position) async => _player.seekTo(position.inMilliseconds);

  @override
  Future<void> stop() async => _player.clearQueue();

  Future<void> detach() async {
    _player.removeListener(_broadcast);
  }
}

/// Start the service (called from `main()` before the first frame) and wire
/// the interruption events. Null when the platform cannot start it — the app
/// runs on without lock-screen controls, as it always could.
Future<SoraAudioHandler?> attachMediaServices(
  PlayerController player, {
  required bool Function() pauseOnCall,
}) async {
  SoraAudioHandler? handler;
  try {
    handler = await AudioService.init(
      builder: () => SoraAudioHandler(player),
      config: const AudioServiceConfig(
        androidStopForegroundOnPause: true,
        androidNotificationChannelName: 'Sora playback',
        androidNotificationChannelDescription: 'Playback controls',
      ),
    );
    await handler.attach();
  } on Object {
    return handler;
  }

  // Interruptions: a call (or another app taking audio focus) pauses; the
  // settings switch gates it (FEATURES.md, "Pause on call"). Unplugging
  // headphones pauses too, the way every player does.
  try {
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.music());
    session.interruptionEventStream.listen((event) {
      // A beginning interruption (a call) pauses while the setting allows it;
      // the end of one leaves playback paused for the user to resume.
      if (event.begin && pauseOnCall()) {
        player.pauseNow();
      }
    });
    session.becomingNoisyEventStream.listen((_) => player.pauseNow());
  } on Object {
    // No session on this platform; playback continues regardless.
  }
  return handler;
}
