/// Sends the requests Rust builds and hands the bodies back to Rust.
///
/// Dart does no parsing here: it only moves bytes with the platform client, so
/// the system proxy, connection pool and certificates apply. Every failure
/// (offline, timeout, non-2xx) is `null`, and the caller falls back to local
/// data instead of showing a spinner forever.
library;

import 'package:http/http.dart' as http;

import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import 'innertube.dart' as innertube;

class ProviderClient {
  ProviderClient({
    http.Client? client,
    SoraCore? core,
    this.timeout = const Duration(seconds: 8),
  })  : _client = client ?? http.Client(),
        _core = core ?? SoraCore.instance;

  final http.Client _client;
  final SoraCore _core;
  final Duration timeout;

  static const _innertubePrefix = 'innertube:';

  /// Ranked remote results, or `null` when there is no provider or no network.
  Future<List<Track>?> search(String query) async {
    final request = await _core.searchHttpRequest(query);
    if (request == null) return null;
    final body = await _send(request);
    if (body == null) return null;
    return _core.ingestSearchResults(query, body);
  }

  /// The stream to play for [track], chosen in Rust for the current quality.
  Future<AudioFormat?> resolve(Track track) async {
    if (!track.id.startsWith(_innertubePrefix)) return null;
    final videoId = track.id.substring(_innertubePrefix.length);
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
    final body = await _send(innertube.browseHomeRequest());
    if (body == null) return null;
    final sections = innertube.parseFeed(body);
    return sections.isEmpty ? null : sections;
  }

  /// A track's radio queue: the up-next entries for that seed, without the
  /// seed itself. Null when the watch-next panel cannot be fetched.
  Future<List<Track>?> radio(Track track) async {
    if (!track.id.startsWith(_innertubePrefix)) return null;
    final videoId = track.id.substring(_innertubePrefix.length);
    final body = await _send(innertube.radioRequest(videoId));
    if (body == null) return null;
    final tracks = innertube.parseRadio(body, seedId: videoId);
    return tracks.isEmpty ? null : tracks;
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
