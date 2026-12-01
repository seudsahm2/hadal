/// Ships (hulls) and their pressure classes (HADAL v2 §10 Career & Garage).
///
/// A ship has four upgradeable stats. When all four are maxed in a class it can
/// be REFORGED into the next pressure class (3,000 m → 6,000 m → 9,000 m →
/// 11,000 m "Hadal"), which raises every stat's base.
enum ShipId { kestrel, bastion, specter, mako, wraith, lanternfish }

enum ShipStat { acceleration, topSpeed, handling, strength }

extension ShipStatInfo on ShipStat {
  String get label => switch (this) {
    ShipStat.acceleration => 'ACCELERATION',
    ShipStat.topSpeed => 'TOP SPEED',
    ShipStat.handling => 'HANDLING',
    ShipStat.strength => 'STRENGTH',
  };
}

enum ShipUnlockKind { free, lumen, pearls, boss }

class ShipSpec {
  const ShipSpec({
    required this.id,
    required this.name,
    required this.sprite,
    required this.blurb,
    required this.accel,
    required this.speed,
    required this.handling,
    required this.strength,
    required this.mass,
    this.tintArgb = 0,
    this.unlock = ShipUnlockKind.free,
    this.price = 0,
    this.bossSeries = 0,
  });

  final ShipId id;
  final String name;
  final String sprite;
  final String blurb;

  /// Base ratings 0..1.
  final double accel;
  final double speed;
  final double handling;
  final double strength;
  final double mass;

  /// Hull paint tint (0 = none).
  final int tintArgb;
  final ShipUnlockKind unlock;
  final int price;
  final int bossSeries;

  double base(ShipStat s) => switch (s) {
    ShipStat.acceleration => accel,
    ShipStat.topSpeed => speed,
    ShipStat.handling => handling,
    ShipStat.strength => strength,
  };

  static const kestrel = ShipSpec(
    id: ShipId.kestrel,
    name: 'KESTREL',
    sprite: 'pod_vespera_dart.png',
    blurb: 'Light scout hull. Turns on a coin.',
    accel: 0.55,
    speed: 0.45,
    handling: 0.85,
    strength: 0.30,
    mass: 1.0,
  );

  static const bastion = ShipSpec(
    id: ShipId.bastion,
    name: 'BASTION',
    sprite: 'pod_aegis_bastion.png',
    blurb: 'Armoured cable-crew tug. Wins every shove.',
    accel: 0.35,
    speed: 0.55,
    handling: 0.35,
    strength: 0.90,
    mass: 1.6,
  );

  static const specter = ShipSpec(
    id: ShipId.specter,
    name: 'SPECTER',
    sprite: 'pod_specter_mk4.png',
    blurb: 'Sensor racer. Fast, balanced, precise.',
    accel: 0.50,
    speed: 0.72,
    handling: 0.55,
    strength: 0.50,
    mass: 1.1,
    unlock: ShipUnlockKind.lumen,
    price: 1500,
  );

  static const mako = ShipSpec(
    id: ShipId.mako,
    name: 'MAKO',
    sprite: 'pod_aegis_bastion.png',
    blurb: 'Tidewarden hunter-killer. Brutal launch.',
    accel: 0.75,
    speed: 0.62,
    handling: 0.45,
    strength: 0.75,
    mass: 1.4,
    tintArgb: 0x66FF3B30,
    unlock: ShipUnlockKind.boss,
    bossSeries: 1,
  );

  static const wraith = ShipSpec(
    id: ShipId.wraith,
    name: 'WRAITH',
    sprite: 'pod_specter_mk4.png',
    blurb: 'An Echo\'s hull, salvaged. Unnervingly quick.',
    accel: 0.70,
    speed: 0.85,
    handling: 0.62,
    strength: 0.40,
    mass: 1.0,
    tintArgb: 0x66B18CFF,
    unlock: ShipUnlockKind.boss,
    bossSeries: 2,
  );

  static const lanternfish = ShipSpec(
    id: ShipId.lanternfish,
    name: 'LANTERNFISH',
    sprite: 'pod_vespera_dart.png',
    blurb: 'Built from a Return. Glows in the dark.',
    accel: 0.82,
    speed: 0.88,
    handling: 0.82,
    strength: 0.55,
    mass: 1.05,
    tintArgb: 0x66FFD166,
    unlock: ShipUnlockKind.boss,
    bossSeries: 3,
  );

  static const List<ShipSpec> all = [kestrel, bastion, specter, mako, wraith, lanternfish];

  static ShipSpec of(ShipId id) => all.firstWhere((s) => s.id == id);
}

/// Pressure classes.
abstract final class ShipClass {
  static const int maxLevel = 5;
  static const int maxClass = 3;
  static const List<String> names = ['3,000 M', '6,000 M', '9,000 M', 'HADAL'];
  static const List<int> depths = [3000, 6000, 9000, 11000];

  static int upgradeCost(int classIndex, int level) =>
      ((140 + 110 * level) * (1 + classIndex * 1.3)).round();

  static int reforgeCost(int classIndex) => 1200 * (classIndex + 1);
}

/// Resolved racing numbers for one ship at a class + upgrade levels.
class ShipLoadout {
  const ShipLoadout._({
    required this.ship,
    required this.classIndex,
    required this.levels,
    required this.cruiseMul,
    required this.accelMul,
    required this.lateralMul,
    required this.stunMul,
    required this.scrapeFactor,
    required this.mass,
  });

  final ShipSpec ship;
  final int classIndex;
  final List<int> levels;
  final double cruiseMul;
  final double accelMul;
  final double lateralMul;
  final double stunMul;
  final double scrapeFactor;
  final double mass;

  /// 0..~1.1 rating of a stat (what the garage bars show).
  static double rating(ShipSpec ship, ShipStat s, int classIndex, int level) =>
      (ship.base(s) * 0.5 + classIndex * 0.15 + level / ShipClass.maxLevel * 0.12).clamp(0.0, 1.1);

  factory ShipLoadout.of(ShipSpec ship, {int classIndex = 0, List<int> levels = const [0, 0, 0, 0]}) {
    double r(ShipStat s) => rating(ship, s, classIndex, levels[s.index]);
    final str = r(ShipStat.strength);
    return ShipLoadout._(
      ship: ship,
      classIndex: classIndex,
      levels: List.unmodifiable(levels),
      cruiseMul: 0.90 + 0.17 * r(ShipStat.topSpeed),
      accelMul: 0.75 + 0.55 * r(ShipStat.acceleration),
      lateralMul: 0.88 + 0.30 * r(ShipStat.handling),
      stunMul: 1.2 - 0.5 * str,
      scrapeFactor: 0.58 + 0.14 * str,
      mass: ship.mass,
    );
  }

  /// A bot's ship at an event's class and the given skill tier.
  factory ShipLoadout.bot(ShipSpec ship, int classIndex, int tier) {
    final l = switch (tier) {
      1 => 1,
      2 => 3,
      _ => 5,
    };
    return ShipLoadout.of(ship, classIndex: classIndex, levels: [l, l, l, l]);
  }
}
