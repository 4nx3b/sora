/// What the settings screen writes and the app reads.
///
/// Deliberately small and in memory: this is the app's own preference state,
/// not a store. Persistence belongs behind the Rust core (it already owns the
/// cache budget and provider registry), so nothing here writes to disk.
///
/// The vocabulary follows sora-private's settings catalogue — app behaviour,
/// playback, now playing, customisation, storage, providers — reduced to the
/// settings this app actually has.
library;

import 'package:flutter/foundation.dart';

import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../design/theme.dart';

class SettingsController extends ChangeNotifier {
  SettingsController({SoraCore? core}) : _core = core ?? SoraCore.instance;

  final SoraCore _core;

  ThemeMode _mode = ThemeMode.light;
  ThemeMode get mode => _mode;

  bool _frostedGlass = true;
  bool get frostedGlass => _frostedGlass;

  /// The liquid-glass surface treatment (opt-in): squircle bevel, lit rim,
  /// specular arc, on top of the frost. Off by default; the flat frost is
  /// the design's own language and liquid glass is a second face for it.
  bool _liquidGlass = false;
  bool get liquidGlass => _liquidGlass;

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

  /// Provider id -> enabled. Mirrors `ProviderRegistry` in the core.
  final Map<String, bool> _providers = {
    'local': true,
    'innertube': true,
    'jiosaavn': false,
    'navidrome': false,
  };
  Map<String, bool> get providers => Map.unmodifiable(_providers);

  int _cacheUsedBytes = 0;
  int get cacheUsedBytes => _cacheUsedBytes;

  /// Night edition on/off; from Kintsugi it goes to night.
  void toggleTheme() {
    _mode = _mode == ThemeMode.night ? ThemeMode.light : ThemeMode.night;
    notifyListeners();
  }

  /// Paper, Night or Kintsugi (Settings > Appearance > Style).
  void setMode(ThemeMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
  }

  void setFrostedGlass(bool on) {
    _frostedGlass = on;
    notifyListeners();
  }

  void setLiquidGlass(bool on) {
    _liquidGlass = on;
    notifyListeners();
  }

  void setReduceMotion(bool on) {
    _reduceMotion = on;
    notifyListeners();
  }

  Future<void> setQuality(Quality q) async {
    _quality = q;
    notifyListeners();
    await _core.setQuality(q);
  }

  Future<void> setOffline(bool on) async {
    _offline = on;
    notifyListeners();
    await _core.setOffline(on);
  }

  /// Data saver is the quality ceiling in disguise: it pins streaming to low.
  Future<void> setDataSaver(bool on) async {
    _dataSaver = on;
    notifyListeners();
    await _core.setQuality(on ? Quality.low : _quality);
  }

  void setGaplessPlayback(bool on) {
    _gaplessPlayback = on;
    notifyListeners();
  }

  void setShowFormatBadge(bool on) {
    _showFormatBadge = on;
    notifyListeners();
  }

  void setProviderEnabled(String id, bool on) {
    if (!_providers.containsKey(id)) return;
    _providers[id] = on;
    notifyListeners();
  }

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
