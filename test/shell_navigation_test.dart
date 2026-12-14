/// The app shell: every destination must be reachable.
///
/// This is the test that was missing when the app could not get past the first
/// screen: the player was laid out inside the same bounded column as the nav
/// bar, which broke the bar's layout, and there was no Navigator for pushed
/// pages. Both only show up when the whole app is pumped, so that is what this
/// does.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sora/app.dart';
import 'package:sora/state/player_state.dart';
import 'package:sora/state/settings_state.dart';

void main() {
  testWidgets('the app builds without a layout error', (tester) async {
    await tester.pumpWidget(const SoraApp());
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.text('Sora'), findsWidgets);
  });

  testWidgets('every tab is reachable and shows its own screen',
      (tester) async {
    await tester.pumpWidget(const SoraApp());
    await tester.pump(const Duration(milliseconds: 50));

    // Home is first.
    expect(find.text('Back in rotation'), findsOneWidget);

    for (final (label, marker) in [
      ('Search', 'Song, artist or album'),
      ('Library', 'Library'),
      ('Settings', 'Settings'),
    ]) {
      await tester.tap(find.bySemanticsLabel(label).first);
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.takeException(),
        isNull,
        reason: 'tapping $label threw',
      );
      expect(
        find.text(marker),
        findsWidgets,
        reason: '$label did not show its screen',
      );
    }
  });

  testWidgets('settings can push a sub-page and come back', (tester) async {
    await tester.pumpWidget(const SoraApp());
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.bySemanticsLabel('Settings').first);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Sources'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.takeException(), isNull);
    expect(find.text('YouTube Music'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Back').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Sources'), findsWidgets);
  });

  testWidgets('the night theme can be switched on from settings',
      (tester) async {
    final settings = SettingsController();
    addTearDown(settings.dispose);

    await tester.pumpWidget(SoraApp(settings: settings));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.bySemanticsLabel('Settings').first);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.bySemanticsLabel('Night edition').first);
    await tester.pump(const Duration(milliseconds: 300));

    expect(settings.mode.name, 'night');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the queue page opens from settings', (tester) async {
    final player = PlayerController();
    addTearDown(player.dispose);

    await tester.pumpWidget(SoraApp(player: player));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.bySemanticsLabel('Settings').first);
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Play queue'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
    // The shell loads the sample queue at startup, so rows are present.
    expect(find.text('Night Ferry'), findsWidgets);
  });
}
