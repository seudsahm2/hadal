/// 15–20 Hz Realtime Broadcast state packet (`Phase 14`).
class DuelPacket {
  const DuelPacket({
    required this.senderId,
    required this.x,
    required this.vx,
    required this.y,
    required this.vy,
    required this.hullPsi,
    required this.capacitorBars,
    required this.isDiving,
    required this.sonarPingActive,
    this.activeSabotageEvent,
    this.sabotageTargetX,
    this.seq = 0,
  });

  final String senderId;
  final double x;
  final double vx;
  final double y;
  final double vy;
  final double hullPsi;
  final int capacitorBars;
  final bool isDiving;
  final bool sonarPingActive;
  final String? activeSabotageEvent;
  final double? sabotageTargetX;
  final int seq;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sid': senderId,
        'x': x,
        'vx': vx,
        'y': y,
        'vy': vy,
        'psi': hullPsi,
        'bars': capacitorBars,
        'dive': isDiving,
        'sonar': sonarPingActive,
        if (activeSabotageEvent != null) 'sab': activeSabotageEvent,
        if (sabotageTargetX != null) 'sabX': sabotageTargetX,
        'seq': seq,
      };

  factory DuelPacket.fromJson(Map<String, dynamic> json) {
    return DuelPacket(
      senderId: json['sid']?.toString() ?? '',
      x: (json['x'] as num?)?.toDouble() ?? 195.0,
      vx: (json['vx'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      vy: (json['vy'] as num?)?.toDouble() ?? 260.0,
      hullPsi: (json['psi'] as num?)?.toDouble() ?? 100.0,
      capacitorBars: (json['bars'] as num?)?.toInt() ?? 0,
      isDiving: json['dive'] as bool? ?? false,
      sonarPingActive: json['sonar'] as bool? ?? false,
      activeSabotageEvent: json['sab']?.toString(),
      sabotageTargetX: (json['sabX'] as num?)?.toDouble(),
      seq: (json['seq'] as num?)?.toInt() ?? 0,
    );
  }
}
