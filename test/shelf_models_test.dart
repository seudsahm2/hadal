import 'dart:io';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/powerup_fx.dart';
import 'package:hadal/features/descent/render/pickup_relic.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';

void main() {
  test(
    'Sunlit equipment models are drawable from race camera angles',
    () async {
      final rec = PictureRecorder();
      final cv = Canvas(rec)..drawColor(const Color(0xff10374d), BlendMode.src);
      for (final item in PowerUp.values) {
        await ShipModel.loadAsset(PowerUpFx.asset(item, PowerUpPart.core));
        final icon = PickupRelic.icon(item);
        expect(icon, isNotNull);
        final bytes = await icon!.toByteData();
        expect(
          bytes!.buffer.asUint8List().where((b) => b > 0).length,
          greaterThan(500),
        );
        for (var j = 0; j < 3; j++) {
          cv.save();
          cv.translate(80 + 160.0 * item.index, 80 + j * 160.0);
          PickupRelic.render(cv, item, j - 1.0);
          cv.restore();
        }
      }
      final image = await rec.endRecording().toImage(1280, 480);
      final bytes = await image.toByteData(format: ImageByteFormat.png);
      Directory('build/descent_snapshots').createSync(recursive: true);
      File(
        'build/descent_snapshots/shelf_models.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
    },
  );
}
