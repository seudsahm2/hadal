import 'package:flutter/foundation.dart';
import 'package:flutter_soloud/flutter_soloud.dart';
import 'package:hadal/core/audio/audio_backend.dart';

/// Production [AudioBackend] on `flutter_soloud` (native C++ mixer: gapless
/// OGG loops, per-voice pitch, 3D attenuation, biquad low-pass).
class SoLoudBackend implements AudioBackend {
  SoLoud get _s => SoLoud.instance;

  // Native start/stop are asynchronous. Order them across rapid app switches.
  Future<void> _deviceChange = Future.value();
  bool _suspended = false;

  Future<void> setSuspended(bool value) {
    _suspended = value;
    return _deviceChange = _deviceChange.then((_) async {
      if (!_s.isInitialized || _suspended != value || kIsWeb) return;
      if (value) {
        await _s.stopAudioDevice(force: true);
      } else {
        await _s.startAudioDevice();
      }
    }).catchError((Object e) {
      debugPrint('Audio device transition failed: $e');
    });
  }

  @override
  Future<void> init() async {
    if (_s.isInitialized) return;
    await _s.init(bufferSize: 1024);
    _s.setMaxActiveVoiceCount(32);
    if (_suspended) await setSuspended(true);
  }

  @override
  Future<void> dispose() async {
    if (_s.isInitialized) _s.deinit();
  }

  @override
  Future<AudioClip> load(String assetPath, {required bool stream}) async {
    final src = await _s.loadAsset(assetPath, mode: stream ? LoadMode.disk : LoadMode.memory);
    return AudioClip(assetPath, _s.getLength(src), native: src);
  }

  @override
  Future<void> unload(AudioClip clip) async {
    final src = clip.native;
    if (src is AudioSource) await _s.disposeSource(src);
  }

  @override
  int play(AudioClip clip, {required double volume, bool loop = false, double pitch = 1}) {
    final h = _s.play(clip.native! as AudioSource, volume: volume, looping: loop);
    if (pitch != 1) _s.setRelativePlaySpeed(h, pitch);
    return h.id;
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
    final h = _s.play3d(clip.native! as AudioSource, x, y, z, volume: volume, looping: loop);
    _s.set3dSourceMinMaxDistance(h, minDistance, maxDistance);
    if (pitch != 1) _s.setRelativePlaySpeed(h, pitch);
    return h.id;
  }

  SoundHandle _h(int v) => SoundHandle(v);

  bool _valid(int v) => _s.isInitialized && _s.getIsValidVoiceHandle(_h(v));

  @override
  void setVolume(int voice, double volume) {
    if (_valid(voice)) _s.setVolume(_h(voice), volume);
  }

  @override
  void fadeVolume(int voice, double to, Duration time) {
    if (_valid(voice)) _s.fadeVolume(_h(voice), to, time);
  }

  @override
  void setPitch(int voice, double pitch) {
    if (_valid(voice)) _s.setRelativePlaySpeed(_h(voice), pitch);
  }

  @override
  void setPosition(int voice, double x, double y, double z) {
    if (_valid(voice)) _s.set3dSourcePosition(_h(voice), x, y, z);
  }

  @override
  void stop(int voice) {
    if (_valid(voice)) _s.stop(_h(voice));
  }

  @override
  void scheduleStop(int voice, Duration after) {
    if (_valid(voice)) _s.scheduleStop(_h(voice), after);
  }

  @override
  bool isPlaying(int voice) => _valid(voice);

  @override
  void setListener(double x, double y, double z) {
    if (_s.isInitialized) _s.set3dListenerPosition(x, y, z);
  }

  @override
  void setPaused(int voice, bool paused) {
    if (_valid(voice)) _s.setPause(_h(voice), paused);
  }

  @override
  void setLowPass(AudioClip clip, {required bool enabled, required double cutoffHz, required Duration ramp}) {
    final src = clip.native;
    if (src is! AudioSource || kIsWeb) return;
    final f = src.filters.biquadResonantFilter;
    if (enabled) {
      if (!f.isActive) f.activate();
      for (final handle in src.handles) {
        if (!_valid(handle.id)) continue;
        f.type(soundHandle: handle).value = 0;
        f.resonance(soundHandle: handle).value = 0.7;
        f.frequency(soundHandle: handle).fadeFilterParameter(to: cutoffHz, time: ramp);
        f.wet(soundHandle: handle).value = 1;
      }
    } else if (f.isActive) {
      for (final handle in src.handles) {
        if (_valid(handle.id)) {
          f.frequency(soundHandle: handle).fadeFilterParameter(to: 16000, time: ramp);
        }
      }
      Future<void>.delayed(ramp, () {
        if (f.isActive) f.deactivate();
      });
    }
  }
}
