/// Launch Pod Hull archetypes (`HADAL Creative, Numerical Balance & Data Contracts.md` §2).
enum PodHullId {
  vesperaDart('pod_vespera_dart', 'Vespera Dart'),
  aegisBastion('pod_aegis_bastion', 'Aegis Bastion'),
  specterMk4('pod_specter_mk4', 'Specter Mk-IV');

  const PodHullId(this.id, this.displayName);

  final String id;
  final String displayName;
}

/// Immutable capability & stat profile for a Tether-Class Bathysphere hull.
///
/// Includes `canPhaseShift` hook for v4.0 ("The Core Singularity") quantum hulls.
class PodHullStats {
  const PodHullStats({
    required this.id,
    required this.lateralThrustMultiplier,
    required this.damageTakenMultiplier,
    required this.spotlightConeDegrees,
    this.grazeRadiusMultiplier = 1.0,
    this.pressureShearReduction = 0.0,
    this.sonarCooldownReductionSec = 0.0,
    this.canPhaseShift = false,
  });

  final PodHullId id;
  final double lateralThrustMultiplier;
  final double damageTakenMultiplier;
  final double spotlightConeDegrees;
  final double grazeRadiusMultiplier;
  final double pressureShearReduction;
  final double sonarCooldownReductionSec;

  /// v4.0 ("The Core Singularity") quantum phase-shift capability flag.
  final bool canPhaseShift;

  static const PodHullStats vesperaDart = PodHullStats(
    id: PodHullId.vesperaDart,
    lateralThrustMultiplier: 1.12,
    damageTakenMultiplier: 1.00,
    spotlightConeDegrees: 38.0,
    grazeRadiusMultiplier: 1.15,
  );

  static const PodHullStats aegisBastion = PodHullStats(
    id: PodHullId.aegisBastion,
    lateralThrustMultiplier: 0.90,
    damageTakenMultiplier: 0.80,
    spotlightConeDegrees: 34.0,
    pressureShearReduction: 0.30,
  );

  static const PodHullStats specterMk4 = PodHullStats(
    id: PodHullId.specterMk4,
    lateralThrustMultiplier: 1.05,
    damageTakenMultiplier: 0.95,
    spotlightConeDegrees: 48.0,
    sonarCooldownReductionSec: 1.0,
  );

  static PodHullStats fromId(PodHullId id) {
    switch (id) {
      case PodHullId.vesperaDart:
        return vesperaDart;
      case PodHullId.aegisBastion:
        return aegisBastion;
      case PodHullId.specterMk4:
        return specterMk4;
    }
  }
}
