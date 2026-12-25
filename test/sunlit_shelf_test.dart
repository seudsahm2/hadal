import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/sim/ocean_course.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';
import 'package:hadal/features/descent/sim/trench_track.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

void main() {
  RaceSim race([OceanId id = OceanId.sunlitShelf]) => RaceSim(
    seed: 11,
    ocean: id,
    setups: const [
      RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
    ],
  );
  test(
    'Sunlit tightens progressively with two passable lines and a third high route',
    () {
      final t = race().track;
      expect(t.lapLength, 41200);
      expect(t.rightAt(34500) - t.leftAt(34500), closeTo(346, 0.1));
      expect(t.lineXAt(4100) - t.lineXAt(6800), greaterThan(260));
      expect(t.solidAt(TrenchTrack.center, TrenchTrack.forkY, 120), isTrue);
      expect(t.solidAt(TrenchTrack.center, TrenchTrack.forkY, 250), isFalse);
      for (double s = 0; s < t.lapLength; s += 10) {
        final w = t.rightAt(s) - t.leftAt(s);
        final mid = t.leftAt(s) + w / 2;
        expect(w, greaterThanOrEqualTo(346));
        expect(t.ceilAt(s) - t.floorAt(s), greaterThanOrEqualTo(188));
        expect((t.fairwayXAt(s + 10) - t.fairwayXAt(s)).abs(), lessThan(3.2));
        expect(
          (t.lineXAt(s + 10) - t.lineXAt(s)).abs(),
          lessThan(6.2),
          reason: 'line at $s',
        );
        final pass = t.passageAt(s);
        expect(t.solidAt(t.leftAt(s) - 1, s, 105), isTrue);
        expect(t.solidAt(t.rightAt(s) + 1, s, 105), isTrue);
        for (final side in [-1.0, 1.0]) {
          for (final wing in [-31.0, 31.0]) {
            for (final f in [.15, .55, .86]) {
              final x = pass == null
                  ? mid + side * w * .235 + wing
                  : pass.x + side * (pass.split ? pass.half + 59 : 41) + wing;
              final roof = (pass?.roof(x) ?? double.infinity).clamp(
                0.0,
                t.ceilAt(s),
              );
              final bottom = (pass?.sill(x) ?? 0.0).clamp(t.floorAt(s), roof);
              expect(roof - bottom, greaterThan(105));
              expect(
                t.solidAt(x, s, bottom + (roof - bottom) * f),
                isFalse,
                reason: 'pass at $s',
              );
            }
          }
        }
      }
      for (final c in t.crystals) {
        if (t.passageAt(c.y, 195) != null) {
          expect(
            t.solidAt(c.tipX, c.y, c.h),
            isFalse,
            reason: 'lumen at ${c.y}',
          );
        }
      }
      for (final c in t.caches) {
        expect(t.solidAt(c.x, c.y, c.h), isFalse, reason: 'pickup at ${c.y}');
      }
      expect(race(OceanId.frostShelf).predators, isEmpty);
    },
  );
  test(
    'Three laps use a shared line, fresh hazards and individual reward masks',
    () {
      final sim = RaceSim(
        seed: 11,
        laps: 3,
        setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.wick, callsign: 'RIVAL'),
        ],
      );
      final t = sim.track, r = sim.human!;
      expect(sim.predators.length, 3);
      expect(t.gateLabel(t.startY), 'START');
      expect(t.gateLabel(t.startY + t.lapLength), 'LAP 2 / 3');
      expect(t.gateLabel(t.startY + 2 * t.lapLength), 'FINAL LAP');
      expect(t.gateLabel(t.finishY), 'FINISH');
      while (sim.phase == RacePhase.countdown) {
        sim.step();
      }
      for (var lap = 1; lap <= 3; lap++) {
        t.rings.first.passedMask = 3;
        t.crystals.first.grazedMask = 3;
        r
          ..y = t.startY + t.lapLength * lap - 4
          ..vy = 760;
        expect(t.lapAt(r.y), lap);
        sim.step();
        expect(r.finished, lap == 3);
        expect(r.lapSplits, hasLength(lap));
        if (lap < 3) {
          expect(t.lapAt(r.y), lap + 1);
          expect(t.rings.first.passedMask, 2);
          expect(t.crystals.first.grazedMask, 2);
          expect(sim.phase, RacePhase.racing);
        }
      }
    },
  );
  test('Five bridges and a slalom have solid edges on each lap', () {
    final t = race().track;
    expect(t.passages.length, 16);
    expect(t.passages.where((p) => p.kind == PassageKind.arcade), hasLength(2));
    expect(t.passages.map((p) => p.kind).toSet(), PassageKind.values.toSet());
    expect(t.passages.take(5).every((p) => p.kind == PassageKind.arch), isTrue);
    for (final p in t.passages) {
      for (final lap in [0, 1, 2]) {
        final y = p.y + t.lapLength * lap;
        expect(t.solidAt(p.x, y, t.lineHAt(y)), p.split);
        if (p.sill(p.x) > 0) expect(t.solidAt(p.x, y, p.sill(p.x) - 1), isTrue);
        expect(t.solidAt(p.x + p.half + 4, y, 106), !p.split);
        if (p.roof(p.x).isFinite) {
          expect(t.solidAt(p.x, y, p.roof(p.x) + 8), isTrue);
        }
        expect(t.solidAt(t.lineXAt(y), y, t.lineHAt(y)), isFalse);
      }
    }
  });

  test(
    'Altitude gates reject a low nose or a high canopy and recover once',
    () {
      for (final kind in [
        PassageKind.lift,
        PassageKind.crane,
        PassageKind.iris,
        PassageKind.wreck,
        PassageKind.jaws,
      ]) {
        for (final correct in [true, false]) {
          final sim = race();
          while (sim.phase == RacePhase.countdown) {
            sim.step();
          }
          final p = sim.track.passages.firstWhere((e) => e.kind == kind);
          final r = sim.human!;
          r
            ..x = p.x
            ..y = p.y - p.depth - 29
            ..vy = 920
            ..h = correct
                ? sim.track.lineHAt(p.y)
                : kind == PassageKind.lift
                ? 65
                : p.roof(p.x) + 45;
          for (var i = 0; i < 22; i++) {
            sim.step();
            if ((r.y - p.y).abs() < p.depth) {
              expect(p.solid(r.x, r.h), isFalse);
            }
          }
          expect(r.y, greaterThan(p.y + p.depth));
          expect(r.missedPasses, correct ? 0 : 1, reason: '$kind at ${r.h}');
        }
      }
    },
  );

  test('Deliberate steering beats coasting for all eight hulls', () {
    int coast = 0, flown = 0;
    for (final hull in ShipSpec.all) {
      for (final active in [false, true]) {
        final sim = RaceSim(
          seed: 11,
          setups: [
            RacerSetup(
              pilot: PilotSpec.nami,
              callsign: 'TEST',
              isHuman: true,
              loadout: ShipLoadout.of(hull),
            ),
          ],
        );
        final r = sim.human!;
        for (var tick = 0; tick < 60 * 90 && !r.finished; tick++) {
          if (active && sim.phase == RacePhase.racing) {
            // Steer and pitch using the normal human inputs. No teleport,
            // immunity, boost or direct velocity changes.
            final ahead = r.y + 190;
            var x = sim.track.lineXAt(ahead);
            for (final p in sim.track.passages) {
              if (p.y < r.y - p.depth - 35) continue;
              if (p.y > r.y + 910) break;
              x = p.split ? p.x - p.half - 70 : p.x;
              break;
            }
            r.steer = ((x - r.x) * .014 - r.vx * .0037).clamp(-1.0, 1.0);
            r.climb = ((sim.track.lineHAt(ahead) - r.h) * .01 - r.vh * .003)
                .clamp(-1.0, 1.0);
          }
          sim.step();
        }
        expect(r.finished, isTrue);
        if (active) {
          flown += r.missedPasses;
        } else {
          coast += r.missedPasses;
        }
      }
    }
    // ignore: avoid_print
    print(
      'Across eight hulls, missed passages when steering $flown, coasting $coast',
    );
    expect(coast, greaterThanOrEqualTo(24));
    expect(flown, lessThan(coast * .5));
  });

  test('Flight moves displace a hull, respect cooldown and preserve items', () {
    for (final move in FlightMove.values) {
      final sim = race();
      while (sim.phase == RacePhase.countdown) {
        sim.step();
      }
      final r = sim.human!;
      r
        ..y = 1300
        ..vy = 945
        ..h = 147
        ..boostMeter = 1
        ..special = 1
        ..item = PowerUp.forceAegis
        ..requestedMove = move;
      final x = r.x;
      sim.step();
      expect(r.move, move);
      r.requestedMove = FlightMove.dive;
      for (var i = 0; i < 20; i++) {
        sim.step();
      }
      expect(r.stunts, 1);
      expect(r.special, 1);
      expect(r.item, PowerUp.forceAegis);
      expect(r.boostMeter, greaterThanOrEqualTo(1));
      switch (move) {
        case FlightMove.port:
          expect(r.x, lessThan(x - 95));
        case FlightMove.starboard:
          expect(r.x, greaterThan(x + 95));
        case FlightMove.rise:
          expect(r.h, greaterThan(218));
        case FlightMove.dive:
          expect(r.h, lessThan(77));
        case FlightMove.brake:
          expect(r.vy, lessThan(810));
      }
    }
  });
  test('Sunlit offers are distinct, stable and match all eight grants', () {
    final sim = race();
    final caches = sim.track.caches;
    expect(caches.map((c) => c.power), race().track.caches.map((c) => c.power));
    expect(
      race(OceanId.frostShelf).track.caches.every((c) => c.power == null),
      isTrue,
    );
    for (var seed = 1; seed <= 24; seed++) {
      final offers = RaceSim(
        seed: seed,
        setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
        ],
      ).track.caches;
      expect(offers.map((c) => c.power).toSet(), PowerUp.values.toSet());
      for (var i = 1; i < offers.length; i++) {
        for (var j = i - 1; j >= 0 && offers[i].y - offers[j].y < 100; j--) {
          expect(offers[i].power, isNot(offers[j].power));
        }
      }
    }
    while (sim.phase == RacePhase.countdown) {
      sim.step();
    }
    final seen = <PowerUp>{};
    for (final c in caches) {
      if (!seen.add(c.power!)) continue;
      final r = sim.human!;
      r
        ..x = c.x
        ..h = c.h
        ..y = c.y - 5
        ..vx = 0
        ..vy = 500
        ..item = null;
      sim.step();
      expect(r.item, c.power);
      expect(c.cooldown, greaterThan(0));
    }
    expect(seen, PowerUp.values.toSet());
  });
  test('Each lap has a reproducible ambush off the obstacle line', () {
    final sites = <int>{};
    final lanes = <int>{};
    final depths = <int>{};
    final speeds = <int>{};
    final banks = <double>{};
    for (var seed = 0; seed < 64; seed++) {
      RaceSim make() => RaceSim(
        seed: seed,
        laps: 3,
        setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.varga, callsign: 'RIVAL'),
        ],
      );
      final sim = make(), replay = make();
      final t = sim.track;
      expect(sim.predators, hasLength(3));
      for (var i = 0; i < 3; i++) {
        final d = sim.predators[i] as ReefDragon;
        expect(d.y, replay.predators[i].y);
        expect(d.side, replay.predators[i].side);
        expect(t.lapAt(d.y), i + 1);
        expect(t.passageAt(d.y, 700), isNull);
        expect(t.finTop(TrenchTrack.center, d.y), 0);
        final safe = d.midX - d.side * 116;
        expect(d.catches(safe, d.height, 1), isFalse);
        expect(t.solidAt(safe, d.y, d.height), isFalse);
        depths.add(d.height.round());
        speeds.add(d.swimSpeed.round());
        for (var step = 0; step <= 32; step++) {
          final distance = d.runLength * step / 32;
          final station = d.station - distance;
          final x = d.xAt(distance / d.swimSpeed);
          final h = d.hAt(distance / d.swimSpeed);
          expect(t.passageAt(station, 120), isNull);
          expect(t.solidAt(x, station, h), isFalse);
          expect(t.solidAt(d.escapeX, station, h), isFalse);
          expect((x - d.escapeX).abs(), greaterThan(ReefDragon.reach));
          lanes.add((x - d.midX).abs() < 35 ? 0 : (x - d.midX).sign.toInt());
        }
        sites.add(t.local(d.y).round());
        banks.add(d.side);
      }
    }
    expect(lanes, {-1, 0, 1});
    expect(depths.length, greaterThan(10));
    expect(speeds.length, greaterThan(10));
    expect(sites.length, greaterThan(100));
    expect(banks, {-1.0, 1.0});
  });
  test('Crush-Jaw damages every exposed racer once and respects evasion', () {
    for (final action in ['none', 'safe', 'high', 'roll', 'shield', 'ghost']) {
      final sim = RaceSim(
        seed: 11,
        setups: const [
          RacerSetup(pilot: PilotSpec.nami, callsign: 'YOU', isHuman: true),
          RacerSetup(pilot: PilotSpec.varga, callsign: 'RIVAL'),
        ],
      );
      while (sim.phase == RacePhase.countdown) {
        sim.step();
      }
      final jaw = sim.predators.single as ReefDragon;
      jaw.wokeAt = sim.time - 1;
      jaw.age = 1;
      for (final r in sim.racers) {
        r.y = jaw.y - 3;
        r.vy = 950;
        r.x = action == 'safe' ? jaw.escapeX : jaw.eyeX;
        r.h = jaw.height + (action == 'high' ? 96 : r.index * 56 - 28);
        if (action == 'roll') r.rollTimer = .22;
        if (action == 'shield') r.aegisTimer = 2;
        if (action == 'ghost') r.cloakTimer = 2;
      }
      sim.step();
      for (final r in sim.racers) {
        expect(r.stunned, action == 'none', reason: action);
        // Flying clear of the jaws pays. Sitting behind a shield does not.
        final flown = action == 'high' || action == 'roll';
        expect(r.escapes, flown ? 1 : 0, reason: action);
        expect(r.lumen, flown ? jaw.escapeReward : 0, reason: action);
        expect(
          [
            for (var i = 0; i < sim.events.count; i++)
              if (sim.events[i].type == RaceEventType.dragonEscape)
                sim.events[i].racer,
          ].where((i) => i == r.index),
          hasLength(flown ? 1 : 0),
          reason: action,
        );
        if (action == 'none') {
          expect(r.hull, lessThan(r.maxHull - 15));
          expect(r.vy, lessThan(700));
          expect(r.vx * jaw.side, isNegative);
        }
      }
    }
  });
  test('Three weak point hits open the lane for the pack for four seconds', () {
    final sim = race();
    while (sim.phase == RacePhase.countdown) {
      sim.step();
    }
    final jaw = sim.predators.single as ReefDragon;
    final pilot = sim.human!;
    pilot.y = jaw.y - 470;
    jaw.wokeAt = sim.time - 1;
    jaw.age = 1;
    final before = pilot.lumen;
    for (var i = 0; i < 3; i++) {
      sim.shots.first
        ..active = true
        ..owner = 0
        ..x = jaw.eyeX
        ..y = jaw.y - 15
        ..vy = 1200
        ..h = jaw.height;
      sim.step();
      expect(sim.shots.first.active, isFalse);
      if (i < 2) expect(jaw.stunnedUntil, 0);
    }
    expect(jaw.stunnedUntil - sim.time, closeTo(4, .03));
    expect(pilot.lumen - before, 50);
    pilot.y = jaw.y - 1;
    pilot.x = jaw.eyeX;
    pilot.h = jaw.height;
    sim.step();
    expect(pilot.stunned, isFalse);
  });
  test('Only an exposed jaw accepts a live three-bolt Trident volley', () {
    final sim = race();
    while (sim.phase == RacePhase.countdown) {
      sim.step();
    }
    final r = sim.human!, jaw = sim.predators.single as ReefDragon;
    r.y = jaw.y - 1090;
    r.h = jaw.height;
    r.x = jaw.eyeX;
    r.vy = 950;
    expect(jaw.canAim(r, sim.time), isFalse);
    for (var i = 0; i < 80 && !jaw.canAim(r, sim.time); i++) {
      sim.step();
    }
    expect(jaw.canAim(r, sim.time), isTrue);
    expect(jaw.y, lessThan(jaw.station - 60));
    r.item = PowerUp.apexTrident;
    r.itemPressed = true;
    for (var i = 0; i < 27 && jaw.stunnedUntil == 0; i++) {
      sim.step();
    }
    expect(jaw.stunnedUntil, greaterThan(sim.time));
    expect(r.item, isNull);
  });
  test(
    'An inbound strike sweeps past a boosting pack independently of seat order',
    () {
      for (var count = 2; count <= 6; count++) {
        final sim = RaceSim(
          seed: 99,
          setups: [
            for (var i = 0; i < count; i++)
              RacerSetup(pilot: PilotSpec.nami, callsign: 'P$i', isHuman: true),
          ],
        );
        while (sim.phase == RacePhase.countdown) {
          sim.step();
        }
        final d = sim.predators.single;
        d.wokeAt = sim.time - 1;
        d.age = 1;
        for (final r in sim.racers) {
          r.y = d.y - 32;
          r.vy = 1730;
          r.x = r.index < 2 ? d.eyeX : d.escapeX;
          r.h = d.height + (r.index.isEven ? -28 : 28);
          r.boostTimer = 1;
        }
        sim.step();
        expect(d.y, lessThan(d.prevY));
        expect(d.passed, (1 << count) - 1);
        expect(sim.racers.where((r) => r.stunned).map((r) => r.index), [0, 1]);
        final hull = sim.racers.first.hull;
        sim.step();
        expect(sim.racers.first.hull, closeTo(hull, .15));
      }
    },
  );
  test('Guardian can miss the entire field and swims out of play', () {
    final sim = race();
    while (sim.phase == RacePhase.countdown) {
      sim.step();
    }
    final r = sim.human!, d = sim.predators.single as ReefDragon;
    r.y = d.y - 975;
    r.vy = 950;
    var cues = 0, hits = 0;
    for (var tick = 0; tick < 300 && !d.departed; tick++) {
      r.x = d.escapeX;
      r.vx = 0;
      sim.step();
      for (var i = 0; i < sim.events.count; i++) {
        if (sim.events[i].type == RaceEventType.dragonWarning) cues++;
        if (sim.events[i].type == RaceEventType.dragonBite && r.stunned) hits++;
      }
    }
    expect(cues, 1);
    expect(hits, 0);
    expect(d.departed, isTrue);
    expect(d.passed, 1);
  });
}
