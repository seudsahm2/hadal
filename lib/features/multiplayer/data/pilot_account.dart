import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:hadal/core/storage/hadal_storage_service.dart';
import 'package:hadal/features/descent/progress/save_sync.dart';
import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/domain/pilot_name.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef Pilot = ({String id, bool guest, String? email});

/// This Google account already opens another pilot.
class GoogleTaken implements Exception {}

/// The account behind the saved session no longer exists.
class AccountGone implements Exception {}

/// True when the server says the account or its session is gone for good.
bool accountGone(AuthException e) =>
    e.code == 'user_not_found' || e.code == 'session_not_found';

abstract class AccountGateway {
  Pilot? get pilot;
  Stream<void> get changes;

  /// Adds Google to the current guest, who keeps everything.
  Future<void> link(String idToken);

  /// Opens the pilot of this Google account, new or existing.
  Future<void> signIn(String idToken);
  Future<void> delete();

  /// Ends the session on this phone, with or without a connection.
  Future<void> signOut();

  /// The name this account races under, if it has one.
  Future<String?> name();
}

class SupabaseAccountGateway implements AccountGateway {
  SupabaseAccountGateway(this._client);
  static const _limit = Duration(seconds: 15);
  final SupabaseClient? _client;
  GoTrueClient get _auth =>
      _client?.auth ?? (throw const AuthException('Accounts are not set up'));

  @override
  Pilot? get pilot => switch (_client?.auth.currentUser) {
    final user? => (id: user.id, guest: user.isAnonymous, email: user.email),
    null => null,
  };

  @override
  Stream<void> get changes =>
      _client?.auth.onAuthStateChange ?? const Stream.empty();

  @override
  Future<void> link(String idToken) async {
    try {
      await _auth
          .linkIdentityWithIdToken(
            provider: OAuthProvider.google,
            idToken: idToken,
          )
          .timeout(_limit);
    } on AuthException catch (e) {
      if (e.code == 'identity_already_exists') {
        // An earlier try may have linked it to this very pilot and lost the
        // reply. The server decides, because a guest is deleted on switching.
        final fresh = await _auth.refreshSession().timeout(_limit);
        if (fresh.user?.isAnonymous == false) return;
        throw GoogleTaken();
      }
      if (accountGone(e)) throw AccountGone();
      rethrow;
    }
  }

  @override
  Future<void> signIn(String idToken) => _auth
      .signInWithIdToken(provider: OAuthProvider.google, idToken: idToken)
      .timeout(_limit);

  @override
  Future<void> delete() => _client!.rpc<void>('delete_account').timeout(_limit);

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // The phone forgets the session first. Only telling the server failed.
    }
  }

  @override
  Future<String?> name() async {
    final row = await _client!
        .from('battle_names')
        .select('display_name')
        .maybeSingle()
        .timeout(_limit);
    return row?['display_name'] as String?;
  }
}

abstract class GooglePicker {
  /// The chosen account's ID token, or null when the pilot closed the sheet.
  Future<String?> pick();

  /// Asks again next time. [revoke] also removes HADAL from the Google account.
  Future<void> forget({bool revoke = false});
}

class NativeGooglePicker implements GooglePicker {
  /// Public identifier of the web client Supabase checks tokens for.
  static const _clientId =
      '803897210393-kddcggrhql92ek4vjiir6fvt8d9vj6sc.apps.googleusercontent.com';
  Future<void>? _ready;
  Future<void> _start() => _ready ??= GoogleSignIn.instance.initialize(
    serverClientId: _clientId,
  );

  @override
  Future<String?> pick() async {
    await _start();
    try {
      final account = await GoogleSignIn.instance.authenticate();
      return account.authentication.idToken ??
          (throw const AuthException('Google sent no token'));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  @override
  Future<void> forget({bool revoke = false}) async {
    await _start();
    await (revoke
        ? GoogleSignIn.instance.disconnect()
        : GoogleSignIn.instance.signOut());
  }
}

class AccountState {
  const AccountState(
    this.pilot, {
    this.busy = false,
    this.taken = false,
    this.message = '',
  });
  final Pilot? pilot;
  final bool busy;

  /// The chosen Google account has its own pilot. Waits for a yes to switch.
  final bool taken;
  final String message;
}

/// Google sign-in is optional. It only makes a pilot recoverable.
class PilotAccount extends Notifier<AccountState> {
  late AccountGateway _gateway;
  late GooglePicker _google;
  String? _token;

  @override
  AccountState build() {
    _gateway = ref.watch(accountGatewayProvider);
    _google = ref.watch(googlePickerProvider);
    final changes = _gateway.changes.listen((_) {
      // An action in progress reports its own end.
      if (!state.busy) _show();
    }, onError: (_) {});
    ref.onDispose(changes.cancel);
    return AccountState(_gateway.pilot);
  }

  void _show({String message = '', bool taken = false}) =>
      state = AccountState(_gateway.pilot, message: message, taken: taken);

  Future<void> _act(String failed, Future<void> Function() action) async {
    if (state.busy) return;
    state = AccountState(_gateway.pilot, busy: true, taken: state.taken);
    try {
      await action();
      if (state.busy) _show();
    } catch (_) {
      _show(message: failed);
    }
  }

  static const _offline =
      'Google sign-in did not work. Check your connection and try again.';

  Future<void> connectGoogle() => _act(_offline, () async {
    final token = await _google.pick();
    if (token == null) {
      _show(message: 'Google sign-in was closed.');
      return;
    }
    if (_gateway.pilot == null) {
      await _open(token);
      return;
    }
    try {
      await _gateway.link(token);
    } on GoogleTaken {
      _token = token;
      _show(taken: true);
    } on AccountGone {
      await _gateway.signOut();
      await _open(token);
    }
  });

  /// Leaves the guest for the pilot of the chosen Google account. The guest
  /// goes first: nobody could open it again, and it would hold its name.
  Future<void> switchPilot() => _act(_offline, () async {
    final token = _token;
    if (token == null) return;
    // Only ever a guest. A pilot with Google can be opened again.
    if (_gateway.pilot?.guest ?? false) {
      await _gateway.delete();
      await _gateway.signOut();
    }
    await _open(token);
    _token = null;
  });

  Future<void> cancelSwitch() => _act('', () async {
    _token = null;
    await _forget();
    _show();
  });

  Future<void> _open(String token) async {
    await _gateway.signIn(token);
    try {
      if (await _gateway.name() case final name?) await _rename(name);
    } catch (_) {
      // The host still refuses a name that is not this pilot's.
    }
  }

  Future<void> signOut() => _act('Could not sign out. Try again.', () async {
    await ref.read(saveSyncProvider.notifier).sync();
    await _gateway.signOut();
    await _forget();
    await _rename('');
  });

  Future<void> deleteAccount() =>
      _act('Nothing was deleted. Check your connection and try again.', () async {
        await _gateway.delete();
        await _gateway.signOut();
        await _forget(revoke: true);
        await _rename('');
      });

  /// The name belongs to the account. The next guest picks a free one.
  Future<void> _rename(String name) => HadalStorageService.instance.writeMap(
    onlinePilotKey,
    {if (name.isNotEmpty) 'name': name},
  );

  Future<void> _forget({bool revoke = false}) async {
    try {
      await _google.forget(revoke: revoke);
    } catch (_) {
      // Google only remembers the last choice. The account is already closed.
    }
  }
}

final accountGatewayProvider = Provider<AccountGateway>(
  (ref) => SupabaseAccountGateway(HadalSupabaseClient.instance.clientOrNull),
);
final googlePickerProvider = Provider<GooglePicker>(
  (ref) => NativeGooglePicker(),
);
final pilotAccountProvider = NotifierProvider<PilotAccount, AccountState>(
  PilotAccount.new,
);
