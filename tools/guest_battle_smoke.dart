// Default mode is fully local. --live-guests explicitly creates two test
// identities on the configured project. No production matches or ratings.
import 'dart:convert';
import 'dart:io';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';
import '../server/local_battle.dart';
import '../server/seat_tickets.dart';
import 'battle_smoke.dart' as race;

void require(bool condition, String check) {
  if (!condition) throw StateError(check);
}

Future<void> expectDenied(Future<String> request, int code) async {
  try {
    await request;
  } on TicketDenied catch (error) {
    if (error.status == code) return;
    rethrow;
  }
  throw StateError('Unexpected ticket');
}

Future<void> boundaries() async {
  var now = 0;
  final gate = SeatTickets(
    (s) async => s == 'valid' ? 'pilot' : null,
    nowMs: () => now,
  );
  final expired = (await gate.issue('valid'))!;
  now = SeatTickets.lifetimeMs;
  require(gate.claim(expired) == null, 'Expired ticket accepted');
  final old = (await gate.issue('valid'))!;
  final fresh = (await gate.issue('valid'))!;
  require(gate.claim(old) == null, 'Replaced ticket accepted');
  require(gate.claim(fresh) == 'pilot', 'Failed claim');
  gate.release('pilot');
  require(gate.claim(fresh) == null, 'Replay after disconnect');
  final host = LocalRaceHost.authenticated(gate);
  await host.start(manual: true);
  final client = BattleTransport(host.port);
  try {
    await expectDenied(client.ticket('valid', version: 'old'), 412);
    await expectDenied(client.ticket('invalid'), 401);
    final ticket = await client.ticket('valid');
    final socket = await client.open(ticket);
    final done = socket.drain<void>();
    try {
      await expectDenied(client.ticket('valid'), 401);
      try {
        final extra = await client.open(ticket);
        extra.listen((_) {});
        await extra.close();
        throw StateError('Reused WebSocket ticket');
      } on WebSocketException {
        // The ticket no longer exists.
      }
    } finally {
      await socket.close();
      await done;
    }
  } finally {
    await host.stop();
  }
  stdout.writeln(
    'Build, invalid session, expiry, replacement, one seat and replay checks passed.',
  );
}

Future<String?> guest(ProjectAuth auth, {String? logout}) async {
  final http = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final uri = auth.origin.resolve(
      logout == null ? '/auth/v1/signup' : '/auth/v1/logout?scope=local',
    );
    final req = await http.postUrl(uri);
    req.followRedirects = false;
    req.headers.set('apikey', auth.publishableKey);
    if (logout == null) {
      req.headers.contentType = ContentType.json;
      req.write('{"data":{}}');
    } else {
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $logout');
      req.contentLength = 0;
    }
    final res = await req.close().timeout(const Duration(seconds: 12));
    final body = await utf8.decoder
        .bind(res)
        .join()
        .timeout(const Duration(seconds: 5));
    require(
      res.statusCode >= 200 && res.statusCode < 300,
      'Guest operation returned ${res.statusCode}',
    );
    if (logout != null) return null;
    final data = jsonDecode(body);
    require(data['user']['is_anonymous'] == true, 'Expected guest');
    return data['access_token'] as String;
  } finally {
    http.close(force: true);
  }
}

Future<void> main(List<String> args) async {
  await boundaries();
  final live = args.length == 1 && args.single == '--live-guests';
  final auth = live ? ProjectAuth.local() : null;
  final sessions = <String>[];
  try {
    for (var i = 0; i < 2; i++) {
      sessions.add(auth == null ? 'test-$i' : (await guest(auth))!);
    }
    final gate = SeatTickets(
      auth == null
          ? (value) async => sessions.contains(value) ? value : null
          : auth.verify,
    );
    await race.check(
      2,
      authenticatedHost: LocalRaceHost.authenticated(gate),
      connect: (port, i) async {
        final transport = BattleTransport(port);
        return transport.open(await transport.ticket(sessions[i]));
      },
    );
    stdout.writeln(
      live
          ? 'Two live Supabase guests verified on loopback.'
          : 'Simulated identities verified on loopback.',
    );
  } finally {
    if (auth != null) {
      await Future.wait(sessions.map((s) => guest(auth, logout: s)));
      stdout.writeln('Test sessions signed out.');
    }
  }
}
