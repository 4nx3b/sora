/// Dart twins of the rules in rust/src/session.rs. The Rust tests are the
/// authority; these check the fallback core and models agree with them.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/models.dart';
import 'package:sora/bridge/sora_core.dart';

Track _t(String id, [int durationMs = 1]) => Track(
      id: id,
      title: id,
      artist: 'Mera Low',
      durationMs: durationMs,
      provider: 'local',
    );

void main() {
  test('listen threshold follows the scrobbling rule', () {
    expect(listenThresholdMs(0), 30000);
    expect(listenThresholdMs(200000), 100000);
    expect(listenThresholdMs(1200000), 240000);
    expect(listenThresholdMs(20000), 20000);
  });

  test('timed sleep fades, then stops', () {
    final s = SleepTimerState.after(1000, 1);
    expect(s.remainingMs(1000), 60000);
    expect(s.check(1000, trackEnded: false).volume, 1);
    final fading = s.check(61000 - SleepTimerState.fadeMs ~/ 2, trackEnded: false);
    expect(fading.stop, isFalse);
    expect(fading.volume, closeTo(0.5, 1e-9));
    expect(s.check(61000, trackEnded: false).stop, isTrue);
    expect(SleepTimerState.after(0, 0).mode, SleepMode.off);
    expect(SleepTimerState.endOfTrack.check(5, trackEnded: true).stop, isTrue);
  });

  test('tuning clamps and maps pitch', () {
    final t = Tuning.clamped(9, -40);
    expect(t.speed, Tuning.speedMax);
    expect(t.pitchSemitones, -Tuning.pitchRange);
    expect(Tuning.clamped(double.nan, double.infinity).isNeutral, isTrue);
    expect(Tuning.clamped(1, 12).pitchFactor, closeTo(2, 1e-9));
  });

  test('history records past the threshold and folds quick repeats', () async {
    final core = SoraCore.instance;
    await core.clearHistory();
    expect(await core.recordListen(_t('a', 200000), 99999, 0), isFalse);
    expect(await core.recordListen(_t('a'), 30000, 0), isTrue);
    expect(await core.recordListen(_t('b'), 30000, 1000), isTrue);
    expect(await core.recordListen(_t('b'), 30000, 30000), isFalse);
    expect(await core.recordListen(_t('a'), 30000, 200000), isTrue);
    final ids = (await core.history(10)).map((e) => e.track.id).toList();
    expect(ids, ['a', 'b', 'a']);
    final top = await core.topTracks(5);
    expect(top.first.track.id, 'a');
    expect(top.first.plays, 2);
  });

  test('recent searches trim, dedupe case-insensitively and cap at 20', () async {
    final core = SoraCore.instance;
    await core.clearRecentSearches();
    await core.rememberSearch('  harbour ');
    await core.rememberSearch('');
    await core.rememberSearch('night ferry');
    await core.rememberSearch('HARBOUR');
    expect(await core.recentSearches(), ['HARBOUR', 'night ferry']);
    await core.forgetSearch('Night Ferry');
    expect(await core.recentSearches(), ['HARBOUR']);
    for (var i = 0; i < 40; i++) {
      await core.rememberSearch('q$i');
    }
    final list = await core.recentSearches();
    expect(list, hasLength(20));
    expect(list.first, 'q39');
  });

  test('sleep check spends the timer when it stops', () async {
    final core = SoraCore.instance;
    await core.setSleepTimerMinutes(1, 0);
    expect((await core.sleepCheck(60000, trackEnded: false)).stop, isTrue);
    expect((await core.sleepTimer()).mode, SleepMode.off);
  });
}
