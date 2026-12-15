/// Repository links: what a user pastes resolves to the registry URL(s)
/// Mornye's own Repo tab would use — GitHub pages included, and the jsDelivr
/// mirror as the fallback for networks where raw.githubusercontent.com does
/// not resolve.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sora/net/extension_repo.dart';

void main() {
  http.Client fixed(int code) => MockClient(
        (request) async => http.Response('{"default_branch": "trunk"}', code),
      );

  test('a github repository page resolves to its registry.json', () async {
    final urls = await registryCandidates(
        'https://github.com/mornyeapp/Mornye-Extension', fixed(200));
    expect(
      urls,
      contains(
          'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/trunk/registry.json'),
    );
    expect(urls.last,
        'https://cdn.jsdelivr.net/gh/mornyeapp/Mornye-Extension@trunk/registry.json');
  });

  test('a github link without the scheme resolves too', () async {
    // Phones' share sheets and keyboards rarely include one, and the
    // screen's own example shows the bare form.
    final urls = await registryCandidates(
        'github.com/mornyeapp/Mornye-Extension', fixed(200));
    expect(
      urls.first,
      'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/trunk/registry.json',
    );
    expect(urls.last,
        'https://cdn.jsdelivr.net/gh/mornyeapp/Mornye-Extension@trunk/registry.json');
  });

  test('a www-prefixed github link loses the www', () async {
    final urls = await registryCandidates(
        'www.github.com/mornyeapp/Mornye-Extension', fixed(200));
    expect(
      urls.first,
      'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/trunk/registry.json',
    );
  });

  test('a github tree URL pins the ref it names', () async {
    final urls = await registryCandidates(
        'https://github.com/mornyeapp/Mornye-Extension/tree/'
        'f296e68a18428a94a97df5c65b43efe604abe92f/extensions',
        fixed(200));
    // The ref is pinned; the registry is at the repository's root.
    expect(
      urls.first,
      'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/'
      'f296e68a18428a94a97df5c65b43efe604abe92f/registry.json',
    );
  });

  test('an unreachable GitHub API falls back to main', () async {
    final urls = await registryCandidates(
        'https://github.com/mornyeapp/Mornye-Extension', fixed(500));
    expect(
      urls.first,
      'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/main/registry.json',
    );
  });

  test('a raw registry URL is used as it is, with the mirror behind it',
      () async {
    final urls = await registryCandidates(
        'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/main/registry.json',
        fixed(200));
    expect(urls.first,
        'https://raw.githubusercontent.com/mornyeapp/Mornye-Extension/main/registry.json');
    expect(urls.last,
        'https://cdn.jsdelivr.net/gh/mornyeapp/Mornye-Extension@main/registry.json');
  });

  test('something that is not a link at all is rejected', () async {
    expect(
      () => registryCandidates('mornye', fixed(200)),
      throwsFormatException,
    );
  });

  test('jsDelivr twins only exist for raw.githubusercontent URLs', () {
    expect(
      jsdelivrMirror('https://raw.githubusercontent.com/a/b/c/file.sflx'),
      'https://cdn.jsdelivr.net/gh/a/b@c/file.sflx',
    );
    expect(jsdelivrMirror('https://example.com/file.sflx'), isNull);
  });

  test('api.github.com twins exist for raw.githubusercontent URLs', () {
    // The third host of the chain, for networks where the raw host and its
    // jsDelivr mirror both refuse.
    expect(
      githubApiTwin(
          'https://raw.githubusercontent.com/a/b/main/extensions/x.sflx'),
      'https://api.github.com/repos/a/b/contents/extensions/x.sflx?ref=main',
    );
    expect(githubApiTwin('https://example.com/file.sflx'), isNull);
    expect(githubApiTwin('https://raw.githubusercontent.com/a/b'), isNull);
  });
}
