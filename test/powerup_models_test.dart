import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/render/powerup_fx.dart';
import 'package:hadal/features/descent/render/ship_model.dart';
import 'package:hadal/features/descent/sim/race_entities.dart';

/// Phase V3-3 part 3 gate: every baked power-up part exists, loads in the
/// real renderer, stays inside the per-part budget and carries its bounds.
/// Writes a preview sheet to build/powerup_previews/.
void main() {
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

  for (final p in PowerUp.values) {
    test('${p.label} parts load and fit the budget', () async {
      expect(PowerUpFx.parts[p], contains(PowerUpPart.capsule), reason: 'every power-up has a track capsule');
      for (final part in PowerUpFx.parts[p]!) {
        final f = File(PowerUpFx.asset(p, part));
        expect(f.existsSync(), isTrue, reason: f.path);
        final bytes = f.readAsBytesSync();
        final j = glbJson(bytes);
        expect(instancedVerts(j), lessThan(4500), reason: '${f.path} too heavy');
        expect(j['textures'], isNull, reason: 'paint is baked to vertex colour');
        final m = await ShipModel.parse(bytes);
        expect(m.radius, greaterThan(0.2));
      }
    });
  }

  test('preview sheet', () async {
    final all = [for (final e in PowerUpFx.parts.entries) for (final part in e.value) (e.key, part)];
    const cw = 300.0, ch = 260.0, cols = 6;
    final rows = (all.length + cols - 1) ~/ cols;
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    canvas.drawRect(ui.Rect.fromLTWH(0, 0, cw * cols, ch * rows), ui.Paint()..color = const ui.Color(0xFF0A2A3A));
    final cam = ModelCam();
    for (var i = 0; i < all.length; i++) {
      final (p, part) = all[i];
      final m = await ShipModel.parse(File(PowerUpFx.asset(p, part)).readAsBytesSync());
      final ox = (i % cols) * cw, oy = (i ~/ cols) * ch;
      canvas.save();
      canvas.clipRect(ui.Rect.fromLTWH(ox, oy, cw, ch));
      const dist = 100.0, camH = 30.0;
      cam
        ..x = 0
        ..y = -dist
        ..h = camH
        ..focal = cw * 1.1
        ..cx = ox + cw / 2
        ..horizon = oy + ch * 0.5 - camH * cw * 1.1 / dist
        ..near = 1;
      PowerUpFx.draw(canvas, cam, m, x: 0, y: 0, h: 0, radius: 40, yaw: 2.4, pitch: 0.05);
      canvas.restore();
    }
    final img = await rec.endRecording().toImage((cw * cols).toInt(), (ch * rows).toInt());
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('build/powerup_previews')..createSync(recursive: true);
    File('${dir.path}/sheet.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
