/// YouTube Music (InnerTube) in Dart, ported from sora-private's
/// providers/innertube (YouTubeClient.kt, YouTube.kt).
///
/// The Rust core builds the same requests, but the APK does not link it yet
/// (flutter_rust_bridge codegen is not run in CI), so the core the app runs
/// uses this file to make search and streaming work today.
///
/// Client choice follows sora-private: search through WEB_REMIX. For the
/// audio, YouTube now answers the no-login clients with LOGIN_REQUIRED
/// (“Sign in to confirm you're not a bot”), so playback goes through the
/// signed-in session's cookies first — the ANDROID_MUSIC client with the
/// Cookie header and the SAPISIDHASH Authorization that InnerTube asks for
/// — and the ANDROID_VR and IOS clients remain the no-sign-in fallbacks.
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
    this.androidSdkVersion,
    this.origin = 'https://music.youtube.com',
  });

  final String name;
  final String version;
  final String id;
  final String userAgent;
  final String? osName;
  final String? osVersion;
  final int? androidSdkVersion;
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

  /// The signed-in client: with the session's cookies this is the one that
  /// answers the player endpoint with direct audio URLs (it is the client
  /// the YouTube Music app itself speaks).
  static const androidMusic = InnerTubeClient(
    name: 'ANDROID_MUSIC',
    version: '9.38.53',
    id: '21',
    userAgent: 'com.google.android.apps.youtube.music/9.38.53 '
        '(Linux; U; Android 15; US) arm64',
    osName: 'Android',
    osVersion: '15',
    androidSdkVersion: 35,
  );
}

/// A signed-in request's credentials: the browser cookie header and the
/// SAPISIDHASH authorization built from it (lib/net/ytm_auth.dart).
class InnerTubeAuth {
  const InnerTubeAuth({this.cookie, this.authorization});

  final String? cookie;
  final String? authorization;

  bool get isEmpty => cookie == null && authorization == null;
}

/// sora-private's SearchFilter.FILTER_SONG, URL-decoded for the JSON body.
const songFilter = 'EgWKAQIIAWoKEAkQBRAKEAMQBA==';

CoreRequest innerTubeRequest(
  InnerTubeClient c,
  String endpoint,
  Map<String, Object?> extra, {
  String? visitorData,
  InnerTubeAuth? auth,
}) {
  final client = <String, Object?>{
    'clientName': c.name,
    'clientVersion': c.version,
    'gl': 'US',
    'hl': 'en',
    if (c.osName != null) 'osName': c.osName,
    if (c.osVersion != null) 'osVersion': c.osVersion,
    if (c.androidSdkVersion != null) 'androidSdkVersion': c.androidSdkVersion,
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
      // The signed-in session: InnerTube authorises on these two headers.
      if (auth?.cookie != null)
        CoreHeader(name: 'Cookie', value: auth!.cookie!),
      if (auth?.authorization != null)
        CoreHeader(name: 'Authorization', value: auth!.authorization!),
    ],
    body: jsonEncode(body),
  );
}

CoreRequest searchRequest(String query) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'search',
      {'query': query, 'params': songFilter},
    );

/// YouTube Music's home feed: `browse` with the music-home browse id, as
/// sora-private's InnerTube does for its home shelves.
CoreRequest browseHomeRequest({InnerTubeAuth? auth}) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {'browseId': 'FEmusic_home'},
      auth: auth,
    );

/// A track's radio: `next` with the video id and its autoplay-mix playlist,
/// which the API answers with the up-next queue for that seed.
CoreRequest radioRequest(String videoId, {InnerTubeAuth? auth}) =>
    innerTubeRequest(
      InnerTubeClient.webRemix,
      'next',
      {'videoId': videoId, 'playlistId': 'RDAMVM$videoId', 'isSkeleton': false},
      auth: auth,
    );

CoreRequest playerRequest(
  String videoId,
  InnerTubeClient client, {
  InnerTubeAuth? auth,
}) =>
    innerTubeRequest(client, 'player', {
      'videoId': videoId,
      'contentCheckOk': true,
      'racyCheckOk': true,
    }, auth: auth);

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
List<Track> parseSearch(String body) => parseTracks(body);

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

/// One shelf of the home feed: a title and its playable tracks.
class FeedSection {
  const FeedSection({required this.title, required this.tracks});

  final String title;
  final List<Track> tracks;

  bool get isEmpty => tracks.isEmpty;
}

String _runsText(Object? v) {
  final runs = v is Map<String, Object?> ? v['runs'] : null;
  if (runs is! List<Object?>) {
    final direct = v is Map<String, Object?> ? v['text'] : null;
    return direct is String ? direct : '';
  }
  return runs.map((run) => _at(run, ['text'])).whereType<String>().join();
}

String? _firstThumbUrl(Object? r) {
  for (final key in const ['thumbnail', 'thumbnails']) {
    final thumbs = r is Map<String, Object?> ? r[key] : null;
    if (thumbs is List<Object?> && thumbs.isNotEmpty) {
      final url = _at(thumbs.last, ['url']);
      if (url is String && url.isNotEmpty) return url;
    }
  }
  // The two common thumbnail wrappers.
  for (final wrapper in const [
    ['thumbnail', 'musicThumbnailRenderer', 'thumbnail', 'thumbnails'],
    ['thumbnail', 'squareThumbnailRenderer', 'thumbnail', 'thumbnails'],
  ]) {
    final thumbs = _at(r, wrapper);
    if (thumbs is List<Object?> && thumbs.isNotEmpty) {
      final url = _at(thumbs.last, ['url']);
      if (url is String && url.isNotEmpty) return url;
    }
  }
  return null;
}

/// The home feed's sections, each with the songs that can actually be played
/// from a `browse` response. Non-playable items (pure navigation links,
/// artist tiles without a video) are skipped rather than shown dead.
List<FeedSection> parseFeed(String body) {
  final root = _decode(body);
  if (root is! Map<String, Object?>) return const [];

  final sections = <FeedSection>[];

  void addShelf(Object? shelf) {
    if (shelf is! Map<String, Object?>) return;
    final title = _runsText(
          _at(shelf, ['header', 'musicResponsiveHeaderRenderer', 'title']) ??
              _at(shelf, [
                'header',
                'musicCarouselShelfBasicHeaderRenderer',
                'title',
              ]),
        ).trim();
    // Dedupe within a shelf; the same song may legitimately appear in two.
    final seen = <String>{};
    final tracks = <Track>[];

    void collect(Object? v) {
      if (v is Map<String, Object?>) {
        final r = v['musicResponsiveListItemRenderer'];
        if (r is Map<String, Object?>) {
          final t = _trackFromRenderer(r);
          if (t != null && seen.add(t.id)) tracks.add(t);
        }
        for (final child in v.values) {
          collect(child);
        }
      } else if (v is List<Object?>) {
        for (final child in v) {
          collect(child);
        }
      }
    }

    collect(_at(shelf, ['contents']));

    if (tracks.isNotEmpty) {
      sections.add(FeedSection(
        title: title.isEmpty ? 'From YouTube Music' : title,
        tracks: tracks,
      ));
    }
  }

  // Sections arrive under sectionListRenderer, or as flat
  // musicCarouselShelfRenderers when the feed is the newer layout.
  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      final sectionList = v['sectionListRenderer'];
      if (sectionList is Map<String, Object?>) {
        final contents = sectionList['contents'];
        if (contents is List<Object?>) {
          for (final section in contents) {
            addShelf(_at(section, ['musicShelfRenderer']) ??
                _at(section, ['musicCarouselShelfRenderer']));
          }
          // Only the outermost sectionList is the feed's own.
          return;
        }
      }
      final shelf = v['musicCarouselShelfRenderer'];
      if (shelf is Map<String, Object?>) addShelf(shelf);
      for (final child in v.values) {
        if (child != sectionList) walk(child);
      }
    } else if (v is List<Object?>) {
      for (final child in v) {
        walk(child);
      }
    }
  }

  walk(root);
  return sections;
}

/// A track's radio queue from a `next` response: every playable entry of the
/// watch-next panel, deduplicated by video id, with [seedId] itself dropped.
List<Track> parseRadio(String body, {String? seedId}) {
  final root = _decode(body);
  if (root is! Map<String, Object?>) return const [];

  final out = <Track>[];
  final seen = <String>{};

  void fromPanel(Object? r) {
    if (r is! Map<String, Object?>) return;
    final videoId = r['videoId'];
    if (videoId is! String || videoId.isEmpty) return;
    if (!seen.add(videoId)) return;

    final title = _runsText(r['title']);
    if (title.trim().isEmpty) return;

    final byline = _runsText(r['longBylineText'] ?? r['shortBylineText']);
    final length = _runsText(r['lengthText']);
    final artwork = _firstThumbUrl(
      _at(r, ['thumbnail', 'musicThumbnailRenderer', 'thumbnail']) ??
          _at(r, ['thumbnail', 'squareThumbnailRenderer', 'thumbnail']),
    );

    out.add(Track(
      id: 'innertube:$videoId',
      title: title,
      artist: byline.trim(),
      album: null,
      durationMs: _looksLikeDuration(length) ? _parseClock(length) : 0,
      artworkUrl: artwork,
      provider: 'innertube',
    ));
  }

  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      final panel = v['playlistPanelVideoRenderer'];
      if (panel is Map<String, Object?>) fromPanel(panel);
      // The same renderer also appears in plain shelves of the next page.
      final item = v['musicResponsiveListItemRenderer'];
      if (item is Map<String, Object?>) {
        final t = _trackFromRenderer(item);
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
  if (seedId != null) {
    out.removeWhere((t) => t.id == 'innertube:$seedId');
  }
  return out;
}

// ── the account's library (all signed-in: liked songs, history, playlists) ──

/// Liked songs: the `LM` shelf as the account likes it.
CoreRequest likedSongsRequest(InnerTubeAuth auth) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {'browseId': 'FEmusic_liked_songs'},
      auth: auth,
    );

/// What the account has played, newest first.
CoreRequest historyRequest(InnerTubeAuth auth) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {'browseId': 'FEmusic_history'},
      auth: auth,
    );

/// The library page: the account's playlists (its own and saved ones).
CoreRequest libraryRequest(InnerTubeAuth auth) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {'browseId': 'FEmusic_library'},
      auth: auth,
    );

/// One playlist's page, `VL`-prefixed as InnerTube addresses it.
CoreRequest playlistRequest(String playlistId, InnerTubeAuth auth) =>
    innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {'browseId': 'VL$playlistId'},
      auth: auth,
    );

/// The Explore chips: `browse` with the moods-and-genres browse id
/// (FEATURES.md, "Explore / Browse / genre pages"), taking the chosen
/// chip's own params for its shelf.
CoreRequest exploreRequest({String params = '', InnerTubeAuth? auth}) =>
    innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {
        'browseId': 'FEmusic_moods_and_genres',
        if (params.isNotEmpty) 'params': params,
      },
      auth: auth,
    );

/// One Explore chip: its title and the params that browse its shelf.
class ExploreChip {
  const ExploreChip({required this.title, required this.params});

  final String title;
  final String params;
}

/// The chips in a moods-and-genres response: every `chipCloudChipRenderer`
/// whose browse endpoint carries params.
List<ExploreChip> parseExploreChips(String body) {
  final root = _decode(body);
  final out = <ExploreChip>[];
  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      final chip = v['chipCloudChipRenderer'];
      if (chip is Map<String, Object?>) {
        final title = _runsText(chip['title']);
        final params = _at(chip, [
          'navigationEndpoint',
          'browseEndpoint',
          'params',
        ]);
        if (title.trim().isNotEmpty && params is String && params.isNotEmpty) {
          out.add(ExploreChip(title: title, params: params));
        }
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

/// The account's own name, for the signed-in row in settings.
CoreRequest accountNameRequest(InnerTubeAuth auth) => innerTubeRequest(
      InnerTubeClient.webRemix,
      'account/account_name',
      const {},
      auth: auth,
    );

/// Every playable song in any browse response — a search, the home feed, the
/// liked shelf, a playlist page, the history — deduplicated by video id. The
/// renderers are the same everywhere; only the wrapper changes.
List<Track> parseTracks(String body) {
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

/// One of the account's playlists, as the library page carries it.
class YtmPlaylist {
  const YtmPlaylist({
    required this.id,
    required this.title,
    this.subtitle,
    this.trackCount,
    this.artworkUrl,
  });

  /// The `PL…` id, without the `VL` prefix browse adds.
  final String id;
  final String title;
  final String? subtitle;
  final int? trackCount;
  final String? artworkUrl;
}

/// The playlists in a library response: the two row tiles the page is built
/// from, plus the list-item rows the older shape used. `Liked songs` itself
/// is not a playlist here; it is its own shelf.
List<YtmPlaylist> parsePlaylists(String body) {
  final root = _decode(body);
  final out = <YtmPlaylist>[];
  final seen = <String>{};

  void add(String id, String title, String? subtitle, int? count, String? art) {
    final clean = id.startsWith('VL') ? id.substring(2) : id;
    if (!clean.startsWith('PL') && !clean.startsWith('OL') && !clean.startsWith('RD')) {
      return;
    }
    if (!seen.add(clean)) return;
    out.add(YtmPlaylist(
      id: clean,
      title: title,
      subtitle: subtitle,
      trackCount: count,
      artworkUrl: art,
    ));
  }

  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      final r = v['musicTwoRowItemRenderer'];
      if (r is Map<String, Object?>) {
        final id = _at(r, [
          'navigationEndpoint',
          'browseEndpoint',
          'browseId',
        ])?.toString();
        final title = _runsText(r['title']);
        if (id != null && id.isNotEmpty && title.trim().isNotEmpty) {
          final subtitle = _runsText(r['subtitle']);
          add(id, title, subtitle.isEmpty ? null : subtitle, null,
              _firstThumbUrl(r));
        }
      }
      final item = v['musicResponsiveListItemRenderer'];
      if (item is Map<String, Object?>) {
        final id = _at(item, [
          'navigationEndpoint',
          'browseEndpoint',
          'browseId',
        ])?.toString();
        if (id != null && id.isNotEmpty) {
          final title = _flexText(item, 0);
          if (title != null) {
            final subtitle = _flexText(item, 1);
            final parts = (subtitle ?? '').split('\u2022');
            final count = parts
                .map((s) => s.trim())
                .firstWhere(
                  (s) => s.endsWith('songs') || s.endsWith('song'),
                  orElse: () => '',
                );
            final n = RegExp(r'^(\d+) ').firstMatch(count)?.group(1);
            add(
              id,
              title,
              subtitle,
              n == null ? null : int.tryParse(n),
              _firstThumbUrl(item),
            );
          }
        }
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

/// The account's name from `account/account_name`, which nests it deeper
/// every year; read anything that looks like the name out.
String parseAccountName(String body) {
  final root = _decode(body);
  final runs = <String>[];
  void walk(Object? v) {
    if (v is Map<String, Object?>) {
      for (final key in const ['accountName', 'account_name', 'name']) {
        final value = v[key];
        if (value is String && value.trim().isNotEmpty && value.length < 100) {
          runs.add(value.trim());
        }
      }
      final text = v['runs'];
      if (text is List<Object?>) {
        for (final run in text) {
          final t = run is Map<String, Object?> ? run['text'] : null;
          if (t is String && t.trim().isNotEmpty && t.length < 100) {
            runs.add(t.trim());
          }
        }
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
  return runs.isEmpty ? '' : runs.join();
}

// ── the artist page: songs, albums, singles, similar ───────────────────────

/// An artist's page from InnerTube (FEATURES.md, "Artist songs / albums /
/// similar subpages"): their top songs, the album and single carousels, and
/// the similar-artist tiles.
class ArtistPage {
  const ArtistPage({
    required this.songs,
    required this.albums,
    required this.singles,
    required this.similar,
  });

  final List<Track> songs;
  final List<Album> albums;
  final List<Album> singles;
  final List<SimilarArtist> similar;

  static const empty = ArtistPage(
    songs: [],
    albums: [],
    singles: [],
    similar: [],
  );

  bool get isEmpty =>
      songs.isEmpty && albums.isEmpty && singles.isEmpty && similar.isEmpty;
}

/// One similar-artist tile: the channel id to browse next, the name, and the
/// subscriber line under it.
class SimilarArtist {
  const SimilarArtist({
    required this.browseId,
    required this.name,
    required this.subscribers,
    this.artworkUrl,
  });

  final String browseId;
  final String name;
  final String subscribers;
  final String? artworkUrl;
}

/// An unfiltered search: the artist's own page link rides in the top result,
/// which the song filter would strip out.
CoreRequest artistSearchRequest(String name) =>
    innerTubeRequest(InnerTubeClient.webRemix, 'search', {'query': name});

/// A channel or catalogue page by its browse id (an artist's channel, an
/// album's MPREb page).
CoreRequest browseRequest(String browseId, {InnerTubeAuth? auth}) =>
    innerTubeRequest(
      InnerTubeClient.webRemix,
      'browse',
      {'browseId': browseId},
      auth: auth,
    );

/// The artist page itself, by their channel id.
CoreRequest artistBrowseRequest(String browseId, {InnerTubeAuth? auth}) =>
    browseRequest(browseId, auth: auth);

/// The artist's channel id out of a search response for their name: the
/// first artist-page link in the results. Null when there is none, in which
/// case the caller keeps the catalogue-only page.
String? parseArtistBrowseId(String body) {
  final root = _decode(body);
  if (root is! Map<String, Object?>) return null;
  String? found;

  void walk(Object? v) {
    if (found != null) return;
    if (v is Map<String, Object?>) {
      final endpoint = _at(v, ['browseEndpoint']);
      if (endpoint is Map<String, Object?>) {
        final pageType = endpoint['pageType'];
        final id = endpoint['browseId'];
        if (pageType == 'MUSIC_PAGE_TYPE_ARTIST' &&
            id is String &&
            id.startsWith('UC')) {
          found = id;
          return;
        }
      }
      for (final child in v.values) {
        if (found != null) return;
        walk(child);
      }
    } else if (v is List<Object?>) {
      for (final child in v) {
        if (found != null) return;
        walk(child);
      }
    }
  }

  walk(root);
  return found;
}

/// The artist page out of a `browse` response: the top-songs shelf, the
/// album and single carousels, the similar-artist tiles. Every kind is found
/// by its own renderer and the navigation's page type, not by shelf order, so
/// a layout reshuffle costs nothing; what cannot be played or browsed is
/// skipped rather than shown dead.
ArtistPage parseArtistPage(String body) {
  final root = _decode(body);
  if (root is! Map<String, Object?>) return ArtistPage.empty;

  final songs = <Track>[];
  final songIds = <String>{};
  final albums = <Album>[];
  final albumIds = <String>{};
  final singles = <Album>[];
  final similar = <SimilarArtist>[];
  final artistIds = <String>{};

  // The songs: one musicShelfRenderer's rows, playable only. The Videos
  // shelf parses the same way, so the shelf's own title says which is which.
  void collectSongs(Object? shelf, String title) {
    if (!title.contains('song')) return;
    final contents = _at(shelf, ['contents']);
    if (contents is! List<Object?>) return;
    for (final row in contents) {
      final r = row is Map<String, Object?>
          ? row['musicResponsiveListItemRenderer']
          : null;
      if (r is! Map<String, Object?>) continue;
      final track = _trackFromRenderer(r);
      if (track != null && songIds.add(track.id)) songs.add(track);
    }
  }

  // One tile out of a musicTwoRowItemRenderer: an album, a single or a
  // similar artist, by where its navigation points.
  void tile(Object? two, String shelfTitle) {
    if (two is! Map<String, Object?>) return;
    final pageType = _at(two, ['navigationEndpoint', 'browseEndpoint', 'pageType']);
    final browseId =
        _at(two, ['navigationEndpoint', 'browseEndpoint', 'browseId']);
    if (browseId is! String || browseId.isEmpty) return;
    final title = _runsText(two['title']).trim();

    if (pageType == 'MUSIC_PAGE_TYPE_ARTIST') {
      if (title.isEmpty || !artistIds.add(browseId)) return;
      similar.add(SimilarArtist(
        browseId: browseId,
        name: title,
        subscribers: _runsText(two['subtitle']).trim(),
        artworkUrl: _firstThumbUrl(
          _at(two, ['thumbnail', 'musicThumbnailRenderer', 'thumbnail']),
        ),
      ));
      return;
    }

    if (pageType == 'MUSIC_PAGE_TYPE_ALBUM' && title.isNotEmpty) {
      if (!albumIds.add(browseId)) return;
      final parts = _runsText(two['subtitle'])
          .split('\u2022')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      // The subtitle is "Album • Artist • 2021"; the kind, the artist and a
      // four-digit year, whichever of them are there.
      String? artist;
      int? year;
      for (final part in parts) {
        if (_isYear(part)) {
          year = int.parse(part);
        } else if (part.toLowerCase() != 'album' &&
            part.toLowerCase() != 'single' &&
            part.toLowerCase() != 'ep') {
          artist = artist ?? part;
        }
      }
      final album = Album(
        id: browseId,
        title: title,
        artist: artist ?? '',
        trackCount: 0,
        provider: 'innertube',
        year: year,
        artworkUrl: _firstThumbUrl(
          _at(two, ['thumbnail', 'musicThumbnailRenderer', 'thumbnail']),
        ),
      );
      if (shelfTitle.contains('single')) {
        singles.add(album);
      } else {
        albums.add(album);
      }
    }
  }

  // Walk everything: the songs shelves as they are, the carousels with their
  // header title (it says Singles, so the tile lands in the right list).
  void walk(Object? v, String shelfTitle) {
    if (v is Map<String, Object?>) {
      final shelf = v['musicShelfRenderer'];
      if (shelf is Map<String, Object?>) {
        collectSongs(
          shelf,
          _runsText(_at(shelf, ['title'])).toLowerCase(),
        );
      }
      final carousel = v['musicCarouselShelfRenderer'];
      if (carousel is Map<String, Object?>) {
        final title = _runsText(_at(carousel, [
          'header',
          'musicCarouselShelfBasicHeaderRenderer',
          'title',
        ])).toLowerCase();
        void tiles(Object? t) {
          if (t is Map<String, Object?>) {
            final two = t['musicTwoRowItemRenderer'];
            if (two is Map<String, Object?>) {
              tile(two, title.isEmpty ? shelfTitle : title);
            } else {
              for (final child in t.values) {
                tiles(child);
              }
            }
          } else if (t is List<Object?>) {
            for (final child in t) {
              tiles(child);
            }
          }
        }

        tiles(carousel['contents']);
      }
      for (final child in v.values) {
        walk(child, shelfTitle);
      }
    } else if (v is List<Object?>) {
      for (final child in v) {
        walk(child, shelfTitle);
      }
    }
  }

  walk(root, '');
  return ArtistPage(songs: songs, albums: albums, singles: singles, similar: similar);
}

/// A four-digit year, 1900-2099, as the album subtitle carries it.
bool _isYear(String s) {
  if (s.length != 4 || int.tryParse(s) == null) return false;
  return s.startsWith('19') || s.startsWith('20');
}

// ── the canvas background: a real video stream ─────────────────────────────

/// The canvas background's URL out of a `player` response: the smallest
/// video format the response offers with a direct URL — a canvas-sized loop,
/// the cheapest thing every device decodes. Null when the response is not
/// playable or carries only signed (cipher) URLs; the drawn art stays.
String? pickVideoUrl(String body) {
  final root = _decode(body);
  if (root is! Map<String, Object?>) return null;
  final status = _at(root, ['playabilityStatus', 'status']);
  if (status is String && status != 'OK') return null;
  final formats = _at(root, ['streamingData', 'adaptiveFormats']);
  if (formats is! List<Object?>) return null;

  String? best;
  var bestArea = 1 << 30;
  for (final f in formats) {
    if (f is! Map<String, Object?>) continue;
    final mime = f['mimeType'];
    if (mime is! String || !mime.startsWith('video/')) continue;
    final url = f['url'];
    if (url is! String || url.isEmpty) continue;
    final width = f['width'];
    final height = f['height'];
    final area = width is int && height is int ? width * height : 0;
    // An unlabelled size sorts last; among the labelled ones, the smallest.
    final score = area > 0 ? area : 1 << 29;
    if (score < bestArea) {
      bestArea = score;
      best = url;
    }
  }
  return best;
}
