import 'dart:async';

import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/multiplayer/data/pilot_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum ShelfIdentity { guest, linked, disabled, rateLimited, unavailable }

/// Only the dock's explicit account action can create a new guest. A saved
/// session must be validated before the dock reports a successful connection.
class ShelfAccount {
  ShelfAccount._();
  static final instance = ShelfAccount._();
  Future<ShelfIdentity>? _pending;

  Future<ShelfIdentity> connect() {
    final request = _pending ??= _verify().whenComplete(() => _pending = null);
    // A slow signup may still finish. Reuse the same request on retry.
    return request.timeout(
      const Duration(seconds: 15),
      onTimeout: () => ShelfIdentity.unavailable,
    );
  }

  Future<ShelfIdentity> _verify() async {
    try {
      final backend = HadalSupabaseClient.instance;
      await backend.initialize();
      final client = backend.clientOrNull;
      if (client == null) return ShelfIdentity.unavailable;
      final saved = client.auth.currentSession;
      if (saved == null) {
        await client.auth.signInAnonymously();
      } else if (saved.isExpired) {
        await client.auth.refreshSession();
      }
      final User? user;
      try {
        user = (await client.auth.getUser()).user;
      } on AuthException catch (error) {
        if (!accountGone(error)) rethrow;
        // Deleted on another phone. Without this the dead session would block
        // online play until it expires. The next try starts a new guest.
        await client.auth.signOut(scope: SignOutScope.local);
        return ShelfIdentity.unavailable;
      }
      if (user == null || user.id != client.auth.currentUser?.id) {
        return ShelfIdentity.unavailable;
      }
      // Preserve existing loadouts and every competitive field.
      final profiles = client.from('profiles');
      await profiles.upsert({'id': user.id}, ignoreDuplicates: true);
      final row = await profiles.select('id').eq('id', user.id).single();
      if (row['id'] != user.id) return ShelfIdentity.unavailable;
      return user.isAnonymous ? ShelfIdentity.guest : ShelfIdentity.linked;
    } on AuthException catch (error) {
      if (error.code == 'anonymous_provider_disabled' ||
          error.code == 'signup_disabled') {
        return ShelfIdentity.disabled;
      }
      if (error.statusCode == '429') return ShelfIdentity.rateLimited;
      return ShelfIdentity.unavailable;
    } catch (_) {
      return ShelfIdentity.unavailable;
    }
  }
}
