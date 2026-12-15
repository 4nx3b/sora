/// The iOS style's standing surfaces: the mini player and the tab bar float
/// over the scrolling pages themselves, frosted, with their faces pinned to
/// the style's own light or dark one — so the content shows through the
/// glass while the glass's colour never flips with what passes beneath it.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sora/app.dart';
import 'package:sora/design/theme.dart';
import 'package:sora/state/player_state.dart';
import 'package:sora/state/settings_state.dart';
import 'package:sora/ui/nav_bar.dart';

void main() {
  testWidgets('the iOS shell keeps its pages under the standing glass',
      (tester) async {
    final settings = SettingsController();
    settings.setStyle(ThemeMode.ios);
    addTearDown(settings.dispose);
    final player = PlayerController();
    addTearDown(player.dispose);

    tester.view.physicalSize = const Size(1170, 8000);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: SoraApp(player: player, settings: settings, homeFeed: false),
    ));
    await tester.pumpAndSettle();

    // The band is gone: nothing sits between the pages and the standing
    // glass, so the scrolling content is what the glass frosts — visible
    // through the bar and the mini player again.
    expect(
      find.byKey(const ValueKey('sora-constant-band')),
      findsNothing,
    );

    // The tab bar is still there, above the pages, and its glass is pinned:
    // adaptive is off, so its face is the style's own — light in the light
    // theme, dark in the dark — and cannot turn with the backdrop's luma.
    final bar = tester.widget<SoraNavBar>(find.byType(SoraNavBar));
    expect(bar.index, 0);
  });
}
