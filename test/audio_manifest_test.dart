import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Phase V3-1 gate: the v3 soundbank manifests are complete, consistent with
/// the files on disk, and every socket / animation they reference exists in
/// the GLB registry (so a designer typo can never reach runtime).
void main() {
  Map<String, dynamic> load(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

  final index = load('assets/audio/manifests/master_audio_index_all_7_categories.json');
  final categories = (index['categories'] as List).cast<Map<String, dynamic>>();
  final entries = <Map<String, dynamic>>[
    for (final c in categories)
      ...((load(c['manifest'] as String)['entries'] as List).cast<Map<String, dynamic>>()),
  ];

  test('index declares 7 categories, schema v3, 93 files', () {
    expect(index['schema_version'], 3);
    expect(categories, hasLength(7));
    expect(index['total_audio_files'], 93);
    expect(categories.map((c) => c['file_count'] as int).reduce((a, b) => a + b), 93);
  });

  test('exactly 93 entries with unique ids, every .ogg present and non-empty', () {
    expect(entries, hasLength(93));
    final ids = entries.map((e) => e['id'] as String).toList();
    expect(ids.toSet(), hasLength(ids.length), reason: 'duplicate audio ids');
    for (final e in entries) {
      final f = File(e['path'] as String);
      expect(f.existsSync(), isTrue, reason: 'missing ${e['path']}');
      expect(f.lengthSync(), greaterThan(0), reason: 'empty ${e['path']}');
      expect((e['path'] as String).endsWith('.ogg'), isTrue);
    }
  });

  test('every entry is normalised (bus, type, loop, volume, duration)', () {
    const buses = {
      'bus_bgm',
      'bus_ambience',
      'bus_engines',
      'bus_combat_abilities_powerups',
      'bus_creatures',
      'bus_ui_economy_mp',
    };
    for (final e in entries) {
      expect(buses, contains(e['bus']), reason: '${e['id']} bus');
      expect(e['type'], isA<String>(), reason: '${e['id']} type');
      expect(e['loop'], isA<bool>(), reason: '${e['id']} loop');
      expect(e['volume'], isA<num>(), reason: '${e['id']} volume');
      expect((e['duration_sec'] as num) > 0, isTrue, reason: '${e['id']} duration');
    }
  });

  test('socket and animation references resolve against the GLB registry', () {
    final reg = load('assets/models/glb_registry.g.json');
    final sockets = <String>{};
    final anims = <String>{};
    for (final kind in (reg['models'] as Map).values) {
      for (final m in (kind as List).cast<Map<String, dynamic>>()) {
        for (final s in (m['sockets'] as List).cast<Map<String, dynamic>>()) {
          sockets.add(s['name'] as String);
        }
        for (final a in (m['animations'] as List).cast<Map<String, dynamic>>()) {
          anims.add(a['name'] as String);
        }
      }
    }
    for (final e in entries) {
      for (final s in (e['attach_to_sockets'] as List? ?? const []).cast<String>()) {
        expect(sockets, contains(s), reason: '${e['id']} -> socket $s');
      }
      final a = e['sync_animation'];
      for (final name in (a is List ? a.cast<String>() : [if (a is String) a])) {
        expect(anims, contains(name), reason: '${e['id']} -> animation $name');
      }
    }
  });

  test('compressed soundbank stays within the 20 MB budget', () {
    final total = entries.fold<int>(0, (s, e) => s + File(e['path'] as String).lengthSync());
    expect(total / 1e6, lessThan(20.0));
  });
}
