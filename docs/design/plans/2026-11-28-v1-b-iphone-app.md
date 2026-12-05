# RemoDeck v1 — 計画B: iPhone アプリ（接続・操作画面・テーマ・課金）実装計画

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Flutter アプリを新プロトコル（自動検出・許可制ペアリング・暗号化・自動再接続）に対応させ、操作画面をトラックパッド中心＋その場で送るキーボードに作り直し、テーマ3択・日英対応・「Pro＝広告なしのみ」に整理する。

**Architecture:** 暗号とプロトコルは `lib/protocol/`（純 Dart、計画A の `protocol/test-vectors.json` で Swift 実装と相互検証）。接続は `RemoteSession` が一手に持ち、WebSocket は差し替え可能な `WireSocket` 越しに使う（テストでは Dart で書いた偽 Mac を相手にする）。画面は `ControlScreen` 1枚＋下から出るシート群。色は `ThemeExtension` に集約し、ライト／ダークを切り替える。

**Tech Stack:** Flutter 3.29.2 / Dart 3.7、`cryptography`、`flutter_secure_storage`、`bonsoir`、`device_info_plus`、`flutter_localizations`＋`intl`（ARB）、既存の `web_socket_channel`・`mobile_scanner`・`shared_preferences`・`google_mobile_ads`・`in_app_purchase`

**Spec:** `docs/superpowers/specs/2026-11-28-remodeck-v1-mac-and-ux-design.md`（§4, §6, §7）。プロトコルの正本は `protocol/PROTOCOL.md`（計画A Task 1）。

**前提:** 計画A の Task 1〜3 が完了していること（`protocol/PROTOCOL.md` と `protocol/test-vectors.json` が存在）。結合確認（Task 5 以降の手動確認）には計画A の Task 7 以降の Mac アプリが必要。

## Global Constraints

- 対象は iOS（Android はビルドが通る状態を保つだけ）。iOS 最低バージョンは現状 12.0、追加パッケージが要求する場合のみ 13.0 に上げる。
- Bonjour サービス型 `_remodeck._tcp`（`Info.plist` の `NSBonjourServices` に宣言済み）。`NSLocalNetworkUsageDescription` は日英で意味が伝わる文に更新。
- QR／手入力の形式: `remodeck://<host>:<port>?id=<macId>`（`id` は省略可）。手入力は `<host>:<port>`。
- 確認コードは6桁を `482 913` のように3桁区切りで表示。許可待ちは60秒。
- 自動再接続: アプリ前面中は 0.5, 1, 2, 4, 8, 10, 10… 秒で再試行。前面復帰時は即時。目標は前面復帰から1秒以内に操作可能。PIN は存在しない。
- 失敗は必ず理由を画面に出す（下記 `SessionFailure` すべてに日英の文言）。
- ショートカットは接続先 OS に合わせる（`os == "macos"` なら `cmd`、それ以外は `ctrl`）。固定一覧、無料で全部使える。
- Pro は広告なしのみ。商品 ID `remodeck_pro`、価格表示はストアの値（取得失敗時の仮表示は `$2.99`）。
- 広告: 2026-11-28 実装の仕組み（`lib/services/ad_service.dart`、`lib/app.dart` の15分ダイアログ）を引き継ぐ。ダイアログはトラックパッドに指が触れている間は出さず、指が離れた時点で出す。
- テーマ: 「iPhone に合わせる（既定）／ライト／ダーク」。無料。
- 言語: 日本語・英語（端末設定に従う）。**ボタン・タブ・見出し・ラベルは1行に収める**（`maxLines: 1` ＋ `overflow: TextOverflow.ellipsis`、ただし固定文言は ellipsis にならない長さに言い換える。省略してよいのは PC 名・端末名だけ）。幅 375pt（iPhone SE 第3世代）で日英とも確認。
- 「加速度」設定、鍵マーク付きロック項目、Pro 限定のタブ／履歴／ショートカット制限は削除。
- 既存の `ad_service.dart` の広告 ID とテスト ID の切り替えは変更しない。

## Review Focus

1. **iOS の「ローカルネットワーク」許可を拒否された**: 一覧が空のまま黙らず、「設定でローカルネットワークを許可してください」と設定を開くボタンを出す → Task 4 のテスト `localNetworkDeniedShowsSettingsHint`。
2. **ペアリング待ちの途中でアプリを閉じる／Mac が拒否する／60秒放置**: 待機画面が残り続けず、理由つきで一覧に戻る → Task 5 のテスト `denialAndTimeoutReturnToListWithReason`。
3. **日本語入力の変換中**: 未確定文字が Mac に送られず、確定時に1回だけ送られる。変換候補を選び直しても二重送信しない → Task 7 のテスト `composingTextIsNotSentUntilCommitted`。
4. **同じ名前の Mac が2台ある／Mac が DHCP で IP が変わった**: `macId` で区別し、保存済み Mac を IP ではなく ID で再発見して自動接続する → Task 3 のテスト `rediscoversPairedMacByIdAfterIpChange`。
5. **長い PC 名・長い端末名**: 上部バーやダイアログで折り返さず「…」で省略される → Task 9 のテスト `noLabelWrapsAt375ptInJaAndEn`。

---

## ファイル構成（remodeck-app/ 相対）

```
lib/protocol/handshake.dart      # 鍵導出・SAS（Swift Handshake と同じ式）
lib/protocol/frame_cipher.dart   # 暗号フレーム
lib/protocol/wire.dart           # hello / hello_ack / Mac からのメッセージ
lib/models/message.dart          # 既存。auth/ping 以外はそのまま、auth を削除、takeover を追加
lib/services/identity_store.dart # iPhone の長期鍵と表示名
lib/services/paired_mac_store.dart
lib/services/discovery_service.dart
lib/services/remote_session.dart # websocket_service.dart を置き換え
lib/services/settings_store.dart # テーマ・感度・触覚・（加速度/darkMode bool を削除）
lib/services/pro_service.dart    # 変更なし
lib/services/purchase_service.dart  # 仮価格 $2.99 に
lib/services/ad_service.dart     # 変更なし
lib/input/live_input_differ.dart # キーボード入力の差分計算（純ロジック）
lib/input/shortcuts.dart         # OS 別ショートカット一覧
lib/theme.dart                   # RemoDeckColors（ThemeExtension）とライト／ダーク ThemeData
lib/l10n/app_ja.arb, app_en.arb, l10n.yaml
lib/app.dart                     # ルーティング、ライフサイクル、広告ゲート
lib/screens/connect_screen.dart  # 作り直し（近くの PC 一覧＋予備経路）
lib/screens/pairing_screen.dart  # 許可待ち・SAS 表示
lib/screens/control_screen.dart  # home_screen.dart を置き換え
lib/screens/settings_screen.dart # 作り直し
lib/widgets/trackpad.dart        # L/R のみ、Space 行削除、指の接触を通知
lib/widgets/action_bar.dart      # キーボード／ショートカット／メディア／コピペ
lib/widgets/live_keyboard.dart   # 隠し TextField＋アクセサリ段
lib/widgets/key_accessory_bar.dart
lib/widgets/shortcuts_sheet.dart
lib/widgets/media_sheet.dart     # media_panel.dart を移設
lib/widgets/clipboard_sheet.dart # clipboard_panel.dart を移設
lib/widgets/connection_indicator.dart  # 状態表示を新 SessionState に合わせる
削除: lib/screens/home_screen.dart, lib/services/websocket_service.dart, lib/services/connection_store.dart,
      lib/widgets/keyboard_panel.dart, lib/widgets/shortcut_grid.dart と対応するテスト
```

---

### Task 1: Dart 版ハンドシェイク・暗号フレーム（Swift と相互検証）

**Files:**
- Modify: `pubspec.yaml`（`cryptography`, `flutter_secure_storage`, `bonsoir`, `device_info_plus`, `flutter_localizations`, `intl` を追加）
- Create: `lib/protocol/handshake.dart`, `lib/protocol/frame_cipher.dart`, `lib/protocol/wire.dart`
- Test: `test/protocol/handshake_test.dart`, `test/protocol/frame_cipher_test.dart`

**Interfaces:**
- Produces:
  - `class SessionKeys { final SecretKey initiatorToResponder; final SecretKey responderToInitiator; final String sas; }`
  - `Future<SessionKeys> deriveSessionKeys({required bool isInitiator, required SimpleKeyPair localStatic, required SimpleKeyPair localEphemeral, required SimplePublicKey remoteStatic, required SimplePublicKey remoteEphemeral, required List<int> helloBytes, required List<int> helloAckBytes})`
  - `String macIdFromPublicKey(List<int> publicKeyBytes)`
  - `class FrameCipher { FrameCipher({required SecretKey sendKey, required SecretKey receiveKey}); Future<Uint8List> seal(List<int> plaintext); Future<Uint8List> open(List<int> frame); static const maxFrameBytes = 65536; }`、`class FrameException implements Exception { final FrameError kind; }`、`enum FrameError { tooLarge, tooShort, replay, authenticationFailed }`
  - `class Hello { mode, name, staticPub, ephemeralPub; String toJson(); }`、`class HelloAck { v, name, os, id, staticPub, ephemeralPub; static HelloAck fromJson(String) }`
  - `sealed class MacMessage`（`Connected(name, os)`, `PairResult(approved, reason)`, `Busy(holder)`, `MacError(code)`, `Pong`, `ClipboardFromMac(text)`）と `MacMessage.decode(List<int> utf8Json)`

- [ ] **Step 1: 失敗するテストを書く**

```dart
test('matches committed test vectors (keys + sas)', ...);   // File('../protocol/test-vectors.json') の全 case
test('opens committed frames', ...);                         // frames[].frame を open → plaintext 一致
test('rejects replayed counter', ...);                       // FrameError.replay
test('rejects tampered frame', ...);                         // FrameError.authenticationFailed
test('rejects oversized frame', ...);                        // 65537 バイト → FrameError.tooLarge
test('initiator and responder agree', ...);                  // ランダム鍵で両役 derive → 一致、sas は 6 桁
```

- [ ] **Step 2: `flutter pub get && flutter test test/protocol` で FAIL を確認**
- [ ] **Step 3: `protocol/PROTOCOL.md` の式どおり実装（`X25519()`, `Hkdf(hmac: Hmac.sha256(), outputLength: n)`, `Chacha20.poly1305Aead()`）。nonce は 4 バイトのゼロ＋counter big-endian**
- [ ] **Step 4: PASS を確認**
- [ ] **Step 5: Commit** — `git commit -m "feat(app): Dart handshake and encrypted frames verified against Swift vectors"`

---

### Task 2: iPhone の鍵・表示名・ペア済み Mac の保存

**Files:**
- Create: `lib/services/identity_store.dart`, `lib/services/paired_mac_store.dart`
- Test: `test/services/identity_store_test.dart`, `test/services/paired_mac_store_test.dart`

**Interfaces:**
- Produces:
  - `abstract class SecureKV { Future<String?> read(String k); Future<void> write(String k, String v); Future<void> delete(String k); }`、実装 `FlutterSecureKV`（`flutter_secure_storage`）と `MemorySecureKV`（テスト用）
  - `class IdentityStore { IdentityStore(SecureKV kv, {Future<String> Function()? modelName}); Future<SimpleKeyPair> loadOrCreateKey(); Future<String> displayName(); Future<void> setDisplayName(String name); }`（既定の表示名は `device_info_plus` の `IosDeviceInfo.modelName`、取れなければ `"iPhone"`）
  - `class PairedMac { final String id; final String name; final List<int> publicKey; final String? lastHost; final int? lastPort; final DateTime pairedAt; }`
  - `class PairedMacStore { PairedMacStore(SecureKV kv); Future<List<PairedMac>> all(); Future<PairedMac?> byId(String id); Future<void> save(PairedMac m); Future<void> remove(String id); Future<String?> lastUsedId(); Future<void> setLastUsed(String id); }`

- [ ] **Step 1: 失敗するテスト**

```dart
test('key is created once and reused', ...);
test('display name defaults to model name and can be renamed', ...);
test('save/byId/remove round trip and lastUsed', ...);
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**（`flutter test test/services/identity_store_test.dart test/services/paired_mac_store_test.dart`）
- [ ] **Step 5: Commit** — `git commit -m "feat(app): device identity and paired Mac storage in Keychain"`

---

### Task 3: PC の自動検出

**Files:**
- Create: `lib/services/discovery_service.dart`
- Modify: `ios/Runner/Info.plist`（`NSLocalNetworkUsageDescription` を「同じ Wi-Fi にある PC を見つけて接続するために使います」相当に、英語は "Used to find and connect to your Mac on the same Wi-Fi."）
- Test: `test/services/discovery_service_test.dart`

**Interfaces:**
- Produces:
  - `class MacEndpoint { final String name; final String host; final int port; final String? id; }`
  - `abstract class BonjourBrowser { Stream<MacEndpoint> get found; Stream<String> get lost /* name */; Future<void> start(); Future<void> stop(); }`、実装 `BonsoirBrowser`（type `_remodeck._tcp`、TXT の `id`）、テスト用 `FakeBrowser`
  - `class DiscoveryService { DiscoveryService(BonjourBrowser b, PairedMacStore paired); Stream<List<DiscoveredMac>> get macs; Future<void> start(); Future<void> stop(); bool get localNetworkLikelyDenied; }`
  - `class DiscoveredMac { final MacEndpoint endpoint; final bool isPaired; }`（同じ `id` は1件にまとめ、最新の host/port を採用。`id` のないものは name+host で区別）
  - `static MacEndpoint? parseManual(String input)`（`remodeck://h:p?id=x` と `h:p` を受け付ける。不正なら null）
  - `localNetworkLikelyDenied`: 開始後5秒たっても1件も見つからず、かつ `bonsoir` がエラーを返した場合に true（iOS は拒否を直接通知しないため推定）

- [ ] **Step 1: 失敗するテスト**

```dart
test('rediscoversPairedMacByIdAfterIpChange', ...);  // paired に id=abc があり、別 IP で id=abc が見つかる → isPaired=true、host は新しい方
test('two macs with same name but different id are both listed', ...);
test('lost removes entry', ...);
test('parseManual accepts both forms and rejects junk', ...);
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**
- [ ] **Step 5: Commit** — `git commit -m "feat(app): Bonjour discovery of Macs keyed by mac id"`

---

### Task 4: RemoteSession（ペアリング・再接続・交代・失敗理由）

**Files:**
- Create: `lib/services/remote_session.dart`
- Modify: `lib/models/message.dart`（`auth` 削除、`takeover` 追加）
- Delete: `lib/services/websocket_service.dart`, `test/services/websocket_service_test.dart`
- Test: `test/services/remote_session_test.dart`（同ファイル内に Dart の偽 Mac `FakeMac` を置く。Task 1 の関数を responder 役で使う）

**Interfaces:**
- Consumes: Task 1〜3
- Produces:
  - `abstract class WireSocket { Stream<dynamic> get stream; void add(dynamic data); Future<void> close(); }`、`typedef WireConnector = Future<WireSocket> Function(Uri uri);`（本番は `web_socket_channel`、5秒でタイムアウト）
  - `enum SessionState { idle, connecting, awaitingApproval, connected, reconnecting, failed }`
  - `enum SessionFailure { unreachable, denied, timeout, rateLimited, notPaired, versionMismatch, macIdentityChanged, takenOver, macPermissionMissing, localNetworkDenied }`（`macPermissionMissing` だけは接続を切らない警告）
  - `class SessionStatus { final SessionState state; final String? macName; final String? macOs; final String? sas; final SessionFailure? failure; final String? busyHolder; }`
  - `class RemoteSession { RemoteSession({required IdentityStore identity, required PairedMacStore paired, required WireConnector connect, Duration approvalTimeout = const Duration(seconds: 60)}); Stream<SessionStatus> get status; SessionStatus get current; Future<void> pair(MacEndpoint mac); Future<void> resume(PairedMac mac, MacEndpoint at); void takeover(); void send(RemoDeckMessage m); Stream<String> get clipboardFromMac; void onAppResumed(); void onAppPaused(); Future<void> forget(String macId); void disconnect(); }`
  - 再試行間隔は Global Constraints の値。`denied`/`notPaired`/`versionMismatch`/`macIdentityChanged`/`takenOver` では再試行しない。

- [ ] **Step 1: 失敗するテスト**

```dart
test('pair: shows sas, approved → connected and Mac saved', ...);
test('pair: denied → failed(denied), nothing saved', ...);
test('pair: no answer in 60s → failed(timeout)', ...);         // fake async で時間を進める
test('resume: known mac → connected without approval', ...);
test('resume: mac key changed → failed(macIdentityChanged) and socket closed', ...);
test('resume: not_paired → failed(notPaired)', ...);
test('drop while connected → reconnecting → connected again, no prompt', ...);
test('onAppResumed reconnects immediately', ...);
test('busy → status.busyHolder set; takeover → connected', ...);
test('taken_over error → failed(takenOver), no retry', ...);
test('mac_permission_missing keeps connection and sets warning', ...);
test('send before connected is dropped silently (no throw)', ...);
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**（`flutter test test/services/remote_session_test.dart`）
- [ ] **Step 5: Commit** — `git commit -m "feat(app): RemoteSession with pairing, auto reconnect and takeover"`

---

### Task 5: 接続画面・ペアリング待機画面・アプリ起動の流れ

**Files:**
- Rewrite: `lib/screens/connect_screen.dart`
- Create: `lib/screens/pairing_screen.dart`
- Modify: `lib/app.dart`（起動時: 最後に使った Mac が見つかれば `resume` して操作画面へ直行。`WidgetsBindingObserver` で `onAppResumed/Paused`。PIN ダイアログ関連を全削除）
- Delete: `lib/services/connection_store.dart`
- Test: `test/screens/connect_screen_test.dart`, `test/screens/pairing_screen_test.dart`

**Interfaces:**
- Consumes: `DiscoveryService`, `RemoteSession`, `SessionStatus`
- Produces（画面。文言は Task 9 で ARB 化するので、ここではキー名で書く）:
  - 初回のみ、探索を始める前に説明画面「同じ Wi-Fi の Mac を探します。次に表示される『ローカルネットワーク』の確認で『許可』を選んでください」［続ける］を出す（表示済みフラグは `shared_preferences`）。テスト `testWidgets('explains local network permission before first browse', ...)` を Step 1 に追加。
  - 接続画面: 見出し「近くの PC」、`unreachable` の文言は「この Wi-Fi では接続できない可能性があります（会社・公共の Wi-Fi など）」を含める。各行に Mac 名（1行・省略可）と状態（`ペア済み`／`タップして接続`）。下部に「QR コード / 手入力で接続」と「PC 用アプリ: remodeck.vercel.app」。探索中インジケータ。0件時の説明。`localNetworkLikelyDenied` 時は「ローカルネットワークの許可が必要です」＋「設定を開く」（`app-settings:`）。
  - ペアリング待機画面: 「Mac で許可してください」、6桁コード（`482 913`）、「キャンセル」。失敗時は接続画面へ戻り、SnackBar で理由（`SessionFailure` ごとの文言）。
  - 交代確認: `busyHolder` が来たら「<名前> が使用中です。切り替えますか？」［切り替える］［やめる］。

- [ ] **Step 1: 失敗するテスト**（`RemoteSession`・`DiscoveryService` は偽物を注入）

```dart
testWidgets('lists discovered macs and marks paired ones', ...);
testWidgets('tap unpaired mac → pairing screen with grouped sas "482 913"', ...);
testWidgets('denialAndTimeoutReturnToListWithReason', ...);   // denied と timeout の両方で一覧へ戻り理由文言が出る
testWidgets('localNetworkDeniedShowsSettingsHint', ...);
testWidgets('manual entry rejects junk and connects valid input', ...);
testWidgets('busy shows takeover dialog; confirm calls takeover()', ...);
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**
- [ ] **Step 5: 結合確認（計画A の Mac アプリ起動中）** — `flutter run -d <iOS シミュレーター>` で Mac 名が一覧に出る → タップ → Mac に許可ダイアログ、両方のコード一致 → 許可で操作画面へ。アプリを終了→再起動で許可なしに直行。Mac アプリを終了→再起動で自動再接続。
- [ ] **Step 6: Commit** — `git commit -m "feat(app): discovery list, pairing screen and auto-resume on launch"`

---

### Task 6: 操作画面（トラックパッド中心＋下部ボタン＋シート）

**Files:**
- Create: `lib/screens/control_screen.dart`, `lib/widgets/action_bar.dart`, `lib/widgets/shortcuts_sheet.dart`, `lib/input/shortcuts.dart`
- Move/Modify: `lib/widgets/media_panel.dart` → `lib/widgets/media_sheet.dart`、`lib/widgets/clipboard_panel.dart` → `lib/widgets/clipboard_sheet.dart`
- Modify: `lib/widgets/trackpad.dart`（クリックは L/R の2つ、`_buildSpaceSwitchRow` と中ボタンを削除、`ValueNotifier<bool> touching` を公開、感度は `ValueListenable<double>` で受けて即反映）、`lib/widgets/connection_indicator.dart`
- Delete: `lib/screens/home_screen.dart`, `lib/widgets/keyboard_panel.dart`, `lib/widgets/shortcut_grid.dart` と対応テスト
- Test: `test/input/shortcuts_test.dart`, `test/screens/control_screen_test.dart`、既存 `test/widgets/trackpad_test.dart`・`media_panel_test.dart` を新構成に合わせて更新

**Interfaces:**
- Consumes: `RemoteSession.send`, `SessionStatus.macOs`, `SettingsStore`
- Produces:
  - `class Shortcut { final String labelKey; final IconData icon; final List<String> keys; }`、`List<Shortcut> shortcutsFor(String? os)`（`macos` で `cmd`、他は `ctrl`）。一覧: コピー, ペースト, カット, 取り消し, やり直し, 全選択, 保存, 検索, 新規タブ, タブを閉じる, アプリ切替（`cmd+tab`）, デスクトップ左（`ctrl+left`）, デスクトップ右（`ctrl+right`）, Mission Control（`mission_control`）
  - `class ControlScreen extends StatefulWidget { const ControlScreen({required RemoteSession session, required SettingsStore settings, required VoidCallback onOpenSettings, required ValueNotifier<bool> trackpadTouching}); }`
  - 上部バー: Mac 名（1行・省略）、接続状態の点、`macPermissionMissing` 時は「Mac のアクセシビリティ許可が必要です」バナー、設定ボタン。

- [ ] **Step 1: 失敗するテスト**

```dart
test('mac shortcuts use cmd, others use ctrl', ...);   // shortcutsFor('macos') の「コピー」は ['cmd','c']、shortcutsFor('windows') は ['ctrl','c']
testWidgets('only L and R click buttons exist', ...);
testWidgets('action bar opens shortcuts/media/clipboard sheets', ...);
testWidgets('tapping a shortcut sends key_combo with os modifier', ...);
testWidgets('sensitivity change applies without leaving screen', ...);  // SettingsStore の感度を変える → 次の mouse_move の dx が新倍率
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**（`flutter test`）
- [ ] **Step 5: Commit** — `git commit -m "feat(app): trackpad-first control screen with action bar and sheets"`

---

### Task 7: その場で送るキーボード

**Files:**
- Create: `lib/input/live_input_differ.dart`, `lib/widgets/live_keyboard.dart`, `lib/widgets/key_accessory_bar.dart`
- Modify: `lib/screens/control_screen.dart`（⌨️ で表示／非表示、表示中はトラックパッドが縮む）
- Test: `test/input/live_input_differ_test.dart`, `test/widgets/live_keyboard_test.dart`

**Interfaces:**
- Produces:
  - `sealed class KeyOutput` — `TextOut(String text)`, `KeyOut(String key)`（`backspace`/`enter`）
  - `class LiveInputDiffer { static const sentinel = '​'; List<KeyOutput> onChanged(TextEditingValue value); TextEditingValue get resetValue; }`

    規則: 入力欄は常に `sentinel` 1文字から始まる。`value.composing` が有効（変換中）なら何も出さない。sentinel が消えたら `KeyOut('backspace')`。sentinel の後ろの確定文字列はそのまま `TextOut` で出し、欄を `resetValue` に戻す。
  - `class KeyAccessoryBar`: esc, tab, ⌘, ⌥, ⌃, ⇧, ←, ↑, ↓, →, ⌫。修飾キーは押すと「次の1キーだけ有効」（押下中は強調表示）、次のキー／文字と組み合わせて `key_combo` で送り解除。
  - 改行は `onSubmitted` で `key_press enter` を送り、フォーカスを保つ。

- [ ] **Step 1: 失敗するテスト**

```dart
test('typing "a" emits TextOut("a") and resets', ...);
test('deleting sentinel emits KeyOut("backspace")', ...);
test('composingTextIsNotSentUntilCommitted', ...);   // composing 中の「にほん」→ 出力なし、確定「日本」→ TextOut("日本") 1回のみ。候補を選び直して再確定しても二重に出ない
test('pasted multi-char text is sent once', ...);
testWidgets('cmd then c sends key_combo [cmd, c] and clears modifier', ...);
testWidgets('enter sends key_press enter', ...);
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**
- [ ] **Step 5: 実機または シミュレーター＋Mac で確認** — 英字・日本語（ローマ字かな変換）・絵文字・削除・改行が Mac のテキストエディットに期待どおり入る
- [ ] **Step 6: Commit** — `git commit -m "feat(app): live keyboard with IME-safe diffing and Mac modifier bar"`

---

### Task 8: 設定画面・課金整理・広告ゲート

**Files:**
- Rewrite: `lib/screens/settings_screen.dart`
- Modify: `lib/services/settings_store.dart`（`themeMode`（`system|light|dark`）, `sensitivity`, `haptics` を持ち、変更を `ValueListenable` で通知。`acceleration`・`darkMode` を削除）、`lib/services/purchase_service.dart`（仮価格 `$2.99`）、`lib/app.dart`（15分ダイアログを `trackpadTouching` が false になるまで遅延。Pro 限定のゲートをすべて削除）、触覚を使う箇所（`trackpad.dart` ほか）で `haptics` を参照
- Test: `test/services/settings_store_test.dart`, `test/screens/settings_screen_test.dart`, `test/app_ad_gate_test.dart`

**Interfaces:**
- Produces:
  - `class SettingsStore { ValueListenable<ThemeMode> get themeMode; ValueListenable<double> get sensitivity; ValueListenable<bool> get haptics; Future<void> setThemeMode(ThemeMode); Future<void> setSensitivity(double /* 0.5〜3.0 */); Future<void> setHaptics(bool); }`
  - 設定画面の項目（順番）: 表示（テーマ3択）／トラックパッド（感度スライダー、触覚オン／オフ）／この iPhone の名前（変更可）／ペア済みの PC（一覧と削除）／RemoDeck Pro（未購入時: 「広告を消す — $2.99」「購入を復元」。購入済み: 「Pro 購入済み」）／情報（バージョン、プライバシーポリシー、サポート）
  - 広告ゲート: `void maybeShowUsageGate()` はタイマー満了時に呼ばれ、`trackpadTouching.value == true` なら false になった瞬間に表示

- [ ] **Step 1: 失敗するテスト**

```dart
test('theme/sensitivity/haptics persist and notify', ...);
testWidgets('settings has no acceleration or lock icons', ...);
testWidgets('forget paired mac removes it from list and store', ...);
testWidgets('pro section shows store price, fallback $2.99', ...);
testWidgets('usage gate waits until finger lifts from trackpad', ...);
testWidgets('all features usable without pro (media, all shortcuts)', ...);
```

- [ ] **Step 2: FAIL → Step 3: 実装 → Step 4: PASS**
- [ ] **Step 5: Commit** — `git commit -m "feat(app): new settings, pro = ad-free only, ad gate waits for finger lift"`

---

### Task 9: テーマ（ライト追加）と日英対応・1行ルール

**Files:**
- Rewrite: `lib/theme.dart`
- Create: `l10n.yaml`, `lib/l10n/app_ja.arb`, `lib/l10n/app_en.arb`
- Modify: すべての画面・ウィジェット（直書きの色定数 `static const _background = Color(...)` 等を `RemoDeckColors.of(context)` に置換、直書きの文言を `AppLocalizations` に置換）、`lib/app.dart`（`themeMode` を反映、`localizationsDelegates`/`supportedLocales`）、`pubspec.yaml`（`flutter: generate: true`）、`DESIGN.md`（ライト配色を追記し「Light mode is Phase 4」の行を更新）
- Test: `test/theme_test.dart`, `test/layout/no_wrap_test.dart`

**Interfaces:**
- Produces:
  - `class RemoDeckColors extends ThemeExtension<RemoDeckColors> { background, surface, surfaceHover, border, primary, primaryDim, text, textMuted, success, warning, error; static RemoDeckColors of(BuildContext); static const dark = ...; static const light = ...; }`（dark は `DESIGN.md` の値そのまま。light は `DESIGN.md` に追記する値。primary と状態色は共通）
  - `ThemeData buildTheme(Brightness b)`

- [ ] **Step 1: 失敗するテスト**

```dart
testWidgets('light and dark themes apply RemoDeckColors', ...);
testWidgets('system mode follows platformBrightness', ...);
testWidgets('noLabelWrapsAt375ptInJaAndEn', ...);
// 375x667 の画面で ja / en それぞれ、接続画面・ペアリング画面・操作画面（キーボード表示あり／なし）・各シート・設定画面・広告ダイアログ・交代ダイアログを描画。
// Mac 名・端末名には 40 文字の名前を入れる。
// ツリー内の全 RenderParagraph について: maxLines == 1 のものは didExceedMaxLines == false（端末名・Mac 名用に key を付けた Text は除外）、
// かつ ラベル用 Text（ボタン・タブ・見出し）は maxLines == 1 であること。tester.takeException() が null（RenderFlex overflow なし）。
```

- [ ] **Step 2: FAIL → Step 3: 実装（必要なら文言を短く言い換える）→ Step 4: PASS**
- [ ] **Step 5: シミュレーター（iPhone SE 第3世代、ライト／ダーク、日本語／英語）で全画面を目視確認**
- [ ] **Step 6: `flutter analyze` が警告ゼロ、`flutter test` 全 PASS、`flutter build ios --simulator --debug` 成功**
- [ ] **Step 7: Commit** — `git commit -m "feat(app): light/dark/system theme, ja/en localization, single-line labels"`

---

## 完了条件
- `flutter analyze` 警告ゼロ、`flutter test` 全 PASS
- シミュレーター＋計画A の Mac アプリで: 検出 → ペアリング → 操作（移動・クリック・スクロール・ドラッグ・文字・日本語・ショートカット・メディア・コピペ）→ 切断 → 自動再接続 → Mac 側で端末削除 → 再ペアリング、が通る
- 実機確認（オーナー）: 実 iPhone で上記と、広告ダイアログ、ライト／ダーク
