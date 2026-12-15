/// The iOS style: Apple's Liquid Glass (the liquidum package) as the look of
/// the whole app — nav bar, mini player, sheets, dialogs, popovers, icons,
/// switches and segmented controls all become UIKit's own controls, exactly
/// as the package renders them on iOS 26.
///
/// This file is the bridge: one place where sora's semantic pieces map onto
/// liquidum's widgets, so every screen can ask for the iOS face of a control
/// with a single call and nothing else in the app reimplements glass.
///
/// The style is hardcoded, not layered over the frost: when
/// `SoraTheme.of(context).isIos` is up, these are what the app draws, in both
/// its light and dark faces (liquidum adapts its glass to the appearance).
library;

import 'package:flutter/widgets.dart';
import 'package:liquidum/liquidum.dart';

import 'theme.dart';

/// Whether the iOS style is up in this context.
bool iosStyleOf(BuildContext context) {
  final theme = SoraTheme.maybeOf(context);
  return theme != null && theme.isIos;
}

// The Cupertino glyph for each of the app's icons lives in
// lib/ui/icons.dart, next to the icon set it replaces.

// ── surfaces ──

/// A glass panel in the iOS style, at UIKit's rounded corners. The direct
/// face of FrostPane when the style is up.
class IosGlassPanel extends StatelessWidget {
  const IosGlassPanel({
    super.key,
    required this.child,
    this.radius = 14,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double radius;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Glass(
      radius: radius,
      child: Padding(padding: padding, child: child),
    );
  }
}

// ── sheets and dialogs ──

/// The iOS-style sheet: a Liquid Glass sheet with detents, as UIKit's sheet
/// presentation. Falls back to the caller's own route when the style is not
/// up.
Future<T?> showIosSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  List<GlassSheetDetent> detents = const [
    GlassSheetDetent.medium,
    GlassSheetDetent.large,
  ],
}) {
  return showGlassSheet<T>(context: context, detents: detents, builder: builder);
}

/// The iOS-style alert: glass over the dimmed screen, actions side by side.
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
/// the iOS style.
Future<T?> showIosPopover<T>({
  required BuildContext source,
  required WidgetBuilder builder,
}) {
  return showGlassPopover<T>(context: source, builder: builder);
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
