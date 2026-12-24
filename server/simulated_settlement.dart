import 'battle_room.dart';

typedef Standing = ({String pilot, int? place, double? time});

/// Local test fixture. A posting represents one application, not an amount.
typedef Posting = ({int match, String pilot, String kind});

class Receipt {
  Receipt._(this.match, this.cancelled, List<Standing> rows)
    : standings = List.unmodifiable(rows),
      postings = Set.unmodifiable({
        for (final row in rows)
          if (row.time != null)
            for (final kind in ['reward', 'rating'])
              (match: match, pilot: row.pilot, kind: kind),
      });

  final int match;
  final bool cancelled;
  final List<Standing> standings;
  final Set<Posting> postings;
}

/// One process, one synchronous commit point. No client-supplied results,
/// balance writes, award amounts or ranking policy.
class SimulatedSettlements {
  final _ids = Expando<int>();
  final _receipts = <int, Receipt>{};
  int _next = 0;
  Iterable<Receipt> get receipts => _receipts.values;
  Iterable<Posting> get postings => receipts.expand((r) => r.postings);

  // Reusing a seed or roster for a rematch must not reuse the match ID.
  int register(BattleRoom room) {
    room.recordReplay();
    return _ids[room] ??= ++_next;
  }

  Receipt settle(BattleRoom room, {bool cancel = false}) {
    final id = _ids[room];
    if (id == null) throw StateError('Unregistered room');
    final existing = _receipts[id];
    if (existing != null) return existing;
    if (!cancel && !room.finished) throw StateError('Race still active');
    if (!cancel && !room.recordReplay().verifies(room)) cancel = true;

    final rows = <Standing>[];
    if (!cancel) {
      for (final seat in room.sim.order) {
        final racer = room.sim.racers[seat];
        rows.add((
          pilot: room.members[seat],
          place: racer.finished ? racer.place : null,
          time: racer.finishTime,
        ));
      }
    }
    // Publish results and every simulated posting together. A cancellation
    // leaves a terminal receipt so delayed finish retries cannot reopen it.
    return _receipts[id] = Receipt._(id, cancel, rows);
  }
}
