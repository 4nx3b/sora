/// Transport behaviour as the UI sees it.
///
/// These run against the in-memory fallback core, which mirrors the Rust
/// engine's contract (`rust/src/api.rs`). The authoritative tests for the same
/// rules are in `rust/src/queue.rs`; these check the Dart controller agrees.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/models.dart';
import 'package:sora/state/player_state.dart';

List<Track> _tracks(int n) => [
      for (var i = 0; i < n; i++)
        Track(
          id: 't$i',
          title: 'Track $i',
          artist: 'Hana Oyama',
          durationMs: 180000,
          provider: 'sample',
        ),
    ];

void main() {
  late PlayerController player;

  setUp(() => player = PlayerController());
  tearDown(() => player.dispose());

  test('loading a queue starts on the chosen track', () async {
    await player.load(_tracks(3), startIndex: 1);
    expect(player.current?.id, 't1');
    expect(player.snapshot.queueLen, 3);
  });

  test('an empty queue has nothing playing', () async {
    await player.load(const []);
    expect(player.current, isNull);
    expect(player.snapshot.queueLen, 0);
  });

  test('next walks forward and stops at the end', () async {
    await player.load(_tracks(2));
    await player.next();
    expect(player.current?.id, 't1');
    await player.next();
    expect(player.current?.id, 't1', reason: 'repeat is off, so it holds');
  });

  test('previous restarts the track before stepping back', () async {
    await player.load(_tracks(2), startIndex: 1);
    await player.seekTo(9000);
    await player.previous();
    expect(player.current?.id, 't1');
    expect(player.snapshot.positionMs, 0);
    await player.previous();
    expect(player.current?.id, 't0');
  });

  test('repeat cycles off -> all -> one -> off', () async {
    await player.load(_tracks(2));
    expect(player.snapshot.repeat, RepeatMode.off);
    await player.cycleRepeat();
    expect(player.snapshot.repeat, RepeatMode.all);
    await player.cycleRepeat();
    expect(player.snapshot.repeat, RepeatMode.one);
    await player.cycleRepeat();
    expect(player.snapshot.repeat, RepeatMode.off);
  });

  test('play/pause toggles', () async {
    await player.load(_tracks(1));
    expect(player.playing, isFalse);
    await player.togglePlay();
    expect(player.playing, isTrue);
    await player.togglePlay();
    expect(player.playing, isFalse);
  });

  test('shuffle toggles and is reported', () async {
    await player.load(_tracks(4));
    expect(player.snapshot.shuffle, isFalse);
    await player.toggleShuffle();
    expect(player.snapshot.shuffle, isTrue);
  });

  test('progress is safe when the duration is unknown', () async {
    await player.load([
      const Track(
        id: 'live',
        title: 'Live set',
        artist: 'Tessellate',
        durationMs: 0,
        provider: 'sample',
      ),
    ]);
    expect(player.snapshot.progress, 0);
  });

  test('lyrics load through the core', () async {
    await player.setLyrics('[00:10.00]First light\n[00:20.00]Harbour wall\n');
    expect(player.lyrics.synced, isTrue);
    expect(player.lyrics.activeIndex(25000), 1);
  });
}
