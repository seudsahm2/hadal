import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Pilots (drivers). Each brings a signature SPECIAL that charges during the
/// race (HADAL v2 §10). Ship stats come from the ship, not the pilot.
enum PilotId { nami, ozias, varga, wick }

enum SpecialType { riptide, breakwater, resonance, afterglow }

extension SpecialInfo on SpecialType {
  String get name => switch (this) {
    SpecialType.riptide => 'RIPTIDE',
    SpecialType.breakwater => 'BREAKWATER',
    SpecialType.resonance => 'RESONANCE',
    SpecialType.afterglow => 'AFTERGLOW',
  };

  String get text => switch (this) {
    SpecialType.riptide => 'Rocket forward for 1.6 s. Nothing can stun you, and you slip straight through rivals.',
    SpecialType.breakwater => 'Raise a ram-shield for 4 s. You can\'t be stunned, and every bump knocks rivals senseless.',
    SpecialType.resonance => 'A sonar blast that destroys incoming shots, clears jellies and spores, and steals boost from nearby rivals.',
    SpecialType.afterglow => 'A blinding flare: every rival near you loses sight of the trench for 2 s. You gain a boost charge.',
  };
}

enum PilotUnlockKind { free, stars, pearls }

class PilotSpec {
  const PilotSpec({
    required this.id,
    required this.name,
    required this.colorArgb,
    required this.special,
    required this.homeShip,
    this.unlock = PilotUnlockKind.free,
    this.unlockValue = 0,
  });

  final PilotId id;
  final String name;
  final int colorArgb;
  final SpecialType special;

  /// The ship shown with this pilot when no ship context exists (portraits).
  final ShipId homeShip;
  final PilotUnlockKind unlock;
  final int unlockValue;

  String get sprite => ShipSpec.of(homeShip).sprite;

  static const PilotSpec nami = PilotSpec(
    id: PilotId.nami,
    name: 'NAMI KADE',
    colorArgb: 0xFF3EE6D0,
    special: SpecialType.riptide,
    homeShip: ShipId.kestrel,
  );

  static const PilotSpec ozias = PilotSpec(
    id: PilotId.ozias,
    name: 'OZIAS BRANDT',
    colorArgb: 0xFFFF9F43,
    special: SpecialType.breakwater,
    homeShip: ShipId.bastion,
  );

  static const PilotSpec varga = PilotSpec(
    id: PilotId.varga,
    name: 'DR. ILSE VARGA',
    colorArgb: 0xFFB18CFF,
    special: SpecialType.resonance,
    homeShip: ShipId.specter,
    unlock: PilotUnlockKind.stars,
    unlockValue: 20,
  );

  static const PilotSpec wick = PilotSpec(
    id: PilotId.wick,
    name: 'WICK',
    colorArgb: 0xFFFFD166,
    special: SpecialType.afterglow,
    homeShip: ShipId.lanternfish,
    unlock: PilotUnlockKind.pearls,
    unlockValue: 120,
  );

  static const List<PilotSpec> all = [nami, ozias, varga, wick];

  static PilotSpec of(PilotId id) => all.firstWhere((p) => p.id == id);
}
