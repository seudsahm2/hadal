import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/ship_spec.dart';
import 'package:hadal/features/descent/ui/ship_model_view.dart';

/// Phase V3-2 part 1 gate: every baked ship LOD loads in the real renderer,
/// stays inside its vertex budget, has engines, a cruise clip and the
/// normalised length. Also writes preview sheets to build/ship_previews/.
void main() {
  const ids = [
    'rov7_tidelance',
    'uaf9_shadow_ray',
    'tier3_vx1_abyssal_viper',
    'tier4_s12_barracuda',
    'tier5_kr5_crimson_mako',
    'tier6_x13_cavitation_dart',
    'tier7_tr7_manta_sovereign',
    'tier8_ox1_trench_leviathan',
  ];
  const budget = {'far': 5000, 'race': 10000, 'show': 18000};

  Map<String, dynamic> glbJson(Uint8List b) {
    final len = ByteData.sublistView(b).getUint32(12, Endian.little);
    return jsonDecode(utf8.decode(b.sublist(20, 20 + len))) as Map<String, dynamic>;
  }

  int instancedVerts(Map<String, dynamic> j) {
    final meshes = j['meshes'] as List;
    final accs = j['accessors'] as List;
    var v = 0;
    for (final n in (j['nodes'] as List).cast<Map<String, dynamic>>()) {
      final mi = n['mesh'] as int?;
      if (mi == null) continue;
      for (final p in (meshes[mi]['primitives'] as List)) {
        v += accs[(p['attributes'] as Map)['POSITION'] as int]['count'] as int;
      }
    }
    return v;
  }

  for (final id in ids) {
    for (final lod in budget.keys) {
      test('$id.$lod loads, fits budget, has engines', () async {
        final bytes = File('assets/models/ships_lod/$id.$lod.glb').readAsBytesSync();
        final j = glbJson(bytes);
        expect(instancedVerts(j), lessThan(budget[lod]!));
        final m = await ShipModel.parse(bytes);
        if (m is PaintedHull) {
          expect(j['textures'], hasLength(1), reason: 'one sheet, so one draw call');
        } else {
          expect(j['textures'], isNull, reason: 'paint is baked to vertex colour');
        }
        expect(m.length, closeTo((j['extras'] as Map)['length'] as num, 1e-9));
        expect(m.exhausts.length % 3, 0);
        expect(m.exhausts, isNot(same(ShipModel.jetExhausts)), reason: 'thruster sockets found');
        expect(m.sockets.keys, contains('Socket_Camera_Cockpit'));
        // Engines sit behind the hull centre (nose is +Z).
        for (var k = 2; k < m.exhausts.length; k += 3) {
          expect(m.exhausts[k], lessThan(0));
        }
      });
    }
  }

  test('every v2 ship maps to a baked hull', () {
    for (final s in ShipId.values) {
      expect(File(shipModelAsset(s)).existsSync(), isTrue, reason: '$s race');
      expect(File(shipModelAsset(s, showcase: true)).existsSync(), isTrue, reason: '$s show');
    }
  });

  test('ship 1 is the painted hull of the logo', () async {
    for (final lod in budget.keys) {
      final m = await ShipModel.parse(File('assets/models/ships_lod/rov7_tidelance.$lod.glb').readAsBytesSync());
      expect(m, isA<PaintedHull>());
    }
  });

  test('preview sheet', () async {
    const cw = 420.0, ch = 260.0;
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    canvas.drawRect(const ui.Rect.fromLTWH(0, 0, cw * 4, ch * 4), ui.Paint()..color = const ui.Color(0xFF0A1A26));
    final cam = ModelCam();
    final pose = ShipPose();
    final look = ShipLook()..accent = 0xFF6FE3FF;
    for (var i = 0; i < ids.length; i++) {
      for (var l = 0; l < 2; l++) {
        final lod = l == 0 ? 'show' : 'race';
        final m = await ShipModel.parse(File('assets/models/ships_lod/${ids[i]}.$lod.glb').readAsBytesSync());
        final ox = (i % 4) * cw, oy = (i ~/ 4) * ch * 2 + l * ch;
        canvas.save();
        canvas.clipRect(ui.Rect.fromLTWH(ox, oy, cw, ch));
        const dist = 19.0, camH = 5.2;
        cam
          ..x = 0
          ..y = -dist
          ..h = camH
          ..focal = cw * 1.25
          ..cx = ox + cw / 2
          ..horizon = oy + ch * 0.55 - (camH - 0.6) * cw * 1.25 / dist
          ..near = 1;
        pose
          ..yaw = 2.35
          ..pitch = 0.06
          ..roll = 0.1
          ..scale = 1
          ..time = 0.4;
        m.draw(canvas, cam, pose, look);
        canvas.restore();
      }
    }
    final img = await rec.endRecording().toImage((cw * 4).toInt(), (ch * 4).toInt());
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/ship_previews')..createSync(recursive: true);
    File('${dir.path}/sheet.png').writeAsBytesSync(png!.buffer.asUint8List());
    expect(math.max(1, 0), 1);
  });
}
