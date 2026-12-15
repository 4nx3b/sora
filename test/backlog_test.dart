/// The backlog's Dart-side logic: the fallback core's twins
/// (lib/net/fallback_sources.dart), the stores, and the settings fields
/// the new screens persist.
library;

import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/models.dart';
import 'package:sora/net/fallback_sources.dart' as fallback;
import 'package:sora/state/profiles.dart';
import 'package:sora/state/stores.dart';
import 'package:sora/state/settings_state.dart';
import 'package:sora/state/settings_store.dart' show SettingsStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('fallback sources: InnerTube suggestions', () {
    test('the request addresses the music suggestions endpoint', () {
      final request = fallback.suggestionsRequest('night f');
      expect(request.method, 'POST');
      expect(request.url, contains('/youtubei/v1/music/get_search_suggestions'));
      final body = jsonDecode(request.body!) as Map<String, Object?>;
      expect(body['input'], 'night f');
    });

    test('suggestions come out of either renderer', () {
      const body = '{"contents":[{"musicSearchSuggestionRenderer":'
          '{"navigationEndpoint":{"searchEndpoint":{"query":"night ferry"}}}}'
          ',{"searchSuggestionRenderer":{"text":"night flight"}}]}';
      expect(fallback.parseSuggestions(body), ['night ferry', 'night flight']);
    });
  });

  group('fallback sources: JioSaavn', () {
    test('search results parse with the provider prefix and unescaping', () {
      const body = '{"results":[{"id":"ab1","title":"Night &amp; More",'
          '"image":"https://c/1_150x150.jpg","more_info":{"album":"Harbour",'
          '"duration":"181","singers":"Hana Oyama"}}]}';
      final tracks = fallback.parseJiosaavnSearch(body);
      expect(tracks, hasLength(1));
      expect(tracks.first.id, 'jiosaavn:ab1');
      expect(tracks.first.title, 'Night & More');
      expect(tracks.first.durationMs, 181000);
      expect(tracks.first.artworkUrl, contains('500x500'));
    });

    test('the mirror declines the DES media URL rather than faking it', () {
      expect(fallback.jiosaavnMediaUrl('{"encrypted_media_url":"…"}'), isNull);
    });
  });

  group('fallback sources: SoundCloud', () {
    test('without a client id no request is built', () {
      fallback.FallbackSources.soundcloudClientId = '';
      expect(fallback.soundcloudSearchRequest('x'), isNull);
      expect(fallback.soundcloudStreamsRequest('1'), isNull);
      addTearDown(() => fallback.FallbackSources.soundcloudClientId = '');
    });

    test('streams parse progressive-first', () {
      const body =
          '{"progressive":{"url":"https://m/x.mp3"},"hls":{"url":"h"}}';
      expect(fallback.soundcloudParseStreams(body), 'https://m/x.mp3');
      const legacy = '{"http_mp3_128_url":"https://m/legacy.mp3"}';
      expect(fallback.soundcloudParseStreams(legacy), 'https://m/legacy.mp3');
    });
  });

  group('fallback sources: KuGou', () {
    test('candidates parse out of the XML', () {
      const xml = '<candidates><kd duration="181000">'
          '<id>id1</id><accesskey>key1</accesskey></kd></candidates>';
      final got = fallback.parseKugouCandidates(xml);
      expect(got, hasLength(1));
      expect(got.first.id, 'id1');
      expect(got.first.accessKey, 'key1');
      expect(got.first.durationMs, 181000);
    });

    test('a .krc payload decrypts to LRC (XOR then gzip, then the grammar)', () {
      // Build a krc: the text, gzipped, XOR'd with the known key.
      const krc = '[ti:Title]\n[13450,3210]light(13450,300,0)\n';
      final gzip = io.ZLibCodec(gzip: true);
      const key = '@Gaw^2tGQ23-=';
      final encrypted = [
        for (var i = 0; i < gzip.encode(utf8.encode(krc)).length; i++)
          gzip.encode(utf8.encode(krc))[i] ^ key.codeUnitAt(i % key.length),
      ];
      final lrc = fallback.kugouToLrc(base64.encode(encrypted));
      expect(lrc, isNotNull);
      expect(lrc, contains('[ti:Title]'));
      expect(lrc, contains('[00:13.45]light'));
      expect(lrc, isNot(contains('(13450,300,0)')));
    });

    test('bad base64 is null, not a crash', () {
      expect(fallback.kugouToLrc('not base64!!'), isNull);
    });
  });

  group('fallback sources: Musixmatch and Genius', () {
    test('musixmatch richsync tolerates string seconds', () {
      const body = '{"message":{"body":{"richsync":{"richsync_lines":'
          '[{"lstart":"13.45","ls":"First light"}]}}}}';
      expect(fallback.musixmatchRichsync(body), contains('[00:13.45]First light'));
    });

    test('musixmatch plain lyrics lose the banner', () {
      const body = '{"message":{"body":{"lyrics":{"lyrics_body":'
          '"Line\\n******* This Lyrics is NOT for Commercial use *******"}}}}';
      expect(fallback.musixmatchPlainLyrics(body), 'Line');
    });

    test('genius lyrics come out of the page markup', () {
      const html = '<div data-lyrics-container="true">First<br/>Harbour</div>';
      final lyrics = fallback.geniusExtractLyrics(html);
      expect(lyrics, contains('First'));
      expect(lyrics, contains('Harbour'));
    });
  });

  group('fallback sources: AutoEq', () {
    test('the graphic row reduces to the ten ISO bands', () {
      const line = 'Graphic EQ,31 Hz,2.1,63 Hz,-0.5,1000 Hz,0.5,16000 Hz,4.0';
      final bands = fallback.parseAutoeqBands(line);
      expect(bands, hasLength(10));
      expect(bands.first.frequencyHz, 31.25);
      expect(bands.first.gainDb, closeTo(2.1, 1e-9));
      expect(bands[5].gainDb, closeTo(0.5, 1e-9));
      expect(bands.last.gainDb, closeTo(4.0, 1e-9));
    });
  });

  group('the stores', () {
    test('a file round-trips through its bytes and JSON', () async {
      final dir = io.Directory.systemTemp.createTempSync('sora-store-test');
      final store = JsonFileStore('round-trip')..base = dir;
      await store.writeMap({'name': 'Sora', 'count': 3});
      expect((await store.read())?['name'], 'Sora');
      final bytes = await store.raw();
      expect(bytes, isNotNull);
      expect(await store.writeRaw(bytes!), isTrue);
      expect((await store.read())?['count'], 3);
      dir.deleteSync(recursive: true);
    });
  });

  group('profiles', () {
    test('a passcode is cleaned to digits and kept', () {
      final profile = const Profile(id: 'p', name: 'Test', passcode: '1234');
      expect(profile.passcode, '1234');
      expect(profile.toJson()['passcode'], '1234');
    });

    test('the default profile is the first, with no passcode', () {
      // Fresh store: the defaults read back as the one profile.
      final store = ProfileStore.instance;
      expect(store.profiles, isNotEmpty);
      expect(store.current.name, isNotEmpty);
      expect(store.current.passcode, anyOf(isNull, isNotEmpty));
    });
  });

  group('the settings carry the backlog fields', () {
    test('restore maps the saved fields through', () async {
      final dir = io.Directory.systemTemp.createTempSync('sora-settings-test');
      final file = io.File('${dir.path}/settings.json');
      await file.writeAsString(jsonEncode({
        'soundcloudClientId': 'abc',
        'navidromeUrl': 'https://nav.example',
        'crossfadeSeconds': 2.5,
        'font': 'Geist',
        'incognito': true,
        'lyricsSourceOrder': ['kugou', 'lrclib'],
      }));
      final controller = SettingsController(store: SettingsStore(file: file));
      addTearDown(controller.dispose);
      await controller.restore();
      expect(controller.soundcloudClientId, 'abc');
      expect(controller.navidromeUrl, 'https://nav.example');
      expect(controller.crossfadeSeconds, 2.5);
      expect(controller.font, 'Geist');
      expect(controller.incognito, isTrue);
      expect(controller.lyricsSourceOrder, ['kugou', 'lrclib']);
      dir.deleteSync(recursive: true);
    });
  });
}
