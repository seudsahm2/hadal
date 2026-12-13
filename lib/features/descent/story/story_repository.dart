import 'dart:convert';

import 'package:hadal/features/descent/story/story_models.dart';

/// Loads string assets (rootBundle.loadString in the app, File in tests).
typedef StoryAssetLoader = Future<String> Function(String path);

/// Loads and validates the playable story manifests (Plan V3-1 §5).
///
/// Seasons are discovered through `story_index.json`, so dropping in
/// `season_02_the_rising.json` and flipping its status to `active` needs
/// no Dart changes (Engineering Rules §4.4).
class StoryRepository {
  StoryRepository(this._load, {this.indexPath = 'assets/story/story_index.json'});

  final StoryAssetLoader _load;
  final String indexPath;
  StoryIndex? _index;
  final Map<String, SeasonBlueprint> _seasons = {};

  Future<StoryIndex> loadIndex() async {
    final cached = _index;
    if (cached != null) return cached;
    final idx = StoryIndex.fromJson(jsonDecode(await _load(indexPath)) as Map<String, dynamic>);
    if (idx.rules.blockingTextPopupsAllowed) {
      throw StoryFormatException('story_index: blocking text popups must stay disabled');
    }
    final ids = <String>{};
    for (final s in idx.seasons) {
      if (!ids.add(s.seasonId)) throw StoryFormatException('story_index: duplicate season ${s.seasonId}');
    }
    return _index = idx;
  }

  /// Loads one season by id. Only seasons listed in the index can load, and
  /// the parsed manifest must agree with the index's sector/mission counts.
  Future<SeasonBlueprint> loadSeason(String seasonId) async {
    final cached = _seasons[seasonId];
    if (cached != null) return cached;
    final idx = await loadIndex();
    final summary = idx.seasons.where((s) => s.seasonId == seasonId).firstOrNull;
    if (summary == null) throw StoryFormatException('season "$seasonId" is not in story_index');
    final season = SeasonBlueprint.fromJson(jsonDecode(await _load(summary.manifestPath)) as Map<String, dynamic>);
    if (season.seasonId != seasonId) {
      throw StoryFormatException('${summary.manifestPath}: declares ${season.seasonId}, expected $seasonId');
    }
    if (summary.sectorCount != null && season.sectors.length != summary.sectorCount) {
      throw StoryFormatException('$seasonId: ${season.sectors.length} sectors, index says ${summary.sectorCount}');
    }
    final missions = season.missions.toList();
    if (summary.missionCount != null && missions.length != summary.missionCount) {
      throw StoryFormatException('$seasonId: ${missions.length} missions, index says ${summary.missionCount}');
    }
    final mids = <String>{};
    for (final m in missions) {
      if (!mids.add(m.missionId)) throw StoryFormatException('$seasonId: duplicate mission ${m.missionId}');
    }
    final maxWords = 12;
    for (final m in missions) {
      for (final b in m.beats) {
        final line = b.radioLine;
        if (line != null && line.split(RegExp(r'\s+')).length > maxWords) {
          throw StoryFormatException('${m.missionId}: radio line exceeds $maxWords words');
        }
      }
    }
    return _seasons[seasonId] = season;
  }

  /// Every season whose status is `active`, in index order.
  Future<List<SeasonBlueprint>> loadPlayableSeasons() async {
    final idx = await loadIndex();
    return [for (final s in idx.playable) await loadSeason(s.seasonId)];
  }
}
