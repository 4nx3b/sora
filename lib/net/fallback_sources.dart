/// Pure-Dart twins of the backlog's Rust clients, for the fallback core.
///
/// The native core owns the real work (FEATURES.md's providers, lyrics
/// sources, AutoEq); these mirrors keep the same interface answering without
/// the native library, the way `lib/net/innertube.dart` mirrors search.
/// Where the work would mean duplicating nontrivial crypto (JioSaavn's DES
/// media URLs) the mirror says no instead of pretending.
library;

import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;

import '../bridge/models.dart';

/// The configured bits the mirrors need (the native core holds its own).
class FallbackSources {
  static String soundcloudClientId = '';
  static String musixmatchToken = '';
  static String geniusToken = '';
}

Object? _decode(String body) {
  try {
    return jsonDecode(body);
  } on FormatException {
    return null;
  }
}

Object? _at(Object? v, List<Object> path) {
  var cur = v;
  for (final key in path) {
    if (key is String && cur is Map<String, Object?>) {
      cur = cur[key];
    } else if (key is int && cur is List<Object?> && key < cur.length) {
      cur = cur[key];
    } else {
      return null;
    }
  }
  return cur;
}

// ── InnerTube search suggestions ───────────────────────────────────────────

CoreRequest suggestionsRequest(String query) => innertubeRequest('music/get_search_suggestions', {
      'input': query,
    });

CoreRequest innertubeRequest(String endpoint, Map<String, Object?> extra) {
  const webRemix = {
    'clientName': 'WEB_REMIX',
    'clientVersion': '1.20260707.12.00',
    'gl': 'US',
    'hl': 'en',
  };
  final body = jsonEncode({
    'context': {'client': webRemix},
    ...extra,
  });
  return CoreRequest(
    method: 'POST',
    url: 'https://music.youtube.com/youtubei/v1/$endpoint?prettyPrint=false',
    headers: [
      const CoreHeader(name: 'Content-Type', value: 'application/json'),
      const CoreHeader(name: 'User-Agent', value: _uaWeb),
      const CoreHeader(name: 'X-YouTube-Client-Name', value: '67'),
      const CoreHeader(name: 'X-YouTube-Client-Version', value: '1.20260707.12.00'),
      const CoreHeader(name: 'Origin', value: 'https://music.youtube.com'),
      const CoreHeader(name: 'Referer', value: 'https://music.youtube.com/'),
    ],
    body: body,
  );
}

const _uaWeb =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) rv:140.0) Gecko/20100101 Firefox/140.0';

List<String> parseSuggestions(String body) {
  final root = _decode(body);
  final out = <String>[];
  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      for (final key in const [
        'searchSuggestionRenderer',
        'musicSearchSuggestionRenderer',
      ]) {
        final r = v[key];
        if (r is Map<String, Object?>) {
          final q = _at(r, ['navigationEndpoint', 'searchEndpoint', 'query']) ??
              r['text'];
          if (q is String && q.trim().isNotEmpty && !out.contains(q)) {
            out.add(q);
          }
        }
      }
      for (final child in v.values) {
        walk(child);
      }
    } else if (v is List<Object?>) {
      for (final child in v) {
        walk(child);
      }
    }
  }

  walk(root);
  return out;
}

// ── JioSaavn ───────────────────────────────────────────────────────────────

String _unescape(String s) => s
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#039;', "'")
    .replaceAll('&#x27;', "'")
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&nbsp;', ' ');

CoreRequest jiosaavnSearchRequest(String query) => _jiosaavnApi('search.getResults', {
      'q': query,
      'n': '20',
    });

CoreRequest jiosaavnSongRequest(String songId) => _jiosaavnApi('song.getDetails', {
      'p': songId,
    });

CoreRequest _jiosaavnApi(String call, Map<String, String> params) {
  final query = {
    '__call': call,
    '_format': 'json',
    '_marker': '0',
    'api_version': '4',
    'ctx': 'web6dot0',
    ...params,
  }.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');
  return CoreRequest(
    method: 'GET',
    url: 'https://www.jiosaavn.com/api.php?$query',
    headers: const [
      CoreHeader(name: 'Accept', value: 'application/json'),
      CoreHeader(
        name: 'User-Agent',
        value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      ),
    ],
  );
}

List<Track> parseJiosaavnSearch(String body) {
  final root = _decode(body);
  final results = _at(root, ['results']);
  if (results is! List<Object?>) return const [];
  final out = <Track>[];
  for (final r in results) {
    if (r is! Map<String, Object?>) continue;
    final id = r['id'];
    final title = r['title'];
    if (id is! String || title is! String) continue;
    final more = r['more_info'];
    final m = more is Map<String, Object?> ? more : const <String, Object?>{};
    final primaryArtists = m['primary_artists'];
    final artist = primaryArtists is List<Object?> && primaryArtists.isNotEmpty
        ? _at(primaryArtists[0], ['title'])
        : m['singers'];
    final album = m['album'] is String ? m['album'] as String : null;
    final duration = m['duration'] is String ? int.tryParse(m['duration'] as String) : null;
    final image = r['image'] is String ? r['image'] as String : null;
    out.add(Track(
      id: 'jiosaavn:$id',
      title: _unescape(title),
      artist: artist is String ? _unescape(artist) : '',
      album: album != null && album.toLowerCase() != 'title' && album.trim().isNotEmpty
          ? _unescape(album)
          : null,
      durationMs: (duration ?? 0) * 1000,
      artworkUrl: image?.replaceAll('150x150', '500x500').replaceAll('50x50', '500x500'),
      provider: 'jiosaavn',
    ));
  }
  return out;
}

/// JioSaavn's media URLs are DES-ECB ciphertext; that decryption is the
/// native core's (a hand-rolled Dart DES would be a third implementation of
/// the same key schedule), so the mirror declines.
String? jiosaavnMediaUrl(String body) => null;

// ── SoundCloud ─────────────────────────────────────────────────────────────

CoreRequest? soundcloudSearchRequest(String query) {
  final clientId = FallbackSources.soundcloudClientId;
  if (clientId.trim().isEmpty) return null;
  return CoreRequest(
    method: 'GET',
    url: 'https://api-v2.soundcloud.com/search/tracks'
        '?q=${Uri.encodeQueryComponent(query)}&client_id=$clientId&limit=20',
    headers: const [CoreHeader(name: 'Accept', value: 'application/json')],
  );
}

List<Track> parseSoundcloudSearch(String body) {
  final root = _decode(body);
  final collection = _at(root, ['collection']);
  if (collection is! List<Object?>) return const [];
  final out = <Track>[];
  for (final t in collection) {
    if (t is! Map<String, Object?>) continue;
    final id = t['id'];
    final title = t['title'];
    if (id is! int || title is! String) continue;
    final user = t['user'];
    final artist = user is Map<String, Object?> ? user['username'] : null;
    final artwork = t['artwork_url'];
    out.add(Track(
      id: 'soundcloud:$id',
      title: title,
      artist: artist is String ? artist : '',
      durationMs: t['duration'] is int ? t['duration'] as int : 0,
      artworkUrl: artwork is String ? artwork.replaceAll('-large', '-t500x500') : null,
      provider: 'soundcloud',
    ));
  }
  return out;
}

CoreRequest? soundcloudStreamsRequest(String trackId) {
  final clientId = FallbackSources.soundcloudClientId;
  if (clientId.trim().isEmpty) return null;
  return CoreRequest(
    method: 'GET',
    url: 'https://api-v2.soundcloud.com/tracks/$trackId/streams?client_id=$clientId',
    headers: const [CoreHeader(name: 'Accept', value: 'application/json')],
  );
}

String? soundcloudParseStreams(String body) {
  final root = _decode(body);
  final progressive = _at(root, ['progressive', 'url']);
  if (progressive is String && progressive.isNotEmpty) return progressive;
  final legacy = root is Map<String, Object?> ? root['http_mp3_128_url'] : null;
  return legacy is String && legacy.isNotEmpty ? legacy : null;
}

// ── KuGou ──────────────────────────────────────────────────────────────────

const _krcXorKey = '@Gaw^2tGQ23-=';

CoreRequest kugouSearchRequest(String keyword, int durationMs) => CoreRequest(
      method: 'GET',
      url: 'http://krc.kugou.com/search'
          '?keyword=${Uri.encodeQueryComponent(keyword)}'
          '&duration=$durationMs&hash=',
      headers: const [],
    );

CoreRequest kugouDownloadRequest(KuGouCandidate candidate, String keyword) => CoreRequest(
      method: 'GET',
      url: 'http://krc.kugou.com/download?ver=1&client=pc'
          '&id=${Uri.encodeQueryComponent(candidate.id)}'
          '&keyword=${Uri.encodeQueryComponent(keyword)}'
          '&duration=${candidate.durationMs}'
          '&accesskey=${Uri.encodeQueryComponent(candidate.accessKey)}',
      headers: const [],
    );

List<KuGouCandidate> parseKugouCandidates(String xml) {
  final out = <KuGouCandidate>[];
  for (final block in xml.split('<kd ').skip(1)) {
    final id = _xmlTagText(block, 'id');
    final accessKey = _xmlTagText(block, 'accesskey');
    if (id != null && accessKey != null) {
      final duration = RegExp('duration="([^"]*)"').firstMatch(block)?.group(1);
      out.add(KuGouCandidate(
        id: id,
        accessKey: accessKey,
        durationMs: int.tryParse(duration ?? '0') ?? 0,
      ));
    }
  }
  return out;
}

String? _xmlTagText(String block, String tag) {
  final open = '<$tag>';
  final close = '</$tag>';
  final start = block.indexOf(open);
  if (start < 0) return null;
  final end = block.indexOf(close, start);
  if (end < 0) return null;
  return block.substring(start + open.length, end).trim();
}

String? kugouToLrc(String krcBase64) {
  List<int> bytes;
  try {
    bytes = base64.decode(krcBase64.trim());
  } on FormatException {
    return null;
  }
  final xored = [
    for (var i = 0; i < bytes.length; i++)
      bytes[i] ^ _krcXorKey.codeUnitAt(i % _krcXorKey.length),
  ];
  try {
    final text = io.ZLibCodec(gzip: true).decode(xored);
    return _krcToLrc(utf8.decode(text, allowMalformed: true));
  } on Object {
    return null;
  }
}

String _krcToLrc(String krc) {
  final out = StringBuffer();
  for (var line in krc.split('\n')) {
    line = line.trim();
    if (!line.startsWith('[')) continue;
    final close = line.indexOf(']');
    if (close < 0) continue;
    final inner = line.substring(1, close);
    final comma = inner.indexOf(',');
    if (comma >= 0) {
      final startMs = int.tryParse(inner.substring(0, comma).trim());
      if (startMs != null) {
        out.writeln('[${_stamp(startMs)}]${_stripTimings(line.substring(close + 1)).trim()}');
        continue;
      }
    }
    final tag = inner.split(':').first;
    if (tag == 'id' || tag == 'hash' || tag == 'sign' || tag == 'total') continue;
    out.writeln(line);
  }
  return out.toString();
}

String _stamp(int ms) {
  final safe = math.max(0, ms);
  final totalCs = safe ~/ 10;
  final m = totalCs ~/ 6000;
  final s = (totalCs % 6000) ~/ 100;
  final cs = totalCs % 100;
  return '${m.toString().padLeft(2, '0')}:'
      '${s.toString().padLeft(2, '0')}.${cs.toString().padLeft(2, '0')}';
}

String _stripTimings(String text) {
  final out = StringBuffer();
  var depth = 0;
  for (final c in text.runes) {
    if (c == 0x28) {
      depth++;
    } else if (c == 0x29 && depth > 0) {
      depth--;
    } else if (depth == 0) {
      out.write(String.fromCharCode(c));
    }
  }
  return out.toString();
}

// ── Musixmatch and Genius ─────────────────────────────────────────────────

CoreRequest? musixmatchMatcherRequest(String title, String artist) =>
    _musixmatch('matcher.track.get', {
      'q_track': title,
      'q_artist': artist,
    });

CoreRequest? musixmatchRichsyncRequest(int trackId) =>
    _musixmatch('track.richsync.get', {'track_id': '$trackId'});

CoreRequest? musixmatchLyricsRequest(String title, String artist) =>
    _musixmatch('matcher.lyrics.get', {
      'q_track': title,
      'q_artist': artist,
    });

CoreRequest? _musixmatch(String call, Map<String, String> params) {
  final token = FallbackSources.musixmatchToken;
  if (token.trim().isEmpty) return null;
  final query = {
    'format': 'json',
    'usertoken': token,
    'app_id': 'sora',
    ...params,
  }.entries.map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}').join('&');
  return CoreRequest(
    method: 'GET',
    url: 'http://api.musixmatch.com/ws/1.1/$call?$query',
    headers: const [],
  );
}

int? musixmatchTrackId(String body) {
  final root = _decode(body);
  final id = _at(root, ['message', 'body', 'track', 'track_id']);
  return id is int ? id : null;
}

String? musixmatchRichsync(String body) {
  final root = _decode(body);
  final lines = _at(root, ['message', 'body', 'richsync', 'richsync_lines']);
  if (lines is! List<Object?>) return null;
  final out = StringBuffer();
  for (final l in lines) {
    if (l is! Map<String, Object?>) continue;
    final text = l['ls'] is String ? l['ls'] as String : '';
    final startRaw = l['lstart'];
    final start = startRaw is num
        ? startRaw.toDouble()
        : startRaw is String
            ? double.tryParse(startRaw) ?? 0.0
            : 0.0;
    out.writeln('[${_stamp((start * 1000).round())}]$text');
  }
  final text = out.toString();
  return text.isEmpty ? null : text;
}

String? musixmatchPlainLyrics(String body) {
  final root = _decode(body);
  final lyrics = _at(root, ['message', 'body', 'lyrics', 'lyrics_body']);
  if (lyrics is! String || lyrics.trim().isEmpty) return null;
  final cut = lyrics.indexOf('******* This Lyrics is NOT for Commercial use *******');
  final trimmed = (cut > 0 ? lyrics.substring(0, cut) : lyrics).trim();
  return trimmed.isEmpty ? null : trimmed;
}

CoreRequest? geniusSearchRequest(String query) {
  final token = FallbackSources.geniusToken;
  if (token.trim().isEmpty) return null;
  return CoreRequest(
    method: 'GET',
    url: 'https://api.genius.com/search?q=${Uri.encodeQueryComponent(query)}',
    headers: [CoreHeader(name: 'Authorization', value: 'Bearer $token')],
  );
}

List<GeniusHit> geniusHits(String body) {
  final root = _decode(body);
  final hits = _at(root, ['response', 'hits']);
  if (hits is! List<Object?>) return const [];
  final out = <GeniusHit>[];
  for (final h in hits) {
    if (h is! Map<String, Object?>) continue;
    final r = h['result'];
    if (r is! Map<String, Object?>) continue;
    final id = r['id'];
    final url = r['url'];
    final title = r['title_with_featured'] ?? r['title'];
    final artistName = _at(r, ['primary_artist', 'name']);
    if (id is! int || url is! String || title is! String) continue;
    out.add(GeniusHit(
      id: id,
      title: title,
      artist: artistName is String ? artistName : '',
      url: url,
    ));
  }
  return out;
}

CoreRequest geniusPageRequest(String url) => CoreRequest(
      method: 'GET',
      url: url,
      headers: const [
        CoreHeader(
          name: 'User-Agent',
          value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        ),
        CoreHeader(name: 'Accept', value: 'text/html'),
      ],
    );

String? geniusExtractLyrics(String html) {
  final marker = 'data-lyrics-container="true"';
  final start = html.indexOf(marker);
  if (start < 0) return null;
  final openEnd = html.indexOf('>', start);
  final close = html.indexOf('</div>', openEnd);
  if (openEnd < 0 || close < 0) return null;
  final inner = html.substring(openEnd + 1, close);
  final text = StringBuffer();
  var inTag = false;
  for (final c in inner.runes) {
    if (c == 0x3C) {
      inTag = true;
    } else if (c == 0x3E) {
      inTag = false;
    } else if (!inTag) {
      text.write(String.fromCharCode(c));
    }
  }
  final lyrics = text
      .toString()
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('&amp;', '&')
      .replaceAll('&#x27;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&nbsp;', ' ')
      .trim();
  return lyrics.isEmpty ? null : lyrics;
}

// ── BetterLyrics ────────────────────────────────────────────────────────────

CoreRequest betterlyricsLyricsRequest(String title, String artist, int durationSec) {
  final query = StringBuffer()
    ..write('s=${Uri.encodeQueryComponent(title)}')
    ..write('&a=${Uri.encodeQueryComponent(artist)}');
  if (durationSec > 0) query.write('&d=$durationSec');
  return CoreRequest(
    method: 'GET',
    url: 'https://lyrics-api.boidu.dev/getLyrics?$query',
    headers: const [
      CoreHeader(
        name: 'User-Agent',
        value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      ),
      CoreHeader(name: 'Accept', value: 'application/json'),
    ],
  );
}

String? betterlyricsLyrics(String body) {
  final root = _decode(body);
  final ttml = root is Map<String, Object?> ? root['ttml'] : null;
  if (ttml is! String) return null;
  final lrc = ttmlToLrc(ttml);
  return lrc.trim().isEmpty ? null : lrc;
}

/// The fallback twin of `ttml_to_lrc`: every `<p begin="…">` line becomes one
/// `[mm:ss.cc]` LRC line, tags stripped and entities unescaped.
String ttmlToLrc(String ttml) {
  final out = StringBuffer();
  for (final block in ttml.split('<p ').skip(1)) {
    final close = block.indexOf('</p>');
    if (close < 0) continue;
    final body = block.substring(0, close);
    final begin = _attrValue(body, 'begin');
    final ms = begin == null ? null : _ttmlBeginToMs(begin);
    if (ms == null) continue;
    final beginAttr = 'begin="$begin"';
    final attrPos = body.indexOf(beginAttr);
    if (attrPos < 0) continue;
    final gt = body.indexOf('>', attrPos + beginAttr.length);
    if (gt < 0) continue;
    final text = _stripTagsDecode(body.substring(gt + 1, close)).trim();
    if (text.isEmpty) continue;
    out.writeln('[${_stamp(ms)}]$text');
  }
  return out.toString();
}

String? _attrValue(String tagText, String name) {
  final needle = '$name="';
  final start = tagText.indexOf(needle);
  if (start < 0) return null;
  final from = start + needle.length;
  final end = tagText.indexOf('"', from);
  if (end < 0) return null;
  return tagText.substring(from, end);
}

int? _ttmlBeginToMs(String value) {
  final v = value.trim();
  if (v.endsWith('ms')) {
    return double.tryParse(v.substring(0, v.length - 2))?.round();
  }
  if (v.endsWith('s')) {
    final secs = double.tryParse(v.substring(0, v.length - 1));
    return secs == null ? null : (secs * 1000).round();
  }
  if (v.contains(':')) {
    var seconds = 0.0;
    var mult = 1.0;
    for (final part in v.split(':').reversed) {
      final p = double.tryParse(part.trim());
      if (p == null) return null;
      seconds += p * mult;
      mult *= 60;
    }
    return (seconds * 1000).round();
  }
  final secs = double.tryParse(v);
  return secs == null ? null : (secs * 1000).round();
}

String _stripTagsDecode(String markup) {
  final text = StringBuffer();
  var inTag = false;
  for (final c in markup.runes) {
    if (c == 0x3C) {
      inTag = true;
    } else if (c == 0x3E) {
      inTag = false;
    } else if (!inTag) {
      text.write(String.fromCharCode(c));
    }
  }
  return text
      .toString()
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&#39;', "'")
      .replaceAll('&nbsp;', ' ');
}

// ── YouLyPlus (the Lyrics+ community mirrors) ───────────────────────────────

/// The mirrors the native core holds too; tried in turn until one answers.
const youlyplusMirrors = [
  'https://lyricsplus.binimum.org',
  'https://lyricsplus.prjktla.my.id',
  'https://lyricsplus-seven.vercel.app',
];

CoreRequest youlyplusLyricsRequest(String mirror, String title, String artist, int durationSec) {
  final query = StringBuffer()
    ..write('title=${Uri.encodeQueryComponent(title)}')
    ..write('&artist=${Uri.encodeQueryComponent(artist)}');
  if (durationSec > 0) query.write('&duration=$durationSec');
  return CoreRequest(
    method: 'GET',
    url: '$mirror/v2/lyrics/get?$query',
    headers: const [
      CoreHeader(
        name: 'User-Agent',
        value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
      ),
    ],
  );
}

String? youlyplusLyrics(String body) {
  final root = _decode(body);
  final rows = root is Map<String, Object?> ? root['lyrics'] : null;
  if (rows is! List<Object?>) return null;
  final out = StringBuffer();
  for (final row in rows) {
    if (row is! Map<String, Object?>) continue;
    final time = row['time'];
    final text = row['text'];
    if (time is! num || text is! String) continue;
    final line = text.trim();
    if (line.isEmpty) continue;
    out.writeln('[${_stamp(time.toInt())}]${_decodeEntities(line)}');
  }
  final lrc = out.toString();
  return lrc.isEmpty ? null : lrc;
}

String _decodeEntities(String text) => text
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&#39;', "'");

/// The fallback twin of `strip_inline_stamps`: the `<00:13.45>` word stamps
/// an elrc line carries (and parenthesised timings) go; a literal `<3 stays.
String _stripInlineStamps(String text) {
  final out = StringBuffer();
  var i = 0;
  while (i < text.length) {
    final c = text[i];
    final run = (c == '<' || c == '(') ? _stampRun(text, i) : null;
    if (run != null) {
      i += run;
      continue;
    }
    out.write(c);
    i++;
  }
  return out.toString();
}

int? _stampRun(String text, int i) {
  final close = text[i] == '<' ? '>' : ')';
  for (var k = i + 1; k < text.length; k++) {
    final c = text[k];
    if (c == close) {
      final inner = text.substring(i + 1, k);
      final stamp = inner.isNotEmpty &&
          RegExp(r'^[0-9:.,]+$').hasMatch(inner);
      return stamp ? k + 1 - i : null;
    }
    if (c == '<' || c == '(' || c == '>' || c == ')') return null;
  }
  return null;
}

// ── SimpMusic ───────────────────────────────────────────────────────────────

CoreRequest simpmusicSearchRequest(String query) => CoreRequest(
      method: 'GET',
      url: 'https://api-lyrics.simpmusic.org/v1/search'
          '?q=${Uri.encodeQueryComponent(query)}&limit=5',
      headers: const [CoreHeader(name: 'Accept', value: 'application/json')],
    );

List<SimpMusicHit> simpmusicHits(String body) {
  final root = _decode(body);
  final rows = root is Map<String, Object?> ? root['data'] : null;
  if (rows is! List<Object?>) return const [];
  final out = <SimpMusicHit>[];
  for (final row in rows) {
    if (row is! Map<String, Object?>) continue;
    final videoId = row['videoId'];
    if (videoId is! String) continue;
    out.add(SimpMusicHit(
      videoId: videoId,
      title: row['songTitle'] is String ? row['songTitle'] as String : '',
      artist: row['artistName'] is String ? row['artistName'] as String : '',
    ));
  }
  return out;
}

CoreRequest simpmusicLyricsRequest(String videoId) => CoreRequest(
      method: 'GET',
      url: 'https://api-lyrics.simpmusic.org/v1/${Uri.encodeComponent(videoId)}',
      headers: const [CoreHeader(name: 'Accept', value: 'application/json')],
    );

String? simpmusicLyrics(String body) {
  final root = _decode(body);
  final row = _at(root, ['data', 0]);
  if (row is! Map<String, Object?>) return null;
  final synced = row['syncedLyrics'];
  if (synced is String && synced.trim().isNotEmpty) return synced;
  final plain = row['plainLyric'] ?? row['plainLyrics'];
  if (plain is String && plain.trim().isNotEmpty) return plain.trim();
  return null;
}

// ── Paxsenix (the Apple Music lyrics relay) ─────────────────────────────────

CoreRequest paxsenixLyricsRequest(String title, String artist) => CoreRequest(
      method: 'GET',
      url: 'https://lyrics.paxsenix.org/apple-music/lyrics'
          '?title=${Uri.encodeQueryComponent(title)}'
          '&artist=${Uri.encodeQueryComponent(artist)}',
      headers: const [
        CoreHeader(
          name: 'User-Agent',
          value: 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36',
        ),
        CoreHeader(name: 'Accept', value: 'application/json'),
      ],
    );

String? paxsenixLyrics(String body) {
  final root = _decode(body);
  if (root is! Map<String, Object?>) return null;
  final lrc = root['lrc'];
  if (lrc is String && lrc.trim().isNotEmpty) return _stripInlineStamps(lrc);
  final rows = root['content'];
  if (rows is List<Object?>) {
    final out = StringBuffer();
    for (final row in rows) {
      if (row is! Map<String, Object?>) continue;
      final time = row['timestamp'];
      final words = row['text'];
      if (time is! num || words is! List<Object?>) continue;
      final line = words
          .map((w) => w is String
              ? w
              : w is Map<String, Object?> && w['text'] is String
                  ? w['text'] as String
                  : '')
          .join(' ')
          .trim();
      if (line.isEmpty) continue;
      out.writeln('[${_stamp(time.toInt())}]${_decodeEntities(line)}');
    }
    final built = out.toString();
    if (built.trim().isNotEmpty) return built;
  }
  final plain = root['plain'];
  if (plain is String && plain.trim().isNotEmpty) return plain.trim();
  return null;
}

// ── AutoEq ──────────────────────────────────────────────────────────────────

const _isoBands = [
  31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
];

List<EqBand> parseAutoeqBands(String line) {
  final fields = line.split(',')..removeAt(0);
  final pairs = <double, double>{};
  for (var i = 0; i + 1 < fields.length; i += 2) {
    final f = _parseFreq(fields[i].trim());
    final g = _parseGain(fields[i + 1].trim());
    if (f != null && g != null) pairs[f] = g;
  }
  return [
    for (final band in _isoBands)
      () {
        final within = [
          for (final f in pairs.keys)
            if (f / band >= 0.5 && f / band <= 2.0) f,
        ];
        double gain = 0;
        if (within.isNotEmpty) {
          within.sort((a, b) => (band - a).abs().compareTo((band - b).abs()));
          gain = pairs[within.first] ?? 0;
        }
        return EqBand(frequencyHz: band, gainDb: gain);
      }(),
  ];
}

double? _parseFreq(String s) {
  final t = s.toLowerCase();
  final mult = t.endsWith('khz') ? 1000.0 : 1.0;
  final bare = t.replaceAll('khz', '').replaceAll('hz', '').trim();
  final n = double.tryParse(bare);
  return n == null ? null : n * mult;
}

double? _parseGain(String s) {
  var t = s.trim();
  if (t.length >= 2 && t.substring(t.length - 2).toLowerCase() == 'db') {
    t = t.substring(0, t.length - 2).trim();
  }
  return double.tryParse(t);
}
