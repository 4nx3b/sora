/// Design tokens, carried over from 4nx3b/Vercel-Website `src/index.css`.
///
/// The site defines its system as CSS custom properties; this is the same set
/// as Dart constants. Nothing in the UI may use a literal colour, size or
/// duration — it comes from here, so both themes stay in step.
library;

import 'package:flutter/widgets.dart';

/// Raw colour primitives. `@theme` block of index.css, verbatim.
abstract final class Palette {
  // ── light: warm drafting paper ──
  static const paper = Color(0xFFF3EFE6);
  static const paperDeep = Color(0xFFE9E3D5);
  static const card = Color(0xFFF8F5EE);
  static const composer = Color(0xFFFBF9F4);
  static const ink = Color(0xFF14130F);
  static const inkSoft = Color(0xFF3A372F);
  static const graphite = Color(0xFF6F6A5D);
  static const rule = Color(0xFFD8D0BF);
  static const ruleStrong = Color(0xFF8A8475);

  // ── the one mark ──
  static const vermilion = Color(0xFFFF4A1C);
  static const vermilionInk = Color(0xFFB8300C);
  static const vermilionDeep = Color(0xFFD93A10);
  static const vermilionWash = Color(0xFFFBE3D9);
  static const moss = Color(0xFF4F7A3A);
  static const mossInk = Color(0xFF3F6630);

  // ── night edition: re-pointed primitives, not an inversion ──
  static const nightPaper = Color(0xFF12110E);
  static const nightPaperDeep = Color(0xFF1B1A15);
  static const nightCard = Color(0xFF1F1D18);
  static const nightComposer = Color(0xFF23211B);
  static const nightInk = Color(0xFFF3EFE6);
  static const nightInkSoft = Color(0xFFD6D0C2);
  static const nightGraphite = Color(0xFFA39D8E);
  static const nightRule = Color(0xFF3A372F);
  static const nightRuleStrong = Color(0xFF6F6A5D);
  static const nightVermilionInk = Color(0xFFFF8A6B);
  static const nightVermilionWash = Color(0xFF3A1D14);
  static const nightMoss = Color(0xFF7FB35F);
  static const nightMossInk = Color(0xFF9BD17B);
}

/// 4px base, 8px rhythm. `--s-1` … `--s-10`.
abstract final class Space {
  static const x1 = 4.0;
  static const x2 = 8.0;
  static const x3 = 12.0;
  static const x4 = 16.0;
  static const x5 = 20.0;
  static const x6 = 24.0;
  static const x7 = 32.0;
  static const x8 = 40.0;
  static const x9 = 48.0;
  static const x10 = 64.0;

  /// `--gutter`: 20 on phones, 32 from the 768px breakpoint.
  static double gutter(double width) => width >= 768 ? x7 : x5;
  static const pageMax = 1240.0;
}

/// `--radius-*`.
abstract final class Radii {
  static const xs = Radius.circular(4);
  static const sm = Radius.circular(8);
  static const md = Radius.circular(10);
  static const lg = Radius.circular(14);
  static const xl = Radius.circular(18);
  static const pill = Radius.circular(999);

  static const xsAll = BorderRadius.all(xs);
  static const smAll = BorderRadius.all(sm);
  static const mdAll = BorderRadius.all(md);
  static const lgAll = BorderRadius.all(lg);
  static const xlAll = BorderRadius.all(xl);
  static const pillAll = BorderRadius.all(pill);
}

/// The motion ladder. One ease for everything that moves.
abstract final class Motion {
  /// `--ease-out: cubic-bezier(0.22, 1, 0.36, 1)`
  static const ease = Cubic(0.22, 1, 0.36, 1);

  /// `--ease-in`, for things leaving.
  static const easeIn = Cubic(0.5, 0, 0.75, 0);

  static const d1 = Duration(milliseconds: 120); // --dur-1, press feedback
  static const d2 = Duration(milliseconds: 180); // --dur-2
  static const d3 = Duration(milliseconds: 240); // --dur-3, hover/state
  static const swap = Duration(milliseconds: 400); // --dur-swap, sheets
  static const enter = Duration(milliseconds: 560); // --dur-enter
  static const reveal = Duration(milliseconds: 750); // --dur-reveal
  static const hero = Duration(milliseconds: 900); // --dur-hero

  /// `--stagger: 70ms`
  static const stagger = Duration(milliseconds: 70);

  /// `--rise-y`: how far a revealing element travels.
  static const riseY = 18.0;

  /// `--blur-in`: the focus-in blur on the site's reveals.
  static const blurIn = 8.0;
}

/// The three blur tiers. Blur is never free, so there are exactly three.
abstract final class Frost {
  /// Nav and app bar — the site's `.nav-frost` is 12px at 82% tint.
  static const header = 12.0;
  static const headerTint = 0.82;

  /// Player sheet, queue, dialogs.
  static const sheet = 28.0;
  static const sheetTint = 0.86;

  /// Full-screen player over artwork.
  static const veil = 40.0;
  static const veilTint = 0.72;

  /// The site's scrim behind an open sheet.
  static const scrim = 3.0;
}

/// iOS: the second style (Settings > Appearance). Apple's system greys under
/// Liquid Glass — the glass itself is drawn by liquidum, these are only the
/// page ground and the type that sits above and below it. The accent is
/// system blue, used the way iOS uses one: fills, links and the primary
/// control, never as a wash over large surfaces.
abstract final class IosPalette {
  // ── light: the system background ──
  static const systemBackground = Color(0xFFF2F2F7);
  static const secondaryBackground = Color(0xFFFFFFFF);
  static const tertiaryBackground = Color(0xFFE5E5EA);

  static const label = Color(0xFF000000);
  // 66% of the 3C3C43 ink — a notch above UIKit's 60% secondary label,
  // because the app also sets it at 10–13px on glass; UIKit can afford the
  // lighter mark at its sizes, the app's kickers and row captions cannot.
  static const secondaryLabel = Color(0xA83C3C43);
  // 40%: UIKit's own tertiary (30%) measured too faint over the style's
  // light glass for anything the app means the user to read.
  static const tertiaryLabel = Color(0x663C3C43);

  static const separator = Color(0x4C3C3C43);

  // ── the one mark ──
  static const systemBlue = Color(0xFF007AFF);
  static const systemBlueDark = Color(0xFF0A84FF);

  // ── dark: the same greys, inverted by the system ──
  static const darkBackground = Color(0xFF000000);
  static const darkSecondaryBackground = Color(0xFF1C1C1E);
  static const darkTertiaryBackground = Color(0xFF2C2C2E);

  static const darkLabel = Color(0xFFFFFFFF);
  static const darkSecondaryLabel = Color(0xA8EBEBF5);
  static const darkTertiaryLabel = Color(0x66EBEBF5);

  static const darkSeparator = Color(0x4C545458);
}
