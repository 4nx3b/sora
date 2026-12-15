/// Entry point.
///
/// The Rust core is initialised before the first frame, but the interface does
/// not wait on it: `SoraCore` answers from its in-memory fallback until the
/// native library reports in, so the first paint is never blocked by FFI.
/// The saved settings and the YouTube Music session are read back the same
/// way — restored before the first frame when they are ready, applied late
/// otherwise.
library;

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'audio/audio_sink.dart';
import 'audio/media_session.dart';
import 'bridge/native_core.dart';
import 'bridge/sora_core.dart';
import 'net/lyrics_client.dart';
import 'net/provider_client.dart';
import 'net/ytm_auth.dart';
import 'state/downloads.dart';
import 'state/library.dart';
import 'state/player_state.dart';
import 'state/profiles.dart' show DebugLog, ProfileStore;
import 'state/settings_state.dart';
import 'state/stores.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The app's own folder for queues, playlists, profiles and logs; the
  // download manager keeps its files beside them.
  final documents = await getApplicationDocumentsDirectory();
  AppStores.init(documents);
  DownloadManager.instance.baseDir = documents.path;

  // The Rust core (libsora_core.so). The Dart core stays as the network side
  // and as the whole core when the library is missing.
  final native = NativeCore.tryOpen(network: SoraCore.instance);
  if (native != null) SoraCore.register(native);

  // 512 MB of stream cache. The settings screen writes this; eviction policy
  // lives in rust/src/cache.rs.
  await SoraCore.instance.initEngine(cacheBudgetBytes: 512 * 1024 * 1024);

  // The saved settings and the signed-in YouTube Music account, before the
  // first frame so the app opens the way it was left.
  final settings = SettingsController();
  // Two players, so the next track can crossfade under the current one
  // (FEATURES.md, "Crossfade"); without a crossfade it is a plain player.
  final sink = CrossfadeSink();
  final player = PlayerController(
    sink: sink,
    client: ProviderClient(),
    lyrics: LyricsClient(),
  );
  sink.onEnded = player.sinkEnded;
  await Future.wait([
    settings.restore(),
    YtmSession.instance.restore(),
    player.restoreSession(),
    PlaylistStore.instance.restore(),
    LocalLibrary.instance.restore(),
    ProfileStore.instance.restore(),
    DebugLog.instance.restore(),
  ]);

  // Background playback, the lock-screen controls and the call-aware pause
  // (FEATURES.md, "Background playback", "Pause on call").
  await attachMediaServices(player, pauseOnCall: () => settings.pauseOnCall);

  runApp(SoraApp(
    player: player,
    settings: settings,
    onboarding: !settings.onboarded,
  ));
}
