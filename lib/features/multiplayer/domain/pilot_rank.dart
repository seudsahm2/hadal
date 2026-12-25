/// What a rating is called. Nothing but the rating decides it, so a rank can
/// also be lost. tools/rank_sim.py shows how many pilots reach each one.
enum PilotRank {
  reef('Reef', 0),
  current('Current', 800),
  trench('Trench', 920),
  abyss('Abyss', 1040),
  kraken('Kraken', 1160),
  leviathan('Leviathan', 1280),
  elite('Hadal Elite', 1400),
  sovereign('Ocean Sovereign', 1520);

  const PilotRank(this.label, this.from);
  final String label;

  /// The first rating of this rank.
  final int from;

  static PilotRank of(int points) =>
      values.lastWhere((r) => points >= r.from, orElse: () => reef);

  /// Null at the top.
  PilotRank? get next => this == values.last ? null : values[index + 1];
}
