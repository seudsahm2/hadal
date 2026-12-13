import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Phase V3-2: the 8-tier v3 roster, and v2 saves migrating onto it with
/// ownership, class and upgrade levels intact.
void main() {
  test('8 tiers, one special each, ordered by tier', () {
    expect(ShipSpec.all.map((s) => s.tier), [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(ShipSpec.all.map((s) => s.special).toSet(), ShipSpecial.values.toSet());
    expect(ShipSpec.all.map((s) => s.modelId).toSet(), hasLength(8));
  });

  test('every hull keeps a trade-off (no ship is best at everything)', () {
    for (final s in ShipSpec.all) {
      final stats = [s.accel, s.speed, s.handling, s.strength];
      final best = ShipSpec.all.where((o) => o != s).every((o) {
        final os = [o.accel, o.speed, o.handling, o.strength];
        return List.generate(4, (i) => stats[i] >= os[i]).every((b) => b);
      });
      expect(best, isFalse, reason: '${s.name} dominates every other hull');
    }
  });

  test('the strongest hull is earned, never bought with premium currency', () {
    expect(ShipSpec.leviathan.unlock, ShipUnlockKind.boss);
    expect(ShipSpec.all.where((s) => s.unlock == ShipUnlockKind.pearls), isEmpty);
  });

  test('v2 save migrates onto v3 hulls with progress intact', () {
    final p = DescentProgress.fromMap({
      'ship': 'wraith',
      'ownedShips': ['kestrel', 'bastion', 'wraith', 'lanternfish'],
      'shipClass': {'wraith': 2, 'kestrel': 1},
      'shipLevels': {
        'wraith': [5, 4, 3, 2],
        'lanternfish': [1, 1, 1, 1],
      },
    });
    expect(p.ship, ShipId.dart);
    expect(p.ownedShips, {ShipId.rov7, ShipId.barracuda, ShipId.dart, ShipId.manta});
    expect(p.classOf(ShipId.dart), 2);
    expect(p.classOf(ShipId.rov7), 1);
    expect(p.levelsOf(ShipId.dart), [5, 4, 3, 2]);
    expect(p.levelsOf(ShipId.manta), [1, 1, 1, 1]);
  });

  test('v3 saves round-trip', () {
    final p = DescentProgress.fromMap({
      'ship': 'leviathan',
      'ownedShips': ['rov7', 'leviathan'],
    });
    final again = DescentProgress.fromMap(p.toMap());
    expect(again.ship, ShipId.leviathan);
    expect(again.ownedShips, {ShipId.rov7, ShipId.leviathan});
  });
}
