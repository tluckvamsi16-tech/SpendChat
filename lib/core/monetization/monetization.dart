import 'package:flutter/widgets.dart';

/// Monetization scaffolding. Everything is OFF by default; the app is
/// fully functional without ads or premium.
///
/// To enable AdMob later:
///   1. add `google_mobile_ads` to pubspec and the App ID to the manifests,
///   2. implement [AdService] with real banner/rewarded calls,
///   3. flip [FeatureFlags.adsEnabled] and provide the implementation in
///      `adServiceProvider` (lib/presentation/providers/core_providers.dart).
abstract final class FeatureFlags {
  static const bool adsEnabled = false;
  static const bool premiumEnabled = false;
}

/// Premium features that could be gated in the future.
enum PremiumFeature { unlimitedCards, advancedReports, customCategories, themes }

abstract interface class AdService {
  bool get isEnabled;

  /// Returns a banner widget or null when ads are disabled.
  Widget? banner({required String placement});

  /// Shows a rewarded ad; resolves to true if the reward was earned.
  Future<bool> showRewarded({required String placement});
}

/// Default implementation: never shows anything.
class DisabledAdService implements AdService {
  const DisabledAdService();

  @override
  bool get isEnabled => false;

  @override
  Widget? banner({required String placement}) => null;

  @override
  Future<bool> showRewarded({required String placement}) async => false;
}

abstract interface class PremiumService {
  bool isUnlocked(PremiumFeature feature);
}

/// Default: every feature is free.
class FreePremiumService implements PremiumService {
  const FreePremiumService();

  @override
  bool isUnlocked(PremiumFeature feature) => true;
}

/// Placeholder slot; renders nothing while ads are disabled.
class AdBannerSlot extends StatelessWidget {
  const AdBannerSlot({super.key, required this.service, required this.placement});

  final AdService service;
  final String placement;

  @override
  Widget build(BuildContext context) {
    if (!FeatureFlags.adsEnabled || !service.isEnabled) return const SizedBox.shrink();
    return service.banner(placement: placement) ?? const SizedBox.shrink();
  }
}
