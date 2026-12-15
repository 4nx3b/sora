/// The design system's own guarantees.
///
/// Contrast is part of the direction (DESIGN.md), so it is asserted rather than
/// trusted: if a token is ever re-pointed, these fail.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sora/design/theme.dart';
import 'package:sora/design/tokens.dart';

/// WCAG relative luminance.
double _luminance(Color c) {
  double channel(double v) {
    final s = v / 255.0;
    return s <= 0.04045 ? s / 12.92 : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel((c.r * 255).roundToDouble()) +
      0.7152 * channel((c.g * 255).roundToDouble()) +
      0.0722 * channel((c.b * 255).roundToDouble());
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final entry in {
    'light': SoraColors.light,
    'night': SoraColors.night,
  }.entries) {
    final name = entry.key;
    final c = entry.value;

    group('$name theme contrast', () {
      test('body text clears 4.5:1 on every surface', () {
        expect(_contrast(c.text, c.surface), greaterThanOrEqualTo(4.5));
        expect(_contrast(c.text, c.surfaceRaised), greaterThanOrEqualTo(4.5));
        expect(_contrast(c.text, c.surfaceSunk), greaterThanOrEqualTo(4.5));
      });

      test('secondary text clears 4.5:1', () {
        expect(_contrast(c.text2, c.surface), greaterThanOrEqualTo(4.5));
      });

      test('muted text clears 4.5:1 — it is real text, not decoration', () {
        expect(_contrast(c.text3, c.surface), greaterThanOrEqualTo(4.5));
      });

      test('accent used as type clears 4.5:1', () {
        expect(_contrast(c.accentText, c.surface), greaterThanOrEqualTo(4.5));
      });

      test('strong borders clear 3:1 for control outlines', () {
        expect(_contrast(c.borderStrong, c.surface), greaterThanOrEqualTo(3.0));
      });

      test('the focus ring is visible against the surface', () {
        expect(_contrast(c.focus, c.surface), greaterThanOrEqualTo(3.0));
      });

      test('ink on the vermilion fill clears 4.5:1', () {
        // Primary controls fill with the accent and set their label in ink.
        expect(_contrast(const Color(0xFF14130F), c.accent),
            greaterThanOrEqualTo(4.5));
      });
    });
  }

  group('tokens', () {
    test('spacing follows the 4px base', () {
      for (final v in [
        Space.x1, Space.x2, Space.x3, Space.x4,
        Space.x5, Space.x6, Space.x7, Space.x8,
        Space.x9, Space.x10,
      ]) {
        expect(v % 4, 0, reason: '$v is off the 4px scale');
      }
    });

    test('the gutter widens at the 768px breakpoint', () {
      expect(Space.gutter(390), 20);
      expect(Space.gutter(1024), 32);
    });

    test('one ease for everything that moves', () {
      expect(Motion.ease, const Cubic(0.22, 1, 0.36, 1));
    });

    test('the duration ladder rises', () {
      expect(Motion.d1 < Motion.d2, isTrue);
      expect(Motion.d2 < Motion.d3, isTrue);
      expect(Motion.d3 < Motion.swap, isTrue);
      expect(Motion.swap < Motion.enter, isTrue);
      expect(Motion.enter < Motion.reveal, isTrue);
      expect(Motion.reveal < Motion.hero, isTrue);
    });

    test('there are exactly three blur tiers, in order', () {
      expect(Frost.header < Frost.sheet, isTrue);
      expect(Frost.sheet < Frost.veil, isTrue);
    });
  });

  group('reduced motion', () {
    test('collapses any duration to zero', () {
      final reduced = SoraTheme(
        colors: SoraColors.light,
        mode: ThemeMode.paper,
        dark: false,
        reducedMotion: true,
        child: const SizedBox.shrink(),
      );
      expect(reduced.motion(Motion.hero), Duration.zero);

      final normal = SoraTheme(
        colors: SoraColors.light,
        mode: ThemeMode.paper,
        dark: false,
        reducedMotion: false,
        child: const SizedBox.shrink(),
      );
      expect(normal.motion(Motion.hero), Motion.hero);
    });
  });
}
