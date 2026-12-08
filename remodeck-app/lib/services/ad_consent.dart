import 'dart:async';

import 'package:google_mobile_ads/google_mobile_ads.dart';

/// Ad consent (GDPR etc.) through Google's User Messaging Platform.
///
/// The consent message itself is set up in the AdMob console
/// (Privacy & messaging); UMP shows it only where it is required.
abstract class AdConsent {
  /// Updates the consent state, shows the consent form if required, and
  /// returns whether ads may be requested.
  Future<bool> gather();

  /// Whether the user must be able to change their choice from the app.
  Future<bool> privacyOptionsRequired();

  /// Shows the form where the user can change their choice.
  Future<void> showPrivacyOptions();
}

class UmpAdConsent implements AdConsent {
  @override
  Future<bool> gather() async {
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () => ConsentForm.loadAndShowConsentFormIfRequired((_) {
        if (!done.isCompleted) done.complete();
      }),
      (_) {
        // Offline etc.: fall back to the consent stored from earlier runs.
        if (!done.isCompleted) done.complete();
      },
    );
    await done.future;
    return ConsentInformation.instance.canRequestAds();
  }

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() {
    final done = Completer<void>();
    ConsentForm.showPrivacyOptionsForm((_) {
      if (!done.isCompleted) done.complete();
    });
    return done.future;
  }
}
