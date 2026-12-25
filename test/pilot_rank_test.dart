import 'package:flutter_test/flutter_test.dart';
import 'package:hadal/features/multiplayer/domain/pilot_rank.dart';

void main() {
  test('every rating has one rank, and the next one is always ahead', () {
    for (final (points, rank) in [
      (-40, PilotRank.reef),
      (799, PilotRank.reef),
      (800, PilotRank.current),
      (1000, PilotRank.trench),
      (1519, PilotRank.elite),
      (1520, PilotRank.sovereign),
      (3000, PilotRank.sovereign),
    ]) {
      expect(PilotRank.of(points), rank, reason: '$points');
    }
    for (final rank in PilotRank.values) {
      expect(PilotRank.of(rank.from), rank);
      if (rank.next case final next?) {
        expect(PilotRank.of(next.from - 1), rank);
      }
    }
    expect(PilotRank.sovereign.next, isNull);
  });
}
