import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';

enum Presence {
  here('In the menus'),
  racing('Racing'),
  away('Not here');

  const Presence(this.label);
  final String label;
}

class Friend {
  const Friend(this.name, {this.now = Presence.away, this.points});
  final String name;
  final Presence now;

  /// Null without a rank.
  final int? points;
}

/// Everything about friends the database tells this pilot, by name.
class FriendsHome {
  const FriendsHome({
    this.named = false,
    this.friends = const [],
    this.asking = const [],
    this.waiting = const [],
    this.blocked = const [],
    this.recent = const [],
    this.rivals = const [],
    this.invites = const [],
  });
  FriendsHome.fromJson(Map<String, dynamic> json)
    : named = json['named'] as bool,
      friends = [
        for (final f in json['friends'] as List)
          Friend(
            f['name'] as String,
            now: Presence.values.asNameMap()[f['now']] ?? Presence.away,
            points: f['points'] as int?,
          ),
      ],
      asking = _names(json['asking']),
      waiting = _names(json['waiting']),
      blocked = _names(json['blocked']),
      recent = _names(json['recent']),
      rivals = _names(json['rivals'] ?? const <Object>[]),
      invites = [
        for (final i in json['invites'] as List)
          (name: i['name'] as String, code: i['code'] as String),
      ];

  static List<String> _names(Object? list) => (list as List).cast<String>();

  /// False for a pilot who never raced online. Friends are found by name.
  final bool named;

  /// Those who are here come first.
  final List<Friend> friends;

  /// Who asks this pilot, and whom this pilot asked.
  final List<String> asking, waiting;
  final List<String> blocked;

  /// Rivals of the last races who are none of the above.
  final List<String> recent;

  /// Whom this pilot marked, friends or not.
  final List<String> rivals;

  /// Friends who wait in a private room, the newest first.
  final List<({String name, String code})> invites;

  bool isFriend(String name) => friends.any((f) => f.name == name);

  /// Without names, because it stands on a button.
  String? get news => invites.isNotEmpty
      ? 'Race invite'
      : asking.isNotEmpty
      ? 'Friend request'
      : null;
}

typedef FriendCall =
    Future<Object?> Function(String function, [Map<String, Object?> params]);

/// Null for a pilot who has not signed in yet.
final friendCallProvider = Provider<FriendCall>(
  (ref) => (function, [params = const {}]) async {
    final client = HadalSupabaseClient.instance.clientOrNull;
    if (client == null) throw StateError('Not connected');
    if (client.auth.currentUser == null) return null;
    return client
        .rpc<Object?>(function, params: params)
        .timeout(const Duration(seconds: 10));
  },
);

/// Asks again and again while something on screen shows friends. Asking is
/// also how friends see that this pilot is here. Nothing asks during a race.
class FriendsWatch extends AutoDisposeAsyncNotifier<FriendsHome> {
  static const every = Duration(seconds: 15);

  Timer? _timer;
  int _asked = 0;
  bool _gone = false;

  @override
  Future<FriendsHome> build() {
    _gone = false;
    final life = AppLifecycleListener(
      onHide: () => _timer?.cancel(),
      onShow: () {
        _start();
        unawaited(refresh());
      },
    );
    ref.onDispose(() {
      _gone = true;
      _timer?.cancel();
      life.dispose();
    });
    _start();
    return _first();
  }

  /// Like [refresh], a slow first answer does not undo a newer one.
  Future<FriendsHome> _first() async {
    final mine = ++_asked;
    final first = await AsyncValue.guard(_load);
    return !_gone && mine != _asked && state.hasValue
        ? state.requireValue
        : first.requireValue;
  }

  void _start() {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => unawaited(refresh()));
  }

  Future<FriendsHome> _load() async {
    final json = await ref.read(friendCallProvider)('friend_home');
    return json == null
        ? const FriendsHome()
        : FriendsHome.fromJson((json as Map).cast<String, dynamic>());
  }

  /// What was known stays on screen while the connection is gone.
  Future<void> refresh() async {
    final mine = ++_asked;
    final next = await AsyncValue.guard(_load);
    // A slow answer from before must not undo a newer one.
    if (_gone || mine != _asked) return;
    if (next.hasValue || !state.hasValue) state = next;
  }

  /// Changes something about one pilot. The answer does not wait for the lists,
  /// because on a weak connection every question can take seconds. Until they
  /// are new too, the pilot is in [friendsBusyProvider]. Throws without a
  /// connection.
  Future<String?> act(String function, Map<String, Object?> params) async {
    final name = params['p_name']! as String;
    final busy = ref.read(friendsBusyProvider.notifier);
    void done() {
      if (busy.mounted) busy.update((names) => {...names}..remove(name));
    }

    busy.update((names) => {...names, name});
    try {
      final answer = await ref.read(friendCallProvider)(function, params);
      unawaited(_gone ? Future.sync(done) : refresh().whenComplete(done));
      return answer as String?;
    } catch (_) {
      done();
      rethrow;
    }
  }
}

/// Pilots about whom something was just asked. Another tap waits for that.
final friendsBusyProvider = StateProvider<Set<String>>((ref) => const {});

final friendsProvider =
    AsyncNotifierProvider.autoDispose<FriendsWatch, FriendsHome>(
      FriendsWatch.new,
    );

/// Friends for a widget that may be covered by another page or by a race. Then
/// it does not ask.
FriendsHome? friendsOnScreen(BuildContext context, WidgetRef ref) =>
    TickerMode.valuesOf(context).enabled
    ? ref.watch(friendsProvider).valueOrNull
    : null;

/// What became of a request, for the pilot who sent it.
String askedText(String name, String? answer) => switch (answer) {
  'sent' => 'Request sent to $name.',
  'friends' => 'You and $name are friends.',
  'unknown' => 'There is no pilot called $name.',
  'self' => 'That is you.',
  'blocked' => 'You blocked $name. Unblock them first.',
  'slow' => 'That was a lot of requests. Try again tomorrow.',
  'full' => 'One of you has 100 friends already.',
  'gone' => '$name does not ask any more.',
  _ => 'Fly one Quick Battle first, so that friends can find you.',
};

String reportedText(String name, String? answer) => switch (answer) {
  'sent' => 'Reported. Thank you for telling us.',
  'again' => 'You reported that already. We will look at it.',
  'unmet' => 'You can report that after a race with $name.',
  'slow' => 'That was a lot of reports. Try again tomorrow.',
  _ => '$name has another name now.',
};

String invitedText(String name, String? answer) => switch (answer) {
  'sent' => 'Invite sent to $name.',
  'slow' => '$name has an invite already. Try again in half a minute.',
  _ => '$name is not your friend any more.',
};
