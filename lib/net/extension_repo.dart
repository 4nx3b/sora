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

  /// Downloads an entry's `.mornye-ext` package bytes.
  Future<List<int>> downloadPackage(RegistryEntry entry) async {
    final uri = Uri.parse(entry.downloadUrl);
    final res = await _http.get(uri).timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw HttpException('HTTP ${res.statusCode} for $uri');
    }
    return res.bodyBytes;
  }

  void close() => _http.close();
}
