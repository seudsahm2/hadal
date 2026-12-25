import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/ship_model.dart';

void main() {
  for (final (id, mount) in [
    ('rov7_tidelance', 'Socket_Harpoon_Muzzle'),
    ('uaf9_shadow_ray', 'Socket_MHD_Field'),
  ]) {
    test(
      '$id renders on all three LODs with matching mount and twin screws',
      () async {
        final dir = Directory('build/descent_snapshots')
          ..createSync(recursive: true);
        for (final lod in ['show', 'race', 'far']) {
          final model = await ShipModel.parse(
            File('assets/models/ships_lod/$id.$lod.glb').readAsBytesSync(),
          );
          expect(model.exhausts, hasLength(6));
          expect(model.sockets, contains(mount));
          // The two engines are mirror images of each other.
          expect(model.exhausts[3], closeTo(-model.exhausts[0], 1e-4));
          expect(model.exhausts.sublist(4), [
            closeTo(model.exhausts[1], 1e-4),
            closeTo(model.exhausts[2], 1e-4),
          ]);
          if (id == 'rov7_tidelance') {
            // The harpoon leaves from under the chin, the pilot sits behind
            // the glass and the turbines hang beside the middle of the hull.
            expect(model.sockets[mount]!.last, greaterThan(6));
            expect(model.sockets['Socket_Camera_Cockpit']!.last, inInclusiveRange(4, 6));
            expect(model.exhausts[2], inInclusiveRange(-3, 0));
          } else {
            expect(model.sockets['Socket_Camera_Cockpit']![1], greaterThan(2));
            expect(model.exhausts[2], lessThan(-5.5));
          }
          final portrait = lod == 'show';
          final rec = ui.PictureRecorder();
          final c = ui.Canvas(rec);
          const w = 1080, h = 660;
          if (!portrait) {
            c.drawColor(const ui.Color(0xff102538), ui.BlendMode.src);
          }
          final camera = ModelCam()
            ..x = 0
            ..y = -22
            ..h = portrait ? 11 : 6
            ..focal = 1510
            ..cx = w * .5
            ..near = 1;
          camera.horizon = h * .53 - (camera.h - .2) * camera.focal / 22;
          final pose = ShipPose()
            ..yaw = portrait
                ? 2.35
                : lod == 'far'
                ? 0
                : .59
            ..pitch = portrait ? .12 : 0
            ..roll = portrait ? .04 : 0
            ..scale = 1
            ..time = .6;
          expect(
            model.draw(c, camera, pose, ShipLook()..accent = 0xff52edff),
            isTrue,
          );
          final img = await rec.endRecording().toImage(w, h);
          final bytes = (await img.toByteData(
            format: ui.ImageByteFormat.png,
          ))!.buffer.asUint8List();
          File('${dir.path}/${id}_$lod.png').writeAsBytesSync(bytes);
          img.dispose();
        }
      },
    );
  }
}
