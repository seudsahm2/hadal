import 'package:hadal/core/constants/game_constants.dart';
import 'package:hadal/core/utils/deterministic_rng.dart';

/// Pure-Dart blueprint for a single generated basalt obstacle.
class SpireSpawnSpec {
  const SpireSpawnSpec({
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    required this.tipBias,
    required this.isLeftAttached,
  });

  final double x;
  final double y;
  final double width;
  final double height;
  final double tipBias;
  final bool? isLeftAttached;
}

class OreSpawnSpec {
  const OreSpawnSpec({required this.x, required this.y});

  final double x;
  final double y;
}

class VentSpawnSpec {
  const VentSpawnSpec({
    required this.x,
    required this.y,
    required this.isLeftWall,
    required this.phaseOffset,
  });

  final double x;
  final double y;
  final bool isLeftWall;
  final double phaseOffset;
}

class JellySpawnSpec {
  const JellySpawnSpec({
    required this.x,
    required this.y,
    required this.phaseOffset,
  });

  final double x;
  final double y;
  final double phaseOffset;
}

class TrenchChunkBundle {
  const TrenchChunkBundle({
    required this.spires,
    required this.ores,
    required this.vents,
    required this.jellies,
  });

  final List<SpireSpawnSpec> spires;
  final List<OreSpawnSpec> ores;
  final List<VentSpawnSpec> vents;
  final List<JellySpawnSpec> jellies;
}

/// Deterministic chunked trench obstacle & hazard generator (`Random(seed)`).
///
/// Guarantees a minimum navigable channel width of
/// `>= 2.2 * podVisualWidthPx` (`92.4 px`) in every chunk so impossible
/// wall-to-wall blockades never occur.
class SeededTrenchGenerator {
  SeededTrenchGenerator({
    required int seed,
    required this.leftWallX,
    required this.rightWallX,
    this.chunkHeightPx = 360.0,
  }) : _rng = DeterministicRng(seed);

  final DeterministicRng _rng;
  final double leftWallX;
  final double rightWallX;
  final double chunkHeightPx;

  double _nextChunkStartY = 380.0;
  int _chunkIndex = 0;

  double get playableWidth => rightWallX - leftWallX;

  double get minNavigableChannelWidth =>
      GameConstants.podVisualWidthPx *
      GameConstants.minNavigableChannelMultiplier;

  /// Generates only basalt spire specs (used by Phase 3 unit tests).
  List<SpireSpawnSpec> generateNextChunk() => generateNextChunkBundle().spires;

  /// Generates all deterministic obstacles, Aether-Ore nodes, Thermal Vents,
  /// and Bioluminescent Jelly-Swarms for the next chunk.
  TrenchChunkBundle generateNextChunkBundle() {
    final spires = <SpireSpawnSpec>[];
    final ores = <OreSpawnSpec>[];
    final vents = <VentSpawnSpec>[];
    final jellies = <JellySpawnSpec>[];

    final yBase = _nextChunkStartY;
    final maxAllowedTotalWidth = playableWidth - minNavigableChannelWidth;

    final pattern = _rng.nextInt(3);
    if (pattern == 0) {
      final width = _rng.rangeDouble(64.0, maxAllowedTotalWidth * 0.72);
      final height = _rng.rangeDouble(86.0, 145.0);
      spires.add(
        SpireSpawnSpec(
          x: leftWallX,
          y: yBase + _rng.rangeDouble(20.0, 80.0),
          width: width,
          height: height,
          tipBias: _rng.rangeDouble(0.35, 0.65),
          isLeftAttached: true,
        ),
      );
    } else if (pattern == 1) {
      final width = _rng.rangeDouble(64.0, maxAllowedTotalWidth * 0.72);
      final height = _rng.rangeDouble(86.0, 145.0);
      spires.add(
        SpireSpawnSpec(
          x: rightWallX - width,
          y: yBase + _rng.rangeDouble(20.0, 80.0),
          width: width,
          height: height,
          tipBias: _rng.rangeDouble(0.35, 0.65),
          isLeftAttached: false,
        ),
      );
    } else {
      final leftWidth = _rng.rangeDouble(48.0, maxAllowedTotalWidth * 0.48);
      final rightWidth = _rng.rangeDouble(48.0, maxAllowedTotalWidth * 0.48);
      spires.add(
        SpireSpawnSpec(
          x: leftWallX,
          y: yBase + 16.0,
          width: leftWidth,
          height: _rng.rangeDouble(76.0, 112.0),
          tipBias: _rng.rangeDouble(0.38, 0.62),
          isLeftAttached: true,
        ),
      );
      spires.add(
        SpireSpawnSpec(
          x: rightWallX - rightWidth,
          y: yBase + 185.0,
          width: rightWidth,
          height: _rng.rangeDouble(76.0, 112.0),
          tipBias: _rng.rangeDouble(0.38, 0.62),
          isLeftAttached: false,
        ),
      );
    }

    // Optional mid-chasm spire on odd chunks
    if (_chunkIndex.isOdd && pattern != 2) {
      final spireWidth = _rng.rangeDouble(38.0, 56.0);
      final spireHeight = _rng.rangeDouble(74.0, 110.0);
      final existing = spires.first;
      final isExistingLeft = existing.isLeftAttached == true;
      final freeStart = isExistingLeft ? existing.x + existing.width : leftWallX;
      final freeEnd = isExistingLeft ? rightWallX : existing.x;
      final freeSpan = freeEnd - freeStart;

      if (freeSpan - spireWidth >= minNavigableChannelWidth) {
        final centerX = freeStart + (freeSpan - spireWidth) * 0.5;
        spires.add(
          SpireSpawnSpec(
            x: centerX,
            y: yBase + 190.0,
            width: spireWidth,
            height: spireHeight,
            tipBias: _rng.rangeDouble(0.35, 0.65),
            isLeftAttached: null,
          ),
        );
      }
    }

    // 1 Aether-Ore Node per chunk placed in an inviting Graze position
    final oreOnLeft = _rng.nextBool();
    final oreX = oreOnLeft
        ? leftWallX + _rng.rangeDouble(32.0, 74.0)
        : rightWallX - _rng.rangeDouble(32.0, 74.0);
    ores.add(
      OreSpawnSpec(
        x: oreX,
        y: yBase + _rng.rangeDouble(120.0, 290.0),
      ),
    );

    // Thermal Vent every 2nd chunk
    if (_chunkIndex % 2 == 1) {
      final ventLeft = _rng.nextBool();
      vents.add(
        VentSpawnSpec(
          x: ventLeft ? leftWallX : rightWallX - 155.0,
          y: yBase + _rng.rangeDouble(240.0, 320.0),
          isLeftWall: ventLeft,
          phaseOffset: _rng.rangeDouble(0.0, 4.0),
        ),
      );
    }

    // Bioluminescent Jelly-Swarm every 2nd chunk (alternating)
    if (_chunkIndex % 2 == 0 && _chunkIndex > 0) {
      jellies.add(
        JellySpawnSpec(
          x: _rng.rangeDouble(leftWallX + 75.0, rightWallX - 75.0),
          y: yBase + _rng.rangeDouble(150.0, 260.0),
          phaseOffset: _rng.rangeDouble(0.0, 6.28),
        ),
      );
    }

    _chunkIndex++;
    _nextChunkStartY += chunkHeightPx;
    return TrenchChunkBundle(
      spires: spires,
      ores: ores,
      vents: vents,
      jellies: jellies,
    );
  }

  double get nextChunkStartY => _nextChunkStartY;
}
