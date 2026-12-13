import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';

/// Hull tint for the legacy textured jet; v3 hulls carry their own baked
/// paint, so this is neutral.
int shipHullColor(ShipId id) => 0xFFFFFFFF;

/// Baked LOD of a ship's v3 hull (tools/bake_ship_lods.py): `far` ~2.3k
/// verts (small on screen), `race` ~6.6k (near the camera), `show` ~16k.
String shipModelAsset(ShipId id, {bool showcase = false, bool far = false}) {
  final lod = showcase ? 'show' : (far ? 'far' : 'race');
  return 'assets/models/ships_lod/${ShipSpec.of(id).modelId}.$lod.glb';
}

/// A live, turning 3D hull for menus (garage, home). Falls back to [fallback]
/// until the model is loaded.
class ShipModelView extends StatefulWidget {
  const ShipModelView({
    super.key,
    required this.ship,
    required this.accent,
    this.locked = false,
    this.spin = true,
    this.boosting = false,
    this.fallback,
  });

  final ShipSpec ship;
  final Color accent;
  final bool locked;
  final bool spin;
  final bool boosting;
  final Widget? fallback;

  @override
  State<ShipModelView> createState() => _ShipModelViewState();
}

class _ShipModelViewState extends State<ShipModelView>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _time = ValueNotifier(0);
  ShipModel? _model;

  void _loadModel() {
    final asset = shipModelAsset(widget.ship.id, showcase: true);
    _model = ShipModel.cached(asset);
    if (_model != null) return;
    ShipModel.loadAsset(asset).then((m) {
      if (mounted && shipModelAsset(widget.ship.id, showcase: true) == asset) setState(() => _model = m);
    }, onError: (Object _) {});
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    _loadModel();
    if (widget.spin) _ticker.start();
  }

  @override
  void didUpdateWidget(ShipModelView old) {
    super.didUpdateWidget(old);
    if (old.ship.id != widget.ship.id) _loadModel();
    if (widget.spin && !_ticker.isActive) _ticker.start();
    if (!widget.spin && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _model;
    if (m == null) return widget.fallback ?? const SizedBox.shrink();
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ShipPainter(
          m,
          _time,
          widget.ship,
          widget.accent,
          widget.locked,
          widget.boosting,
        ),
      ),
    );
  }
}

class _ShipPainter extends CustomPainter {
  _ShipPainter(
    this.model,
    this.time,
    this.ship,
    this.accent,
    this.locked,
    this.boosting,
  ) : super(repaint: time);

  final ShipModel model;
  final ValueNotifier<double> time;
  final ShipSpec ship;
  final Color accent;
  final bool locked;
  final bool boosting;

  @override
  void paint(Canvas canvas, Size size) =>
      paintShip(canvas, size, model, ship, accent, t: time.value, locked: locked, boosting: boosting);

  @override
  bool shouldRepaint(_ShipPainter old) =>
      old.ship != ship ||
      old.accent != accent ||
      old.locked != locked ||
      old.boosting != boosting;
}

final ModelCam _cam = ModelCam();
final ShipPose _pose = ShipPose();
final ShipLook _look = ShipLook();

/// Draws a v3 hull the way the menus show it (also used to render the ship
/// portraits in assets/images/ship_*.png). [yaw] overrides the slow turn.
void paintShip(Canvas canvas, Size size, ShipModel model, ShipSpec ship, Color accent,
    {double t = 0, bool locked = false, bool boosting = false, double? yaw, bool bob = true}) {
  if (size.isEmpty) return;
  // Camera behind-above, slightly to the side; ship turns slowly in place.
  const dist = 17.0, camH = 5.2;
  final focal = math.min(size.width * 1.5, size.height * 2.6);
  _cam
    ..x = 0
    ..y = -dist
    ..h = camH
    ..focal = focal
    ..cx = size.width / 2
    ..horizon = size.height * 0.55 - (camH - 0.6) * focal / dist
    ..near = 1;
  _pose
    ..x = 0
    ..y = 0
    ..h = 0
    ..yaw = yaw ?? 2.35 + t * 0.45
    ..pitch = 0.06 + (bob ? math.sin(t * 1.3) * 0.03 : 0)
    ..roll = bob ? math.sin(t * 0.9) * 0.12 : 0
    ..scale = 1
    ..time = t
    ..boosting = boosting
    ..firing = false;
  _look
    ..accent = accent.toARGB32()
    ..hull = shipHullColor(ship.id)
    ..alpha = 1
    ..flash = 0
    ..fogT = 0
    ..silhouette = locked;
  canvas.save();
  if (bob) canvas.translate(0, math.sin(t * 1.6) * size.height * 0.015);
  model.draw(canvas, _cam, _pose, _look);
  canvas.restore();
}
