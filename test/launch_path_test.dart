/// The launch path's bridge contracts: the values Dart actually sends must
/// be the values the Rust core actually reads. The provider-order bridge
/// shipped sending lowercase ids into a serde enum that wanted variant
/// names — the error walked out of `restore()` into `main()`'s Future.wait
/// and the app never reached `runApp`, staying on its launch screen
/// forever. This file pins the shapes the launch depends on.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/bridge/sora_core.dart';
import 'package:sora/design/theme.dart' show ThemeMode;
import 'package:sora/state/settings_state.dart';
import 'package:sora/state/settings_store.dart';

class _RecordingCore implements SoraCore {
  final calls = <(String, Object?)>[];

  @override
  Future<void> setProviderOrder(List<String> order) async =>
      calls.add(('setProviderOrder', order));

  @override
  Future<void> setSoundcloudClientId(String clientId) async =>
      calls.add(('setSoundcloudClientId', clientId));

  @override
  Future<void> setLyricsTokens({required String musixmatch, required String genius}) async =>
      calls.add(('setLyricsTokens', (musixmatch, genius)));

  @override
  Future<void> initEngine({required int cacheBudgetBytes}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the provider order crosses as the ids the core maps, not variant names', () async {
    // The Rust side's `set_provider_order(Vec<String>)` maps exactly these
    // ids; "soundcloud" is the Dart list's own extra and is ignored there.
    // The contract this pins: never a serde enum shape again.
    final core = _RecordingCore();
    final controller = SettingsController(core: core, store: _emptyStore());
    addTearDown(controller.dispose);
    await controller.restore();

    final pushed = core.calls
        .where((c) => c.$1 == 'setProviderOrder')
        .map((c) => c.$2 as List<String>)
        .first;
    expect(pushed, containsAll(['local', 'innertube']));
    // The wider list the Dart side orders (SoundCloud rides ProviderConfig):
    expect(pushed, contains('soundcloud'));
    expect(pushed, isNot(contains('InnerTube')), reason: 'ids, never variant names');
  });

  test('a core that throws on restore must not break the launch path', () async {
    // What the round-six APK did: the core refused the call, the exception
    // left restore(), Future.wait died, runApp never ran. restore() now
    // swallows every core push.
    final settings = SettingsController(
      core: _ThrowingCore(),
      store: _emptyStore(),
    );
    addTearDown(settings.dispose);
    await settings.restore();
    expect(settings.restored, isTrue);
    expect(settings.style, ThemeMode.paper);
  });

  test('the saved settings file round-trips the launch-read fields', () async {
    // What main() reads before the first frame, through the same store.
    final store = _writtenStore({
      'style': 'ios',
      'onboarded': true,
      'providerOrder': ['innertube', 'local'],
      'soundcloudClientId': 'abc',
    });
    final settings = SettingsController(store: store);
    addTearDown(settings.dispose);
    await settings.restore();
    expect(settings.style, ThemeMode.ios);
    expect(settings.onboarded, isTrue);
    expect(settings.providerOrder, ['innertube', 'local']);
    expect(settings.soundcloudClientId, 'abc');
  });
}

SettingsStore _emptyStore() => SettingsStore(file: _none());

SettingsStore _writtenStore(Map<String, Object?> content) {
  final dir = Directory.systemTemp.createTempSync('sora-launch-test');
  addTearDown(() => dir.deleteSync(recursive: true));
  final file = File('${dir.path}/settings.json');
  file.writeAsStringSync(jsonEncode(content));
  return SettingsStore(file: file);
}

File _none() {
  final dir = Directory.systemTemp.createTempSync('sora-launch-none');
  addTearDown(() => dir.deleteSync(recursive: true));
  return File('${dir.path}/settings.json');
}

class _ThrowingCore implements SoraCore {
  @override
  Future<void> initEngine({required int cacheBudgetBytes}) async {}

  @override
  Future<void> setProviderOrder(List<String> order) async =>
      throw StateError('unknown method, as serde refused the ids');

  @override
  Future<void> setSoundcloudClientId(String clientId) async =>
      throw StateError('refused');

  @override
  Future<void> setLyricsTokens({required String musixmatch, required String genius}) async =>
      throw StateError('refused');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
