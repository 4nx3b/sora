/// Devices / remote control over the LAN (FEATURES.md, "Devices / remote
/// control / LAN pairing").
///
/// A hand-rolled minimal HTTP endpoint on the local network: the phone and
/// anything on the same Wi-Fi speak plain JSON to it. Pairing is a four-digit
/// code shown on the settings page and required by every request, so a
/// coffee-shop neighbour gets nothing.
library;

import 'dart:convert';
import 'dart:io' as io;

import 'player_state.dart';

class LanRemote {
  LanRemote({this.port = 4321});

  /// The one remote the tools screen runs.
  static final LanRemote instance = LanRemote();

  final int port;
  io.ServerSocket? _server;
  PlayerController? _player;

  /// The pairing code, regenerated on every start.
  String _code = '';
  String get code => _code;

  bool get isRunning => _server != null;

  static const _alphabet = '0123456789';

  String _newCode() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      for (var i = 0; i < 4; i++) _alphabet[(now >> (i * 3)) % _alphabet.length],
    ].join();
  }

  Future<bool> start(PlayerController player) async {
    if (_server != null) return true;
    _player = player;
    _code = _newCode();
    try {
      _server = await io.ServerSocket.bind(io.InternetAddress.anyIPv4, port);
      _server!.listen(_handle, onError: (Object _) {});
      return true;
    } on Object {
      _server = null;
      return false;
    }
  }

  Future<void> stop() async {
    await _server?.close();
    _server = null;
    _player = null;
  }

  Future<void> _handle(io.Socket socket) async {
    try {
      socket.timeout(const Duration(seconds: 5));
      final request = await socket.first;
      final text = utf8.decode(request, allowMalformed: true);
      final lines = const LineSplitter().convert(text);
      if (lines.isEmpty) {
        socket.close();
        return;
      }
      final parts = lines[0].split(' ');
      final path = parts.length > 1 ? Uri.parse(parts[1]) : Uri(path: '/');
      final query = path.queryParameters;
      final headers = <String, String>{};
      for (final line in lines.skip(1)) {
        final colon = line.indexOf(':');
        if (colon < 0) break;
        headers[line.substring(0, colon).trim().toLowerCase()] =
            line.substring(colon + 1).trim();
      }
      final supplied = query['code'] ?? headers['x-pairing-code'] ?? '';
      final (status, body) = supplied == _code
          ? await _answer(path.path)
          : (403, {'error': 'pairing required'});
      final payload = jsonEncode(body);
      socket.write('HTTP/1.1 $status ${_phrase(status)}\r\n'
          'Content-Type: application/json\r\n'
          'Content-Length: ${payload.length}\r\n'
          'Connection: close\r\n\r\n'
          '$payload');
      await socket.flush();
      await socket.close();
    } on Object {
      try {
        await socket.close();
      } on Object {
        // already closed
      }
    }
  }

  Future<(int, Map<String, Object?>)> _answer(String path) async {
    final player = _player;
    if (player == null) return (503, {'error': 'player not attached'});
    final snapshot = player.snapshot;
    switch (path) {
      case '/status':
        return (
          200,
          {
            'playing': snapshot.playing,
            'title': snapshot.current?.title,
            'artist': snapshot.current?.artist,
            'position_ms': snapshot.positionMs,
            'duration_ms': snapshot.durationMs,
            'queue_len': snapshot.queueLen,
          }
        );
      case '/play':
        if (!snapshot.playing) await player.togglePlay();
        return (200, {'ok': true});
      case '/pause':
        if (snapshot.playing) await player.togglePlay();
        return (200, {'ok': true});
      case '/next':
        await player.next();
        return (200, {'ok': true});
      case '/previous':
        await player.previous();
        return (200, {'ok': true});
      case '/toggle':
        await player.togglePlay();
        return (200, {'ok': true});
      default:
        return (404, {'error': 'unknown endpoint'});
    }
  }

  String _phrase(int status) => switch (status) {
        200 => 'OK',
        403 => 'Forbidden',
        404 => 'Not Found',
        _ => 'Server Error',
      };
}
