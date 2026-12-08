import 'package:flutter_test/flutter_test.dart';
import 'package:remodeck/services/ad_consent.dart';
import 'package:remodeck/services/ad_service.dart';

class FakeConsent implements AdConsent {
  FakeConsent({this.allowed = true, this.optionsRequired = false});
  bool allowed;
  bool optionsRequired;
  int gathers = 0;
  int shown = 0;

  @override
  Future<bool> gather() async {
    gathers++;
    return allowed;
  }

  @override
  Future<bool> privacyOptionsRequired() async => optionsRequired;

  @override
  Future<void> showPrivacyOptions() async => shown++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'no consent: the ad SDK is never started and no ads are allowed',
    () async {
      var started = 0;
      final s = AdService(
        consent: FakeConsent(allowed: false),
        startSdk: () async => started++,
        loadAds: (_) {},
      );
      await s.initialize();
      expect(started, 0);
      expect(s.adsAllowed.value, isFalse);
    },
  );

  test('consent given: the SDK starts and ads are allowed', () async {
    var started = 0;
    final s = AdService(
      consent: FakeConsent(),
      startSdk: () async => started++,
      loadAds: (_) {},
    );
    await s.initialize();
    expect(started, 1);
    expect(s.adsAllowed.value, isTrue);
  });

  test('privacy options are offered only when UMP requires them', () async {
    final c = FakeConsent(optionsRequired: true);
    final s = AdService(consent: c, startSdk: () async {}, loadAds: (_) {});
    await s.initialize();
    expect(s.privacyOptionsRequired.value, isTrue);
    await s.showPrivacyOptions();
    expect(c.shown, 1);

    final s2 = AdService(
      consent: FakeConsent(),
      startSdk: () async {},
      loadAds: (_) {},
    );
    await s2.initialize();
    expect(s2.privacyOptionsRequired.value, isFalse);
  });

  test('changing the choice to no consent stops new ads', () async {
    final c = FakeConsent(optionsRequired: true);
    final s = AdService(consent: c, startSdk: () async {}, loadAds: (_) {});
    await s.initialize();
    expect(s.adsAllowed.value, isTrue);
    c.allowed = false;
    await s.showPrivacyOptions();
    expect(s.adsAllowed.value, isFalse);
  });
}
