/// The scrobbling configuration the player reads (FEATURES.md, "Last.fm /
/// ListenBrainz").
///
/// Settings persist the tokens; this is the live view, applied by the
/// settings controller on restore and on change, the way ProviderConfig
/// carries the provider choices.
library;

import '../bridge/models.dart';
import '../net/integrations.dart';

class ScrobbleConfig {
  ScrobbleConfig._();

  static bool enabled = false;
  static String listenbrainzToken = '';
  static String lastfmApiKey = '';
  static String lastfmSecret = '';
  static String lastfmSessionKey = '';

  static void configure({
    required bool enabled,
    required String listenbrainzToken,
    required String lastfmApiKey,
    required String lastfmSecret,
    required String lastfmSessionKey,
  }) {
    ScrobbleConfig.enabled = enabled;
    ScrobbleConfig.listenbrainzToken = listenbrainzToken;
    ScrobbleConfig.lastfmApiKey = lastfmApiKey;
    ScrobbleConfig.lastfmSecret = lastfmSecret;
    ScrobbleConfig.lastfmSessionKey = lastfmSessionKey;
  }

  static void reset() => configure(
        enabled: false,
        listenbrainzToken: '',
        lastfmApiKey: '',
        lastfmSecret: '',
        lastfmSessionKey: '',
      );

  /// Submit one listen to whichever service is configured. True when any of
  /// them took it.
  static Future<bool> submit(Track track, int listenedAtMs) async {
    if (!enabled) return false;
    var sent = false;
    if (listenbrainzToken.trim().isNotEmpty) {
      final lb = ListenBrainzScrobbler(token: listenbrainzToken);
      sent = await lb
          .submit(track, listenedAtMs: listenedAtMs)
          .catchError((_) => false);
    }
    if (!sent && lastfmApiKey.isNotEmpty && lastfmSessionKey.isNotEmpty) {
      final fm = LastFmScrobbler(
        apiKey: lastfmApiKey,
        secret: lastfmSecret,
        sessionKey: lastfmSessionKey,
      );
      sent = await fm
          .scrobble(track, playedAtMs: listenedAtMs)
          .catchError((_) => false);
    }
    return sent;
  }
}
