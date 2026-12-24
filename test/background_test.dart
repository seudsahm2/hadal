import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/core/audio/audio_backend.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';
import 'package:hadal/features/multiplayer/presentation/shelf_battle_screen.dart';

class SlowAudio extends FakeAudioBackend {
  final started = Completer<void>();
  final release = Completer<void>();
  @override
  Future<AudioClip> load(String path, {required bool stream}) async {
    if (stream && !started.isCompleted) {
      started.complete();
      await release.future;
    }
    return super.load(path, stream: stream);
  }
}

void main() {
  test(
    'Home during loading and crossfade leaves one resumable voice',
    () async {
      final mixer = SlowAudio();
      final audio = HadalAudioEngine(
        backend: SoLoudHadalAudioBackend(mixer),
        enableHaptics: false,
      );
      final menu = audio.playMusic(HadalMusic.menu);
      await mixer.started.future;
      await audio.handleLifecycleState(AppLifecycleState.inactive);
      mixer.release.complete();
      await menu;
      expect(mixer.voices, isEmpty);
      await audio.playMusic(HadalMusic.raceA);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      expect(mixer.voices.values.single.path, HadalMusic.raceA.assetPath);
      await audio.preloadAll();
      audio.playSfx(HadalSfx.sonarPing);
      await audio.playMusic(HadalMusic.raceB);
      await audio.handleLifecycleState(AppLifecycleState.hidden);
      await audio.handleLifecycleState(AppLifecycleState.paused);
      audio.playSfx(HadalSfx.sonarPing);
      expect(mixer.voices.values.single.paused, isTrue);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      expect(mixer.voices.values.single.paused, isFalse);
      await audio.toggleMute();
      await audio.handleLifecycleState(AppLifecycleState.paused);
      await audio.handleLifecycleState(AppLifecycleState.resumed);
      expect(mixer.voices.values.single.paused, isTrue);
    },
  );

  testWidgets('Sharing preserves a lobby briefly and expires abandoned rooms', (
    tester,
  ) async {
    final s = BattleSession()
      ..stage = BattleStage.queued
      ..roomCode = 'M8K2X7';
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 40));
    s.setActivity(focused: true, hidden: false);
    await tester.pump(const Duration(seconds: 60));
    expect(s.stage, BattleStage.queued);
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 91));
    expect(s.stage, BattleStage.failed);
    s.dispose();
  });

  testWidgets('Held input clears and short background transitions recover', (
    tester,
  ) async {
    final s = BattleSession()
      ..stage = BattleStage.racing
      ..steer = 1
      ..knife = true
      ..taps = 4;
    s.setActivity(focused: true, hidden: false);
    s.setActivity(focused: false, hidden: true);
    expect(s.steer, 0);
    expect(s.knife, isFalse);
    expect(s.taps, 0);
    await tester.pump(const Duration(seconds: 2));
    s.setActivity(focused: true, hidden: false);
    await tester.pump(const Duration(seconds: 6));
    expect(s.stage, BattleStage.racing);
    s.setActivity(focused: false, hidden: true);
    await tester.pump(const Duration(seconds: 5));
    expect(s.stage, BattleStage.failed);
    s.dispose();
  });

  testWidgets('Joint winner sees shared places and distinct close times', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: ShelfBattleScreen(connect: () async => null)),
    );
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = 'Diver';
    state.session = BattleSession()
      ..stage = BattleStage.finished
      ..count = 6
      ..seat = 1
      ..order = [0, 1, 2, 3, 4, 5]
      ..times = [41, 41, 41.0001, 42, 43, 44];
    tester.element(find.byType(ShelfBattleScreen)).markNeedsBuild();
    await tester.pumpAndSettle();
    expect(find.text('Joint victory'), findsOneWidget);
    expect(find.text('1   '), findsNWidgets(2));
    expect(find.text('3   '), findsOneWidget);
    expect(find.text('41.0000 s'), findsNWidgets(2));
    expect(find.text('41.0001 s'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Private and public results open Join Room directly', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(640, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: ShelfBattleScreen(connect: () async => null)),
    );
    // Inject completed sessions without starting a network match.
    final dynamic state = tester.state(find.byType(ShelfBattleScreen));
    state.pilot = 'Diver';
    final s = BattleSession()
      ..stage = BattleStage.finished
      ..roomCode = 'M8K2X7'
      ..count = 3
      ..seat = 0
      ..order = [0, 1, 2]
      ..times = [41, null, null]
      ..forfeits.add(2);
    state.session = s;
    for (final private in [true, false]) {
      s.roomCode = private ? 'M8K2X7' : '';
      (tester.element(find.byType(ShelfBattleScreen))).markNeedsBuild();
      await tester.pumpAndSettle();
      expect(find.text('41.000 s'), findsOneWidget);
      expect(find.text('DNF'), findsOneWidget);
      expect(find.text('FORFEIT'), findsOneWidget);
      expect(find.text(private ? 'NEW ROOM' : 'RACE AGAIN'), findsOneWidget);
      await tester.ensureVisible(find.text('JOIN ROOM'));
      await tester.tap(find.text('JOIN ROOM'));
      await tester.pumpAndSettle();
      expect(find.text('Join friends'), findsOneWidget);
      Navigator.of(tester.element(find.byType(TextFormField))).pop();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
