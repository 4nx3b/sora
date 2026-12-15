/// JSON codecs for the native core (`rust/src/ffi.rs`).
///
/// Field names are the Rust struct fields (snake_case) and enums use serde's
/// default external tagging, so these must change together with
/// `rust/src/models.rs`, `session.rs`, `stream.rs`, `lyrics.rs` and `api.rs`.
library;

import 'models.dart';

int _int(Object? v) => (v as num).toInt();
int? _intOrNull(Object? v) => v == null ? null : (v as num).toInt();
double _double(Object? v) => (v as num).toDouble();
Map<String, Object?> _map(Object? v) =>
    (v as Map<Object?, Object?>).cast<String, Object?>();
List<Object?> _list(Object? v) => v == null ? const [] : v as List<Object?>;

Map<String, Object?> trackToJson(Track t) => {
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

Track trackFromJson(Object? v) {
  final m = _map(v);
  return Track(
    id: m['id'] as String,
    title: m['title'] as String,
    artist: m['artist'] as String,
    album: m['album'] as String?,
    durationMs: _int(m['duration_ms']),
    artworkUrl: m['artwork_url'] as String?,
    provider: m['provider'] as String,
    explicit: (m['explicit'] as bool?) ?? false,
    localPath: m['local_path'] as String?,
  );
}

Track? trackOrNull(Object? v) => v == null ? null : trackFromJson(v);

List<Track> tracksFromJson(Object? v) =>
    _list(v).map(trackFromJson).toList(growable: false);

List<String> stringsFromJson(Object? v) =>
    _list(v).map((e) => e as String).toList(growable: false);

String repeatToJson(RepeatMode mode) => switch (mode) {
      RepeatMode.off => 'Off',
      RepeatMode.all => 'All',
      RepeatMode.one => 'One',
    };

RepeatMode repeatFromJson(Object? v) => switch (v) {
      'All' => RepeatMode.all,
      'One' => RepeatMode.one,
      _ => RepeatMode.off,
    };

String qualityToJson(Quality q) => switch (q) {
      Quality.low => 'Low',
      Quality.normal => 'Normal',
      Quality.high => 'High',
    };

PlayerSnapshot snapshotFromJson(Object? v) {
  final m = _map(v);
  return PlayerSnapshot(
    current: trackOrNull(m['current']),
    positionMs: _int(m['position_ms']),
    durationMs: _int(m['duration_ms']),
    playing: m['playing'] as bool,
    buffering: m['buffering'] as bool,
    queueLen: _int(m['queue_len']),
    queueIndex: _int(m['queue_index']),
    repeat: repeatFromJson(m['repeat']),
    shuffle: m['shuffle'] as bool,
  );
}

Lyrics lyricsFromJson(Object? v) {
  final m = _map(v);
  return Lyrics(
    lines: _list(m['lines']).map((e) {
      final l = _map(e);
      return LyricLine(atMs: _int(l['at_ms']), text: l['text'] as String);
    }).toList(growable: false),
    synced: (m['synced'] as bool?) ?? false,
  );
}

AudioFormat? formatFromJson(Object? v) {
  if (v == null) return null;
  final m = _map(v);
  return AudioFormat(
    itag: _int(m['itag']),
    mime: m['mime'] as String,
    bitrateBps: _int(m['bitrate_bps']),
    contentLength: _intOrNull(m['content_length']),
    url: m['url'] as String?,
  );
}

CoreRequest? requestFromJson(Object? v) {
  if (v == null) return null;
  final m = _map(v);
  return CoreRequest(
    method: m['method'] as String,
    url: m['url'] as String,
    headers: _list(m['headers']).map((e) {
      final h = _map(e);
      return CoreHeader(name: h['name'] as String, value: h['value'] as String);
    }).toList(growable: false),
    body: m['body'] as String?,
  );
}

HistoryEntry historyFromJson(Object? v) {
  final m = _map(v);
  return HistoryEntry(
    track: trackFromJson(m['track']),
    playedAtMs: _int(m['played_at_ms']),
  );
}

TrackPlays playsFromJson(Object? v) {
  final m = _map(v);
  return TrackPlays(track: trackFromJson(m['track']), plays: _int(m['plays']));
}

/// serde: `"Off"`, `"EndOfTrack"` or `{"At": {"deadline_ms": n}}`.
SleepTimerState sleepFromJson(Object? v) {
  if (v == 'EndOfTrack') return SleepTimerState.endOfTrack;
  if (v is Map<Object?, Object?> && v['At'] != null) {
    return SleepTimerState(
      mode: SleepMode.at,
      deadlineMs: _int(_map(v['At'])['deadline_ms']),
    );
  }
  return SleepTimerState.none;
}

SleepCheck sleepCheckFromJson(Object? v) {
  final m = _map(v);
  return SleepCheck(stop: m['stop'] as bool, volume: _double(m['volume']));
}

Tuning tuningFromJson(Object? v) {
  final m = _map(v);
  return Tuning(
    speed: _double(m['speed']),
    pitchSemitones: _double(m['pitch_semitones']),
  );
}
