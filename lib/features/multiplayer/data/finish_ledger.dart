/// Tracks host-confirmed crossings at receipt, even when playback is behind.
/// A rejected frame ends the session. A resume keeps the existing ledger.
class FinishLedger {
  final _seats = <int>[];
  final _times = <double>[];

  bool accept(Map frame, int count, Set<int> retired) {
    final order = frame['order'], hulls = frame['hulls'], time = frame['time'];
    if (order is! List ||
        order.length != count ||
        hulls is! List ||
        hulls.length != count ||
        time is! num ||
        !time.isFinite ||
        time < 0) {
      return false;
    }
    final done = frame['type'] == 'finish';
    var seen = 0;
    for (var i = 0; i < count; i++) {
      final seat = order[i];
      if (seat is! int ||
          seat < 0 ||
          seat >= count ||
          (seen & (1 << seat)) != 0) {
        return false;
      }
      seen |= 1 << seat;
      final row = hulls[seat];
      if (row is! List || row.length < 16) return false;
      final value = row[15];
      if (value == null) {
        if (i < _seats.length || (done && !retired.contains(seat))) {
          return false;
        }
        continue;
      }
      if (value is! num ||
          !value.isFinite ||
          value <= 0 ||
          value > time ||
          retired.contains(seat) ||
          i > _seats.length) {
        return false;
      }
      if (i < _seats.length) {
        if (_seats[i] != seat || _times[i] != value) return false;
      } else {
        if (i > 0 && value < _times.last) return false;
        _seats.add(seat);
        _times.add(value.toDouble());
      }
    }
    return true;
  }
}
