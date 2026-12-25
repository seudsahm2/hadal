/// Everything a pilot can say to others. Nobody types, so there is nothing to
/// read before it is shown. The names travel between phone and host, so they
/// stay as they are.
enum QuickMessage {
  ahoy('Ahoy!'),
  luck('Good luck'),
  ready('Ready to dive'),
  moment('One moment'),
  flown('Well flown'),
  close('That was close'),
  blub('Blub…'),
  again('One more dive?');

  const QuickMessage(this.text);
  final String text;

  static final _known = values.asNameMap();

  /// Null for anything else, also from a newer version.
  static QuickMessage? of(Object? name) => _known[name];
}
