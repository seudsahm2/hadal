import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hadal/core/audio/audio_backend.dart';
import 'package:hadal/core/audio/hadal_audio_engine.dart';
import 'package:hadal/features/multiplayer/data/battle_session.dart';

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

  // Without a seat key there is nothing to come back to. The other case is in
  // reconnect_test.dart.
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
}
