import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/ship_model.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('glTF hull loads, animates and renders from several angles', () async {
    final m = await ShipModel.load();
    const w = 1200.0, h = 520.0;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(const ui.Rect.fromLTWH(0, 0, w, h), ui.Paint()..color = const ui.Color(0xFF0B2A3C));
    final cam = ModelCam()
      ..focal = 420
      ..near = 2;
    final views = <(double yaw, double roll, bool boost, bool fire)>[
      (0, 0, false, false), // chase view
      (0.35, 0.5, true, false), // banking right, boosting
      (-0.3, -0.45, false, true), // banking left, firing
      (1.9, 0.1, false, false), // garage 3/4 front
    ];
    var drawn = 0;
    for (var i = 0; i < views.length; i++) {
      final v = views[i];
      final ox = 150.0 + i * 300;
      cam
        ..x = 0
        ..y = -15
        ..h = 6.5
        ..cx = ox
        ..horizon = 120;
      final pose = ShipPose()
        ..yaw = v.$1
        ..roll = v.$2
        ..pitch = 0.05
        ..scale = 1
        ..time = 0.7
        ..boosting = v.$3
        ..firing = v.$4;
      final look = ShipLook()
        ..accent = [0xFF6FE3FF, 0xFFFF7A59, 0xFFB18CFF, 0xFFFFD166][i]
        ..hull = [0xFFC8D4E0, 0xFFD0534A, 0xFF9B7BE0, 0xFFE8C060][i];
      if (m.draw(c, cam, pose, look)) drawn++;
    }
    expect(drawn, 4);
    final img = rec.endRecording().toImageSync(w.toInt(), h.toInt());
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/descent_snapshots').createSync(recursive: true);
    File('build/descent_snapshots/ship_model.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
