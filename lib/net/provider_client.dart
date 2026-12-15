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
import 'innertube.dart' as innertube;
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

  /// Ranked remote results, or `null` when there is no provider or no network.
  Future<List<Track>?> search(String query) async {
    final request = await _core.searchHttpRequest(query);
    if (request == null) return null;
    final body = await _send(request);
    if (body == null) return null;
    return _core.ingestSearchResults(query, body);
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
