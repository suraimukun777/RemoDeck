# RemoDeck（iPhone アプリ）

RemoDeck の iPhone アプリです（Flutter）。全体の説明はリポジトリ直下の [README](../README.md) を見てください。

## 動かし方

```bash
flutter pub get
flutter test      # テスト
flutter run       # 実機・シミュレータで起動
```

開発中のビルド（debug）では、本物ではなくテスト用の広告が表示されます。

## 主なフォルダ

```
lib/screens/    画面（接続・ペアリング・操作・設定）
lib/widgets/    トラックパッド、キーボード、各シートなどの部品
lib/services/   接続、Mac の検出、広告、課金、設定の保存
lib/protocol/   Mac との鍵交換と暗号化（protocol/PROTOCOL.md の実装）
lib/l10n/       日本語・英語の文言
test/           テスト
```

## ストア用スクリーンショット

```bash
flutter test screenshot_gen/store_screenshots_test.dart                          # 日本語
flutter test screenshot_gen/store_screenshots_test.dart --dart-define=SHOT_LANG=en  # 英語
python3 screenshot_gen/frame_store_shots.py ja   # 見出しと iPhone の枠を付ける（en も可）
```

実際の画面を 1320×2868 で描画して `../screenshots/v1/<言語>/` に保存し、枠を付けたものを `../screenshots/v1/<言語>-framed/` に保存します。シミュレータは使いません（macOS のヒラギノフォントを使います）。普段の `flutter test` では実行されません。
