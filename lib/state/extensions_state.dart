/// Installed Mornye plugins: download, load into the Rust runtime, persist.
///
/// Each plugin is a manifest plus one script, saved under the app documents
/// folder (extensions/<slug>/manifest.json, main.js) and loaded again at start.
///
/// Extensions arrive two ways, and only these two (the manifest-and-script URL
/// pair the screen once offered is gone: it asked for two exact file URLs that
/// a repository was never meant to be browsed through):
///
///  * a repository link — `github.com/<owner>/<repo>` or a registry URL —
///    which is resolved to its registry.json exactly as Mornye's own Repo tab
///    resolves it, entries then installed from the registry's packages; and
///  * a package file already downloaded to the device (`.mornye-ext`,
///    `.sflx`, or a zip of the same shape), unzipped with package:archive
///    before the same load-and-save step runs.
///
/// Both network paths run the same three-host chain —
/// raw.githubusercontent.com, jsDelivr's mirror, then api.github.com's
/// contents endpoint — because a phone on a network that cannot resolve the
/// first two can still reach the third, which is a different host with
/// different DNS.
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../bridge/models.dart';
import '../bridge/native_core.dart';
import '../bridge/sora_core.dart';
import '../net/extension_repo.dart';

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
  final List<String> _repos = [];
  bool _restored = false;
  bool _busy = false;
  String? _error;

  List<InstalledExtension> get items => List.unmodifiable(_items);

  /// Repository links the user added, persisted beside the extensions
  /// themselves so the browse list survives a restart.
  List<String> get repos => List.unmodifiable(_repos);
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
    if (root != null) {
      try {
        final list = await File('${root.path}/repos.json').readAsString();
        final decoded = jsonDecode(list);
        if (decoded is List<Object?>) {
          _repos.addAll(decoded.whereType<String>());
        }
      } on Object {
        // No saved repositories yet; that is not an error.
      }
    }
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

  // ── repositories ──

  /// Resolves what the user typed — a repository link like
  /// `github.com/mornyeapp/Mornye-Extension` (with or without the `https://`)
  /// or a registry URL — to its registry, and returns it for the caller to
  /// list. The link is remembered so the repository can be re-browsed after
  /// a restart. Null when no candidate URL could be fetched; [error] carries
  /// the reason.
  Future<ExtensionRegistry?> addRepository(String repoUrl) async {
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      final candidates = await registryCandidates(repoUrl, _http);
      Object? lastError;
      for (final candidate in candidates) {
        try {
          final body = await _get(candidate);
          final registry = parseRegistry(body!);
          if (registry.entries.isNotEmpty) {
            return await _adopted(repoUrl, registry);
          }
          lastError = FormatException(
              '$candidate has no installable extensions');
        } on Object catch (e) {
          // This candidate could not be fetched (raw.githubusercontent.com is
          // unreachable on some networks); the jsDelivr mirror is next.
          lastError = e;
        }
      }
      // The last resort: api.github.com's contents endpoint, a different
      // host with different DNS from both of the candidates above.
      final viaApi = await _registryViaGithubApi(candidates.first);
      if (viaApi != null && viaApi.entries.isNotEmpty) {
        return await _adopted(repoUrl, viaApi);
      }
      _error = 'Repository failed: $lastError';
      return null;
    } on Object catch (e) {
      _error = 'Repository failed: $e';
      return null;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Remembers [repoUrl] as browsed, and hands [registry] back.
  Future<ExtensionRegistry> _adopted(
      String repoUrl, ExtensionRegistry registry) async {
    if (!_repos.contains(repoUrl.trim())) {
      _repos.add(repoUrl.trim());
      await _saveRepos();
    }
    return registry;
  }

  /// The registry behind a raw.githubusercontent.com URL, fetched through
  /// api.github.com when the raw host and its jsDelivr mirror both refused.
  /// Null when that refuses too, or the body is not a registry.
  Future<ExtensionRegistry?> _registryViaGithubApi(String rawUrl) async {
    final bytes = await _bytesViaGithubApi(rawUrl);
    if (bytes == null) return null;
    try {
      return parseRegistry(utf8.decode(bytes));
    } on Object {
      return null;
    }
  }

  /// A file's bytes through api.github.com's contents endpoint — the third
  /// host of the chain, for networks where neither raw.githubusercontent.com
  /// nor jsDelivr resolve. Null when the endpoint does not serve the file.
  Future<List<int>?> _bytesViaGithubApi(String rawUrl) async {
    final api = githubApiTwin(rawUrl);
    if (api == null) return null;
    try {
      final body = await _get(api);
      final decoded = jsonDecode(body!);
      if (decoded is! Map<Object?, Object?>) return null;
      if (decoded['encoding'] != 'base64') return null;
      final content = decoded['content'];
      if (content is! String || content.isEmpty) return null;
      // GitHub folds its base64 over lines; the decoder takes it without
      // them.
      return base64Decode(content.replaceAll(RegExp(r'\s'), ''));
    } on Object {
      return null;
    }
  }

  Future<void> removeRepository(String repoUrl) async {
    _repos.remove(repoUrl.trim());
    await _saveRepos();
    notifyListeners();
  }

  Future<void> _saveRepos() async {
    final root = await _root();
    if (root == null) return;
    await File('${root.path}/repos.json').writeAsString(jsonEncode(_repos));
  }

  // ── installs ──

  /// Installs an entry straight from a repository: downloads its
  /// `.mornye-ext`/`.sflx` package — from the registry's URL, or jsDelivr's
  /// mirror of it when raw.githubusercontent.com cannot be reached — unzips
  /// manifest and script, and runs the validate-load-save path.
  Future<bool> installEntry(RegistryEntry entry) async {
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
      final bytes = await _downloadPackage(entry);
      final pair = _unpack(bytes);
      final slug = _slug(entry.label);
      if (_items.any((e) => e.slug == slug)) {
        throw StateError('"${entry.label}" is already installed');
      }
      final loaded = _load(native, slug, pair.$1, pair.$2);
      await _save(loaded, pair);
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

  /// An entry's package bytes, down the three-host chain: the URL the
  /// registry gave (raw.githubusercontent.com), jsDelivr's mirror of it, and
  /// api.github.com's contents endpoint after those.
  Future<List<int>> _downloadPackage(RegistryEntry entry) async {
    final client = ExtensionRegistryClient(client: _http);
    try {
      return await client.downloadPackage(entry);
    } on Object {
      // The raw host refused; the mirror is next.
    }
    final mirror = jsdelivrMirror(entry.downloadUrl);
    if (mirror != null) {
      try {
        return await client.download(mirror);
      } on Object {
        // The mirror refused too; api.github.com is next.
      }
    }
    final viaApi = await _bytesViaGithubApi(entry.downloadUrl);
    if (viaApi != null) return viaApi;
    throw HttpException('could not download "${entry.label}" from any host');
  }

  /// Installs from a package file the user already downloaded
  /// (`.mornye-ext`, `.sflx`, or a zip of the same shape).
  Future<bool> installFromFile(String path) async {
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
      final bytes = await File(path).readAsBytes();
      final pair = _unpack(bytes);
      final name =
          ((jsonDecode(pair.$1) as Map<Object?, Object?>)['name'] ?? 'Extension')
              .toString();
      final slug = _slug(name);
      if (_items.any((e) => e.slug == slug)) {
        throw StateError('"$name" is already installed');
      }
      final loaded = _load(native, slug, pair.$1, pair.$2);
      await _save(loaded, pair);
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

  Future<void> _save(InstalledExtension loaded, (String, String) pair) async {
    final root = await _root();
    if (root == null) return;
    final dir = Directory('${root.path}/${loaded.slug}');
    await dir.create(recursive: true);
    await File('${dir.path}/manifest.json').writeAsString(pair.$1);
    await File('${dir.path}/main.js').writeAsString(pair.$2);
  }

  // ── the provider bridge: what makes an installed plugin DO something ──

  /// Runs one provider method on one plugin, serving its network on the way.
  ///
  /// The plugin's `http`/`fetch` calls are queued inside the core (Rust opens
  /// no sockets); a call that needs the network fails with the requests
  /// pending. This pump serves those requests over Dart's own HTTP client —
  /// so the system proxy and certificates apply — and replays the call,
  /// until it completes or stops asking for anything new. Null when the
  /// method fails outright or the network cannot be served.
  Future<Object?> _pump(int id, String method, List<Object?> args) async {
    final native = _native;
    if (native == null) return null;
    Object? result;
    for (var round = 0; round < 8; round++) {
      try {
        result = native.invokeRaw('ext_call', {
          'id': id,
          'method': method,
          'args': args,
        });
      } on Object {
        // The call failed — the plugin's own error, or the
        // not-answered-yet network error. The pending check below decides
        // which.
        result = null;
      }
      final pending = _unanswered(native, id);
      if (pending.isEmpty) return result;
      for (final request in pending) {
        final reply = await _sendPluginRequest(request);
        native.invokeRaw('ext_reply', {
          'id': id,
          'index': (request['index'] as num).toInt(),
          'reply': reply,
        });
      }
      // Replayed with the network served; the loop runs the call again.
    }
    return result;
  }

  /// The requests the plugin is still waiting on, as the core reports them.
  List<Map<Object?, Object?>> _unanswered(NativeCore native, int id) {
    try {
      final list = native.invokeRaw('ext_pending_requests', {'id': id});
      return (list as List<Object?>? ?? const [])
          .whereType<Map<Object?, Object?>>()
          .toList(growable: false);
    } on Object {
      return const [];
    }
  }

  /// One plugin request over Dart's HTTP client, as the reply the core hands
  /// the plugin: `{"status", "headers", "body"}`, or `{"error"}` when the
  /// request could not be made at all.
  Future<String> _sendPluginRequest(Map<Object?, Object?> request) async {
    try {
      final url = Uri.parse((request['url'] ?? '') as String);
      final method = ((request['method'] ?? 'GET') as String).toUpperCase();
      final body = (request['body'] ?? '') as String;
      final userAgent = (request['user_agent'] ?? '') as String;
      final outgoing = http.Request(method, url);
      for (final pair in (request['headers'] ?? const []) as List<Object?>) {
        if (pair is List && pair.length == 2) {
          outgoing.headers[pair[0].toString()] = pair[1].toString();
        }
      }
      if (userAgent.isNotEmpty && !outgoing.headers.containsKey('user-agent')) {
        outgoing.headers['user-agent'] = userAgent;
      }
      if (body.isNotEmpty && method != 'GET' && method != 'DELETE') {
        outgoing.body = body;
      }
      final streamed =
          await _http.send(outgoing).timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 20));
      return jsonEncode({
        'status': response.statusCode,
        'headers': response.headers,
        'body': utf8.decode(response.bodyBytes, allowMalformed: true),
      });
    } on Object catch (e) {
      return jsonEncode({'error': 'request failed: $e'});
    }
  }

  /// Every installed plugin's tracks for [query], as sora tracks. A plugin
  /// that fails, or has no `searchTracks`, contributes nothing: an extension
  /// that cannot answer is skipped, not fatal.
  Future<List<Track>> searchTracks(String query) async {
    final out = <Track>[];
    for (final ext in List<InstalledExtension>.of(_items)) {
      final result = await _pump(ext.id, 'searchTracks', [query]);
      if (result is! Map<Object?, Object?>) continue;
      final tracks = result['tracks'];
      if (tracks is! List<Object?>) continue;
      for (final track in tracks.whereType<Map<Object?, Object?>>()) {
        final extId = track['id']?.toString();
        if (extId == null || extId.isEmpty) continue;
        out.add(Track(
          id: 'ext:${ext.slug}:$extId',
          title: track['name']?.toString() ?? 'Untitled',
          artist: track['artists']?.toString() ?? '',
          durationMs: (track['duration_ms'] as num?)?.toInt() ?? 0,
          provider: ext.slug,
          album: track['album_name']?.toString(),
          artworkUrl: track['cover_url']?.toString(),
        ));
      }
    }
    return out;
  }

  /// The stream to play for one extension track, when its plugin names one
  /// (`getTrack` → a playable `external_urls`/`preview_url`). Null when the
  /// plugin offers no direct URL for it.
  Future<AudioFormat?> resolve(Track track) async {
    if (!track.id.startsWith('ext:')) return null;
    final parts = track.id.split(':');
    if (parts.length < 3) return null;
    final slug = parts[1];
    final extId = parts.sublist(2).join(':');
    InstalledExtension? ext;
    for (final e in _items) {
      if (e.slug == slug) {
        ext = e;
        break;
      }
    }
    if (ext == null) return null;
    final result = await _pump(ext.id, 'getTrack', [extId]);
    if (result is! Map<Object?, Object?>) return null;
    for (final key in ['external_urls', 'preview_url', 'url']) {
      final value = result[key];
      if (value is String && value.startsWith('http')) {
        return AudioFormat(
          itag: 0,
          mime: 'audio/mpeg',
          bitrateBps: 0,
          url: value,
        );
      }
    }
    return null;
  }

  /// The manifest and script inside a `.mornye-ext`/`.sflx` package: a zip whose
  /// root carries `manifest.json` and one JavaScript file. The script is
  /// `main.js`/`index.js` when named, else the first `.js` at the root.
  (String, String) _unpack(List<int> bytes) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    String? manifest;
    String? script;
    String? scriptFallback;
    for (final file in archive) {
      final name = file.name.split('/').last;
      if (file.isFile) {
        if (name == 'manifest.json' && manifest == null) {
          manifest = utf8.decode(file.content as List<int>);
        } else if (name.endsWith('.js')) {
          if (name == 'main.js' || name == 'index.js') {
            script ??= utf8.decode(file.content as List<int>);
          } else {
            scriptFallback ??= utf8.decode(file.content as List<int>);
          }
        }
      }
    }
    if (manifest == null) {
      throw const FormatException('package has no manifest.json');
    }
    script ??= scriptFallback;
    if (script == null) {
      throw const FormatException('package has no script');
    }
    return (manifest, script);
  }
}
