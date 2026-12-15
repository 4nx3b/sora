/// The iOS style: Apple's Liquid Glass (the liquidum package) as the look of
/// the whole app — nav bar, mini player, sheets, dialogs, popovers, icons,
/// switches and segmented controls all become UIKit's own controls, exactly
/// as the package renders them on iOS 26.
///
/// This file is the bridge: one place where sora's semantic pieces map onto
/// liquidum's widgets, so every screen can ask for the iOS face of a control
/// with a single call and nothing else in the app reimplements glass.
///
/// Two rules from liquidum's own docs are enforced here, because they are the
/// difference between the style looking right and not:
///
/// * **Glass follows the system appearance by default, not the app's.** The
///   app can be light while the phone is dark (or the other way round), so a
///   glass left to itself takes the wrong face and the ink on it goes
///   unreadable. Every `Glass` this file creates is therefore pinned to the
///   style's own face (`brightness:`), and content that sits on glass the app
///   did not create — a sheet's, an alert's — is re-skinned by [IosSheetFace]
///   to the face that glass actually took, using `GlassBrightness`.
/// * **Glass must never sit under an `Opacity`, a `ShaderMask` or any other
///   save layer** — it has to paint into the root layer to read what is behind
///   it. The pieces that fade the mini player and the cards' sheen branch to
///   a glass-safe path when this style is up (lib/ui/player_sheet.dart,
///   lib/design/frost.dart).
///
/// The style is hardcoded, not layered over the frost: when
/// `SoraTheme.of(context).isIos` is up, these are what the app draws, in both
/// its light and dark faces. The user's Liquid Glass tuning — tint colour,
/// tint strength, corner scale — rides on `SoraTheme` and is applied here,
/// once, for every glass surface (Settings > Appearance > Liquid glass).
library;

import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart';

import 'theme.dart';

/// Whether the iOS style is up in this context.
bool iosStyleOf(BuildContext context) {
  final theme = SoraTheme.maybeOf(context);
  return theme != null && theme.isIos;
}

/// The face the style is showing, as `Glass(brightness:)` takes it.
Brightness _glassBrightness(BuildContext context) =>
    SoraTheme.of(context).dark ? Brightness.dark : Brightness.light;

// The SF Symbol for each of the app's icons lives in lib/ui/icons.dart,
// next to the icon set it replaces.

// ── surfaces ──

/// A glass panel in the iOS style, at the style's own rounded corners and
/// with the user's Liquid Glass tuning applied. The direct face of FrostPane
/// when the style is up.
class IosGlassPanel extends StatelessWidget {
  const IosGlassPanel({
    super.key,
    required this.child,
    this.radius = 14,
    this.padding = EdgeInsets.zero,
    this.tintOverride,
  });

  final Widget child;

  /// The corner radius the caller designed for, before the user's corner
  /// scale (Settings > Appearance > Liquid glass) is applied to it.
  final double radius;

  final EdgeInsets padding;

  /// A tint for this one panel that beats the user's setting; the live
  /// preview in the settings screen uses it to preview a tint before the
  /// setting is committed.
  final Color? tintOverride;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final r =
        (radius * theme.glassRadiusScale).clamp(0.0, 36.0);
    return Glass(
      radius: r,
      tint: tintOverride ?? theme.glassTint,
      // Pinned to the style's own face: glass left to itself follows the
      // *system* appearance, and the app's light face over the phone's dark
      // mode is exactly the unreadable combination this kills.
      brightness: _glassBrightness(context),
      child: Padding(padding: padding, child: child),
    );
  }
}

// ── sheets and dialogs ──

/// The iOS-style sheet: a Liquid Glass sheet with detents, as UIKit's sheet
/// presentation. Falls back to the caller's own route when the style is not
/// up. The content is wrapped in [IosSheetFace] so its ink follows the face
/// the sheet's own glass took — the sheet's glass is liquidum's, and it is
/// not the app's to pin.
Future<T?> showIosSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  List<GlassSheetDetent> detents = const [
    GlassSheetDetent.medium,
    GlassSheetDetent.large,
  ],
}) {
  return showGlassSheet<T>(
    context: context,
    detents: detents,
    builder: (context) => IosSheetFace(child: Builder(builder: builder)),
  );
}

/// The iOS-style alert: glass over the dimmed screen, actions side by side.
/// The alert's own title, message and actions are liquidum's — UIKit-styled,
/// so they are already legible on its glass — and the app only supplies text.
Future<void> showIosAlert(
  BuildContext context, {
  required String title,
  String? message,
  required List<({String label, bool destructive})> actions,
}) async {
  await showGlassAlert(
    context: context,
    title: title,
    message: message,
    actions: [
      for (final a in actions)
        GlassAlertAction(label: a.label, destructive: a.destructive),
      const GlassAlertAction(label: 'OK', cancel: true),
    ],
  );
}

/// A Liquid Glass popover pointing at [source]'s context, the popup face of
/// the iOS style. As with the sheets, the content follows the face the
/// popover's own glass took ([IosSheetFace]).
Future<T?> showIosPopover<T>({
  required BuildContext source,
  required WidgetBuilder builder,
}) {
  return showGlassPopover<T>(
    context: source,
    builder: (context) => IosSheetFace(child: Builder(builder: builder)),
  );
}

/// Re-skins [child] for the face of the glass it sits on.
///
/// A sheet's, alert's or popover's glass is drawn by liquidum, and by
/// UIKit's rule it takes the *system's* face — not the app's. The app can be
/// in its light face while the phone is in the dark one, and the sheet's
/// glass then comes up dark. Its content, however, was painted in the app's
/// light ink: black titles on dark glass, unreadable. `GlassBrightness`
/// reports the face the glass actually took (0 light, 1 dark, animated in
/// between), and this wrapper re-provides `SoraTheme` with the style's
/// *other* face while it disagrees — the whole sheet's type and colours flip
/// with the glass, so the popup stays legible whatever face it took.
///
/// Used for content on glass the app did not create; the glass this bridge
/// builds itself ([IosGlassPanel], the tab bar) is pinned to the style's face
/// instead, which makes this a no-op under it.
class IosSheetFace extends StatelessWidget {
  const IosSheetFace({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.maybeOf(context);
    if (theme == null || !theme.isIos) return child;
    return GlassBrightness(
      builder: (context, brightness, _) {
        final glassDark = brightness > 0.5;
        if (glassDark == theme.dark) return child;
        // The glass took the other face: re-skin to that face of the style.
        return SoraTheme(
          colors: SoraColors.forMode(theme.mode, dark: glassDark),
          mode: theme.mode,
          dark: glassDark,
          reducedMotion: theme.reducedMotion,
          child: child,
        );
      },
      child: child,
    );
  }
}

// ── the tab bar ──

/// The iOS style's bottom navigation: UIKit's floating Liquid Glass tab bar
/// with the lens that follows the finger, drawn by liquidum.
class IosTabBar extends StatelessWidget {
  const IosTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    this.onReselected,
  });

  final List<({Widget icon, Widget selectedIcon, String label})> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final ValueChanged<int>? onReselected;

  @override
  Widget build(BuildContext context) {
    return GlassTabBar(
      items: [
        for (final item in items)
          GlassTabItem(
            icon: item.icon,
            selectedIcon: item.selectedIcon,
            label: item.label,
          ),
      ],
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      onReselected: onReselected,
      // Dark mode here is the style's own face, not the system's: the glass
      // follows what the app shows.
      brightness:
          SoraTheme.of(context).dark ? Brightness.dark : Brightness.light,
    );
  }
}

// ── small pieces ──

/// A glass capsule to wrap one row of controls (the player's transport row,
/// the header buttons), so neighbouring glass melts into one, as UIKit's
/// grouped bars do.
class IosGlassRow extends StatelessWidget {
  const IosGlassRow({super.key, required this.child, this.spacing = 6});

  final Widget child;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return GlassGroup(spacing: spacing * 4, child: child);
  }
}
