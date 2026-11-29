import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/domain/duel_packet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Mockable transport abstraction for 15–20 Hz Supabase Realtime Broadcast + Presence.
abstract class DuelRealtimeTransport {
  Future<void> connect({
    required String matchId,
    required String localUserId,
    required void Function(DuelPacket packet) onPacket,
    required void Function() onOpponentLeft,
  });

  void sendPacket(DuelPacket packet);

  Future<void> disconnect();
}

/// Production Supabase Realtime Broadcast + Presence transport.
class SupabaseDuelRealtimeTransport implements DuelRealtimeTransport {
  RealtimeChannel? _channel;
  String _localUserId = '';

  @override
  Future<void> connect({
    required String matchId,
    required String localUserId,
    required void Function(DuelPacket packet) onPacket,
    required void Function() onOpponentLeft,
  }) async {
    _localUserId = localUserId;
    final client = HadalSupabaseClient.instance.clientOrNull;
    if (client == null) return;

    final channel = client.channel(
      'duel:$matchId',
      opts: const RealtimeChannelConfig(self: false),
    );

    channel
        .onBroadcast(
          event: 'state',
          callback: (payload) {
            final packet = DuelPacket.fromJson(payload);
            if (packet.senderId != _localUserId) {
              onPacket(packet);
            }
          },
        )
        .onPresenceLeave((payload) {
          onOpponentLeft();
        })
        .subscribe((status, _) async {
          if (status == RealtimeSubscribeStatus.subscribed) {
            await channel.track(<String, dynamic>{'uid': _localUserId});
          }
        });

    _channel = channel;
  }

  @override
  void sendPacket(DuelPacket packet) {
    _channel?.sendBroadcastMessage(
      event: 'state',
      payload: packet.toJson(),
    );
  }

  @override
  Future<void> disconnect() async {
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      await ch.unsubscribe();
    }
  }
}

/// In-memory/mock transport for headless Phase 14 unit tests.
class MockDuelRealtimeTransport implements DuelRealtimeTransport {
  void Function(DuelPacket packet)? _onPacket;
  void Function()? _onOpponentLeft;
  final List<DuelPacket> sentPackets = <DuelPacket>[];
  bool connected = false;

  @override
  Future<void> connect({
    required String matchId,
    required String localUserId,
    required void Function(DuelPacket packet) onPacket,
    required void Function() onOpponentLeft,
  }) async {
    _onPacket = onPacket;
    _onOpponentLeft = onOpponentLeft;
    connected = true;
  }

  @override
  void sendPacket(DuelPacket packet) {
    sentPackets.add(packet);
  }

  void simulateIncomingPacket(DuelPacket packet) {
    _onPacket?.call(packet);
  }

  void simulateOpponentLeave() {
    _onOpponentLeft?.call();
  }

  @override
  Future<void> disconnect() async {
    connected = false;
  }
}

/// Coordinates 16.7 Hz (60ms) packet broadcast, dead-reckoning, and disconnect timers.
///
/// Obeys `HADAL Engineering Rules` §1: zero allocations inside `tick()`.
class RealtimeDuelSession {
  RealtimeDuelSession({
    required this.matchId,
    required this.localUserId,
    DuelRealtimeTransport? transport,
  }) : _transport = transport ?? SupabaseDuelRealtimeTransport();

  final String matchId;
  final String localUserId;
  final DuelRealtimeTransport _transport;

  static const double _broadcastIntervalSec =
      GameConstants.networkBroadcastIntervalMs / 1000.0;

  DuelPacket? _latestRemotePacket;
  double _broadcastAccumulator = 0.0;
  double _timeSinceLastRemotePacket = 0.0;
  bool _opponentLeftPresence = false;
  int _seq = 0;

  String? _pendingOutboundSabotage;
  bool _pendingOutboundSonar = false;

  String? _pendingInboundSabotage;
  double? _pendingInboundSabotageX;
  bool _pendingInboundSonar = false;

  DuelPacket? get latestRemotePacket => _latestRemotePacket;
  double get timeSinceLastRemotePacket => _timeSinceLastRemotePacket;

  /// `> 4.0s` silence triggers `"SIGNAL INTERFERENCE..."` on top viewport.
  bool get isSignalInterference =>
      _opponentLeftPresence ||
      _timeSinceLastRemotePacket >=
          GameConstants.signalInterferenceThresholdSeconds;

  /// `>= 12.0s` disconnect awards **Technical Extraction Win**.
  bool get isTechnicalWinTriggered =>
      _timeSinceLastRemotePacket >=
      GameConstants.technicalExtractionWinSeconds;

  Future<void> start() async {
    await _transport.connect(
      matchId: matchId,
      localUserId: localUserId,
      onPacket: _handleIncomingPacket,
      onOpponentLeft: () {
        _opponentLeftPresence = true;
      },
    );
  }

  Future<void> dispose() => _transport.disconnect();

  void queueOutboundSabotage(String moduleWireId) {
    _pendingOutboundSabotage = moduleWireId;
  }

  void queueOutboundSonar() {
    _pendingOutboundSonar = true;
  }

  String? consumeInboundSabotage() {
    final s = _pendingInboundSabotage;
    _pendingInboundSabotage = null;
    return s;
  }

  double? consumeInboundSabotageX() {
    final x = _pendingInboundSabotageX;
    _pendingInboundSabotageX = null;
    return x;
  }

  bool consumeInboundSonar() {
    final s = _pendingInboundSonar;
    _pendingInboundSonar = false;
    return s;
  }

  void _handleIncomingPacket(DuelPacket packet) {
    _latestRemotePacket = packet;
    _timeSinceLastRemotePacket = 0.0;
    _opponentLeftPresence = false;

    if (packet.activeSabotageEvent != null) {
      _pendingInboundSabotage = packet.activeSabotageEvent;
      _pendingInboundSabotageX = packet.sabotageTargetX;
    }
    if (packet.sonarPingActive) {
      _pendingInboundSonar = true;
    }
  }

  /// Advances broadcast & disconnect timers; returns `true` if a packet was sent.
  bool tick({
    required double dt,
    required double localX,
    required double localVx,
    required double localY,
    required double localVy,
    required double localHullPsi,
    required int localCapacitorBars,
    required bool isDiving,
  }) {
    _timeSinceLastRemotePacket += dt;
    _broadcastAccumulator += dt;

    if (_broadcastAccumulator < _broadcastIntervalSec) {
      return false;
    }
    _broadcastAccumulator -= _broadcastIntervalSec;
    _seq++;

    final sab = _pendingOutboundSabotage;
    final sonar = _pendingOutboundSonar;
    _pendingOutboundSabotage = null;
    _pendingOutboundSonar = false;

    _transport.sendPacket(
      DuelPacket(
        senderId: localUserId,
        x: localX,
        vx: localVx,
        y: localY,
        vy: localVy,
        hullPsi: localHullPsi,
        capacitorBars: localCapacitorBars,
        isDiving: isDiving,
        sonarPingActive: sonar,
        activeSabotageEvent: sab,
        seq: _seq,
      ),
    );
    return true;
  }
}
