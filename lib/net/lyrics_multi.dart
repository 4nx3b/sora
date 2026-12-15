/// Lyrics from more than LRCLIB (FEATURES.md, Lyrics).
///
/// The priority list is the user's (Settings > Lyrics): each source answers
/// in turn until one returns lyrics — LRCLIB, KuGou, YouLyPlus, SimpMusic and
/// Paxsenix synced without any account, BetterLyrics serves TTML flattened to
/// synced LRC, Musixmatch synced-then-plain, Genius plain. The plain results
/// still fit the lyrics pane: the LRC parser reads unsynced text as one line
/// each.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;

import '../bridge/models.dart';
import '../bridge/sora_core.dart';
import 'lyrics_client.dart';

/// The sources, in the order the settings hold their ids.
enum LyricSourceId {
  lrclib,
  kugou,
  musixmatch,
  genius,
  betterlyrics,
  youlyplus,
  simpmusic,
  paxsenix
}

extension LyricSourceLabel on LyricSourceId {
  String get label => switch (this) {
        LyricSourceId.lrclib => 'LRCLIB',
        LyricSourceId.kugou => 'KuGou',
        LyricSourceId.musixmatch => 'Musixmatch',
        LyricSourceId.genius => 'Genius',
        LyricSourceId.betterlyrics => 'BetterLyrics',
        LyricSourceId.youlyplus => 'YouLyPlus',
        LyricSourceId.simpmusic => 'SimpMusic',
        LyricSourceId.paxsenix => 'Paxsenix',
      };

  String get id => switch (this) {
        LyricSourceId.lrclib => 'lrclib',
        LyricSourceId.kugou => 'kugou',
        LyricSourceId.musixmatch => 'musixmatch',
        LyricSourceId.genius => 'genius',
        LyricSourceId.betterlyrics => 'betterlyrics',
        LyricSourceId.youlyplus => 'youlyplus',
        LyricSourceId.simpmusic => 'simpmusic',
        LyricSourceId.paxsenix => 'paxsenix',
      };

  String get needsToken => switch (this) {
        LyricSourceId.musixmatch => 'Musixmatch user token',
        LyricSourceId.genius => 'Genius access token',
        _ => '',
      };
}

/// What one source answered with.
class LyricsResult {
  const LyricsResult({required this.source, required this.lrc, required this.synced});

  /// The source that answered, for the pane's credit line.
  final LyricSourceId source;
  final String lrc;
  final bool synced;
}

/// The multi-source lookup. One HTTP client, the core for parsing, the
/// LRCLIB client already in the app. [orderProvider] reads the settings'
/// current priority when set, so a reorder takes effect on the next lookup
/// without rebuilding the object; [order] is the static fallback.
class MultiSourceLyrics {
  MultiSourceLyrics({
    required SoraCore core,
    LyricsClient? lrclib,
    http.Client? client,
    this.order = const [
      LyricSourceId.lrclib,
      LyricSourceId.kugou,
      LyricSourceId.musixmatch,
      LyricSourceId.genius,
      LyricSourceId.betterlyrics,
      LyricSourceId.youlyplus,
      LyricSourceId.simpmusic,
      LyricSourceId.paxsenix,
    ],
    List<LyricSourceId> Function()? orderProvider,
  })  : _core = core,
        _lrclib = lrclib ?? LyricsClient(),
        _client = client ?? http.Client(),
        _orderProvider = orderProvider;

  final SoraCore _core;
  final LyricsClient _lrclib;
  final http.Client _client;
  final List<LyricSourceId> order;
  final List<LyricSourceId> Function()? _orderProvider;

  /// LRC (or plain) lyrics for the track, trying each source in [order].
  Future<LyricsResult?> lookup(Track track) async {
    for (final source in _orderProvider?.call() ?? order) {
      final result = switch (source) {
        LyricSourceId.lrclib => await _fromLrclib(track),
        LyricSourceId.kugou => await _fromKugou(track),
        LyricSourceId.musixmatch => await _fromMusixmatch(track),
        LyricSourceId.genius => await _fromGenius(track),
        LyricSourceId.betterlyrics => await _fromBetterlyrics(track),
        LyricSourceId.youlyplus => await _fromYoulyplus(track),
        LyricSourceId.simpmusic => await _fromSimpmusic(track),
        LyricSourceId.paxsenix => await _fromPaxsenix(track),
      };
      if (result != null) return result;
    }
    return null;
  }

  Future<LyricsResult?> _fromLrclib(Track track) async {
    final lrc = await _lrclib.searchLrc(track.title, track.artist);
    if (lrc == null) return null;
    return LyricsResult(source: LyricSourceId.lrclib, lrc: lrc, synced: true);
  }

  Future<LyricsResult?> _fromKugou(Track track) async {
    if (track.durationMs == 0) return null; // the search needs the duration
    final search = await _core.kugouSearchRequest(
      '${track.title} ${track.artist}'.trim(),
      track.durationMs,
    );
    final xml = await _send(search);
    if (xml == null) return null;
    final candidates = await _core.parseKugouCandidates(xml);
    if (candidates.isEmpty) return null;
    final download = await _core.kugouDownloadRequest(
      candidates.first,
      '${track.title} ${track.artist}'.trim(),
    );
    final krc = await _sendBytes(download);
    if (krc == null || krc.isEmpty) return null;
    final lrc = await _core.kugouToLrc(base64.encode(krc));
    if (lrc == null || lrc.trim().isEmpty) return null;
    return LyricsResult(source: LyricSourceId.kugou, lrc: lrc, synced: true);
  }

  Future<LyricsResult?> _fromMusixmatch(Track track) async {
    // Synced first (richsync for the matched track id), then plain text.
    final matcher = await _core.musixmatchMatcherRequest(track.title, track.artist);
    final matcherBody = await _send(matcher);
    if (matcherBody != null) {
      final trackId = await _core.musixmatchTrackId(matcherBody);
      if (trackId != null) {
        final richsync = await _core.musixmatchRichsyncRequest(trackId);
        final richBody = await _send(richsync);
        if (richBody != null) {
          final lrc = await _core.musixmatchRichsync(richBody);
          if (lrc != null && lrc.trim().isNotEmpty) {
            return LyricsResult(source: LyricSourceId.musixmatch, lrc: lrc, synced: true);
          }
        }
      }
    }
    final lyrics = await _core.musixmatchLyricsRequest(track.title, track.artist);
    final body = await _send(lyrics);
    if (body == null) return null;
    final text = await _core.musixmatchPlainLyrics(body);
    if (text == null) return null;
    return LyricsResult(source: LyricSourceId.musixmatch, lrc: text, synced: false);
  }

  Future<LyricsResult?> _fromGenius(Track track) async {
    final search = await _core.geniusSearchRequest('${track.artist} ${track.title}');
    final body = await _send(search);
    if (body == null) return null;
    final hits = await _core.geniusHits(body);
    if (hits.isEmpty) return null;
    final page = await _core.geniusPageRequest(hits.first.url);
    final html = await _send(page);
    if (html == null) return null;
    final text = await _core.geniusExtractLyrics(html);
    if (text == null) return null;
    return LyricsResult(source: LyricSourceId.genius, lrc: text, synced: false);
  }

  Future<LyricsResult?> _fromBetterlyrics(Track track) async {
    // A miss answers 401, which _send reads as "no lyrics", like every miss.
    final request = await _core.betterlyricsLyricsRequest(
      track.title,
      track.artist,
      track.durationMs ~/ 1000,
    );
    final body = await _send(request);
    if (body == null) return null;
    final lrc = await _core.betterlyricsLyrics(body);
    if (lrc == null || lrc.trim().isEmpty) return null;
    return LyricsResult(source: LyricSourceId.betterlyrics, lrc: lrc, synced: true);
  }

  Future<LyricsResult?> _fromYoulyplus(Track track) async {
    // Community mirrors: every one is tried until it answers.
    final mirrors = await _core.youlyplusMirrors();
    final durationSec = track.durationMs ~/ 1000;
    for (final mirror in mirrors) {
      final request = await _core.youlyplusLyricsRequest(
        mirror,
        track.title,
        track.artist,
        durationSec,
      );
      final body = await _send(request);
      if (body == null) continue;
      final lrc = await _core.youlyplusLyrics(body);
      if (lrc != null && lrc.trim().isNotEmpty) {
        return LyricsResult(source: LyricSourceId.youlyplus, lrc: lrc, synced: true);
      }
    }
    return null;
  }

  Future<LyricsResult?> _fromSimpmusic(Track track) async {
    // Search finds the song's video id, then the per-video row carries the
    // lyric bodies.
    final search = await _core.simpmusicSearchRequest('${track.title} ${track.artist}');
    final body = await _send(search);
    if (body == null) return null;
    final hits = await _core.simpmusicHits(body);
    if (hits.isEmpty) return null;
    final request = await _core.simpmusicLyricsRequest(hits.first.videoId);
    final lyricsBody = await _send(request);
    if (lyricsBody == null) return null;
    final lrc = await _core.simpmusicLyrics(lyricsBody);
    if (lrc == null || lrc.trim().isEmpty) return null;
    final synced = lrc.startsWith('[');
    return LyricsResult(source: LyricSourceId.simpmusic, lrc: lrc, synced: synced);
  }

  Future<LyricsResult?> _fromPaxsenix(Track track) async {
    final request = await _core.paxsenixLyricsRequest(track.title, track.artist);
    final body = await _send(request);
    if (body == null) return null;
    final lrc = await _core.paxsenixLyrics(body);
    if (lrc == null || lrc.trim().isEmpty) return null;
    final synced = lrc.startsWith('[');
    return LyricsResult(source: LyricSourceId.paxsenix, lrc: lrc, synced: synced);
  }

  Future<String?> _send(CoreRequest? request) async {
    if (request == null) return null;
    try {
      final httpRequest = http.Request(request.method, Uri.parse(request.url));
      for (final h in request.headers) {
        httpRequest.headers[h.name] = h.value;
      }
      if (request.body != null) httpRequest.body = request.body!;
      final streamed = await _client.send(httpRequest).timeout(const Duration(seconds: 8));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return response.body;
    } on Object {
      return null;
    }
  }

  Future<List<int>?> _sendBytes(CoreRequest? request) async {
    if (request == null) return null;
    try {
      final httpRequest = http.Request(request.method, Uri.parse(request.url));
      for (final h in request.headers) {
        httpRequest.headers[h.name] = h.value;
      }
      final streamed = await _client.send(httpRequest).timeout(const Duration(seconds: 8));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      return response.bodyBytes;
    } on Object {
      return null;
    }
  }

  void close() {
    _client.close();
    _lrclib.close();
  }
}

/// The settings' source ids to the enum order; unknown ids are skipped —
/// the settings screen only writes known ones, this is belt and braces.
List<LyricSourceId> lyricOrderFromIds(List<String> ids) {
  final out = <LyricSourceId>[];
  for (final id in ids) {
    for (final source in LyricSourceId.values) {
      if (source.id == id) out.add(source);
    }
  }
  return out;
}
