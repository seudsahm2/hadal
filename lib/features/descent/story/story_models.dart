/// HADAL v3 playable-story data model (assets/story/*.json).
///
/// Pure Dart, immutable, validated at parse time (Plan V3-1 §5): unknown
/// mission formats, empty course structures or a missing recommended ship
/// are rejected with a [StoryFormatException] naming the offending field.
library;

class StoryFormatException implements Exception {
  StoryFormatException(this.message);
  final String message;
  @override
  String toString() => 'StoryFormatException: $message';
}

enum MissionFormat {
  combatDescent('combat_descent'),
  echoChase('echo_chase'),
  guardianGauntlet('guardian_gauntlet'),
  shiftEscape('shift_escape'),
  returnExtraction('return_extraction');

  const MissionFormat(this.key);
  final String key;

  static MissionFormat parse(String key, String where) => MissionFormat.values.firstWhere(
    (f) => f.key == key,
    orElse: () => throw StoryFormatException('$where: unknown mission format "$key"'),
  );
}

enum SeasonStatus {
  active('active'),
  plannedDropIn('planned_drop_in'),
  futureStub('future_stub');

  const SeasonStatus(this.key);
  final String key;

  static SeasonStatus parse(String key, String where) => SeasonStatus.values.firstWhere(
    (s) => s.key == key,
    orElse: () => throw StoryFormatException('$where: unknown season status "$key"'),
  );
}

// ------------------------------------------------------------- helpers

T _req<T>(Map<String, dynamic> j, String key, String where) {
  final v = j[key];
  if (v is! T) throw StoryFormatException('$where: missing or invalid "$key"');
  return v;
}

String _str(Map<String, dynamic> j, String key, String where) {
  final v = _req<String>(j, key, where);
  if (v.trim().isEmpty) throw StoryFormatException('$where: empty "$key"');
  return v;
}

int _schema(Object? v, String where) {
  if (v is int) return v;
  if (v is String) {
    final major = int.tryParse(v.split('.').first);
    if (major != null) return major;
  }
  throw StoryFormatException('$where: missing schema_version');
}

List<Map<String, dynamic>> _objs(Map<String, dynamic> j, String key, String where) =>
    _req<List<dynamic>>(j, key, where).map((e) {
      if (e is! Map<String, dynamic>) throw StoryFormatException('$where: "$key" holds a non-object');
      return e;
    }).toList();

// --------------------------------------------------------------- index

class StoryIndex {
  StoryIndex({required this.schemaVersion, required this.gameTitle, required this.rules, required this.seasons});

  factory StoryIndex.fromJson(Map<String, dynamic> j) {
    const w = 'story_index';
    return StoryIndex(
      schemaVersion: _schema(j['schema_version'], w),
      gameTitle: _str(j, 'game_title', w),
      rules: StoryEngineRules.fromJson(_req<Map<String, dynamic>>(j, 'story_engine_rules', w)),
      seasons: [for (final s in _objs(j, 'seasons', w)) SeasonSummary.fromJson(s)],
    );
  }

  final int schemaVersion;
  final String gameTitle;
  final StoryEngineRules rules;
  final List<SeasonSummary> seasons;

  List<SeasonSummary> get playable => seasons.where((s) => s.status == SeasonStatus.active).toList();
}

class StoryEngineRules {
  StoryEngineRules({
    required this.blockingTextPopupsAllowed,
    required this.radioBlipMaxSec,
    required this.radioCaptionsOptional,
    required this.duckOnBossBeat,
    required this.duckOnRadioBlip,
  });

  factory StoryEngineRules.fromJson(Map<String, dynamic> j) {
    const w = 'story_engine_rules';
    return StoryEngineRules(
      blockingTextPopupsAllowed: _req<bool>(j, 'blocking_text_popups_allowed', w),
      radioBlipMaxSec: _req<num>(j, 'cockpit_radio_blip_max_duration_sec', w).toDouble(),
      radioCaptionsOptional: _req<bool>(j, 'cockpit_radio_captions_optional', w),
      duckOnBossBeat: _req<num>(j, 'default_bgm_duck_on_boss_beat', w).toDouble(),
      duckOnRadioBlip: _req<num>(j, 'default_bgm_duck_on_radio_blip', w).toDouble(),
    );
  }

  final bool blockingTextPopupsAllowed;
  final double radioBlipMaxSec;
  final bool radioCaptionsOptional;
  final double duckOnBossBeat;
  final double duckOnRadioBlip;
}

class SeasonSummary {
  SeasonSummary({
    required this.seasonId,
    required this.title,
    required this.status,
    required this.manifestPath,
    this.sectorCount,
    this.missionCount,
  });

  factory SeasonSummary.fromJson(Map<String, dynamic> j) {
    final id = _str(j, 'season_id', 'season');
    final w = 'season $id';
    return SeasonSummary(
      seasonId: id,
      title: _str(j, 'title', w),
      status: SeasonStatus.parse(_str(j, 'status', w), w),
      manifestPath: _str(j, 'manifest_path', w),
      sectorCount: j['sector_count'] as int?,
      missionCount: j['mission_count'] as int?,
    );
  }

  final String seasonId;
  final String title;
  final SeasonStatus status;
  final String manifestPath;
  final int? sectorCount;
  final int? missionCount;
}

// -------------------------------------------------------------- season

class SeasonBlueprint {
  SeasonBlueprint({
    required this.schemaVersion,
    required this.seasonId,
    required this.title,
    required this.formatDescriptions,
    required this.sectors,
  });

  factory SeasonBlueprint.fromJson(Map<String, dynamic> j) {
    final id = _str(j, 'season_id', 'season');
    final formats = _req<Map<String, dynamic>>(j, 'mission_formats', id);
    for (final k in formats.keys) {
      MissionFormat.parse(k, '$id.mission_formats');
    }
    return SeasonBlueprint(
      schemaVersion: _schema(j['schema_version'], id),
      seasonId: id,
      title: _str(j, 'title', id),
      formatDescriptions: {
        for (final e in formats.entries) MissionFormat.parse(e.key, id): e.value as String,
      },
      sectors: [for (final s in _objs(j, 'sectors', id)) SectorSpec.fromJson(s)],
    );
  }

  final int schemaVersion;
  final String seasonId;
  final String title;
  final Map<MissionFormat, String> formatDescriptions;
  final List<SectorSpec> sectors;

  Iterable<MissionSpec> get missions => sectors.expand((s) => s.missions);

  MissionSpec? mission(String id) {
    for (final m in missions) {
      if (m.missionId == id) return m;
    }
    return null;
  }
}

class RecommendedShip {
  RecommendedShip({required this.id, required this.engineAudioId, required this.abilityAudioIds});

  factory RecommendedShip.fromJson(Map<String, dynamic> j, String where) => RecommendedShip(
    id: _str(j, 'id', where),
    engineAudioId: _str(j, 'engine_audio_id', where),
    abilityAudioIds: _req<List<dynamic>>(j, 'ability_audio_ids', where).cast<String>(),
  );

  final String id;
  final String engineAudioId;
  final List<String> abilityAudioIds;
}

class SectorStructure {
  SectorStructure({required this.id, required this.name});
  final String id;
  final String name;
}

class GuardianSpec {
  GuardianSpec({
    required this.id,
    required this.name,
    required this.perchSocket,
    required this.telegraphAudioId,
    required this.strikeAudioId,
  });

  factory GuardianSpec.fromJson(Map<String, dynamic> j, String where) => GuardianSpec(
    id: _str(j, 'id', where),
    name: _str(j, 'name', where),
    perchSocket: _str(j, 'perch_socket', where),
    telegraphAudioId: _str(j, 'audio_telegraph_id', where),
    strikeAudioId: _str(j, 'audio_strike_id', where),
  );

  final String id;
  final String name;
  final String perchSocket;
  final String telegraphAudioId;
  final String strikeAudioId;
}

class AudioProfile {
  AudioProfile({required this.bgmId, required this.baseAmbienceId, required this.structureAmbienceId});
  final String bgmId;
  final String baseAmbienceId;
  final String structureAmbienceId;
}

class SectorSpec {
  SectorSpec({
    required this.sectorId,
    required this.number,
    required this.tier,
    required this.name,
    required this.depthRangeM,
    required this.unlockStarsRequired,
    required this.recommendedShip,
    required this.structures,
    required this.guardian,
    required this.audio,
    required this.missions,
  });

  factory SectorSpec.fromJson(Map<String, dynamic> j) {
    final id = _str(j, 'sector_id', 'sector');
    final ship = j['recommended_ship'];
    if (ship is! Map<String, dynamic>) throw StoryFormatException('$id: missing "recommended_ship"');
    final structs = [
      for (final s in _objs(j, 'structures', id)) SectorStructure(id: _str(s, 'id', id), name: _str(s, 'name', id)),
    ];
    if (structs.isEmpty) throw StoryFormatException('$id: no structures');
    final audio = _req<Map<String, dynamic>>(j, 'audio_profile', id);
    final depth = _req<List<dynamic>>(j, 'depth_range_m', id);
    final sector = SectorSpec(
      sectorId: id,
      number: _req<int>(j, 'sector_number', id),
      tier: _req<int>(j, 'tier', id),
      name: _str(j, 'name', id),
      depthRangeM: (min: (depth[0] as num).toInt(), max: (depth[1] as num).toInt()),
      unlockStarsRequired: _req<int>(j, 'unlock_stars_required', id),
      recommendedShip: RecommendedShip.fromJson(ship, '$id.recommended_ship'),
      structures: structs,
      guardian: GuardianSpec.fromJson(_req<Map<String, dynamic>>(j, 'guardian', id), '$id.guardian'),
      audio: AudioProfile(
        bgmId: _str(audio, 'bgm_id', id),
        baseAmbienceId: _str(audio, 'base_ambience_id', id),
        structureAmbienceId: _str(audio, 'structure_ambience_id', id),
      ),
      missions: [for (final m in _objs(j, 'missions', id)) MissionSpec.fromJson(m)],
    );
    final ids = structs.map((s) => s.id).toSet();
    for (final m in sector.missions) {
      for (final c in m.courseStructures) {
        if (!ids.contains(c)) {
          throw StoryFormatException('${m.missionId}: course structure "$c" is not part of $id');
        }
      }
    }
    return sector;
  }

  final String sectorId;
  final int number;
  final int tier;
  final String name;
  final ({int min, int max}) depthRangeM;
  final int unlockStarsRequired;
  final RecommendedShip recommendedShip;
  final List<SectorStructure> structures;
  final GuardianSpec guardian;
  final AudioProfile audio;
  final List<MissionSpec> missions;
}

class MissionSpec {
  MissionSpec({
    required this.missionId,
    required this.title,
    required this.format,
    required this.courseStructures,
    required this.objective,
    required this.params,
    required this.beats,
    required this.rewards,
  });

  factory MissionSpec.fromJson(Map<String, dynamic> j) {
    final id = _str(j, 'mission_id', 'mission');
    final courses = _req<List<dynamic>>(j, 'course_structures', id).cast<String>();
    if (courses.isEmpty) throw StoryFormatException('$id: empty "course_structures"');
    return MissionSpec(
      missionId: id,
      title: _str(j, 'title', id),
      format: MissionFormat.parse(_str(j, 'format', id), id),
      courseStructures: List.unmodifiable(courses),
      objective: _str(j, 'objective', id),
      params: Map.unmodifiable((j['params'] as Map<String, dynamic>?) ?? const {}),
      beats: [for (final b in (j['story_beats'] as List? ?? const [])) StoryBeat.fromJson(b as Map<String, dynamic>, id)],
      rewards: RewardSpec.fromJson((j['rewards'] as Map<String, dynamic>?) ?? const {}),
    );
  }

  final String missionId;
  final String title;
  final MissionFormat format;
  final List<String> courseStructures;
  final String objective;
  final Map<String, dynamic> params;
  final List<StoryBeat> beats;
  final RewardSpec rewards;
}

/// A playable story moment: `trigger` (e.g. `on_enter_socket:Socket_X`,
/// `on_race_start`) fires `action` with `params`; the radio line is optional.
class StoryBeat {
  StoryBeat({required this.trigger, required this.action, required this.params, this.radioLine});

  factory StoryBeat.fromJson(Map<String, dynamic> j, String where) => StoryBeat(
    trigger: _str(j, 'trigger', where),
    action: _str(j, 'action', where),
    params: Map.unmodifiable((j['params'] as Map<String, dynamic>?) ?? const {}),
    radioLine: j['radio_blip_optional'] as String?,
  );

  final String trigger;
  final String action;
  final Map<String, dynamic> params;
  final String? radioLine;

  /// `Socket_*` name for `on_enter_socket:` triggers, else null.
  String? get socket => trigger.startsWith('on_enter_socket:') ? trigger.substring('on_enter_socket:'.length) : null;

  String get triggerKind => trigger.split(':').first;

  /// Every audio id referenced by this beat's params.
  Iterable<String> get audioIds sync* {
    for (final e in params.entries) {
      if (e.value is String && (e.key == 'audio_id' || e.key.endsWith('_id') && e.key != 'creature_id' && e.key != 'ability_id')) {
        yield e.value as String;
      }
    }
  }
}

class RewardSpec {
  RewardSpec({required this.lumen, required this.pearls, required this.unlocks});

  factory RewardSpec.fromJson(Map<String, dynamic> j) => RewardSpec(
    lumen: (j['lumen'] as num?)?.toInt() ?? 0,
    pearls: (j['pearls'] as num?)?.toInt() ?? 0,
    unlocks: List.unmodifiable((j['unlocks'] as List?)?.cast<String>() ?? const <String>[]),
  );

  final int lumen;
  final int pearls;
  final List<String> unlocks;
}
