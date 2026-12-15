/// The YouTube Music account: sign in with Google inside the app, and use
/// the session's cookies to authorise InnerTube.
///
/// The flow is sora-private's: the real accounts.google.com page opens in a
/// WebView (screens/ytm_signin_screen.dart), the password stays with Google,
/// and when the browser lands on music.youtube.com the session keeps only
/// the cookies Google itself set. Those cookies then ride on every InnerTube
/// request — as `Cookie` plus the SAPISIDHASH `Authorization` header InnerTube
/// wants — which is what lifts the "Sign in to confirm you're not a bot"
/// wall on the player endpoint and opens the account's library: liked songs,
/// history and playlists.
///
/// The session persists as JSON (cookies + account name) in the app's
/// documents folder, so it survives a restart.
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

class YtmSession extends ChangeNotifier {
  YtmSession._();

  /// The one session the app signs in to.
  static final instance = YtmSession._();

  Map<String, String> _cookies = {};
  String _accountName = '';

  /// Null until [restore] has run once.
  bool _restored = false;

  /// Signed in when the browser left the SAPISID cookie behind: the one
  /// InnerTube's authorisation is built from.
  bool get signedIn => _cookies.containsKey('SAPISID');

  String get accountName => _accountName;

  /// The cookie names InnerTube needs on music.youtube.com. Everything else
  /// in the store is dropped on purpose: the fewer cookies kept, the less
  /// there is to go stale.
  static const _wanted = [
    'SID',
    'HSID',
    'SSID',
    'APISID',
    'SAPISID',
    'SIDCC',
    'LOGIN_INFO',
    '__Secure-3PAPISID',
    '__Secure-3PSIDCC',
  ];

  /// `Cookie:` header value for the session.
  String? get cookieHeader {
    if (!signedIn) return null;
    final names = _wanted.where((n) => _cookies.containsKey(n));
    if (names.isEmpty) return null;
    return names.map((n) => '$n=${_cookies[n]}').join('; ');
  }

  /// The `Authorization` header value for [origin]: the SAPISIDHASH InnerTube
  /// expects — `"<time>_<sha1(time + ' ' + SAPISID + ' ' + origin)>"`.
  String? authorization(String origin) {
    final sapisid = _cookies['SAPISID'];
    if (sapisid == null) return null;
    final seconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final digest = crypto.sha1
        .convert(utf8.encode('$seconds $sapisid $origin'))
        .toString();
    return 'SAPISIDHASH ${seconds}_$digest';
  }

  /// Adopts the WebView's cookies after the browser landed signed-in. Only
  /// the wanted names are kept; a store without SAPISID is not a session.
  void adopt(Map<String, String> store, {String? accountName}) {
    _cookies = {
      for (final name in _wanted)
        if (store[name] != null && store[name]!.isNotEmpty)
          name: store[name]!,
    };
    if (accountName != null && accountName.isNotEmpty) {
      _accountName = accountName;
    }
    if (!signedIn) {
      _cookies = {};
      _accountName = '';
    }
    notifyListeners();
    _save();
  }

  /// The account's own name, once `account/account_name` has been asked.
  void setName(String name) {
    if (name.isEmpty || name == _accountName) return;
    _accountName = name;
    notifyListeners();
    _save();
  }

  void signOut() {
    _cookies = {};
    _accountName = '';
    notifyListeners();
    _save();
  }

  // ── persistence ──

  Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    return File('${docs.path}/ytm_session.json');
  }

  /// Reads the saved session at start. A missing or bad file is not signed
  /// in, never an error.
  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    try {
      final file = await _file();
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, Object?>) return;
      final cookies = decoded['cookies'];
      if (cookies is Map<String, Object?>) {
        _cookies = {
          for (final e in cookies.entries)
            if (e.value is String) e.key: e.value as String,
        };
      }
      final name = decoded['accountName'];
      if (name is String) _accountName = name;
      if (!signedIn) {
        _cookies = {};
        _accountName = '';
      }
    } on Object {
      _cookies = {};
      _accountName = '';
    }
    notifyListeners();
  }

  Future<void> _save() async {
    try {
      final file = await _file();
      await file.writeAsString(jsonEncode({
        'cookies': _cookies,
        'accountName': _accountName,
      }));
    } on Object {
      // The session is still in memory; the next change tries again.
    }
  }
}

/// Builds the `Authorization` header for InnerTube from a session, the
/// SAPISIDHASH way. Split out so tests can call it without a session store.
String? sapisidhash(
  Map<String, String> cookies,
  String origin, {
  DateTime? now,
}) {
  final sapisid = cookies['SAPISID'];
  if (sapisid == null) return null;
  final time = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
  final digest =
      crypto.sha1.convert(utf8.encode('$time $sapisid $origin')).toString();
  return 'SAPISIDHASH ${time}_$digest';
}
