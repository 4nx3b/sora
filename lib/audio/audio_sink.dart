/// The platform audio output.
///
/// Rust decides what to play (queue, format, buffering targets); the sink only
/// plays a URI. It is an interface so the controller and its tests never touch
/// platform channels; the app passes [JustAudioSink].
library;

import 'dart:async';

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
}

class JustAudioSink implements AudioSink {
  // Created on first use, so constructing the app costs no decoder.
  AudioPlayer? _player;
  AudioPlayer get _p => _player ??= AudioPlayer();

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
}
