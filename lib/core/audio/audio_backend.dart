/// Thin, swappable audio backend (HADAL Engineering Rules §4 / Plan V3-1 §4).
///
/// [SoLoudAudioManager] talks only to this interface, so unit tests run on
/// headless CI with [FakeAudioBackend] and production uses the native
/// `flutter_soloud` implementation in `soloud_backend.dart`.
library;

/// A loaded sound (decoded in RAM or streamed from disk).
class AudioClip {
  AudioClip(this.path, this.length, {this.native});
  final String path;
  final Duration length;

  /// Backend-specific handle (e.g. a SoLoud `AudioSource`).
  final Object? native;
}

abstract class AudioBackend {
  Future<void> init();
  Future<void> dispose();

  /// Loads an asset. [stream] keeps it compressed on disk (BGM / ambience).
  Future<AudioClip> load(String assetPath, {required bool stream});
  Future<void> unload(AudioClip clip);

  /// Starts a 2D voice and returns its handle.
  int play(AudioClip clip, {required double volume, bool loop = false, double pitch = 1});

  /// Starts a positional voice with inverse-distance attenuation.
  int play3d(
    AudioClip clip,
    double x,
    double y,
    double z, {
    required double volume,
    bool loop = false,
    double pitch = 1,
    double minDistance = 18,
    double maxDistance = 140,
  });

  void setVolume(int voice, double volume);
  void fadeVolume(int voice, double to, Duration time);
  void setPitch(int voice, double pitch);
  void setPosition(int voice, double x, double y, double z);
  void stop(int voice);
  void scheduleStop(int voice, Duration after);
  bool isPlaying(int voice);
  void setListener(double x, double y, double z);
  void setPaused(int voice, bool paused);

  /// Low-pass filter on every voice of [clip] (underwater muffling).
  void setLowPass(AudioClip clip, {required bool enabled, required double cutoffHz, required Duration ramp});
}

/// In-memory backend recording every call; used by unit tests.
class FakeAudioBackend implements AudioBackend {
  final Map<int, FakeVoice> voices = {};
  final List<String> log = [];
  final Map<String, ({bool enabled, double cutoffHz})> lowPass = {};
  ({double x, double y, double z})? listener;
  int _next = 1;
  bool initialized = false;

  /// Length reported for loaded clips (ms) — override per path if needed.
  Duration Function(String path) lengthOf = (_) => const Duration(milliseconds: 1500);

  @override
  Future<void> init() async => initialized = true;

  @override
  Future<void> dispose() async {
    voices.clear();
    initialized = false;
  }

  @override
  Future<AudioClip> load(String assetPath, {required bool stream}) async {
    log.add('load:$assetPath:${stream ? 'stream' : 'ram'}');
    return AudioClip(assetPath, lengthOf(assetPath));
  }

  @override
  Future<void> unload(AudioClip clip) async => log.add('unload:${clip.path}');

  @override
  int play(AudioClip clip, {required double volume, bool loop = false, double pitch = 1}) {
    final id = _next++;
    voices[id] = FakeVoice(clip.path, volume, pitch, loop);
    log.add('play:${clip.path}');
    return id;
  }

  @override
  int play3d(
    AudioClip clip,
    double x,
    double y,
    double z, {
    required double volume,
    bool loop = false,
    double pitch = 1,
    double minDistance = 18,
    double maxDistance = 140,
  }) {
    final id = play(clip, volume: volume, loop: loop, pitch: pitch);
    voices[id]!.position = (x: x, y: y, z: z);
    return id;
  }

  @override
  void setVolume(int voice, double volume) => voices[voice]?.volume = volume;

  @override
  void fadeVolume(int voice, double to, Duration time) {
    final v = voices[voice];
    if (v == null) return;
    v.volume = to;
    v.lastFadeMs = time.inMilliseconds;
  }

  @override
  void setPitch(int voice, double pitch) => voices[voice]?.pitch = pitch;

  @override
  void setPosition(int voice, double x, double y, double z) => voices[voice]?.position = (x: x, y: y, z: z);

  @override
  void stop(int voice) {
    if (voices.remove(voice) != null) log.add('stop:$voice');
  }

  @override
  void scheduleStop(int voice, Duration after) => voices[voice]?.stopAfterMs = after.inMilliseconds;

  @override
  bool isPlaying(int voice) => voices.containsKey(voice);

  @override
  void setListener(double x, double y, double z) => listener = (x: x, y: y, z: z);

  @override
  void setPaused(int voice, bool paused) => voices[voice]?.paused = paused;

  @override
  void setLowPass(AudioClip clip, {required bool enabled, required double cutoffHz, required Duration ramp}) =>
      lowPass[clip.path] = (enabled: enabled, cutoffHz: cutoffHz);
}

class FakeVoice {
  FakeVoice(this.path, this.volume, this.pitch, this.loop);
  final String path;
  double volume;
  double pitch;
  final bool loop;
  int? lastFadeMs;
  int? stopAfterMs;
  bool paused = false;
  ({double x, double y, double z})? position;
}
