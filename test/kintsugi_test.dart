/// The Kintsugi style's contrast, asserted rather than trusted (DESIGN.md),
/// and the glyph swap: every icon slot has a Kintsugi counterpart, so no
/// screen keeps a drafting glyph when the style turns over.
library;

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/design/theme.dart';
import 'package:sora/design/tokens.dart';
import 'package:sora/ui/icons.dart';
import 'package:sora/ui/icons_extra.dart';
import 'package:sora/ui/kintsugi_icons.dart';

double _ratio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const c = SoraColors.kintsugi;
  final surfaces = [c.surface, c.surfaceRaised, c.surfaceSunk];

  test('text roles clear 4.5:1 on every Kintsugi surface', () {
    for (final s in surfaces) {
      for (final t in [c.text, c.text2, c.text3, c.accentText]) {
        expect(_ratio(t, s), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('kaolin and aged paper lead their brackets (>=9:1)', () {
    for (final s in surfaces) {
      expect(_ratio(c.text, s), greaterThanOrEqualTo(12.0));
      expect(_ratio(c.text2, s), greaterThanOrEqualTo(9.0));
    }
  });

  test('control outlines and focus clear 3:1', () {
    for (final s in surfaces) {
      expect(_ratio(c.borderStrong, s), greaterThanOrEqualTo(3.0));
      expect(_ratio(c.focus, s), greaterThanOrEqualTo(3.0));
    }
  });

  test('the gold is a seam, not a glow: type still clears 4.5:1', () {
    expect(c.accent, isNotNull);
    expect(_ratio(c.accentText, c.surface), greaterThanOrEqualTo(4.5));
  });

  test('every mode maps to its own colours', () {
    expect(SoraColors.forMode(ThemeMode.light), same(SoraColors.light));
    expect(SoraColors.forMode(ThemeMode.night), same(SoraColors.night));
    expect(SoraColors.forMode(ThemeMode.kintsugi), same(SoraColors.kintsugi));
  });

  test('Kintsugi palette entries are the tokens the design names', () {
    expect(KintsugiPalette.lacquer, const Color(0xFF171208));
    expect(KintsugiPalette.kaolin, const Color(0xFFF0E8D8));
    expect(KintsugiPalette.gold, const Color(0xFFC99A3F));
  });

  group('the glyph set', () {
    // (slot, name) so a failure says which glyph is missing.
    final slots = <(SoraIconData, String)>[
      (SoraIcons.play, 'play'),
      (SoraIcons.pause, 'pause'),
      (SoraIcons.skipNext, 'skipNext'),
      (SoraIcons.skipPrevious, 'skipPrevious'),
      (SoraIcons.shuffle, 'shuffle'),
      (SoraIcons.repeat, 'repeat'),
      (SoraIcons.repeatOne, 'repeatOne'),
      (SoraIcons.search, 'search'),
      (SoraIcons.home, 'home'),
      (SoraIcons.library, 'library'),
      (SoraIcons.queue, 'queue'),
      (SoraIcons.close, 'close'),
      (SoraIcons.chevronLeft, 'chevronLeft'),
      (SoraIcons.chevronRight, 'chevronRight'),
      (SoraIcons.chevronDown, 'chevronDown'),
      (SoraIcons.downloaded, 'downloaded'),
      (SoraIcons.theme, 'theme'),
      (SoraIcons.lyrics, 'lyrics'),
      (SoraIconsExtra.settings, 'settings'),
      (SoraIconsExtra.artist, 'artist'),
      (SoraIconsExtra.album, 'album'),
      (SoraIconsExtra.download, 'download'),
      (SoraIconsExtra.storage, 'storage'),
      (SoraIconsExtra.providers, 'providers'),
      (SoraIconsExtra.info, 'info'),
      (SoraIconsExtra.history, 'history'),
      (SoraIconsExtra.heart, 'heart'),
      (SoraIconsExtra.playlist, 'playlist'),
      (SoraIconsExtra.arrowUp, 'arrowUp'),
      (SoraIconsExtra.more, 'more'),
    ];

    test('every icon slot has a Kintsugi counterpart', () {
      for (final (slot, name) in slots) {
        expect(kintsugiGlyphFor(slot), isNotNull,
            reason: 'no Kintsugi glyph for $name');
      }
    });

    test('each counterpart is a different glyph, not the same instance', () {
      for (final (slot, name) in slots) {
        expect(identical(kintsugiGlyphFor(slot), slot), isFalse,
            reason: 'Kintsugi glyph for $name is the drafting glyph');
      }
    });
  });
}
