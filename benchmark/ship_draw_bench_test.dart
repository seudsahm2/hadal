import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/ship_model.dart';

/// Not a gate: CPU cost of one race-LOD ship draw (lighting + sort).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('ship draw cost', () async {
    final m = await ShipModel.parse(File('assets/models/ships_lod/tier4_s12_barracuda.race.glb').readAsBytesSync());
    final cam = ModelCam()
      ..y = -120
      ..h = 30
      ..focal = 600
      ..cx = 400
      ..horizon = 200
      ..near = 1;
    final pose = ShipPose()..scale = 7;
    final look = ShipLook();
    double bench() {
      final sw = Stopwatch()..start();
      for (var i = 0; i < 400; i++) {
        final rec = ui.PictureRecorder();
        pose
          ..yaw = i * 0.01
          ..time = i / 60;
        m.draw(ui.Canvas(rec), cam, pose, look);
        rec.endRecording().dispose();
      }
      return sw.elapsedMicroseconds / 400 / 1000;
    }

    bench();
    final t = bench();
    // ignore: avoid_print
    print('\nrace LOD draw: ${t.toStringAsFixed(3)} ms');
  });
}
