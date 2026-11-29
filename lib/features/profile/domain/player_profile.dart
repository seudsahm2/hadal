import 'package:hadal/features/game/domain/pod_hull.dart';
import 'package:hadal/features/game/domain/sabotage_module.dart';
import 'package:hadal/features/hangar/domain/hull_cosmetic.dart';

/// Persistent offline-first pilot profile (`Phase 12`).
class PlayerProfile {
  const PlayerProfile({
    this.aetherShards = 0,
    this.xp = 0,
    this.playerLevel = 1,
    this.eloRating = 1000,
    this.highestCampaignLevel = 1,
    this.unlockedPodIds = const <String>['pod_vespera_dart'],
    this.selectedPodId = 'pod_vespera_dart',
    this.unlockedCosmeticIds = const <String>['cosmetic_obsidian'],
    this.selectedCosmeticId = 'cosmetic_obsidian',
    this.equippedDeckModuleIds = const <String>[
      'mod_silt_cloud',
      'mod_pressure_shear',
      'mod_emp_charge',
    ],
    this.unlockedLoreLogIds = const <String>[],
    this.audioMuted = false,
    this.hasNoAdsLicense = false,
    this.hasTacticalPack = false,
    this.hasSeasonPass = false,
  });

  final int aetherShards;
  final int xp;
  final int playerLevel;
  final int eloRating;
  final int highestCampaignLevel;
  final List<String> unlockedPodIds;
  final String selectedPodId;
  final List<String> unlockedCosmeticIds;
  final String selectedCosmeticId;
  final List<String> equippedDeckModuleIds;
  final List<String> unlockedLoreLogIds;
  final bool audioMuted;
  final bool hasNoAdsLicense;
  final bool hasTacticalPack;
  final bool hasSeasonPass;

  PodHullId get selectedPodHull {
    for (final hull in PodHullId.values) {
      if (hull.id == selectedPodId) return hull;
    }
    return PodHullId.vesperaDart;
  }

  HullCosmeticId get selectedCosmetic =>
      HullCosmeticId.fromId(selectedCosmeticId);

  List<SabotageModuleId> get equippedDeck {
    final result = <SabotageModuleId>[];
    for (final wireId in equippedDeckModuleIds) {
      final id = SabotageModuleId.fromWireId(wireId);
      if (id != null && !result.contains(id)) {
        result.add(id);
      }
    }
    for (final fallback in SabotageRegistry.defaultDeck) {
      if (result.length >= 3) break;
      if (!result.contains(fallback)) {
        result.add(fallback);
      }
    }
    return result.take(3).toList(growable: false);
  }

  static int levelForXp(int totalXp) => 1 + (totalXp ~/ 250);

  PlayerProfile copyWith({
    int? aetherShards,
    int? xp,
    int? playerLevel,
    int? eloRating,
    int? highestCampaignLevel,
    List<String>? unlockedPodIds,
    String? selectedPodId,
    List<String>? unlockedCosmeticIds,
    String? selectedCosmeticId,
    List<String>? equippedDeckModuleIds,
    List<String>? unlockedLoreLogIds,
    bool? audioMuted,
    bool? hasNoAdsLicense,
    bool? hasTacticalPack,
    bool? hasSeasonPass,
  }) {
    return PlayerProfile(
      aetherShards: aetherShards ?? this.aetherShards,
      xp: xp ?? this.xp,
      playerLevel: playerLevel ?? this.playerLevel,
      eloRating: eloRating ?? this.eloRating,
      highestCampaignLevel: highestCampaignLevel ?? this.highestCampaignLevel,
      unlockedPodIds: unlockedPodIds ?? this.unlockedPodIds,
      selectedPodId: selectedPodId ?? this.selectedPodId,
      unlockedCosmeticIds: unlockedCosmeticIds ?? this.unlockedCosmeticIds,
      selectedCosmeticId: selectedCosmeticId ?? this.selectedCosmeticId,
      equippedDeckModuleIds:
          equippedDeckModuleIds ?? this.equippedDeckModuleIds,
      unlockedLoreLogIds: unlockedLoreLogIds ?? this.unlockedLoreLogIds,
      audioMuted: audioMuted ?? this.audioMuted,
      hasNoAdsLicense: hasNoAdsLicense ?? this.hasNoAdsLicense,
      hasTacticalPack: hasTacticalPack ?? this.hasTacticalPack,
      hasSeasonPass: hasSeasonPass ?? this.hasSeasonPass,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
        'aetherShards': aetherShards,
        'xp': xp,
        'playerLevel': playerLevel,
        'eloRating': eloRating,
        'highestCampaignLevel': highestCampaignLevel,
        'unlockedPodIds': unlockedPodIds,
        'selectedPodId': selectedPodId,
        'unlockedCosmeticIds': unlockedCosmeticIds,
        'selectedCosmeticId': selectedCosmeticId,
        'equippedDeckModuleIds': equippedDeckModuleIds,
        'unlockedLoreLogIds': unlockedLoreLogIds,
        'audioMuted': audioMuted,
        'hasNoAdsLicense': hasNoAdsLicense,
        'hasTacticalPack': hasTacticalPack,
        'hasSeasonPass': hasSeasonPass,
      };

  factory PlayerProfile.fromMap(Map<dynamic, dynamic> map) {
    List<String> strList(String key, List<String> fallback) {
      final raw = map[key];
      if (raw is List) {
        return raw.map((e) => e.toString()).toList(growable: false);
      }
      return fallback;
    }

    return PlayerProfile(
      aetherShards: (map['aetherShards'] as num?)?.toInt() ?? 0,
      xp: (map['xp'] as num?)?.toInt() ?? 0,
      playerLevel: (map['playerLevel'] as num?)?.toInt() ?? 1,
      eloRating: (map['eloRating'] as num?)?.toInt() ?? 1000,
      highestCampaignLevel:
          ((map['highestCampaignLevel'] as num?)?.toInt() ?? 1).clamp(1, 30),
      unlockedPodIds: strList('unlockedPodIds', const ['pod_vespera_dart']),
      selectedPodId:
          map['selectedPodId']?.toString() ?? 'pod_vespera_dart',
      unlockedCosmeticIds:
          strList('unlockedCosmeticIds', const ['cosmetic_obsidian']),
      selectedCosmeticId:
          map['selectedCosmeticId']?.toString() ?? 'cosmetic_obsidian',
      equippedDeckModuleIds: strList('equippedDeckModuleIds', const [
        'mod_silt_cloud',
        'mod_pressure_shear',
        'mod_emp_charge',
      ]),
      unlockedLoreLogIds: strList('unlockedLoreLogIds', const []),
      audioMuted: map['audioMuted'] as bool? ?? false,
      hasNoAdsLicense: map['hasNoAdsLicense'] as bool? ?? false,
      hasTacticalPack: map['hasTacticalPack'] as bool? ?? false,
      hasSeasonPass: map['hasSeasonPass'] as bool? ?? false,
    );
  }
}
