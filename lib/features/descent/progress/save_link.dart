/// One save on its way to the cloud. Kept until its fate is known, so a lost
/// reply can never count the same progress twice.
typedef PendingSave = ({
  String id,
  int revision,
  Map<String, dynamic> data,
  bool replace,
});

/// Ties the progress on this phone to one account's cloud save. Stored inside
/// the progress entry itself, so the two can never be saved apart.
class SaveLink {
  const SaveLink({
    required this.account,
    required this.phone,
    this.base,
    this.pending,
  });

  final String account;

  /// This installation. The database remembers what each one delivered.
  final String phone;

  /// The cloud save this phone last had in common with it. Null until the
  /// first save or choice is done.
  final Map<String, dynamic>? base;
  final PendingSave? pending;

  SaveLink settled(Map<String, dynamic> base) =>
      SaveLink(account: account, phone: phone, base: base);
  SaveLink sending(PendingSave? save) =>
      SaveLink(account: account, phone: phone, base: base, pending: save);

  Map<String, dynamic> toMap() => {
    'account': account,
    'phone': phone,
    'base': base,
    if (pending case final p?)
      'pending': {
        'id': p.id,
        'revision': p.revision,
        'data': p.data,
        'replace': p.replace,
      },
  };

  static SaveLink? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final base = raw['base'], pending = raw['pending'];
    return SaveLink(
      account: raw['account'] as String,
      phone: raw['phone'] as String,
      base: base is Map ? jsonMap(base) : null,
      pending: pending is Map
          ? (
              id: pending['id'] as String,
              revision: pending['revision'] as int,
              data: jsonMap(pending['data'] as Map),
              replace: pending['replace'] as bool,
            )
          : null,
    );
  }
}

/// Storage hands maps back with dynamic keys. The network needs strings.
Map<String, dynamic> jsonMap(Map<dynamic, dynamic> m) => {
  for (final e in m.entries) '${e.key}': _json(e.value),
};
Object? _json(Object? v) => switch (v) {
  Map() => jsonMap(v),
  List() => [for (final x in v) _json(x)],
  _ => v,
};

/// Equal content, whatever order the keys come back in.
bool sameSave(Object? a, Object? b) => switch ((a, b)) {
  (Map x, Map y) =>
    x.length == y.length &&
        x.keys.every((k) => y.containsKey(k) && sameSave(x[k], y[k])),
  (List x, List y) =>
    x.length == y.length &&
        [for (var i = 0; i < x.length; i++) i]
            .every((i) => sameSave(x[i], y[i])),
  _ => a == b,
};
