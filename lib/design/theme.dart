/// The app's styles as one semantic token set.
///
/// Two styles are offered (Settings > Appearance): Paper, the drafting-paper
/// edition with its night face, and iOS, where every surface, bar, button and
/// sheet is Apple's Liquid Glass drawn by the liquidum package
/// (lib/design/ios_glass.dart). Widgets read semantic roles — never
/// `Palette.paper` — so both styles (and each style's light and dark face)
/// carry through every component without the components being touched.
library;

import 'package:flutter/widgets.dart';

import 'tokens.dart';

/// The two styles. Which one is up rides with the theme; a separate dark
/// flag selects each style's dark face (Paper's night edition, iOS's dark
/// greys), so dark mode is a real setting inside both styles rather than a
/// style of its own.
enum ThemeMode { paper, ios }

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

  /// The iOS style's light face: the system greys, with Liquid Glass
  /// (liquidum) floating over them for every raised surface. Glass is
  /// translucent by design, so `surfaceRaised` is only used where a
  /// component still wants an opaque fill behind it.
  static const ios = SoraColors(
    surface: IosPalette.systemBackground,
    surfaceRaised: IosPalette.secondaryBackground,
    surfaceSunk: IosPalette.tertiaryBackground,
    text: IosPalette.label,
    text2: IosPalette.secondaryLabel,
    text3: IosPalette.tertiaryLabel,
    border: IosPalette.separator,
    borderStrong: IosPalette.separator,
    accent: IosPalette.systemBlue,
    accentText: IosPalette.systemBlue,
    accentWash: Color(0x1E007AFF),
    ok: Color(0xFF34C759),
    focus: IosPalette.systemBlue,
    shadowInk: Color(0xFF000000),
  );

  /// The iOS style's dark face: the inverted system greys and system blue.
  static const iosDark = SoraColors(
    surface: IosPalette.darkBackground,
    surfaceRaised: IosPalette.darkSecondaryBackground,
    surfaceSunk: IosPalette.darkTertiaryBackground,
    text: IosPalette.darkLabel,
    text2: IosPalette.darkSecondaryLabel,
    text3: IosPalette.darkTertiaryLabel,
    border: IosPalette.darkSeparator,
    borderStrong: IosPalette.darkSeparator,
    accent: IosPalette.systemBlueDark,
    accentText: IosPalette.systemBlueDark,
    accentWash: Color(0x330A84FF),
    ok: Color(0xFF30D158),
    focus: IosPalette.systemBlueDark,
    shadowInk: Color(0xFF000000),
  );

  /// The palette for a style and its face. Paper's dark face is the old
  /// night edition; iOS's dark face is the inverted greys.
  static SoraColors forMode(ThemeMode mode, {required bool dark}) =>
      switch ((mode, dark)) {
        (ThemeMode.paper, false) => light,
        (ThemeMode.paper, true) => night,
        (ThemeMode.ios, false) => ios,
        (ThemeMode.ios, true) => iosDark,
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
  const SoraTypography(this._text, {this.systemFont = false, this.familyOverride});

  final Color _text;

  /// The user's font choice (Settings > Appearance > Font): one of the
  /// bundled families by name, or null for the design's own pairing.
  final String? familyOverride;

  /// In the iOS style the whole app is the platform's own font, as UIKit's
  /// is: no family is requested, so the system face is used.
  final bool systemFont;

  static const _display = 'InstrumentSerif';
  static const _sans = 'Geist';
  static const _mono = 'GeistMono';

  // Used when the bundled faces are missing, so text never falls back to
  // something the design did not choose.
  static const _serifFallback = ['Iowan Old Style', 'Times New Roman', 'Georgia', 'serif'];
  static const _sansFallback = ['system-ui', 'Segoe UI', 'Roboto', 'sans-serif'];
  static const _monoFallback = ['SFMono-Regular', 'Menlo', 'Consolas', 'monospace'];

  String? get _sansFamily => systemFont ? null : (familyOverride ?? _sans);
  List<String> get _sansFamilyFallback => systemFont ? const [] : _sansFallback;
  String? get _serifFamily => systemFont ? null : (familyOverride ?? _display);
  List<String> get _serifFamilyFallback => systemFont ? const [] : _serifFallback;
  String? get _monoFamily => systemFont ? null : (familyOverride ?? _mono);
  List<String> get _monoFamilyFallback => systemFont ? const [] : _monoFallback;

  TextStyle get hero => TextStyle(
        fontFamily: _serifFamily,
        fontFamilyFallback: _serifFamilyFallback,
        fontSize: 64,
        height: 1.0,
        letterSpacing: -0.02 * 64,
        color: _text,
      );

  TextStyle get display => TextStyle(
        fontFamily: _serifFamily,
        fontFamilyFallback: _serifFamilyFallback,
        fontSize: 48,
        height: 1.04,
        letterSpacing: -0.015 * 48,
        color: _text,
      );

  TextStyle get page => TextStyle(
        fontFamily: _serifFamily,
        fontFamilyFallback: _serifFamilyFallback,
        fontSize: 34,
        height: 1.1,
        color: _text,
      );

  TextStyle get title => TextStyle(
        fontFamily: _serifFamily,
        fontFamilyFallback: _serifFamilyFallback,
        fontSize: 24,
        height: 1.2,
        color: _text,
      );

  TextStyle get lede => TextStyle(
        fontFamily: _sansFamily,
        fontFamilyFallback: _sansFamilyFallback,
        fontSize: 19,
        height: 1.65,
        color: _text,
      );

  TextStyle get lg => TextStyle(
        fontFamily: _sansFamily,
        fontFamilyFallback: _sansFamilyFallback,
        fontSize: 16,
        height: 1.5,
        color: _text,
      );

  TextStyle get md => TextStyle(
        fontFamily: _sansFamily,
        fontFamilyFallback: _sansFamilyFallback,
        fontSize: 14,
        height: 1.55,
        color: _text,
      );

  TextStyle get sm => TextStyle(
        fontFamily: _sansFamily,
        fontFamilyFallback: _sansFamilyFallback,
        fontSize: 13,
        height: 1.5,
        color: _text,
      );

  TextStyle get xs => TextStyle(
        fontFamily: _sansFamily,
        fontFamilyFallback: _sansFamilyFallback,
        fontSize: 12,
        height: 1.45,
        color: _text,
      );

  /// `.kicker` — mono, 0.18em tracking, uppercase. Used sparingly: section
  /// leads and provider labels, not above every heading.
  TextStyle get kicker => TextStyle(
        fontFamily: _monoFamily,
        fontFamilyFallback: _monoFamilyFallback,
        fontSize: 10.5,
        height: 1.4,
        letterSpacing: 0.18 * 10.5,
        color: _text,
      );

  /// Timecodes and durations. `.tabular` — figures must not jitter per frame.
  TextStyle get mono => TextStyle(
        fontFamily: _monoFamily,
        fontFamilyFallback: _monoFamilyFallback,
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
    required this.dark,
    required this.reducedMotion,
    Color? tint,
    double tintStrength = 0.6,
    double radiusScale = 1.0,
    bool glow = true,
    String font = 'system',
    required super.child,
  })  : type = SoraTypography(
          colors.text,
          systemFont: mode == ThemeMode.ios,
          familyOverride:
              mode == ThemeMode.ios || font == 'system' ? null : font,
        ),
        glassTint = _resolvedGlassTint(tint, tintStrength),
        glassTintStrength = tintStrength,
        glassRadiusScale = radiusScale,
        glassGlow = glow;

  final SoraColors colors;
  final SoraTypography type;

  /// The tint the iOS style's Liquid Glass carries, as `Glass(tint:)` takes
  /// it: null is UIKit's untinted glass, a colour's alpha says how strongly
  /// it is laid on. Built from the user's tint colour and strength
  /// (Settings > Appearance > Liquid glass, lib/design/ios_glass.dart reads
  /// it from here) so every glass surface in the app follows one setting.
  final Color? glassTint;

  /// The user's tint strength before the tint colour resolved it (0–1). Kept
  /// so the settings screen can show what it set, without reconstructing it
  /// from the resolved tint.
  final double glassTintStrength;

  /// How round the iOS style's glass panels are, as a multiple of the
  /// radius each surface asks for (0.5–1.75).
  final double glassRadiusScale;

  /// Whether the iOS style's card surfaces carry the glow of Liquid Glass
  /// — the luminous rim and soft outer light the style's settings cards
  /// draw (Settings > Appearance > Liquid glass > Glow).
  final bool glassGlow;

  /// The tint `Glass` gets for a user's colour and strength: none while no
  /// colour is chosen, the colour at the strength's alpha otherwise.
  static Color? _resolvedGlassTint(Color? tint, double strength) {
    if (tint == null) return null;
    final alpha = strength.clamp(0.0, 1.0);
    return alpha <= 0 ? null : tint.withValues(alpha: alpha);
  }

  /// Which of the two styles is up. Pieces restyle by it — the iOS style
  /// swaps every icon to SF Symbols 27 (lib/ui/icons.dart) and the nav bar
  /// becomes a Liquid Glass tab bar.
  final ThemeMode mode;

  /// The dark face of whichever style is up (Paper's night edition, iOS's
  /// inverted greys). `colors` is already the resolved face.
  final bool dark;

  /// Mirrors `prefers-reduced-motion`. Every animated widget checks it.
  final bool reducedMotion;

  /// The style that asks for Liquid Glass everywhere.
  bool get isIos => mode == ThemeMode.ios;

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
      oldWidget.dark != dark ||
      oldWidget.reducedMotion != reducedMotion ||
      oldWidget.glassTint != glassTint ||
      oldWidget.glassRadiusScale != glassRadiusScale;
}
