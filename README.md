# RemoDeck

iPhone を Mac のトラックパッドとキーボードにするアプリです。同じ Wi-Fi につながっていれば、離れた場所から Mac を操作できます。

- iPhone 版: [App Store](https://apps.apple.com/app/id6761890907)（2026年12月公開）
- Mac 版: [remodeck.vercel.app](https://remodeck.vercel.app) から DMG をダウンロード（メニューバーに常駐するアプリ）

## できること

- **トラックパッド**: カーソル移動、タップでクリック、2本指スクロール（慣性つき・向きの反転も可）、長押しでドラッグ、L/R ボタン
- **キーボード**: 文字入力（日本語も可）と、⌘・⌥・⌃・⇧ などの修飾キー
- **ショートカット**: コピー・貼り付け・取り消し・アプリ切り替え・デスクトップ切り替えなどをワンタップで
- **メディア操作**: 再生・一時停止、曲送り、音量
- **クリップボード送信**: iPhone でコピーした文字を Mac へ送る
- **かんたん接続**: 同じ Wi-Fi の Mac を自動で見つけ、初回は Mac で「許可」を押すだけ。2回目からは自動で再接続
- **ライト／ダークモード**、日本語・英語に対応

## 無料版と Pro

機能はすべて無料で使えます。無料版では広告が表示され、Pro（買い切り ¥480）を買うと広告が消えます。

- 画面下のバナー広告
- 起動時の全画面広告（30分以上離れてから戻ったときにも表示）
- 接続中10分ごとに「広告を見て続ける」か「Pro にする」かを選ぶ画面

## しくみ

```
iPhone アプリ (Flutter)                          Mac アプリ (Swift)
  トラックパッド・キーボードなどの操作            メニューバーに常駐
          │                                            │
          │  ① Bonjour で同じ Wi-Fi の Mac を見つける  │
          │  ② WebSocket で接続                        │
          │  ③ 鍵交換（X25519）と6桁の確認コード        │
          │  ④ 以降の通信はすべて暗号化                │
          │     （ChaCha20-Poly1305）                  │
          └──────────────── Wi-Fi ────────────────────┘
                                                       ▼
                                   受け取った操作を Mac のマウス・キー入力に変換
```

- **ペアリング**: 初回は iPhone と Mac の両方に同じ6桁のコードが表示され、Mac で「許可」を押すと登録されます。お互いの公開鍵を覚えておき、2回目からは確認なしで自動接続します。
- **通信の仕様**: [`protocol/PROTOCOL.md`](protocol/PROTOCOL.md) にまとめています。iPhone 側（Dart）と Mac 側（Swift・CryptoKit）は、[`protocol/test-vectors.json`](protocol/test-vectors.json) の共通テストデータで同じ結果になることを確かめています。
- **プライバシー**: 入力した文字やクリップボードの内容を記録・送信することはありません。通信は同じ Wi-Fi の中だけで行います。

## フォルダ構成

```
remodeck-app/      iPhone アプリ（Flutter）
remodeck-mac/      Mac アプリ（Swift・SwiftUI）
  RemoDeck/          アプリ本体（メニューバー・画面）
  RemoDeckCore/      通信・暗号・入力処理（Swift Package、テストつき）
  scripts/           署名・公証・DMG 作成のスクリプト
protocol/          通信の仕様書とテストデータ
website/           紹介サイト（remodeck.vercel.app）
screenshots/       App Store 用スクリーンショット
docs/              ストア掲載文
docs/design/       設計書（specs）と実装計画（plans）
DESIGN.md          色・文字などのデザインルール
```

## 開発

### iPhone アプリ

```bash
cd remodeck-app
flutter pub get
flutter test      # テスト
flutter run       # 実機・シミュレータで起動
```

- Flutter 3.29、iOS 16 以上
- 開発中のビルドでは、本物ではなくテスト用の広告が表示されます。

### Mac アプリ

```bash
cd remodeck-mac
xcodegen generate              # project.yml から Xcode プロジェクトを作る
open RemoDeck.xcodeproj
swift test --package-path RemoDeckCore   # 通信・暗号まわりのテスト
```

- macOS 13 以上。操作には「アクセシビリティ」の許可が必要です（初回起動時に案内します）。
- 配布用 DMG は `scripts/release.sh <バージョン>` で作成します（Developer ID で署名し、Apple の公証を受けます）。

## 使っている技術

- **iPhone**: Flutter / Dart、`cryptography`、Bonjour（bonsoir）、Google AdMob、App 内課金（StoreKit）
- **Mac**: Swift、SwiftUI、CryptoKit、Network.framework、CGEvent
- **サイト**: HTML / CSS、Vercel

## ライセンス

未定
