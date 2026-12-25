import 'dart:async';
import 'dart:io';

import '../local_battle.dart';
import '../problem_log.dart';
import '../race_store.dart';
import '../seat_tickets.dart';

/// Private preview on a container platform that terminates HTTPS itself.
/// Every setting comes from the environment. The database key can save races
/// and must never reach a phone or the repository.
Future<void> main() async {
  final problems = ProblemLog(stdout.writeln);
  var ready = false;
  runZonedGuarded(
    () async {
      await _host(problems);
      ready = true;
    },
    (error, stack) {
      problems('host', error, stack);
      // Without its settings or its port there is nothing to keep running.
      if (!ready) exit(1);
    },
  );
}

Future<void> _host(ProblemLog problems) async {
  String need(String key) {
    final value = Platform.environment[key] ?? '';
    if (value.isEmpty) throw StateError('Missing $key');
    return value;
  }

  final access = need('SHELF_ACCESS');
  if (access.length < 32) throw StateError('SHELF_ACCESS is too short');
  final origin = Uri.parse(need('SUPABASE_URL'));
  final project = ProjectAuth(origin, need('SUPABASE_ANON_KEY'));
  final clock = Stopwatch()..start();
  final attempts = <int>[];
  Future<String?> reserve(String token, String name) async {
    final now = clock.elapsedMilliseconds;
    attempts.removeWhere((t) => now - t > 60000);
    if (attempts.length >= 40) return null;
    attempts.add(now);
    return project.reserve(token, name);
  }

  final store = SupabaseRaceStore(origin, need('SUPABASE_RACE_KEY'));
  final host =
      LocalRaceHost.authenticated(
          SeatTickets(project.verify, reserve: reserve),
          access: access,
          outbox: RaceOutbox(store, trace: stdout.writeln),
          finishedRaces: store.finishedRaces,
        )
        ..timingTrace = stdout.writeln
        ..problems = problems;
  await host.start(
    port: int.parse(Platform.environment['PORT'] ?? '10000'),
    address: InternetAddress.anyIPv4,
  );
  host.stopOnSignal();
  stdout.writeln('HADAL race host ready');
}
