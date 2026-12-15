/// Synced lyrics from LRCLIB: the request shape and the leniency rules.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sora/net/lyrics_client.dart';

void main() {
  group('LyricsClient', () {
    test('searchLrc takes the first synced, non-instrumental hit', () async {
      Uri? sent;
      final client = LyricsClient(client: MockClient((req) async {
        sent = req.url;
        final body = jsonEncode([
          {
            'id': 1,
            'trackName': 'Song',
            'artistName': 'A',
            'instrumental': true,
            'plainLyrics': 'la',
            'syncedLyrics': null,
          },
          {
            'id': 2,
            'trackName': 'Song (Remastered 2011)',
            'artistName': 'A',
            'instrumental': false,
            'plainLyrics': 'la la',
            'syncedLyrics':
                '[00:01.00] first line\n[00:04.00] second line',
          },
        ]);
        return http.Response(body, 200);
      }));
      final lrc = await client.searchLrc('Song (Remastered 2011)', 'A');
      expect(lrc, startsWith('[00:01.00]'));
      // The cleaned title reached the query.
      expect(sent!.queryParameters['track_name'], 'Song');
      expect(sent!.queryParameters['artist_name'], 'A');
      client.close();
    });

    test('nothing usable comes back as null, never a throw', () async {
      final client = LyricsClient(client: MockClient((req) async {
        return http.Response(
          jsonEncode([
            {'instrumental': true, 'syncedLyrics': null},
          ]),
          200,
        );
      }));
      expect(await client.searchLrc('Song', 'A'), isNull);

      final failing = LyricsClient(
        client: MockClient((req) async => http.Response('err', 500)),
      );
      expect(await failing.searchLrc('Song', 'A'), isNull);
      client.close();
      failing.close();
    });

    test('an empty title never sends a request', () async {
      var called = false;
      final client = LyricsClient(
        client: MockClient((req) async {
          called = true;
          return http.Response('[]', 200);
        }),
      );
      expect(await client.searchLrc('  ', 'A'), isNull);
      expect(called, isFalse);
      client.close();
    });
  });
}
