/// YouTube Music (InnerTube) in Dart, ported from sora-private's
/// providers/innertube (YouTubeClient.kt, YouTube.kt).
///
/// The Rust core builds the same requests, but the APK does not link it yet
/// (flutter_rust_bridge codegen is not run in CI), so the core the app runs
/// uses this file to make search and streaming work today.
///
/// Client choice follows sora-private: search through WEB_REMIX; playable
/// audio through ANDROID_VR (no auth), then IOS. The web client returns signed
/// URLs that cannot be played without deciphering, the VR and iOS clients
/// return direct URLs.
library;

import 'dart:convert';

import '../bridge/models.dart';

const _uaWeb =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0';

class InnerTubeClient {
  const InnerTubeClient({
    required this.name,
    required this.version,
    required this.id,
    required this.userAgent,
    this.osName,
    this.osVersion,
    this.origin = 'https://music.youtube.com',
  });

  final String name;
  final String version;
  final String id;
  final String userAgent;
  final String? osName;
  final String? osVersion;
  final String origin;

  static const webRemix = InnerTubeClient(
    name: 'WEB_REMIX',
    version: '1.20260707.12.00',
    id: '67',
    userAgent: _uaWeb,
  );

  static const androidVr = InnerTubeClient(
    name: 'ANDROID_VR',
    version: '1.61.48',
    id: '28',
    userAgent: 'com.google.android.apps.youtube.vr.oculus/1.61.48 (Linux; U; '
        'Android 12; en_US; Oculus Quest 3; Build/SQ3A.220605.009.A1; '
        'Cronet/132.0.6808.3)',
  );

  static const ios = InnerTubeClient(
    name: 'IOS',
    version: '21.03.1',
    id: '5',
    userAgent: 'com.google.ios.youtube/21.03.1 (iPhone16,2; U; CPU iOS 18_2 like Mac OS X;)',
    osVersion: '18.2.22C152',
  );
}

/// sora-private's SearchFilter.FILTER_SONG, URL-decoded for the JSON body.
const songFilter = 'EgWKAQIIAWoKEAkQBRAKEAMQBA==';

CoreRequest innerTubeRequest(
  InnerTubeClient c,
  String endpoint,
  Map<String, Object?> extra, {
  String? visitorData,
}) {
  final client = <String, Object?>{
    'clientName': c.name,
    'clientVersion': c.version,
    'gl': 'US',
    'hl': 'en',
    if (c.osName != null) 'osName': c.osName,
    if (c.osVersion != null) 'osVersion': c.osVersion,
    if (visitorData != null) 'visitorData': visitorData,
  };
  final body = <String, Object?>{
    'context': {'client': client},
    ...extra,
  };
  return CoreRequest(
    method: 'POST',
    url: '${c.origin}/youtubei/v1/$endpoint?prettyPrint=false',
    headers: [
      const CoreHeader(name: 'Content-Type', value: 'application/json'),
      CoreHeader(name: 'User-Agent', value: c.userAgent),
      CoreHeader(name: 'X-YouTube-Client-Name', value: c.id),
      CoreHeader(name: 'X-YouTube-Client-Version', value: c.version),
      CoreHeader(name: 'Origin', value: c.origin),
      CoreHeader(name: 'Referer', value: '${c.origin}/'),
    ],
    body: jsonEncode(body),
  );
}

CoreRequest searchRequest(String query) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'search',
      {'query': query, 'params': songFilter},
    );

CoreRequest playerRequest(String videoId, InnerTubeClient client) =>
    innerTubeRequest(client, 'player', {
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    });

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

Object? _decode(String body) {
  try {
    return jsonDecode(body);
  } on FormatException {
    return null;
  }
}

String? _flexText(Object? r, int column) {
  final runs = _at(r, [
    'flexColumns',
    column,
    'musicResponsiveListItemFlexColumnRenderer',
    'text',
    'runs',
  ]);
  if (runs is! List<Object?>) return null;
  final text = runs
      .map((run) => _at(run, ['text']))
      .whereType<String>()
      .join();
  return text.trim().isEmpty ? null : text;
}

bool _looksLikeDuration(String s) =>
    s.contains(':') && RegExp(r'^[0-9:]+$').hasMatch(s);

int _parseClock(String s) {
  var ms = 0;
  for (final part in s.split(':')) {
    ms = ms * 60 + (int.tryParse(part) ?? 0);
  }
  return ms * 1000;
}

Track? _trackFromRenderer(Object? r) {
  final title = _flexText(r, 0);
  if (title == null) return null;
  final videoId = _at(r, ['playlistItemData', 'videoId']) ??
      _at(r, [
        'overlay',
        'musicItemThumbnailOverlayRenderer',
        'content',
        'musicPlayButtonRenderer',
        'playNavigationEndpoint',
        'watchEndpoint',
        'videoId',
      ]);
  // Without a video id there is nothing to stream.
  if (videoId is! String || videoId.isEmpty) return null;

  final parts = (_flexText(r, 1) ?? '')
      .split('\u2022')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  final artist = parts.firstWhere(
    (p) =>
        !_looksLikeDuration(p) &&
        p.toLowerCase() != 'song' &&
        p.toLowerCase() != 'video',
    orElse: () => '',
  );
  final duration = parts.reversed.firstWhere(_looksLikeDuration, orElse: () => '');
  final album = parts.length > 2 && !_looksLikeDuration(parts[parts.length - 2])
      ? parts[parts.length - 2]
      : null;

  String? artwork;
  final thumbs = _at(r, ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails']);
  if (thumbs is List<Object?> && thumbs.isNotEmpty) {
    final url = _at(thumbs.last, ['url']);
    if (url is String) artwork = url;
  }

  return Track(
    id: 'innertube:$videoId',
    title: title,
    artist: artist,
    album: album == artist ? null : album,
    durationMs: duration.isEmpty ? 0 : _parseClock(duration),
    artworkUrl: artwork,
    provider: 'innertube',
  );
}

/// Every playable song in a `search` response, deduplicated by video id.
List<Track> parseSearch(String body) {
  final root = _decode(body);
  final out = <Track>[];
  final seen = <String>{};
  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      final r = v['musicResponsiveListItemRenderer'];
      if (r != null) {
        final t = _trackFromRenderer(r);
        if (t != null && seen.add(t.id)) out.add(t);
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

/// The audio stream to play from a `player` response, or null when the
/// response is not playable or carries only signed (cipher) URLs.
AudioFormat? pickStream(String body, Quality quality) {
  final root = _decode(body);
  final status = _at(root, ['playabilityStatus', 'status']);
  if (status is String && status != 'OK') return null;
  final formats = _at(root, ['streamingData', 'adaptiveFormats']);
  if (formats is! List<Object?>) return null;

  final audio = <AudioFormat>[];
  for (final f in formats) {
    final mime = _at(f, ['mimeType']);
    final url = _at(f, ['url']);
    final itag = _at(f, ['itag']);
    if (mime is! String || !mime.startsWith('audio/')) continue;
    if (url is! String || itag is! int) continue;
    final avg = _at(f, ['averageBitrate']);
    final peak = _at(f, ['bitrate']);
    final len = _at(f, ['contentLength']);
    audio.add(AudioFormat(
      itag: itag,
      mime: mime,
      bitrateBps: avg is int ? avg : (peak is int ? peak : 0),
      contentLength: len is String ? int.tryParse(len) : (len is int ? len : null),
      url: url,
    ));
  }
  if (audio.isEmpty) return null;
  audio.sort((a, b) => a.bitrateBps.compareTo(b.bitrateBps));
  switch (quality) {
    case Quality.low:
      return audio.first;
    case Quality.high:
      return audio.last;
    case Quality.normal:
      final under = audio.where((a) => a.bitrateBps <= 160000).toList();
      return under.isEmpty ? audio.first : under.last;
  }
}
