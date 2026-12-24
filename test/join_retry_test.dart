import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/data/battle_transport.dart';

class _Flaky extends BattleTransport {
  _Flaky(this.error) : super(1);
  final Object error;
  int tickets = 0, wakes = 0;
  @override
  Future<void> wake() async => wakes++;
  @override
  Future<String> ticket(
    String session, {
    String version = BattleTransport.build,
    String pilotName = '',
  }) async {
    tickets++;
    throw error;
  }
}

void main() {
  setUp(() => BattleSession.joinRetryDelay = Duration.zero);
  tearDown(
    () => BattleSession.joinRetryDelay = const Duration(milliseconds: 600),
  );

  test('a network failure is retried with fresh tickets, then reported', () async {
    final link = _Flaky(const SocketException('lost'));
    final s = BattleSession(transport: link);
    await s.join('x');
    expect(link.wakes, 1);
    expect(link.tickets, 3);
    expect(s.stage, BattleStage.failed);
    expect(s.error, contains('unavailable'));
    s.dispose();
  });

  test('an answer from the host is never retried', () async {
    for (final status in [401, 409, 412]) {
      final link = _Flaky(TicketDenied(status));
      final s = BattleSession(transport: link);
      await s.join('x');
      expect(link.tickets, 1);
      expect(s.stage, BattleStage.failed);
      s.dispose();
    }
  });

  test('leaving while connecting stops the attempts', () async {
    final link = _Flaky(const SocketException('lost'));
    final s = BattleSession(transport: link);
    final joining = s.join('x');
    s.dispose();
    await joining;
    expect(link.tickets, 0);
  });
}
