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
  hullBreach('sfx_hull_breach.wav', 0.95);

  const HadalSfx(this.fileName, this.defaultVolume);

  final String fileName;
  final double defaultVolume;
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
        maxPlayers: 4,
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
      await _backend.preload(HadalSfx.values, bgmAbyssalFloor);
      _isPreloaded = true;
    } catch (e) {
      debugPrint('HadalAudioEngine.preloadAll skipped: $e');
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
  void playSfx(HadalSfx sfx) {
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
    }
  }
}
