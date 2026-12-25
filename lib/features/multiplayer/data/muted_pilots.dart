import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';

/// Whose quick messages this phone does not show. Nobody is told.
class Muted {
  const Muted({this.everybody = false, this.names = const {}});
  final bool everybody;
  final Set<String> names;

  bool hides(String name) => everybody || names.contains(name);
}

class MutedPilots extends Notifier<Muted> {
  static const _key = 'muted_pilots', _most = 200;

  @override
  Muted build() {
    final saved = HadalStorageService.instance.readMap(_key);
    return Muted(
      everybody: saved?['everybody'] == true,
      names: {...?(saved?['names'] as List?)?.whereType<String>()},
    );
  }

  void mute(String name, bool muted) {
    final names = {...state.names}..remove(name);
    if (muted) names.add(name);
    _save(
      Muted(
        everybody: state.everybody,
        // The oldest are forgotten first.
        names: names
            .skip(names.length > _most ? names.length - _most : 0)
            .toSet(),
      ),
    );
  }

  void muteEverybody(bool muted) =>
      _save(Muted(everybody: muted, names: state.names));

  void _save(Muted next) {
    state = next;
    unawaited(
      HadalStorageService.instance.writeMap(_key, {
        'everybody': next.everybody,
        'names': next.names.toList(),
      }),
    );
  }
}

final mutedProvider = NotifierProvider<MutedPilots, Muted>(MutedPilots.new);
