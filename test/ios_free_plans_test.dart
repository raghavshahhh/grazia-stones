import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grazia_stones/core/providers/ai_usage_provider.dart';
import 'package:grazia_stones/core/services/billing_service.dart';

/// iOS launches free-only (guideline 3.1.1): no paywall or "upgrade" wording until App Store products exist.
void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('iPhone does not sell plans while iosPlansLive is off', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(BillingService.iosPlansLive, isFalse);
    expect(BillingService.sellsPlans, isFalse);
  });

  test('Android still sells plans', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(BillingService.sellsPlans, isTrue);
  });

  test('limit message drops "upgrade" when nothing can be bought', () {
    final body = {
      'code': 'daily_limit',
      'usage': {'plan': 'free', 'dailyLimit': 3, 'dailyUsed': 3},
    };
    expect(limitReachedMessage(body, canUpgrade: false), isNot(contains('upgrade')));
    expect(limitReachedMessage(body), contains('upgrade'));
  });
}
