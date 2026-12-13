import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';
import 'package:hadal/features/descent/render/descent_game.dart';

/// The v3 underwater lens (shaders/hadal_underwater_optics.frag) over the
/// race: fluid refraction, dive-lens chromatic aberration (stronger at boost
/// speed), screen-space caustic wash, Beer-Lambert biome absorption +
/// vignette, and speed shear streaks. Fed per frame from the game (biome
/// preset at the camera, boost state). Impeller only - elsewhere the race
/// renders without it.
class UnderwaterLens extends StatefulWidget {
  const UnderwaterLens({super.key, required this.game, required this.child});
  final DescentGame game;
  final Widget child;

  /// Full-screen shader lens: OFF. It re-sampled the whole screen every
  /// frame and the race stuttered on a mid-range phone; the game paints the
  /// cheap part of the same look itself (DescentGame._paintLens). Kept for a
  /// future high-quality graphics setting.
  static bool enabled = false;

  @override
  State<UnderwaterLens> createState() => _UnderwaterLensState();
}

class _UnderwaterLensState extends State<UnderwaterLens> with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _program;
  static ui.Image? _caustics;
  ui.FragmentShader? _shader;
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    if (UnderwaterLens.enabled && ui.ImageFilter.isShaderFilterSupported) _load();
  }

  Future<void> _load() async {
    try {
      _program ??= await ui.FragmentProgram.fromAsset('shaders/hadal_underwater_optics.frag');
      if (_caustics == null) {
        final data = await rootBundle.load('assets/ocean_water/lens_caustics.png');
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        _caustics = (await codec.getNextFrame()).image;
      }
      if (!mounted) return;
      setState(() => _shader = _program!.fragmentShader()..setImageSampler(1, _caustics!));
      _ticker.start();
    } catch (_) {
      // No lens (shader unavailable): the race still renders.
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return widget.child;
    return ValueListenableBuilder<double>(
      valueListenable: _time,
      child: widget.child,
      builder: (context, t, child) {
        if (!UnderwaterLens.enabled) return child!;
        final g = widget.game;
        final ui.ImageFilter filter;
        try {
          final p = g.waterPreset;
          // Floats: 0-1 uResolution (engine), 2 uTime, 3 uSpeedNorm,
          // 4 uDepthNorm, 5 uHeatShimmer, 6-8 uBiomeTint.
          shader
            ..setFloat(2, t)
            ..setFloat(3, g.lensSpeed)
            ..setFloat(4, p.depth)
            ..setFloat(5, p.heat)
            ..setFloat(6, p.r)
            ..setFloat(7, p.g)
            ..setFloat(8, p.b);
          filter = ui.ImageFilter.shader(shader);
        } catch (_) {
          // Never let the lens take the race down.
          UnderwaterLens.enabled = false;
          return child!;
        }
        return ImageFiltered(imageFilter: filter, child: child);
      },
    );
  }
}
