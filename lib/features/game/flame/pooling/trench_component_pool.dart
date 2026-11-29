import 'package:hadal/features/game/flame/components/aether_ore_node.dart';
import 'package:hadal/features/game/flame/components/basalt_spire.dart';
import 'package:hadal/features/game/flame/components/jelly_swarm.dart';
import 'package:hadal/features/game/flame/components/thermal_vent.dart';

/// Fixed-capacity object pool for all repeating trench hazards & ore nodes
/// (`HADAL Engineering Rules` §1.2).
class TrenchComponentPool {
  TrenchComponentPool({
    int initialCapacity = 24,
    int initialOreCapacity = 16,
    int initialVentCapacity = 10,
    int initialJellyCapacity = 10,
  })  : _pool = List<BasaltSpire>.generate(
          initialCapacity,
          (_) => BasaltSpire(),
        ),
        _orePool = List<AetherOreNode>.generate(
          initialOreCapacity,
          (_) => AetherOreNode(),
        ),
        _ventPool = List<ThermalVent>.generate(
          initialVentCapacity,
          (_) => ThermalVent(),
        ),
        _jellyPool = List<JellySwarm>.generate(
          initialJellyCapacity,
          (_) => JellySwarm(),
        );

  final List<BasaltSpire> _pool;
  final List<AetherOreNode> _orePool;
  final List<ThermalVent> _ventPool;
  final List<JellySwarm> _jellyPool;

  final List<BasaltSpire> activeSpires = <BasaltSpire>[];
  final List<AetherOreNode> activeOres = <AetherOreNode>[];
  final List<ThermalVent> activeVents = <ThermalVent>[];
  final List<JellySwarm> activeJellies = <JellySwarm>[];

  int get totalCapacity => _pool.length;
  int get activeCount => activeSpires.length;
  int get availableCount => _pool.length - activeSpires.length;

  BasaltSpire acquire() {
    for (var i = 0; i < _pool.length; i++) {
      final spire = _pool[i];
      if (!spire.inUse) {
        spire.inUse = true;
        activeSpires.add(spire);
        return spire;
      }
    }
    final extra = BasaltSpire()..inUse = true;
    _pool.add(extra);
    activeSpires.add(extra);
    return extra;
  }

  AetherOreNode acquireOre() {
    for (var i = 0; i < _orePool.length; i++) {
      final ore = _orePool[i];
      if (!ore.inUse) {
        ore.inUse = true;
        activeOres.add(ore);
        return ore;
      }
    }
    final extra = AetherOreNode()..inUse = true;
    _orePool.add(extra);
    activeOres.add(extra);
    return extra;
  }

  ThermalVent acquireVent() {
    for (var i = 0; i < _ventPool.length; i++) {
      final vent = _ventPool[i];
      if (!vent.inUse) {
        vent.inUse = true;
        activeVents.add(vent);
        return vent;
      }
    }
    final extra = ThermalVent()..inUse = true;
    _ventPool.add(extra);
    activeVents.add(extra);
    return extra;
  }

  JellySwarm acquireJelly() {
    for (var i = 0; i < _jellyPool.length; i++) {
      final jelly = _jellyPool[i];
      if (!jelly.inUse) {
        jelly.inUse = true;
        activeJellies.add(jelly);
        return jelly;
      }
    }
    final extra = JellySwarm()..inUse = true;
    _jellyPool.add(extra);
    activeJellies.add(extra);
    return extra;
  }

  /// Recycles all active components whose bottom edge is above [recycleAboveY].
  void recycleAbove(double recycleAboveY) {
    for (var i = activeSpires.length - 1; i >= 0; i--) {
      final spire = activeSpires[i];
      if (spire.position.y + spire.size.y < recycleAboveY) {
        spire.inUse = false;
        spire.removeFromParent();
        activeSpires.removeAt(i);
      }
    }
    for (var i = activeOres.length - 1; i >= 0; i--) {
      final ore = activeOres[i];
      if (ore.position.y + 40.0 < recycleAboveY) {
        ore.inUse = false;
        ore.removeFromParent();
        activeOres.removeAt(i);
      }
    }
    for (var i = activeVents.length - 1; i >= 0; i--) {
      final vent = activeVents[i];
      if (vent.position.y + vent.size.y < recycleAboveY) {
        vent.inUse = false;
        vent.removeFromParent();
        activeVents.removeAt(i);
      }
    }
    for (var i = activeJellies.length - 1; i >= 0; i--) {
      final jelly = activeJellies[i];
      if (jelly.position.y + 30.0 < recycleAboveY) {
        jelly.inUse = false;
        jelly.removeFromParent();
        activeJellies.removeAt(i);
      }
    }
  }
}
