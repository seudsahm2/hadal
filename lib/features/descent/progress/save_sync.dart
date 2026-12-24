import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hadal/core/new_uuid.dart';
import 'package:hadal/features/descent/progress/descent_progress.dart';
import 'package:hadal/features/descent/progress/progress_merge.dart';
import 'package:hadal/features/descent/progress/save_link.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef CloudSave = ({
  int revision,
  Map<String, dynamic> data,

  /// The last save this phone got through, even if another came after it.
  String? delivered,
});

/// The account's side of saving. Calls throw when the network or server fails.
abstract class SaveGateway {
  /// The signed-in account, or null while the pilot only plays offline.
  String? get account;

  /// Fires once at the start, then whenever an account signs in or out.
  Stream<void> get changes;
  Future<({CloudSave? save, int lumen})> load(String phone);

  /// Returns the new revision, or 0 when another phone saved first.
  Future<int> save(String phone, PendingSave save);
}

class SupabaseSaveGateway implements SaveGateway {
  SupabaseSaveGateway(this._client);
  static const _limit = Duration(seconds: 15);
  final SupabaseClient? _client;

  @override
  String? get account => _client?.auth.currentUser?.id;

  @override
  Stream<void> get changes =>
      _client?.auth.onAuthStateChange
          .map((e) => e.session?.user.id)
          .distinct() ??
      const Stream.empty();

  @override
  Future<({CloudSave? save, int lumen})> load(String phone) async {
    final reply = await _client!
        .rpc<Map<String, dynamic>>('load_progress', params: {'p_phone': phone})
        .timeout(_limit);
    final save = reply['save'] as Map<String, dynamic>?;
    return (
      save: save == null
          ? null
          : (
              revision: save['revision'] as int,
              data: save['data'] as Map<String, dynamic>,
              delivered: save['delivered'] as String?,
            ),
      lumen: reply['lumen'] as int,
    );
  }

  @override
  Future<int> save(String phone, PendingSave save) => _client!
      .rpc<int>(
        'save_progress',
        params: {
          'p_revision': save.revision,
          'p_phone': phone,
          'p_save_id': save.id,
          'p_data': save.data,
          'p_replace': save.replace,
        },
      )
      .timeout(_limit);
}

enum SaveStatus {
  /// No account yet: progress lives on this phone only.
  local,
  saving,
  saved,

  /// The last try failed. It runs again by itself.
  waiting,

  /// This phone and the account hold different progress.
  choose,

  /// The account's save comes from a newer version of the game.
  update,

  /// Developer tools touched this save.
  developer,
}

class SaveState {
  const SaveState(this.status, {this.cloud});
  final SaveStatus status;

  /// The account's save, set only while the pilot has to choose.
  final CloudSave? cloud;
}

/// Keeps the account's save in step with this phone. Play never waits for it.
class SaveSync extends Notifier<SaveState> {
  /// Long enough to gather a burst of purchases into one save.
  static const quiet = Duration(seconds: 20);

  late SaveGateway _gateway;
  Timer? _timer;
  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  int _failures = 0;

  DescentProgressController get _progress =>
      ref.read(descentProgressProvider.notifier);

  @override
  SaveState build() {
    _gateway = ref.watch(saveGatewayProvider);
    _disposed = false;
    final changes = _gateway.changes.listen(
      (_) => unawaited(sync()),
      onError: (_) {},
    );
    final life = AppLifecycleListener(
      onPause: () => unawaited(sync()),
      onResume: () => unawaited(sync()),
    );
    ref.listen(descentProgressProvider, (_, next) {
      if (_gateway.account == null || next.developer) return;
      if (sameSave(next.toCloud(), _progress.link?.base)) return;
      // A failed try already has its own, longer wait.
      if (_failures == 0) _later(quiet);
    });
    ref.onDispose(() {
      _disposed = true;
      _timer?.cancel();
      changes.cancel();
      life.dispose();
    });
    return const SaveState(SaveStatus.local);
  }

  void _later(Duration wait) {
    _timer?.cancel();
    _timer = Timer(wait, () => unawaited(sync()));
  }

  /// Runs one pass at a time. A call during a pass asks for one more.
  Future<void> sync() {
    if (_disposed) return Future.value();
    if (_running case final running?) {
      _again = true;
      return running;
    }
    return _running = _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    do {
      _again = false;
      _timer?.cancel();
      final account = _gateway.account;
      if (account == null) {
        state = const SaveState(SaveStatus.local);
        return;
      }
      // An open choice stays on screen while it is checked again.
      if (state.status != SaveStatus.choose) {
        state = const SaveState(SaveStatus.saving);
      }
      try {
        final result = await _pass(account);
        if (_disposed) return;
        _failures = 0;
        if (result == null) {
          _again = true;
        } else {
          state = result;
        }
      } catch (_) {
        if (_disposed) return;
        if (state.status != SaveStatus.choose) {
          state = const SaveState(SaveStatus.waiting);
        }
        _later(Duration(minutes: math.min(1 << _failures, 16)));
        _failures = math.min(_failures + 1, 4);
        return;
      }
    } while (_again && !_disposed);
  }

  /// Null when the account changed on the way.
  Future<SaveState?> _pass(String account) async {
    for (var attempt = 0; attempt < 4; attempt++) {
      final old = _progress.link;
      var link = old?.account == account
          ? old!
          : SaveLink(account: account, phone: old?.phone ?? newUuid());
      final reply = await _gateway.load(link.phone);
      if (_disposed || _gateway.account != account) return null;
      // A choice made while this was loading comes first.
      if (!identical(_progress.link, old)) continue;
      var cloud = reply.save;
      _progress.setOnlineLumen(reply.lumen);
      if (ref.read(descentProgressProvider).developer) {
        return const SaveState(SaveStatus.developer);
      }
      if (cloud != null &&
          (cloud.data['v'] as int) > DescentProgress.version) {
        return const SaveState(SaveStatus.update);
      }

      // First settle the save whose reply never came.
      if (link.pending case final sent?) {
        if (cloud?.delivered == sent.id) {
          link = link.settled(sent.data);
        } else if ((cloud?.revision ?? 0) == sent.revision) {
          final (next, saved) = await _send(link, sent, account);
          if (saved == null) continue;
          link = next;
          cloud = saved;
        } else {
          link = link.sending(null);
        }
      }

      // Read after the last wait, so play in between is included.
      final mine = ref.read(descentProgressProvider);
      if (cloud != null && !sameSave(cloud.data, link.base)) {
        final theirs = DescentProgress.fromMap(cloud.data);
        final base = link.base;
        if (base != null) {
          await _progress.adopt(
            mergeProgress(
              base: DescentProgress.fromMap(base),
              mine: mine,
              theirs: theirs,
            ),
            link.settled(cloud.data),
          );
        } else if (mine.untouched) {
          await _progress.adopt(theirs, link.settled(cloud.data));
        } else if (sameSave(mine.toCloud(), cloud.data)) {
          await _progress.setLink(link.settled(cloud.data));
        } else {
          return SaveState(SaveStatus.choose, cloud: cloud);
        }
        link = _progress.link!;
      }

      if (_disposed || _gateway.account != account) return null;
      final data = ref.read(descentProgressProvider).toCloud();
      if (cloud != null && sameSave(data, link.base)) {
        if (!identical(link, _progress.link)) await _progress.setLink(link);
        return const SaveState(SaveStatus.saved);
      }
      final (_, saved) = await _send(link, (
        id: newUuid(),
        revision: cloud?.revision ?? 0,
        data: data,
        replace: false,
      ), account);
      if (saved != null) return const SaveState(SaveStatus.saved);
    }
    throw StateError('Other phones keep saving first');
  }

  /// Writes the save down before sending it. Null when another phone was first.
  Future<(SaveLink, CloudSave?)> _send(
    SaveLink link,
    PendingSave save,
    String account,
  ) async {
    final sending = link.sending(save);
    await _progress.setLink(sending);
    if (_disposed || _gateway.account != account) return (sending, null);
    final revision = await _gateway.save(link.phone, save);
    if (_disposed || revision == 0) return (sending, null);
    final settled = link.settled(save.data);
    // Still wanted, unless the pilot chose otherwise meanwhile.
    if (identical(_progress.link, sending)) await _progress.setLink(settled);
    return (
      settled,
      (revision: revision, data: save.data, delivered: save.id),
    );
  }

  /// Continues with the account's save. This phone's own is put aside.
  Future<void> useCloud() async {
    final cloud = state.cloud, account = _gateway.account;
    if (cloud == null || account == null) return;
    final phone = _progress.link?.phone ?? newUuid();
    state = const SaveState(SaveStatus.saving);
    await _progress.keepReplaced();
    await _progress.adopt(
      DescentProgress.fromMap(cloud.data),
      SaveLink(account: account, phone: phone, base: cloud.data),
    );
    await sync();
  }

  /// Continues with this phone's save. The database puts the other one aside.
  Future<void> usePhone() async {
    final cloud = state.cloud, account = _gateway.account;
    if (cloud == null || account == null) return;
    state = const SaveState(SaveStatus.saving);
    await _progress.setLink(
      SaveLink(
        account: account,
        phone: _progress.link?.phone ?? newUuid(),
        pending: (
          id: newUuid(),
          revision: cloud.revision,
          data: ref.read(descentProgressProvider).toCloud(),
          replace: true,
        ),
      ),
    );
    await sync();
  }
}

final saveGatewayProvider = Provider<SaveGateway>(
  (ref) => SupabaseSaveGateway(HadalSupabaseClient.instance.clientOrNull),
);

final saveSyncProvider = NotifierProvider<SaveSync, SaveState>(SaveSync.new);
