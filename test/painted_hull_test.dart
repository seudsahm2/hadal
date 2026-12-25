import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/ship_model.dart';

const _w = 480, _h = 320;

/// Ship 1 carries its light, its mirrors and its drawing order with it
/// (tools/shipyard). These hold the renderer to what the studio promises.
void main() {
  Uint8List file(String lod) =>
      File('assets/models/ships_lod/rov7_tidelance.$lod.glb').readAsBytesSync();

  Map<String, dynamic> document(String lod) {
    final b = file(lod);
    final len = ByteData.sublistView(b).getUint32(12, Endian.little);
    return jsonDecode(utf8.decode(b.sublist(20, 20 + len))) as Map<String, dynamic>;
  }

  /// The hull from 20 units away; [yaw] 0 looks at its stern, pi at its bow.
  Future<Uint8List> picture(ShipModel m, double yaw, {ShipLook? look, ui.Color? water, double time = 0}) async {
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    if (water != null) c.drawColor(water, ui.BlendMode.src);
    final cam = ModelCam()
      ..y = -20
      ..h = 5
      ..focal = 560
      ..cx = _w / 2
      ..horizon = _h / 2 - 5 * 560 / 20
      ..near = 1;
    final pose = ShipPose()
      ..yaw = yaw
      ..scale = 1
      ..time = time;
    expect(m.draw(c, cam, pose, look ?? ShipLook()), isTrue);
    final im = await rec.endRecording().toImage(_w, _h);
    return (await im.toByteData())!.buffer.asUint8List();
  }

  int count(Uint8List p, bool Function(int r, int g, int b) f) {
    var n = 0;
    for (var i = 0; i < p.length; i += 4) {
      if (p[i + 3] == 255 && f(p[i], p[i + 1], p[i + 2])) n++;
    }
    return n;
  }

  bool amber(int r, int g, int b) => r > 215 && g > 120 && g < r - 25 && b < 80;
  bool turquoise(int r, int g, int b) => g > 170 && b > 120 && r < 120;

  for (final lod in ['show', 'race', 'far']) {
    test('$lod: every part is drawn, and only once, from any side', () {
      final j = document(lod);
      final parts = <String>{
        for (final m in (j['meshes'] as List).cast<Map<String, dynamic>>())
          for (final p in (m['primitives'] as List).cast<Map<String, dynamic>>())
            (p['extras'] as Map)['part'] as String,
      };
      final order = ((j['extras'] as Map)['painted'] as Map)['order'];
      List<String> from(Object? o, List<double> eye) {
        if (o is List) return o.cast<String>();
        final either = (o! as Map).containsKey('when');
        final n = ((o as Map)[either ? 'when' : 'cut'] as List).cast<num>();
        final ahead = n[0] * eye[0] + n[1] * eye[1] + n[2] * eye[2] > n[3];
        final a = o[either ? 'then' : 'front'], b = o[either ? 'else' : 'back'];
        return [
          if (!either) ...from(ahead ? b : a, eye),
          ...from(ahead ? a : b, eye),
        ];
      }

      final r = math.Random(3);
      final seen = <String>{};
      for (var i = 0; i < 400; i++) {
        final a = r.nextDouble() * 2 * math.pi, up = r.nextDouble() * 1.6 - .8;
        final d = 9 + r.nextDouble() * 30, c = math.sqrt(1 - up * up);
        final drawn = from(order, [math.sin(a) * c * d, up * d, math.cos(a) * c * d]);
        expect(drawn.toSet(), hasLength(drawn.length), reason: 'twice in $drawn');
        seen.addAll(drawn);
      }
      expect(seen, parts);
    });

    test('$lod: the bow shows glass and fans, the stern hides the glass', () async {
      final m = await ShipModel.parse(file(lod));
      expect(m, isA<PaintedHull>());
      final bow = await picture(m, math.pi - .42), stern = await picture(m, 0);
      printOnFailure('glass ${count(bow, amber)} / ${count(stern, amber)}, rings ${count(bow, turquoise)}');
      expect(count(bow, amber), greaterThan(120));
      expect(count(bow, turquoise), greaterThan(200));
      expect(count(stern, amber), lessThan(count(bow, amber) ~/ 3));
    });

    test('$lod: the fans turn with time', () async {
      final m = await ShipModel.parse(file(lod));
      final a = await picture(m, math.pi - .42), b = await picture(m, math.pi - .42, time: .06);
      var moved = 0;
      for (var i = 0; i < a.length; i += 4) {
        if ((a[i + 1] - b[i + 1]).abs() > 12) moved++;
      }
      expect(moved, inInclusiveRange(20, 6000));
    });
  }

  for (final (view, yaw) in const [('bow', math.pi - .42), ('stern', .5)]) {
    test('$view: sorting reaches what a depth buffer shows', () async {
      final m = await ShipModel.parse(file('show'));
      final mine = await picture(m, yaw, water: const ui.Color(0xFF000000));
      final codec = await ui.instantiateImageCodec(File('test/support/hulls/rov7_$view.png').readAsBytesSync());
      final proof = (await (await codec.getNextFrame()).image.toByteData())!.buffer.asUint8List();
      // Edges are drawn differently by a pixel: only a difference that fills
      // three by three pixels is one.
      final off = Uint8List(_w * _h);
      for (var i = 0; i < off.length; i++) {
        for (var c = 0; c < 3; c++) {
          if ((mine[i * 4 + c] - proof[i * 4 + c]).abs() > 40) off[i] = 1;
        }
      }
      var wrong = 0;
      for (var y = 1; y < _h - 1; y++) {
        for (var x = 1; x < _w - 1; x++) {
          var all = 1;
          for (var k = 0; k < 9; k++) {
            all &= off[(y - 1 + k ~/ 3) * _w + x - 1 + k % 3];
          }
          wrong += all;
        }
      }
      printOnFailure('$wrong pixels');
      expect(wrong, lessThan(40));
    });
  }

  test('a hull still locked is one dark shape', () async {
    final m = await ShipModel.parse(file('show'));
    final open = await picture(m, 2.7), locked = await picture(m, 2.7, look: ShipLook()..silhouette = true);
    expect(count(locked, (r, g, b) => math.max(r, math.max(g, b)) > 44), 0);
    expect(count(locked, (r, g, b) => true), closeTo(count(open, (r, g, b) => true), 60));
  });

  test('deep water takes the colour of the whole hull, lamps included', () async {
    final m = await ShipModel.parse(file('race'));
    final far = await picture(
      m,
      2.7,
      look: ShipLook()
        ..fog = 0xFF104058
        ..fogT = 1,
    );
    expect(
      count(far, (r, g, b) => (r - 0x10).abs() + (g - 0x40).abs() + (b - 0x58).abs() > 6),
      0,
    );
  });

  test('a ship that fades out never shows its inside', () async {
    final m = await ShipModel.parse(file('race'));
    const white = ui.Color(0xFFFFFFFF);
    final full = await picture(m, 2.7, water: white);
    final half = await picture(m, 2.7, water: white, look: ShipLook()..alpha = .5);
    var worst = 0;
    for (var i = 0; i < full.length; i++) {
      worst = math.max(worst, (half[i] - (full[i] + 255) / 2).abs().ceil());
    }
    expect(worst, lessThanOrEqualTo(3));
  });
}
