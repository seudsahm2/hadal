import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Pilots (drivers). Each brings a passive PERK (v3 design §1.2); the active
/// SPECIAL belongs to the ship (ShipSpecial). Ship stats come from the ship.
enum PilotId { nami, ozias, varga, wick }

enum PilotPerk { undertow, breakwater, resonance, afterglow }

extension PilotPerkInfo on PilotPerk {
  String get name => switch (this) {
    PilotPerk.undertow => 'UNDERTOW',
    PilotPerk.breakwater => 'BREAKWATER',
    PilotPerk.resonance => 'RESONANCE',
    PilotPerk.afterglow => 'AFTERGLOW',
  };

  String get text => switch (this) {
    PilotPerk.undertow => "Drafting in a rival's wake charges boost 25% faster.",
    PilotPerk.breakwater =>
      '+20% ram mass, and wall scrapes cost 30% less speed.',
    PilotPerk.resonance =>
      'Shrugs off disruption: spores and ink blind you 40% shorter.',
    PilotPerk.afterglow => 'Every boost and boost-ring surge lasts 20% longer.',
  };
}

/// Perk tuning (sim reads these; tests pin them).
abstract final class PerkTuning {
  static const double undertowDraft = 1.25;
  static const double breakwaterMass = 1.2;
  static const double breakwaterScrape = 0.7;
  static const double resonanceBlind = 0.6;
  static const double afterglowBoost = 1.2;
}

enum PilotUnlockKind { free, stars, pearls }

class PilotSpec {
  const PilotSpec({
    required this.id,
    required this.name,
    required this.colorArgb,
    required this.perk,
    required this.homeShip,
    this.unlock = PilotUnlockKind.free,
    this.unlockValue = 0,
  });

  final PilotId id;
  final String name;
  final int colorArgb;
  final PilotPerk perk;

  /// The ship shown with this pilot when no ship context exists (portraits).
  final ShipId homeShip;
  final PilotUnlockKind unlock;
  final int unlockValue;

  String get sprite => ShipSpec.of(homeShip).sprite;

  static const PilotSpec nami = PilotSpec(
    id: PilotId.nami,
    name: 'NAMI KADE',
    colorArgb: 0xFF3EE6D0,
    perk: PilotPerk.undertow,
    homeShip: ShipId.rov7,
  );

  static const PilotSpec ozias = PilotSpec(
    id: PilotId.ozias,
    name: 'OZIAS BRANDT',
    colorArgb: 0xFFFF9F43,
    perk: PilotPerk.breakwater,
    homeShip: ShipId.barracuda,
  );

  static const PilotSpec varga = PilotSpec(
    id: PilotId.varga,
    name: 'DR. ILSE VARGA',
    colorArgb: 0xFFB18CFF,
    perk: PilotPerk.resonance,
    homeShip: ShipId.shadowRay,
    unlock: PilotUnlockKind.stars,
    unlockValue: 20,
  );

  static const PilotSpec wick = PilotSpec(
    id: PilotId.wick,
    name: 'WICK',
    colorArgb: 0xFFFFD166,
    perk: PilotPerk.afterglow,
    homeShip: ShipId.manta,
    unlock: PilotUnlockKind.pearls,
    unlockValue: 120,
  );

  static const List<PilotSpec> all = [nami, ozias, varga, wick];

  static PilotSpec of(PilotId id) => all.firstWhere((p) => p.id == id);
}
