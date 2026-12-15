/// The bottom navigation: four destinations, outside the scroll area.
///
/// Paper keeps the frosted pill, with the current destination shown by
/// weight, an accent rule and `aria-current`'s Flutter equivalent
/// (`Semantics.selected`) — never colour alone. In the iOS style the bar is
/// UIKit's own floating Liquid Glass tab bar (liquidum's `GlassTabBar`):
/// the lens that lifts under the finger and slides across the tabs, and the
/// glass that follows the style's light or dark face. The bar's own glyphs
/// are SF Symbols 27 (flutter_sficon), as UIKit tints a plain icon: the bar
/// tints whatever it is given, so the symbol is handed to it directly.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_sficon/flutter_sficon.dart';
import 'package:liquidum/liquidum.dart';

import '../design/frost.dart';
import '../design/motion.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import 'icons.dart';
import 'icons_extra.dart' show SoraIconsExtra;

class SoraNavBar extends StatelessWidget {
  const SoraNavBar({
    super.key,
    required this.index,
    required this.onChanged,
    this.tabs = _allTabs,
  });

  final int index;
  final ValueChanged<int> onChanged;

  /// Which tabs the bar carries, as ids (FEATURES.md, "Nav bar layout
  /// editor"): the default four, or whatever the user left in the editor.
  final List<String> tabs;

  static const _allTabs = ['home', 'search', 'library', 'settings'];

  static final _byId = {
    'home': (SoraIcons.home, 'Home'),
    'search': (SoraIcons.search, 'Search'),
    'library': (SoraIcons.library, 'Library'),
    'settings': (SoraIconsExtra.settings, 'Settings'),
  };

  List<(SoraIconData, String)> get _items =>
      [for (final id in tabs) _byId[id]!].whereType<(SoraIconData, String)>().toList(growable: false);

  void _select(int i) {
    // Tapping the current tab re-selects it: the app pops that tab's stack.
    onChanged(i);
  }

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final gutter = Space.gutter(MediaQuery.sizeOf(context).width);

    if (theme.isIos) {
      return Padding(
        padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.x3),
        child: GlassTabBar(
          items: [
            for (final item in _items)
              GlassTabItem(
                // The iOS style's tab glyphs are SF Symbols 27
                // (flutter_sficon), as UIKit tints a plain icon: the bar
                // tints whatever it is given, so the symbol is handed to it
                // directly.
                icon: _tabIcon(context, item.$1),
                label: item.$2,
              ),
          ],
          selectedIndex: index,
          onSelected: _select,
          onReselected: (i) => _select(i),
          // The bar keeps the style's own face — light in the light theme,
          // dark in the dark — and never turns with what scrolls under it:
          // the adaptive sampling UIKit's bars use is what made the bar's
          // background flip light or dark as content passed beneath it. The
          // pages it floats over still frost through it, so the content
          // remains visible behind the bar.
          adaptive: false,
          brightness: theme.dark ? Brightness.dark : Brightness.light,
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 0, gutter, Space.x3),
      child: FrostPane(
        tier: FrostTier.header,
        borderRadius: Radii.pillAll,
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              for (var i = 0; i < _items.length; i++)
                Expanded(
                  child: _NavItem(
                    icon: _items[i].$1,
                    label: _items[i].$2,
                    selected: i == index,
                    onTap: () => onChanged(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabIcon(BuildContext context, SoraIconData icon) {
    // The bar tints a plain icon (as UIKit tints a template image), so the
    // SF Symbol 27 glyph is handed to it directly rather than drawn by
    // SoraIcon — the one place that bypasses SoraIcon's own tint logic.
    final glyph = iosGlyphFor(icon);
    return glyph != null ? SFIcon(glyph, fontSize: 24) : SoraIcon(icon, size: 24);
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final SoraIconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = SoraTheme.of(context);
    final c = theme.colors;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              onTap();
              return null;
            },
          ),
        },
        child: Builder(
          builder: (context) {
            final focused = Focus.of(context).hasFocus;
            return Pressable(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                // At least 56px (over the 44px touch minimum) and free to grow
                // with the system text scale instead of overflowing.
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(vertical: Space.x1),
                decoration: BoxDecoration(
                  borderRadius: Radii.pillAll,
                  border: focused
                      ? Border.all(color: c.focus, width: 2)
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SoraIcon(
                      icon,
                      size: 20,
                      color: selected ? c.text : c.text3,
                    ),
                    const SizedBox(height: Space.x1),
                    Text(
                      label,
                      style: theme.type.xs.copyWith(
                        color: selected ? c.text : c.text3,
                        fontWeight:
                            selected ? FontWeight.w600 : FontWeight.w400,
                      ),
                    ),
                    // The accent rule marks the current destination.
                    AnimatedContainer(
                      duration: theme.motion(Motion.d2),
                      curve: Motion.ease,
                      margin: const EdgeInsets.only(top: Space.x1),
                      height: 2,
                      width: selected ? 18 : 0,
                      color: c.accent,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
