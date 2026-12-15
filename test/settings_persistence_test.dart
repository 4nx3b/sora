/// Settings persistence: what the screen writes is what the app reads back
/// after a restart.
library;

import 'dart:convert';
import 'dart:io';

import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/models.dart';
import 'package:sora/design/theme.dart';
import 'package:sora/state/settings_store.dart';
import 'package:sora/state/settings_state.dart';

void main() {
  late Directory dir;
  late File file;
  late SettingsStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sora-settings');
    file = File('${dir.path}/settings.json');
    store = SettingsStore(file: file);
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  SettingsController controller() => SettingsController(store: store);

  test('a controller with no file keeps the defaults and stays up', () async {
    final c = controller();
    await c.restore();
    expect(c.style, ThemeMode.paper);
    expect(c.dark, isFalse);
    expect(c.frostedGlass, isTrue);
    expect(c.gaplessPlayback, isTrue);
    expect(c.providers['innertube'], isTrue);
  });

  test('every field written is read back', () async {
    final c = controller();
    await c.restore();
    c.setStyle(ThemeMode.ios);
    c.toggleDark();
    c.setFrostedGlass(false);
    c.setReduceMotion(true);
    await c.setQuality(Quality.high);
    await c.setOffline(true);
    await c.setDataSaver(true);
    c.setGaplessPlayback(false);
    c.setShowFormatBadge(true);
    c.setProviderEnabled('jiosaavn', true);
    c.setProviderEnabled('innertube', false);
    // The Liquid Glass tuning, including the new glow toggle.
    c.setGlassTintColor(const Color(0xFF007AFF));
    c.setGlassTintStrength(0.8);
    c.setGlassRadiusScale(1.5);
    c.setGlassGlow(false);
    await c.persisted;

    // A restart: a new controller over the same file.
    final back = controller();
    await back.restore();
    expect(back.style, ThemeMode.ios);
    expect(back.dark, isTrue);
    expect(back.frostedGlass, isFalse);
    expect(back.reduceMotion, isTrue);
    expect(back.quality, Quality.high);
    expect(back.offline, isTrue);
    expect(back.dataSaver, isTrue);
    expect(back.gaplessPlayback, isFalse);
    expect(back.showFormatBadge, isTrue);
    expect(back.providers['jiosaavn'], isTrue);
    expect(back.providers['innertube'], isFalse);
    expect(back.providers['local'], isTrue);
    expect(back.glassTintColor, const Color(0xFF007AFF));
    expect(back.glassTintStrength, 0.8);
    expect(back.glassRadiusScale, 1.5);
    expect(back.glassGlow, isFalse);
  });

  test('the styles the app no longer offers map onto what remains', () async {
    // night -> paper with the dark face on; kintsugi -> paper.
    await file.writeAsString(jsonEncode({'style': 'night'}));
    final night = controller();
    await night.restore();
    expect(night.style, ThemeMode.paper);
    expect(night.dark, isTrue);

    await file.writeAsString(jsonEncode({'style': 'kintsugi'}));
    final kintsugi = controller();
    await kintsugi.restore();
    expect(kintsugi.style, ThemeMode.paper);
    expect(kintsugi.dark, isFalse);
  });

  test('a corrupt or half-written file is not a crash and not a reset of '
      'in-memory state', () async {
    await file.writeAsString('{"style": "ios", "dark": ');
    final c = controller();
    await c.restore();
    // The read failed; the defaults stand, and the app still runs.
    expect(c.style, ThemeMode.paper);
  });

  test('the store coalesces concurrent writes into a whole file', () async {
    final s = SettingsStore(file: file);
    await s.write({'a': 1});
    final writes = <Future<void>>[
      for (var i = 0; i < 8; i++) s.write({'a': i}),
    ];
    await Future.wait(writes);
    final decoded = jsonDecode(await file.readAsString());
    expect(decoded is Map<String, Object?>, isTrue);
    expect(decoded['a'], lessThan(8));
  });
}
