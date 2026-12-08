import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ja.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ja'),
  ];

  /// No description provided for @nearbyPcs.
  ///
  /// In ja, this message translates to:
  /// **'近くの Mac'**
  String get nearbyPcs;

  /// No description provided for @paired.
  ///
  /// In ja, this message translates to:
  /// **'ペア済み'**
  String get paired;

  /// No description provided for @tapToConnect.
  ///
  /// In ja, this message translates to:
  /// **'タップして接続'**
  String get tapToConnect;

  /// No description provided for @versionMismatchRow.
  ///
  /// In ja, this message translates to:
  /// **'Mac アプリの更新が必要です'**
  String get versionMismatchRow;

  /// No description provided for @nothingFound.
  ///
  /// In ja, this message translates to:
  /// **'同じ Wi-Fi で RemoDeck を起動している Mac が見つかりません。この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）'**
  String get nothingFound;

  /// No description provided for @manualConnect.
  ///
  /// In ja, this message translates to:
  /// **'QR コード / 手入力で接続'**
  String get manualConnect;

  /// No description provided for @pcAppHint.
  ///
  /// In ja, this message translates to:
  /// **'Mac 用アプリ: remodeck.vercel.app'**
  String get pcAppHint;

  /// No description provided for @localNetworkNeeded.
  ///
  /// In ja, this message translates to:
  /// **'ローカルネットワークの許可が必要です'**
  String get localNetworkNeeded;

  /// No description provided for @openSettings.
  ///
  /// In ja, this message translates to:
  /// **'設定を開く'**
  String get openSettings;

  /// No description provided for @explainLocalNetwork.
  ///
  /// In ja, this message translates to:
  /// **'同じ Wi-Fi の Mac を探します。次に表示される『ローカルネットワーク』の確認で『許可』を選んでください'**
  String get explainLocalNetwork;

  /// No description provided for @continueButton.
  ///
  /// In ja, this message translates to:
  /// **'続ける'**
  String get continueButton;

  /// No description provided for @allowOnMac.
  ///
  /// In ja, this message translates to:
  /// **'Mac で許可してください'**
  String get allowOnMac;

  /// No description provided for @cancel.
  ///
  /// In ja, this message translates to:
  /// **'キャンセル'**
  String get cancel;

  /// No description provided for @connecting.
  ///
  /// In ja, this message translates to:
  /// **'接続しています…'**
  String get connecting;

  /// No description provided for @reconnecting.
  ///
  /// In ja, this message translates to:
  /// **'再接続しています…'**
  String get reconnecting;

  /// No description provided for @stop.
  ///
  /// In ja, this message translates to:
  /// **'中止'**
  String get stop;

  /// No description provided for @close.
  ///
  /// In ja, this message translates to:
  /// **'閉じる'**
  String get close;

  /// No description provided for @switchDevice.
  ///
  /// In ja, this message translates to:
  /// **'切り替える'**
  String get switchDevice;

  /// No description provided for @stopSwitch.
  ///
  /// In ja, this message translates to:
  /// **'やめる'**
  String get stopSwitch;

  /// No description provided for @connect.
  ///
  /// In ja, this message translates to:
  /// **'接続'**
  String get connect;

  /// No description provided for @scanQr.
  ///
  /// In ja, this message translates to:
  /// **'QR コードを読み取る'**
  String get scanQr;

  /// No description provided for @closeScanner.
  ///
  /// In ja, this message translates to:
  /// **'読み取りを閉じる'**
  String get closeScanner;

  /// No description provided for @manualInvalid.
  ///
  /// In ja, this message translates to:
  /// **'ホスト:ポート の形式で入力してください'**
  String get manualInvalid;

  /// No description provided for @busyMessage.
  ///
  /// In ja, this message translates to:
  /// **'{holder} が使用中です。切り替えますか？'**
  String busyMessage(String holder);

  /// No description provided for @failureUnreachable.
  ///
  /// In ja, this message translates to:
  /// **'Mac に接続できませんでした。この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）'**
  String get failureUnreachable;

  /// No description provided for @failureDenied.
  ///
  /// In ja, this message translates to:
  /// **'Mac で拒否されました'**
  String get failureDenied;

  /// No description provided for @failureTimeout.
  ///
  /// In ja, this message translates to:
  /// **'Mac からの応答がありませんでした'**
  String get failureTimeout;

  /// No description provided for @failureRateLimited.
  ///
  /// In ja, this message translates to:
  /// **'試行回数が多すぎます。しばらく待ってからお試しください'**
  String get failureRateLimited;

  /// No description provided for @failureNotPaired.
  ///
  /// In ja, this message translates to:
  /// **'この Mac とのペアリングが解除されています。もう一度ペアリングしてください'**
  String get failureNotPaired;

  /// No description provided for @failureVersionMismatch.
  ///
  /// In ja, this message translates to:
  /// **'Mac アプリを更新してください'**
  String get failureVersionMismatch;

  /// No description provided for @failureMacIdentityChanged.
  ///
  /// In ja, this message translates to:
  /// **'Mac の識別情報が変わりました。同じ Mac か確認してください'**
  String get failureMacIdentityChanged;

  /// No description provided for @failureTakenOver.
  ///
  /// In ja, this message translates to:
  /// **'別のデバイスに切り替えられました'**
  String get failureTakenOver;

  /// No description provided for @failureMacPermissionMissing.
  ///
  /// In ja, this message translates to:
  /// **'Mac でアクセシビリティの許可が必要です'**
  String get failureMacPermissionMissing;

  /// No description provided for @failureLocalNetworkDenied.
  ///
  /// In ja, this message translates to:
  /// **'ローカルネットワークの許可が必要です。設定で許可してください'**
  String get failureLocalNetworkDenied;

  /// No description provided for @failureBusyPairing.
  ///
  /// In ja, this message translates to:
  /// **'Mac で別の接続を確認中です'**
  String get failureBusyPairing;

  /// No description provided for @failurePairingLimited.
  ///
  /// In ja, this message translates to:
  /// **'しばらく待ってから再度お試しください'**
  String get failurePairingLimited;

  /// No description provided for @failureProtocolError.
  ///
  /// In ja, this message translates to:
  /// **'通信エラーが発生しました。もう一度お試しください'**
  String get failureProtocolError;

  /// No description provided for @failureStorageFailed.
  ///
  /// In ja, this message translates to:
  /// **'この Mac の情報を保存できませんでした。もう一度ペアリングしてください'**
  String get failureStorageFailed;

  /// No description provided for @failureLocalError.
  ///
  /// In ja, this message translates to:
  /// **'この iPhone 側の設定に問題があります。アプリを再起動してください'**
  String get failureLocalError;

  /// No description provided for @keyboard.
  ///
  /// In ja, this message translates to:
  /// **'キーボード'**
  String get keyboard;

  /// No description provided for @shortcuts.
  ///
  /// In ja, this message translates to:
  /// **'ショートカット'**
  String get shortcuts;

  /// No description provided for @media.
  ///
  /// In ja, this message translates to:
  /// **'メディア'**
  String get media;

  /// No description provided for @clipboard.
  ///
  /// In ja, this message translates to:
  /// **'コピペ'**
  String get clipboard;

  /// No description provided for @accessibilityBanner.
  ///
  /// In ja, this message translates to:
  /// **'Mac のアクセシビリティ許可が必要です'**
  String get accessibilityBanner;

  /// No description provided for @settings.
  ///
  /// In ja, this message translates to:
  /// **'設定'**
  String get settings;

  /// No description provided for @trackpad.
  ///
  /// In ja, this message translates to:
  /// **'トラックパッド'**
  String get trackpad;

  /// No description provided for @sendToMac.
  ///
  /// In ja, this message translates to:
  /// **'Mac に送る'**
  String get sendToMac;

  /// No description provided for @copyToPhone.
  ///
  /// In ja, this message translates to:
  /// **'iPhone にコピー'**
  String get copyToPhone;

  /// No description provided for @phoneToMac.
  ///
  /// In ja, this message translates to:
  /// **'iPhone → Mac'**
  String get phoneToMac;

  /// No description provided for @macToPhone.
  ///
  /// In ja, this message translates to:
  /// **'Mac → iPhone'**
  String get macToPhone;

  /// No description provided for @clipboardEmpty.
  ///
  /// In ja, this message translates to:
  /// **'クリップボードは空です'**
  String get clipboardEmpty;

  /// No description provided for @clipboardTooLarge.
  ///
  /// In ja, this message translates to:
  /// **'長すぎて送れません（約6万文字まで）'**
  String get clipboardTooLarge;

  /// No description provided for @nothingReceived.
  ///
  /// In ja, this message translates to:
  /// **'まだ受信していません'**
  String get nothingReceived;

  /// No description provided for @copied.
  ///
  /// In ja, this message translates to:
  /// **'コピーしました'**
  String get copied;

  /// No description provided for @connectionConnected.
  ///
  /// In ja, this message translates to:
  /// **'接続済み'**
  String get connectionConnected;

  /// No description provided for @connectionConnecting.
  ///
  /// In ja, this message translates to:
  /// **'接続中'**
  String get connectionConnecting;

  /// No description provided for @connectionDisconnected.
  ///
  /// In ja, this message translates to:
  /// **'未接続'**
  String get connectionDisconnected;

  /// No description provided for @closeSheet.
  ///
  /// In ja, this message translates to:
  /// **'シートを閉じる'**
  String get closeSheet;

  /// No description provided for @closeShortcuts.
  ///
  /// In ja, this message translates to:
  /// **'ショートカットを閉じる'**
  String get closeShortcuts;

  /// No description provided for @shortcutCopy.
  ///
  /// In ja, this message translates to:
  /// **'コピー'**
  String get shortcutCopy;

  /// No description provided for @shortcutPaste.
  ///
  /// In ja, this message translates to:
  /// **'ペースト'**
  String get shortcutPaste;

  /// No description provided for @shortcutCut.
  ///
  /// In ja, this message translates to:
  /// **'カット'**
  String get shortcutCut;

  /// No description provided for @shortcutUndo.
  ///
  /// In ja, this message translates to:
  /// **'取り消し'**
  String get shortcutUndo;

  /// No description provided for @shortcutRedo.
  ///
  /// In ja, this message translates to:
  /// **'やり直し'**
  String get shortcutRedo;

  /// No description provided for @shortcutSelectAll.
  ///
  /// In ja, this message translates to:
  /// **'すべて選択'**
  String get shortcutSelectAll;

  /// No description provided for @shortcutSave.
  ///
  /// In ja, this message translates to:
  /// **'保存'**
  String get shortcutSave;

  /// No description provided for @shortcutFind.
  ///
  /// In ja, this message translates to:
  /// **'検索'**
  String get shortcutFind;

  /// No description provided for @shortcutNewTab.
  ///
  /// In ja, this message translates to:
  /// **'新規タブ'**
  String get shortcutNewTab;

  /// No description provided for @shortcutCloseTab.
  ///
  /// In ja, this message translates to:
  /// **'タブを閉じる'**
  String get shortcutCloseTab;

  /// No description provided for @shortcutAppSwitch.
  ///
  /// In ja, this message translates to:
  /// **'アプリ切替'**
  String get shortcutAppSwitch;

  /// No description provided for @shortcutDesktopLeft.
  ///
  /// In ja, this message translates to:
  /// **'左のデスクトップ'**
  String get shortcutDesktopLeft;

  /// No description provided for @shortcutDesktopRight.
  ///
  /// In ja, this message translates to:
  /// **'右のデスクトップ'**
  String get shortcutDesktopRight;

  /// No description provided for @shortcutMissionControl.
  ///
  /// In ja, this message translates to:
  /// **'Mission Control'**
  String get shortcutMissionControl;

  /// No description provided for @liveKeyboardHint.
  ///
  /// In ja, this message translates to:
  /// **'入力した文字はすぐ Mac に送られます'**
  String get liveKeyboardHint;

  /// No description provided for @connectedMac.
  ///
  /// In ja, this message translates to:
  /// **'接続中の Mac'**
  String get connectedMac;

  /// No description provided for @disconnectFromMac.
  ///
  /// In ja, this message translates to:
  /// **'この Mac から切断'**
  String get disconnectFromMac;

  /// No description provided for @display.
  ///
  /// In ja, this message translates to:
  /// **'表示'**
  String get display;

  /// No description provided for @themeSystem.
  ///
  /// In ja, this message translates to:
  /// **'自動'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In ja, this message translates to:
  /// **'ライト'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In ja, this message translates to:
  /// **'ダーク'**
  String get themeDark;

  /// No description provided for @sensitivity.
  ///
  /// In ja, this message translates to:
  /// **'感度'**
  String get sensitivity;

  /// No description provided for @haptics.
  ///
  /// In ja, this message translates to:
  /// **'触覚フィードバック'**
  String get haptics;

  /// No description provided for @invertScroll.
  ///
  /// In ja, this message translates to:
  /// **'スクロールの向きを反転'**
  String get invertScroll;

  /// No description provided for @thisIphoneName.
  ///
  /// In ja, this message translates to:
  /// **'この iPhone の名前'**
  String get thisIphoneName;

  /// No description provided for @save.
  ///
  /// In ja, this message translates to:
  /// **'保存'**
  String get save;

  /// No description provided for @deviceNameInvalid.
  ///
  /// In ja, this message translates to:
  /// **'1〜64文字で入力してください'**
  String get deviceNameInvalid;

  /// No description provided for @pairedPcs.
  ///
  /// In ja, this message translates to:
  /// **'ペア済みの Mac'**
  String get pairedPcs;

  /// No description provided for @noPairedPcs.
  ///
  /// In ja, this message translates to:
  /// **'ペア済みの Mac はありません'**
  String get noPairedPcs;

  /// No description provided for @delete.
  ///
  /// In ja, this message translates to:
  /// **'削除'**
  String get delete;

  /// No description provided for @removeAdsNoPrice.
  ///
  /// In ja, this message translates to:
  /// **'広告を消す'**
  String get removeAdsNoPrice;

  /// No description provided for @removeAds.
  ///
  /// In ja, this message translates to:
  /// **'広告を消す — {price}'**
  String removeAds(String price);

  /// No description provided for @restorePurchases.
  ///
  /// In ja, this message translates to:
  /// **'購入を復元'**
  String get restorePurchases;

  /// No description provided for @proPurchased.
  ///
  /// In ja, this message translates to:
  /// **'Pro 購入済み'**
  String get proPurchased;

  /// No description provided for @about.
  ///
  /// In ja, this message translates to:
  /// **'情報'**
  String get about;

  /// No description provided for @version.
  ///
  /// In ja, this message translates to:
  /// **'バージョン'**
  String get version;

  /// No description provided for @adPrivacySettings.
  ///
  /// In ja, this message translates to:
  /// **'広告のプライバシー設定'**
  String get adPrivacySettings;

  /// No description provided for @privacyPolicy.
  ///
  /// In ja, this message translates to:
  /// **'プライバシーポリシー'**
  String get privacyPolicy;

  /// No description provided for @support.
  ///
  /// In ja, this message translates to:
  /// **'サポート'**
  String get support;

  /// No description provided for @saved.
  ///
  /// In ja, this message translates to:
  /// **'保存しました'**
  String get saved;

  /// No description provided for @purchaseUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'現在購入できません'**
  String get purchaseUnavailable;

  /// No description provided for @purchaseFailed.
  ///
  /// In ja, this message translates to:
  /// **'処理に失敗しました'**
  String get purchaseFailed;

  /// No description provided for @nothingToRestore.
  ///
  /// In ja, this message translates to:
  /// **'復元できる購入はありませんでした'**
  String get nothingToRestore;

  /// No description provided for @purchaseActivated.
  ///
  /// In ja, this message translates to:
  /// **'Pro が有効になりました'**
  String get purchaseActivated;

  /// No description provided for @purchaseCanceled.
  ///
  /// In ja, this message translates to:
  /// **'購入をキャンセルしました'**
  String get purchaseCanceled;

  /// No description provided for @purchasePending.
  ///
  /// In ja, this message translates to:
  /// **'処理しています…'**
  String get purchasePending;

  /// No description provided for @productUnavailable.
  ///
  /// In ja, this message translates to:
  /// **'商品を読み込めませんでした'**
  String get productUnavailable;

  /// No description provided for @usageGateTitle.
  ///
  /// In ja, this message translates to:
  /// **'RemoDeck を続けて使う'**
  String get usageGateTitle;

  /// No description provided for @usageGateBody.
  ///
  /// In ja, this message translates to:
  /// **'短い広告を見ると、さらに 10 分使えます。Pro にすると広告は表示されなくなります。'**
  String get usageGateBody;

  /// No description provided for @usageGateWatchAd.
  ///
  /// In ja, this message translates to:
  /// **'広告を見る（+10 分）'**
  String get usageGateWatchAd;

  /// No description provided for @usageGateUpgrade.
  ///
  /// In ja, this message translates to:
  /// **'Pro にする（広告なし）'**
  String get usageGateUpgrade;

  /// No description provided for @reconnectingShort.
  ///
  /// In ja, this message translates to:
  /// **'再接続中…'**
  String get reconnectingShort;

  /// No description provided for @chooseMac.
  ///
  /// In ja, this message translates to:
  /// **'接続先を選ぶ'**
  String get chooseMac;

  /// No description provided for @forgetMacConfirm.
  ///
  /// In ja, this message translates to:
  /// **'この Mac の登録を削除しますか？'**
  String get forgetMacConfirm;

  /// No description provided for @clipboardSendHint.
  ///
  /// In ja, this message translates to:
  /// **'送るときに iPhone のクリップボードを読み取ります'**
  String get clipboardSendHint;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'ja'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'ja':
      return AppLocalizationsJa();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
