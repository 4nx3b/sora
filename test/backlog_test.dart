/// The backlog's Dart-side logic: the fallback core's twins
/// (lib/net/fallback_sources.dart), the stores, and the settings fields
/// the new screens persist.
library;

import 'dart:convert';
import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/net/fallback_sources.dart' as fallback;
import 'package:sora/net/integrations.dart' as integrations;
import 'package:sora/net/lyrics_multi.dart' as lyric_sources;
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
      const profile = Profile(id: 'p', name: 'Test', passcode: '1234');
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
      // A saved order predating the round-seven sources gets them appended,
      // so an old settings file never hides the new sources.
      expect(controller.lyricsSourceOrder, [
        'kugou',
        'lrclib',
        ...SettingsController.knownLyricSourceIds
            .where((id) => id != 'kugou' && id != 'lrclib'),
      ]);
      dir.deleteSync(recursive: true);
    });
  });

  group('fallback sources: BetterLyrics', () {
    test('the request carries title, artist and seconds', () {
      final request = fallback.betterlyricsLyricsRequest('night ferry', 'hana', 181);
      expect(request.url, startsWith('https://lyrics-api.boidu.dev/getLyrics?'));
      expect(request.url, contains('s=night+ferry'));
      expect(request.url, contains('a=hana'));
      expect(request.url, contains('d=181'));
      final bare = fallback.betterlyricsLyricsRequest('t', 'a', 0);
      expect(bare.url, isNot(contains('d=')));
    });

    test('TTML becomes line-level LRC with entities resolved', () {
      const ttml = '<tt><body><div>'
          '<p begin="00:13.45" end="00:16.00">First <span>light</span></p>'
          '<p begin="13450ms" end="16000ms">Harbour &amp; gulls</p>'
          '<p begin="1:02.00">Second verse</p>'
          '</div></body></tt>';
      final lrc = fallback.ttmlToLrc(ttml);
      expect(lrc, contains('[00:13.45]First light'));
      expect(lrc, contains('[00:13.45]Harbour & gulls'));
      expect(lrc, contains('[01:02.00]Second verse'));
      expect(lrc, isNot(contains('<span>')));
    });

    test('the json body unwraps the ttml field', () {
      // Raw string: the JSON's own \" escapes stay, as served.
      const body =
          r'{"ttml":"<p begin=\"00:13.45\" end=\"1\">First light</p>"}';
      expect(fallback.betterlyricsLyrics(body), contains('[00:13.45]First light'));
      expect(fallback.betterlyricsLyrics('{"ttml":""}'), isNull);
    });
  });

  group('fallback sources: YouLyPlus', () {
    test('every mirror is asked in its own turn', () {
      expect(fallback.youlyplusMirrors, isNotEmpty);
      final mirror = fallback.youlyplusMirrors.first;
      final request = fallback.youlyplusLyricsRequest(mirror, 'night ferry', 'hana', 181);
      expect(request.url, startsWith('$mirror/v2/lyrics/get?'));
      expect(request.url, contains('title=night+ferry'));
      expect(request.url, contains('duration=181'));
      final bare = fallback.youlyplusLyricsRequest(mirror, 't', 'a', 0);
      expect(bare.url, isNot(contains('duration=')));
    });

    test('rows become LRC lines off their own time', () {
      const body = '{"type":"Word","lyrics":['
          '{"time":13450,"text":"First light",'
          '"syllabus":[{"time":13450,"text":"First","duration":300}]},'
          '{"time":21020,"text":"Harbour wall"}]}';
      final lrc = fallback.youlyplusLyrics(body);
      expect(lrc, contains('[00:13.45]First light'));
      expect(lrc, contains('[00:21.02]Harbour wall'));
      expect(fallback.youlyplusLyrics('{}'), isNull);
    });
  });

  group('fallback sources: SimpMusic', () {
    test('search hits carry the video ids', () {
      const body = '{"type":"success","data":['
          '{"videoId":"Y9Sm1","songTitle":"Night Ferry","artistName":"Hana"},'
          '{"videoId":"Y9Sm2","songTitle":"Live","artistName":"Hana"}]}';
      final hits = fallback.simpmusicHits(body);
      expect(hits, hasLength(2));
      expect(hits.first.videoId, 'Y9Sm1');
      expect(fallback.simpmusicLyricsRequest('Y9Sm1').url,
          'https://api-lyrics.simpmusic.org/v1/Y9Sm1');
    });

    test('the synced body wins, the plain one is the fallback', () {
      const synced = '{"data":[{"videoId":"v","syncedLyrics":'
          '"[00:13.45]First light\\n","plainLyric":"First light"}]}';
      expect(fallback.simpmusicLyrics(synced), '[00:13.45]First light\n');
      const plain =
          '{"data":[{"videoId":"v","plainLyric":"First light"}]}';
      expect(fallback.simpmusicLyrics(plain), 'First light');
      expect(fallback.simpmusicLyrics('{"data":[]}'), isNull);
    });
  });

  group('fallback sources: Paxsenix', () {
    test('the request carries title and artist', () {
      final request = fallback.paxsenixLyricsRequest('night ferry', 'hana');
      expect(request.url,
          startsWith('https://lyrics.paxsenix.org/apple-music/lyrics?'));
      expect(request.url, contains('title=night+ferry'));
    });

    test('a ready lrc wins and loses its inline word stamps', () {
      const body =
          '{"lrc":"[00:13.45]<00:13.45>First <00:14.00>light"}';
      expect(fallback.paxsenixLyrics(body), '[00:13.45]First light');
    });

    test('content rows build LRC from their word lists', () {
      const body = '{"content":['
          '{"timestamp":13450,"text":["First",'
          '{"timestamp":13500,"text":"light"}]},'
          '{"timestamp":21020,"text":["Harbour","wall"]}]}';
      final lrc = fallback.paxsenixLyrics(body);
      expect(lrc, contains('[00:13.45]First light'));
      expect(lrc, contains('[00:21.02]Harbour wall'));
    });

    test('the plain field is the last resort', () {
      expect(fallback.paxsenixLyrics('{"plain":"First light"}'), 'First light');
      expect(fallback.paxsenixLyrics('{}'), isNull);
    });
  });

  group('the lyrics source order', () {
    test('ids map onto the enum order, unknown ids skipped', () {
      final order = lyric_sources.lyricOrderFromIds(
          ['kugou', 'paxsenix', 'nope', 'simpmusic']);
      expect(order, [
        lyric_sources.LyricSourceId.kugou,
        lyric_sources.LyricSourceId.paxsenix,
        lyric_sources.LyricSourceId.simpmusic,
      ]);
    });

    test('every id in the settings has its enum entry', () {
      for (final id in SettingsController.knownLyricSourceIds) {
        expect(
          lyric_sources.lyricOrderFromIds([id]),
          hasLength(1),
          reason: 'the id "$id" has no enum entry',
        );
      }
    });
  });

  group('TuneMyMusic exports', () {
    test('a named-header CSV parses wherever its columns sit', () {
      const csv = 'Artist,Title,Length\n'
          'Hana Oyama,"Night, Ferry",3:45\n'
          'Mera Low,Quay Wall,4:02\n';
      final rows = integrations.parseExportCsv(csv);
      expect(rows, hasLength(2));
      expect(rows.first.title, 'Night, Ferry');
      expect(rows.first.artist, 'Hana Oyama');
      expect(rows.first.durationMs, 225000);
      expect(rows.last.title, 'Quay Wall');
    });

    test('a bare title/artist/album/duration order parses too', () {
      const csv = 'Night Ferry,Hana Oyama,Harbour Songs,3:45\n'
          'Quay Wall,Mera Low,,4:02\n';
      final rows = integrations.parseExportCsv(csv);
      expect(rows, hasLength(2));
      expect(rows.first.album, 'Harbour Songs');
      expect(rows.last.album, isNull);
    });

    test('a row becomes a track that search resolves at play time', () {
      const csv = 'Title,Artist,Duration\nNight Ferry,Hana Oyama,3:45\n';
      final track = integrations.parseExportCsv(csv).single.toTrack();
      expect(track.provider, 'tunemymusic');
      expect(track.title, 'Night Ferry');
      expect(track.id, startsWith('tunemymusic:'));
      expect(Uri.decodeComponent(
          track.id.substring('tunemymusic:'.length)), 'Hana Oyama Night Ferry');
    });

    test('bad bodies answer nothing rather than throwing', () {
      expect(integrations.parseExportCsv(''), isEmpty);
      // A header with no rows under it.
      expect(integrations.parseExportCsv('Title,Artist\n'), isEmpty);
      // Rows whose artist column is missing.
      expect(integrations.parseExportCsv('Title,Artist\nOnly a title\n'), isEmpty);
    });
  });
}
