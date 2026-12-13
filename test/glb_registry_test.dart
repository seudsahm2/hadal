import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Phase V3-1 gate: all 44 v3 models are indexed with sockets and animation
/// clips, every bundled runtime GLB exists, and every structure exposes one
/// track entry and one track exit for the modular course assembler.
void main() {
  final reg = jsonDecode(File('assets/models/glb_registry.g.json').readAsStringSync()) as Map<String, dynamic>;
  final models = (reg['models'] as Map).map(
    (k, v) => MapEntry(k as String, (v as List).cast<Map<String, dynamic>>()),
  );

  test('schema v3 with 8 ships, 8 power-ups, 8 creatures, 20 structures', () {
    expect(reg['schema_version'], 3);
    expect(models['ships'], hasLength(8));
    expect(models['powerups'], hasLength(8));
    expect(models['creatures'], hasLength(8));
    expect(models['structures'], hasLength(20));
    expect(reg['totals']['all'], 44);
  });

  test('every model has geometry, sockets and animation clips; ids unique', () {
    final ids = <String>{};
    for (final list in models.values) {
      for (final m in list) {
        expect(ids.add(m['id'] as String), isTrue, reason: 'duplicate ${m['id']}');
        expect((m['stats']['triangles'] as int) > 0, isTrue, reason: '${m['id']} triangles');
        expect(m['sockets'] as List, isNotEmpty, reason: '${m['id']} sockets');
        expect(m['animations'] as List, isNotEmpty, reason: '${m['id']} animations');
        for (final s in (m['sockets'] as List).cast<Map<String, dynamic>>()) {
          expect((s['name'] as String).startsWith('Socket_'), isTrue);
          expect(s['role'], isNot('marker'), reason: '${m['id']} ${s['name']} has no role');
          expect(s['translation'] as List, hasLength(3));
          expect(s['rotation'] as List, hasLength(4));
        }
      }
    }
  });

  test('ship / power-up / creature runtime GLBs are bundled and valid', () {
    for (final kind in ['ships', 'powerups', 'creatures']) {
      for (final m in models[kind]!) {
        final path = m['runtime_path'] as String?;
        expect(path, isNotNull, reason: '${m['id']} runtime path');
        final f = File(path!);
        expect(f.existsSync(), isTrue, reason: path);
        final head = f.openSync()..setPositionSync(0);
        final magic = String.fromCharCodes(head.readSync(4));
        head.closeSync();
        expect(magic, 'glTF', reason: path);
      }
    }
  });

  test('every structure resolves exactly one track entry and exit', () {
    for (final m in models['structures']!) {
      final t = m['track'] as Map<String, dynamic>;
      expect(t['entry_socket'], isNotNull, reason: '${m['id']} entry');
      expect(t['exit_socket'], isNotNull, reason: '${m['id']} exit');
      expect(m['bundled'], isFalse, reason: 'structures are build-time inputs');
    }
  });

  test('every ship has a cockpit camera socket and a special-ability clip', () {
    for (final m in models['ships']!) {
      final sockets = (m['sockets'] as List).map((s) => s['name']).toSet();
      expect(sockets, contains('Socket_Camera_Cockpit'), reason: m['id'] as String);
      final kinds = (m['animations'] as List).map((a) => a['kind']).toSet();
      expect(kinds, contains('ship_special'), reason: m['id'] as String);
    }
  });
}
