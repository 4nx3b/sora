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

import '../audio/audio_sink.dart' show CrossfadeSettings;
import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../design/theme.dart';
import 'provider_config.dart';
import 'scrobble_state.dart';
import 'settings_store.dart';

class SettingsController extends ChangeNotifier {
  SettingsController({SoraCore? core, SettingsStore? store})
      : _core = core ?? SoraCore.instance,
        _store = store ?? SettingsStore();

  final SoraCore _core;
  final SettingsStore _store;

  /// True once [restore] has run; until then the screen shows the defaults.
  bool _restored = false;

  /// Whether [restore] finished — the launch path's own guardrail test
  /// reads it, and so can anything that waits for the real settings.
  bool get restored => _restored;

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

  /// The canvas-style video background in the player (FEATURES.md,
  /// "Canvas / artist video"): a real video-only stream, muted and looped.
  bool _canvas = false;
  bool get canvas => _canvas;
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

  // ── the FEATURES.md backlog ──

  /// The provider merge order, as ids (FEATURES.md "Provider order").
  List<String> _providerOrder = ['local', 'innertube', 'jiosaavn', 'navidrome', 'soundcloud'];
  List<String> get providerOrder => List.unmodifiable(_providerOrder);

  /// All lyric source ids, the default order among them. A saved order that
  /// predates a source gets the new ids appended at restore.
  static const knownLyricSourceIds = [
    'lrclib',
    'kugou',
    'musixmatch',
    'genius',
    'betterlyrics',
    'youlyplus',
    'simpmusic',
    'paxsenix',
  ];

  List<String> _lyricsSourceOrder = knownLyricSourceIds;
  List<String> get lyricsSourceOrder => List.unmodifiable(_lyricsSourceOrder);

  /// SoundCloud's public client id (its web token), when the user set one.
  String _soundcloudClientId = '';
  String get soundcloudClientId => _soundcloudClientId;

  /// The user's own Musixmatch and Genius tokens for lyrics.
  String _musixmatchToken = '';
  String get musixmatchToken => _musixmatchToken;
  String _geniusToken = '';
  String get geniusToken => _geniusToken;

  /// The Navidrome server's fields.
  String _navidromeUrl = '';
  String get navidromeUrl => _navidromeUrl;
  String _navidromeUser = '';
  String get navidromeUser => _navidromeUser;
  String _navidromePassword = '';
  String get navidromePassword => _navidromePassword;

  /// A proxy every request goes through (host:port).
  String _proxyUrl = '';
  String get proxyUrl => _proxyUrl;

  /// Scrobbling: on/off and the two services' own tokens.
  bool _scrobble = false;
  bool get scrobble => _scrobble;
  String _listenbrainzToken = '';
  String get listenbrainzToken => _listenbrainzToken;
  String _lastfmApiKey = '';
  String get lastfmApiKey => _lastfmApiKey;
  String _lastfmSecret = '';
  String get lastfmSecret => _lastfmSecret;
  String _lastfmSessionKey = '';
  String get lastfmSessionKey => _lastfmSessionKey;

  /// The Spotify import's own OAuth token.
  String _spotifyToken = '';
  String get spotifyToken => _spotifyToken;

  /// The Telegram bot: token and chat id to report to.
  String _telegramToken = '';
  String get telegramToken => _telegramToken;
  String _telegramChatId = '';
  String get telegramChatId => _telegramChatId;

  /// WebDAV backup: the server and credentials.
  String _webdavUrl = '';
  String get webdavUrl => _webdavUrl;
  String _webdavUser = '';
  String get webdavUser => _webdavUser;
  String _webdavPassword = '';
  String get webdavPassword => _webdavPassword;

  /// Crossfade seconds between tracks (0 is a hard cut).
  double _crossfadeSeconds = 0;
  double get crossfadeSeconds => _crossfadeSeconds;

  /// Whether playback pauses on a phone call (audio_session interruptions).
  bool _pauseOnCall = true;
  bool get pauseOnCall => _pauseOnCall;

  /// The equalizer's band gains in dB, or empty for off (the platform
  /// equalizer runs on Android).
  List<double> _equalizerGains = const [];
  List<double> get equalizerGains => List.unmodifiable(_equalizerGains);

  /// The font choice: 'system' or one of the bundled families.
  String _font = 'system';
  String get font => _font;

  /// The navigation bar's layout: tab ids in order, only the shown ones.
  List<String> _navTabs = ['home', 'search', 'library', 'settings'];
  List<String> get navTabs => List.unmodifiable(_navTabs);

  /// Security: do not record history at all.
  bool _incognito = false;
  bool get incognito => _incognito;

  /// Security: require the profile's passcode at launch.
  bool _lockOnLaunch = false;
  bool get lockOnLaunch => _lockOnLaunch;

  /// The onboarding wizard ran already.
  bool _onboarded = false;
  bool get onboarded => _onboarded;

  /// The home layout: shelf titles hidden by the editor.
  List<String> _hiddenShelves = const [];
  List<String> get hiddenShelves => List.unmodifiable(_hiddenShelves);

  /// Provider id -> enabled. Mirrors `ProviderRegistry` in the core.
  Map<String, bool> _providers = {
    'local': true,
    'innertube': true,
    'jiosaavn': false,
    'navidrome': false,
    'soundcloud': false,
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
      if (saved['canvas'] is bool) _canvas = saved['canvas']! as bool;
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
      _restoreBacklog(saved);
    }
    notifyListeners();
    // The core and the search flow learn what was restored — best-effort,
    // every one of them: restore() runs inside main()'s Future.wait, where
    // one thrown error meant runApp never ran and the app stayed on its
    // launch screen forever (the provider-order bridge did exactly that,
    // before the core took ids).
    await _pushRestoredToCore();
    _applyProviderConfig();
    _applyLiveConfig();
  }

  /// Nothing here may throw: the settings are already read; a core that
  /// refuses one call loses that one thing, not the launch.
  Future<void> _pushRestoredToCore() async {
    try {
      await _core.setSoundcloudClientId(_soundcloudClientId);
    } on Object {
      // the client id stays set in the settings only
    }
    try {
      await _core.setLyricsTokens(
        musixmatch: _musixmatchToken,
        genius: _geniusToken,
      );
    } on Object {
      // tokens stay set in the settings only
    }
    try {
      await _core.setProviderOrder(_providerOrder);
    } on Object {
      // the Dart-side ProviderConfig still orders every search
    }
  }

  /// The crossfade length and the scrobbling tokens, pushed to wherever
  /// playback reads them from.
  void _applyLiveConfig() {
    CrossfadeSettings.seconds = _crossfadeSeconds;
    ScrobbleConfig.configure(
      enabled: _scrobble,
      listenbrainzToken: _listenbrainzToken,
      lastfmApiKey: _lastfmApiKey,
      lastfmSecret: _lastfmSecret,
      lastfmSessionKey: _lastfmSessionKey,
    );
  }

  void _restoreBacklog(Map<String, Object?> saved) {
    if (saved['providerOrder'] is List<Object?>) {
      _providerOrder = [
        for (final id in saved['providerOrder'] as List<Object?>)
          if (id is String) id,
      ];
      if (_providerOrder.isEmpty) {
        _providerOrder = ['local', 'innertube', 'jiosaavn', 'navidrome', 'soundcloud'];
      }
    }
    if (saved['lyricsSourceOrder'] is List<Object?>) {
      // Unknown ids go, duplicates go, and the sources a saved order predates
      // get appended — otherwise an old order would hide the new sources.
      final known = {...knownLyricSourceIds};
      final kept = <String>[];
      for (final id in saved['lyricsSourceOrder'] as List<Object?>) {
        if (id is String && known.contains(id) && !kept.contains(id)) {
          kept.add(id);
        }
      }
      for (final id in knownLyricSourceIds) {
        if (!kept.contains(id)) kept.add(id);
      }
      _lyricsSourceOrder = kept;
    }
    _soundcloudClientId = saved['soundcloudClientId'] as String? ?? '';
    _musixmatchToken = saved['musixmatchToken'] as String? ?? '';
    _geniusToken = saved['geniusToken'] as String? ?? '';
    _navidromeUrl = saved['navidromeUrl'] as String? ?? '';
    _navidromeUser = saved['navidromeUser'] as String? ?? '';
    _navidromePassword = saved['navidromePassword'] as String? ?? '';
    _proxyUrl = saved['proxyUrl'] as String? ?? '';
    _scrobble = saved['scrobble'] is bool ? saved['scrobble']! as bool : false;
    _listenbrainzToken = saved['listenbrainzToken'] as String? ?? '';
    _lastfmApiKey = saved['lastfmApiKey'] as String? ?? '';
    _lastfmSecret = saved['lastfmSecret'] as String? ?? '';
    _lastfmSessionKey = saved['lastfmSessionKey'] as String? ?? '';
    _spotifyToken = saved['spotifyToken'] as String? ?? '';
    _telegramToken = saved['telegramToken'] as String? ?? '';
    _telegramChatId = saved['telegramChatId'] as String? ?? '';
    _webdavUrl = saved['webdavUrl'] as String? ?? '';
    _webdavUser = saved['webdavUser'] as String? ?? '';
    _webdavPassword = saved['webdavPassword'] as String? ?? '';
    if (saved['crossfadeSeconds'] is num) {
      _crossfadeSeconds = (saved['crossfadeSeconds']! as num).toDouble().clamp(0, 12);
    }
    if (saved['pauseOnCall'] is bool) _pauseOnCall = saved['pauseOnCall']! as bool;
    if (saved['equalizerGains'] is List<Object?>) {
      _equalizerGains = [
        for (final g in saved['equalizerGains']! as List<Object?>)
          if (g is num) g.toDouble(),
      ];
    }
    _font = saved['font'] as String? ?? 'system';
    if (saved['navTabs'] is List<Object?>) {
      _navTabs = [
        for (final t in saved['navTabs']! as List<Object?>)
          if (t is String) t,
      ];
    }
    if (saved['incognito'] is bool) _incognito = saved['incognito']! as bool;
    if (saved['lockOnLaunch'] is bool) _lockOnLaunch = saved['lockOnLaunch']! as bool;
    if (saved['onboarded'] is bool) _onboarded = saved['onboarded']! as bool;
    if (saved['hiddenShelves'] is List<Object?>) {
      _hiddenShelves = [
        for (final h in saved['hiddenShelves']! as List<Object?>)
          if (h is String) h,
      ];
    }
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
        'canvas': _canvas,
        'showFormatBadge': _showFormatBadge,
        'glassTint': _glassTintColor?.toARGB32(),
        'glassTintStrength': _glassTintStrength,
        'glassRadiusScale': _glassRadiusScale,
        'glassGlow': _glassGlow,
        'providers': _providers,
        'providerOrder': _providerOrder,
        'lyricsSourceOrder': _lyricsSourceOrder,
        'soundcloudClientId': _soundcloudClientId,
        'musixmatchToken': _musixmatchToken,
        'geniusToken': _geniusToken,
        'navidromeUrl': _navidromeUrl,
        'navidromeUser': _navidromeUser,
        'navidromePassword': _navidromePassword,
        'proxyUrl': _proxyUrl,
        'scrobble': _scrobble,
        'listenbrainzToken': _listenbrainzToken,
        'lastfmApiKey': _lastfmApiKey,
        'lastfmSecret': _lastfmSecret,
        'lastfmSessionKey': _lastfmSessionKey,
        'spotifyToken': _spotifyToken,
        'telegramToken': _telegramToken,
        'telegramChatId': _telegramChatId,
        'webdavUrl': _webdavUrl,
        'webdavUser': _webdavUser,
        'webdavPassword': _webdavPassword,
        'crossfadeSeconds': _crossfadeSeconds,
        'pauseOnCall': _pauseOnCall,
        'equalizerGains': _equalizerGains,
        'font': _font,
        'navTabs': _navTabs,
        'incognito': _incognito,
        'lockOnLaunch': _lockOnLaunch,
        'onboarded': _onboarded,
        'hiddenShelves': _hiddenShelves,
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

  void setCanvas(bool on) {
    _canvas = on;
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
    _applyProviderConfig();
    _save();
  }

  // ── the backlog's setters ──

  /// The provider merge order; also pushes it into the core's registry.
  Future<void> setProviderOrder(List<String> order) async {
    _providerOrder = order.toSet().toList();
    notifyListeners();
    await _core.setProviderOrder(_providerOrder);
    _applyProviderConfig();
    _save();
  }

  void setLyricsSourceOrder(List<String> order) {
    // The sheet can only move ids it shows, but a stray or unknown id would
    // make the lyrics fetcher skip silently — keep it to the known set.
    final known = {...knownLyricSourceIds};
    final seen = <String>{};
    final kept = <String>[];
    for (final id in order) {
      if (known.contains(id) && seen.add(id)) kept.add(id);
    }
    _lyricsSourceOrder = kept;
    notifyListeners();
    _save();
  }

  Future<void> setSoundcloudClientId(String id) async {
    _soundcloudClientId = id.trim();
    notifyListeners();
    await _core.setSoundcloudClientId(_soundcloudClientId);
    _applyProviderConfig();
    _save();
  }

  Future<void> setLyricsTokens({String? musixmatch, String? genius}) async {
    if (musixmatch != null) _musixmatchToken = musixmatch.trim();
    if (genius != null) _geniusToken = genius.trim();
    notifyListeners();
    await _core.setLyricsTokens(
      musixmatch: _musixmatchToken,
      genius: _geniusToken,
    );
    _save();
  }

  void setNavidrome({required String url, required String user, required String password}) {
    _navidromeUrl = url.trim();
    _navidromeUser = user.trim();
    _navidromePassword = password;
    notifyListeners();
    _applyProviderConfig();
    _save();
  }

  void setProxyUrl(String url) {
    _proxyUrl = url.trim();
    notifyListeners();
    _save();
  }

  void setScrobble(bool on) {
    _scrobble = on;
    _applyLiveConfig();
    notifyListeners();
    _save();
  }

  void setListenbrainzToken(String token) {
    _listenbrainzToken = token.trim();
    _applyLiveConfig();
    notifyListeners();
    _save();
  }

  void setLastfm({String? apiKey, String? secret, String? sessionKey}) {
    if (apiKey != null) _lastfmApiKey = apiKey.trim();
    if (secret != null) _lastfmSecret = secret.trim();
    if (sessionKey != null) _lastfmSessionKey = sessionKey.trim();
    _applyLiveConfig();
    notifyListeners();
    _save();
  }

  void setSpotifyToken(String token) {
    _spotifyToken = token.trim();
    notifyListeners();
    _save();
  }

  void setTelegram({String? token, String? chatId}) {
    if (token != null) _telegramToken = token.trim();
    if (chatId != null) _telegramChatId = chatId.trim();
    notifyListeners();
    _save();
  }

  void setWebdav({String? url, String? user, String? password}) {
    if (url != null) _webdavUrl = url.trim();
    if (user != null) _webdavUser = user.trim();
    if (password != null) _webdavPassword = password;
    notifyListeners();
    _save();
  }

  void setCrossfadeSeconds(double seconds) {
    _crossfadeSeconds = seconds.clamp(0, 12);
    CrossfadeSettings.seconds = _crossfadeSeconds;
    notifyListeners();
    _save();
  }

  void setPauseOnCall(bool on) {
    _pauseOnCall = on;
    notifyListeners();
    _save();
  }

  void setEqualizerGains(List<double> gains) {
    _equalizerGains = List.unmodifiable(gains);
    notifyListeners();
    _save();
  }

  void setFont(String font) {
    _font = font;
    notifyListeners();
    _save();
  }

  void setNavTabs(List<String> tabs) {
    if (tabs.isEmpty) return;
    _navTabs = tabs.toSet().toList();
    notifyListeners();
    _save();
  }

  void setIncognito(bool on) {
    _incognito = on;
    notifyListeners();
    _save();
  }

  void setLockOnLaunch(bool on) {
    _lockOnLaunch = on;
    notifyListeners();
    _save();
  }

  void setOnboarded() {
    _onboarded = true;
    notifyListeners();
    _save();
  }

  void setHiddenShelves(List<String> titles) {
    _hiddenShelves = titles;
    notifyListeners();
    _save();
  }

  /// Push the provider configuration the search and stream flows read.
  void _applyProviderConfig() {
    ProviderConfig.configure(
      order: _providerOrder,
      enabled: _providers.entries.where((e) => e.value).map((e) => e.key).toSet(),
      navidromeUrl: _navidromeUrl,
      navidromeUser: _navidromeUser,
      navidromePassword: _navidromePassword,
    );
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
