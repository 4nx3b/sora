/// The integrations (FEATURES.md, "Integrations"): scrobbling, Telegram,
/// WebDAV backup, the update check, Wikipedia bios and Spotify imports.
///
/// Each is a small, honest client for a documented public API — the tokens
/// they need are the user's own, entered in Settings.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../bridge/models.dart';

const _timeout = Duration(seconds: 10);

Future<String?> _jsonCall(
  http.Client client, {
  required String method,
  required Uri url,
  Map<String, String> headers = const {},
  String? body,
}) async {
  try {
    final request = http.Request(method, url);
    request.headers.addAll(headers);
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = body;
    }
    final streamed = await client.send(request).timeout(_timeout);
    final response = await http.Response.fromStream(streamed).timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) return null;
    return response.body;
  } on Object {
    return null;
  }
}

// ── ListenBrainz scrobbling ────────────────────────────────────────────────

/// Submits listens to the user's ListenBrainz account (api.listenbrainz.org,
/// token from their profile page).
class ListenBrainzScrobbler {
  const ListenBrainzScrobbler({required this.token});

  /// The user token from listenbrainz.org/settings.
  final String token;

  bool get configured => token.trim().isNotEmpty;

  Future<bool> submit(Track track, {required int listenedAtMs, bool nowPlaying = false}) async {
    if (!configured) return false;
    final client = http.Client();
    try {
      final payload = {
        'listened_at': listenedAtMs ~/ 1000,
        'track_metadata': {
          'track_name': track.title,
          'artist_name': track.artist,
          if (track.album != null) 'release_name': track.album,
        },
      };
      final body = jsonEncode({
        'listen_type': nowPlaying ? 'playing_now' : 'single',
        'payload': [
          if (nowPlaying)
            payload..remove('listened_at')
          else
            payload,
        ],
      });
      final reply = await _jsonCall(
        client,
        method: 'POST',
        url: Uri.parse('https://api.listenbrainz.org/1/submit-listens'),
        headers: {'Authorization': 'Token ${token.trim()}'},
        body: body,
      );
      return reply != null;
    } finally {
      client.close();
    }
  }
}

// ── Last.fm scrobbling ─────────────────────────────────────────────────────

/// Scrobbles to Last.fm with the user's own API key, shared secret and
/// session key (the three fields desktop scrobblers take).
class LastFmScrobbler {
  const LastFmScrobbler({
    required this.apiKey,
    required this.secret,
    required this.sessionKey,
  });

  final String apiKey;
  final String secret;
  final String sessionKey;

  bool get configured =>
      apiKey.trim().isNotEmpty && secret.trim().isNotEmpty && sessionKey.trim().isNotEmpty;

  /// The API's signature: the parameters sorted by key, appended with the
  /// shared secret, md5-hex.
  String _sign(Map<String, String> params) {
    final sorted = (params.keys.toList()..sort())
        .map((k) => '$k${params[k]}')
        .join();
    return md5.convert(utf8.encode('$sorted$secret')).toString();
  }

  Future<bool> scrobble(Track track, {required int playedAtMs}) async {
    if (!configured) return false;
    final client = http.Client();
    try {
      final params = {
        'method': 'track.scrobble',
        'api_key': apiKey.trim(),
        'sk': sessionKey.trim(),
        'track': track.title,
        'artist': track.artist,
        if (track.album != null) 'album': track.album!,
        'timestamp': '${playedAtMs ~/ 1000}',
        'format': 'json',
      };
      final signed = {...params, 'api_sig': _sign(params)};
      final url = Uri.https('ws.audioscrobbler.com', '/2.0/', signed);
      final reply = await _jsonCall(client, method: 'GET', url: url);
      return reply != null;
    } finally {
      client.close();
    }
  }
}

// ── Telegram bot ───────────────────────────────────────────────────────────

/// The bot half: reports what is playing and answers the remote-control
/// commands from the chat (api.telegram.org, bot token from BotFather).
class TelegramBot {
  const TelegramBot({required this.token});

  final String token;

  bool get configured => token.trim().isNotEmpty;

  Uri _api(String method) =>
      Uri.parse('https://api.telegram.org/bot${token.trim()}/$method');

  Future<bool> send(String chatId, String text) async {
    if (!configured) return false;
    final client = http.Client();
    try {
      final reply = await _jsonCall(
        client,
        method: 'POST',
        url: _api('sendMessage'),
        body: jsonEncode({'chat_id': chatId, 'text': text}),
      );
      return reply != null;
    } finally {
      client.close();
    }
  }

  /// Commands waiting in the chat, as `/next`, `/pause`… strings, with the
  /// newest update id reported back through [lastUpdateId] for the next poll.
  Future<({List<String> commands, int lastUpdateId})> updates({int offset = 0}) async {
    if (!configured) return (commands: const <String>[], lastUpdateId: offset);
    final client = http.Client();
    try {
      final body = await _jsonCall(
        client,
        method: 'GET',
        url: Uri.parse(
          'https://api.telegram.org/bot${token.trim()}/getUpdates'
              '?timeout=0&offset=$offset',
        ),
      );
      if (body == null) return (commands: const <String>[], lastUpdateId: offset);
      final root = jsonDecode(body) as Map<String, Object?>;
      final updates = root['result'] as List<Object?>? ?? const [];
      final out = <String>[];
      var last = offset;
      for (final u in updates) {
        if (u is! Map<String, Object?>) continue;
        final id = (u['update_id'] as num?)?.toInt();
        if (id != null && id >= last) last = id + 1;
        final message = u['message'];
        if (message is Map<String, Object?>) {
          final text = message['text'];
          if (text is String && text.startsWith('/')) out.add(text.trim());
        }
      }
      return (commands: out, lastUpdateId: last);
    } on Object {
      return (commands: const <String>[], lastUpdateId: offset);
    } finally {
      client.close();
    }
  }
}

// ── WebDAV backup ──────────────────────────────────────────────────────────

/// Backup and restore over plain WebDAV (PUT/GET/MKCOL with basic auth) —
/// the same files Settings already writes locally.
class WebdavBackup {
  const WebdavBackup({required this.url, required this.username, required this.password});

  final String url;
  final String username;
  final String password;

  bool get configured => url.trim().isNotEmpty;

  String _auth() => 'Basic ${base64.encode(utf8.encode('$username:$password'))}';

  Uri _uri(String path) =>
      Uri.parse('${url.trim().replaceAll(RegExp(r'/+$'), '')}/${path.trim().replaceAll('^/', '')}');

  Future<bool> put(String path, List<int> bytes) async {
    if (!configured) return false;
    final client = http.Client();
    try {
      await _mkcol(client, '');
      final response = await client
          .put(_uri(path), headers: {'Authorization': _auth()}, body: bytes)
          .timeout(_timeout);
      return response.statusCode >= 200 && response.statusCode < 300;
    } on Object {
      return false;
    } finally {
      client.close();
    }
  }

  Future<List<int>?> get(String path) async {
    if (!configured) return null;
    final client = http.Client();
    try {
      final response = await client
          .get(_uri(path), headers: {'Authorization': _auth()})
          .timeout(_timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return response.bodyBytes;
    } on Object {
      return null;
    } finally {
      client.close();
    }
  }

  Future<void> _mkcol(http.Client client, String path) async {
    try {
      final request = http.Request('MKCOL', _uri(path));
      request.headers['Authorization'] = _auth();
      await client.send(request).timeout(_timeout);
    } on Object {
      // The directory already existing is fine.
    }
  }
}

// ── Update check ───────────────────────────────────────────────────────────

/// The latest release of this repository, from the GitHub releases API.
class UpdateCheck {
  const UpdateCheck();

  Future<ReleaseInfo?> latest() async {
    final client = http.Client();
    try {
      final body = await _jsonCall(
        client,
        method: 'GET',
        url: Uri.parse(
          'https://api.github.com/repos/4nx3b/sora/releases/latest',
        ),
        headers: {'Accept': 'application/vnd.github+json'},
      );
      if (body == null) return null;
      try {
        final root = jsonDecode(body) as Map<String, Object?>;
        final tag = root['tag_name'] as String?;
        if (tag == null) return null;
        return ReleaseInfo(
          version: tag,
          notes: root['body'] as String? ?? '',
          url: root['html_url'] as String? ?? 'https://github.com/4nx3b/sora',
        );
      } on Object {
        return null;
      }
    } finally {
      client.close();
    }
  }
}

class ReleaseInfo {
  const ReleaseInfo({required this.version, required this.notes, required this.url});

  final String version;
  final String notes;
  final String url;
}

// ── Wikipedia artist bio ───────────────────────────────────────────────────

/// The REST summary of an artist's Wikipedia page (en.wikipedia.org).
class WikipediaBio {
  const WikipediaBio();

  Future<String?> artist(String name) async {
    final client = http.Client();
    try {
      final body = await _jsonCall(
        client,
        method: 'GET',
        url: Uri.parse(
          'https://en.wikipedia.org/api/rest_v1/page/summary/'
          '${Uri.encodeComponent(name.replaceAll(' ', '_'))}',
        ),
        headers: {'Accept': 'application/json'},
      );
      if (body == null) return null;
      try {
        final root = jsonDecode(body) as Map<String, Object?>;
        final extract = root['extract'] as String?;
        return extract == null || extract.trim().isEmpty ? null : extract;
      } on Object {
        return null;
      }
    } finally {
      client.close();
    }
  }
}

// ── Spotify playlist import ────────────────────────────────────────────────

/// Imports a playlist's tracks by id, with the user's own OAuth token from
/// the Spotify dashboard (the public web API).
class SpotifyImport {
  const SpotifyImport({required this.token});

  final String token;

  bool get configured => token.trim().isNotEmpty;

  Future<List<Track>> playlist(String playlistId) async {
    if (!configured) return const [];
    final client = http.Client();
    try {
      final body = await _jsonCall(
        client,
        method: 'GET',
        url: Uri.https(
          'api.spotify.com',
          '/v1/playlists/$playlistId/tracks',
          {'fields': 'items(track(name,artists(name),duration_ms))', 'limit': '100'},
        ),
        headers: {'Authorization': 'Bearer ${token.trim()}'},
      );
      if (body == null) return const [];
      try {
        final root = jsonDecode(body) as Map<String, Object?>;
        final items = root['items'] as List<Object?>? ?? const [];
        return [
          for (final item in items)
            if (item is Map<String, Object?>)
              _trackFromSpotify(item['track']),
        ].whereType<Track>().toList(growable: false);
      } on Object {
        return const [];
      }
    } finally {
      client.close();
    }
  }
}

Track? _trackFromSpotify(Object? trackJson) {
  if (trackJson is! Map<String, Object?>) return null;
  final name = trackJson['name'];
  if (name is! String) return null;
  final artists = trackJson['artists'] as List<Object?>? ?? const [];
  final artist = artists.isNotEmpty && artists[0] is Map<String, Object?>
      ? (artists[0] as Map<String, Object?>)['name'] as String? ?? ''
      : '';
  return Track(
    // A search later resolves the Spotify entry to a playable source; the
    // import itself carries the catalogue facts.
    id: 'spotify:${Uri.encodeComponent('$artist $name')}',
    title: name,
    artist: artist,
    durationMs: ((trackJson['duration_ms'] as num?) ?? 0).toInt(),
    provider: 'spotify',
  );
}

// ── TuneMyMusic's export format ────────────────────────────────────────────

/// One row of a playlist export: a title and an artist, maybe an album and a
/// duration.
class ImportedRow {
  const ImportedRow({
    required this.title,
    required this.artist,
    this.album,
    this.durationMs,
  });

  final String title;
  final String artist;
  final String? album;
  final int? durationMs;

  /// The track the row becomes: the catalogue facts, with the search query
  /// its id carries (the artist and title) resolving it to a playable source.
  Track toTrack() => Track(
        id: 'tunemymusic:${Uri.encodeComponent('$artist $title')}',
        title: title,
        artist: artist,
        album: album,
        durationMs: durationMs ?? 0,
        provider: 'tunemymusic',
      );
}

/// Parses a TuneMyMusic-style CSV export into rows.
///
/// The format is tolerant, not assumed: a header row that names its columns
/// (Title/Track/Song/Name, Artist/Performer, Album, Duration/Length/Time, in
/// any casing) maps them wherever they sit; without a header, the rows are
/// title, artist, album, duration in that order. Quoted fields, embedded
/// commas, doubled quotes and CRLF all parse; a row without a title and an
/// artist is skipped, not thrown — an export that half-fails still imports.
List<ImportedRow> parseExportCsv(String csv) {
  final rows = _csvRows(csv);
  if (rows.isEmpty) return const [];

  // Where each column sits, from a header row that names at least a title
  // and an artist; without one, the plain four-column order.
  var titleCol = 0;
  var artistCol = 1;
  var albumCol = 2;
  var durationCol = 3;
  var start = 0;

  final header = rows.first.map((h) => h.trim().toLowerCase()).toList();
  final named = <String, int>{};
  for (var i = 0; i < header.length; i++) {
    final h = header[i];
    if (h.isEmpty) continue;
    if (h.contains('title') || h.contains('track') ||
        h.contains('song') || h == 'name') {
      named['title'] ??= i;
    } else if (h.contains('artist') || h.contains('performer')) {
      named['artist'] ??= i;
    } else if (h.contains('album')) {
      named['album'] ??= i;
    } else if (h.contains('duration') || h.contains('length') || h.contains('time')) {
      named['duration'] ??= i;
    }
  }
  if (named.containsKey('title') && named.containsKey('artist')) {
    titleCol = named['title']!;
    artistCol = named['artist']!;
    albumCol = named['album'] ?? -1;
    durationCol = named['duration'] ?? -1;
    start = 1;
  }

  final out = <ImportedRow>[];
  for (var r = start; r < rows.length; r++) {
    final row = rows[r];
    String at(int col) => col >= 0 && col < row.length ? row[col].trim() : '';
    final title = at(titleCol);
    final artist = at(artistCol);
    if (title.isEmpty || artist.isEmpty) continue;
    final album = at(albumCol);
    out.add(ImportedRow(
      title: title,
      artist: artist,
      album: album.isEmpty ? null : album,
      durationMs: _exportDuration(at(durationCol)),
    ));
  }
  return out;
}

/// `3:45`, `1:02:03`, `3:45.5` or plain seconds — the shapes the exports
/// carry, in milliseconds; null when there is nothing to read.
int? _exportDuration(String s) {
  final t = s.trim();
  if (t.isEmpty) return null;
  if (RegExp(r'^\d+$').hasMatch(t)) return int.parse(t) * 1000;
  final parts = t.split(':');
  if (parts.length < 2) return null;
  var seconds = 0.0;
  for (final part in parts) {
    final v = double.tryParse(part);
    if (v == null) return null;
    seconds = seconds * 60 + v;
  }
  return (seconds * 1000).round();
}

/// RFC-4180 rows: quoted fields with embedded commas and doubled quotes,
/// `\r\n`, `\n` and `\r` line endings. Empty trailing fields count (a row of
/// only empty fields is dropped).
List<List<String>> _csvRows(String csv) {
  final rows = <List<String>>[];
  var row = <String>[];
  var field = StringBuffer();
  var inQuotes = false;
  var i = 0;
  while (i < csv.length) {
    final ch = csv[i];
    if (inQuotes) {
      if (ch == '"') {
        if (i + 1 < csv.length && csv[i + 1] == '"') {
          field.write('"');
          i += 2;
          continue;
        }
        inQuotes = false;
      } else {
        field.write(ch);
      }
    } else if (ch == '"') {
      inQuotes = true;
    } else if (ch == ',') {
      row.add(field.toString());
      field = StringBuffer();
    } else if (ch == '\r' || ch == '\n') {
      if (ch == '\r' && i + 1 < csv.length && csv[i + 1] == '\n') {
        i += 2;
      } else {
        i++;
      }
      row.add(field.toString());
      field = StringBuffer();
      if (row.any((f) => f.trim().isNotEmpty)) rows.add(row);
      row = <String>[];
      continue;
    } else {
      field.write(ch);
    }
    i++;
  }
  // The last row, without a trailing newline.
  row.add(field.toString());
  if (row.any((f) => f.trim().isNotEmpty)) rows.add(row);
  return rows;
}
