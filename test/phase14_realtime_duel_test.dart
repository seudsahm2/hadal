import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/game/domain/match_state.dart';
import 'package:hadal/features/game/flame/hadal_game.dart';
import 'package:hadal/features/multiplayer/data/realtime_duel_channel.dart';
import 'package:hadal/features/multiplayer/domain/duel_packet.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Phase 14 — Realtime Broadcast (15–20 Hz) & Disconnect Handling', () {
    test('DuelPacket serializes and deserializes cleanly', () {
      const packet = DuelPacket(
        senderId: 'pilot-a',
        x: 210.5,
        vx: -42.0,
        y: 1200.0,
        vy: 310.0,
        hullPsi: 78.0,
        capacitorBars: 2,
        isDiving: true,
        sonarPingActive: true,
        activeSabotageEvent: 'mod_silt_cloud',
        seq: 12,
      );
      final roundtrip = DuelPacket.fromJson(packet.toJson());
      expect(roundtrip.senderId, 'pilot-a');
      expect(roundtrip.x, 210.5);
      expect(roundtrip.vx, -42.0);
      expect(roundtrip.hullPsi, 78.0);
      expect(roundtrip.sonarPingActive, isTrue);
      expect(roundtrip.activeSabotageEvent, 'mod_silt_cloud');
    });

    test('RealtimeDuelSession broadcasts at 60ms (~16.7 Hz) and applies remote packets + disconnect timers', () async {
      final transport = MockDuelRealtimeTransport();
      final session = RealtimeDuelSession(
        matchId: 'match-14',
        localUserId: 'local-pilot',
        transport: transport,
      );
      await session.start();
      expect(transport.connected, isTrue);

      final game = HadalGame(
        splitScreenEnabled: true,
        realtimeSession: session,
      );
      game.onGameResize(Vector2(390, 844));
      await game.onLoad();

      // Advance 100ms -> at least 1 broadcast packet sent at 60ms interval
      game.update(0.05);
      game.update(0.05);
      expect(transport.sentPackets.length, 1);

      // Simulate remote rival packet with Silt Cloud + Sonar Ping
      transport.simulateIncomingPacket(
        const DuelPacket(
          senderId: 'remote-pilot',
          x: 280.0,
          vx: 0.0,
          y: 600.0,
          vy: 260.0,
          hullPsi: 64.0,
          capacitorBars: 1,
          isDiving: false,
          sonarPingActive: true,
          activeSabotageEvent: 'mod_silt_cloud',
        ),
      );

      game.update(0.05);
      expect(game.rivalHullPsi, 64.0);
      expect(game.playerWorld.isSiltActive, isTrue);
      expect(game.rivalSonarRevealActive, isTrue);

      // Simulate 4.5s silence -> SIGNAL INTERFERENCE...
      for (var i = 0; i < 90; i++) {
        game.update(0.05);
      }
      expect(session.isSignalInterference, isTrue);
      expect(game.isMatchOver, isFalse);

      // Advance past 12.0s total silence -> Technical Extraction Win
      for (var i = 0; i < 160; i++) {
        game.update(0.05);
        if (game.isMatchOver) break;
      }
      expect(game.isMatchOver, isTrue);
      expect(game.phase, MatchPhase.victory);
    });
  });
}
