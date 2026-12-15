/// The iOS style's standing surfaces: the mini player and the tab bar float
/// over a constant band of the theme's own surface — never over the pages
/// — so their colour cannot follow what scrolls under them.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquidum/liquidum.dart' show GlassBackdrop;
import 'package:sora/app.dart';
import 'package:sora/design/theme.dart';
import 'package:sora/state/player_state.dart';
import 'package:sora/state/settings_state.dart';

void main() {
  testWidgets('the iOS shell carries the band as its one glass backdrop',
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

    // The constant band exists, in the theme's own surface colour, tall
    // enough to cover the zone the mini player and the nav bar sit in.
    final band = tester.widget<ColoredBox>(
      find.byKey(const ValueKey('sora-constant-band')),
    );
    expect(
      band.color,
      SoraColors.forMode(ThemeMode.ios, dark: settings.dark).surface,
    );
    final bandRect = tester.getRect(
      find.byKey(const ValueKey('sora-constant-band')),
    );
    expect(bandRect.bottom, tester.view.physicalSize.height /
        tester.view.devicePixelRatio);
    expect(bandRect.height, greaterThanOrEqualTo(kBottomInset));

    // The band is the glass's backdrop in the iOS style: the pages are not
    // wrapped in one, which is what stopped the standing glass sampling the
    // scrolling screen every 50ms. (The settings screen's preview card has
    // its own little one, so more than one can be in the tree — the band is
    // the one holding the key.)
    expect(
      find.ancestor(
        of: find.byKey(const ValueKey('sora-constant-band')),
        matching: find.byType(GlassBackdrop),
      ),
      findsOneWidget,
    );
  });
}
