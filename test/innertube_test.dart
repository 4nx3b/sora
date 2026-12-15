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

  test('the home feed request browses music home through WEB_REMIX', () {
    final r = browseHomeRequest();
    expect(r.url, startsWith('https://music.youtube.com/youtubei/v1/browse'));
    final body = jsonDecode(r.body!) as Map<String, Object?>;
    expect(body['browseId'], 'FEmusic_home');
    final client = (body['context']! as Map)['client'] as Map;
    expect(client['clientName'], 'WEB_REMIX');
  });

  test('the radio request seeds the autoplay mix with the video', () {
    final r = radioRequest('abc123');
    expect(r.url, startsWith('https://music.youtube.com/youtubei/v1/next'));
    final body = jsonDecode(r.body!) as Map<String, Object?>;
    expect(body['videoId'], 'abc123');
    expect(body['playlistId'], 'RDAMVMabc123');
  });

  test('feed bodies parse into shelves of playable tracks', () {
    const body = '''
{"contents": {"sectionListRenderer": {"contents": [
  {"musicShelfRenderer": {
    "header": {"musicResponsiveHeaderRenderer": {"title": {"runs": [{"text": "Quick picks"}]}}},
    "contents": [
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "q1"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "One"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "A • 3:12"}]}}}
        ]
      }},
      {"musicResponsiveListItemRenderer": {
        "flexColumns": [{"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "No id"}]}}}]
      }}
    ]}},
  {"musicShelfRenderer": {"contents": [
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "q2"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Two"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "B • 2:40"}]}}}
        ]
      }}
  ]}}
]}}}
''';
    final sections = parseFeed(body);
    expect(sections, hasLength(2));
    expect(sections.first.title, 'Quick picks');
    expect(sections.first.tracks.single.id, 'innertube:q1');
    // A shelf without a title still shows, under the generic name.
    expect(sections.last.title, 'From YouTube Music');
    expect(parseFeed('not json'), isEmpty);
    expect(parseFeed('{}'), isEmpty);
  });

  test('radio bodies parse to the watch-next queue and drop the seed', () {
    const body = '''
{"contents": {"playlist": {"playlist": {"contents": [
  {"playlistPanelVideoRenderer": {
    "videoId": "seed", "title": {"runs": [{"text": "Seed"}]},
    "longBylineText": {"runs": [{"text": "A"}]}, "lengthText": {"runs": [{"text": "3:45"}]}
  }},
  {"playlistPanelVideoRenderer": {
    "videoId": "r1", "title": {"runs": [{"text": "Radio One"}]},
    "shortBylineText": {"runs": [{"text": "R"}]}, "lengthText": {"runs": [{"text": "4:00"}]},
    "thumbnail": {"musicThumbnailRenderer": {"thumbnail": {"thumbnails": [{"url": "https://img/r1"}]}}}
  }}
]}}}}
''';
    final withSeedDropped = parseRadio(body, seedId: 'seed');
    expect(withSeedDropped, hasLength(1));
    expect(withSeedDropped.single.id, 'innertube:r1');
    expect(withSeedDropped.single.durationMs, 240000);
    expect(withSeedDropped.single.artworkUrl, 'https://img/r1');

    final keepingSeed = parseRadio(body);
    expect(keepingSeed, hasLength(2));
    expect(keepingSeed.first.id, 'innertube:seed');

    expect(parseRadio('not json'), isEmpty);
    // A renderer without a video id contributes nothing.
    expect(
      parseRadio(
          '{"contents": {"playlist": {"contents": [{"playlistPanelVideoRenderer": {"title": {"runs": [{"text": "x"}]}}}]}}}'),
      isEmpty,
    );
  });

// ── the artist page: songs, albums, singles, similar ──────────────────────



test('the artist search request carries no song filter', () {
  final r = artistSearchRequest('Hana Oyama');
  final body = jsonDecode(r.body!) as Map<String, Object?>;
  expect(body['query'], 'Hana Oyama');
  expect(body.containsKey('params'), isFalse,
      reason: 'the filter would strip the artist row out');
});

test('browse by id carries the browse id and the WEB_REMIX client', () {
  final r = browseRequest('UCHana');
  expect(r.url, startsWith('https://music.youtube.com/youtubei/v1/browse'));
  final body = jsonDecode(r.body!) as Map<String, Object?>;
  expect(body['browseId'], 'UCHana');
  final client = (body['context']! as Map)['client'] as Map;
  expect(client['clientName'], 'WEB_REMIX');
});

test('the artist channel id comes out of a search body', () {
  expect(parseArtistBrowseId(_artistSearch), 'UCHana');
  expect(parseArtistBrowseId('not json'), isNull);
  expect(parseArtistBrowseId('{}'), isNull);
});

test('the artist page parses into songs, albums, singles and similar', () {
  final page = parseArtistPage(_artistPage);
  // The Songs shelf only; the Videos shelf parses the same way but its
  // title keeps it out.
  expect(page.songs, hasLength(2));
  expect(page.songs.first.id, 'innertube:song1');
  expect(page.songs.first.title, 'Night Ferry');
  expect(page.albums, hasLength(1));
  expect(page.albums.single.id, 'MPREb_harbour');
  expect(page.albums.single.title, 'Harbour Songs');
  expect(page.albums.single.artist, 'Hana Oyama');
  expect(page.albums.single.year, 2021);
  expect(page.albums.single.provider, 'innertube');
  expect(page.singles, hasLength(1));
  expect(page.singles.single.title, 'Night Ferry');
  expect(page.singles.single.year, 2023);
  expect(page.similar, hasLength(1));
  expect(page.similar.single.browseId, 'UCMera');
  expect(page.similar.single.name, 'Mera Low');
  expect(page.similar.single.subscribers, '1.2M subscribers');
  expect(parseArtistPage('not json'), isEmpty);
  expect(parseArtistPage('{}'), isEmpty);
});

  test('the canvas video is the smallest playable video format', () {
    const body = '{"playabilityStatus": {"status": "OK"},'
        ' "streamingData": {"adaptiveFormats": ['
        '  {"itag": 251, "mimeType": "audio/webm", "bitrate": 160000, "url": "https://v/251"},'
        '  {"itag": 137, "mimeType": "video/mp4", "width": 1920, "height": 1080, "url": "https://v/137"},'
        '  {"itag": 134, "mimeType": "video/mp4", "width": 640, "height": 360, "url": "https://v/134"},'
        '  {"itag": 160, "mimeType": "video/mp4", "width": 256, "height": 144, "url": "https://v/160"},'
        '  {"itag": 136, "mimeType": "video/mp4", "width": 1280, "height": 720, "signatureCipher": "s=x"}'
        ' ]}}';
    expect(pickVideoUrl(body), 'https://v/160');
    // Unplayable or cipher-only responses answer nothing; the art stays.
    const refused = '{"playabilityStatus": {"status": "LOGIN_REQUIRED"}}';
    expect(pickVideoUrl(refused), isNull);
    const cipherOnly = '{"streamingData": {"adaptiveFormats": ['
        '  {"itag": 136, "mimeType": "video/mp4", "signatureCipher": "s=x"}]}}';
    expect(pickVideoUrl(cipherOnly), isNull);
    expect(pickVideoUrl('not json'), isNull);
  });
}

const _artistSearch = '''
{"contents": {"tabbedSearchResultsRenderer": {"tabs": [{"tabRenderer": {"content": {"sectionListRenderer": {"contents": [
  {"musicCardShelfRenderer": {"title": {"runs": [
    {"text": "Hana Oyama", "navigationEndpoint": {"browseEndpoint": {
      "browseId": "UCHana", "params": "x", "pageType": "MUSIC_PAGE_TYPE_ARTIST"}}}
  ]}, "contents": []}}]}}}}]}}}
''';
const _artistPage = '''
{"contents": {"singleColumnMusicWatchNextResults": {}}, "sectionListRenderer": {"contents": [
  {"musicShelfRenderer": {
    "title": {"runs": [{"text": "Songs"}]},
    "contents": [
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "song1"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Night Ferry"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Hana Oyama"}]}}}
        ]
      }},
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "song2"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Quay Wall"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Hana Oyama"}]}}}
        ]
      }}
    ]}},
  {"musicShelfRenderer": {
    "title": {"runs": [{"text": "Videos"}]},
    "contents": [
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "video1"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Live clip"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Hana Oyama"}]}}}
        ]
      }}
    ]}},
  {"musicCarouselShelfRenderer": {
    "header": {"musicCarouselShelfBasicHeaderRenderer": {"title": {"runs": [{"text": "Albums"}]}}},
    "contents": [
      {"musicTwoRowItemRenderer": {
        "title": {"runs": [{"text": "Harbour Songs"}]},
        "subtitle": {"runs": [
          {"text": "Album"}, {"text": " \u2022 "}, {"text": "Hana Oyama"},
          {"text": " \u2022 "}, {"text": "2021"}
        ]},
        "navigationEndpoint": {"browseEndpoint": {
          "browseId": "MPREb_harbour", "pageType": "MUSIC_PAGE_TYPE_ALBUM"}},
        "thumbnail": {"musicThumbnailRenderer": {"thumbnail": {"thumbnails": [{"url": "https://img/album"}]}}}
      }}
    ]}},
  {"musicCarouselShelfRenderer": {
    "header": {"musicCarouselShelfBasicHeaderRenderer": {"title": {"runs": [{"text": "Singles"}]}}},
    "contents": [
      {"musicTwoRowItemRenderer": {
        "title": {"runs": [{"text": "Night Ferry"}]},
        "subtitle": {"runs": [
          {"text": "Single"}, {"text": " \u2022 "}, {"text": "Hana Oyama"},
          {"text": " \u2022 "}, {"text": "2023"}
        ]},
        "navigationEndpoint": {"browseEndpoint": {
          "browseId": "MPREb_ferry", "pageType": "MUSIC_PAGE_TYPE_ALBUM"}}
      }}
    ]}},
  {"musicCarouselShelfRenderer": {
    "header": {"musicCarouselShelfBasicHeaderRenderer": {"title": {"runs": [{"text": "Similar artists"}]}}},
    "contents": [
      {"musicTwoRowItemRenderer": {
        "title": {"runs": [{"text": "Mera Low"}]},
        "subtitle": {"runs": [{"text": "1.2M subscribers"}]},
        "navigationEndpoint": {"browseEndpoint": {
          "browseId": "UCMera", "pageType": "MUSIC_PAGE_TYPE_ARTIST"}}
      }}
    ]}}
]}}
''';
