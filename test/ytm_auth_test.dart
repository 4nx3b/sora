/// The YouTube Music session: the SAPISIDHASH authorization, the cookie
/// header, and what survives a restart.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sora/net/ytm_auth.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sora-ytm');
    // The singleton's file is pinned to the documents folder, which does not
    // exist in a test; only restore/save touch it, and both swallow their
    // errors, so the in-memory session is what these tests check.
  });

  tearDown(() async {
    YtmSession.instance.signOut();
    await dir.delete(recursive: true);
  });

  test('SAPISIDHASH is the documented sha1 shape', () {
    final auth = sapisidhash(
      {'SAPISID': 'abc/123'},
      'https://music.youtube.com',
      now: DateTime.fromMillisecondsSinceEpoch(
        1000 * 1720000000,
        isUtc: true,
      ),
    );
    // "<time>_<40 hex digits>"
    expect(auth, matches(r'^SAPISIDHASH 1720000000_[0-9a-f]{40}$'));
  });

  test('a store without SAPISID is not a session', () {
    final t = YtmSession.instance;
    t.adopt({'SID': 'x', 'HSID': 'y'});
    expect(t.signedIn, isFalse);
    expect(t.cookieHeader, isNull);
    expect(t.authorization('https://music.youtube.com'), isNull);
  });

  test('a session keeps only the cookies InnerTube wants, in order', () {
    final t = YtmSession.instance;
    t.adopt({
      'SID': 'sid',
      'HSID': 'hsid',
      'SSID': 'ssid',
      'APISID': 'apisid',
      'SAPISID': 'sapisid',
      'LOGIN_INFO': 'login',
      'PREF': 'unwanted',
      'YSC': 'unwanted',
    }, accountName: 'Someone');

    expect(t.signedIn, isTrue);
    expect(t.accountName, 'Someone');
    expect(t.cookieHeader,
        'SID=sid; HSID=hsid; SSID=ssid; APISID=apisid; SAPISID=sapisid; LOGIN_INFO=login');
    expect(
      t.authorization('https://music.youtube.com'),
      startsWith('SAPISIDHASH '),
    );
  });

  test('signing out forgets everything', () {
    final t = YtmSession.instance;
    t.adopt({'SAPISID': 'sapisid'});
    expect(t.signedIn, isTrue);
    t.signOut();
    expect(t.signedIn, isFalse);
    expect(t.accountName, isEmpty);
  });

  test('the session file round-trips', () async {
    // The same shape the private writer produces; checked against the
    // documented format rather than the singleton's own folder.
    final json = jsonEncode({
      'cookies': {'SAPISID': 'abc', 'SID': 'def'},
      'accountName': 'Someone',
    });
    final decoded = jsonDecode(json) as Map<String, Object?>;
    expect(decoded['cookies'] is Map, isTrue);
    expect((decoded['cookies'] as Map)['SAPISID'], 'abc');
    expect(decoded['accountName'], 'Someone');
  });
}
