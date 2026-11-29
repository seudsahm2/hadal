import 'package:hadal/features/multiplayer/data/hadal_supabase_client.dart';
import 'package:hadal/features/profile/domain/player_profile.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Abstract auth + cloud profile sync interface for headless testability.
abstract class HadalAuthGateway {
  bool get isSignedIn;
  bool get isAnonymous;
  Future<String?> ensureSignedInAnonymously();
  Future<bool> linkExternalAccount(OAuthProvider provider);
  Future<void> syncLoadoutToCloud(PlayerProfile profile);
}

class SupabaseHadalAuthService implements HadalAuthGateway {
  SupabaseHadalAuthService({HadalSupabaseClient? clientWrapper})
      : _wrapper = clientWrapper ?? HadalSupabaseClient.instance;

  static final SupabaseHadalAuthService instance = SupabaseHadalAuthService();

  final HadalSupabaseClient _wrapper;

  SupabaseClient? get _client => _wrapper.clientOrNull;

  @override
  bool get isSignedIn => _client?.auth.currentSession != null;

  @override
  bool get isAnonymous => _client?.auth.currentUser?.isAnonymous ?? true;

  @override
  Future<String?> ensureSignedInAnonymously() async {
    final client = _client;
    if (client == null) return null;
    final existing = client.auth.currentUser;
    if (existing != null) return existing.id;
    try {
      final res = await client.auth.signInAnonymously();
      return res.user?.id;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> linkExternalAccount(OAuthProvider provider) async {
    final client = _client;
    if (client == null) return false;
    try {
      await ensureSignedInAnonymously();
      await client.auth.linkIdentity(provider);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Serializes only non-competitive loadout fields allowed by RLS.
  static Map<String, dynamic> buildCloudLoadoutPayload({
    required String userId,
    required PlayerProfile profile,
  }) {
    return <String, dynamic>{
      'id': userId,
      'selected_pod_id': profile.selectedPodId,
      'selected_cosmetic_id': profile.selectedCosmeticId,
      'equipped_deck': profile.equippedDeck.map((e) => e.wireId).toList(),
    };
  }

  @override
  Future<void> syncLoadoutToCloud(PlayerProfile profile) async {
    final client = _client;
    if (client == null) return;
    final uid = await ensureSignedInAnonymously();
    if (uid == null) return;
    try {
      await client.from('profiles').upsert(
            buildCloudLoadoutPayload(userId: uid, profile: profile),
          );
    } catch (_) {
      // Offline-safe: local hive_ce remains authoritative when offline.
    }
  }
}
