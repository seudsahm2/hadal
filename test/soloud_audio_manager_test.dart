import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/core/audio/audio_backend.dart';
import 'package:hadal/core/audio/soloud_audio_manager.dart';

/// Phase V3-1 gate: SoLoudAudioManager behaviour on a fake backend
/// (crossfades, stinger ducking, engine pitch, combo semitones, 650 Hz
/// low-pass, 16-voice combat cap, mute persistence).
void main() {
  late FakeAudioBackend backend;
  late SoLoudAudioManager audio;
  late MemoryAudioSettingsStore store;
  final pending = <void Function()>[];

  setUp(() async {
    backend = FakeAudioBackend();
    store = MemoryAudioSettingsStore();
    pending.clear();
    audio = SoLoudAudioManager(
      backend: backend,
      loadString: (p) async => File(p).readAsString(),
      settings: store,
      schedule: (_, action) => pending.add(action),
      random: math.Random(7),
    );
    await audio.init(preload: false);
  });

  test('loads all 93 manifest entries and the 6 bus volumes', () {
    expect(audio.entryCount, 93);
    expect(audio.busVolume(AudioBus.bgm), 0.68);
    expect(audio.busVolume(AudioBus.ambience), 0.42);
    expect(audio.busVolume(AudioBus.engines), 0.56);
    expect(audio.busVolume(AudioBus.combat), 0.92);
    expect(audio.busVolume(AudioBus.creatures), 0.94);
    expect(audio.busVolume(AudioBus.ui), 0.85);
  });

  test('BGM and ambience stream; combat SFX preload into RAM', () async {
    await audio.playBgm('bgm_menu_hangar');
    await audio.playSfx('pwr_01_apex_trident_fire');
    expect(backend.log, contains('load:assets/audio/ogg/01_music/bgm_01_menu_hangar.ogg:stream'));
    expect(backend.log, contains('load:assets/audio/ogg/05_powerups/pwr_01a_apex_trident_fire_oneshot.ogg:ram'));
  });

  test('playBgm crossfades in, loops, and is a no-op for the same id', () async {
    await audio.playBgm('bgm_menu_hangar', crossfadeMs: 900);
    final first = backend.voices.entries.single;
    expect(first.value.loop, isTrue);
    expect(first.value.lastFadeMs, 900);
    expect(first.value.volume, closeTo(0.68 * 0.72, 1e-9));
    await audio.playBgm('bgm_menu_hangar');
    expect(backend.voices, hasLength(1));
    await audio.playBgm('bgm_reef_rapids', crossfadeMs: 900);
    expect(backend.voices[first.key]!.volume, 0, reason: 'old track fades out');
    expect(backend.voices[first.key]!.stopAfterMs, 900);
    expect(audio.currentBgmId, 'bgm_reef_rapids');
  });

  test('stinger ducks BGM to 0.22 and restores it afterwards', () async {
    await audio.playBgm('bgm_reef_rapids', crossfadeMs: 0);
    final bgm = backend.voices.keys.single;
    final full = backend.voices[bgm]!.volume;
    await audio.playStinger('stinger_victory_first_place');
    expect(audio.bgmDuckLevel, 0.22);
    expect(backend.voices[bgm]!.volume, closeTo(full * 0.22, 1e-9));
    for (final a in pending) {
      a();
    }
    expect(audio.bgmDuckLevel, 1);
    expect(backend.voices[bgm]!.volume, closeTo(full, 1e-9));
  });

  test('engine pitch maps speed 0..1 to 0.75..1.65 and clamps', () async {
    expect(SoLoudAudioManager.enginePitchFor(-1), 0.75);
    expect(SoLoudAudioManager.enginePitchFor(0), 0.75);
    expect(SoLoudAudioManager.enginePitchFor(0.5), closeTo(1.2, 1e-9));
    expect(SoLoudAudioManager.enginePitchFor(1), closeTo(1.65, 1e-9));
    expect(SoLoudAudioManager.enginePitchFor(3), closeTo(1.65, 1e-9));
    await audio.startEngineLoop('eng_mechanical_hydro_turbine');
    final v = backend.voices.keys.single;
    audio.updateEngineSpeed(1.4);
    expect(backend.voices[v]!.pitch, closeTo(1.65, 1e-9));
  });

  test('combo chime semitones: combo 0 = 1.0, combo 8 = 2^(8/12), capped', () async {
    expect(SoLoudAudioManager.comboPitch(0), 1.0);
    expect(SoLoudAudioManager.comboPitch(1), closeTo(math.pow(2, 1 / 12), 1e-12));
    expect(SoLoudAudioManager.comboPitch(8), closeTo(math.pow(2, 8 / 12), 1e-12));
    expect(SoLoudAudioManager.comboPitch(20), SoLoudAudioManager.comboPitch(8));
    final v = await audio.playComboChime('race_boost_gate_combo', 8);
    expect(backend.voices[v]!.pitch, closeTo(math.pow(2, 8 / 12), 1e-12));
  });

  test('underwater low-pass applies 650 Hz to the playing BGM', () async {
    await audio.playBgm('bgm_midnight_void_final_lap_boss', crossfadeMs: 0);
    audio.setUnderwaterLowPass(enabled: true);
    final lp = backend.lowPass['assets/audio/ogg/01_music/bgm_06_midnight_void_final_lap_boss_loop.ogg']!;
    expect(lp.enabled, isTrue);
    expect(lp.cutoffHz, 650.0);
    audio.setUnderwaterLowPass(enabled: false);
    expect(backend.lowPass.values.single.enabled, isFalse);
  });

  test('combat bus never exceeds 16 simultaneous voices', () async {
    for (var i = 0; i < 30; i++) {
      await audio.playSfx('ability_t3_vx1_flak_curtain_shot', jitterPercent: 6);
    }
    expect(audio.activeCombatVoices, SoLoudAudioManager.maxCombatVoices);
    final pitches = backend.voices.values.map((v) => v.pitch).toSet();
    expect(pitches.length, greaterThan(1), reason: 'jitter varies pitch');
    for (final p in pitches) {
      expect(p, inInclusiveRange(0.94, 1.06));
    }
  });

  test('spatial SFX positions voices and can duck BGM to boss level', () async {
    await audio.playBgm('bgm_reef_rapids', crossfadeMs: 0);
    final v = await audio.playSpatialSfx('creature_08a_titan_maw_leviathan_horn_roar', x: 3, y: 1, z: 40, duckBgm: true);
    expect(backend.voices[v]!.position, (x: 3.0, y: 1.0, z: 40.0));
    expect(audio.bgmDuckLevel, 0.42);
    audio.updateListenerPosition(1, 2, 3);
    expect(backend.listener, (x: 1.0, y: 2.0, z: 3.0));
  });

  test('mute toggles silence buses and persist through the store', () async {
    await audio.playBgm('bgm_menu_hangar', crossfadeMs: 0);
    final bgm = backend.voices.keys.single;
    await audio.setMuted(musicMuted: true);
    expect(backend.voices[bgm]!.volume, 0);
    expect(store.music, isTrue);
    await audio.setMuted(sfxMuted: true);
    expect(await audio.playSfx('ui_button_click'), isNull);
    await audio.setMuted(musicMuted: false, sfxMuted: false);
    expect(backend.voices[bgm]!.volume, greaterThan(0));
  });

  test('unknown ids are rejected loudly', () {
    expect(() => audio.playSfx('does_not_exist'), throwsArgumentError);
  });
}
