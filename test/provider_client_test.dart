/// The network path: Rust builds the request, Dart sends it unchanged and
/// hands the body back. Every failure is null so the UI can fall back.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sora/bridge/models.dart';
import 'package:sora/bridge/sora_core.dart';
import 'package:sora/net/provider_client.dart';

class _FakeCore implements SoraCore {
  CoreRequest? search;
  String? ingested;
  String? playerVideoId;

  @override
  Future<CoreRequest?> searchHttpRequest(String query) async => search;

  @override
  Future<List<Track>> ingestSearchResults(String query, String body) async {
    ingested = body;
    return const [
      Track(
        id: 'innertube:x',
        title: 'Harbour Wall',
        artist: 'Mera Low',
        durationMs: 1000,
        provider: 'innertube',
      ),
    ];
  }

  @override
  Future<List<Track>> rankTracks(String query, List<Track> tracks) async =>
      tracks;

  @override
  Future<CoreRequest?> playerHttpRequest(String videoId) async {
    playerVideoId = videoId;
    return const CoreRequest(
      method: 'POST',
      url: 'https://music.example/youtubei/v1/player',
      headers: [],
      body: '{}',
    );
  }

  @override
  Future<AudioFormat?> resolveStream(String body) async => const AudioFormat(
        itag: 251,
        mime: 'audio/webm; codecs="opus"',
        bitrateBps: 140000,
        url: 'https://media.example/251',
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('search sends the request as Rust built it and returns ranked tracks', () async {
    final core = _FakeCore()
      ..search = const CoreRequest(
        method: 'POST',
        url: 'https://music.example/youtubei/v1/search',
        headers: [CoreHeader(name: 'X-Test', value: '1')],
        body: '{"query":"harbour"}',
      );
    final client = ProviderClient(
      core: core,
      client: MockClient((req) async {
        expect(req.method, 'POST');
        expect(req.url.path, '/youtubei/v1/search');
        expect(req.headers['X-Test'], '1');
        expect(req.body, '{"query":"harbour"}');
        return http.Response('{"contents":{}}', 200);
      }),
    );
    final results = await client.search('harbour');
    expect(results, hasLength(1));
    expect(core.ingested, '{"contents":{}}');
  });

  test('no request (offline or no core) means no HTTP and null', () async {
    var called = false;
    final client = ProviderClient(
      core: _FakeCore(),
      client: MockClient((req) async {
        called = true;
        return http.Response('', 200);
      }),
    );
    expect(await client.search('harbour'), isNull);
    expect(called, isFalse);
  });

  test('an HTTP error is null, not an exception', () async {
    final core = _FakeCore()
      ..search = const CoreRequest(
        method: 'POST',
        url: 'https://music.example/youtubei/v1/search',
        headers: [],
      );
    final client = ProviderClient(
      core: core,
      client: MockClient((req) async => http.Response('nope', 503)),
    );
    expect(await client.search('harbour'), isNull);
    expect(core.ingested, isNull);
  });

  test('resolve strips the provider prefix and returns the chosen stream', () async {
    final core = _FakeCore();
    final client = ProviderClient(
      core: core,
      client: MockClient((req) async => http.Response('{}', 200)),
    );
    final format = await client.resolve(const Track(
      id: 'innertube:abc123',
      title: 'Harbour Wall',
      artist: 'Mera Low',
      durationMs: 1000,
      provider: 'innertube',
    ));
    expect(core.playerVideoId, 'abc123');
    expect(format?.url, 'https://media.example/251');
  });

  test('tracks from other providers are not sent to InnerTube', () async {
    final core = _FakeCore();
    final client = ProviderClient(
      core: core,
      client: MockClient((req) async => http.Response('{}', 200)),
    );
    final format = await client.resolve(const Track(
      id: 'sample:1',
      title: 'Harbour Wall',
      artist: 'Mera Low',
      durationMs: 1000,
      provider: 'sample',
    ));
    expect(format, isNull);
    expect(core.playerVideoId, isNull);
  });

  _homeFeedTests();
  _radioTests();
}

const _feedBody = '''
{"contents": {"sectionListRenderer": {"contents": [
  {"musicShelfRenderer": {
    "header": {"musicResponsiveHeaderRenderer": {"title": {"runs": [{"text": "Quick picks"}]}}},
    "contents": [
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "q1"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "First Song"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Artist A"}, {"text": " • "}, {"text": "3:12"}]}}}
        ],
        "thumbnail": {"musicThumbnailRenderer": {"thumbnail": {"thumbnails": [{"url": "https://img/q1"}]}}}
      }},
      {"musicResponsiveListItemRenderer": {
        "flexColumns": [{"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "No id"}]}}}]
      }}
    ]}},
  {"musicShelfRenderer": {"contents": [
      {"musicResponsiveListItemRenderer": {
        "playlistItemData": {"videoId": "q2"},
        "flexColumns": [
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Second Song"}]}}},
          {"musicResponsiveListItemFlexColumnRenderer": {"text": {"runs": [{"text": "Artist B"}, {"text": " • "}, {"text": "2:40"}]}}}
        ]
      }}
  ]}}
]}}}
''';

const _nextBody = '''
{"contents": {"singleColumnMusicWatchNextResultsRenderer": {"playlist": {"playlist": {"contents": [
  {"playlistPanelVideoRenderer": {
    "videoId": "seed1", "title": {"runs": [{"text": "Seed Song"}]},
    "longBylineText": {"runs": [{"text": "Artist A"}]},
    "lengthText": {"runs": [{"text": "3:45"}]}
  }},
  {"playlistPanelVideoRenderer": {
    "videoId": "r1", "title": {"runs": [{"text": "Radio One"}]},
    "shortBylineText": {"runs": [{"text": "Artist R"}]},
    "lengthText": {"runs": [{"text": "4:00"}]},
    "thumbnail": {"musicThumbnailRenderer": {"thumbnail": {"thumbnails": [{"url": "https://img/r1"}]}}}
  }},
  {"playlistPanelVideoRenderer": {
    "videoId": "r1", "title": {"runs": [{"text": "Radio One"}]},
    "shortBylineText": {"runs": [{"text": "Artist R"}]}
  }}
]}}}}}
''';

void _homeFeedTests() {
  test('homeFeed fetches the browse and parses its shelves', () async {
    Uri? sent;
    final client = ProviderClient(
      core: _FakeCore(),
      client: MockClient((req) async {
        sent = req.url;
        // utf-8 bytes: the body carries bullets, and a plain
        // http.Response(string) would encode it as latin1 and throw.
        return http.Response.bytes(utf8.encode(_feedBody), 200,
            headers: const {'content-type': 'application/json; charset=utf-8'});
      }),
    );
    final sections = await client.homeFeed();
    expect(sections, isNotNull);
    expect(sections, hasLength(2));
    expect(sections!.first.title, 'Quick picks');
    expect(sections.first.tracks, hasLength(1));
    expect(sections.first.tracks.single.id, 'innertube:q1');
    expect(sent!.path, '/youtubei/v1/browse');
    client.close();
  });

  test('a feed with nothing playable is null, not an empty screen', () async {
    final client = ProviderClient(
      core: _FakeCore(),
      client: MockClient(
          (req) async => http.Response('{"contents": {}}', 200)),
    );
    expect(await client.homeFeed(), isNull);
    client.close();
  });
}

void _radioTests() {
  const seed = Track(
    id: 'innertube:seed1',
    title: 'Seed Song',
    artist: 'Artist A',
    durationMs: 225000,
    provider: 'innertube',
  );

  test('radio drops the seed, dedupes, and keeps order', () async {
    Uri? sent;
    final client = ProviderClient(
      core: _FakeCore(),
      client: MockClient((req) async {
        sent = req.url;
        return http.Response(_nextBody, 200);
      }),
    );
    final queue = await client.radio(seed);
    expect(queue, isNotNull);
    expect(queue, hasLength(1));
    expect(queue!.single.id, 'innertube:r1');
    expect(queue.single.artist, 'Artist R');
    expect(queue.single.durationMs, 240000);
    expect(sent!.path, '/youtubei/v1/next');
    client.close();
  });

  test('radio of a non-innertube track is null without a request', () async {
    var called = false;
    final client = ProviderClient(
      core: _FakeCore(),
      client: MockClient((req) async {
        called = true;
        return http.Response(_nextBody, 200);
      }),
    );
    expect(
      await client.radio(const Track(
        id: 'local:1',
        title: 'x',
        artist: 'y',
        durationMs: 0,
        provider: 'local',
      )),
      isNull,
    );
    expect(called, isFalse);
    client.close();
  });
}
