// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Japanese (`ja`).
class AppLocalizationsJa extends AppLocalizations {
  AppLocalizationsJa([String locale = 'ja']) : super(locale);

  @override
  String get nearbyPcs => '近くの Mac';

  @override
  String get paired => 'ペア済み';

  @override
  String get tapToConnect => 'タップして接続';

  @override
  String get versionMismatchRow => 'Mac アプリの更新が必要です';

  @override
  String get nothingFound =>
      '同じ Wi-Fi で RemoDeck を起動している Mac が見つかりません。この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）';

  @override
  String get manualConnect => 'QR コード / 手入力で接続';

  @override
  String get pcAppHint => 'Mac 用アプリ: remodeck.vercel.app';

  @override
  String get localNetworkNeeded => 'ローカルネットワークの許可が必要です';

  @override
  String get openSettings => '設定を開く';

  @override
  String get explainLocalNetwork =>
      '同じ Wi-Fi の Mac を探します。次に表示される『ローカルネットワーク』の確認で『許可』を選んでください';

  @override
  String get continueButton => '続ける';

  @override
  String get allowOnMac => 'Mac で許可してください';

  @override
  String get cancel => 'キャンセル';

  @override
  String get connecting => '接続しています…';

  @override
  String get reconnecting => '再接続しています…';

  @override
  String get stop => '中止';

  @override
  String get close => '閉じる';

  @override
  String get switchDevice => '切り替える';

  @override
  String get stopSwitch => 'やめる';

  @override
  String get connect => '接続';

  @override
  String get scanQr => 'QR コードを読み取る';

  @override
  String get closeScanner => '読み取りを閉じる';

  @override
  String get manualInvalid => 'ホスト:ポート の形式で入力してください';

  @override
  String busyMessage(String holder) {
    return '$holder が使用中です。切り替えますか？';
  }

  @override
  String get failureUnreachable =>
      'Mac に接続できませんでした。この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）';

  @override
  String get failureDenied => 'Mac で拒否されました';

  @override
  String get failureTimeout => 'Mac からの応答がありませんでした';

  @override
  String get failureRateLimited => '試行回数が多すぎます。しばらく待ってからお試しください';

  @override
  String get failureNotPaired => 'この Mac とのペアリングが解除されています。もう一度ペアリングしてください';

  @override
  String get failureVersionMismatch => 'Mac アプリを更新してください';

  @override
  String get failureMacIdentityChanged => 'Mac の識別情報が変わりました。同じ Mac か確認してください';

  @override
  String get failureTakenOver => '別のデバイスに切り替えられました';

  @override
  String get failureMacPermissionMissing => 'Mac でアクセシビリティの許可が必要です';

  @override
  String get failureLocalNetworkDenied => 'ローカルネットワークの許可が必要です。設定で許可してください';

  @override
  String get failureBusyPairing => 'Mac で別の接続を確認中です';

  @override
  String get failurePairingLimited => 'しばらく待ってから再度お試しください';

  @override
  String get failureProtocolError => '通信エラーが発生しました。もう一度お試しください';

  @override
  String get failureStorageFailed => 'この Mac の情報を保存できませんでした。もう一度ペアリングしてください';

  @override
  String get failureLocalError => 'この iPhone 側の設定に問題があります。アプリを再起動してください';

  @override
  String get keyboard => 'キーボード';

  @override
  String get shortcuts => 'ショートカット';

  @override
  String get media => 'メディア';

  @override
  String get clipboard => 'コピペ';

  @override
  String get accessibilityBanner => 'Mac のアクセシビリティ許可が必要です';

  @override
  String get settings => '設定';

  @override
  String get trackpad => 'トラックパッド';

  @override
  String get sendToMac => 'Mac に送る';

  @override
  String get copyToPhone => 'iPhone にコピー';

  @override
  String get phoneToMac => 'iPhone → Mac';

  @override
  String get macToPhone => 'Mac → iPhone';

  @override
  String get clipboardEmpty => 'クリップボードは空です';

  @override
  String get clipboardTooLarge => '長すぎて送れません（約6万文字まで）';

  @override
  String get nothingReceived => 'まだ受信していません';

  @override
  String get copied => 'コピーしました';

  @override
  String get connectionConnected => '接続済み';

  @override
  String get connectionConnecting => '接続中';

  @override
  String get connectionDisconnected => '未接続';

  @override
  String get closeSheet => 'シートを閉じる';

  @override
  String get closeShortcuts => 'ショートカットを閉じる';

  @override
  String get shortcutCopy => 'コピー';

  @override
  String get shortcutPaste => 'ペースト';

  @override
  String get shortcutCut => 'カット';

  @override
  String get shortcutUndo => '取り消し';

  @override
  String get shortcutRedo => 'やり直し';

  @override
  String get shortcutSelectAll => 'すべて選択';

  @override
  String get shortcutSave => '保存';

  @override
  String get shortcutFind => '検索';

  @override
  String get shortcutNewTab => '新規タブ';

  @override
  String get shortcutCloseTab => 'タブを閉じる';

  @override
  String get shortcutAppSwitch => 'アプリ切替';

  @override
  String get shortcutDesktopLeft => '左のデスクトップ';

  @override
  String get shortcutDesktopRight => '右のデスクトップ';

  @override
  String get shortcutMissionControl => 'Mission Control';

  @override
  String get liveKeyboardHint => '入力した文字はすぐ Mac に送られます';

  @override
  String get connectedMac => '接続中の Mac';

  @override
  String get disconnectFromMac => 'この Mac から切断';

  @override
  String get display => '表示';

  @override
  String get themeSystem => '自動';

  @override
  String get themeLight => 'ライト';

  @override
  String get themeDark => 'ダーク';

  @override
  String get sensitivity => '感度';

  @override
  String get haptics => '触覚フィードバック';

  @override
  String get invertScroll => 'スクロールの向きを反転';

  @override
  String get thisIphoneName => 'この iPhone の名前';

  @override
  String get save => '保存';

  @override
  String get deviceNameInvalid => '1〜64文字で入力してください';

  @override
  String get pairedPcs => 'ペア済みの Mac';

  @override
  String get noPairedPcs => 'ペア済みの Mac はありません';

  @override
  String get delete => '削除';

  @override
  String get removeAdsNoPrice => '広告を消す';

  @override
  String removeAds(String price) {
    return '広告を消す — $price';
  }

  @override
  String get restorePurchases => '購入を復元';

  @override
  String get proPurchased => 'Pro 購入済み';

  @override
  String get about => '情報';

  @override
  String get version => 'バージョン';

  @override
  String get adPrivacySettings => '広告のプライバシー設定';

  @override
  String get privacyPolicy => 'プライバシーポリシー';

  @override
  String get support => 'サポート';

  @override
  String get saved => '保存しました';

  @override
  String get purchaseUnavailable => '現在購入できません';

  @override
  String get purchaseFailed => '処理に失敗しました';

  @override
  String get nothingToRestore => '復元できる購入はありませんでした';

  @override
  String get purchaseActivated => 'Pro が有効になりました';

  @override
  String get purchaseCanceled => '購入をキャンセルしました';

  @override
  String get purchasePending => '処理しています…';

  @override
  String get productUnavailable => '商品を読み込めませんでした';

  @override
  String get usageGateTitle => 'RemoDeck を続けて使う';

  @override
  String get usageGateBody => '短い広告を見ると、さらに 10 分使えます。Pro にすると広告は表示されなくなります。';

  @override
  String get usageGateWatchAd => '広告を見る（+10 分）';

  @override
  String get usageGateUpgrade => 'Pro にする（広告なし）';

  @override
  String get reconnectingShort => '再接続中…';

  @override
  String get chooseMac => '接続先を選ぶ';

  @override
  String get forgetMacConfirm => 'この Mac の登録を削除しますか？';

  @override
  String get clipboardSendHint => '送るときに iPhone のクリップボードを読み取ります';
}
