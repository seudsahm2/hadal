import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:hadal/features/descent/sim/race_rules.dart';

import 'preview_auth.dart';

/// The private preview's endpoint and public key are fixed at build time.
class BattleTransport {
  const BattleTransport(this.port);
  final int port;
  static const build = raceBuild;
  static const host = String.fromEnvironment('SHELF_HOST');
  static const access = String.fromEnvironment('SHELF_ACCESS');
  static const modulus = String.fromEnvironment('SHELF_MODULUS');
  static const internet = host != '';

  /// A free cloud host sleeps when idle and needs about a minute to start.
  /// The first request wakes it, so wait for an answer before taking a seat.
  Future<void> wake() async {
    if (!internet) return;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await http.getUrl(
        Uri(scheme: 'https', host: host, path: '/health'),
      );
      final response = await request.close().timeout(
        const Duration(seconds: 90),
      );
      await response.drain<void>().timeout(const Duration(seconds: 5));
    } catch (_) {
      // Joining reports the failure if the host is really unavailable.
    } finally {
      http.close(force: true);
    }
  }

  Future<String> ticket(
    String session, {
    String version = build,
    String pilotName = '',
  }) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = internet
          ? await http.postUrl(
              Uri(scheme: 'https', host: host, path: '/ticket'),
            )
          : await http.post('127.0.0.1', port, '/ticket');
      if (internet) {
        request.headers.set('x-shelf-preview', access);
        // Only a shared tunnel needs the extra envelope. A host with its own
        // HTTPS address receives the session directly.
        if (modulus.isNotEmpty) session = sealSession(session, modulus);
      }
      request.followRedirects = false;
      request.headers.set('x-hadal-build', version);
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $session');
      if (pilotName.isNotEmpty) {
        request.headers.set(
          'x-hadal-name',
          base64Url.encode(utf8.encode(pilotName)),
        );
      }
      request.contentLength = 0;
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      if (response.statusCode != 200) throw TicketDenied(response.statusCode);
      final data = jsonDecode(
        await utf8.decoder
            .bind(response)
            .join()
            .timeout(const Duration(seconds: 3)),
      );
      if (data['v'] != 1 || data['ticket'] is! String) {
        throw const FormatException('Unsupported ticket');
      }
      return data['ticket'] as String;
    } finally {
      http.close(force: true);
    }
  }

  Future<WebSocket> open(String ticket) => _connect(ticket, 'battle');

  /// A connection for the seat with this [key]. It takes the seat only once
  /// the phone says so on it, so several can be tried at the same time.
  Future<WebSocket> resume(String key) => _connect(key, 'resume');

  Future<WebSocket> _connect(String ticket, String path) async {
    final pending = WebSocket.connect(
      internet ? 'wss://$host/$path' : 'ws://127.0.0.1:$port/$path',
      headers: {
        'x-hadal-build': build,
        if (internet) 'x-shelf-preview': access,
        HttpHeaders.authorizationHeader: 'Bearer $ticket',
      },
      compression: const CompressionOptions(
        clientNoContextTakeover: true,
        serverNoContextTakeover: true,
      ),
    );
    try {
      return await pending.timeout(const Duration(seconds: 12));
    } on TimeoutException {
      pending.then<void>((ws) {
        ws.close();
      }, onError: (Object _) {});
      rethrow;
    }
  }
}

class TicketDenied implements Exception {
  const TicketDenied(this.status);
  final int status;
  @override
  String toString() => 'Race ticket rejected ($status)';
}
