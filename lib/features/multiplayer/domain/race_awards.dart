/// What one pilot did in a race, counted by the host.
class RaceCounts {
  const RaceCounts({
    this.passes = 0,
    this.hits = 0,
    this.taken = 0,
    this.breaches = 0,
    this.escapes = 0,
  });
  final int passes, hits, taken, breaches, escapes;

  /// Null when the host sent no usable counts. A race is never lost over them.
  static List<RaceCounts>? parse(Object? wire, int seats) {
    if (wire is! List || wire.length != seats) return null;
    final result = <RaceCounts>[];
    for (final row in wire) {
      if (row is! Map) return null;
      int? read(String key) {
        final n = row[key];
        return n is int && n >= 0 ? n : null;
      }

      final values = [
        'passes',
        'hits',
        'taken',
        'breaches',
        'escapes',
      ].map(read);
      if (values.contains(null)) return null;
      final [passes, hits, taken, breaches, escapes] = values
          .cast<int>()
          .toList();
      result.add(
        RaceCounts(
          passes: passes,
          hits: hits,
          taken: taken,
          breaches: breaches,
          escapes: escapes,
        ),
      );
    }
    return result;
  }
}

/// One title per race for each kind of skill. Hits count instead of accuracy,
/// because a single volley can land several times.
enum RaceAward {
  overtaker('Overtakes', 'overtake'),
  gunner('Hits landed', 'hit landed'),
  survivor('Hits survived', 'hit survived'),
  escapist('Guardian escapes', 'guardian escape');

  const RaceAward(this.label, this._one);
  final String label, _one;

  /// Like "1 hit landed" or "3 hits landed".
  String counted(int n) => '$n ${n == 1 ? _one : label.toLowerCase()}';

  int score(RaceCounts c) => switch (this) {
    overtaker => c.passes,
    gunner => c.hits,
    // Surviving means the hull never broke.
    survivor => c.breaches == 0 ? c.taken : 0,
    escapist => c.escapes,
  };
}

/// Who earned what. Every phone works it out from the same host counts.
class RaceAwards {
  RaceAwards(List<RaceCounts> counts, List<int?> places)
    : winners = {
        for (final award in RaceAward.values)
          award: _best(award, counts, places),
      } {
    int titles(int seat) =>
        winners.values.where((w) => w.contains(seat)).length;
    for (var seat = 0; seat < counts.length; seat++) {
      final place = places[seat];
      if (place == null) continue;
      final best = mvp;
      if (best == null ||
          titles(seat) > titles(best) ||
          titles(seat) == titles(best) && place < places[best]!) {
        mvp = seat;
      }
    }
  }

  /// Seats with the highest count. Empty when nobody did it. Equal counts
  /// share the title, and only a pilot who finished can hold one.
  final Map<RaceAward, List<int>> winners;

  /// The finisher with the most titles, or the better place between equals.
  int? mvp;

  static List<int> _best(
    RaceAward award,
    List<RaceCounts> counts,
    List<int?> places,
  ) {
    var top = 1;
    var seats = <int>[];
    for (var seat = 0; seat < counts.length; seat++) {
      if (places[seat] == null) continue;
      final score = award.score(counts[seat]);
      if (score > top) {
        top = score;
        seats = [];
      }
      if (score == top) seats.add(seat);
    }
    return seats;
  }
}
