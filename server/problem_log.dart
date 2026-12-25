/// Unexpected errors of a running host. One pilot or race must not take the
/// others down, so the host goes on, and this makes the cause visible.
class ProblemLog {
  ProblemLog(this._write);
  final void Function(String) _write;
  final _seen = <String, int>{};

  void call(String where, Object error, StackTrace stack) {
    // Exceptions can quote what a phone sent. Errors are about our own code.
    final what = error is Error ? '$error' : '${error.runtimeType}';
    final frames = '$stack'.trim().split('\n').take(12).join(' | ');
    final problem = 'PROBLEM $where: $what | $frames';
    final times = _seen[problem] = (_seen[problem] ?? 0) + 1;
    // The same one can come back sixty times a second.
    if (times == 1 || times % 3600 == 0) _write('$problem | seen $times');
    if (_seen.length > 200) _seen.remove(_seen.keys.first);
  }
}
