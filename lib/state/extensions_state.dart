/// Installed Mornye plugins: download, load into the Rust runtime, persist.
///
/// Each plugin is a manifest plus one script, saved under the app documents
/// folder (extensions/<slug>/manifest.json, main.js) and loaded again at start.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../bridge/native_core.dart';
import '../bridge/sora_core.dart';

class InstalledExtension {
  const InstalledExtension({
    required this.id,
    required this.slug,
    required this.name,
    required this.version,
    required this.description,
  });

  final int id;
  final String slug;
  final String name;
  final String version;
  final String description;
}

class ExtensionsController extends ChangeNotifier {
  ExtensionsController({http.Client? client}) : _http = client ?? http.Client();

  /// One for the app: loaded plugins live in the Rust runtime.
  static final instance = ExtensionsController();

  final http.Client _http;
  final List<InstalledExtension> _items = [];
  bool _restored = false;
  bool _busy = false;
  String? _error;

  List<InstalledExtension> get items => List.unmodifiable(_items);
  bool get busy => _busy;
  String? get error => _error;

  NativeCore? get _native {
    final core = SoraCore.instance;
    return core is NativeCore ? core : null;
  }

  /// False when libsora_core.so did not load (plugins run in Rust).
  bool get available => _native != null;

  Future<Directory?> _root() async {
    try {
      final docs = await getApplicationDocumentsDirectory();
      final root = Directory('${docs.path}/extensions');
      await root.create(recursive: true);
      return root;
    } catch (_) {
      return null;
    }
  }

  static String _slug(String name) {
    final s = name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-');
    final trimmed = s.replaceAll(RegExp(r'^-+|-+$'), '');
    return trimmed.isEmpty ? 'extension' : trimmed;
  }

  InstalledExtension _load(
    NativeCore native,
    String slug,
    String manifest,
    String script,
  ) {
    final id = (native.invokeRaw('ext_load', {
      'manifest_json': manifest,
      'script': script,
    }) as num)
        .toInt();
    final m = (jsonDecode(manifest) as Map<Object?, Object?>).cast<String, Object?>();
    return InstalledExtension(
      id: id,
      slug: slug,
      name: (m['name'] ?? slug).toString(),
      version: (m['version'] ?? '').toString(),
      description: (m['description'] ?? '').toString(),
    );
  }

  /// Loads every saved plugin once per app run.
  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    final native = _native;
    final root = await _root();
    if (native == null || root == null) {
      notifyListeners();
      return;
    }
    for (final dir in root.listSync().whereType<Directory>()) {
      final slug = dir.path.split('/').last;
      try {
        final manifest = await File('${dir.path}/manifest.json').readAsString();
        final script = await File('${dir.path}/main.js').readAsString();
        _items.add(_load(native, slug, manifest, script));
      } catch (e) {
        _error = 'Could not load $slug: $e';
      }
    }
    notifyListeners();
  }

  Future<String?> _get(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) throw const FormatException('not a URL');
    final res = await _http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode} for $uri');
    }
    return utf8.decode(res.bodyBytes);
  }

  /// Download, validate (Rust rejects bad manifests), load and save.
  Future<bool> install(String manifestUrl, String scriptUrl) async {
    final native = _native;
    if (native == null) {
      _error = 'Plugins need the native core, which did not load.';
      notifyListeners();
      return false;
    }
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final manifest = (await _get(manifestUrl))!;
      final script = (await _get(scriptUrl))!;
      final name = ((jsonDecode(manifest) as Map<Object?, Object?>)['name'] ?? '')
          .toString();
      final slug = _slug(name);
      if (_items.any((e) => e.slug == slug)) {
        throw StateError('"$name" is already installed');
      }
      final loaded = _load(native, slug, manifest, script);
      final root = await _root();
      if (root != null) {
        final dir = Directory('${root.path}/$slug');
        await dir.create(recursive: true);
        await File('${dir.path}/manifest.json').writeAsString(manifest);
        await File('${dir.path}/main.js').writeAsString(script);
      }
      _items.add(loaded);
      return true;
    } catch (e) {
      _error = 'Install failed: $e';
      return false;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> remove(InstalledExtension ext) async {
    try {
      _native?.invokeRaw('ext_unload', {'id': ext.id});
      final root = await _root();
      if (root != null) {
        final dir = Directory('${root.path}/${ext.slug}');
        if (dir.existsSync()) await dir.delete(recursive: true);
      }
    } catch (e) {
      _error = 'Remove failed: $e';
    }
    _items.removeWhere((e) => e.id == ext.id);
    notifyListeners();
  }
}
