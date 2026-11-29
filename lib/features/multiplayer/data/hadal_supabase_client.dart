import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Offline-safe Supabase bootstrap (`Phase 13`).
///
/// Reads `SUPABASE_URL` and `SUPABASE_ANON_KEY` via `String.fromEnvironment`.
/// When credentials are empty, offline, or inside `flutter test`, initializes
/// gracefully in offline-safe mode without throwing exceptions.
class HadalSupabaseClient {
  HadalSupabaseClient._();

  static final HadalSupabaseClient instance = HadalSupabaseClient._();

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  bool _initialized = false;
  bool _onlineReady = false;

  bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  bool get isOnlineReady => _onlineReady;

  SupabaseClient? get clientOrNull =>
      _onlineReady ? Supabase.instance.client : null;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest || !isConfigured) {
      _onlineReady = false;
      return;
    }

    try {
      await Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabaseAnonKey,
      );
      _onlineReady = true;
    } catch (e) {
      debugPrint('HadalSupabaseClient offline-safe fallback: $e');
      _onlineReady = false;
    }
  }
}
