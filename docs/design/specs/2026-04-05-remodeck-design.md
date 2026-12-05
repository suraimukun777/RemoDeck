# RemoDeck 設計書

## 概要

RemoDeckは、スマートフォンでPCのカーソル操作、クリック、キーボード入力、メディアコントロールができるリモートコントロールアプリ。

- **スマホ側**: Flutter（Dart）— iOS / Android クロスプラットフォーム
- **PC側**: Python + pynput — macOS / Windows / Linux 全対応
- **通信**: WebSocket over ローカルLAN（Wi-Fi）
- **将来拡張**: Bluetooth対応

---

## 1. 全体アーキテクチャ

```
+-------------------+         WebSocket (LAN)        +-------------------+
|   RemoDeck App     | <-----------------------------> |  RemoDeck Server   |
|   (Flutter)       |    JSON メッセージ               |  (Python)         |
|                   |                                  |                   |
|  - トラックパッド   |                                  |  - pynput         |
|  - キーボード      |                                  |  - マウス制御      |
|  - メディアキー    |                                  |  - キーボード制御   |
|  - ショートカット   |                                  |  - メディア制御     |
|  - クリップボード   |                                  |  - クリップボード    |
+-------------------+                                  +-------------------+
    iOS / Android                                      macOS / Win / Linux
```

### 接続フロー

1. PCでサーバー起動 → ローカルIPとポートを表示（+ QRコード生成）
2. スマホアプリで接続先を入力 or QRスキャン
3. ペアリングコード（4桁PIN）で認証
4. WebSocket接続確立 → 操作可能に

---

## 2. 通信プロトコル

JSON形式でメッセージをやり取りする。

### スマホ → PC

```json
// マウス移動（相対座標）
{"type": "mouse_move", "dx": 12.5, "dy": -3.2}

// クリック
{"type": "mouse_click", "button": "left"}
{"type": "mouse_double_click", "button": "left"}

// スクロール
{"type": "scroll", "dx": 0, "dy": -3}

// ドラッグ
{"type": "mouse_down", "button": "left"}
{"type": "mouse_up", "button": "left"}

// キー入力
{"type": "key_press", "key": "a"}
{"type": "key_combo", "keys": ["ctrl", "c"]}

// メディア
{"type": "media", "action": "play_pause"}

// テキスト入力（一括）
{"type": "text_input", "text": "hello world"}

// クリップボード同期
{"type": "clipboard_sync", "text": "copied text"}
```

### PC → スマホ

```json
{"type": "connected", "hostname": "MacBook-Pro", "os": "macos"}
{"type": "pong"}
{"type": "error", "message": "..."}
{"type": "clipboard_sync", "text": "copied from PC"}
```

---

## 3. スマホアプリ（Flutter）画面構成

### 接続画面（初回 / 未接続時）

- IP手入力 or QRスキャン
- 接続履歴（前回のPCに自動再接続）※Pro限定
- PINコード入力

### トラックパッド（メインタブ）

- 広いタッチエリア
  - 1本指: カーソル移動
  - タップ: 左クリック
  - 2本指タップ: 右クリック
  - 2本指スクロール: スクロール
  - 長押し: ドラッグ
- 下部に左クリック / 中クリック / 右クリックボタン

### キーボード（タブ2）

- テキスト入力フィールド
- よく使うキー（Enter, Tab, Esc等）
- 修飾キー（Ctrl, Alt, Shift, Cmd）
- ショートカットプリセット（Ctrl+C, Ctrl+V, Ctrl+Z 等）
  - 無料版: 3個まで / Pro: 無制限

### メディア（タブ3）※Pro限定

- 再生/一時停止、次/前トラック
- 音量スライダー
- ミュートボタン

### クリップボード

- PC/スマホ間のテキスト同期
- iOS: アプリ復帰時に自動同期 or 手動同期ボタン
- Android: バックグラウンド監視可能

### 設定画面

- 感度調整 ※Pro限定
- マウス加速度ON/OFF ※Pro限定
- ダークモード ※Pro限定

### 操作の工夫

- スワイプでタブ切替（画面端からのスワイプのみ、トラックパッド操作と干渉防止）
- トラックパッドのデルタ送信レート制限（16ms間隔 = 60fps）
- 全画面ランドスケープ（横画面）対応
  - トラックパッド: マウスボタンが右端に移動
  - キーボード: 横幅を活かしたワイドレイアウト
  - メディア: コントロールを中央配置

---

## 4. PCサーバー（Python）構成

```
remodeck-server/
├── main.py              # エントリポイント（サーバー起動 + QRコード表示）
├── server.py            # WebSocketサーバー（接続管理・認証）
├── handlers/
│   ├── mouse.py         # マウス制御（pynput.mouse）
│   ├── keyboard.py      # キーボード制御（pynput.keyboard）
│   ├── media.py         # メディアキー制御（OS別の実装）
│   └── clipboard.py     # クリップボード同期（pyperclip）
├── auth.py              # PINコード生成・検証
├── discovery.py         # ローカルIP取得・QRコード生成
├── config.py            # 設定（ポート、感度、セキュリティ等）
└── requirements.txt     # pynput, websockets, qrcode, pyperclip
```

### サーバーの動作

1. `main.py` 起動 → ローカルIP取得 → ポート`8765`でWebSocket待受
2. ターミナルにQRコード + `ws://192.168.x.x:8765` を表示
3. 接続要求 → 4桁PINを表示 → スマホ側で入力 → 認証OK
4. メッセージ受信 → typeに応じてhandlerへディスパッチ
5. ハートビート（5秒間隔ping/pong）で接続監視

### メディアキーのOS別対応

| OS | 方法 |
|---|---|
| macOS | pynputの`Key.media_play_pause`等 |
| Windows | pynputの`Key.media_play_pause`等 |
| Linux | pynput。足りない部分は`subprocess` + `xdotool`でフォールバック |

### クリップボード同期

- `pyperclip`で3OS対応（読み書き）
- PC側: 1秒間隔でクリップボード変更を検知 → スマホに送信
- テキストのみ（v1）

---

## 5. Flutterアプリ構成

```
remodeck-app/
├── lib/
│   ├── main.dart
│   ├── app.dart
│   ├── models/
│   │   └── message.dart          # JSONメッセージのモデル
│   ├── services/
│   │   ├── websocket_service.dart # WebSocket接続管理・再接続
│   │   ├── connection_store.dart  # 接続履歴の永続化
│   │   ├── settings_store.dart   # 設定の永続化
│   │   └── clipboard_service.dart # クリップボード同期
│   ├── screens/
│   │   ├── connect_screen.dart   # 接続画面（QRスキャン + 手入力）
│   │   ├── home_screen.dart      # タブ管理
│   │   └── settings_screen.dart  # 設定
│   └── widgets/
│       ├── trackpad.dart         # タッチパッド（ジェスチャー検出）
│       ├── keyboard_panel.dart   # キーボード入力パネル
│       ├── media_panel.dart      # メディアコントロール
│       ├── shortcut_grid.dart    # ショートカットプリセット一覧
│       └── clipboard_panel.dart  # クリップボード同期UI
└── pubspec.yaml
```

### 主要パッケージ

- `web_socket_channel` — WebSocket通信
- `mobile_scanner` — QRコードスキャン
- `shared_preferences` — 設定・接続履歴の保存
- `vibration` — タップ時の触覚フィードバック
- `google_mobile_ads` — 広告表示

### トラックパッド実装

- `GestureDetector` + `Listener`で生のタッチイベントを取得
- 指の移動量（delta）をそのまま`mouse_move`メッセージとして送信
- 送信レート制限（16ms間隔 = 60fps）で通信量を抑える
- 1本指/2本指の判定は`ScaleGestureRecognizer`で

---

## 6. エラーハンドリングと接続管理

### 接続の信頼性

- WebSocket切断時 → 自動再接続（1秒、2秒、4秒...指数バックオフ、最大30秒）
- スマホがスリープ復帰 → 自動再接続試行
- ハートビート（5秒間隔）→ 3回連続失敗で切断扱い

### スマホ側のUI表示

- 接続中: 緑インジケーター
- 再接続中: 黄色 + スピナー
- 切断: 赤 + 「タップして再接続」

### 入力の信頼性

- トラックパッドのデルタが極小（< 0.5px）→ 送信しない（ノイズ除去）
- メディアキーの連打防止（200msデバウンス）

---

## 7. マネタイズ

### 収益モデル: 無料（広告あり）+ 買い切りPro

| 機能 | 無料版 | Pro（買い切り） |
|---|---|---|
| トラックパッド | ○ | ○ |
| 基本キーボード | ○ | ○ |
| 基本クリック・スクロール | ○ | ○ |
| クリップボード共有（テキスト） | ○ | ○ |
| 広告 | あり（15分ごとに短い全画面広告） | なし |
| メディアコントロール | × | ○ |
| ショートカットプリセット | 3個まで | 無制限 |
| 感度・加速度設定 | デフォルトのみ | カスタマイズ可 |
| 接続履歴・自動再接続 | × | ○ |
| ダークモード | × | ○ |

### 広告ポリシー

- 接続時の広告は出さない
- 無料版は15分ごとにダイアログを表示し「短い広告を見て15分延長」か「Proを購入」を選ぶ
- 広告はAdMobインタースティシャル（静止画 or 約5秒でスキップ可能な動画）。15〜30秒のリワード動画は使わない
  - 静止画のみにしたい場合はAdMob管理画面で広告ユニットの「動画」をオフ
- 広告の読込失敗時は広告なしで15分延長（ユーザーを罰しない）
- 購入をキャンセル/失敗した場合はダイアログを再表示（制限の回避を防ぐ）
- バナー広告は使わない（トラックパッドの誤タップ防止）
- 競合の「課金が不透明」という不満を避け、無料/Proの違いを明確に表示

---

## 8. 将来の拡張（v1スコープ外）

### Phase 2: Bluetooth対応

- `flutter_blue_plus`でBLE通信を追加
- Wi-Fi / Bluetooth自動切り替え

### Phase 3: セキュリティ強化

- TLS暗号化（wss://）
- パスワード認証 + トークン方式

### Phase 4: 高度な機能

- ファイルドラッグ & ドロップ
- 画像クリップボード共有
- カスタムショートカットの登録・編集
- PC画面のミニプレビュー表示
- ゲームパッドモード
- ジャイロ操作
- ウィジェット / ランチャーパネル

---

## v1 スコープまとめ

- Wi-Fi WebSocket接続（QRコード + 手入力 + PIN認証）
- トラックパッド（移動、クリック、スクロール、ドラッグ）
- キーボード（テキスト入力 + 修飾キー + ショートカットプリセット）
- メディアコントロール（再生/一時停止、次/前、音量）※Pro
- クリップボード共有（テキスト限定）
- 設定（感度、加速度）※Pro
- 自動再接続 ※Pro
- 広告（無料版）+ 買い切りPro
- PC側: PyInstallerでの実行ファイル化
