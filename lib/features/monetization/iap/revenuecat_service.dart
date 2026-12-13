import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:hadal/core/constants/game_constants.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

/// Product metadata for HADAL Supply Bay (`Phase 15`).
class HadalStoreProduct {
  const HadalStoreProduct({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.priceLabel,
    required this.isNonConsumable,
  });

  final String id;
  final String title;
  final String subtitle;
  final String priceLabel;
  final bool isNonConsumable;

  static const List<HadalStoreProduct> catalog = [
    HadalStoreProduct(
      id: GameConstants.iapNoAdsLicense,
      title: 'AD-FREE RELAY LICENSE',
      subtitle: 'Removes all interstitials + unlocks Abyssal Gold Hull',
      priceLabel: r'$4.99',
      isNonConsumable: true,
    ),
    HadalStoreProduct(
      id: GameConstants.iapTacticalPack,
      title: 'TACTICAL PROTOCOL PACK',
      subtitle: 'Unlocks full Sabotage Deck + +500 Aether-Shards',
      priceLabel: r'$2.99',
      isNonConsumable: true,
    ),
    HadalStoreProduct(
      id: GameConstants.iapSeasonPass,
      title: 'TRENCH SEASON PASS (30D)',
      subtitle: '30-tier Abyssal reward track + +1,200 Shards',
      priceLabel: r'$4.99',
      isNonConsumable: true,
    ),
    HadalStoreProduct(
      id: GameConstants.iapShardsSmall,
      title: '600 AETHER-SHARDS',
      subtitle: 'Accelerate Hangar hull & cosmetic unlocks',
      priceLabel: r'$0.99',
      isNonConsumable: false,
    ),
    HadalStoreProduct(
      id: GameConstants.iapShardsLarge,
      title: '2,500 AETHER-SHARDS',
      subtitle: 'Best value salvage crate for Specter Mk-IV',
      priceLabel: r'$3.49',
      isNonConsumable: false,
    ),
  ];
}

abstract class RevenueCatGateway {
  Future<bool> purchaseProduct(String productId);
  Future<Set<String>> restoreEntitlements();
}

class MockRevenueCatGateway implements RevenueCatGateway {
  final Set<String> ownedProducts = <String>{};

  @override
  Future<bool> purchaseProduct(String productId) async {
    ownedProducts.add(productId);
    return true;
  }

  @override
  Future<Set<String>> restoreEntitlements() async => ownedProducts;
}

/// RevenueCat IAP service with offline/sandbox-safe fallback.
class RevenueCatService {
  RevenueCatService({RevenueCatGateway? gateway}) : _gateway = gateway;

  static final RevenueCatService instance = RevenueCatService();

  static const String _androidApiKey =
      String.fromEnvironment('REVENUECAT_ANDROID_KEY');
  static const String _iosApiKey =
      String.fromEnvironment('REVENUECAT_IOS_KEY');

  final RevenueCatGateway? _gateway;
  bool _configured = false;

  bool get isConfigured => _configured;

  Future<void> initialize() async {
    if (_configured) return;
    final isTest =
        WidgetsBinding.instance.runtimeType.toString().contains('Test');
    if (isTest || kIsWeb) return;

    final apiKey = Platform.isIOS ? _iosApiKey : _androidApiKey;
    if (apiKey.isEmpty) return;

    try {
      await Purchases.configure(PurchasesConfiguration(apiKey));
      _configured = true;
    } catch (e) {
      debugPrint('RevenueCat offline-safe skip: $e');
    }
  }

  Future<bool> purchase(String productId) async {
    final gw = _gateway;
    if (gw != null) return gw.purchaseProduct(productId);
    if (!_configured) {
      // Sandbox/local preview mode when RevenueCat keys aren't configured yet
      return kDebugMode;
    }
    try {
      final products = await Purchases.getProducts([productId]);
      if (products.isEmpty) return false;
      final result = await Purchases.purchase(
        PurchaseParams.storeProduct(products.first),
      );
      return result.customerInfo.entitlements.active.isNotEmpty ||
          result.customerInfo.allPurchasedProductIdentifiers.contains(
            productId,
          );
    } catch (_) {
      return false;
    }
  }

  Future<Set<String>> restore() async {
    final gw = _gateway;
    if (gw != null) return gw.restoreEntitlements();
    if (!_configured) return <String>{};
    try {
      final info = await Purchases.restorePurchases();
      return info.allPurchasedProductIdentifiers.toSet();
    } catch (_) {
      return <String>{};
    }
  }
}
