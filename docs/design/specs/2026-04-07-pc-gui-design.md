# RemoDeck PC GUI — 設計仕様

## 概要

RemoDeckのPC側サーバー（現在CLIのみ）にTkinter GUIを追加する。
一般ユーザーがダブルクリックで起動し、QRコードとPINを見てスマホから接続できるようにする。

## フレームワーク

- **Tkinter**（Python標準ライブラリ）
- 追加依存なし。PyInstallerビルドとの互換性も維持。

## メインウィンドウ

コンパクト縦型レイアウト。ウィンドウサイズ約300x500px、リサイズ不可。

### 構成要素（上から順に）

1. **ヘッダー** — 「RemoDeck」ロゴテキスト + バージョン (v0.1.0)
2. **QRコードカード** — `qrcode` ライブラリでPIL Imageを生成 → Tkinter PhotoImage で表示
3. **PINカード** — 4桁のPINを大きい文字（28px相当）で表示、文字間隔広め
4. **ステータスカード** — 接続状態インジケーター
   - 待機中: 黄色●「Waiting for connection...」
   - 接続済: 緑●「Connected — {hostname}」+ IP表示
   - エラー: 赤●「Error」
5. **ボタン領域** — 2つのボタンを横並び
   - 「New PIN」— PINを再生成しQRコードも更新
   - 「Disconnect」— 接続中のクライアントを切断（未接続時はdisabled）

### デザイントークン（モバイルアプリと統一）

- 背景: `#0F1117`
- サーフェス（カード背景）: `#1A1D27`
- プライマリ（アクセント）: `#3B82F6`
- テキスト: `#E2E8F0`
- テキストミュート: `#64748B`
- ボーダー: `#2A2E3B`

## システムトレイ

- ×ボタン → ウィンドウを非表示にしトレイに最小化（サーバーは動作継続）
- トレイアイコンメニュー:
  - 「Open RemoDeck」— ウィンドウを再表示
  - 「Quit」— サーバー停止 & アプリ終了
- ライブラリ: `pystray` + `Pillow`
- macOS: メニューバーに表示 / Windows: タスクトレイに表示

## 自動起動

- メインウィンドウにチェックボックス「Start on login」（デフォルトOFF）
- macOS: `~/Library/LaunchAgents/` にplistを追加/削除
- Windows: `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` にレジストリ追加/削除
- Linux: `~/.config/autostart/` に.desktopファイルを追加/削除

## アーキテクチャ

### 既存コードとの統合

```
main.py (エントリポイント)
├── --headless フラグ → 従来のCLIモード
└── デフォルト → GUI モード
    ├── gui/
    │   ├── __init__.py
    │   ├── app.py          # メインウィンドウ (Tk)
    │   ├── tray.py          # システムトレイ (pystray)
    │   └── autostart.py     # 自動起動設定
    └── remodeck/             # 既存サーバーロジック（変更なし）
        ├── server.py
        ├── config.py
        ├── auth.py
        ├── dispatcher.py
        ├── discovery.py
        └── handlers/
```

### スレッドモデル

- **メインスレッド**: Tkinter UIイベントループ (`mainloop()`)
- **サーバースレッド**: `threading.Thread` でasyncioイベントループを実行
  - `asyncio.run_coroutine_threadsafe()` でGUI→サーバー間通信
  - `root.after()` でサーバー→GUI間通信（UIスレッドセーフ）

### QRコード表示

- `qrcode` ライブラリの `qrcode.make()` で `PIL.Image` を生成
- `PIL.Image` → `ImageTk.PhotoImage` に変換してTkinter `Label` に表示
- 新しい依存: `Pillow`（`pystray` でも必要）

### PIN再生成フロー

1. ユーザーが「New PIN」ボタンをクリック
2. `PinAuth.generate_pin()` を呼び出し
3. 新しいPINをUIに反映
4. QRコード（URL自体は変わらないが）も再描画

### 切断フロー

1. ユーザーが「Disconnect」ボタンをクリック
2. 全認証済みクライアントのWebSocketを閉じる
3. ステータスを「Waiting...」に戻す

## 追加依存パッケージ

- `pystray` — システムトレイ
- `Pillow` — 画像処理（QRコード表示 + pystray用）

## PyInstallerビルド

既存の `build.sh` を更新:
- `Pillow` と `pystray` をhidden importに追加
- `--windowed` フラグ追加（macOSで.app化、Windowsでコンソール非表示）
- `--headless` オプション付きビルドも維持

## CLIモード互換

- `main.py --headless` で従来通りのターミナル出力モード
- GUIがインストールできない環境（ヘッドレスサーバー等）向け
