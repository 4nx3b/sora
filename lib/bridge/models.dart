/// Mirrors of `rust/src/models.rs`. flutter_rust_bridge generates equivalents;
/// these hand-written twins keep the UI compiling (and testable) without the
/// native library, and document the contract in one place.
library;

import 'dart:math' as math;

enum RepeatMode { off, all, one }

enum Quality { low, normal, high }

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.durationMs,
    required this.provider,
    this.album,
    this.artworkUrl,
    this.explicit = false,
    this.localPath,
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final int durationMs;
  final String? artworkUrl;
  final String provider;
  final bool explicit;
  final String? localPath;

  bool get downloaded => localPath != null;

  String get durationLabel => formatDuration(durationMs);

  @override
  bool operator ==(Object other) => other is Track && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class Album {
  const Album({
    required this.id,
    required this.title,
    required this.artist,
    required this.trackCount,
    required this.provider,
    this.year,
    this.artworkUrl,
  });

  final String id;
  final String title;
  final String artist;
  final int? year;
  final String? artworkUrl;
  final int trackCount;
  final String provider;
}

class PlayerSnapshot {
  const PlayerSnapshot({
    required this.current,
    required this.positionMs,
    required this.durationMs,
    required this.playing,
    required this.buffering,
    required this.queueLen,
    required this.queueIndex,
    required this.repeat,
    required this.shuffle,
  });

  static const empty = PlayerSnapshot(
    current: null,
    positionMs: 0,
    durationMs: 0,
    playing: false,
    buffering: false,
    queueLen: 0,
    queueIndex: 0,
    repeat: RepeatMode.off,
    shuffle: false,
  );

  final Track? current;
  final int positionMs;
  final int durationMs;
  final bool playing;
  final bool buffering;
  final int queueLen;
  final int queueIndex;
  final RepeatMode repeat;
  final bool shuffle;

  /// 0–1 for the seek bar; safe when the duration is unknown.
  double get progress =>
      durationMs <= 0 ? 0 : (positionMs / durationMs).clamp(0.0, 1.0);
}

class LyricLine {
  const LyricLine({required this.atMs, required this.text});

  final int atMs;
  final String text;
}

class Lyrics {
  const Lyrics({required this.lines, required this.synced});

  final List<LyricLine> lines;
  final bool synced;

  bool get isEmpty => lines.isEmpty;

  /// Dart-side twin of the Rust parser, used by the fallback core and tests.
  /// The real app parses in Rust: see `lyrics.rs`.
  static Lyrics parseLrc(String src) {
    final lines = <LyricLine>[];
    var anyTimestamp = false;
    for (final raw in src.split('\n')) {
      var rest = raw.trim();
      if (rest.isEmpty) continue;
      final stamps = <int>[];
      while (rest.startsWith('[')) {
        final close = rest.indexOf(']');
        if (close < 0) break;
        final ms = _parseStamp(rest.substring(1, close));
        rest = rest.substring(close + 1).trimLeft();
        if (ms == null) {
          stamps.clear();
          break;
        }
        stamps.add(ms);
      }
      final text = rest.trim();
      if (stamps.isEmpty) {
        if (text.isNotEmpty) lines.add(LyricLine(atMs: 0, text: text));
      } else {
        anyTimestamp = true;
        for (final ms in stamps) {
          lines.add(LyricLine(atMs: ms, text: text));
        }
      }
    }
    if (anyTimestamp) {
      lines.sort((a, b) => a.atMs.compareTo(b.atMs));
    } else {
      lines.removeWhere((l) => l.text.isEmpty);
    }
    return Lyrics(lines: lines, synced: anyTimestamp);
  }

  static int? _parseStamp(String tag) {
    final parts = tag.split(RegExp(r'[:.]'));
    if (parts.length < 2 || parts.length > 4) return null;
    if (parts.any((p) => p.isEmpty || !RegExp(r'^\d+$').hasMatch(p))) return null;
    final n = parts.map(int.parse).toList();
    final int h, m, s, frac, digits;
    if (n.length == 2) {
      h = 0; m = n[0]; s = n[1]; frac = 0; digits = 0;
    } else if (n.length == 3) {
      h = 0; m = n[0]; s = n[1]; frac = n[2]; digits = parts[2].length;
    } else {
      h = n[0]; m = n[1]; s = n[2]; frac = n[3]; digits = parts[3].length;
    }
    final fracMs = switch (digits) { 0 => 0, 1 => frac * 100, 2 => frac * 10, _ => frac };
    return h * 3600000 + m * 60000 + s * 1000 + fracMs;
  }

  /// Which line is active at [positionMs]; null before the first.
  int? activeIndex(int positionMs) {
    if (!synced || lines.isEmpty || positionMs < lines.first.atMs) return null;
    var lo = 0, hi = lines.length;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      if (lines[mid].atMs <= positionMs) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo - 1;
  }
}

/// `m:ss`, or `h:mm:ss` past an hour.
String formatDuration(int ms) {
  final total = ms ~/ 1000;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

/// One request header (mirrors `HttpHeader` in rust/src/api.rs).
class CoreHeader {
  const CoreHeader({required this.name, required this.value});

  final String name;
  final String value;
}

/// A complete request built by Rust for the platform HTTP client to send
/// (mirrors `HttpRequest` in rust/src/api.rs).
class CoreRequest {
  const CoreRequest({
    required this.method,
    required this.url,
    required this.headers,
    this.body,
  });

  final String method;
  final String url;
  final List<CoreHeader> headers;
  final String? body;
}

/// A playable audio stream chosen by Rust (mirrors `AudioFormat`).
class AudioFormat {
  const AudioFormat({
    required this.itag,
    required this.mime,
    required this.bitrateBps,
    this.contentLength,
    this.url,
  });

  final int itag;
  final String mime;
  final int bitrateBps;
  final int? contentLength;
  final String? url;
}

// ── session (mirrors rust/src/session.rs) ───────────────────────────────

/// How long a track must play before it counts as a listen: half its length
/// or four minutes, whichever is shorter, never under 30 s (or the whole
/// track when it is shorter).
int listenThresholdMs(int durationMs) {
  if (durationMs <= 0) return 30000;
  final half = math.min(durationMs ~/ 2, 240000);
  final floor = math.min(durationMs, 30000);
  return math.max(half, floor);
}

class HistoryEntry {
  const HistoryEntry({required this.track, required this.playedAtMs});

  final Track track;
  final int playedAtMs;
}

class TrackPlays {
  const TrackPlays({required this.track, required this.plays});

  final Track track;
  final int plays;
}

class SleepCheck {
  const SleepCheck({required this.stop, required this.volume});

  final bool stop;

  /// 0-1, applied to the output volume.
  final double volume;
}

enum SleepMode { off, at, endOfTrack }

class SleepTimerState {
  const SleepTimerState({required this.mode, this.deadlineMs = 0});

  static const none = SleepTimerState(mode: SleepMode.off);
  static const endOfTrack = SleepTimerState(mode: SleepMode.endOfTrack);

  /// The last stretch of a timed sleep fades out instead of cutting.
  static const fadeMs = 10000;

  final SleepMode mode;
  final int deadlineMs;

  /// `minutes == 0` is off.
  factory SleepTimerState.after(int nowMs, int minutes) => minutes <= 0
      ? none
      : SleepTimerState(mode: SleepMode.at, deadlineMs: nowMs + minutes * 60000);

  int? remainingMs(int nowMs) =>
      mode == SleepMode.at ? math.max(0, deadlineMs - nowMs) : null;

  SleepCheck check(int nowMs, {required bool trackEnded}) => switch (mode) {
        SleepMode.off => const SleepCheck(stop: false, volume: 1),
        SleepMode.endOfTrack => SleepCheck(stop: trackEnded, volume: 1),
        SleepMode.at => _timed(math.max(0, deadlineMs - nowMs)),
      };

  static SleepCheck _timed(int left) => SleepCheck(
        stop: left == 0,
        volume: left >= fadeMs ? 1 : left / fadeMs,
      );
}

class Tuning {
  const Tuning({this.speed = 1.0, this.pitchSemitones = 0.0});

  static const speedMin = 0.25;
  static const speedMax = 3.0;
  static const pitchRange = 12.0;

  /// Clamped to what the player can do; NaN or infinity falls back to neutral.
  factory Tuning.clamped(double speed, double pitchSemitones) => Tuning(
        speed: speed.isFinite ? speed.clamp(speedMin, speedMax).toDouble() : 1.0,
        pitchSemitones: pitchSemitones.isFinite
            ? pitchSemitones.clamp(-pitchRange, pitchRange).toDouble()
            : 0.0,
      );

  final double speed;
  final double pitchSemitones;

  /// The multiplier the audio player takes.
  double get pitchFactor => math.pow(2, pitchSemitones / 12).toDouble();

  bool get isNeutral => speed == 1.0 && pitchSemitones == 0.0;
}

// ── the FEATURES.md backlog's models (rust/src/{preload,autoeq,analysis,
// lyrics_sources,tags}.rs) ───────────────────────────────────────────────

/// One planned pre-resolve: the queue offset (1 = the track after current)
/// and when, in milliseconds of the current track, to resolve it.
class PreloadStep {
  const PreloadStep({required this.queueOffset, required this.atMs});

  final int queueOffset;
  final int atMs;
}

/// One equalizer band: the ISO centre and the gain that landed on it.
class EqBand {
  const EqBand({required this.frequencyHz, required this.gainDb});

  final double frequencyHz;
  final double gainDb;
}

/// The Audio Lab's verdict on one piece of audio.
class AnalysisReport {
  const AnalysisReport({
    required this.integratedLufs,
    required this.truePeakDbtp,
    required this.spectrum,
    required this.channels,
    required this.sampleRate,
    required this.durationMs,
  });

  /// ITU-R BS.1770-4 gated integrated loudness, LUFS. Negative infinity is
  /// silence (the gates closed).
  final double integratedLufs;

  /// True-peak estimate, 4x oversampled, dBTP.
  final double truePeakDbtp;

  /// One 0-1 magnitude per octave band of [SPECTRUM_BANDS], normalized to the
  /// loudest band.
  final List<double> spectrum;

  /// The stream the numbers were measured on.
  final int channels;
  final int sampleRate;
  final int durationMs;

  /// The octave-band centres the spectrum reports (Hz).
  static const spectrumBands = [
    31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
  ];
}

/// A KuGou search hit: what its download call needs.
class KuGouCandidate {
  const KuGouCandidate({
    required this.id,
    required this.accessKey,
    required this.durationMs,
  });

  final String id;
  final String accessKey;
  final int durationMs;
}

/// A Genius search hit: the song id and its page URL.
class GeniusHit {
  const GeniusHit({
    required this.id,
    required this.title,
    required this.artist,
    required this.url,
  });

  final int id;
  final String title;
  final String artist;
  final String url;
}

/// A SimpMusic search hit: the video id its lyrics hang off.
class SimpMusicHit {
  const SimpMusicHit({
    required this.videoId,
    required this.title,
    required this.artist,
  });

  final String videoId;
  final String title;
  final String artist;
}

/// The tags an export writes (mirrors `VorbisComment` in rust/src/tags.rs).
class ExportTags {
  const ExportTags({this.title, this.artist, this.album});

  final String? title;
  final String? artist;
  final String? album;

  bool get isEmpty => title == null && artist == null && album == null;
}
