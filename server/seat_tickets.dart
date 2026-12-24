import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:hadal/features/descent/sim/race_rules.dart';

class NameTaken implements Exception {}

typedef NamedPilot = Future<String?> Function(String token, String name);
typedef VerifyPilot = Future<String?> Function(String accessToken);

/// Dev service with one authority per host. No project admin credentials.
class ProjectAuth {
  ProjectAuth(this.origin, this.publishableKey) {
    if (origin.scheme != 'https' ||
        !RegExp(r'^[a-z0-9]{20}\.supabase\.co$').hasMatch(origin.host) ||
        origin.userInfo.isNotEmpty ||
        origin.port != 443 ||
        !publishableKey.startsWith('sb_publishable_')) {
      throw ArgumentError(
        'Expected a Supabase project URL and publishable key',
      );
    }
  }
  factory ProjectAuth.local() {
    final config = jsonDecode(File('dart_defines.json').readAsStringSync());
    return ProjectAuth(
      Uri.parse(config['SUPABASE_URL']),
      config['SUPABASE_ANON_KEY'],
    );
  }
  final Uri origin;
  final String publishableKey;

  Future<String?> reserve(String token, String name) async {
    final id = await verify(token);
    if (id == null) return null;
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await http.postUrl(
        origin.resolve('/rest/v1/battle_names?on_conflict=pilot_id'),
      );
      req.followRedirects = false;
      req.headers.set('apikey', publishableKey);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      req.headers.set('Prefer', 'resolution=merge-duplicates,return=minimal');
      req.headers.contentType = ContentType.json;
      req.add(utf8.encode(jsonEncode({'pilot_id': id, 'display_name': name})));
      final res = await req.close().timeout(const Duration(seconds: 5));
      await res.drain<void>();
      if (res.statusCode == 409 || res.statusCode == 400) throw NameTaken();
      if (res.statusCode != 201 &&
          res.statusCode != 200 &&
          res.statusCode != 204) {
        throw const HttpException('Pilot registry unavailable');
      }
      return id;
    } finally {
      http.close(force: true);
    }
  }

  /// The trusted project decides the identity. Never use a client-supplied ID.
  Future<String?> verify(String token) async {
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await http.getUrl(origin.resolve('/auth/v1/user'));
      req.followRedirects = false;
      req.headers.set('apikey', publishableKey);
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode == 401 || res.statusCode == 403) return null;
      if (res.statusCode != 200) throw const HttpException('Auth unavailable');
      final body = jsonDecode(
        await utf8.decoder.bind(res).join().timeout(const Duration(seconds: 5)),
      );
      return body['role'] == 'authenticated' ? body['id'] as String? : null;
    } finally {
      http.close(force: true);
    }
  }
}

/// A ticket reserves no seat until redeemed. Each host has its own ticket
/// store and monotonic clock. A restart invalidates all outstanding tickets.
class SeatTickets {
  SeatTickets(this.verify, {this.reserve, int Function()? nowMs})
    : _now = nowMs ?? _clock();
  final VerifyPilot verify;
  final NamedPilot? reserve;
  final _boundNames = <String, String>{};
  String? nameFor(String id) => _boundNames[id];
  final int Function() _now;
  static int Function() _clock() {
    final timer = Stopwatch()..start();
    return () => timer.elapsedMilliseconds;
  }

  static const build = raceBuild;
  static const lifetimeMs = 15000;
  final _random = Random.secure();
  final _tickets = <String, ({String pilot, String name, int until})>{};
  final _active = <String>{};

  Future<String?> issue(String token, {String name = ''}) async {
    if (token.isEmpty || token.length > 8192) return null;
    final pilot = await (reserve?.call(token, name) ?? verify(token)).timeout(
      const Duration(seconds: 10),
    );
    if (pilot == null || pilot.isEmpty || _active.contains(pilot)) return null;
    final now = _now();
    _tickets.removeWhere(
      (_, entry) => entry.until <= now || entry.pilot == pilot,
    );
    if (_tickets.length >= 256) return null;
    final key = base64UrlEncode(List.generate(32, (_) => _random.nextInt(256)));
    _tickets[key] = (pilot: pilot, name: name, until: now + lifetimeMs);
    return key;
  }

  String? claim(String key) {
    final entry = _tickets.remove(key);
    if (entry == null || entry.until <= _now() || !_active.add(entry.pilot)) {
      return null;
    }
    if (reserve != null) _boundNames[entry.pilot] = entry.name;
    return entry.pilot;
  }

  void release(String pilot) {
    _active.remove(pilot);
    _boundNames.remove(pilot);
  }
}
