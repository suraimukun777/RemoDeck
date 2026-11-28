/// Fixed UI strings (Japanese). Task 9 moves these to ARB.
library;

import '../services/remote_session.dart';

const kNearbyPcs = '近くの PC';
const kPaired = 'ペア済み';
const kTapToConnect = 'タップして接続';
const kVersionMismatchRow = 'Mac アプリの更新が必要です';
const kSearching = '探しています…';
const kNothingFound =
    '同じ Wi-Fi で RemoDeck を起動している Mac が見つかりません。'
    'この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）';
const kManualConnect = 'QR コード / 手入力で接続';
const kPcAppHint = 'PC 用アプリ: remodeck.vercel.app';
const kLocalNetworkNeeded = 'ローカルネットワークの許可が必要です';
const kOpenSettings = '設定を開く';
const kExplainLocalNetwork =
    '同じ Wi-Fi の Mac を探します。次に表示される『ローカルネットワーク』の確認で『許可』を選んでください';
const kContinue = '続ける';
const kAllowOnMac = 'Mac で許可してください';
const kCancel = 'キャンセル';
const kConnecting = '接続しています…';
const kReconnecting = '再接続しています…';
const kStop = '中止';
const kClose = '閉じる';
const kSwitch = '切り替える';
const kStopSwitch = 'やめる';
const kConnect = '接続';
const kScanQr = 'QR コードを読み取る';
const kCloseScanner = '読み取りを閉じる';
const kManualHint = '192.168.1.100:8765';
const kManualInvalid = 'ホスト:ポート の形式で入力してください';

String busyMessage(String holder) => '$holder が使用中です。切り替えますか？';

/// "482913" -> "482 913".
String groupSas(String sas) =>
    sas.length == 6 ? '${sas.substring(0, 3)} ${sas.substring(3)}' : sas;

String failureMessage(SessionFailure f) => switch (f) {
  SessionFailure.unreachable =>
    'Mac に接続できませんでした。この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）',
  SessionFailure.denied => 'Mac で拒否されました',
  SessionFailure.timeout => 'Mac からの応答がありませんでした',
  SessionFailure.rateLimited => '試行回数が多すぎます。しばらく待ってからお試しください',
  SessionFailure.notPaired => 'この Mac とのペアリングが解除されています。もう一度ペアリングしてください',
  SessionFailure.versionMismatch => 'Mac アプリを更新してください',
  SessionFailure.macIdentityChanged => 'Mac の識別情報が変わりました。同じ Mac か確認してください',
  SessionFailure.takenOver => '別のデバイスに切り替えられました',
  SessionFailure.macPermissionMissing => 'Mac でアクセシビリティの許可が必要です',
  SessionFailure.localNetworkDenied => 'ローカルネットワークの許可が必要です。設定で許可してください',
  SessionFailure.busyPairing => 'Mac で別の接続を確認中です',
  SessionFailure.pairingLimited => 'しばらく待ってから再度お試しください',
  SessionFailure.protocolError => '通信エラーが発生しました。もう一度お試しください',
  SessionFailure.storageFailed => 'この Mac の情報を保存できませんでした。もう一度ペアリングしてください',
  SessionFailure.localError => 'この iPhone 側の設定に問題があります。アプリを再起動してください',
};

// Control screen
const kKeyboard = 'キーボード';
const kShortcuts = 'ショートカット';
const kMedia = 'メディア';
const kClipboard = 'コピペ';
const kAccessibilityBanner = 'Mac のアクセシビリティ許可が必要です';
const kSettings = '設定';
const kTrackpad = 'トラックパッド';
const kSendToMac = 'Mac に送る';
const kCopyToPhone = 'iPhone にコピー';
const kPhoneToMac = 'iPhone → Mac';
const kMacToPhone = 'Mac → iPhone';
const kClipboardEmpty = 'クリップボードは空です';
const kNothingReceived = 'まだ受信していません';
const kCopied = 'コピーしました';

/// Short single-line labels for shortcut ids (see `shortcuts.dart`).
const kShortcutLabels = <String, String>{
  'copy': 'コピー',
  'paste': 'ペースト',
  'cut': 'カット',
  'undo': '取り消し',
  'redo': 'やり直し',
  'select_all': 'すべて選択',
  'save': '保存',
  'find': '検索',
  'new_tab': '新規タブ',
  'close_tab': 'タブを閉じる',
  'app_switch': 'アプリ切替',
  'desktop_left': '左のデスクトップ',
  'desktop_right': '右のデスクトップ',
  'mission_control': 'Mission Control',
};

// Live keyboard
const kLiveKeyboardHint = '入力した文字はすぐ Mac に送られます';

/// Accessory bar key labels, keyed by PROTOCOL §6.3 key name.
const kAccessoryKeyLabels = <String, String>{
  'esc': 'esc',
  'tab': 'tab',
  'cmd': '⌘',
  'opt': '⌥',
  'ctrl': '⌃',
  'shift': '⇧',
  'left': '←',
  'up': '↑',
  'down': '↓',
  'right': '→',
  'backspace': '⌫',
};

// Settings
const kConnectedMac = '接続中の Mac';
const kDisconnectFromMac = 'この Mac から切断';
const kDisplay = '表示';
const kThemeSystem = 'iPhone に合わせる';
const kThemeLight = 'ライト';
const kThemeDark = 'ダーク';
const kTrackpadSection = 'トラックパッド';
const kSensitivity = '感度';
const kHaptics = '触覚フィードバック';
const kThisIphoneName = 'この iPhone の名前';
const kSave = '保存';
const kDeviceNameInvalid = '1〜64文字で入力してください';
const kPairedPcs = 'ペア済みの PC';
const kNoPairedPcs = 'ペア済みの PC はありません';
const kDelete = '削除';
const kProSection = 'RemoDeck Pro';
const kRemoveAdsPrefix = '広告を消す — ';
const kRestorePurchases = '購入を復元';
const kProPurchased = 'Pro 購入済み';
const kAbout = '情報';
const kVersion = 'バージョン';
const kPrivacyPolicy = 'プライバシーポリシー';
const kSupport = 'サポート';
const kSaved = '保存しました';
const kPurchaseUnavailable = '現在購入できません';
const kPurchaseFailed = '処理に失敗しました';
const kNothingToRestore = '復元できる購入はありませんでした';
