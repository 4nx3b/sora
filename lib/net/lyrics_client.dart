/// Synced lyrics from LRCLIB (lrclib.net).
///
/// The same source Mornye lists among its providers: an open, key-less API.
/// One request per track: search by title and artist, take the first
/// non-instrumental result that carries synced lyrics, return the raw LRC for
/// the Rust parser (`load_lyrics`) — Dart does not parse it.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

class LyricsClient {
  LyricsClient({http.Client? client, this.timeout = const Duration(seconds: 8)})
      : _client = client ?? http.Client();

  final http.Client _client;
  final Duration timeout;

  /// The synced LRC for a track, or null when nothing usable comes back.
  Future<String?> searchLrc(String title, String artist) async {
    // Drop the suffixes that wreck matching before the request.
    final cleanTitle = title
        .replaceAll(RegExp(r'\s*\([^)]*\)'), '') // "(Remastered 2011)"
        .replaceAll(RegExp(r'\s*-.*$'), '') // "Song - Live"
        .trim();
    if (cleanTitle.isEmpty) return null;
    final uri = Uri.https('lrclib.net', '/api/search', {
      'track_name': cleanTitle,
      'artist_name': artist.trim(),
    });
    try {
      final res = await _client.get(uri).timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final body = utf8.decode(res.bodyBytes);
      final results = jsonDecode(body);
      if (results is! List<Object?>) return null;
      for (final r in results) {
        if (r is! Map<String, Object?>) continue;
        if (r['instrumental'] == true) continue;
        final synced = r['syncedLyrics'];
        if (synced is String && synced.contains('[')) return synced;
      }
      return null;
    } on Object {
      return null;
    }
  }

  void close() => _client.close();
}
