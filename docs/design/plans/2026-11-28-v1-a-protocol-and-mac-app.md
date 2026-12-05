# RemoDeck v1 — 計画A: 通信プロトコルと Mac アプリ 実装計画

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 暗号化・許可制ペアリング付きの新プロトコルを定義し、それを話す Mac 用メニューバー常駐アプリ「RemoDeck for Mac」を作る。

**Architecture:** ロジック（暗号・プロトコル・ペアリング状態機械・入力変換・信頼済み端末）はネットワークや AppKit に依存しないローカル Swift パッケージ `RemoDeckCore` に置き `swift test` で検証する。アプリ本体（XcodeGen 生成の `RemoDeck` ターゲット）は Network.framework の WebSocket＋Bonjour、CGEvent による入力再現、SwiftUI `MenuBarExtra` の UI という「つなぎ」だけを持つ。動作確認用に同じパッケージ内に CLI クライアント `rdclient` を置き、iPhone アプリなしで E2E を回せるようにする。

**Tech Stack:** Swift 6.1 / Xcode 16.4、SwiftUI、CryptoKit、Network.framework、CoreGraphics（CGEvent）、ServiceManagement（SMAppService）、XcodeGen（`/usr/local/bin/xcodegen`）

**Spec:** `docs/superpowers/specs/2026-11-28-remodeck-v1-mac-and-ux-design.md`（§3, §4, §5, §8）

**関連計画:** 計画B（iPhone アプリ）`2026-11-28-v1-b-iphone-app.md` はこの計画の Task 1 のプロトコル文書と `protocol/test-vectors.json` を使う。計画C（リリース）`2026-11-28-v1-c-release.md` の Task 1（`.gitignore`・作業ブランチ）は**この計画より先に**実行する。

## Global Constraints

- macOS 13 以上、Universal（arm64＋x86_64）。開発機は Intel Mac（macOS 15.8）。
- Bundle ID `com.remodeck.mac`、チーム ID `N9DQ8RB7VC`、表示名「RemoDeck」。Dock に出さない（`LSUIElement = YES`）。App Sandbox は無効（CGEvent のため）、Hardened Runtime は有効。
- Bonjour サービス型 `_remodeck._tcp`、サービス名は Mac のコンピュータ名（`Host.current().localizedName`）。既定ポート 8765、使用中ならシステム任せのポート。
- 暗号: 鍵交換 X25519、KDF は HKDF-SHA256、AEAD は ChaCha20-Poly1305。**独自アルゴリズム禁止**。Task 1 のプロトコル文書が別 AI レビューを通るまで暗号コードを書かない。
- 確認コード（SAS）は6桁。ペアリング許可待ちのタイムアウトは60秒。
- 操作できる iPhone は同時に1台。後から来た許可済み端末は確認のうえ交代。
- v0.1 の PIN 方式・Python サーバー（`remodeck-server/`）との互換は不要。Python サーバーは変更しない。
- UI 文言は日本語・英語（`Localizable.xcstrings`）。ボタン・メニュー・見出しの文字は**1行に収める**（収まらなければ言い換え、端末名は末尾「…」で省略）。
- 自動更新は入れない。`https://remodeck.vercel.app/version.json` を起動時と24時間ごとに確認し、新版があればメニューに表示するだけ。
- 失敗を黙って起こさない: アクセシビリティ未許可・ポート確保失敗などは必ずメニューバー上で見える状態にする。

## Review Focus

1. **Mac のスリープ復帰・Wi-Fi 切替**: リスナーと Bonjour 公開が死んだままにならず、復帰後に iPhone から再接続できること → Task 7 のテスト `test_listenerRestartsAfterFailure`。
2. **未許可端末からの連続ペアリング要求**: 許可ダイアログは同時に1つ。同じ端末を60秒間に3回拒否したら以後60秒は自動拒否 → Task 4 のテスト `test_rateLimitsRepeatedDenials`。
3. **実行中にアクセシビリティ許可が外れる**: 入力が黙って捨てられず、アイコンが警告表示になる → Task 8 のテスト `test_permissionLossFlipsStatus`。
4. **壊れた・巨大な・再送されたフレーム**: クラッシュせず、その接続だけを切る（1フレーム上限 64KiB） → Task 3 のテスト `test_rejectsOversizedFrame`・`test_rejectsReplayedCounter`。
5. **長い日本語・絵文字の文字入力**: 絵文字やサロゲートペアを壊さずに送れる（CGEvent の Unicode 送信は1イベント20 UTF-16 単位まで） → Task 5 のテスト `test_chunksTextWithoutSplittingGraphemes`。

---

## ファイル構成

```
protocol/
  PROTOCOL.md                 # Task 1: ハンドシェイクとフレーム形式の仕様（Swift/Dart 共通）
  test-vectors.json           # Task 2: Swift で生成、計画B の Dart テストが読む
remodeck-mac/
  project.yml                 # XcodeGen
  RemoDeck/                   # アプリ本体（つなぎのみ）
    RemoDeckApp.swift         # MenuBarExtra、AppModel
    AppModel.swift            # 画面状態（接続中端末、警告、更新有無）
    Server/WebSocketServer.swift     # NWListener + WebSocket + Bonjour
    Server/ConnectionAdapter.swift   # NWConnection ↔ Session の橋渡し
    Input/CGEventInjector.swift      # InputInjector の実装
    Permissions/AccessibilityPermission.swift
    UI/MenuContent.swift
    UI/ApprovalPresenter.swift       # 許可ダイアログ（NSAlert）
    UI/OnboardingView.swift
    UI/TrustedDevicesView.swift
    UI/PairingQRView.swift
    Resources/Localizable.xcstrings, Assets.xcassets, Info.plist, RemoDeck.entitlements
  RemoDeckCore/               # ローカル Swift パッケージ（ロジック、swift test 対象）
    Package.swift
    Sources/RemoDeckCore/
      Crypto/Handshake.swift
      Crypto/FrameCipher.swift
      Protocol/Wire.swift              # hello / hello_ack / 制御メッセージの Codable
      Pairing/TrustStore.swift         # protocol + InMemory + Keychain
      Pairing/IdentityStore.swift      # Mac の長期鍵
      Session/Session.swift            # 1接続の状態機械
      Session/Arbiter.swift            # 同時1台・交代・拒否レート制限
      Input/InputCommand.swift         # 制御メッセージ → 入力コマンド
      Input/KeyMap.swift
      Input/TextChunker.swift
      Clipboard/ClipboardSync.swift
      Update/UpdateCheck.swift
    Sources/rdclient/main.swift        # 動作確認用 CLI クライアント
    Sources/gen-vectors/main.swift     # test-vectors.json 生成
    Tests/RemoDeckCoreTests/...
```

---

### Task 1: プロトコル仕様書を書き、別 AI のレビューを通す

**Files:**
- Create: `protocol/PROTOCOL.md`

**Interfaces:**
- Produces: 以降の全タスクと計画B が従うワイヤ形式。下記の決定をそのまま文書化する。

この文書が「何を作るか」の正本になる。以下は決定事項（変更する場合はレビューで理由を残す）:

- **トランスポート**: WebSocket。ハンドシェイクの2通は平文 JSON テキストフレーム、以降はすべてバイナリフレーム。
- **鍵**: 各端末は長期 X25519 鍵（static）を1つ持つ。接続ごとに使い捨て X25519 鍵（ephemeral）を作る。
- **1通目 iPhone→Mac `hello`**: `{"type":"hello","v":1,"mode":"pair"|"resume","name":<表示名>,"s":<static公開鍵 base64>,"e":<ephemeral公開鍵 base64>}`
- **2通目 Mac→iPhone `hello_ack`**: `{"type":"hello_ack","v":1,"name":<Mac名>,"os":"macos","id":<Mac static公開鍵の SHA-256 先頭8バイト hex>,"s":...,"e":...}`。`v` 不一致なら `{"type":"error","code":"version_mismatch","min":1}` を平文で送って閉じる。
- **鍵導出**: `ikm = DH(e_i,e_m) || DH(e_i,s_m) || DH(s_i,e_m)`（各32バイト、計96バイト）、`salt = "RemoDeck/v1"`（UTF-8）、`th = SHA-256(hello の UTF-8 バイト列 || hello_ack の UTF-8 バイト列)`、`okm = HKDF-SHA256(ikm, salt, info = "keys" || th, 64)` → 先頭32バイトが iPhone→Mac 鍵、後半32バイトが Mac→iPhone 鍵。
- **SAS**: `HKDF-SHA256(ikm, salt, info = "sas" || th, 4)` を big-endian uint32 とみなし `% 1_000_000`、6桁ゼロ埋め文字列。
- **フレーム**: `counter(8バイト big-endian) || ChaCha20-Poly1305 暗号文+タグ(16)`。nonce = 4バイトのゼロ || counter。方向ごとに counter は 0 から始まり1ずつ増える。受信側は「前回より大きい」以外を拒否し接続を切る。1フレーム最大 64KiB。AAD なし。
- **暗号化後の最初のメッセージ**:
  - `resume` で Mac が iPhone の static を信頼済みとして知っている → Mac が `{"type":"connected","name":..,"os":"macos"}`。
  - `resume` で知らない → `{"type":"error","code":"not_paired"}` を送り閉じる。
  - `pair` → Mac は許可ダイアログ（SAS 表示）を出し、iPhone も SAS を表示。結果を `{"type":"pair_result","approved":true|false,"reason":"denied"|"timeout"|"rate_limited"|null}`。許可なら続けて `connected`。
  - 他の端末が使用中 → `{"type":"busy","holder":<端末名>}`。iPhone が `{"type":"takeover"}` を送ると Mac は先の端末に `{"type":"error","code":"taken_over"}` を送って切り、新端末に `connected`。
- **iPhone 側のピン留め**: `resume` 時、`hello_ack.s` が保存済みの Mac 公開鍵と違えば iPhone は即切断し「Mac の識別情報が変わりました」とする（計画B）。
- **制御メッセージ**（暗号化後、JSON を UTF-8 で暗号化）: v0.1 と同じ `mouse_move{dx,dy}`、`mouse_click{button}`、`mouse_double_click{button}`、`mouse_down/up{button}`、`scroll{dx,dy}`、`key_press{key}`、`key_combo{keys[]}`、`text_input{text}`、`media{action}`、`clipboard_sync{text}`、`ping`→`pong`。`auth` は廃止。キー名一覧は v0.1 の `remodeck-server/remodeck/handlers/keyboard.py` の `SPECIAL_KEYS` に `cmd`/`opt`/`ctrl`/`shift`/`fn`/`mission_control`/`app_switch` を加えたもの。`media.action` は `play_pause|next|previous|volume_up|volume_down|mute`。
- **既知の限界**として文書に明記: 識別子は秘匿しない、ネットワーク上の第三者は「誰かが接続している」ことは分かる。

- [ ] **Step 1: 上記を `protocol/PROTOCOL.md` に、図とバイト単位の例つきで書く**
- [ ] **Step 2: 別の AI レビュー担当に、`protocol/PROTOCOL.md` だけを渡してレビューさせる**

レビュー依頼文: 「このプロトコルで、同じ LAN の攻撃者が (1) 許可なく Mac を操作できる (2) 通信内容を読める (3) 中間者として SAS をすり抜けられる (4) 過去の通信を後から復号できる、のいずれかが可能か。暗号の組み立てに既知の誤りはあるか。致命的なものだけ挙げよ。」

- [ ] **Step 3: 指摘を反映し、致命的指摘がなくなるまで Step 2 を繰り返す。最終レビュー結果の要約を文書末尾に「レビュー記録」として残す**
- [ ] **Step 4: Commit**

```bash
git add protocol/PROTOCOL.md
git commit -m "docs(protocol): define RemoDeck v1 pairing, handshake and frame format"
```

---

### Task 2: パッケージ雛形・ハンドシェイク・テストベクタ

**Files:**
- Create: `remodeck-mac/RemoDeckCore/Package.swift`（library `RemoDeckCore`、executable `rdclient`・`gen-vectors`、test `RemoDeckCoreTests`、platform `.macOS(.v13)`）
- Create: `remodeck-mac/RemoDeckCore/Sources/RemoDeckCore/Crypto/Handshake.swift`
- Create: `remodeck-mac/RemoDeckCore/Sources/gen-vectors/main.swift`
- Create: `protocol/test-vectors.json`
- Test: `remodeck-mac/RemoDeckCore/Tests/RemoDeckCoreTests/HandshakeTests.swift`

**Interfaces:**
- Produces:
  - `struct SessionKeys { let initiatorToResponder: SymmetricKey; let responderToInitiator: SymmetricKey; let sas: String }`
  - `enum Handshake { static func derive(isInitiator: Bool, localStatic: Curve25519.KeyAgreement.PrivateKey, localEphemeral: Curve25519.KeyAgreement.PrivateKey, remoteStatic: Curve25519.KeyAgreement.PublicKey, remoteEphemeral: Curve25519.KeyAgreement.PublicKey, helloBytes: Data, helloAckBytes: Data) throws -> SessionKeys }`
  - `static func macId(staticPublicKey: Curve25519.KeyAgreement.PublicKey) -> String`（SHA-256 先頭8バイトの小文字 hex）
  - `protocol/test-vectors.json` の形: `{"cases":[{"initiator_static_priv","initiator_eph_priv","responder_static_priv","responder_eph_priv","hello","hello_ack","i2r_key","r2i_key","sas","frames":[{"dir":"i2r","counter":0,"plaintext","frame"}]}]}`（バイナリはすべて base64、hello/hello_ack/plaintext は文字列）

- [ ] **Step 1: 失敗するテストを書く**

```swift
func test_initiatorAndResponderDeriveSameKeysAndSAS() throws
// 4本の鍵をランダム生成し、両側で derive → i2r/r2i 鍵が一致、sas が一致、sas は "^[0-9]{6}$"

func test_differentTranscriptGivesDifferentKeys() throws
// helloAckBytes を1バイト変えると i2r 鍵も sas も変わる

func test_matchesCommittedTestVectors() throws
// ../../protocol/test-vectors.json を読み、各 case で derive した鍵・sas が一致
```

- [ ] **Step 2: `cd remodeck-mac/RemoDeckCore && swift test --filter HandshakeTests` で FAIL（未定義）を確認**
- [ ] **Step 3: `Handshake.derive` と `macId` を `protocol/PROTOCOL.md` の式どおり実装。DH の順序は initiator 視点で `ee, es, se`（responder 側は同じ値になるよう組み替える）**
- [ ] **Step 4: `gen-vectors` を実装（固定の秘密鍵3ケースからベクタを出力。フレーム例は Task 3 の `FrameCipher` 完成後に追記するので、この時点では `frames: []`）し、`swift run gen-vectors > ../../protocol/test-vectors.json` を実行**
- [ ] **Step 5: `swift test --filter HandshakeTests` で PASS を確認**
- [ ] **Step 6: Commit**

```bash
git add remodeck-mac/RemoDeckCore protocol/test-vectors.json
git commit -m "feat(mac-core): handshake key derivation, SAS and shared test vectors"
```

---

### Task 3: 暗号フレームとワイヤメッセージ

**Files:**
- Create: `Sources/RemoDeckCore/Crypto/FrameCipher.swift`, `Sources/RemoDeckCore/Protocol/Wire.swift`
- Modify: `Sources/gen-vectors/main.swift`（frames を出力）、`protocol/test-vectors.json`（再生成）
- Test: `Tests/RemoDeckCoreTests/FrameCipherTests.swift`, `Tests/RemoDeckCoreTests/WireTests.swift`

（以降、パスは `remodeck-mac/RemoDeckCore/` 相対）

**Interfaces:**
- Consumes: `SessionKeys`（Task 2）
- Produces:
  - `final class FrameCipher { init(sendKey: SymmetricKey, receiveKey: SymmetricKey); func seal(_ plaintext: Data) throws -> Data; func open(_ frame: Data) throws -> Data }`
  - `enum FrameError: Error { case tooLarge, tooShort, replay, authenticationFailed }`、上限定数 `FrameCipher.maxFrameBytes = 65_536`
  - `struct Hello: Codable { let v: Int; let mode: Mode; let name: String; let s: Data; let e: Data; enum Mode: String, Codable { case pair, resume } }`（`type` は "hello" 固定でエンコード）
  - `struct HelloAck: Codable { let v: Int; let name: String; let os: String; let id: String; let s: Data; let e: Data }`
  - `enum ControlMessage: Equatable { case mouseMove(dx: Double, dy: Double), mouseClick(MouseButton), mouseDoubleClick(MouseButton), mouseDown(MouseButton), mouseUp(MouseButton), scroll(dx: Double, dy: Double), keyPress(String), keyCombo([String]), textInput(String), media(MediaAction), clipboardSync(String), ping, takeover }`、`static func decode(_ data: Data) throws -> ControlMessage`
  - `enum MacMessage { case connected(name: String, os: String), pairResult(approved: Bool, reason: String?), busy(holder: String), error(code: String), pong, clipboardSync(String) ; func encode() -> Data }`
  - `enum MouseButton: String { case left, right, middle }`、`enum MediaAction: String { case playPause = "play_pause", next, previous, volumeUp = "volume_up", volumeDown = "volume_down", mute }`

- [ ] **Step 1: 失敗するテストを書く**

```swift
func test_sealThenOpenRoundTrips()            // 送信側 seal → 受信側 open で元に戻る、counter は 0,1,2…
func test_rejectsReplayedCounter()            // 同じフレームを2回 open → 2回目 FrameError.replay
func test_rejectsTamperedFrame()              // 1バイト改変 → .authenticationFailed
func test_rejectsOversizedFrame()             // 65_537 バイト → .tooLarge（復号を試みない）
func test_matchesCommittedFrameVectors()      // test-vectors.json の frames を open して plaintext 一致
func test_decodesAllV1ControlMessages()       // 各 type の JSON → 期待する ControlMessage
func test_unknownTypeThrowsWithoutCrash()     // {"type":"nope"} → throws
```

- [ ] **Step 2: `swift test --filter "FrameCipherTests|WireTests"` で FAIL を確認**
- [ ] **Step 3: 実装。nonce は `Data(count:4) + counter.bigEndian`、`ChaChaPoly.seal(_:using:nonce:)` の `ciphertext + tag` を counter の後ろに連結**
- [ ] **Step 4: `gen-vectors` に各方向2フレームずつの例を追加し再生成、全テスト PASS を確認（`swift test`）**
- [ ] **Step 5: Commit**

```bash
git add remodeck-mac/RemoDeckCore protocol/test-vectors.json
git commit -m "feat(mac-core): encrypted frames with replay protection and wire messages"
```

---

### Task 4: 信頼済み端末・Mac の鍵・接続の調停

**Files:**
- Create: `Sources/RemoDeckCore/Pairing/TrustStore.swift`, `Sources/RemoDeckCore/Pairing/IdentityStore.swift`, `Sources/RemoDeckCore/Session/Arbiter.swift`
- Test: `Tests/RemoDeckCoreTests/TrustStoreTests.swift`, `Tests/RemoDeckCoreTests/ArbiterTests.swift`

**Interfaces:**
- Produces:
  - `struct TrustedDevice: Codable, Equatable, Identifiable { let id: String /* static公開鍵の macId 同形式 */; var name: String; let publicKey: Data; let pairedAt: Date; var lastSeen: Date? }`
  - `protocol TrustStore: AnyObject { func device(publicKey: Data) -> TrustedDevice?; func add(_ d: TrustedDevice); func remove(id: String); func all() -> [TrustedDevice]; func touch(id: String, at: Date) }`、実装 `InMemoryTrustStore`、`KeychainTrustStore(service: "com.remodeck.mac.trusted")`（JSON 1件を generic password に保存）
  - `protocol IdentityStore { func loadOrCreate() throws -> Curve25519.KeyAgreement.PrivateKey }`、実装 `KeychainIdentityStore(service: "com.remodeck.mac.identity")`
  - `final class Arbiter { init(now: @escaping () -> Date = Date.init); enum Admission { case admit, busy(holder: String) }; func requestActive(sessionId: UUID, deviceName: String) -> Admission; func takeover(sessionId: UUID, deviceName: String) -> UUID? /* 追い出した sessionId */; func release(sessionId: UUID); var activeDeviceName: String? { get }; func canRequestPairing(publicKey: Data) -> Bool; func recordDenial(publicKey: Data); var hasPendingApproval: Bool; func beginApproval() -> Bool; func endApproval() }`
  - レート制限値: 同一公開鍵の拒否が60秒以内に3回で、以後60秒 `canRequestPairing == false`。

- [ ] **Step 1: 失敗するテストを書く**

```swift
func test_inMemoryStoreAddFindRemove()
func test_keychainStoreRoundTrips()          // 実 Keychain、テスト用 service 名で書いて読んで削除
func test_identityIsStableAcrossLoads()      // loadOrCreate 2回で同じ公開鍵
func test_secondDeviceIsBusyUntilTakeover()  // A admit → B busy(holder:"A") → takeover(B) が A の id を返す → activeDeviceName == "B"
func test_releaseFreesSlot()
func test_onlyOneApprovalAtATime()           // beginApproval true → 2回目 false → endApproval → true
func test_rateLimitsRepeatedDenials()        // 3回 recordDenial → false、61秒後（注入した now）→ true
```

- [ ] **Step 2: `swift test --filter "TrustStoreTests|ArbiterTests"` で FAIL を確認**
- [ ] **Step 3: 実装**
- [ ] **Step 4: PASS を確認**
- [ ] **Step 5: Commit** — `git commit -m "feat(mac-core): trusted devices, identity key and single-device arbiter"`

---

### Task 5: 制御メッセージ → 入力コマンド（キー対応表・文字分割）

**Files:**
- Create: `Sources/RemoDeckCore/Input/InputCommand.swift`, `Sources/RemoDeckCore/Input/KeyMap.swift`, `Sources/RemoDeckCore/Input/TextChunker.swift`
- Test: `Tests/RemoDeckCoreTests/InputCommandTests.swift`, `Tests/RemoDeckCoreTests/TextChunkerTests.swift`

**Interfaces:**
- Consumes: `ControlMessage`（Task 3）
- Produces:
  - `struct KeyStroke: Equatable { let keyCode: UInt16; let flags: ModifierFlags }`、`struct ModifierFlags: OptionSet { command, option, control, shift, function }`（CGEventFlags への変換はアプリ側）
  - `enum InputCommand: Equatable { case move(dx: Double, dy: Double), click(MouseButton, count: Int), down(MouseButton), up(MouseButton), scroll(dx: Double, dy: Double), key(KeyStroke), text([String]) /* チャンク済み */, media(MediaAction), missionControl, appSwitch }`
  - `enum InputTranslator { static func translate(_ m: ControlMessage) throws -> [InputCommand] }`（`ping`/`takeover`/`clipboardSync` は `[]`）
  - `enum KeyMap { static func keyCode(for name: String) -> UInt16?; static func modifier(for name: String) -> ModifierFlags? }`（US 配列の仮想キーコード。`ctrl`+`left/right/up` の組は `missionControl`/デスクトップ移動として通常のキーストロークで送る）
  - `enum TextChunker { static func chunks(_ text: String, maxUTF16: Int = 20) -> [String] }`

- [ ] **Step 1: 失敗するテストを書く**

```swift
func test_keyComboCmdC()                         // keyCombo(["cmd","c"]) → [.key(KeyStroke(keyCode: 8, flags: .command))]
func test_keyPressEnterAndArrows()               // "enter"→36, "left"→123, "right"→124, "down"→125, "up"→126
func test_unknownKeyThrows()                     // keyPress("nokey") → throws
func test_doubleClickIsCountTwo()
func test_textInputIsChunked()                   // 45文字の ASCII → 20,20,5
func test_chunksTextWithoutSplittingGraphemes()  // "👨‍👩‍👧‍👦" を含む文字列や「日本語」混在で、各チャンクの連結が元と一致し、どのチャンクも書記素の途中で切れていない（各チャンクが String として有効、かつ書記素単位で分割）。1書記素が20を超える場合はその書記素単独で1チャンク
func test_mediaPassesThrough()
```

- [ ] **Step 2: FAIL を確認** — `swift test --filter "InputCommandTests|TextChunkerTests"`
- [ ] **Step 3: 実装**
- [ ] **Step 4: PASS を確認**
- [ ] **Step 5: Commit** — `git commit -m "feat(mac-core): translate control messages to input commands"`

---

### Task 6: セッション状態機械（ペアリング／再接続／交代）と CLI クライアント

**Files:**
- Create: `Sources/RemoDeckCore/Session/Session.swift`, `Sources/rdclient/main.swift`
- Test: `Tests/RemoDeckCoreTests/SessionTests.swift`

**Interfaces:**
- Consumes: `Handshake`, `FrameCipher`, `Hello`/`HelloAck`, `ControlMessage`/`MacMessage`, `TrustStore`, `Arbiter`, `InputTranslator`
- Produces:
  - `final class Session { init(id: UUID = UUID(), macName: String, identity: Curve25519.KeyAgreement.PrivateKey, trust: TrustStore, arbiter: Arbiter, now: @escaping () -> Date = Date.init); func receive(_ event: Inbound) -> [Outbound]; func approvalDecided(_ approved: Bool) -> [Outbound]; func tick() -> [Outbound] /* タイムアウト判定 */ }`
  - `enum Inbound { case text(String), binary(Data), closed }`
  - `enum Outbound: Equatable { case sendText(String), sendBinary(Data), close, requestApproval(deviceName: String, sas: String), cancelApproval, input([InputCommand]), deviceConnected(name: String), deviceDisconnected, kickSession(UUID) /* 交代で追い出す */, clipboardFromPhone(String) }`
  - 振る舞いは `protocol/PROTOCOL.md` のとおり。許可待ちは60秒で `pairResult(false,"timeout")`。
  - `rdclient`: `swift run rdclient pair <host:port> [--name Test]` で SAS を表示して許可を待ち、鍵を `~/.rdclient.json` に保存。`swift run rdclient move <host:port> 100 0`、`type <host:port> "こんにちは"`、`key <host:port> cmd c` を送れる（resume）。Network.framework の `NWConnection`＋WebSocket で実装。

- [ ] **Step 1: 失敗するテストを書く**（テスト内に Dart 相当の「iPhone 役」を `Handshake`＋`FrameCipher` で組んだヘルパ `FakePhone` を置く）

```swift
func test_pairApprovedThenConnected()      // hello(pair) → hello_ack が返り requestApproval(sas は FakePhone 側と一致) → approvalDecided(true) → pair_result(true) と connected、trust に登録
func test_pairDeniedClosesAndRecordsDenial()
func test_pairTimesOutAfter60s()           // now を61秒進めて tick() → pair_result(false,"timeout") と close
func test_resumeKnownDeviceConnectsWithoutApproval()
func test_resumeUnknownDeviceGetsNotPaired()
func test_versionMismatchIsRejectedInPlaintext()   // v:2 → error version_mismatch
func test_busyThenTakeoverKicksPrevious()
func test_controlMessageBecomesInput()     // 接続後 mouse_move → .input([.move])
func test_garbageBeforeHandshakeCloses()   // 不正 JSON → close（クラッシュしない）
func test_revokedDeviceGetsNotPairedOnNextResume()
```

- [ ] **Step 2: FAIL を確認** — `swift test --filter SessionTests`
- [ ] **Step 3: `Session` を実装**
- [ ] **Step 4: PASS を確認、`swift test` 全体も PASS**
- [ ] **Step 5: `rdclient` を実装（動作確認は Task 7 の後）**
- [ ] **Step 6: Commit** — `git commit -m "feat(mac-core): session state machine and rdclient test client"`

---

### Task 7: Mac アプリ雛形・WebSocket サーバー・Bonjour

**Files:**
- Create: `remodeck-mac/project.yml`, `remodeck-mac/RemoDeck/RemoDeckApp.swift`, `AppModel.swift`, `Server/WebSocketServer.swift`, `Server/ConnectionAdapter.swift`, `Resources/Info.plist`, `Resources/RemoDeck.entitlements`, `Resources/Assets.xcassets`（アイコンは `remodeck-server/gui/icon.png` から生成）
- Test: `Tests/RemoDeckCoreTests/ListenerPolicyTests.swift`（再起動判定ロジックは Core に `ListenerPolicy` として置く）

**Interfaces:**
- Consumes: `Session`, `Arbiter`, `KeychainTrustStore`, `KeychainIdentityStore`
- Produces:
  - `enum ListenerPolicy { static func nextAction(after state: NWListenerStateLike, port: UInt16?) -> ListenerAction }`（`enum ListenerAction { case none, restart(after: TimeInterval), fallbackToAnyPort }`、Core 側で Network に依存しない `NWListenerStateLike` を定義）
  - `@MainActor final class AppModel: ObservableObject { @Published var serverStatus: ServerStatus /* .starting, .ready(port), .failed(String) */; @Published var connectedDevice: String?; @Published var accessibilityGranted: Bool; @Published var updateAvailable: String?; let trust: TrustStore }`
  - `final class WebSocketServer { init(model: AppModel, makeSession: @escaping () -> Session, injector: InputInjector, approval: ApprovalPresenting); func start(); func stop() }`
  - `protocol InputInjector { func perform(_ commands: [InputCommand]) }`（Task 8 で実装、ここではログだけの `LoggingInjector`）
  - `protocol ApprovalPresenting { func present(deviceName: String, sas: String, decide: @escaping (Bool) -> Void); func dismiss() }`（Task 9 で実装、ここでは常に許可する `DebugAutoApprove`、DEBUG ビルド限定）
- project.yml: target `RemoDeck`（application, macOS 13, `LSUIElement: YES`, `ENABLE_HARDENED_RUNTIME: YES`, sandbox なし、`DEVELOPMENT_TEAM: N9DQ8RB7VC`, `PRODUCT_BUNDLE_IDENTIFIER: com.remodeck.mac`, `ARCHS: "$(ARCHS_STANDARD)"`）、local package `RemoDeckCore`。Info.plist に `NSLocalNetworkUsageDescription`、`NSBonjourServices = [_remodeck._tcp]`。

- [ ] **Step 1: 失敗するテストを書く**

```swift
func test_failedListenerRestartsAfterBackoff()   // .failed → .restart(after: 1), 連続失敗で 2, 4, 上限 30
func test_addressInUseFallsBackToAnyPort()       // .failed(addressInUse) かつ port==8765 → .fallbackToAnyPort
func test_listenerRestartsAfterFailure()         // .cancelled 以外の停止 → restart（スリープ復帰・Wi-Fi 切替を想定）
```

- [ ] **Step 2: FAIL を確認** — `swift test --filter ListenerPolicyTests`
- [ ] **Step 3: `ListenerPolicy` を実装し PASS を確認**
- [ ] **Step 4: アプリ側を実装。`NWListener` に `NWProtocolWebSocket.Options` を積み、`service = NWListener.Service(name: Host.current().localizedName, type: "_remodeck._tcp", txtRecord: ["v":"1","id": macId])`。`NSWorkspace.didWakeNotification` でも再起動。接続ごとに `Session` を作り `ConnectionAdapter` が `Outbound` を実行**
- [ ] **Step 5: ビルド確認** — `cd remodeck-mac && xcodegen && xcodebuild -scheme RemoDeck -configuration Debug build` が `BUILD SUCCEEDED`
- [ ] **Step 6: 手動 E2E** — アプリを起動し、`dns-sd -B _remodeck._tcp` で Mac 名が出ること、`swift run rdclient pair 127.0.0.1:8765` → SAS 表示 → 自動許可 → `rdclient move` でログに `move` が出ることを確認
- [ ] **Step 7: Commit** — `git commit -m "feat(mac): menu bar app skeleton with WebSocket server and Bonjour"`

---

### Task 8: 入力の再現（CGEvent）とアクセシビリティ許可

**Files:**
- Create: `RemoDeck/Input/CGEventInjector.swift`, `RemoDeck/Permissions/AccessibilityPermission.swift`
- Create (Core): `Sources/RemoDeckCore/Input/PermissionMonitor.swift`
- Test: `Tests/RemoDeckCoreTests/PermissionMonitorTests.swift`

**Interfaces:**
- Consumes: `InputCommand`, `InputInjector`, `AppModel`
- Produces:
  - `final class CGEventInjector: InputInjector`（移動はカーソル位置に dx,dy を加え画面境界でクランプ、ドラッグ中は `leftMouseDragged`、スクロールは `CGEvent(scrollWheelEvent2Source:units: .pixel ...)`、文字は各チャンクを `keyboardSetUnicodeString`、メディアは `NSEvent.otherEvent(with: .systemDefined, ... subtype: 8, data1: (keyType << 16) | (down ? 0xA00 : 0xB00))`、`missionControl` は `/System/Applications/Mission Control.app` を開く）
  - `final class PermissionMonitor { init(check: @escaping () -> Bool, interval: TimeInterval = 2); var onChange: ((Bool) -> Void)?; func poll() }`（Core。アプリ側は `AXIsProcessTrusted` を渡し Timer で `poll`）
  - `enum AccessibilityPermission { static func isGranted() -> Bool; static func prompt(); static func openSettings() /* x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility */ }`
  - 未許可の間 `CGEventInjector` は入力を捨てる代わりに `AppModel.accessibilityGranted = false` を維持し、iPhone にも `error{code:"mac_permission_missing"}` を送る（計画B が表示）

- [ ] **Step 1: 失敗するテストを書く**

```swift
func test_permissionLossFlipsStatus()   // check が true→false に変わると onChange(false) が1回だけ呼ばれる
func test_noCallbackWhenUnchanged()
```

- [ ] **Step 2: FAIL → 実装 → PASS**（`swift test --filter PermissionMonitorTests`）
- [ ] **Step 3: `CGEventInjector` と `AccessibilityPermission` を実装し、Task 7 の `LoggingInjector` と差し替え。`Session` の出力に `mac_permission_missing` 送信を追加（Core テスト `test_inputWhilePermissionMissingSendsError` を `SessionTests` に追加し PASS させる）**
- [ ] **Step 4: 手動確認（アクセシビリティ許可後）** — `rdclient move` でカーソルが動く、`rdclient type "日本語👍"` がテキストエディットに入る（クリップボードの内容が変わらないことも確認）、`rdclient key cmd c` でコピーされる、`rdclient media play_pause` で再生／停止
- [ ] **Step 5: Commit** — `git commit -m "feat(mac): CGEvent input injection and accessibility permission monitor"`

---

### Task 9: メニューバー UI・許可ダイアログ・オンボーディング・ログイン起動

**Files:**
- Create: `RemoDeck/UI/MenuContent.swift`, `UI/ApprovalPresenter.swift`, `UI/OnboardingView.swift`, `UI/TrustedDevicesView.swift`, `UI/PairingQRView.swift`, `Resources/Localizable.xcstrings`
- Modify: `RemoDeckApp.swift`, `AppModel.swift`

**Interfaces:**
- Consumes: `AppModel`, `TrustStore`, `ApprovalPresenting`, `AccessibilityPermission`
- Produces（画面と文言。日本語／英語、すべて1行）:
  - メニュー: `● 接続中: <端末名>` / `接続待ち` / `⚠︎ アクセシビリティの許可が必要です`、`許可した端末…`、`新しい端末を接続…`、`✓ ログイン時に起動`（`SMAppService.mainApp`、初回起動時に有効化）、`新しいバージョンがあります`（あるときだけ）、`終了`
  - アイコン: 通常／接続中／警告の3状態（SF Symbols）
  - 許可ダイアログ（`NSAlert`、アプリを前面に出す）: タイトル「<端末名> から接続」、本文「iPhone に表示された番号と同じなら許可してください」、確認コードを大きく `482 913` 形式、ボタン「許可」「拒否」。60秒でタイムアウトしたら閉じる
  - オンボーディング（初回のみ・アクセシビリティ未許可時もメニューから再表示）: ①「アクセシビリティを許可」＋「システム設定を開く」→ 許可を検知して自動で②へ ②「iPhone で RemoDeck を開いてください」＋ App Store の QR
  - 許可した端末: 名前・最終接続日時・「削除」
  - 新しい端末を接続: `remodeck://<IP>:<port>?id=<macId>` の QR（Bonjour が使えない Wi-Fi 用。CoreImage `CIQRCodeGenerator`）

- [ ] **Step 1: 実装（UI はロジックを持たない。表示と `AppModel`／`Arbiter` 呼び出しのみ）**
- [ ] **Step 2: ビルド確認** — `xcodebuild -scheme RemoDeck -configuration Debug build` が成功
- [ ] **Step 3: 手動確認** — 英語・日本語（`-AppleLanguages "(ja)"` 起動引数）で全メニュー項目とダイアログの文字が折り返さない／`rdclient pair` で許可ダイアログが出て、拒否・許可・60秒放置の3通りが期待どおり／「削除」した端末で `rdclient move` が `not_paired` になる／ログイン項目がシステム設定に出る
- [ ] **Step 4: Commit** — `git commit -m "feat(mac): menu bar UI, approval dialog, onboarding and login item"`

---

### Task 10: クリップボード同期と更新確認

**Files:**
- Create: `Sources/RemoDeckCore/Clipboard/ClipboardSync.swift`, `Sources/RemoDeckCore/Update/UpdateCheck.swift`
- Modify: `RemoDeck/AppModel.swift`, `RemoDeck/Server/ConnectionAdapter.swift`
- Test: `Tests/RemoDeckCoreTests/ClipboardSyncTests.swift`, `Tests/RemoDeckCoreTests/UpdateCheckTests.swift`

**Interfaces:**
- Produces:
  - `final class ClipboardSync { func localChanged(text: String) -> String? /* iPhone に送るべきなら返す */; func remoteReceived(text: String) -> String /* Mac に書く内容 */ }`（自分が書いた直後の変更は送り返さない）
  - `enum UpdateCheck { static func isNewer(remote: String, current: String) -> Bool; static func parse(_ data: Data) throws -> (version: String, url: URL) }`（`version.json` 形式: `{"mac":{"version":"1.0.1","url":"https://..."}}`）

- [ ] **Step 1: 失敗するテスト**

```swift
func test_remoteWriteIsNotEchoedBack()     // remoteReceived("a") の後 localChanged("a") → nil
func test_genuineLocalChangeIsSent()       // localChanged("b") → "b"
func test_semverComparison()               // "1.0.10" > "1.0.9"、"1.0.0" == "1.0.0" は false
func test_parsesVersionJSON()
```

- [ ] **Step 2: FAIL → 実装 → PASS**
- [ ] **Step 3: アプリ側を接続（`NSPasteboard.changeCount` を 0.5 秒ごとに確認、更新確認は起動時＋24時間ごと、失敗は黙って次回へ）。ビルド成功を確認**
- [ ] **Step 4: Commit** — `git commit -m "feat(mac): clipboard sync without echo and update notice"`

---

## 完了条件
- `cd remodeck-mac/RemoDeckCore && swift test` がすべて PASS
- `xcodegen && xcodebuild -scheme RemoDeck build` が成功
- `rdclient` で ペアリング → 移動・文字・ショートカット・メディア → 端末削除後の拒否 → 交代、が手動で確認できている
- `protocol/PROTOCOL.md` にレビュー記録がある
