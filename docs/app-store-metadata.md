# RemoDeck — App Store Metadata (v1.0.0)

> Updated: 2026-11-29. Pushed to ASC version 9e1d4574-33c1-47c6-a2aa-9223195a15e0 with `asc localizations update`.
> Primary language: ja. Category: UTILITIES. iPhone only.

## Name / Subtitle

| | ja | en-US |
|---|---|---|
| Name | RemoDeck | RemoDeck |
| Subtitle (≤30) | iPhoneでMacをリモート操作 | Control your Mac from iPhone |

## Keywords (≤100)

- ja: `リモコン,トラックパッド,キーボード,Mac,マウス,リモート,プレゼン,音量,クリップボード,ショートカット`
- en-US: `remote,mac,trackpad,mouse,keyboard,presentation,media,volume,clipboard,shortcuts,wifi`

## Promotional text

- ja: 同じWi-FiのMacをiPhoneで操作。トラックパッドもキーボードも、Macで「許可」を押すだけですぐ使えます。
- en-US: Control the Mac on your Wi-Fi from your iPhone. Trackpad and keyboard ready after one click on "Allow".

## Description — ja

```
RemoDeck はiPhone を Mac のトラックパッドとキーボードにするアプリです。同じ Wi-Fi につながっている Mac を自動で見つけ、Mac で「許可」を押すだけで使い始められます。IP アドレスや PIN の入力は不要です。

■ 使い方
1. Mac 用アプリ（無料）をインストールして起動（remodeck.vercel.app）
2. iPhone で RemoDeck を開き、一覧の Mac をタップ
3. 両方に表示される6桁のコードが同じか確かめて、Mac で「許可」

2回目からは開くだけで自動的につながります。

■ できること
・トラックパッド：移動、タップでクリック、2本指でスクロール、右クリックボタン
・キーボード：日本語入力にも対応、打った文字がそのまま Mac に入力されます
・ショートカット：コピー、貼り付け、取り消しなどをワンタップで
・メディア：再生／一時停止、曲送り、音量
・クリップボード：iPhone でコピーした文字を Mac へ送信
・ライト／ダーク表示（iPhone の設定に合わせることもできます）

■ 安心して使えるように
・通信は同じネットワーク内で直接行い、暗号化されます
・入力内容やクリップボードを外部のサーバーに送ることはありません
・新しい iPhone をつなぐときは必ず Mac での許可が必要です

■ 料金
すべての機能を無料で使えます。無料版では画面の下に広告が表示され、接続中10分ごとと起動時に短い全画面広告が表示されます。
RemoDeck Pro（買い切り）で広告が表示されなくなります。

■ 必要なもの
・macOS 13 以降の Mac とMac 用アプリ RemoDeck（無料）
・iPhone と Mac が同じ Wi-Fi に接続されていること
```

## Description — en-US

```
RemoDeck turns your iPhone into a trackpad and keyboard for your Mac. It finds the Mac on your Wi-Fi automatically — just click "Allow" on the Mac and you're in. No IP addresses, no PINs.

HOW IT WORKS
1. Install and open the free Mac app (remodeck.vercel.app)
2. Open RemoDeck on your iPhone and tap your Mac
3. Check that the 6-digit code matches on both, then click "Allow" on the Mac

After that, it reconnects automatically whenever you open the app.

FEATURES
• Trackpad: move, tap to click, two-finger scroll, right-click button
• Keyboard: type live into your Mac, including Japanese input
• Shortcuts: copy, paste, undo and more in one tap
• Media: play/pause, next/previous track, volume
• Clipboard: send text copied on your iPhone to your Mac
• Light and dark mode (or follow your iPhone)

PRIVATE BY DESIGN
• Your iPhone talks directly to your Mac on your local network, encrypted
• Your typing and clipboard never go to any server
• A new iPhone can only connect after you approve it on the Mac

PRICING
Every feature is free. The free version shows a banner ad, plus a short full-screen ad every 10 minutes of connected use and when you open the app.
RemoDeck Pro (one-time purchase) removes ads.

REQUIREMENTS
• A Mac running macOS 13 or later with the free RemoDeck Mac app
• iPhone and Mac on the same Wi-Fi network
```

## In-app purchase

- Product ID `remodeck_pro`, NON_CONSUMABLE, $2.99
- Display name: ja「RemoDeck Pro（広告なし）」/ en「RemoDeck Pro (No Ads)」
- Description: ja「広告を表示しないようにします（買い切り）」/ en「Removes all ads. One-time purchase.」

## Review notes (ja + en)

```
This app is a remote for a Mac and requires the free companion Mac app on the same Wi-Fi network.
Download (signed & notarized DMG): https://remodeck.vercel.app/#download
Steps:
1) Open RemoDeck on the Mac (menu bar) and grant Accessibility permission when asked.
2) Open RemoDeck on the iPhone and tap the Mac in "Nearby Macs".
3) Confirm the 6-digit code matches and click "Allow" on the Mac.
Free users see a banner ad at the bottom, a full-screen app-open ad when opening the app, and every 10 minutes of connected use a choice: watch a short ad or buy RemoDeck Pro (removes all ads).
No account or login is required.

本アプリは同じ Wi-Fi 上の Mac 用コンパニオンアプリ（無料）と組み合わせて使います。
ダウンロード: https://remodeck.vercel.app/#download
手順: 1) Mac で RemoDeck を起動しアクセシビリティを許可 2) iPhone で一覧の Mac をタップ 3) 6桁のコードを確認して Mac で「許可」
無料版は画面下にバナー広告、起動時に全画面広告、接続中10分ごとに「短い広告を見る／Pro を購入」の選択が表示されます。
```

## Store-claim checklist (verify each on device before submission)

- [ ] Auto-discovery of the Mac on the same Wi-Fi
- [ ] 6-digit code shown on both; Allow on Mac connects
- [ ] Auto-reconnect on the second launch
- [ ] Trackpad: move, tap click, two-finger scroll, R button right-click
- [ ] Live keyboard incl. Japanese IME
- [ ] Shortcuts sheet (copy/paste/undo…)
- [ ] Media: play/pause, next/prev, volume
- [ ] Clipboard send iPhone → Mac
- [ ] Light / dark / follow system
- [ ] Banner always; app-open ad on launch; ad choice every 10 min of connected use; Pro removes all

## Export compliance (decided 2026-11-29)

- The app encrypts the LAN link with standard algorithms (X25519, HKDF-SHA256, ChaCha20-Poly1305) from the pure-Dart `cryptography` package — not Apple's OS crypto.
- Apple requires an encryption declaration + documentation only for proprietary crypto, or third-party standard crypto **distributed in France**. Owner chose option A: **France removed from availability**; build answer `usesNonExemptEncryption=false`; Info.plist `ITSAppUsesNonExemptEncryption=false`.
- US EAR: mass-market 740.17(b)(1) — an annual self-classification report to BIS may be due (by Feb 1). Owner to file; Claude drafts on request.
- Next version (option B): switch iOS to CryptoKit via `cryptography_flutter` (force channel policy for small frames; verify frame ordering), then re-add France.
- Stray declaration 39e69d23-… (French store true, CREATED, no document) is unused.
