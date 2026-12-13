import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/descent/story/story_models.dart';
import 'package:hadal/features/descent/story/story_repository.dart';

/// Phase V3-1 gate: the playable story manifests parse, have the promised
/// shape (8 sectors / 24 missions / 5 formats), and every audio id, socket,
/// animation clip, model and structure they reference really exists.
void main() {
  final repo = StoryRepository((p) => File(p).readAsString());
  late SeasonBlueprint season;

  Map<String, dynamic> json(String p) => jsonDecode(File(p).readAsStringSync()) as Map<String, dynamic>;

  final audioIds = <String>{
    for (final c in (json('assets/audio/manifests/master_audio_index_all_7_categories.json')['categories'] as List))
      for (final e in (json(c['manifest'] as String)['entries'] as List)) e['id'] as String,
  };
  final registry = json('assets/models/glb_registry.g.json');
  final models = <String, Map<String, dynamic>>{
    for (final kind in (registry['models'] as Map).values)
      for (final m in (kind as List).cast<Map<String, dynamic>>()) m['id'] as String: m,
  };
  Set<String> socketsOf(String id) =>
      {for (final s in (models[id]!['sockets'] as List)) s['name'] as String};
  Set<String> clipsOf(String id) =>
      {for (final a in (models[id]!['animations'] as List)) a['name'] as String};
  final allClips = {for (final id in models.keys) ...clipsOf(id)};

  setUpAll(() async => season = await repo.loadSeason('season_01_the_lantern'));

  test('index: schema v3, no blocking text, Season 1 active', () async {
    final idx = await repo.loadIndex();
    expect(idx.schemaVersion, 3);
    expect(idx.rules.blockingTextPopupsAllowed, isFalse);
    expect(idx.rules.radioBlipMaxSec, lessThanOrEqualTo(2.8));
    expect(idx.playable.map((s) => s.seasonId), ['season_01_the_lantern']);
  });

  test('Season 1 has 8 sectors (tiers 1-8) and 24 missions across all 5 formats', () {
    expect(season.schemaVersion, 3);
    expect(season.sectors, hasLength(8));
    expect([for (final s in season.sectors) s.tier], [1, 2, 3, 4, 5, 6, 7, 8]);
    expect(season.missions, hasLength(24));
    expect(season.missions.map((m) => m.format).toSet(), MissionFormat.values.toSet());
    for (final s in season.sectors) {
      expect(s.missions, hasLength(3), reason: s.sectorId);
    }
  });

  test('every ship, guardian, structure and unlock resolves to a real asset', () {
    for (final s in season.sectors) {
      expect(models[s.recommendedShip.id]?['kind'], 'ships', reason: s.sectorId);
      expect(models[s.guardian.id]?['kind'], 'creatures', reason: s.sectorId);
      for (final st in s.structures) {
        expect(models[st.id]?['kind'], 'structures', reason: '${s.sectorId} ${st.id}');
      }
      expect(
        s.structures.any((st) => socketsOf(st.id).contains(s.guardian.perchSocket)),
        isTrue,
        reason: '${s.sectorId}: guardian perch ${s.guardian.perchSocket}',
      );
    }
    for (final m in season.missions) {
      for (final u in m.rewards.unlocks) {
        final ok = models.containsKey(u) || u.startsWith('pilot_') || u.startsWith('title_') || u.startsWith('world_raid_');
        expect(ok, isTrue, reason: '${m.missionId} unlock $u');
      }
    }
  });

  test('every audio id in the story exists in the soundbank', () {
    final refs = <String, String>{};
    for (final s in season.sectors) {
      for (final id in [
        s.recommendedShip.engineAudioId,
        ...s.recommendedShip.abilityAudioIds,
        s.guardian.telegraphAudioId,
        s.guardian.strikeAudioId,
        s.audio.bgmId,
        s.audio.baseAmbienceId,
        s.audio.structureAmbienceId,
      ]) {
        refs[id] = s.sectorId;
      }
      for (final m in s.missions) {
        for (final b in m.beats) {
          for (final k in ['audio_id', 'sfx', 'bgm_id', 'stinger_id']) {
            final v = b.params[k];
            if (v is String) refs[v] = '${m.missionId} ($k)';
          }
        }
      }
    }
    for (final e in refs.entries) {
      expect(audioIds, contains(e.key), reason: '${e.value} -> ${e.key}');
    }
  });

  test('socket triggers, relic sockets and clips exist in the mission course', () {
    for (final m in season.missions) {
      final sockets = {for (final c in m.courseStructures) ...socketsOf(c)};
      final clips = {for (final c in m.courseStructures) ...clipsOf(c)};
      final relic = m.params['relic_socket'];
      if (relic is String) expect(sockets, contains(relic), reason: '${m.missionId} relic');
      for (final b in m.beats) {
        if (b.socket != null) expect(sockets, contains(b.socket), reason: '${m.missionId} trigger');
        final clip = b.params['clip'];
        if (clip is String) expect(clips, contains(clip), reason: '${m.missionId} clip');
        final creature = b.params['creature_id'];
        if (creature is String) expect(models[creature]?['kind'], 'creatures', reason: m.missionId);
        final ability = b.params['ability_id'];
        if (ability is String) expect(allClips, contains(ability), reason: '${m.missionId} ability clip');
      }
    }
  });

  test('radio lines respect the 12-word, non-blocking rule', () {
    for (final m in season.missions) {
      for (final b in m.beats) {
        final line = b.radioLine;
        if (line != null) {
          expect(line.split(RegExp(r'\s+')).length, lessThanOrEqualTo(12), reason: '${m.missionId}: $line');
        }
      }
    }
  });

  test('validation rejects bad data loudly', () {
    Map<String, dynamic> base() => jsonDecode(File('assets/story/season_01_the_lantern.json').readAsStringSync())
        as Map<String, dynamic>;
    final badFormat = base();
    ((badFormat['sectors'] as List)[0]['missions'] as List)[0]['format'] = 'time_attack';
    expect(() => SeasonBlueprint.fromJson(badFormat), throwsA(isA<StoryFormatException>()));
    final noCourse = base();
    ((noCourse['sectors'] as List)[0]['missions'] as List)[0]['course_structures'] = <String>[];
    expect(() => SeasonBlueprint.fromJson(noCourse), throwsA(isA<StoryFormatException>()));
    final noShip = base();
    ((noShip['sectors'] as List)[0] as Map).remove('recommended_ship');
    expect(() => SeasonBlueprint.fromJson(noShip), throwsA(isA<StoryFormatException>()));
  });
}
