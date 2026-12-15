/// The registry reader (Mornye's registry.json contract): parsing,
/// leniency, and the request shapes.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sora/net/extension_repo.dart';

void main() {
  group('parseRegistry', () {
    test('reads a registry with snake_case and camelCase keys', () {
      const body = '''
{
  "name": "Community extensions",
  "version": 2,
  "extensions": [
    {
      "id": "better-lyrics",
      "name": "better-lyrics",
      "display_name": "Better Lyrics",
      "version": "1.4.0",
      "description": "Word-by-word lyrics",
      "download_url": "https://example.com/pkg/better-lyrics.mornye-ext",
      "category": "lyrics",
      "downloads": 1234
    },
    {
      "id": "meta-brainz",
      "displayName": "MetaBrainz",
      "downloadUrl": "https://example.com/pkg/meta.mornye-ext"
    }
  ]
}
''';
      final r = parseRegistry(body);
      expect(r.name, 'Community extensions');
      expect(r.entries, hasLength(2));
      expect(r.entries.first.label, 'Better Lyrics');
      expect(r.entries.first.version, '1.4.0');
      expect(r.entries.first.downloads, 1234);
      expect(r.entries.last.label, 'MetaBrainz');
      expect(
          r.entries.last.downloadUrl, 'https://example.com/pkg/meta.mornye-ext');
    });

    test('entries without a usable download URL are dropped, not fatal', () {
      const body = '''
{"extensions": [
  {"id": "ok", "name": "ok", "download_url": "https://x/p.mornye-ext"},
  {"id": "no-url", "name": "no-url"},
  {"id": "relative", "name": "relative", "download_url": "pkg/relative.mornye-ext"},
  "not-an-object"
]}
''';
      final r = parseRegistry(body);
      expect(r.entries, hasLength(1));
      expect(r.entries.single.id, 'ok');
    });

    test('broken JSON and wrong shapes give an empty registry', () {
      expect(parseRegistry('not json').entries, isEmpty);
      expect(parseRegistry('[]').entries, isEmpty);
      expect(parseRegistry('{"extensions": "nope"}').entries, isEmpty);
    });
  });

  group('ExtensionRegistryClient', () {
    test('fetch sends the URL as given and parses the body', () async {
      Uri? sent;
      final client = ExtensionRegistryClient(client: MockClient((req) async {
        sent = req.url;
        return http.Response(
          '{"name":"R","extensions":[{"id":"a","name":"a","version":"1","download_url":"https://x/a.mornye-ext"}]}',
          200,
        );
      }));
      final r = await client.fetch('https://repos.example/registry.json');
      expect(sent.toString(), 'https://repos.example/registry.json');
      expect(r.entries.single.id, 'a');
      client.close();
    });

    test('non-2xx and bad URLs throw; the caller shows the message', () async {
      final client = ExtensionRegistryClient(
        client: MockClient((req) async => http.Response('gone', 404)),
      );
      expect(() => client.fetch('https://repos.example/registry.json'),
          throwsA(isA<HttpException>()));
      expect(
          () => client.fetch('not a url'), throwsA(isA<FormatException>()));
      client.close();
    });

    test('downloadPackage returns the package bytes', () async {
      final entry = RegistryEntry.fromJson(const {
        'id': 'a',
        'name': 'a',
        'version': '1',
        'download_url': 'https://x/a.mornye-ext',
      });
      final client = ExtensionRegistryClient(client: MockClient((req) async {
        return http.Response.bytes([1, 2, 3, 4], 200);
      }));
      expect(await client.downloadPackage(entry), [1, 2, 3, 4]);
      client.close();
    });
  });
}
