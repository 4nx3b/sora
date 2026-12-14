/// The app shell: every destination must be reachable.
///
/// This is the test that was missing when the app could not get past the first
/// screen: the player was laid out inside the same bounded column as the nav
/// bar, which broke the bar's layout, and there was no Navigator for pushed
/// pages. Both only show up when the whole app is pumped, so that is what this
/// does.
///
/// Everything runs with reduced motion on: `Rise` then takes its end state
/// immediately instead of arming a staggered entrance timer, and the widget
/// tester fails any test that finishes with a timer still pending.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sora/app.dart';
import 'package:sora/state/player_state.dart';
import 'package:sora/state/settings_state.dart';

/// The shell under a reduced-motion MediaQuery.
Widget _app({PlayerController? player, SettingsController? settings}) =>
    MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: SoraApp(player: player, settings: settings),
    );

Future<void> _open(WidgetTester tester, {PlayerController? player, SettingsController? settings}) async {
  await tester.pumpWidget(_app(player: player, settings: settings));
  await tester.pumpAndSettle();
}

Future<void> _tapLabel(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label).first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the app builds without a layout error', (tester) async {
    await _open(tester);
    expect(tester.takeException(), isNull);
    expect(find.text('Sora'), findsWidgets);
  });

  testWidgets('every tab is reachable and shows its own screen',
      (tester) async {
    await _open(tester);

    // Home is first.
    expect(find.text('Back in rotation'), findsOneWidget);

    for (final (label, marker) in [
      ('Search', 'Song, artist or album'),
      ('Library', 'Library'),
      ('Settings', 'Settings'),
    ]) {
      await _tapLabel(tester, label);
      expect(tester.takeException(), isNull, reason: 'tapping $label threw');
      expect(
        find.text(marker),
        findsWidgets,
        reason: '$label did not show its screen',
      );
    }
  });

  testWidgets('settings can push a sub-page and come back', (tester) async {
    await _open(tester);
    await _tapLabel(tester, 'Settings');

    await tester.tap(find.text('Sources'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('YouTube Music'), findsOneWidget);

    await _tapLabel(tester, 'Back');
    expect(find.text('Sources'), findsWidgets);
  });

  testWidgets('the night theme can be switched on from settings',
      (tester) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);

    await _open(tester, settings: settings);
    await _tapLabel(tester, 'Settings');
    await _tapLabel(tester, 'Night edition');

    expect(settings.mode.name, 'night');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the queue page opens from settings', (tester) async {
    final player = PlayerController();
    addTearDown(player.dispose);

    await _open(tester, player: player);
    await _tapLabel(tester, 'Settings');

    await tester.tap(find.text('Play queue'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Play queue'), findsWidgets);
  });
}
