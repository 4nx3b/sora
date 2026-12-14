/// Entry point.
///
/// The Rust core is initialised before the first frame, but the interface does
/// not wait on it: `SoraCore` answers from its in-memory fallback until the
/// native library reports in, so the first paint is never blocked by FFI.
library;

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'bridge/sora_core.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 512 MB of stream cache. The settings screen writes this; eviction policy
  // lives in rust/src/cache.rs.
  await SoraCore.instance.initEngine(cacheBudgetBytes: 512 * 1024 * 1024);

  runApp(const SoraApp());
}
