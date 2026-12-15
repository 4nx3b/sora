/// The Dart twin of the Rust lyrics parser (`rust/src/lyrics.rs`).
///
/// The real app parses in Rust; this twin backs the fallback core and widget
/// tests, so it has to agree with Rust's behaviour case for case.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/models.dart';

void main() {
  group('LRC parsing', () {
    test('parses standard timestamps', () {
      final l = Lyrics.parseLrc('[00:12.00]First light\n[00:15.50]Harbour wall\n');
      expect(l.synced, isTrue);
      expect(l.lines.length, 2);
      expect(l.lines[0].atMs, 12000);
      expect(l.lines[1].atMs, 15500);
      expect(l.lines[1].text, 'Harbour wall');
    });

    test('skips metadata tags', () {
      final l = Lyrics.parseLrc('[ar:Hana Oyama]\n[ti:Night Ferry]\n[00:05.00]Hello\n');
      expect(l.lines.length, 1);
      expect(l.lines.first.text, 'Hello');
    });

    test('handles several timestamps on one line', () {
      final l = Lyrics.parseLrc('[00:10.00][01:10.00]Chorus\n');
      expect(l.lines.length, 2);
      expect(l.lines[0].atMs, 10000);
      expect(l.lines[1].atMs, 70000);
    });

    test('accepts colon hundredths and hours', () {
      expect(Lyrics.parseLrc('[00:12:30]x').lines.first.atMs, 12300);
      expect(Lyrics.parseLrc('[01:02:03.00]x').lines.first.atMs, 3723000);
    });

    test('plain text comes back unsynced and highlights nothing', () {
      final l = Lyrics.parseLrc('First light\nHarbour wall\n');
      expect(l.synced, isFalse);
      expect(l.lines.length, 2);
      expect(l.activeIndex(99000), isNull);
    });

    test('sorts out-of-order timestamps', () {
      final l = Lyrics.parseLrc('[00:20.00]Second\n[00:10.00]First\n');
      expect(l.lines.first.text, 'First');
    });

    test('empty input is empty, not an error', () {
      final l = Lyrics.parseLrc('');
      expect(l.lines, isEmpty);
      expect(l.activeIndex(0), isNull);
    });
  });

  group('active line lookup', () {
    final l = Lyrics.parseLrc('[00:10.00]A\n[00:20.00]B\n[00:30.00]C\n');

    test('nothing is active before the first line', () {
      expect(l.activeIndex(9999), isNull);
    });

    test('a line becomes active exactly on its timestamp', () {
      expect(l.activeIndex(10000), 0);
      expect(l.activeIndex(19999), 0);
      expect(l.activeIndex(20000), 1);
    });

    test('the last line holds past the end', () {
      expect(l.activeIndex(999999), 2);
    });
  });

  group('timecodes', () {
    test('format as m:ss and h:mm:ss', () {
      expect(formatDuration(0), '0:00');
      expect(formatDuration(9000), '0:09');
      expect(formatDuration(61000), '1:01');
      expect(formatDuration(3661000), '1:01:01');
    });

    test('round down to the second, matching Rust', () {
      expect(formatDuration(1999), '0:01');
    });
  });
}
