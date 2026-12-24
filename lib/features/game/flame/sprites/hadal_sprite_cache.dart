import 'package:flame/cache.dart';
import 'package:flutter/services.dart' show AssetManifest, rootBundle;
import 'package:flame/components.dart';
import 'package:hadal/features/game/domain/pod_hull.dart';

/// Preloads the 5 standalone black-keyed PNG sprites once in `HadalGame.onLoad()`.
///
/// Rendered with `BlendMode.screen` so pure `#000000` backgrounds blend
/// seamlessly into the dark trench without rectangular borders.
class HadalSpriteCache {
  Sprite? vesperaDart;
  Sprite? aegisBastion;
  Sprite? specterMk4;
  Sprite? aetherOre;
  Sprite? empMine;

  Future<void> preloadAll(Images images) async {
    // The original pods have procedural fallbacks. Skip absent files before
    // Flame caches failed loads and reports them outside the caller's future.
    final bundled = (await AssetManifest.loadFromAssetBundle(
      rootBundle,
    )).listAssets().toSet();
    Future<Sprite?> optional(String name) async {
      if (!bundled.contains('assets/images/$name')) return null;
      return _tryLoadSprite(images, name);
    }

    vesperaDart = await optional('pod_vespera_dart.png');
    aegisBastion = await optional('pod_aegis_bastion.png');
    specterMk4 = await optional('pod_specter_mk4.png');
    aetherOre = await optional('aether_ore.png');
    empMine = await optional('emp_mine.png');
  }

  Sprite? spriteForHull(PodHullId hullId) {
    switch (hullId) {
      case PodHullId.vesperaDart:
        return vesperaDart;
      case PodHullId.aegisBastion:
        return aegisBastion;
      case PodHullId.specterMk4:
        return specterMk4;
    }
  }

  Future<Sprite?> _tryLoadSprite(Images images, String fileName) async {
    try {
      final image = await images.load(fileName);
      return Sprite(image);
    } catch (_) {
      // Headless unit tests fall back to procedural vector rendering.
      return null;
    }
  }
}
