import 'package:hadal/features/descent/sim/descent_tuning.dart';

/// Ships (hulls) and their pressure classes.
///
/// v3 roster (docs/HADAL_V3_BALANCE_AND_DATA_CONTRACTS.md §2): 8 tiered
/// submersibles, each owning one signature active special. Ratings follow the
/// doc's per-tier ordering, compressed onto the tested v2 scale: the doc's
/// absolute speeds (68 → 96, a 41 % spread) would make mixed-tier races
/// unwinnable and defeat Reforge, which exists to keep early hulls viable.
///
/// A ship has four upgradeable stats. When all four are maxed in a class it
/// can be REFORGED into the next pressure class, which raises every base.
enum ShipId { rov7, shadowRay, viper, barracuda, mako, dart, manta, leviathan }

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

/// Each hull's signature active (the SPECIAL button). Pilots bring passive
/// perks instead (v3 design §1.2).
enum ShipSpecial {
  magWinch,
  acousticGhost,
  flakCurtain,
  sonarConcussion,
  shkvalSalvo,
  zeroDragWarp,
  empMaelstrom,
  vortexCharge,
}

extension ShipSpecialInfo on ShipSpecial {
  String get name => switch (this) {
    ShipSpecial.magWinch => 'MAG-WINCH SLINGSHOT',
    ShipSpecial.acousticGhost => 'ACOUSTIC GHOST',
    ShipSpecial.flakCurtain => 'FLAK CURTAIN',
    ShipSpecial.sonarConcussion => 'SONAR CONCUSSION',
    ShipSpecial.shkvalSalvo => 'SHKVAL SALVO',
    ShipSpecial.zeroDragWarp => 'ZERO-DRAG WARP',
    ShipSpecial.empMaelstrom => 'EMP MAELSTROM',
    ShipSpecial.vortexCharge => 'VORTEX CHARGE',
  };

  /// Seconds to recharge from empty (doc §2 cooldowns).
  double get cooldown => switch (this) {
    ShipSpecial.magWinch => 18,
    ShipSpecial.acousticGhost => 20,
    ShipSpecial.flakCurtain => 22,
    ShipSpecial.sonarConcussion => 21,
    ShipSpecial.shkvalSalvo => 22,
    ShipSpecial.zeroDragWarp => 24,
    ShipSpecial.empMaelstrom => 24,
    ShipSpecial.vortexCharge => 25,
  };

  /// Active duration in seconds.
  double get duration => switch (this) {
    ShipSpecial.magWinch => 1.8,
    ShipSpecial.acousticGhost => 3.5,
    ShipSpecial.flakCurtain => 5.0,
    ShipSpecial.sonarConcussion => 0.6,
    ShipSpecial.shkvalSalvo => 1.2,
    ShipSpecial.zeroDragWarp => 1.6,
    ShipSpecial.empMaelstrom => 0.8,
    ShipSpecial.vortexCharge => 3.5,
  };

  String get text => switch (this) {
    ShipSpecial.magWinch =>
      'Harpoon the rival ahead and reel yourself in, then surge past for 1.8 s.',
    ShipSpecial.acousticGhost =>
      'Cloak for 3.5 s: shots pass straight through you and nothing can lock on.',
    ShipSpecial.flakCurtain =>
      'A 5 s rear flak barrage that shreds incoming shots and stuns tailing rivals.',
    ShipSpecial.sonarConcussion =>
      'A forward shockwave cone that stuns every rival in front of you.',
    ShipSpecial.shkvalSalvo =>
      'Four staggered rocket-torpedoes that seek the rivals ahead.',
    ShipSpecial.zeroDragWarp =>
      'Wrap the hull in a cavitation bubble: 1.25x speed for 2 s, slipping through rivals.',
    ShipSpecial.empMaelstrom =>
      'A 360° plasma pulse that disables nearby rivals and strips their boost.',
    ShipSpecial.vortexCharge =>
      'A 3.5 s invincible bow ram: anything you hit is knocked aside.',
  };
}

class ShipSpec {
  const ShipSpec({
    required this.id,
    required this.tier,
    required this.modelId,
    required this.code,
    required this.name,
    required this.sprite,
    required this.blurb,
    required this.special,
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

  /// 1..8 (doc §2).
  final int tier;

  /// Canonical v3 asset id (`assets/models/ships_lod/<modelId>.*.glb`).
  final String modelId;

  /// Model code shown small above the name (e.g. `ROV-7`).
  final String code;

  /// Display name (e.g. `REEF STRIKER`).
  final String name;

  /// `ROV-7 REEF STRIKER`.
  String get fullName => '$code $name';

  /// Portrait of the v3 hull (HUD, results, reward cards), rendered from
  /// its show model by test/tmp portrait script (see docs).
  final String sprite;
  final String blurb;
  final ShipSpecial special;

  /// Base ratings 0..1.
  final double accel;
  final double speed;
  final double handling;
  final double strength;
  final double mass;

  /// Garage/accent tint (0 = default cyan).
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

  // Ratings keep the doc's §2 per-tier order (speed, accel, handling, hull)
  // on the v2 scale; each hull keeps one clear strength and one weakness.
  // Top speed spans the tested v2 range (0.45-0.88, ~3.7 % cruise): wider
  // made starter-hull boss duels unwinnable (career test, 0.6★ avg).
  static const rov7 = ShipSpec(
    id: ShipId.rov7,
    tier: 1,
    modelId: 'rov7_tidelance',
    code: 'ROV-7',
    name: 'REEF STRIKER',
    sprite: 'ship_rov7_tidelance.png',
    blurb: 'Twin screws, reinforced pressure hull and a bow winch for close combat.',
    special: ShipSpecial.magWinch,
    accel: 0.40,
    speed: 0.45,
    handling: 0.70,
    strength: 0.20,
    mass: 1.0,
  );
  static const shadowRay = ShipSpec(
    id: ShipId.shadowRay,
    tier: 2,
    modelId: 'uaf9_shadow_ray',
    code: 'UAF-9',
    name: 'SHADOW RAY',
    sprite: 'ship_uaf9_shadow_ray.png',
    blurb: 'Armored stealth submarine. Silent drive and an acoustic cloak for ambushes.',
    special: ShipSpecial.acousticGhost,
    accel: 0.46,
    speed: 0.50,
    handling: 0.76,
    strength: 0.24,
    mass: 1.05,
    unlock: ShipUnlockKind.lumen,
    price: 1500,
  );
  static const viper = ShipSpec(
    id: ShipId.viper,
    tier: 3,
    modelId: 'tier3_vx1_abyssal_viper',
    code: 'VX-1',
    name: 'ABYSSAL VIPER',
    sprite: 'ship_tier3_vx1_abyssal_viper.png',
    blurb: 'Gunship racer. Punishes anyone who sits on its tail.',
    special: ShipSpecial.flakCurtain,
    accel: 0.52,
    speed: 0.56,
    handling: 0.58,
    strength: 0.34,
    mass: 1.14,
    tintArgb: 0x66FF4D6A,
    unlock: ShipUnlockKind.boss,
    bossSeries: 4,
  );
  static const barracuda = ShipSpec(
    id: ShipId.barracuda,
    tier: 4,
    modelId: 'tier4_s12_barracuda',
    code: 'S-12',
    name: 'BARRACUDA',
    sprite: 'ship_tier4_s12_barracuda.png',
    blurb: 'Armoured sonar hunter. Wins every shove.',
    special: ShipSpecial.sonarConcussion,
    accel: 0.30,
    speed: 0.62,
    handling: 0.40,
    strength: 0.80,
    mass: 1.5,
  );
  static const mako = ShipSpec(
    id: ShipId.mako,
    tier: 5,
    modelId: 'tier5_kr5_crimson_mako',
    code: 'KR-5',
    name: 'CRIMSON MAKO',
    sprite: 'ship_tier5_kr5_crimson_mako.png',
    blurb: 'Tidewarden hunter-killer. Brutal launch, torpedo bays.',
    special: ShipSpecial.shkvalSalvo,
    accel: 0.74,
    speed: 0.68,
    handling: 0.58,
    strength: 0.46,
    mass: 1.2,
    tintArgb: 0x66FF3B30,
    unlock: ShipUnlockKind.boss,
    bossSeries: 1,
  );
  static const dart = ShipSpec(
    id: ShipId.dart,
    tier: 6,
    modelId: 'tier6_x13_cavitation_dart',
    code: 'X-13',
    name: 'CAVITATION DART',
    sprite: 'ship_tier6_x13_cavitation_dart.png',
    blurb: "An Echo's needle hull, salvaged. Unnervingly quick.",
    special: ShipSpecial.zeroDragWarp,
    accel: 0.86,
    speed: 0.80,
    handling: 0.60,
    strength: 0.34,
    mass: 1.05,
    tintArgb: 0x66B18CFF,
    unlock: ShipUnlockKind.boss,
    bossSeries: 2,
  );
  static const manta = ShipSpec(
    id: ShipId.manta,
    tier: 7,
    modelId: 'tier7_tr7_manta_sovereign',
    code: 'TR-7',
    name: 'MANTA SOVEREIGN',
    sprite: 'ship_tier7_tr7_manta_sovereign.png',
    blurb: 'Built from a Return. Glides like it owns the trench.',
    special: ShipSpecial.empMaelstrom,
    accel: 0.66,
    speed: 0.84,
    handling: 0.88,
    strength: 0.52,
    mass: 1.25,
    unlock: ShipUnlockKind.boss,
    bossSeries: 3,
  );
  static const leviathan = ShipSpec(
    id: ShipId.leviathan,
    tier: 8,
    modelId: 'tier8_ox1_trench_leviathan',
    code: 'Ω-X1',
    name: 'TRENCH LEVIATHAN',
    sprite: 'ship_tier8_ox1_trench_leviathan.png',
    blurb: "Commodore Soll's flagship. Unstoppable once it gets going.",
    special: ShipSpecial.vortexCharge,
    accel: 0.58,
    speed: 0.88,
    handling: 0.36,
    strength: 0.95,
    mass: 1.6,
    tintArgb: 0x66FFD166,
    unlock: ShipUnlockKind.boss,
    bossSeries: 5,
  );

  static const List<ShipSpec> all = [
    rov7,
    shadowRay,
    viper,
    barracuda,
    mako,
    dart,
    manta,
    leviathan,
  ];

  static ShipSpec of(ShipId id) => all.firstWhere((s) => s.id == id);

  /// v2 save names → v3 hulls (players keep ownership, class and levels).
  static const Map<String, ShipId> legacyNames = {
    'kestrel': ShipId.rov7,
    'specter': ShipId.shadowRay,
    'bastion': ShipId.barracuda,
    'mako': ShipId.mako,
    'wraith': ShipId.dart,
    'lanternfish': ShipId.manta,
  };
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
    required this.maxHull,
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

  /// Hull HP: the Strength stat (base + upgrades + class) is the armour.
  final double maxHull;

  /// 0..~1.1 rating of a stat (what the garage bars show).
  static double rating(ShipSpec ship, ShipStat s, int classIndex, int level) =>
      (ship.base(s) * 0.5 +
              classIndex * 0.15 +
              level / ShipClass.maxLevel * 0.12)
          .clamp(0.0, 1.1);

  factory ShipLoadout.of(
    ShipSpec ship, {
    int classIndex = 0,
    List<int> levels = const [0, 0, 0, 0],
  }) => ShipLoadout._rated(
    ship,
    classIndex,
    levels,
    (s) => rating(ship, s, classIndex, levels[s.index]),
  );

  /// Online equipment. Every ship has the same ratings in total, those of an
  /// ROV-7 without upgrades, but keeps its own strengths and weaknesses.
  ///
  /// The same total is not yet the same chance, because specials and stats
  /// are not worth the same everywhere. [trim] corrects the top speed by what
  /// tools/ship_balance.dart measured.
  factory ShipLoadout.fair(ShipSpec ship, {double? trim}) {
    double mean(ShipSpec s) =>
        (s.accel + s.speed + s.handling + s.strength) / 4;
    final own = mean(ship), all = mean(ShipSpec.rov7);
    return ShipLoadout._rated(
      ship,
      0,
      const [0, 0, 0, 0],
      (s) =>
          (all + ship.base(s) - own) * .5 +
          (s == ShipStat.topSpeed ? trim ?? fairTrim[ship.id]! : 0),
    );
  }

  static const fairTrim = {
    ShipId.rov7: -0.034,
    ShipId.shadowRay: 0.026,
    ShipId.viper: -0.037,
    ShipId.barracuda: 0.044,
    ShipId.mako: 0.023,
    ShipId.dart: -0.066,
    ShipId.manta: -0.008,
    ShipId.leviathan: 0.052,
  };

  factory ShipLoadout._rated(
    ShipSpec ship,
    int classIndex,
    List<int> levels,
    double Function(ShipStat) r,
  ) {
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
      maxHull: (HullTuning.base + HullTuning.span * str).roundToDouble(),
    );
  }

  /// A bot's ship at an event's class and the given skill tier.
  factory ShipLoadout.bot(ShipSpec ship, int classIndex, int tier) {
    final l = switch (tier) {
      1 => 0,
      2 => 2,
      _ => 4,
    };
    return ShipLoadout.of(ship, classIndex: classIndex, levels: [l, l, l, l]);
  }
}
