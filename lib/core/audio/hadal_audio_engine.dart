import 'package:flame_audio/flame_audio.dart';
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
  uiTap('ui_tap.ogg', 0.6),
  uiConfirm('ui_confirm.ogg', 0.7),
  countdownBeep('countdown_beep.ogg', 0.8),
  countdownGo('countdown_go.ogg', 0.9),
  boost('boost.ogg', 0.75),
  pickup('pickup.ogg', 0.8),
  graze('graze.ogg', 0.55),
  scrape('scrape.ogg', 0.6),
  impact('impact.ogg', 0.9),
  bump('bump.ogg', 0.7),
  torpedoFire('torpedo_fire.ogg', 0.8),
  nova('nova.ogg', 0.9),
  lanceCharge('lance_charge.ogg', 0.7),
  lanceFire('lance_fire.ogg', 0.9),
  fusionFire('fusion_fire.ogg', 0.75),
  explosion('explosion.ogg', 0.95),
  flakFire('flak_fire.ogg', 0.7),
  ricochet('ricochet.ogg', 0.45),
  harpoonFire('harpoon_fire.ogg', 0.75),
  harpoonHit('harpoon_hit.ogg', 0.85),
  swarmFire('swarm_fire.ogg', 0.7),
  cryo('cryo.ogg', 0.8),
  shock('shock.ogg', 0.8),
  hitTaken('hit_taken.ogg', 0.95),
  jellyZap('jelly_zap.ogg', 0.6),
  urchinPop('urchin_pop.ogg', 0.6),
  current('current.ogg', 0.5),
  vent('vent.ogg', 0.5),
  lanternTouch('lantern_touch.ogg', 0.9),
  stingerWin('stinger_win.ogg', 0.9),
  stingerLose('stinger_lose.ogg', 0.8);

  /// v2 sounds are preloaded only by the v2 game, v1 sounds by v1.
  bool get isV2 => fileName.endsWith('.ogg');

  const HadalSfx(this.fileName, this.defaultVolume);

  final String fileName;
  final double defaultVolume;
}

/// Looping music tracks (v2).
enum HadalMusic {
  menu('music_menu.ogg', 0.55),
  raceA('music_race_a.ogg', 0.42),
  raceB('music_race_b.ogg', 0.42);

  const HadalMusic(this.fileName, this.volume);
  final String fileName;
  final double volume;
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
}

/// Production `flame_audio` backend using preloaded `AudioPool`s (zero GC/disk reads).
class FlameHadalAudioBackend implements HadalAudioBackend {
  final Map<HadalSfx, AudioPool> _pools = <HadalSfx, AudioPool>{};
  bool _bgmInitialized = false;

  @override
  Future<void> preload(List<HadalSfx> sfxList, String bgmFile) async {
    if (!_bgmInitialized) {
      await FlameAudio.bgm.initialize();
      _bgmInitialized = true;
    }
    for (final sfx in sfxList) {
      if (_pools.containsKey(sfx)) continue;
      _pools[sfx] = await FlameAudio.createPool(
        sfx.fileName,
        maxPlayers: sfx.isV2 ? 3 : 4,
      );
    }
  }

  @override
  Future<void> playPool(HadalSfx sfx, double volume) async {
    final pool = _pools[sfx];
    if (pool != null) {
      await pool.start(volume: volume);
    }
  }

  @override
  Future<void> startBgm(String bgmFile, double volume) async {
    if (!_bgmInitialized) {
      await FlameAudio.bgm.initialize();
      _bgmInitialized = true;
    }
    if (!FlameAudio.bgm.isPlaying) {
      await FlameAudio.bgm.play(bgmFile, volume: volume);
    }
  }

  @override
  Future<void> switchBgm(String bgmFile, double volume) async {
    if (!_bgmInitialized) {
      await FlameAudio.bgm.initialize();
      _bgmInitialized = true;
    }
    await FlameAudio.bgm.play(bgmFile, volume: volume);
  }

  @override
  Future<void> pauseBgm() async {
    if (_bgmInitialized && FlameAudio.bgm.isPlaying) {
      await FlameAudio.bgm.pause();
    }
  }

  @override
  Future<void> resumeBgm() async {
    if (_bgmInitialized) {
      await FlameAudio.bgm.resume();
    }
  }

  @override
  Future<void> stopBgm() async {
    if (_bgmInitialized) {
      await FlameAudio.bgm.stop();
    }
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

  @override
  Future<void> switchBgm(String bgmFile, double volume) async {
    currentBgm = bgmFile;
    bgmPlaying = true;
    bgmPaused = false;
  }
}

/// Central Audio & Haptics Engine for HADAL (`Phase 11`).
///
/// Preloads all 10 `AudioPool`s once during `onLoad()` and loops
/// `bgm_abyssal_floor.wav` seamlessly across Hangar & Descent states.
class HadalAudioEngine {
  HadalAudioEngine({
    HadalAudioBackend? backend,
    this.enableHaptics = true,
  }) : _backend = backend ?? _defaultBackend();

  static final HadalAudioEngine instance = HadalAudioEngine();

  static const String bgmAbyssalFloor = 'bgm_abyssal_floor.wav';
  static const double _bgmVolume = 0.78;

  static HadalAudioBackend _defaultBackend() {
    // Detect flutter_test bindings cleanly without dart:io.
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    if (bindingName.contains('Test')) {
      return NoopHadalAudioBackend();
    }
    return FlameHadalAudioBackend();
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
    if (isMuted) return;
    try {
      await _backend.switchBgm(track.fileName, track.volume);
    } catch (e) {
      debugPrint('HadalAudioEngine.playMusic skipped: $e');
    }
  }

  Future<void> ensureBgmLooping() async {
    if (_bgmStarted || isMuted) return;
    try {
      await preloadAll();
      await _backend.startBgm(bgmAbyssalFloor, _bgmVolume);
      _bgmStarted = true;
      _pausedByLifecycle = false;
    } catch (e) {
      debugPrint('HadalAudioEngine.ensureBgmLooping skipped: $e');
    }
  }

  Future<void> toggleMute() async {
    final nextMuted = !isMutedNotifier.value;
    isMutedNotifier.value = nextMuted;
    if (nextMuted) {
      await _backend.pauseBgm();
    } else if (_music != null) {
      final m = _music!;
      _music = null;
      await playMusic(m);
    } else if (_bgmStarted) {
      await _backend.resumeBgm();
    } else {
      await ensureBgmLooping();
    }
  }

  Future<void> handleLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _pausedByLifecycle = true;
      await _backend.pauseBgm();
    } else if (state == AppLifecycleState.resumed) {
      _pausedByLifecycle = false;
      if (!isMuted && _bgmStarted) {
        await _backend.resumeBgm();
      }
    }
  }

  /// Plays the preloaded `AudioPool` SFX and fires its synchronized haptic pulse.
  void playSfx(HadalSfx sfx, {int minGapMs = 0}) {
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
      case HadalSfx.lanceFire:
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
      case HadalSfx.fusionFire:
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
      case HadalSfx.cryo:
      case HadalSfx.lanceCharge:
      case HadalSfx.urchinPop:
      case HadalSfx.current:
      case HadalSfx.vent:
      case HadalSfx.lanternTouch:
      case HadalSfx.stingerWin:
      case HadalSfx.stingerLose:
        break;
    }
  }
}
