/// Both of the site's themes as one semantic token set.
///
/// index.css maps primitives to semantics (`--surface`, `--text`, `--accent`)
/// and the night edition re-points the primitives, so every component follows
/// without being touched. `SoraTheme` is that indirection: widgets read
/// semantic roles, never `Palette.paper`.
library;

import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// Paper (light), the night edition, and Kintsugi (see DESIGN.md).
enum ThemeMode { light, night, kintsugi }

@immutable
class SoraColors {
  const SoraColors({
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceSunk,
    required this.text,
    required this.text2,
    required this.text3,
    required this.border,
    required this.borderStrong,
    required this.accent,
    required this.accentText,
    required this.accentWash,
    required this.ok,
    required this.focus,
    required this.shadowInk,
  });

  final Color surface;
  final Color surfaceRaised;
  final Color surfaceSunk;

  /// 15.8:1 on surface (light), 15.1:1 (night).
  final Color text;

  /// 10.4:1 / 10.9:1.
  final Color text2;

  /// Muted: 4.9:1 / 6.3:1 — still above 4.5:1, so it is usable for real text.
  final Color text3;

  final Color border;

  /// >=3:1 against the surface, for input and control outlines.
  final Color borderStrong;

  /// The mark. Fills and rules only — never as small text on the surface.
  final Color accent;

  /// Accent *as type*: 5.3:1 (light) / 7.4:1 (night).
  final Color accentText;

  final Color accentWash;
  final Color ok;
  final Color focus;

  /// The hard offset shadow, `--shadow-ink`.
  final Color shadowInk;

  static const light = SoraColors(
    surface: Palette.paper,
    surfaceRaised: Palette.card,
    surfaceSunk: Palette.paperDeep,
    text: Palette.ink,
    text2: Palette.inkSoft,
    text3: Palette.graphite,
    border: Palette.rule,
    borderStrong: Palette.ruleStrong,
    accent: Palette.vermilion,
    accentText: Palette.vermilionInk,
    accentWash: Palette.vermilionWash,
    ok: Palette.mossInk,
    focus: Palette.ink,
    shadowInk: Palette.ink,
  );

  static const night = SoraColors(
    surface: Palette.nightPaper,
    surfaceRaised: Palette.nightCard,
    surfaceSunk: Palette.nightPaperDeep,
    text: Palette.nightInk,
    text2: Palette.nightInkSoft,
    text3: Palette.nightGraphite,
    border: Palette.nightRule,
    borderStrong: Palette.nightRuleStrong,
    accent: Palette.vermilion,
    accentText: Palette.nightVermilionInk,
    accentWash: Palette.nightVermilionWash,
    ok: Palette.nightMossInk,
    focus: Palette.paper,
    shadowInk: Color(0xFF000000),
  );

  static const kintsugi = SoraColors(
    surface: KintsugiPalette.lacquer,
    surfaceRaised: KintsugiPalette.lacquerRaised,
    surfaceSunk: KintsugiPalette.lacquerSunk,
    text: KintsugiPalette.kaolin,
    text2: KintsugiPalette.kaolinSoft,
    text3: KintsugiPalette.agedGilt,
    border: KintsugiPalette.fracture,
    borderStrong: KintsugiPalette.mended,
    accent: KintsugiPalette.gold,
    accentText: KintsugiPalette.brightGold,
    accentWash: KintsugiPalette.goldWash,
    ok: KintsugiPalette.moss,
    focus: KintsugiPalette.brightGold,
    shadowInk: Color(0xFF000000),
  );

  static SoraColors forMode(ThemeMode mode) => switch (mode) {
        ThemeMode.light => light,
        ThemeMode.night => night,
        ThemeMode.kintsugi => kintsugi,
      };

  /// Interpolated so a theme change can be animated rather than cut.
  static SoraColors lerp(SoraColors a, SoraColors b, double t) => SoraColors(
        surface: Color.lerp(a.surface, b.surface, t)!,
        surfaceRaised: Color.lerp(a.surfaceRaised, b.surfaceRaised, t)!,
        surfaceSunk: Color.lerp(a.surfaceSunk, b.surfaceSunk, t)!,
        text: Color.lerp(a.text, b.text, t)!,
        text2: Color.lerp(a.text2, b.text2, t)!,
        text3: Color.lerp(a.text3, b.text3, t)!,
        border: Color.lerp(a.border, b.border, t)!,
        borderStrong: Color.lerp(a.borderStrong, b.borderStrong, t)!,
        accent: Color.lerp(a.accent, b.accent, t)!,
        accentText: Color.lerp(a.accentText, b.accentText, t)!,
        accentWash: Color.lerp(a.accentWash, b.accentWash, t)!,
        ok: Color.lerp(a.ok, b.ok, t)!,
        focus: Color.lerp(a.focus, b.focus, t)!,
        shadowInk: Color.lerp(a.shadowInk, b.shadowInk, t)!,
      );
}

/// The type scale. Sizes are the site's, in logical pixels.
@immutable
class SoraTypography {
  const SoraTypography(this._text);

  final Color _text;

  static const _display = 'InstrumentSerif';
  static const _sans = 'Geist';
  static const _mono = 'GeistMono';

  // Used when the bundled faces are missing, so text never falls back to
  // something the design did not choose.
  static const _serifFallback = ['Iowan Old Style', 'Times New Roman', 'Georgia', 'serif'];
  static const _sansFallback = ['system-ui', 'Segoe UI', 'Roboto', 'sans-serif'];
  static const _monoFallback = ['SFMono-Regular', 'Menlo', 'Consolas', 'monospace'];

  TextStyle get hero => TextStyle(
        fontFamily: _display,
        fontFamilyFallback: _serifFallback,
        fontSize: 64,
        height: 1.0,
        letterSpacing: -0.02 * 64,
        color: _text,
      );

  TextStyle get display => TextStyle(
        fontFamily: _display,
        fontFamilyFallback: _serifFallback,
        fontSize: 48,
        height: 1.04,
        letterSpacing: -0.015 * 48,
        color: _text,
      );

  TextStyle get page => TextStyle(
        fontFamily: _display,
        fontFamilyFallback: _serifFallback,
        fontSize: 34,
        height: 1.1,
        color: _text,
      );

  TextStyle get title => TextStyle(
        fontFamily: _display,
        fontFamilyFallback: _serifFallback,
        fontSize: 24,
        height: 1.2,
        color: _text,
      );

  TextStyle get lede => TextStyle(
        fontFamily: _sans,
        fontFamilyFallback: _sansFallback,
        fontSize: 19,
        height: 1.65,
        color: _text,
      );

  TextStyle get lg => TextStyle(
        fontFamily: _sans,
        fontFamilyFallback: _sansFallback,
        fontSize: 16,
        height: 1.5,
        color: _text,
      );

  TextStyle get md => TextStyle(
        fontFamily: _sans,
        fontFamilyFallback: _sansFallback,
        fontSize: 14,
        height: 1.55,
        color: _text,
      );

  TextStyle get sm => TextStyle(
        fontFamily: _sans,
        fontFamilyFallback: _sansFallback,
        fontSize: 13,
        height: 1.5,
        color: _text,
      );

  TextStyle get xs => TextStyle(
        fontFamily: _sans,
        fontFamilyFallback: _sansFallback,
        fontSize: 12,
        height: 1.45,
        color: _text,
      );

  /// `.kicker` — mono, 0.18em tracking, uppercase. Used sparingly: section
  /// leads and provider labels, not above every heading.
  TextStyle get kicker => TextStyle(
        fontFamily: _mono,
        fontFamilyFallback: _monoFallback,
        fontSize: 10.5,
        height: 1.4,
        letterSpacing: 0.18 * 10.5,
        color: _text,
      );

  /// Timecodes and durations. `.tabular` — figures must not jitter per frame.
  TextStyle get mono => TextStyle(
        fontFamily: _mono,
        fontFamilyFallback: _monoFallback,
        fontSize: 12,
        height: 1.45,
        color: _text,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

/// Inherited design system. `SoraTheme.of(context)`.
class SoraTheme extends InheritedWidget {
  SoraTheme({
    super.key,
    required this.colors,
    required this.mode,
    required this.reducedMotion,
    required super.child,
  }) : type = SoraTypography(colors.text);

  final SoraColors colors;
  final SoraTypography type;

  /// Which of the three styles is up. Pieces restyle by it — for instance the
  /// Kintsugi icon family (lib/ui/kintsugi_icons.dart) swaps wholesale.
  final ThemeMode mode;

  /// Mirrors `prefers-reduced-motion`. Every animated widget checks it.
  final bool reducedMotion;

  static SoraTheme of(BuildContext context) {
    final t = context.dependOnInheritedWidgetOfExactType<SoraTheme>();
    assert(t != null, 'No SoraTheme in context. Wrap the app in SoraApp.');
    return t!;
  }

  /// The theme, when one might not be there (an icon in a bare test tree).
  static SoraTheme? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SoraTheme>();

  /// A duration that collapses to zero under reduced motion, so callers do not
  /// each have to branch.
  Duration motion(Duration d) => reducedMotion ? Duration.zero : d;

  @override
  bool updateShouldNotify(SoraTheme oldWidget) =>
      oldWidget.colors != colors ||
      oldWidget.mode != mode ||
      oldWidget.reducedMotion != reducedMotion;
}
