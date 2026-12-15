/// The JSON shapes shared with rust/src/ffi.rs.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/codec.dart';
import 'package:sora/bridge/models.dart';

void main() {
  const track = Track(
    id: 'yt:abc',
    title: 'Harbour',
    artist: 'Mera Low',
    durationMs: 180000,
    provider: 'innertube',
    album: 'Tapes',
  );

  test('tracks round-trip with snake_case fields', () {
    final json = trackToJson(track);
    expect(json['duration_ms'], 180000);
    expect(json.containsKey('local_path'), isTrue);
    final back = trackFromJson(json);
    expect(back.id, track.id);
    expect(back.album, 'Tapes');
    expect(back.durationMs, 180000);
  });

  test('enums use serde external tagging', () {
    expect(repeatToJson(RepeatMode.one), 'One');
    expect(repeatFromJson('All'), RepeatMode.all);
    expect(qualityToJson(Quality.high), 'High');
    expect(sleepFromJson('Off').mode, SleepMode.off);
    expect(sleepFromJson('EndOfTrack').mode, SleepMode.endOfTrack);
    final at = sleepFromJson({
      'At': {'deadline_ms': 5000},
    });
    expect(at.mode, SleepMode.at);
    expect(at.deadlineMs, 5000);
  });

  test('snapshots, lyrics and requests decode', () {
    final s = snapshotFromJson({
      'current': trackToJson(track),
      'position_ms': 4000,
      'duration_ms': 180000,
      'playing': true,
      'buffering': false,
      'queue_len': 3,
      'queue_index': 1,
      'repeat': 'Off',
      'shuffle': false,
    });
    expect(s.current?.id, 'yt:abc');
    expect(s.positionMs, 4000);
    final l = lyricsFromJson({
      'lines': [
        {'at_ms': 1000, 'text': 'hello'},
      ],
      'synced': true,
    });
    expect(l.lines.single.atMs, 1000);
    final r = requestFromJson({
      'method': 'POST',
      'url': 'https://music.youtube.com/youtubei/v1/search',
      'headers': [
        {'name': 'Origin', 'value': 'https://music.youtube.com'},
      ],
      'body': '{}',
    })!;
    expect(r.headers.single.name, 'Origin');
    expect(tuningFromJson({'speed': 1.25, 'pitch_semitones': -1}).pitchSemitones, -1.0);
  });
}
