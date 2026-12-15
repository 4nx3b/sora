/// Navidrome / Subsonic (FEATURES.md, "Navidrome / Subsonic").
///
/// The Subsonic API in Dart: the token is the documented salt+md5 scheme (the
/// `crypto` package is already in the app), search3 is the search call, and
/// `stream.view` answers the audio itself — just_audio plays it straight.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../bridge/models.dart';

/// One configured server. Settings holds the raw fields; this wraps them.
class NavidromeServer {
  const NavidromeServer({
    required this.url,
    required this.username,
    required this.password,
  });

  final String url;
  final String username;
  final String password;

  bool get configured =>
      url.trim().isNotEmpty && username.trim().isNotEmpty && password.isNotEmpty;

  String get base => url.trim().replaceAll(RegExp(r'/+$'), '');

  /// The documented authentication pair: a fresh salt per call, the token is
  /// `md5(password + salt)` in hex.
  String _authQuery() {
    final salt = List.generate(
      8,
      (i) => '0123456789abcdef'[math.Random().nextInt(16)],
    ).join();
    final token = md5.convert(utf8.encode('$password$salt')).toString();
    return 'u=${Uri.encodeQueryComponent(username)}&t=$token&s=$salt'
        '&v=1.16.1&c=sora&f=json';
  }

  Uri _call(String endpoint, [Map<String, String>? params]) => Uri.parse(
        '$base/rest/$endpoint?${_authQuery()}'
        '${params == null ? '' : params.entries.map((e) => '&${e.key}=${Uri.encodeQueryComponent(e.value)}').join()}',
      );
}

/// Search and stream against a configured server. Every failure is `null`,
/// matching the provider client's contract.
class NavidromeClient {
  NavidromeClient(this.server, {http.Client? client})
      : _client = client ?? http.Client();

  final NavidromeServer server;
  final http.Client _client;

  Future<String?> _get(Uri url) async {
    try {
      final response = await _client.get(url).timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return response.body;
    } on Object {
      return null;
    }
  }

  /// `ping.view`: true when the server answers ok.
  Future<bool> ping() async {
    final body = await _get(server._call('ping.view'));
    if (body == null) return false;
    try {
      final root = jsonDecode(body) as Map<String, Object?>;
      final response = root['subsonic-response'] as Map<String, Object?>?;
      return response?['status'] == 'ok';
    } on Object {
      return false;
    }
  }

  /// `search3.view`, songs only.
  Future<List<Track>> search(String query) async {
    final body = await _get(server._call('search3.view', {
      'query': query,
      'songCount': '20',
      'albumCount': '0',
      'artistCount': '0',
    }));
    if (body == null) return const [];
    try {
      final root = jsonDecode(body) as Map<String, Object?>;
      final response = root['subsonic-response'] as Map<String, Object?>?;
      final result = response?['searchResult3'] as Map<String, Object?>?;
      final songs = result?['song'] as List<Object?>?;
      if (songs == null) return const [];
      return [
        for (final song in songs)
          if (song is Map<String, Object?>)
            Track(
              id: 'navidrome:${song['id'] as String}',
              title: song['title'] as String? ?? '',
              artist: song['artist'] as String? ?? '',
              album: song['album'] as String?,
              durationMs: ((song['duration'] as num?) ?? 0).toInt() * 1000,
              artworkUrl: _coverArtUrl(song['id'] as String?),
              provider: 'navidrome',
            ),
      ];
    } on Object {
      return const [];
    }
  }

  String? _coverArtUrl(String? id) =>
      id == null ? null : '${server._call('getCoverArt.view', {'id': id})}';

  /// The playable stream URL for one track id.
  Uri streamUrl(String trackId) => server._call('stream.view', {'id': trackId});

  void close() => _client.close();
}
