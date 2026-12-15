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

import 'app.dart';
import 'bridge/native_core.dart';
import 'bridge/sora_core.dart';
import 'net/ytm_auth.dart';
import 'state/settings_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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
  await Future.wait([
    settings.restore(),
    YtmSession.instance.restore(),
  ]);

  runApp(SoraApp(settings: settings));
}
