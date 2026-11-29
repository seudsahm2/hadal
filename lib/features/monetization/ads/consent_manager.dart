import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Google UMP GDPR/ATT Consent Manager (`Phase 15`).
class ConsentManager {
  ConsentManager._();

  static final ConsentManager instance = ConsentManager._();

  bool _consentReady = false;
  bool get isConsentReady => _consentReady;

  Future<void> gatherConsentAndInitAds() async {
    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest || kIsWeb) {
      _consentReady = true;
      return;
    }

    final completer = Completer<void>();
    try {
      final params = ConsentRequestParameters();
      ConsentInformation.instance.requestConsentInfoUpdate(
        params,
        () async {
          if (await ConsentInformation.instance.isConsentFormAvailable()) {
            ConsentForm.loadAndShowConsentFormIfRequired((_) async {
              await MobileAds.instance.initialize();
              _consentReady = true;
              if (!completer.isCompleted) completer.complete();
            });
          } else {
            await MobileAds.instance.initialize();
            _consentReady = true;
            if (!completer.isCompleted) completer.complete();
          }
        },
        (error) async {
          debugPrint('UMP consent fallback: ${error.message}');
          await MobileAds.instance.initialize();
          _consentReady = true;
          if (!completer.isCompleted) completer.complete();
        },
      );
    } catch (e) {
      debugPrint('ConsentManager skipped: $e');
      _consentReady = true;
      if (!completer.isCompleted) completer.complete();
    }
    return completer.future;
  }
}
