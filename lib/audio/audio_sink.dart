/// The platform audio output.
///
/// Rust decides what to play (queue, format, buffering targets); the sink only
/// plays a URI. It is an interface so the controller and its tests never touch
/// platform channels; the app passes [JustAudioSink].
///
/// The backlog (FEATURES.md) added two things here:
///   * [CrossfadeSink] — two alternating `AudioPlayer`s, so the next track
///     can start under the fading current one (Settings > Playback >
///     Crossfade); with no crossfade it is a plain single player whose track
///     end the controller advances on.
///   * the equalizer gains ride the players (Android's platform session
///     applies them; other platforms ignore the call).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:just_audio/just_audio.dart';

abstract class AudioSink {
  Future<void> play(Uri uri, {Map<String, String>? headers});
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Stream<Duration> get position;

  /// Playback rate, 0.25-3.0 (clamped in Rust).
  Future<void> setSpeed(double speed);

  /// Pitch multiplier (2.0 is one octave up).
  Future<void> setPitch(double factor);

  /// 0-1; the sleep timer fades through this.
  Future<void> setVolume(double volume);
  Future<void> dispose();

  /// The next track's URI, for a crossfade (FEATURES.md, "Crossfade").
  /// Sinks that cannot crossfade ignore it.
  Future<void> prepareNext(Uri? uri) async {}

  /// True while a crossfade into the prepared next track is running.
  bool get advancing => false;

  /// The equalizer's band gains in dB, applied where the platform can.
  Future<void> setEqualizer(List<double> gains) async {}

  /// The platform equalizer's own bands (Android), or empty where there is
  /// none — the Audio Lab draws what is really here.
  Future<List<EqBandInfo>> equalizerBands() async => const [];

  /// One band's gain in dB, applied live.
  Future<void> setBandGain(int index, double gainDb) async {}
}

/// One platform equalizer band, as the Audio Lab needs it.
class EqBandInfo {
  const EqBandInfo({
    required this.index,
    required this.frequencyHz,
    required this.minDb,
    required this.maxDb,
  });

  final int index;
  final double frequencyHz;
  final double minDb;
  final double maxDb;

  String get label {
    final hz = frequencyHz.round();
    if (hz >= 1000) {
      return '${(hz / 1000).toStringAsFixed(hz >= 10000 ? 0 : 1)} kHz';
    }
    return '$hz Hz';
  }
}

/// The Android equalizer, or null where there is none (any other platform,
/// or tests): only Android ships one on the platform's audio session.
AndroidEqualizer? _maybeEqualizer() {
  if (defaultTargetPlatform != TargetPlatform.android || kIsWeb) return null;
  try {
    return AndroidEqualizer();
  } on Object {
    return null;
  }
}

class JustAudioSink implements AudioSink {
  // Created on first use, so constructing the app costs no decoder.
  AudioPlayer? _player;
  AndroidEqualizer? _equalizer;

  AudioPlayer get _p => _player ??= () {
        // The Android equalizer rides the player's audio session (the one
        // audio_session configures for the whole app).
        final equalizer = _maybeEqualizer();
        _equalizer = equalizer;
        return equalizer == null
            ? AudioPlayer()
            : AudioPlayer(
                audioPipeline:
                    AudioPipeline(androidAudioEffects: [equalizer]),
              );
      }();

  @override
  Future<void> play(Uri uri, {Map<String, String>? headers}) async {
    await _p.setAudioSource(AudioSource.uri(uri, headers: headers));
    // just_audio's play() completes only when playback stops, so don't await it.
    unawaited(_p.play());
  }

  @override
  Future<void> pause() async => _player?.pause();

  @override
  Future<void> resume() async {
    unawaited(_p.play());
  }

  @override
  Future<void> seek(Duration position) async => _player?.seek(position);

  @override
  Stream<Duration> get position => _p.positionStream;

  @override
  Future<void> setSpeed(double speed) => _p.setSpeed(speed);

  @override
  Future<void> setPitch(double factor) => _p.setPitch(factor);

  @override
  Future<void> setVolume(double volume) => _p.setVolume(volume);

  @override
  Future<void> dispose() async => _player?.dispose();

  @override
  Future<void> prepareNext(Uri? uri) async {}

  @override
  bool get advancing => false;

  @override
  Future<void> setEqualizer(List<double> gains) async {
    final bands = await equalizerBands();
    for (var i = 0; i < bands.length && i < gains.length; i++) {
      await setBandGain(i, gains[i]);
    }
  }

  @override
  Future<List<EqBandInfo>> equalizerBands() async {
    final equalizer = _equalizer;
    if (equalizer == null) return const [];
    final params = await equalizer.parameters;
    return [
      for (var i = 0; i < params.bands.length; i++)
        EqBandInfo(
          index: i,
          frequencyHz: params.bands[i].centerFrequency,
          minDb: params.minDecibels,
          maxDb: params.maxDecibels,
        ),
    ];
  }

  @override
  Future<void> setBandGain(int index, double gainDb) async {
    final equalizer = _equalizer;
    if (equalizer == null) return;
    final params = await equalizer.parameters;
    final band = params.bands[index];
    await band.setGain(gainDb.clamp(params.minDecibels, params.maxDecibels));
  }
}

/// The crossfade setting, pushed by the settings controller.
class CrossfadeSettings {
  static double seconds = 0;
}

/// Two players alternating: with a crossfade set, the next track starts on
/// the standby player while the current one fades out, then the players swap
/// and the controller is told the queue moved. With no crossfade the sink is
/// one player, and the controller advances on the track's completed event.
class CrossfadeSink implements AudioSink {
  /// Called once the current track is over — after the fade's swap, or at a
  /// hard cut when no crossfade is set. The controller advances the queue;
  /// with a fade it does not reload (the next track is already playing).
  /// Set after construction (the controller owns the sink).
  Future<void> Function() onEnded = () async {};

  final AndroidEqualizer? _equalizer = _maybeEqualizer();
  late final AudioPlayer _a = () {
    final equalizer = _equalizer;
    return equalizer == null
        ? AudioPlayer()
        : AudioPlayer(
            audioPipeline: AudioPipeline(androidAudioEffects: [equalizer]),
          );
  }();
  final AudioPlayer _b = AudioPlayer();
  bool _first = true;
  AudioPlayer get _active => _first ? _a : _b;
  AudioPlayer get _retiring => _first ? _b : _a;

  final _position = StreamController<Duration>.broadcast();
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _fadeTimer;
  Uri? _nextUri;
  bool _fading = false;
  bool _disposed = false;

  double get _crossfade => CrossfadeSettings.seconds;
  bool get _canFade => _crossfade >= 0.1;

  @override
  bool get advancing => _fading;

  @override
  Future<void> play(Uri uri, {Map<String, String>? headers}) async {
    _teardownFades();
    _nextUri = null;
    await _stop(_retiring);
    await _active.setAudioSource(AudioSource.uri(uri, headers: headers));
    _watch();
    unawaited(_active.play());
  }

  /// The next track's stream: loaded into the retiring player, played under
  /// the current one's fade when its last seconds run.
  @override
  Future<void> prepareNext(Uri? uri) async {
    _nextUri = uri;
    if (uri == null || !_canFade || _fading) return;
    await _retiring.setAudioSource(AudioSource.uri(uri));
    await _retiring.setVolume(0);
  }

  void _watch() {
    _positionSub?.cancel();
    _stateSub?.cancel();
    _positionSub = _active.positionStream.listen(
      (position) {
        _position.add(position);
        _maybeFade(position);
      },
      onError: (Object _) {},
      cancelOnError: false,
    );
    _stateSub = _active.playerStateStream.listen(
      (state) {
        // The hard cut: a completed track with nothing to fade into.
        if (state.processingState == ProcessingState.completed && !_fading) {
          onEnded();
        }
      },
      onError: (Object _) {},
      cancelOnError: false,
    );
  }

  Future<void> _maybeFade(Duration position) async {
    if (_disposed || _fading || !_canFade || _nextUri == null) return;
    final duration = _active.duration;
    if (duration == null || duration <= Duration.zero) return;
    final fade = Duration(milliseconds: (_crossfade * 1000).round());
    if (duration - position > fade) return;

    // The last stretch: the next track starts under the fading current one.
    // The swap makes the loaded next track the active player, silent, and
    // the retiring one fades from full volume down.
    _fading = true;
    _first = !_first;
    await _active.setVolume(0);
    unawaited(_active.play());
    _watch();

    const steps = 20;
    var step = 0;
    _fadeTimer = Timer.periodic(
      Duration(
        milliseconds: math.max(1, (_crossfade * 1000 / steps).round()),
      ),
      (timer) async {
        if (_disposed) {
          timer.cancel();
          return;
        }
        step++;
        final t = step / steps;
        try {
          await _active.setVolume(1 - t);
          await _retiring.setVolume(t);
        } on Object {
          timer.cancel();
          return;
        }
        if (step >= steps) {
          timer.cancel();
          await _stop(_retiring);
          _nextUri = null;
          _fading = false;
          await onEnded();
        }
      },
    );
  }

  Future<void> _stop(AudioPlayer player) async {
    try {
      await player.stop();
    } on Object {
      // stopping an idle player is a no-op that can also throw
    }
  }

  void _teardownFades() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    _fading = false;
  }

  @override
  Future<void> pause() async {
    await _active.pause();
    await _retiring.pause();
  }

  @override
  Future<void> resume() async => unawaited(_active.play());

  @override
  Future<void> seek(Duration position) async => _active.seek(position);

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Future<void> setSpeed(double speed) async {
    await _active.setSpeed(speed);
    await _retiring.setSpeed(speed);
  }

  @override
  Future<void> setPitch(double factor) async {
    await _active.setPitch(factor);
    await _retiring.setPitch(factor);
  }

  @override
  Future<void> setVolume(double volume) async {
    // The fade owns the volumes while it runs; otherwise this is the only
    // volume setter in play.
    if (!_fading) await _active.setVolume(volume);
  }

  @override
  Future<void> setEqualizer(List<double> gains) async {
    // The equalizer rides the audio session the app's players share; the
    // gains apply through the one attached to the first player.
    final bands = await equalizerBands();
    for (var i = 0; i < bands.length && i < gains.length; i++) {
      await setBandGain(i, gains[i]);
    }
  }

  @override
  Future<List<EqBandInfo>> equalizerBands() async {
    final equalizer = _equalizer;
    if (equalizer == null) return const [];
    final params = await equalizer.parameters;
    return [
      for (var i = 0; i < params.bands.length; i++)
        EqBandInfo(
          index: i,
          frequencyHz: params.bands[i].centerFrequency,
          minDb: params.minDecibels,
          maxDb: params.maxDecibels,
        ),
    ];
  }

  @override
  Future<void> setBandGain(int index, double gainDb) async {
    final equalizer = _equalizer;
    if (equalizer == null) return;
    final params = await equalizer.parameters;
    final band = params.bands[index];
    await band.setGain(gainDb.clamp(params.minDecibels, params.maxDecibels));
  }

  @override
  Future<void> dispose() async {
    _disposed = true;
    _teardownFades();
    _positionSub?.cancel();
    _stateSub?.cancel();
    await _position.close();
    await _a.dispose();
    await _b.dispose();
  }
}
