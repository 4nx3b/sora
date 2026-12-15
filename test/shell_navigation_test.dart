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
///
/// `homeFeed` is off: the home screen's YouTube Music fetch would leave a
/// network request pending past the end of a test.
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
      child: SoraApp(player: player, settings: settings, homeFeed: false),
    );

Future<void> _open(WidgetTester tester, {PlayerController? player, SettingsController? settings}) async {
  // A tall phone (390 x 2667 logical). The default 800x600 surface leaves
  // home shelves and settings rows below the fold, and lazy lists never build
  // rows that are off screen, so the finders would match nothing.
  tester.view.physicalSize = const Size(1170, 8000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(player: player, settings: settings));
  await tester.pumpAndSettle();
}

Future<void> _tapLabel(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(label).first);
  await tester.pumpAndSettle();
}

/// Scroll a built widget into view before tapping it.
Future<void> _tapText(WidgetTester tester, String text) async {
  final target = find.text(text).first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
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

    // Home is first; its shelves are built on the tall test surface.
    expect(find.text('Back in rotation'), findsWidgets);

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

    await _tapText(tester, 'Sources');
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

    await _tapText(tester, 'Play queue');

    expect(tester.takeException(), isNull);
    expect(find.text('Play queue'), findsWidgets);
  });
}
