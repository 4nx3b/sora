/// The signed-in InnerTube requests: the Cookie and SAPISIDHASH
/// Authorization ride along, and the account's library parses.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/net/innertube.dart' as innertube;

void main() {
  test('the signed-in requests carry the session credentials', () {
    final request = innertube.playerRequest(
      'abc',
      innertube.InnerTubeClient.androidMusic,
      auth: const innertube.InnerTubeAuth(
        cookie: 'SAPISID=x; SID=y',
        authorization: 'SAPISIDHASH 123_abc',
      ),
    );
    final headers = {
      for (final h in request.headers) h.name: h.value,
    };
    expect(headers['Cookie'], 'SAPISID=x; SID=y');
    expect(headers['Authorization'], 'SAPISIDHASH 123_abc');
    // ANDROID_MUSIC carries the Android context fields the app itself sends.
    final body = jsonDecode(request.body!) as Map<String, Object?>;
    final context = body['context']! as Map<String, Object?>;
    final client = context['client']! as Map<String, Object?>;
    expect(client['clientName'], 'ANDROID_MUSIC');
    expect(client['androidSdkVersion'], 35);
  });

  test('a request without a session has neither header', () {
    final request = innertube.searchRequest('anything');
    final names = request.headers.map((h) => h.name);
    expect(names.contains('Cookie'), isFalse);
    expect(names.contains('Authorization'), isFalse);
  });

  test('the library endpoints browse the right ids', () {
    const auth = innertube.InnerTubeAuth(cookie: 'c', authorization: 'a');
    for (final (request, id) in [
      (innertube.likedSongsRequest(auth), 'FEmusic_liked_songs'),
      (innertube.historyRequest(auth), 'FEmusic_history'),
      (innertube.libraryRequest(auth), 'FEmusic_library'),
      (innertube.playlistRequest('PL123', auth), 'VLPL123'),
    ]) {
      final body = jsonDecode(request.body!) as Map<String, Object?>;
      expect(body['browseId'], id);
      expect(request.headers.map((h) => h.name).contains('Cookie'), isTrue);
    }
  });

  test('liked songs, history and playlists parse from a library page', () {
    // The shape a browse response carries: list items for the tracks,
    // two-row tiles for the playlists.
    final body = jsonEncode({
      'contents': {
        'singleColumnMusicSectionListRenderer': {
          'contents': [
            {
              'musicResponsiveListItemRenderer': {
                'playlistItemData': {'videoId': 'v1'},
                'flexColumns': [
                  {
                    'musicResponsiveListItemFlexColumnRenderer': {
                      'text': {'runs': [ {'text': 'Loved Song'} ]},
                    },
                  },
                  {
                    'musicResponsiveListItemFlexColumnRenderer': {
                      'text': {
                        'runs': [
                          {'text': 'An Artist'},
                          {'text': ' • '},
                          {'text': '3:41'},
                        ],
                      },
                    },
                  },
                ],
              },
            },
          ],
        },
        'musicShelfRenderer': {
          'contents': [
            {
              'musicTwoRowItemRenderer': {
                'title': {'runs': [ {'text': 'Road Trip 2025'} ]},
                'subtitle': {'runs': [ {'text': '42 songs'} ]},
                'navigationEndpoint': {
                  'browseEndpoint': {
                    'browseId': 'VLPLroad123',
                    'browseId2': 'ignored',
                  },
                },
              },
            },
          ],
        },
      },
    });

    final tracks = innertube.parseTracks(body);
    expect(tracks.length, 1);
    expect(tracks.first.title, 'Loved Song');
    expect(tracks.first.artist, 'An Artist');

    final playlists = innertube.parsePlaylists(body);
    expect(playlists.length, 1);
    expect(playlists.first.id, 'PLroad123');
    expect(playlists.first.title, 'Road Trip 2025');
    expect(playlists.first.subtitle, '42 songs');
  });

  test('the account name reads out of the account response', () {
    final body = jsonEncode({
      'accountName': {
        'accountName': {'runs': [ {'text': 'Someone'} ]},
      },
    });
    expect(innertube.parseAccountName(body), 'Someone');

    final plain = jsonEncode({'accountName': 'Someone Else'});
    expect(innertube.parseAccountName(plain), 'Someone Else');
  });
}
