import 'package:hadal/core/audio/audio_backend.dart';
import 'package:hadal/core/audio/soloud_backend.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// All 10 tactical sound effects for HADAL (`Phase 11`).
enum HadalSfx {
  sonarPing('sfx_sonar_ping.wav', 0.85),
  oreGraze('sfx_ore_graze.wav', 0.80),
  oreCollect('sfx_ore_collect.wav', 0.72),
  hullScrape('sfx_hull_scrape.wav', 0.82),
  hullImpact('sfx_hull_impact.wav', 0.90),
  sabotageLaunch('sfx_sabotage_launch.wav', 0.80),
  empDetonate('sfx_emp_detonate.wav', 0.92),
  thrusterBoost('sfx_thruster_boost.wav', 0.65),
  jellyShock('sfx_jelly_shock.wav', 0.38),
  hullBreach('sfx_hull_breach.wav', 0.95),

  // ---- v2 "The Lantern" sound set (tools/compose_hadal_audio.py) ----
  uiTap('ui_tap.ogg', 0.6, '07_ui_mp/ui_01_button_click_sonar_tap_oneshot.ogg'),
  uiConfirm('ui_confirm.ogg', 0.7),
  countdownBeep('countdown_beep.ogg', 0.8, '07_ui_mp/race_01_countdown_beep_3_2_1_oneshot.ogg'),
  countdownGo('countdown_go.ogg', 0.9, '07_ui_mp/race_02_countdown_go_horn_oneshot.ogg'),
  boost('boost.ogg', 0.75, '03_engines/move_01_turbo_boost_ignite_oneshot.ogg'),
  pickup('pickup.ogg', 0.8, '05_powerups/pwr_00_pickup_lock_in_oneshot.ogg'),
  graze('graze.ogg', 0.55),
  scrape('scrape.ogg', 0.6),
  impact('impact.ogg', 0.9, '03_engines/impact_02_heavy_rock_crash_oneshot.ogg'),
  bump('bump.ogg', 0.7),
  torpedoFire('torpedo_fire.ogg', 0.8),
  nova('nova.ogg', 0.9, '05_powerups/pwr_03b_helix_nova_detonation_oneshot.ogg'),
  explosion('explosion.ogg', 0.95),
  flakFire('flak_fire.ogg', 0.7),
  ricochet('ricochet.ogg', 0.45),
  harpoonFire('harpoon_fire.ogg', 0.75),
  harpoonHit('harpoon_hit.ogg', 0.85),
  swarmFire('swarm_fire.ogg', 0.7),
  shock('shock.ogg', 0.8),
  hitTaken('hit_taken.ogg', 0.95),
  jellyZap('jelly_zap.ogg', 0.6),
  urchinPop('urchin_pop.ogg', 0.6),
  current('current.ogg', 0.5),
  vent('vent.ogg', 0.5),
  lanternTouch('lantern_touch.ogg', 0.9),
  stingerWin('stinger_win.ogg', 0.9, '01_music/stinger_02_victory_first_place_oneshot.ogg'),

  // ---- v3 ship specials (Cat 4 soundbank) ----
  abilityMagWinch('ability_magwinch.ogg', 0.85, '04_abilities/ability_01_t1_rov7_magwinch_launch_clamp_oneshot.ogg'),
  dragonGrowl('dragon_growl.ogg', .88, '06_creatures/creature_01a_t1_reef_dragon_ambush_growl_oneshot.ogg'),
  dragonSlam('dragon_slam.ogg', .94, '06_creatures/creature_01b_t1_reef_dragon_jaw_slam_oneshot.ogg'),
  abilityGhost('ability_ghost.ogg', 0.8, '04_abilities/ability_02_t2_uaf9_mhd_ghost_cloak_engage_oneshot.ogg'),
  abilityFlak('ability_flak.ogg', 0.75, '04_abilities/ability_03_t3_vx1_flak_curtain_shot_oneshot.ogg'),
  abilitySonar('ability_sonar.ogg', 0.9, '04_abilities/ability_04_t4_s12_active_sonar_concussion_oneshot.ogg'),
  abilitySalvo('ability_salvo.ogg', 0.85, '04_abilities/ability_05_t5_kr5_quad_shkval_salvo_oneshot.ogg'),
  abilityWarp('ability_warp.ogg', 0.85, '04_abilities/ability_06_t6_x13_zerodrag_warp_ignite_oneshot.ogg'),
  abilityEmp('ability_emp.ogg', 0.9, '04_abilities/ability_07_t7_tr7_saltwater_emp_maelstrom_oneshot.ogg'),
  abilityVortex('ability_vortex.ogg', 0.9, '04_abilities/ability_08_t8_ox1_abyssal_vortex_charge_oneshot.ogg'),
  hullCriticalAlarm('hull_critical.ogg', 0.7, '03_engines/impact_03_hull_critical_warning_loop.ogg'),

  // ---- v3 track power-ups (Cat 5 soundbank) ----
  pwrTridentFire('pwr_trident_fire.ogg', 0.8, '05_powerups/pwr_01a_apex_trident_fire_oneshot.ogg'),
  pwrTridentHit('pwr_trident_hit.ogg', 0.85, '05_powerups/pwr_01b_apex_trident_impact_oneshot.ogg'),
  pwrSwarmLaunch('pwr_swarm_launch.ogg', 0.75, '05_powerups/pwr_02a_stinger_swarm_launch_oneshot.ogg'),
  pwrSwarmHit('pwr_swarm_hit.ogg', 0.6, '05_powerups/pwr_02b_stinger_swarm_cluster_hit_oneshot.ogg'),
  pwrNovaLaunch('pwr_nova_launch.ogg', 0.85, '05_powerups/pwr_03a_helix_nova_launch_oneshot.ogg'),
  pwrAegisOn('pwr_aegis_on.ogg', 0.8, '05_powerups/pwr_04a_force_aegis_activate_oneshot.ogg'),
  pwrAegisDeflect('pwr_aegis_deflect.ogg', 0.9, '05_powerups/pwr_04b_force_aegis_deflect_oneshot.ogg'),
  pwrAnchorDeploy('pwr_anchor_deploy.ogg', 0.85, '05_powerups/pwr_05a_anchor_vortex_deploy_oneshot.ogg'),
  pwrSlipwarp('pwr_slipwarp.ogg', 0.85, '05_powerups/pwr_06_slipwarp_surge_activate_oneshot.ogg'),
  pwrDisruptorFire('pwr_disruptor_fire.ogg', 0.8, '05_powerups/pwr_07a_sonar_disruptor_fire_oneshot.ogg'),
  pwrDisruptorHit('pwr_disruptor_hit.ogg', 0.85, '05_powerups/pwr_07b_sonar_disruptor_victim_hit_oneshot.ogg'),
  pwrHookFire('pwr_hook_fire.ogg', 0.8, '05_powerups/pwr_08a_pulsenet_hook_fire_oneshot.ogg'),
  pwrHookStun('pwr_hook_stun.ogg', 0.85, '05_powerups/pwr_08b_pulsenet_hook_tether_stun_oneshot.ogg'),
  stingerLose('stinger_lose.ogg', 0.8, '01_music/stinger_04_defeat_eliminated_oneshot.ogg');

  /// v2 sounds are preloaded only by the v2 game, v1 sounds by v1.
  bool get isV2 => fileName.endsWith('.ogg');

  const HadalSfx(this.fileName, this.defaultVolume, [this.v3File]);

  final String fileName;
  final double defaultVolume;

  /// v3 soundbank replacement (assets/audio/ogg/...), where one clearly fits.
  final String? v3File;

  /// Bundle path actually played.
  String get assetPath => v3File != null ? 'assets/audio/ogg/$v3File' : 'assets/audio/$fileName';
}

/// Looping music tracks (v2).
enum HadalMusic {
  menu('music_menu.ogg', 0.55, '01_music/bgm_01_menu_hangar.ogg'),
  raceA('music_race_a.ogg', 0.42, '01_music/bgm_02_reef_rapids.ogg'),
  raceB('music_race_b.ogg', 0.42, '01_music/bgm_06_midnight_void_final_lap_boss_loop.ogg');

  const HadalMusic(this.fileName, this.volume, [this.v3File]);
  final String fileName;
  final double volume;
  final String? v3File;

  String get assetPath => v3File != null ? 'assets/audio/ogg/$v3File' : 'assets/audio/$fileName';
}

/// Abstract audio backend so `flutter test` can inject a mock/no-op backend
/// without touching platform channels.
abstract class HadalAudioBackend {
  Future<void> preload(List<HadalSfx> sfxList, String bgmFile);
  Future<void> playPool(HadalSfx sfx, double volume);
  Future<void> startBgm(String bgmFile, double volume);
  Future<void> pauseBgm();
  Future<void> resumeBgm();
  Future<void> stopBgm();
  Future<void> switchBgm(String bgmFile, double volume);

  /// 650 Hz underwater low-pass on the music (hull critical / disruptor).
  Future<void> setMuffled(bool on);
}

/// Production backend on SoLoud (flutter_soloud): SFX decoded into RAM once,
/// music streamed from disk with a short crossfade between tracks.
///
/// All paths are full bundle paths (`assets/audio/...`).
class SoLoudHadalAudioBackend implements HadalAudioBackend {
  SoLoudHadalAudioBackend([AudioBackend? backend]) : _b = backend ?? SoLoudBackend();

  static const Duration _crossfade = Duration(milliseconds: 700);

  final AudioBackend _b;
  final Map<HadalSfx, AudioClip> _sfx = <HadalSfx, AudioClip>{};
  final Map<String, AudioClip> _music = <String, AudioClip>{};
  Future<void>? _init;
  int? _bgmVoice;
  String? _bgmPath;
  final Set<int> _transient = {};
  int _request = 0;
  bool _paused = false;

  void _remember(int voice) {
    if (_transient.length >= 32) {
      _transient.removeWhere((v) => !_b.isPlaying(v));
    }
    _transient.add(voice);
  }

  Future<void> _ready() => _init ??= _b.init();

  Future<AudioClip> _musicClip(String path) async =>
      _music[path] ??= await _b.load(path, stream: true);

  @override
  Future<void> preload(List<HadalSfx> sfxList, String bgmFile) async {
    await _ready();
    for (final sfx in sfxList) {
      if (_sfx.containsKey(sfx)) continue;
      try {
        _sfx[sfx] = await _b.load(sfx.assetPath, stream: false);
      } catch (e) {
        debugPrint('SoLoudHadalAudioBackend: ${sfx.assetPath} skipped: $e');
      }
    }
  }

  @override
  Future<void> playPool(HadalSfx sfx, double volume) async {
    final clip = _sfx[sfx];
    if (!_paused && clip != null) _remember(_b.play(clip, volume: volume));
  }

  @override
  Future<void> startBgm(String bgmFile, double volume) async {
    final v = _bgmVoice;
    if (v != null && _b.isPlaying(v)) return;
    await switchBgm(bgmFile, volume);
  }

  @override
  Future<void> switchBgm(String bgmFile, double volume) async {
    final request = ++_request;
    await _ready();
    if (_paused || request != _request) return;
    final old = _bgmVoice;
    if (old != null && _bgmPath == bgmFile && _b.isPlaying(old)) {
      _b.setVolume(old, volume);
      return;
    }
    final clip = await _musicClip(bgmFile);
    if (_paused || request != _request) return;
    if (old != null) {
      _b.fadeVolume(old, 0, _crossfade);
      _b.scheduleStop(old, _crossfade);
      _remember(old);
    }
    final v = _b.play(clip, volume: 0, loop: true);
    _b.fadeVolume(v, volume, _crossfade);
    _bgmVoice = v;
    _bgmPath = bgmFile;
  }

  @override
  Future<void> pauseBgm() async {
    final v = _bgmVoice;
    _paused = true;
    ++_request;
    if (v != null) _b.setPaused(v, true);
    for (final voice in _transient) {
      _b.stop(voice);
    }
    _transient.clear();
    if (_b is SoLoudBackend) await _b.setSuspended(true);
  }

  @override
  Future<void> resumeBgm() async {
    final v = _bgmVoice;
    _paused = false;
    if (_b is SoLoudBackend) await _b.setSuspended(false);
    if (!_paused && v != null && v == _bgmVoice) _b.setPaused(v, false);
  }

  @override
  Future<void> stopBgm() async {
    final v = _bgmVoice;
    ++_request;
    if (v != null) _b.stop(v);
    _bgmVoice = null;
    _bgmPath = null;
  }

  @override
  Future<void> setMuffled(bool on) async {
    final path = _bgmPath;
    final clip = path == null ? null : _music[path];
    if (clip == null) return;
    _b.setLowPass(clip, enabled: on, cutoffHz: 650, ramp: const Duration(milliseconds: 350));
  }
}

/// Headless/Test no-op backend that records calls for unit verification.
class NoopHadalAudioBackend implements HadalAudioBackend {
  bool preloaded = false;
  bool bgmPlaying = false;
  bool bgmPaused = false;
  final List<HadalSfx> playedSfx = <HadalSfx>[];

  @override
  Future<void> preload(List<HadalSfx> sfxList, String bgmFile) async {
    preloaded = true;
  }

  @override
  Future<void> playPool(HadalSfx sfx, double volume) async {
    playedSfx.add(sfx);
  }

  @override
  Future<void> startBgm(String bgmFile, double volume) async {
    bgmPlaying = true;
    bgmPaused = false;
  }

  @override
  Future<void> pauseBgm() async {
    if (bgmPlaying) {
      bgmPaused = true;
    }
  }

  @override
  Future<void> resumeBgm() async {
    if (bgmPlaying) {
      bgmPaused = false;
    }
  }

  @override
  Future<void> stopBgm() async {
    bgmPlaying = false;
    bgmPaused = false;
  }

  String? currentBgm;
  bool muffled = false;

  @override
  Future<void> setMuffled(bool on) async => muffled = on;

  @override
  Future<void> switchBgm(String bgmFile, double volume) async {
    currentBgm = bgmFile;
    bgmPlaying = true;
    bgmPaused = false;
  }
}

/// Central Audio & Haptics Engine for HADAL (`Phase 11`).
///
/// Preloads all SFX into RAM once during `onLoad()` and loops
/// `bgm_abyssal_floor.wav` seamlessly across Hangar & Descent states.
class HadalAudioEngine {
  HadalAudioEngine({
    HadalAudioBackend? backend,
    this.enableHaptics = true,
  }) : _backend = backend ?? _defaultBackend();

  static final HadalAudioEngine instance = HadalAudioEngine();

  static const String bgmAbyssalFloor = 'assets/audio/bgm_abyssal_floor.wav';
  static const double _bgmVolume = 0.78;

  static HadalAudioBackend _defaultBackend() {
    // Detect flutter_test bindings cleanly without dart:io.
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    if (bindingName.contains('Test')) {
      return NoopHadalAudioBackend();
    }
    return SoLoudHadalAudioBackend();
  }

  final HadalAudioBackend _backend;
  final bool enableHaptics;
  final ValueNotifier<bool> isMutedNotifier = ValueNotifier<bool>(false);

  bool _isPreloaded = false;
  bool _bgmStarted = false;
  bool _pausedByLifecycle = false;

  bool get isPreloaded => _isPreloaded;
  bool get isMuted => isMutedNotifier.value;
  bool get isPausedByLifecycle => _pausedByLifecycle;
  HadalAudioBackend get backend => _backend;

  Future<void> preloadAll() async {
    if (_isPreloaded) return;
    try {
      await _backend.preload(
        HadalSfx.values.where((s) => !s.isV2).toList(),
        bgmAbyssalFloor,
      );
      _isPreloaded = true;
    } catch (e) {
      debugPrint('HadalAudioEngine.preloadAll skipped: $e');
    }
  }

  bool _v2Preloaded = false;
  HadalMusic? _music;
  HadalMusic? get currentMusic => _music;
  final Map<HadalSfx, int> _lastPlayedMs = <HadalSfx, int>{};

  /// Preloads the v2 sound set (called by the v2 game and home screen).
  Future<void> preloadV2() async {
    if (_v2Preloaded) return;
    try {
      await _backend.preload(HadalSfx.values.where((s) => s.isV2).toList(), bgmAbyssalFloor);
      _v2Preloaded = true;
    } catch (e) {
      debugPrint('HadalAudioEngine.preloadV2 skipped: $e');
    }
  }

  /// Switches the looping music track (no-op if it's already playing).
  Future<void> playMusic(HadalMusic track) async {
    if (_music == track) return;
    _music = track;
    _bgmStarted = true;
    if (isMuted || _pausedByLifecycle) return;
    try {
      await _backend.switchBgm(track.assetPath, track.volume);
    } catch (e) {
      debugPrint('HadalAudioEngine.playMusic skipped: $e');
    }
  }

  Future<void> ensureBgmLooping() async {
    if (_bgmStarted || isMuted || _pausedByLifecycle) return;
    try {
      await preloadAll();
      if (_bgmStarted || isMuted || _pausedByLifecycle) return;
      await _backend.startBgm(bgmAbyssalFloor, _bgmVolume);
      _bgmStarted = true;
    } catch (e) {
      debugPrint('HadalAudioEngine.ensureBgmLooping skipped: $e');
    }
  }

  bool _muffled = false;

  /// Muffles the music underwater-style (doc: 650 Hz below 25 % hull).
  Future<void> setMuffled(bool on) async {
    if (_muffled == on) return;
    _muffled = on;
    try {
      await _backend.setMuffled(on);
    } catch (e) {
      debugPrint('HadalAudioEngine.setMuffled skipped: $e');
    }
  }

  Future<void> toggleMute() async {
    final nextMuted = !isMutedNotifier.value;
    isMutedNotifier.value = nextMuted;
    if (_pausedByLifecycle) return;
    if (nextMuted) {
      await _backend.pauseBgm();
    } else {
      await _restoreAudio();
      if (!_bgmStarted) await ensureBgmLooping();
    }
  }

  Future<void> _restoreAudio() async {
    await _backend.resumeBgm();
    if (isMuted || _pausedByLifecycle || !_bgmStarted) return;
    final track = _music;
    if (track != null) {
      await _backend.switchBgm(track.assetPath, track.volume);
    } else {
      await _backend.startBgm(bgmAbyssalFloor, _bgmVolume);
    }
  }

  Future<void> handleLifecycleState(AppLifecycleState state) async {
    final suspend = state != AppLifecycleState.resumed;
    if (suspend == _pausedByLifecycle) return;
    _pausedByLifecycle = suspend;
    try {
      if (suspend) {
        await _backend.pauseBgm();
      } else if (!isMuted) {
        await _restoreAudio();
      }
    } catch (e) {
      debugPrint('Audio lifecycle transition failed: $e');
    }
  }

  /// Plays the preloaded RAM-decoded SFX and fires its synchronized haptic pulse.
  void playSfx(HadalSfx sfx, {int minGapMs = 0}) {
    if (_pausedByLifecycle) return;
    if (minGapMs > 0) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final last = _lastPlayedMs[sfx] ?? 0;
      if (now - last < minGapMs) return;
      _lastPlayedMs[sfx] = now;
    }
    _triggerHapticFor(sfx);
    if (isMuted) return;
    _backend.playPool(sfx, sfx.defaultVolume);
  }

  void _triggerHapticFor(HadalSfx sfx) {
    if (!enableHaptics) return;
    switch (sfx) {
      case HadalSfx.sonarPing:
      case HadalSfx.hullScrape:
      case HadalSfx.sabotageLaunch:
        HapticFeedback.mediumImpact();
      case HadalSfx.oreGraze:
        HapticFeedback.selectionClick();
      case HadalSfx.oreCollect:
      case HadalSfx.thrusterBoost:
      case HadalSfx.jellyShock:
        HapticFeedback.lightImpact();
      case HadalSfx.hullImpact:
      case HadalSfx.empDetonate:
        HapticFeedback.heavyImpact();
      case HadalSfx.hullBreach:
        HapticFeedback.vibrate();
      case HadalSfx.impact:
      case HadalSfx.explosion:
      case HadalSfx.hitTaken:
      case HadalSfx.nova:
        HapticFeedback.heavyImpact();
      case HadalSfx.shock:
      case HadalSfx.harpoonHit:
      case HadalSfx.scrape:
      case HadalSfx.bump:
      case HadalSfx.countdownGo:
        HapticFeedback.mediumImpact();
      case HadalSfx.boost:
      case HadalSfx.pickup:
      case HadalSfx.torpedoFire:
      case HadalSfx.harpoonFire:
      case HadalSfx.jellyZap:
      case HadalSfx.uiConfirm:
        HapticFeedback.lightImpact();
      case HadalSfx.graze:
      case HadalSfx.uiTap:
      case HadalSfx.countdownBeep:
        HapticFeedback.selectionClick();
      case HadalSfx.flakFire:
      case HadalSfx.ricochet:
      case HadalSfx.swarmFire:
      case HadalSfx.urchinPop:
      case HadalSfx.current:
      case HadalSfx.vent:
      case HadalSfx.lanternTouch:
      case HadalSfx.stingerWin:
      case HadalSfx.stingerLose:
        break;
      case HadalSfx.dragonSlam:
      case HadalSfx.abilitySonar:
      case HadalSfx.abilityEmp:
      case HadalSfx.abilityVortex:
      case HadalSfx.abilitySalvo:
        HapticFeedback.heavyImpact();
      case HadalSfx.abilityMagWinch:
      case HadalSfx.abilityWarp:
      case HadalSfx.abilityFlak:
        HapticFeedback.mediumImpact();
      case HadalSfx.dragonGrowl:
      case HadalSfx.abilityGhost:
        HapticFeedback.lightImpact();
      case HadalSfx.hullCriticalAlarm:
      case HadalSfx.pwrAegisDeflect:
      case HadalSfx.pwrDisruptorHit:
      case HadalSfx.pwrHookStun:
      case HadalSfx.pwrTridentHit:
        HapticFeedback.heavyImpact();
      case HadalSfx.pwrSlipwarp:
      case HadalSfx.pwrNovaLaunch:
      case HadalSfx.pwrAnchorDeploy:
        HapticFeedback.mediumImpact();
      case HadalSfx.pwrTridentFire:
      case HadalSfx.pwrSwarmLaunch:
      case HadalSfx.pwrSwarmHit:
      case HadalSfx.pwrAegisOn:
      case HadalSfx.pwrDisruptorFire:
      case HadalSfx.pwrHookFire:
        HapticFeedback.lightImpact();
    }
  }
}
