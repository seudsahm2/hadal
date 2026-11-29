import 'dart:ui' as ui;

/// Precompiled GLSL `FragmentProgram` cache (`HADAL Engineering Rules` §1.3).
///
/// Loads all `.frag` shaders **once** during `HadalGame.onLoad()` so Impeller
/// precompiles them ahead of time with zero mid-match shader stutter.
class HadalShaderCache {
  ui.FragmentProgram? spotlightProgram;
  ui.FragmentProgram? sonarRippleProgram;
  ui.FragmentProgram? siltCloudProgram;
  ui.FragmentProgram? faultLineProgram;

  bool get hasSpotlight => spotlightProgram != null;
  bool get allLoaded =>
      spotlightProgram != null &&
      sonarRippleProgram != null &&
      siltCloudProgram != null &&
      faultLineProgram != null;

  Future<void> preloadAll() async {
    spotlightProgram = await _tryLoad('shaders/spotlight_cone.frag');
    sonarRippleProgram = await _tryLoad('shaders/sonar_ripple.frag');
    siltCloudProgram = await _tryLoad('shaders/silt_cloud.frag');
    faultLineProgram = await _tryLoad('shaders/fault_line.frag');
  }

  Future<ui.FragmentProgram?> _tryLoad(String assetKey) async {
    try {
      return await ui.FragmentProgram.fromAsset(assetKey);
    } catch (_) {
      // Headless unit tests without an active asset bundle fall back cleanly.
      return null;
    }
  }
}
