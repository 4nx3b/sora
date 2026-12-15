/// Sends the requests Rust builds and hands the bodies back to Rust.
///
/// Dart does no parsing here: it only moves bytes with the platform client, so
/// the system proxy, connection pool and certificates apply. Every failure
/// (offline, timeout, non-2xx) is `null`, and the caller falls back to local
/// data instead of showing a spinner forever.
///
/// The signed-in YouTube Music session rides along when one is up
/// (lib/net/ytm_auth.dart): the same requests, plus the Cookie and
/// Authorization InnerTube authorises on — which is also what makes the
/// player endpoint answer with playable URLs.
library;

import 'package:http/http.dart' as http;

import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import '../state/provider_config.dart';
import 'innertube.dart' as innertube;
import 'navidrome.dart';
import 'ytm_auth.dart';

class ProviderClient {
  ProviderClient({
    http.Client? client,
    SoraCore? core,
    YtmSession? session,
    this.timeout = const Duration(seconds: 8),
  })  : _client = client ?? http.Client(),
        _core = core ?? SoraCore.instance,
        _session = session;

  final http.Client _client;
  final SoraCore _core;
  final YtmSession? _session;
  final Duration timeout;

  static const _innertubePrefix = 'innertube:';

  /// The session's credentials as InnerTube wants them, or null when signed
  /// out. The session is all in memory, so this is sync.
  innertube.InnerTubeAuth? get _auth {
    final session = _session ?? YtmSession.instance;
    if (!session.signedIn) return null;
    final origin = 'https://music.youtube.com';
    return innertube.InnerTubeAuth(
      cookie: session.cookieHeader,
      authorization: session.authorization(origin),
    );
  }

  /// Ranked remote results from every enabled source in the user's order
  /// (FEATURES.md, "Providers"), or `null` when nothing answers.
  Future<List<Track>?> search(String query) async {
    final ordered = <Track>[];
    var any = false;
    for (final id in ProviderConfig.searchOrder) {
      final results = switch (id) {
        'innertube' => await _searchInnerTube(query),
        'jiosaavn' => await _searchJiosaavn(query),
        'soundcloud' => await _searchSoundcloud(query),
        'navidrome' => await _searchNavidrome(query),
        _ => null,
      };
      if (results != null && results.isNotEmpty) {
        any = true;
        ordered.addAll(results);
      }
    }
    if (!any) return null;
    // One ranking pass over the merge, in provider order: the stable sort
    // keeps the first provider's copy of a tie.
    return _core.rankTracks(query, ordered);
  }

  Future<List<Track>?> _searchInnerTube(String query) async {
    final request = await _core.searchHttpRequest(query);
    if (request == null) return null;
    final body = await _send(request);
    if (body == null) return null;
    return _core.ingestSearchResults(query, body);
  }

  Future<List<Track>?> _searchJiosaavn(String query) async {
    final request = await _core.jiosaavnSearchRequest(query);
    if (request == null) return null;
    final body = await _send(request);
    if (body == null) return null;
    final tracks = await _core.parseJiosaavnSearch(body);
    return tracks.isEmpty ? null : tracks;
  }

  Future<List<Track>?> _searchSoundcloud(String query) async {
    final request = await _core.soundcloudSearchRequest(query);
    if (request == null) return null; // no client id configured
    final body = await _send(request);
    if (body == null) return null;
    final tracks = await _core.parseSoundcloudSearch(body);
    return tracks.isEmpty ? null : tracks;
  }

  Future<List<Track>?> _searchNavidrome(String query) async {
    if (!ProviderConfig.navidrome.configured) return null;
    final client = NavidromeClient(ProviderConfig.navidrome);
    try {
      final tracks = await client.search(query);
      return tracks.isEmpty ? null : tracks;
    } finally {
      client.close();
    }
  }

  /// Search suggestions while typing (InnerTube's own dropdown).
  Future<List<String>> suggestions(String query) async {
    if (query.trim().isEmpty || !ProviderConfig.isOn('innertube')) return const [];
    final request = await _core.suggestionsHttpRequest(query);
    if (request == null) return const [];
    final body = await _send(request);
    if (body == null) return const [];
    return _core.parseSuggestions(body);
  }

  /// The playable URI for any provider's track, or null when it cannot be
  /// resolved. The player asks this; local files and extensions stay with it.
  Future<Uri?> sourceFor(Track track) async {
    final local = track.localPath;
    if (local != null) return Uri.file(local);
    return switch (track.provider) {
      'innertube' => await _innertubeStream(track),
      'jiosaavn' => await _jiosaavnStream(track),
      'soundcloud' => await _soundcloudStream(track),
      'navidrome' => _navidromeStream(track),
      // An import's entry: the search query its id carries resolves it to
      // a playable source (FEATURES.md, "Import / sync").
      'spotify' => await _importedStream(track, prefix: 'spotify:'),
      'tunemymusic' => await _importedStream(track, prefix: 'tunemymusic:'),
      _ => null,
    };
  }

  /// An imported entry (Spotify's own API rows, TuneMyMusic's CSV rows):
  /// its id carries the search query it was imported under, and the first
  /// playable search result is the stream. The search results are real
  /// provider tracks, so this cannot recurse into itself.
  Future<Uri?> _importedStream(Track track, {required String prefix}) async {
    final raw = track.id.startsWith(prefix) && track.id.length > prefix.length
        ? track.id.substring(prefix.length)
        : '';
    final query = raw.isEmpty
        ? '${track.artist} ${track.title}'.trim()
        : Uri.decodeComponent(raw);
    final results = await search(query);
    if (results == null || results.isEmpty) return null;
    return sourceFor(results.first);
  }

  Future<Uri?> _innertubeStream(Track track) async {
    if (!track.id.startsWith(_innertubePrefix)) return null;
    final format = await resolve(track);
    return format?.url == null ? null : Uri.tryParse(format!.url!);
  }

  Future<Uri?> _jiosaavnStream(Track track) async {
    final songId = track.id.substring('jiosaavn:'.length);
    final details = await _core.jiosaavnSongRequest(songId);
    if (details == null) return null;
    final body = await _send(details);
    if (body == null) return null;
    final url = await _core.jiosaavnMediaUrl(body);
    return url == null ? null : Uri.tryParse(url);
  }

  Future<Uri?> _soundcloudStream(Track track) async {
    final trackId = track.id.substring('soundcloud:'.length);
    final streams = await _core.soundcloudStreamsRequest(trackId);
    if (streams == null) return null;
    final body = await _send(streams);
    if (body == null) return null;
    final url = await _core.soundcloudParseStreams(body);
    return url == null ? null : Uri.tryParse(url);
  }

  Uri? _navidromeStream(Track track) {
    if (!ProviderConfig.navidrome.configured) return null;
    final id = track.id.substring('navidrome:'.length);
    return NavidromeClient(ProviderConfig.navidrome).streamUrl(id);
  }

  /// The stream to play for [track], chosen in Rust for the current quality.
  ///
  /// Signed in: ANDROID_MUSIC with the session's cookies first — the client
  /// the YouTube Music app itself speaks, which still answers with direct
  /// URLs. Signed out: the ANDROID_VR and IOS clients, in sora-private's
  /// order, as they answer when YouTube's bot wall is down.
  Future<AudioFormat?> resolve(Track track) async {
    if (!track.id.startsWith(_innertubePrefix)) return null;
    final videoId = track.id.substring(_innertubePrefix.length);

    final auth = _auth;
    if (auth != null) {
      final music = await _send(
        innertube.playerRequest(
          videoId,
          innertube.InnerTubeClient.androidMusic,
          auth: auth,
        ),
      );
      final musicFormat =
          music == null ? null : await _core.resolveStream(music);
      if (musicFormat != null) return musicFormat;
      final iosAuth = await _send(
        innertube.playerRequest(
          videoId,
          innertube.InnerTubeClient.ios,
          auth: auth,
        ),
      );
      final iosFormat =
          iosAuth == null ? null : await _core.resolveStream(iosAuth);
      if (iosFormat != null) return iosFormat;
    }

    final request = await _core.playerHttpRequest(videoId);
    if (request == null) return null;
    final body = await _send(request);
    final format = body == null ? null : await _core.resolveStream(body);
    if (format != null) return format;
    // sora-private's order: ANDROID_VR first, then IOS when VR has nothing
    // playable (region, age gate, signed-only formats).
    final ios = await _send(
      innertube.playerRequest(videoId, innertube.InnerTubeClient.ios),
    );
    return ios == null ? null : await _core.resolveStream(ios);
  }

  /// YouTube Music's home feed, as shelves of playable tracks, or null when
  /// the feed cannot be fetched. Parsed in Dart: the core owns search, but the
  /// home feed is display data, not ranked results.
  Future<List<innertube.FeedSection>?> homeFeed() async {
    final body = await _send(
      innertube.browseHomeRequest(auth: _auth),
    );
    if (body == null) return null;
    final sections = innertube.parseFeed(body);
    return sections.isEmpty ? null : sections;
  }

  /// The Explore chips (FEATURES.md, "Explore / Browse / genre pages"), or
  /// empty when the moods page cannot be fetched.
  Future<List<innertube.ExploreChip>> exploreChips() async {
    final body = await _send(innertube.exploreRequest(auth: _auth));
    if (body == null) return const [];
    return innertube.parseExploreChips(body);
  }

  /// One chip's shelf, as playable tracks.
  Future<List<Track>?> exploreShelf(innertube.ExploreChip chip) async {
    final body =
        await _send(innertube.exploreRequest(params: chip.params, auth: _auth));
    if (body == null) return null;
    final tracks = innertube.parseTracks(body);
    return tracks.isEmpty ? null : tracks;
  }

  /// A track's radio queue: the up-next entries for that seed, without the
  /// seed itself. Null when the watch-next panel cannot be fetched.
  Future<List<Track>?> radio(Track track) async {
    if (!track.id.startsWith(_innertubePrefix)) return null;
    final videoId = track.id.substring(_innertubePrefix.length);
    final body =
        await _send(innertube.radioRequest(videoId, auth: _auth));
    if (body == null) return null;
    final tracks = innertube.parseRadio(body, seedId: videoId);
    return tracks.isEmpty ? null : tracks;
  }

  /// An artist's InnerTube page (FEATURES.md, "Artist songs / albums /
  /// similar subpages"): an unfiltered search resolves their channel id
  /// unless [browseId] is known (the similar-artist tiles carry it), then the
  /// page is browsed. Null when the artist cannot be resolved or the page
  /// cannot be fetched — the catalogue-only page stays.
  Future<innertube.ArtistPage?> artistPage(String name, {String? browseId}) async {
    final id = browseId ?? await _resolveArtist(name);
    if (id == null) return null;
    final body = await _send(innertube.browseRequest(id, auth: _auth));
    if (body == null) return null;
    final page = innertube.parseArtistPage(body);
    return page.isEmpty ? null : page;
  }

  /// An artist's channel id: an unfiltered search for their name, whose top
  /// result links the artist page. The song filter would strip that row out.
  Future<String?> _resolveArtist(String name) async {
    final search = await _send(innertube.artistSearchRequest(name));
    if (search == null) return null;
    return innertube.parseArtistBrowseId(search);
  }

  /// An album's tracks through its InnerTube browse id (an MPREb page), or
  /// null when the album cannot be browsed.
  Future<List<Track>?> albumTracks(Album album) async {
    if (album.provider != 'innertube' || album.id.isEmpty) return null;
    final body = await _send(
      innertube.browseRequest(album.id, auth: _auth),
    );
    if (body == null) return null;
    final tracks = innertube.parseTracks(body);
    return tracks.isEmpty ? null : tracks;
  }

  /// The canvas background's video URL (FEATURES.md, "Canvas / artist
  /// video"): the smallest video format of the same player response the
  /// audio resolves through, or null when there is none playable. Muted and
  /// looped by the widget — the audio stream stays the player's own.
  Future<String?> videoUrl(Track track) async {
    if (!track.id.startsWith(_innertubePrefix)) return null;
    final videoId = track.id.substring(_innertubePrefix.length);
    for (final request in [
      innertube.playerRequest(videoId, innertube.InnerTubeClient.androidVr),
      innertube.playerRequest(videoId, innertube.InnerTubeClient.ios),
    ]) {
      final body = await _send(request);
      if (body == null) continue;
      final url = innertube.pickVideoUrl(body);
      if (url != null) return url;
    }
    return null;
  }

  // ── the account's library, all signed-in ──

  /// The account's liked songs, or null when signed out or unreachable.
  Future<List<Track>?> likedSongs() async {
    final auth = _auth;
    if (auth == null) return null;
    final body = await _send(innertube.likedSongsRequest(auth));
    if (body == null) return null;
    final tracks = innertube.parseTracks(body);
    return tracks.isEmpty ? null : tracks;
  }

  /// What the account has played, newest first.
  Future<List<Track>?> history() async {
    final auth = _auth;
    if (auth == null) return null;
    final body = await _send(innertube.historyRequest(auth));
    if (body == null) return null;
    final tracks = innertube.parseTracks(body);
    return tracks.isEmpty ? null : tracks;
  }

  /// The account's playlists (its own and saved ones).
  Future<List<innertube.YtmPlaylist>?> playlists() async {
    final auth = _auth;
    if (auth == null) return null;
    final body = await _send(innertube.libraryRequest(auth));
    if (body == null) return null;
    final playlists = innertube.parsePlaylists(body);
    return playlists.isEmpty ? null : playlists;
  }

  /// One playlist's tracks.
  Future<List<Track>?> playlistTracks(String playlistId) async {
    final auth = _auth;
    if (auth == null) return null;
    final body = await _send(innertube.playlistRequest(playlistId, auth));
    if (body == null) return null;
    final tracks = innertube.parseTracks(body);
    return tracks.isEmpty ? null : tracks;
  }

  /// The account's own name, for the signed-in row. Empty when it cannot be
  /// read; the rest of the session still works without it.
  Future<String> accountName() async {
    final auth = _auth;
    if (auth == null) return '';
    final body = await _send(innertube.accountNameRequest(auth));
    if (body == null) return '';
    return innertube.parseAccountName(body);
  }

  Future<String?> _send(CoreRequest r) async {
    try {
      final request = http.Request(r.method, Uri.parse(r.url));
      for (final h in r.headers) {
        request.headers[h.name] = h.value;
      }
      final body = r.body;
      if (body != null) {
        request.body = body;
      }
      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return response.body;
    } on Object {
      return null;
    }
  }

  void close() => _client.close();
}
