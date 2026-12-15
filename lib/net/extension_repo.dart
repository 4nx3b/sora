/// Mornye's decentralized extension repositories, browse side.
///
/// A repository is any URL that serves a `registry.json` — the contract
/// Mornye's `Repo` tab uses (rust_backend/crates/extensions/src/repository/
/// model.rs, LGPL-3.0-only; see NOTICE). This file reads that registry:
/// entries, names, descriptions, categories, and the `.mornye-ext` package
/// URL each entry downloads from. Installing is ExtensionsController's job.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class RegistryEntry {
  const RegistryEntry({
    required this.id,
    required this.name,
    required this.version,
    required this.downloadUrl,
    this.displayName,
    this.description,
    this.category,
    this.iconUrl,
    this.downloads,
  });

  /// Wire format of Mornye's registry.json (case-insensitive keys there; here
  /// the two spellings Mornye writes are both accepted).
  factory RegistryEntry.fromJson(Map<Object?, Object?> json) {
    String str(Object? key, [Object? alt]) =>
        (json[key] ?? json[alt] ?? '').toString();
    return RegistryEntry(
      id: str('id'),
      name: str('name'),
      version: str('version'),
      downloadUrl: str('download_url', 'downloadUrl'),
      displayName: str('display_name', 'displayName'),
      description: str('description'),
      category: str('category'),
      iconUrl: str('icon_url', 'iconUrl'),
      downloads: json['downloads'] is num ? json['downloads'] as num : null,
    );
  }

  final String id;
  final String name;
  final String version;
  final String downloadUrl;

  /// The human-facing label: display name falls back to name.
  final String? displayName;
  final String? description;
  final String? category;
  final String? iconUrl;
  final num? downloads;

  String get label =>
      (displayName == null || displayName!.isEmpty) ? name : displayName!;
}

class ExtensionRegistry {
  const ExtensionRegistry({required this.name, required this.entries});

  final String name;
  final List<RegistryEntry> entries;
}

/// Parses a `registry.json` body. Lenient by design, like Mornye's own reader:
/// unknown fields and odd types never fail a registry — an entry without a
/// usable download URL is dropped rather than taking the whole list down.
ExtensionRegistry parseRegistry(String body) {
  Object? decoded;
  try {
    decoded = jsonDecode(body);
  } on FormatException {
    return const ExtensionRegistry(name: '', entries: []);
  }
  if (decoded is! Map<Object?, Object?>) {
    return const ExtensionRegistry(name: '', entries: []);
  }
  final name = (decoded['name'] ?? '').toString();
  final rawEntries = decoded['extensions'];
  final entries = <RegistryEntry>[];
  if (rawEntries is List<Object?>) {
    for (final e in rawEntries) {
      if (e is! Map<Object?, Object?>) continue;
      final entry = RegistryEntry.fromJson(e);
      final uri = Uri.tryParse(entry.downloadUrl);
      if (entry.id.isEmpty || uri == null || !uri.hasScheme) continue;
      entries.add(entry);
    }
  }
  return ExtensionRegistry(name: name, entries: entries);
}

class ExtensionRegistryClient {
  ExtensionRegistryClient({http.Client? client})
      : _http = client ?? http.Client();

  final http.Client _http;

  /// Fetches and parses the registry at [repoUrl]. Throws on network errors;
  /// the caller shows the message.
  Future<ExtensionRegistry> fetch(String repoUrl) async {
    final uri = Uri.tryParse(repoUrl.trim());
    if (uri == null || !uri.hasScheme) {
      throw const FormatException('Enter a repository URL.');
    }
    final res = await _http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode} for $uri');
    }
    return parseRegistry(utf8.decode(res.bodyBytes));
  }

  /// Downloads bytes from [url], with the package timeout.
  Future<List<int>> download(String url) async {
    final uri = Uri.parse(url);
    final res = await _http.get(uri).timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode} for $uri');
    }
    return res.bodyBytes;
  }

  /// Downloads an entry's `.mornye-ext` package bytes.
  Future<List<int>> downloadPackage(RegistryEntry entry) =>
      download(entry.downloadUrl);

  void close() => _http.close();
}

// ── repository links, resolved the way Mornye's Repo tab resolves them ──

/// What a user typed into the repository field: a GitHub page, a raw
/// registry URL, or something else that is taken as it is.
enum RegistryLocation { direct, github }

/// Repository links, resolved the way Mornye's Repo tab resolves them ──

/// What a user pasted, made a URL: `github.com/<owner>/<repo>` and
/// `www.github.com/<owner>/<repo>` get their `https://` and lose the `www.`
/// — phones' share sheets and keyboards rarely include a scheme, and the
/// screen's own example shows the bare form.
String normalizeRepositoryInput(String input) {
  var raw = input.trim();
  if (raw.startsWith('www.github.com/')) {
    raw = 'https://github.com/${raw.substring('www.github.com/'.length)}';
  } else if (raw.startsWith('github.com/')) {
    raw = 'https://$raw';
  } else if (raw.startsWith('https://www.github.com/') ||
      raw.startsWith('http://www.github.com/')) {
    raw = raw.replaceFirst('://www.github.com/', '://github.com/');
  }
  return raw;
}

/// Parses an input into a registry location, as Mornye's `registry_location`
/// does (rust_backend/crates/extensions/src/repository/urls.rs): a
/// `github.com/<owner>/<repo>` page — with or without `/tree/<ref>` —
/// becomes that repo's registry.json on raw.githubusercontent.com; a
/// `raw.githubusercontent.com` URL is already a registry; anything else with
/// a scheme is used as it is.
({RegistryLocation kind, String? owner, String? repo, String? ref, String url})
    registryLocation(String input) {
  final raw = normalizeRepositoryInput(input);
  if (raw.contains('raw.githubusercontent.com')) {
    return (
      kind: RegistryLocation.direct,
      owner: null,
      repo: null,
      ref: null,
      url: raw,
    );
  }
  for (final prefix in const ['https://github.com/', 'http://github.com/']) {
    if (raw.startsWith(prefix)) {
      final path = raw.substring(prefix.length);
      final parts = path.split('/');
      final owner = parts.isNotEmpty ? parts[0] : '';
      final repository =
          parts.length > 1 ? parts[1].replaceAll('.git', '') : '';
      if (owner.isNotEmpty && repository.isNotEmpty) {
        String? gitRef;
        if (parts.length > 2 && (parts[2] == 'tree' || parts[2] == 'blob')) {
          gitRef = parts.length > 3 ? parts[3] : null;
        }
        return (
          kind: RegistryLocation.github,
          owner: owner,
          repo: repository,
          ref: gitRef,
          url: 'https://github.com/$owner/$repository',
        );
      }
    }
  }
  return (
    kind: RegistryLocation.direct,
    owner: null,
    repo: null,
    ref: null,
    url: raw,
  );
}

/// The registry.json URLs to try, in order, for what the user typed:
/// the raw.githubusercontent.com one first, and jsDelivr's mirror of the
/// same file second for networks where raw.githubusercontent.com does not
/// resolve.
Future<List<String>> registryCandidates(String input, http.Client client) async {
  final location = registryLocation(input);
  final uri = Uri.tryParse(location.url);
  if (uri == null || !uri.hasScheme) {
    throw const FormatException(
        'Paste a repository link, like '
        'https://github.com/mornyeapp/Mornye-Extension');
  }

  if (location.kind == RegistryLocation.direct) {
    final url = location.url.endsWith('registry.json')
        ? location.url
        : '${location.url.replaceAll(RegExp(r'/$'), '')}/registry.json';
    return [url, ..._jsdelivrTwins(url)];
  }

  final owner = location.owner!;
  final repo = location.repo!;
  String branch = location.ref ?? '';
  if (branch.isEmpty) {
    // The repo's default branch, from the GitHub API; "main" when the API
    // cannot be asked, as Mornye falls back.
    try {
      final api = Uri.parse('https://api.github.com/repos/$owner/$repo');
      final res =
          await client.get(api).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, Object?>) {
          final b = decoded['default_branch'];
          if (b is String && b.isNotEmpty) branch = b;
        }
      }
    } on Object {
      // DNS or reachability: fall through to the default.
    }
    branch = branch.isEmpty ? 'main' : branch;
  }

  final raw =
      'https://raw.githubusercontent.com/$owner/$repo/$branch/registry.json';
  return [
    raw,
    'https://cdn.jsdelivr.net/gh/$owner/$repo@$branch/registry.json',
  ];
}

/// jsDelivr's mirror of a raw.githubusercontent.com URL, when there is one;
/// an empty list when the URL is not that shape.
List<String> _jsdelivrTwins(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host != 'raw.githubusercontent.com') return const [];
  final segments = uri.pathSegments;
  if (segments.length < 2) return const [];
  return [
    'https://cdn.jsdelivr.net/gh/${segments[0]}/${segments[1]}@${segments[2]}'
        '/${segments.skip(3).join('/')}',
  ];
}

/// jsDelivr's mirror of a raw.githubusercontent.com download URL, for the
/// same fallback reason: entries whose package cannot be fetched from
/// raw.githubusercontent.com are re-fetched from the mirror.
String? jsdelivrMirror(String url) {
  final twins = _jsdelivrTwins(url);
  return twins.isEmpty ? null : twins.first;
}

/// api.github.com's contents endpoint serving the same file as a
/// raw.githubusercontent.com URL — the last resort for networks where
/// neither raw.githubusercontent.com nor jsDelivr resolve, as
/// api.github.com is a different host with different DNS. The response is
/// JSON with the file's bytes in base64, which the caller decodes; the
/// endpoint answers the file's *current* state, so the `ref` is pinned in
/// the query.
String? githubApiTwin(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host != 'raw.githubusercontent.com') return null;
  final segments = uri.pathSegments;
  if (segments.length < 4) return null;
  return 'https://api.github.com/repos/${segments[0]}/${segments[1]}'
      '/contents/${segments.skip(3).join('/')}?ref=${segments[2]}';
}
