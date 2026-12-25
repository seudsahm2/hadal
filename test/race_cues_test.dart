import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/descent_hud_model.dart';
import 'package:hadal/features/descent/render/race_cues.dart';
import 'package:hadal/features/descent/sim/pilot_spec.dart';
import 'package:hadal/features/descent/sim/predator.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';
import 'package:hadal/features/descent/sim/race_sim.dart';

class Watcher extends Predator {
  Watcher(super.y, this.name, this.side);
  @override
  final String name;
  @override
  final double side;
  bool aim = false;
  @override
  bool get active => true;
  @override
  bool get armed => true;
  @override
  double get eyeX => 0;
  @override
  double get height => 0;
  @override
  double get escapeX => 0;
  @override
  PredatorBite get bite => const (stun: .3, hull: 10, slow: .8, shove: 90);
  @override
  double warningRange(double speed) => 1000;
  @override
  void advance(double now, double dt, Iterable<Racer> racers) {}
  @override
  bool snapsAt(double x, double h) => false;
  @override
  bool catches(double x, double h, double f) => false;
  @override
  bool canAim(Racer r, double time) => aim;
  @override
  ({double flight, double x, double h}) meet(Shot shot) =>
      (flight: 1, x: 0, h: 0);
  @override
  bool isHitBy(Shot shot, double time) => false;
  @override
  void strike(double time) {}
}

RaceSim race({int pilots = 3}) {
  final sim = RaceSim(
    seed: 5,
    authoritative: true,
    viewerSeat: 0,
    laps: 1,
    setups: [
      for (var i = 0; i < pilots; i++)
        RacerSetup(pilot: PilotSpec.nami, callsign: 'P$i', isHuman: true),
    ],
  );
  while (sim.phase != RacePhase.racing) {
    sim.step();
  }
  sim.predators.clear();
  return sim;
}

void main() {
  test('a stunned guardian never hides one that can still strike', () {
    final sim = race(), me = sim.racers.first;
    Watcher at(double ahead, String name, double side) =>
        Watcher(me.y + ahead, name, side);
    final near = at(300, 'NEAR', 1), far = at(700, 'FAR', -1);
    for (final order in [
      [near, far],
      [far, near],
    ]) {
      sim.predators
        ..clear()
        ..addAll(order);
      near.stunnedUntil = far.stunnedUntil = 0;
      expect(guardianCueFor(sim, me), (
        text: 'NEAR    /    DODGE LEFT',
        near: true,
      ));
      near.stunnedUntil = sim.time + 2;
      expect(guardianCueFor(sim, me), (
        text: 'FAR    /    DODGE RIGHT',
        near: true,
      ));
      far.stunnedUntil = sim.time + 2;
      expect(guardianCueFor(sim, me), (text: 'NEAR STUNNED', near: false));
    }
    near.stunnedUntil = 0;
    near.aim = true;
    me.item = PowerUp.apexTrident;
    for (final rival in sim.racers.skip(1)) {
      rival.y = me.y - 500;
    }
    expect(guardianCueFor(sim, me).text, 'NEAR    /    FIRE TRIDENT');
    // Behind, too far ahead, or the race is over for this pilot.
    near.y = me.y - 1;
    far.y = me.y + 1001;
    expect(guardianCueFor(sim, me), (text: '', near: false));
    near.y = me.y + 300;
    me.finishTime = 40;
    expect(guardianCueFor(sim, me), (text: '', near: false));
    expect(guardianCueFor(sim, null), (text: '', near: false));
  });

  test('of several guided shots the first to arrive is shown', () {
    final sim = race(), me = sim.racers.first;
    me.vy = 500;
    Shot aim(int i, double gap, double speed) => sim.shots[i]
      ..active = true
      ..homing = true
      ..owner = 1
      ..target = 0
      ..age = 0
      ..life = 3
      ..y = me.y - gap
      ..vy = speed;
    expect(incomingShot(sim, me), isNull);
    aim(0, 200, 800); // .67 s, although it is the closest
    final first = aim(1, 300, 1500); // .3 s
    expect(incomingShot(sim, me), same(first));
    first.life = .2; // burns out on the way
    expect(incomingShot(sim, me), same(sim.shots[0]));
    sim.shots[0].target = 2;
    expect(incomingShot(sim, me), isNull);
    aim(2, 300, 1500);
    me.cloakTimer = 1;
    expect(incomingShot(sim, me), isNull);
  });

  test('a message never replaces one that matters more', () {
    HudToast toast(ToastRank rank, {bool big = false}) =>
        HudToast(1, '', const Color(0xffffffff), big: big, rank: rank);
    final info = toast(ToastRank.info), normal = toast(ToastRank.normal);
    final big = toast(ToastRank.normal, big: true);
    final danger = toast(ToastRank.danger);
    final order = [info, normal, big, danger];
    for (var a = 0; a < order.length; a++) {
      for (var b = 0; b < order.length; b++) {
        expect(order[a].yieldsTo(order[b]), a < b, reason: '$a over $b');
      }
    }
    final hud = DescentHudModel()..danger = true;
    addTearDown(hud.dispose);
    const white = Color(0xffffffff);
    hud.showToast('NEAR MISS', white, rank: ToastRank.info);
    expect(hud.toast.value, isNull);
    hud.showToast('IMPACT', white, rank: ToastRank.danger);
    expect(hud.toast.value!.text, 'IMPACT');
    // What was held back is not remembered as already shown.
    hud.danger = false;
    hud.showToast('NEAR MISS', white, rank: ToastRank.info);
    expect(hud.toast.value!.text, 'NEAR MISS');
  });

  test('places won and lost are noticed, a return to the race is not', () {
    final hud = DescentHudModel();
    addTearDown(hud.dispose);
    final sim = race(), me = sim.racers.first;
    void run(double lead) {
      for (final (i, rival) in sim.racers.skip(1).indexed) {
        rival.y = me.y - lead * (i + 1);
      }
      sim.step();
      hud.sync(sim);
    }

    run(-300);
    expect(hud.place.value, 3);
    expect(hud.placed, isNull, reason: 'first look at a running race');
    run(300);
    expect(hud.placed, (by: 2, at: sim.time));
    run(-300);
    expect(hud.placed, (by: -2, at: sim.time));
    hud.sync(race());
    expect(hud.placed, isNull);
  });
}
