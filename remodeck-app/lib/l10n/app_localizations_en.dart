// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get nearbyPcs => 'Nearby Macs';

  @override
  String get paired => 'Paired';

  @override
  String get tapToConnect => 'Tap to connect';

  @override
  String get versionMismatchRow => 'Mac app update required';

  @override
  String get nothingFound =>
      'No Mac running RemoDeck was found on this Wi-Fi. This network may block connections (e.g. work or public Wi-Fi).';

  @override
  String get manualConnect => 'Connect via QR code or address';

  @override
  String get pcAppHint => 'Mac app: remodeck.vercel.app';

  @override
  String get localNetworkNeeded => 'Local Network access is required';

  @override
  String get openSettings => 'Open Settings';

  @override
  String get explainLocalNetwork =>
      'RemoDeck looks for Macs on the same Wi-Fi. When asked about Local Network access next, choose Allow.';

  @override
  String get continueButton => 'Continue';

  @override
  String get allowOnMac => 'Approve on your Mac';

  @override
  String get cancel => 'Cancel';

  @override
  String get connecting => 'Connecting…';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String get stop => 'Stop';

  @override
  String get close => 'Close';

  @override
  String get switchDevice => 'Switch';

  @override
  String get stopSwitch => 'Not now';

  @override
  String get connect => 'Connect';

  @override
  String get scanQr => 'Scan QR code';

  @override
  String get closeScanner => 'Close scanner';

  @override
  String get manualInvalid => 'Enter as host:port';

  @override
  String busyMessage(String holder) {
    return '$holder is using this Mac. Switch to this iPhone?';
  }

  @override
  String get failureUnreachable =>
      'Couldn\'t connect to the Mac. This network may block connections (e.g. work or public Wi-Fi).';

  @override
  String get failureDenied => 'Declined on the Mac';

  @override
  String get failureTimeout => 'The Mac didn\'t respond';

  @override
  String get failureRateLimited =>
      'Too many attempts. Please wait a moment and try again.';

  @override
  String get failureNotPaired =>
      'This Mac is no longer paired. Please pair again.';

  @override
  String get failureVersionMismatch => 'Please update the Mac app';

  @override
  String get failureMacIdentityChanged =>
      'The Mac\'s identity has changed. Make sure it\'s the same Mac.';

  @override
  String get failureTakenOver => 'Another device took over the Mac';

  @override
  String get failureMacPermissionMissing =>
      'Accessibility permission is needed on the Mac';

  @override
  String get failureLocalNetworkDenied =>
      'Local Network access is required. Allow it in Settings.';

  @override
  String get failureBusyPairing => 'The Mac is confirming another connection';

  @override
  String get failurePairingLimited => 'Please wait a moment and try again';

  @override
  String get failureProtocolError =>
      'A communication error occurred. Please try again.';

  @override
  String get failureStorageFailed =>
      'Couldn\'t save this Mac\'s info. Please pair again.';

  @override
  String get failureLocalError =>
      'Something is wrong on this iPhone. Please restart the app.';

  @override
  String get keyboard => 'Keyboard';

  @override
  String get shortcuts => 'Shortcuts';

  @override
  String get media => 'Media';

  @override
  String get clipboard => 'Clipboard';

  @override
  String get accessibilityBanner => 'Allow Accessibility on the Mac';

  @override
  String get settings => 'Settings';

  @override
  String get trackpad => 'Trackpad';

  @override
  String get sendToMac => 'Send to Mac';

  @override
  String get copyToPhone => 'Copy to iPhone';

  @override
  String get phoneToMac => 'iPhone → Mac';

  @override
  String get macToPhone => 'Mac → iPhone';

  @override
  String get clipboardEmpty => 'Clipboard is empty';

  @override
  String get clipboardTooLarge =>
      'Too long to send (about 60,000 characters max)';

  @override
  String get nothingReceived => 'Nothing received yet';

  @override
  String get copied => 'Copied';

  @override
  String get connectionConnected => 'Connected';

  @override
  String get connectionConnecting => 'Connecting';

  @override
  String get connectionDisconnected => 'Disconnected';

  @override
  String get closeSheet => 'Close sheet';

  @override
  String get closeShortcuts => 'Close shortcuts';

  @override
  String get shortcutCopy => 'Copy';

  @override
  String get shortcutPaste => 'Paste';

  @override
  String get shortcutCut => 'Cut';

  @override
  String get shortcutUndo => 'Undo';

  @override
  String get shortcutRedo => 'Redo';

  @override
  String get shortcutSelectAll => 'Select All';

  @override
  String get shortcutSave => 'Save';

  @override
  String get shortcutFind => 'Find';

  @override
  String get shortcutNewTab => 'New Tab';

  @override
  String get shortcutCloseTab => 'Close Tab';

  @override
  String get shortcutAppSwitch => 'App Switcher';

  @override
  String get shortcutDesktopLeft => 'Desktop Left';

  @override
  String get shortcutDesktopRight => 'Desktop Right';

  @override
  String get shortcutMissionControl => 'Mission Control';

  @override
  String get liveKeyboardHint => 'What you type goes to the Mac instantly';

  @override
  String get connectedMac => 'Connected Mac';

  @override
  String get disconnectFromMac => 'Disconnect from this Mac';

  @override
  String get display => 'Appearance';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get sensitivity => 'Speed';

  @override
  String get haptics => 'Haptic Feedback';

  @override
  String get invertScroll => 'Reverse Scrolling';

  @override
  String get thisIphoneName => 'This iPhone\'s Name';

  @override
  String get save => 'Save';

  @override
  String get deviceNameInvalid => 'Enter 1–64 characters';

  @override
  String get pairedPcs => 'Paired Macs';

  @override
  String get noPairedPcs => 'No paired Macs';

  @override
  String get delete => 'Delete';

  @override
  String get removeAdsNoPrice => 'Remove Ads';

  @override
  String removeAds(String price) {
    return 'Remove Ads — $price';
  }

  @override
  String get restorePurchases => 'Restore Purchases';

  @override
  String get proPurchased => 'Pro Purchased';

  @override
  String get about => 'About';

  @override
  String get version => 'Version';

  @override
  String get adPrivacySettings => 'Ad Privacy Settings';

  @override
  String get privacyPolicy => 'Privacy Policy';

  @override
  String get support => 'Support';

  @override
  String get saved => 'Saved';

  @override
  String get purchaseUnavailable => 'Purchases are unavailable right now';

  @override
  String get purchaseFailed => 'Something went wrong';

  @override
  String get nothingToRestore => 'No purchases to restore';

  @override
  String get purchaseActivated => 'Pro activated';

  @override
  String get purchaseCanceled => 'Purchase canceled';

  @override
  String get purchasePending => 'Processing…';

  @override
  String get productUnavailable => 'Product not available';

  @override
  String get usageGateTitle => 'Keep Using RemoDeck';

  @override
  String get usageGateBody =>
      'Watch a short ad to keep using RemoDeck for another 10 minutes, or upgrade to Pro to remove ads for good.';

  @override
  String get usageGateWatchAd => 'Watch Ad (+10 min)';

  @override
  String get usageGateUpgrade => 'Upgrade to Pro (No Ads)';

  @override
  String get reconnectingShort => 'Reconnecting…';

  @override
  String get chooseMac => 'Choose a Mac';

  @override
  String get forgetMacConfirm => 'Remove this Mac?';

  @override
  String get clipboardSendHint =>
      'Your iPhone clipboard is read only when you send.';
}
