/// The network path: Rust builds the request, Dart sends it unchanged and
/// hands the body back. Every failure is null so the UI can fall back.
library;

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
}
