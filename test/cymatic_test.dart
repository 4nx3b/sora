/// The Cymatic style's contrast, asserted rather than trusted (DESIGN.md).
library;

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/design/theme.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const c = SoraColors.cymatic;
  final surfaces = [c.surface, c.surfaceRaised, c.surfaceSunk];

  test('text roles clear 4.5:1 on every Cymatic surface', () {
    for (final s in surfaces) {
      for (final t in [c.text, c.text2, c.text3, c.accentText]) {
        expect(_ratio(t, s), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('control outlines and focus clear 3:1', () {
    for (final s in surfaces) {
      expect(_ratio(c.borderStrong, s), greaterThanOrEqualTo(3.0));
      expect(_ratio(c.focus, s), greaterThanOrEqualTo(3.0));
    }
  });

  test('every mode maps to its own colours', () {
    expect(SoraColors.forMode(ThemeMode.light), same(SoraColors.light));
    expect(SoraColors.forMode(ThemeMode.night), same(SoraColors.night));
    expect(SoraColors.forMode(ThemeMode.cymatic), same(SoraColors.cymatic));
  });
}
