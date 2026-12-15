/// What the settings screen writes and the app reads.
///
/// Every field here persists: the controller writes the whole state to
/// `settings.json` in the documents folder on every change and reads it back
/// at start (lib/state/settings_store.dart), so nothing resets on a restart.
/// The vocabulary follows sora-private's settings catalogue — app behaviour,
/// playback, now playing, customisation, storage, providers — reduced to the
/// settings this app actually has.
library;

import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../design/theme.dart';
import 'settings_store.dart';

class SettingsController extends ChangeNotifier {
  SettingsController({SoraCore? core, SettingsStore? store})
      : _core = core ?? SoraCore.instance,
        _store = store ?? SettingsStore();

  final SoraCore _core;
  final SettingsStore _store;

  /// True once [restore] has run; until then the screen shows the defaults.
  bool _restored = false;

  ThemeMode _style = ThemeMode.paper;
  ThemeMode get style => _style;

  /// The dark face of whichever style is up. Dark mode is a real setting
  /// inside both styles, not a style of its own.
  bool _dark = false;
  bool get dark => _dark;

  /// The resolved theme pair the app builds from.
  ThemeMode get mode => _style;
  bool get darkMode => _dark;

  bool _frostedGlass = true;
  bool get frostedGlass => _frostedGlass;

  bool _reduceMotion = false;
  bool get reduceMotion => _reduceMotion;

  Quality _quality = Quality.normal;
  Quality get quality => _quality;

  bool _offline = false;
  bool get offline => _offline;

  bool _dataSaver = false;
  bool get dataSaver => _dataSaver;

  bool _gaplessPlayback = true;
  bool get gaplessPlayback => _gaplessPlayback;

  bool _showFormatBadge = false;
  bool get showFormatBadge => _showFormatBadge;

  // ── the iOS style's Liquid Glass tuning (Settings > Appearance > Liquid
  // glass); applied by lib/design/ios_glass.dart through SoraTheme. ──

  /// The tint colour of the iOS style's glass, or null for UIKit's own
  /// untinted glass (the default, and what a fresh install shows).
  Color? _glassTintColor;
  Color? get glassTintColor => _glassTintColor;

  /// How strongly the tint colour is laid on the glass, 0–1.
  double _glassTintStrength = 0.6;
  double get glassTintStrength => _glassTintStrength;

  /// The corner radius of the style's glass panels as a multiple of what
  /// each surface asks for. 1 leaves them as drawn.
  double _glassRadiusScale = 1.0;
  double get glassRadiusScale => _glassRadiusScale;

  /// Whether the style's card surfaces carry the glow of Liquid Glass — the
  /// luminous rim and soft outer light the settings cards draw. On by
  /// default; off is the plain flat card.
  bool _glassGlow = true;
  bool get glassGlow => _glassGlow;

  /// Provider id -> enabled. Mirrors `ProviderRegistry` in the core.
  Map<String, bool> _providers = {
    'local': true,
    'innertube': true,
    'jiosaavn': false,
    'navidrome': false,
  };
  Map<String, bool> get providers => Map.unmodifiable(_providers);

  int _cacheUsedBytes = 0;
  int get cacheUsedBytes => _cacheUsedBytes;

  // ── persistence ──

  /// Reads `settings.json` and applies it. Old files from versions with the
  /// night/kintsugi styles map onto the two styles that remain.
  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    final saved = await _store.read();
    if (saved.isNotEmpty) {
      final styleName = saved['style'] as String?;
      switch (styleName) {
        case 'paper':
          _style = ThemeMode.paper;
        case 'ios':
          _style = ThemeMode.ios;
        // The styles the app no longer offers, as it shipped them once.
        case 'night':
          _style = ThemeMode.paper;
          _dark = true;
        case 'kintsugi':
          _style = ThemeMode.paper;
        case null:
          break;
        default:
          break;
      }
      _dark = saved['dark'] is bool ? saved['dark']! as bool : _dark;
      if (saved['frostedGlass'] is bool) {
        _frostedGlass = saved['frostedGlass']! as bool;
      }
      if (saved['reduceMotion'] is bool) {
        _reduceMotion = saved['reduceMotion']! as bool;
      }
      Quality? quality;
      for (final q in Quality.values) {
        if (q.name == saved['quality']) {
          quality = q;
          break;
        }
      }
      if (quality != null) _quality = quality;
      if (saved['offline'] is bool) _offline = saved['offline']! as bool;
      if (saved['dataSaver'] is bool) _dataSaver = saved['dataSaver']! as bool;
      if (saved['gaplessPlayback'] is bool) {
        _gaplessPlayback = saved['gaplessPlayback']! as bool;
      }
      if (saved['showFormatBadge'] is bool) {
        _showFormatBadge = saved['showFormatBadge']! as bool;
      }
      final tintValue = saved['glassTint'];
      if (tintValue is int) {
        _glassTintColor = Color(tintValue);
      }
      if (saved['glassTintStrength'] is num) {
        _glassTintStrength = (saved['glassTintStrength']! as num).toDouble().clamp(0.0, 1.0);
      }
      if (saved['glassRadiusScale'] is num) {
        _glassRadiusScale = (saved['glassRadiusScale']! as num).toDouble().clamp(0.5, 1.75);
      }
      if (saved['glassGlow'] is bool) {
        _glassGlow = saved['glassGlow']! as bool;
      }
      final providers = saved['providers'];
      if (providers is Map<String, Object?>) {
        _providers = _providers.map(
          (id, _) => MapEntry(id, providers[id] is bool ? providers[id]! as bool : false),
        );
      }
    }
    notifyListeners();
  }

  /// The last write's future, so tests (and anyone else who cares) can await
  /// the file instead of racing it.
  Future<void> get persisted => _pending ?? Future<void>.value();
  Future<void>? _pending;

  Future<void> _save() => _pending = _store.write({
        'style': _style.name,
        'dark': _dark,
        'frostedGlass': _frostedGlass,
        'reduceMotion': _reduceMotion,
        'quality': _quality.name,
        'offline': _offline,
        'dataSaver': _dataSaver,
        'gaplessPlayback': _gaplessPlayback,
        'showFormatBadge': _showFormatBadge,
        'glassTint': _glassTintColor?.toARGB32(),
        'glassTintStrength': _glassTintStrength,
        'glassRadiusScale': _glassRadiusScale,
        'glassGlow': _glassGlow,
        'providers': _providers,
      });

  // ── appearance ──

  /// Dark mode on or off, within whichever style is up.
  void toggleDark() {
    _dark = !_dark;
    notifyListeners();
    _save();
  }

  /// Paper or iOS (Settings > Appearance > Style).
  void setStyle(ThemeMode mode) {
    if (_style == mode) return;
    _style = mode;
    notifyListeners();
    _save();
  }

  /// Kept under the old name for the screens that called it: the dark half
  /// of whichever style is up.
  void toggleTheme() => toggleDark();

  /// Kept under the old name: the style (or the dark face, when the night
  /// edition's own value arrives) the screen chose.
  void setMode(ThemeMode mode) {
    if (mode == ThemeMode.paper || mode == ThemeMode.ios) {
      setStyle(mode);
    }
  }

  void setFrostedGlass(bool on) {
    _frostedGlass = on;
    notifyListeners();
    _save();
  }

  void setReduceMotion(bool on) {
    _reduceMotion = on;
    notifyListeners();
    _save();
  }

  // ── the iOS style's Liquid Glass tuning ──

  /// The glass tint colour. Null puts the glass back to UIKit's own — the
  /// swatch row's "Default".
  void setGlassTintColor(Color? color) {
    if (_glassTintColor == color) return;
    _glassTintColor = color;
    notifyListeners();
    _save();
  }

  void setGlassTintStrength(double strength) {
    final s = strength.clamp(0.0, 1.0);
    if (_glassTintStrength == s) return;
    _glassTintStrength = s;
    notifyListeners();
    _save();
  }

  void setGlassRadiusScale(double scale) {
    final s = scale.clamp(0.5, 1.75);
    if (_glassRadiusScale == s) return;
    _glassRadiusScale = s;
    notifyListeners();
    _save();
  }

  /// The glow on the style's card surfaces (Settings > Appearance > Liquid
  /// glass > Glow).
  void setGlassGlow(bool on) {
    if (_glassGlow == on) return;
    _glassGlow = on;
    notifyListeners();
    _save();
  }

  // ── playback and network ──

  Future<void> setQuality(Quality q) async {
    _quality = q;
    notifyListeners();
    await _core.setQuality(q);
    _save();
  }

  Future<void> setOffline(bool on) async {
    _offline = on;
    notifyListeners();
    await _core.setOffline(on);
    _save();
  }

  /// Data saver is the quality ceiling in disguise: it pins streaming to low.
  Future<void> setDataSaver(bool on) async {
    _dataSaver = on;
    notifyListeners();
    await _core.setQuality(on ? Quality.low : _quality);
    _save();
  }

  void setGaplessPlayback(bool on) {
    _gaplessPlayback = on;
    notifyListeners();
    _save();
  }

  void setShowFormatBadge(bool on) {
    _showFormatBadge = on;
    notifyListeners();
    _save();
  }

  void setProviderEnabled(String id, bool on) {
    if (!_providers.containsKey(id)) return;
    _providers[id] = on;
    notifyListeners();
    _save();
  }

  // ── storage ──

  Future<void> refreshCacheUsage() async {
    _cacheUsedBytes = await _core.cacheUsedBytes();
    notifyListeners();
  }

  Future<void> clearCache() async {
    await _core.cacheClearUnpinned();
    await refreshCacheUsage();
  }
}

/// Bytes as a short human string: the storage rows show a size, not a number.
String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var value = bytes / 1024;
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value < 10 ? 1 : 0)} ${units[unit]}';
}
