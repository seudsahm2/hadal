import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:hadal/core/audio/audio_backend.dart';

/// One playable sound from the v3 audio manifests.
class AudioAssetEntry {
  AudioAssetEntry({
    required this.id,
    required this.path,
    required this.bus,
    required this.loop,
    required this.volume,
    required this.streaming,
    required this.spatial3d,
    required this.durationSec,
    required this.raw,
  });

  factory AudioAssetEntry.fromJson(Map<String, dynamic> j) => AudioAssetEntry(
    id: j['id'] as String,
    path: j['path'] as String,
    bus: j['bus'] as String,
    loop: j['loop'] as bool? ?? false,
    volume: (j['volume'] as num?)?.toDouble() ?? 1.0,
    streaming: j['streaming'] as bool? ?? false,
    spatial3d: j['spatial_3d'] as bool? ?? false,
    durationSec: (j['duration_sec'] as num?)?.toDouble() ?? 0,
    raw: j,
  );

  final String id;
  final String path;
  final String bus;
  final bool loop;
  final double volume;
  final bool streaming;
  final bool spatial3d;
  final double durationSec;

  /// Every designer field (sockets, timestamps, sync animation…), verbatim.
  final Map<String, dynamic> raw;
}

/// Persists the two mute toggles (Hive in production, memory in tests).
abstract class AudioSettingsStore {
  ({bool music, bool sfx}) read();
  Future<void> write({required bool music, required bool sfx});
}

class MemoryAudioSettingsStore implements AudioSettingsStore {
  bool music = false;
  bool sfx = false;
  @override
  ({bool music, bool sfx}) read() => (music: music, sfx: sfx);
  @override
  Future<void> write({required bool music, required bool sfx}) async {
    this.music = music;
    this.sfx = sfx;
  }
}

/// The six mixing buses (names match the audio manifests).
abstract final class AudioBus {
  static const bgm = 'bus_bgm';
  static const ambience = 'bus_ambience';
  static const engines = 'bus_engines';
  static const combat = 'bus_combat_abilities_powerups';
  static const creatures = 'bus_creatures';
  static const ui = 'bus_ui_economy_mp';
  static const all = [bgm, ambience, engines, combat, creatures, ui];
}

typedef AssetStringLoader = Future<String> Function(String path);
typedef DelayScheduler = void Function(Duration delay, void Function() action);

/// HADAL v3 audio service on a swappable [AudioBackend] (flutter_soloud in
/// production). Manifest-driven: every sound is addressed by its manifest
/// `id`, never by a file path (Engineering Rules §3.1).
class SoLoudAudioManager {
  SoLoudAudioManager({
    required AudioBackend backend,
    required AssetStringLoader loadString,
    AudioSettingsStore? settings,
    DelayScheduler? schedule,
    math.Random? random,
    this.indexPath = 'assets/audio/manifests/master_audio_index_all_7_categories.json',
  }) : _backend = backend,
       _loadString = loadString,
       _settings = settings ?? MemoryAudioSettingsStore(),
       _schedule = schedule ?? ((d, a) => Timer(d, a)),
       _random = random ?? math.Random();

  static const int maxCombatVoices = 16;
  static const double engineMinPitch = 0.75;
  static const double engineMaxPitch = 1.65;

  final String indexPath;
  final AudioBackend _backend;
  final AssetStringLoader _loadString;
  final AudioSettingsStore _settings;
  final DelayScheduler _schedule;
  final math.Random _random;

  final Map<String, AudioAssetEntry> _entries = {};
  final Map<String, AudioClip> _clips = {};
  final Map<String, Future<AudioClip>> _loading = {};
  final Map<String, double> _busVolume = {};
  double _duckOnStinger = 0.22;
  double _duckOnBossRoar = 0.42;

  // Live voices.
  int? _bgmVoice;
  String? _bgmId;
  double _bgmDuck = 1;
  int _duckToken = 0;
  int? _ambienceVoice;
  String? _ambienceId;
  int? _engineVoice;
  final List<int> _combatVoices = [];
  final Map<int, String> _voiceBus = {};
  final Map<int, double> _voiceBaseVolume = {};
  bool _lowPass = false;
  double _lowPassHz = 650;
  bool _musicMuted = false;
  bool _sfxMuted = false;
  bool _initialized = false;
  bool _paused = false;

  bool get isInitialized => _initialized;
  bool get musicMuted => _musicMuted;
  bool get sfxMuted => _sfxMuted;
  String? get currentBgmId => _bgmId;
  int get entryCount => _entries.length;
  Iterable<String> get ids => _entries.keys;
  AudioAssetEntry? entry(String id) => _entries[id];
  double busVolume(String bus) => _busVolume[bus] ?? 1.0;
  int get activeCombatVoices => _combatVoices.length;

  // ------------------------------------------------------------- lifecycle

  /// Loads every manifest, then preloads the RAM buses (3–7). BGM and
  /// ambience are streamed on demand.
  Future<void> init({bool preload = true}) async {
    if (_initialized) return;
    await _backend.init();
    final index = jsonDecode(await _loadString(indexPath)) as Map<String, dynamic>;
    final buses = (index['bus_architecture'] as Map).cast<String, dynamic>();
    for (final b in AudioBus.all) {
      _busVolume[b] = ((buses[b] as Map?)?['default_vol'] as num?)?.toDouble() ?? 1.0;
    }
    final bgm = (buses[AudioBus.bgm] as Map?) ?? const {};
    _duckOnStinger = (bgm['duck_on_stinger'] as num?)?.toDouble() ?? 0.22;
    _duckOnBossRoar = (bgm['duck_on_boss_roar'] as num?)?.toDouble() ?? 0.42;
    for (final c in (index['categories'] as List).cast<Map<String, dynamic>>()) {
      final m = jsonDecode(await _loadString(c['manifest'] as String)) as Map<String, dynamic>;
      for (final e in (m['entries'] as List).cast<Map<String, dynamic>>()) {
        final entry = AudioAssetEntry.fromJson(e);
        if (_entries.containsKey(entry.id)) {
          throw StateError('duplicate audio id ${entry.id}');
        }
        _entries[entry.id] = entry;
      }
    }
    final s = _settings.read();
    _musicMuted = s.music;
    _sfxMuted = s.sfx;
    _initialized = true;
    if (preload) {
      await Future.wait([
        for (final e in _entries.values)
          if (!e.streaming) _clip(e.id),
      ]);
    }
  }

  Future<void> dispose() async {
    for (final c in _clips.values) {
      await _backend.unload(c);
    }
    _clips.clear();
    _voiceBus.clear();
    _combatVoices.clear();
    _bgmVoice = _ambienceVoice = _engineVoice = null;
    _bgmId = _ambienceId = null;
    _initialized = false;
    await _backend.dispose();
  }

  /// App backgrounded / resumed: pause every live voice.
  void setPaused(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    for (final v in _voiceBus.keys.toList()) {
      _backend.setPaused(v, paused);
    }
  }

  // ---------------------------------------------------------------- music

  Future<void> playBgm(String id, {int crossfadeMs = 900}) async {
    if (_bgmId == id && _bgmVoice != null && _backend.isPlaying(_bgmVoice!)) return;
    final e = _require(id);
    final clip = await _clip(id);
    final old = _bgmVoice;
    final fade = Duration(milliseconds: crossfadeMs);
    final target = _volumeFor(e);
    final v = _backend.play(clip, volume: crossfadeMs > 0 ? 0 : target, loop: true);
    _track(v, AudioBus.bgm, e.volume);
    if (crossfadeMs > 0) _backend.fadeVolume(v, target, fade);
    if (_lowPass) {
      _backend.setLowPass(clip, enabled: true, cutoffHz: _lowPassHz, ramp: Duration.zero);
    }
    if (old != null) {
      _backend.fadeVolume(old, 0, fade);
      _backend.scheduleStop(old, fade);
      _untrack(old);
    }
    _bgmVoice = v;
    _bgmId = id;
  }

  Future<void> stopBgm({int fadeMs = 600}) async {
    final v = _bgmVoice;
    if (v == null) return;
    _backend.fadeVolume(v, 0, Duration(milliseconds: fadeMs));
    _backend.scheduleStop(v, Duration(milliseconds: fadeMs));
    _untrack(v);
    _bgmVoice = null;
    _bgmId = null;
  }

  /// One-shot stinger: ducks the BGM to `duck_on_stinger` and restores it
  /// smoothly when the stinger ends.
  Future<void> playStinger(String id) async {
    final e = _require(id);
    final clip = await _clip(id);
    final v = _backend.play(clip, volume: _volumeFor(e));
    _track(v, e.bus, e.volume);
    _duck(_duckOnStinger, clip.length);
  }

  void _duck(double level, Duration hold) {
    final token = ++_duckToken;
    _bgmDuck = level;
    _applyBgmVolume(const Duration(milliseconds: 180));
    _schedule(hold, () {
      if (token != _duckToken) return; // a newer duck owns the BGM level
      _bgmDuck = 1;
      _applyBgmVolume(const Duration(milliseconds: 650));
    });
  }

  double get bgmDuckLevel => _bgmDuck;

  void _applyBgmVolume(Duration fade) {
    final v = _bgmVoice;
    final id = _bgmId;
    if (v == null || id == null) return;
    _backend.fadeVolume(v, _volumeFor(_entries[id]!), fade);
  }

  // ------------------------------------------------------------- ambience

  Future<void> playAmbienceBase(String id) async {
    if (_ambienceId == id && _ambienceVoice != null) return;
    final e = _require(id);
    final clip = await _clip(id);
    final old = _ambienceVoice;
    final v = _backend.play(clip, volume: 0, loop: true);
    _track(v, AudioBus.ambience, e.volume);
    _backend.fadeVolume(v, _volumeFor(e), const Duration(milliseconds: 1200));
    if (old != null) {
      _backend.fadeVolume(old, 0, const Duration(milliseconds: 1200));
      _backend.scheduleStop(old, const Duration(milliseconds: 1200));
      _untrack(old);
    }
    _ambienceVoice = v;
    _ambienceId = id;
  }

  /// Positional loop (structure ambience, creature idle). Returns the voice.
  Future<int> playSpatialLoop(String id, {required double x, required double y, required double z}) async {
    final e = _require(id);
    final clip = await _clip(id);
    final v = _backend.play3d(clip, x, y, z, volume: _volumeFor(e), loop: true);
    _track(v, e.bus, e.volume);
    return v;
  }

  void moveVoice(int voice, double x, double y, double z) => _backend.setPosition(voice, x, y, z);

  void stopVoice(int voice, {int fadeMs = 250}) {
    _backend.fadeVolume(voice, 0, Duration(milliseconds: fadeMs));
    _backend.scheduleStop(voice, Duration(milliseconds: fadeMs));
    _untrack(voice);
  }

  // --------------------------------------------------------------- engine

  Future<void> startEngineLoop(String engineAudioId) async {
    final e = _require(engineAudioId);
    final clip = await _clip(engineAudioId);
    final old = _engineVoice;
    if (old != null) stopVoice(old, fadeMs: 300);
    final v = _backend.play(clip, volume: _volumeFor(e), loop: true, pitch: engineMinPitch);
    _track(v, AudioBus.engines, e.volume);
    _engineVoice = v;
  }

  /// Maps speed 0..1 to engine pitch 0.75..1.65 (clamped).
  static double enginePitchFor(double speedRatio01) =>
      engineMinPitch + (engineMaxPitch - engineMinPitch) * speedRatio01.clamp(0.0, 1.0);

  void updateEngineSpeed(double speedRatio01) {
    final v = _engineVoice;
    if (v != null) _backend.setPitch(v, enginePitchFor(speedRatio01));
  }

  void stopEngineLoop() {
    final v = _engineVoice;
    if (v != null) stopVoice(v, fadeMs: 300);
    _engineVoice = null;
  }

  // ------------------------------------------------------------------ sfx

  /// Plays any one-shot by id on its manifest bus. [jitterPercent] adds
  /// ±random pitch variation (Engineering Rules §3.3: 5–6 % on rapid SFX).
  Future<int?> playSfx(String id, {double? pitchMultiplier, double jitterPercent = 0.0}) async {
    final e = _require(id);
    if (_sfxMuted && e.bus != AudioBus.bgm) return null;
    final clip = await _clip(id);
    var pitch = pitchMultiplier ?? 1.0;
    if (jitterPercent > 0) pitch *= 1 + (_random.nextDouble() * 2 - 1) * jitterPercent / 100;
    _reserveVoiceFor(e.bus);
    final v = _backend.play(clip, volume: _volumeFor(e), loop: e.loop, pitch: pitch);
    _track(v, e.bus, e.volume);
    return v;
  }

  Future<int?> playSpatialSfx(
    String id, {
    required double x,
    required double y,
    required double z,
    bool duckBgm = false,
  }) async {
    final e = _require(id);
    if (_sfxMuted) return null;
    final clip = await _clip(id);
    _reserveVoiceFor(e.bus);
    final v = _backend.play3d(clip, x, y, z, volume: _volumeFor(e), loop: e.loop);
    _track(v, e.bus, e.volume);
    if (duckBgm) _duck(_duckOnBossRoar, clip.length);
    return v;
  }

  /// Semitone escalation for chained boost gates / proximity skims:
  /// pitch = 2^(min(combo, 8) / 12).
  static double comboPitch(int comboCount) => math.pow(2.0, math.min(math.max(comboCount, 0), 8) / 12.0).toDouble();

  Future<int?> playComboChime(String id, int comboCount) => playSfx(id, pitchMultiplier: comboPitch(comboCount));

  // ------------------------------------------------------- filters & 3D

  /// 650 Hz underwater muffle on the BGM (Sonar Disruptor, darkness
  /// volumes, hull < 25 %).
  void setUnderwaterLowPass({required bool enabled, double cutoffHz = 650.0, int rampMs = 200}) {
    _lowPass = enabled;
    _lowPassHz = cutoffHz;
    final id = _bgmId;
    final clip = id == null ? null : _clips[id];
    if (clip != null) {
      _backend.setLowPass(clip, enabled: enabled, cutoffHz: cutoffHz, ramp: Duration(milliseconds: rampMs));
    }
  }

  bool get underwaterLowPass => _lowPass;

  void updateListenerPosition(double x, double y, double z) => _backend.setListener(x, y, z);

  // ---------------------------------------------------------------- mute

  Future<void> setMuted({bool? musicMuted, bool? sfxMuted}) async {
    _musicMuted = musicMuted ?? _musicMuted;
    _sfxMuted = sfxMuted ?? _sfxMuted;
    await _settings.write(music: _musicMuted, sfx: _sfxMuted);
    for (final entry in _voiceBus.entries.toList()) {
      final base = _voiceBaseVolume[entry.key] ?? 1;
      _backend.setVolume(entry.key, _mix(entry.value, base));
    }
    if (_bgmVoice != null && _bgmId != null) {
      _backend.setVolume(_bgmVoice!, _volumeFor(_entries[_bgmId]!));
    }
  }

  // -------------------------------------------------------------- helpers

  AudioAssetEntry _require(String id) {
    final e = _entries[id];
    if (e == null) throw ArgumentError.value(id, 'id', 'unknown audio id');
    return e;
  }

  Future<AudioClip> _clip(String id) {
    final c = _clips[id];
    if (c != null) return Future.value(c);
    return _loading.putIfAbsent(id, () async {
      final e = _entries[id]!;
      final clip = await _backend.load(e.path, stream: e.streaming);
      _clips[id] = clip;
      _loading.remove(id);
      return clip;
    });
  }

  double _mix(String bus, double entryVolume) {
    final muted = bus == AudioBus.bgm ? _musicMuted : _sfxMuted;
    if (muted) return 0;
    final duck = bus == AudioBus.bgm ? _bgmDuck : 1.0;
    return (busVolume(bus) * entryVolume * duck).clamp(0.0, 1.0);
  }

  double _volumeFor(AudioAssetEntry e) => _mix(e.bus, e.volume);

  void _track(int voice, String bus, double entryVolume) {
    _voiceBus[voice] = bus;
    _voiceBaseVolume[voice] = entryVolume;
    if (bus == AudioBus.combat) _combatVoices.add(voice);
  }

  void _untrack(int voice) {
    _voiceBus.remove(voice);
    _voiceBaseVolume.remove(voice);
    _combatVoices.remove(voice);
  }

  /// Hard cap of 16 simultaneous combat voices: the oldest is stolen.
  void _reserveVoiceFor(String bus) {
    if (bus != AudioBus.combat) return;
    _combatVoices.removeWhere((v) {
      final dead = !_backend.isPlaying(v);
      if (dead) {
        _voiceBus.remove(v);
        _voiceBaseVolume.remove(v);
      }
      return dead;
    });
    while (_combatVoices.length >= maxCombatVoices) {
      final oldest = _combatVoices.removeAt(0);
      _backend.stop(oldest);
      _voiceBus.remove(oldest);
      _voiceBaseVolume.remove(oldest);
    }
  }
}
