/// The Dart YouTube Music client: requests copy sora-private's clients, and
/// the parsers find playable songs and direct audio URLs.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/models.dart';
import 'package:sora/net/innertube.dart';

const _search = '''
{"contents": {"tabbedSearchResultsRenderer": {"tabs": [{"tabRenderer": {"content": {"sectionListRenderer": {"contents": [{"musicShelfRenderer": {"contents": [
  {"musicResponsiveListItemRenderer": {
    "playlistItemData": {"videoId": "abc123"},
    "flexColumns": [
      {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Harbour Lights"}]}}},
      {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Mera Low"}, {"text": " \u2022 "}, {"text": "Tide Tables"}, {"text": " \u2022 "}, {"text": "3:45"}]}}}
    ],
    "thumbnail": {"musicThumbnailRenderer": {"thumbnail": {"thumbnails": [{"url": "https://img/s"}, {"url": "https://img/l"}]}}}
  }},
  {"musicResponsiveListItemRenderer": {
    "flexColumns": [{"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "No id"}]}}}]
  }}
]}}]}}}}]}}}
''';

const _player = '''
{"playabilityStatus": {"status": "OK"},
 "streamingData": {"adaptiveFormats": [
   {"itag": 137, "mimeType": "video/mp4", "bitrate": 4000000, "url": "https://v/137"},
   {"itag": 140, "mimeType": "audio/mp4", "bitrate": 130000, "averageBitrate": 129000, "url": "https://v/140"},
   {"itag": 251, "mimeType": "audio/webm", "bitrate": 160000, "averageBitrate": 150000, "contentLength": "3100000", "url": "https://v/251"},
   {"itag": 249, "mimeType": "audio/webm", "bitrate": 56000, "url": "https://v/249"},
   {"itag": 250, "mimeType": "audio/webm", "bitrate": 300000, "signatureCipher": "s=x"}
 ]}}
''';

void main() {
  test('search uses WEB_REMIX and the song filter', () {
    final r = searchRequest('harbour');
    expect(r.method, 'POST');
    expect(r.url, startsWith('https://music.youtube.com/youtubei/v1/search'));
    final body = jsonDecode(r.body!) as Map<String, Object?>;
    expect(body['query'], 'harbour');
    expect(body['params'], songFilter);
    final client = (body['context']! as Map)['client'] as Map;
    expect(client['clientName'], 'WEB_REMIX');
  });

  test('player asks the ANDROID_VR client by default', () {
    final r = playerRequest('abc123', InnerTubeClient.androidVr);
    final body = jsonDecode(r.body!) as Map<String, Object?>;
    expect(body['videoId'], 'abc123');
    final client = (body['context']! as Map)['client'] as Map;
    expect(client['clientName'], 'ANDROID_VR');
    expect(r.headers.any((h) => h.name == 'X-YouTube-Client-Name' && h.value == '28'), isTrue);
  });

  test('search results keep only songs with a video id', () {
    final tracks = parseSearch(_search);
    expect(tracks, hasLength(1));
    final t = tracks.single;
    expect(t.id, 'innertube:abc123');
    expect(t.title, 'Harbour Lights');
    expect(t.artist, 'Mera Low');
    expect(t.album, 'Tide Tables');
    expect(t.durationMs, 225000);
    expect(t.artworkUrl, 'https://img/l');
  });

  test('malformed bodies give no results instead of throwing', () {
    expect(parseSearch('not json'), isEmpty);
    expect(pickStream('not json', Quality.normal), isNull);
  });

  test('streams: audio only, direct URLs only, by quality', () {
    expect(pickStream(_player, Quality.low)!.itag, 249);
    expect(pickStream(_player, Quality.normal)!.itag, 251);
    // 250 is signed (no url), so high falls to the best direct stream.
    expect(pickStream(_player, Quality.high)!.itag, 251);
    expect(pickStream(_player, Quality.normal)!.contentLength, 3100000);
  });

  test('unplayable responses resolve to nothing', () {
    expect(pickStream('{"playabilityStatus": {"status": "LOGIN_REQUIRED"}}', Quality.normal), isNull);
  });
}
