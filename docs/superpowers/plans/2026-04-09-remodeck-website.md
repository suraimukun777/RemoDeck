# RemoDeck Website Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a dark-themed, bilingual landing page for the RemoDeck app and deploy to Vercel at `remodeck.vercel.app`.

**Architecture:** Single `website/` directory with static HTML/CSS/JS. One landing page (`index.html`) with 6 sections (Hero, Features, Screenshots, Download, FAQ, Footer) plus existing `privacy.html`. Language toggle via JS `data-en`/`data-ja` attributes. Scroll animations via Intersection Observer.

**Tech Stack:** HTML5, CSS3, vanilla JavaScript, Vercel CLI for deployment

---

### Task 1: Project scaffolding and assets

**Files:**
- Create: `website/index.html` (skeleton only)
- Create: `website/css/style.css` (design tokens only)
- Create: `website/js/main.js` (empty)
- Copy: `website/privacy.html` (from `privacy-policy.html`)
- Copy: `website/images/icon.png` (from `remodeck-app/assets/icon.png`)
- Copy: `website/images/screenshots/*.png` (from `screenshots/`)

- [ ] **Step 1: Create directory structure and copy assets**

```bash
mkdir -p website/css website/js website/images/screenshots
cp privacy-policy.html website/privacy.html
cp remodeck-app/assets/icon.png website/images/icon.png
cp screenshots/*.png website/images/screenshots/
```

- [ ] **Step 2: Create CSS with design tokens**

Create `website/css/style.css`:

```css
@import url('https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&display=swap');

:root {
  --bg: #0F1117;
  --surface: #1A1D27;
  --primary: #3B82F6;
  --text: #E2E8F0;
  --text-muted: #64748B;
  --border: #2A2E3B;
  --green: #22C55E;
  --radius-card: 16px;
  --radius-btn: 8px;
  --max-w: 1080px;
}

*, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }

html { scroll-behavior: smooth; }

body {
  background: var(--bg);
  color: var(--text);
  font-family: 'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
  line-height: 1.6;
  -webkit-font-smoothing: antialiased;
}

.container { max-width: var(--max-w); margin: 0 auto; padding: 0 24px; }

section { padding: 80px 0; }

/* Scroll animation base */
.fade-in {
  opacity: 0;
  transform: translateY(30px);
  transition: opacity 0.6s ease, transform 0.6s ease;
}
.fade-in.visible {
  opacity: 1;
  transform: translateY(0);
}
```

- [ ] **Step 3: Create HTML skeleton**

Create `website/index.html`:

```html
<!DOCTYPE html>
<html lang="ja">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>RemoDeck — スマホがPCのリモコンに</title>
  <meta name="description" content="Wi-Fi経由でトラックパッド、キーボード、メディアコントロールをスマホから操作">
  <meta property="og:title" content="RemoDeck">
  <meta property="og:description" content="スマホがPCのリモコンに">
  <meta property="og:image" content="images/icon.png">
  <link rel="icon" href="images/icon.png">
  <link rel="stylesheet" href="css/style.css">
</head>
<body>
  <header id="header"></header>
  <main>
    <section id="hero"></section>
    <section id="features"></section>
    <section id="screenshots"></section>
    <section id="download"></section>
    <section id="faq"></section>
  </main>
  <footer id="footer"></footer>
  <script src="js/main.js"></script>
</body>
</html>
```

- [ ] **Step 4: Create empty JS file**

Create `website/js/main.js`:

```js
// RemoDeck landing page
```

- [ ] **Step 5: Verify in browser**

```bash
open website/index.html
```

Expected: Dark background page loads with no errors in console.

- [ ] **Step 6: Commit**

```bash
git add website/
git commit -m "feat(website): scaffold project structure and copy assets"
```

---

### Task 2: Header with language toggle

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`
- Modify: `website/js/main.js`

- [ ] **Step 1: Add header HTML**

Replace `<header id="header"></header>` in `website/index.html`:

```html
<header id="header">
  <div class="container header-inner">
    <a href="#hero" class="logo">RemoDeck</a>
    <button id="lang-toggle" class="lang-btn" aria-label="Switch language">EN</button>
  </div>
</header>
```

- [ ] **Step 2: Add header CSS**

Append to `website/css/style.css`:

```css
/* ── Header ── */
#header {
  position: fixed;
  top: 0;
  left: 0;
  right: 0;
  z-index: 100;
  padding: 16px 0;
  transition: background 0.3s;
}
#header.scrolled {
  background: rgba(15, 17, 23, 0.85);
  backdrop-filter: blur(12px);
  -webkit-backdrop-filter: blur(12px);
  border-bottom: 1px solid var(--border);
}
.header-inner {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
.logo {
  font-size: 20px;
  font-weight: 700;
  color: var(--primary);
  text-decoration: none;
}
.lang-btn {
  background: var(--surface);
  color: var(--text-muted);
  border: 1px solid var(--border);
  border-radius: var(--radius-btn);
  padding: 6px 14px;
  font-size: 13px;
  font-weight: 600;
  cursor: pointer;
  transition: color 0.2s, border-color 0.2s;
}
.lang-btn:hover {
  color: var(--text);
  border-color: var(--primary);
}
```

- [ ] **Step 3: Add language toggle and scroll detection JS**

Replace content of `website/js/main.js`:

```js
// ── Language Toggle ──
let currentLang = 'ja';

function setLang(lang) {
  currentLang = lang;
  document.documentElement.lang = lang;
  document.querySelectorAll('[data-ja]').forEach(el => {
    el.textContent = lang === 'ja' ? el.dataset.ja : el.dataset.en;
  });
  document.getElementById('lang-toggle').textContent = lang === 'ja' ? 'EN' : 'JA';
  // Update page title
  document.title = lang === 'ja'
    ? 'RemoDeck — スマホがPCのリモコンに'
    : 'RemoDeck — Your Phone, Your PC\'s Remote';
}

document.getElementById('lang-toggle').addEventListener('click', () => {
  setLang(currentLang === 'ja' ? 'en' : 'ja');
});

// ── Header scroll effect ──
const header = document.getElementById('header');
window.addEventListener('scroll', () => {
  header.classList.toggle('scrolled', window.scrollY > 40);
}, { passive: true });

// ── Scroll fade-in ──
const observer = new IntersectionObserver((entries) => {
  entries.forEach(e => { if (e.isIntersecting) e.target.classList.add('visible'); });
}, { threshold: 0.1 });

document.querySelectorAll('.fade-in').forEach(el => observer.observe(el));
```

- [ ] **Step 4: Verify**

Open `website/index.html` in browser. Header should be fixed, language button should toggle between EN/JA, header background should blur on scroll.

- [ ] **Step 5: Commit**

```bash
git add website/
git commit -m "feat(website): add fixed header with language toggle"
```

---

### Task 3: Hero section

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`

- [ ] **Step 1: Add hero HTML**

Replace `<section id="hero"></section>` in `website/index.html`:

```html
<section id="hero">
  <div class="container hero-content">
    <div class="hero-glow"></div>
    <img src="images/icon.png" alt="RemoDeck" class="hero-icon" width="256" height="256">
    <h1 data-ja="スマホがPCのリモコンに" data-en="Your Phone, Your PC's Remote">スマホがPCのリモコンに</h1>
    <p class="hero-sub" data-ja="Wi-Fi経由でトラックパッド、キーボード、メディアコントロールをスマホから操作" data-en="Control trackpad, keyboard, and media from your phone over Wi-Fi">Wi-Fi経由でトラックパッド、キーボード、メディアコントロールをスマホから操作</p>
    <div class="hero-buttons">
      <a href="#download" class="btn btn-primary" data-ja="ダウンロード" data-en="Download">ダウンロード</a>
    </div>
  </div>
</section>
```

- [ ] **Step 2: Add hero CSS**

Append to `website/css/style.css`:

```css
/* ── Hero ── */
#hero {
  min-height: 100vh;
  display: flex;
  align-items: center;
  text-align: center;
  padding-top: 80px;
  position: relative;
  overflow: hidden;
}
.hero-content { position: relative; z-index: 1; }
.hero-glow {
  position: absolute;
  top: 50%;
  left: 50%;
  transform: translate(-50%, -60%);
  width: 500px;
  height: 500px;
  background: radial-gradient(circle, rgba(59,130,246,0.15) 0%, transparent 70%);
  animation: glow-pulse 4s ease-in-out infinite;
  pointer-events: none;
}
@keyframes glow-pulse {
  0%, 100% { opacity: 0.6; transform: translate(-50%, -60%) scale(1); }
  50% { opacity: 1; transform: translate(-50%, -60%) scale(1.1); }
}
.hero-icon {
  border-radius: 22%;
  margin-bottom: 32px;
  filter: drop-shadow(0 0 40px rgba(59,130,246,0.3));
}
#hero h1 {
  font-size: clamp(28px, 5vw, 48px);
  font-weight: 700;
  margin-bottom: 16px;
  letter-spacing: -0.02em;
}
.hero-sub {
  font-size: clamp(15px, 2.5vw, 18px);
  color: var(--text-muted);
  max-width: 540px;
  margin: 0 auto 40px;
}
.hero-buttons { display: flex; gap: 16px; justify-content: center; flex-wrap: wrap; }
.btn {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  padding: 14px 28px;
  border-radius: var(--radius-btn);
  font-size: 15px;
  font-weight: 600;
  text-decoration: none;
  transition: transform 0.2s, box-shadow 0.2s;
  cursor: pointer;
  border: none;
}
.btn:hover { transform: translateY(-2px); }
.btn-primary {
  background: var(--primary);
  color: #fff;
  box-shadow: 0 4px 20px rgba(59,130,246,0.3);
}
.btn-primary:hover { box-shadow: 0 6px 30px rgba(59,130,246,0.4); }
.btn-secondary {
  background: var(--surface);
  color: var(--text);
  border: 1px solid var(--border);
}
```

- [ ] **Step 3: Verify**

Open in browser. Hero should show icon with blue glow animation, catchphrase, subtitle, and download button. Language toggle should switch all text.

- [ ] **Step 4: Commit**

```bash
git add website/
git commit -m "feat(website): add hero section with glow effect"
```

---

### Task 4: Features section

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`

- [ ] **Step 1: Add features HTML**

Replace `<section id="features"></section>`:

```html
<section id="features">
  <div class="container">
    <h2 class="section-title fade-in" data-ja="機能" data-en="Features">機能</h2>
    <div class="features-grid">
      <div class="feature-card fade-in">
        <div class="feature-icon">🖱️</div>
        <h3 data-ja="トラックパッド" data-en="Trackpad">トラックパッド</h3>
        <p data-ja="スムーズなカーソル操作。感度調整、左・中・右クリック対応。" data-en="Smooth cursor control with adjustable sensitivity. Left, middle, and right click.">スムーズなカーソル操作。感度調整、左・中・右クリック対応。</p>
      </div>
      <div class="feature-card fade-in">
        <div class="feature-icon">⌨️</div>
        <h3 data-ja="キーボード" data-en="Keyboard">キーボード</h3>
        <p data-ja="テキスト入力、特殊キー、矢印キー、ショートカット対応。" data-en="Text input, special keys, arrow keys, and shortcut combos.">テキスト入力、特殊キー、矢印キー、ショートカット対応。</p>
      </div>
      <div class="feature-card fade-in">
        <div class="feature-icon">📜</div>
        <h3 data-ja="スクロール" data-en="Scroll">スクロール</h3>
        <p data-ja="2本指スクロール対応。ナチュラルスクロールで直感的に操作。" data-en="Two-finger scroll with natural scrolling for intuitive control.">2本指スクロール対応。ナチュラルスクロールで直感的に操作。</p>
      </div>
      <div class="feature-card fade-in">
        <div class="feature-icon">✋</div>
        <h3 data-ja="ホールド＆ドラッグ" data-en="Hold & Drag">ホールド＆ドラッグ</h3>
        <p data-ja="長押しでウィンドウの移動やリサイズが可能。" data-en="Long-press to drag windows and resize with ease.">長押しでウィンドウの移動やリサイズが可能。</p>
      </div>
      <div class="feature-card fade-in">
        <div class="feature-icon">🖥️</div>
        <h3 data-ja="スペース切替" data-en="Space Switch">スペース切替</h3>
        <p data-ja="macOSのデスクトップスペースをワンタップで切り替え。" data-en="Switch macOS desktop spaces with a single tap.">macOSのデスクトップスペースをワンタップで切り替え。</p>
      </div>
      <div class="feature-card fade-in">
        <div class="feature-icon">📋</div>
        <h3 data-ja="クリップボード" data-en="Clipboard">クリップボード</h3>
        <p data-ja="スマホとPC間でクリップボードをリアルタイム同期。" data-en="Sync clipboard between phone and PC in real-time.">スマホとPC間でクリップボードをリアルタイム同期。</p>
      </div>
    </div>
  </div>
</section>
```

- [ ] **Step 2: Add features CSS**

Append to `website/css/style.css`:

```css
/* ── Section titles ── */
.section-title {
  font-size: clamp(24px, 4vw, 36px);
  font-weight: 700;
  text-align: center;
  margin-bottom: 48px;
}

/* ── Features ── */
.features-grid {
  display: grid;
  grid-template-columns: repeat(2, 1fr);
  gap: 20px;
}
@media (max-width: 640px) {
  .features-grid { grid-template-columns: 1fr; }
}
.feature-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: var(--radius-card);
  padding: 28px;
  transition: transform 0.2s, box-shadow 0.2s;
}
.feature-card:hover {
  transform: translateY(-4px);
  box-shadow: 0 8px 30px rgba(0,0,0,0.3);
}
.feature-icon { font-size: 32px; margin-bottom: 12px; }
.feature-card h3 { font-size: 18px; font-weight: 600; margin-bottom: 8px; }
.feature-card p { color: var(--text-muted); font-size: 14px; line-height: 1.6; }
```

- [ ] **Step 3: Verify**

2-column card grid on desktop, 1-column on mobile. Cards hover with elevation. Language toggle swaps text.

- [ ] **Step 4: Commit**

```bash
git add website/
git commit -m "feat(website): add features section with card grid"
```

---

### Task 5: Screenshots section

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`

- [ ] **Step 1: Add screenshots HTML**

Replace `<section id="screenshots"></section>`:

```html
<section id="screenshots">
  <div class="container">
    <h2 class="section-title fade-in" data-ja="スクリーンショット" data-en="Screenshots">スクリーンショット</h2>
    <div class="screenshots-scroll fade-in">
      <img src="images/screenshots/remodeck-ss-01-connect.png" alt="Connect" loading="lazy">
      <img src="images/screenshots/remodeck-ss-02-trackpad.png" alt="Trackpad" loading="lazy">
      <img src="images/screenshots/remodeck-ss-03-keyboard.png" alt="Keyboard" loading="lazy">
      <img src="images/screenshots/remodeck-ss-04-media.png" alt="Media" loading="lazy">
      <img src="images/screenshots/remodeck-ss-05-clipboard.png" alt="Clipboard" loading="lazy">
    </div>
  </div>
</section>
```

- [ ] **Step 2: Add screenshots CSS**

Append to `website/css/style.css`:

```css
/* ── Screenshots ── */
.screenshots-scroll {
  display: flex;
  gap: 20px;
  overflow-x: auto;
  scroll-snap-type: x mandatory;
  -webkit-overflow-scrolling: touch;
  padding-bottom: 16px;
}
.screenshots-scroll::-webkit-scrollbar { height: 6px; }
.screenshots-scroll::-webkit-scrollbar-track { background: var(--surface); border-radius: 3px; }
.screenshots-scroll::-webkit-scrollbar-thumb { background: var(--border); border-radius: 3px; }
.screenshots-scroll img {
  scroll-snap-align: center;
  height: 480px;
  width: auto;
  border-radius: 12px;
  border: 1px solid var(--border);
  flex-shrink: 0;
}
@media (max-width: 640px) {
  .screenshots-scroll img { height: 360px; }
}
```

- [ ] **Step 3: Verify**

Horizontal scrollable screenshot carousel with scroll snap. Images lazy-load.

- [ ] **Step 4: Commit**

```bash
git add website/
git commit -m "feat(website): add screenshots carousel"
```

---

### Task 6: Download section

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`

- [ ] **Step 1: Add download HTML**

Replace `<section id="download"></section>`:

```html
<section id="download">
  <div class="container">
    <h2 class="section-title fade-in" data-ja="ダウンロード" data-en="Download">ダウンロード</h2>
    <div class="download-grid fade-in">
      <div class="download-card">
        <h3 data-ja="モバイルアプリ" data-en="Mobile App">モバイルアプリ</h3>
        <p data-ja="iPhoneからPCを操作" data-en="Control your PC from iPhone">iPhoneからPCを操作</p>
        <div class="download-buttons">
          <a href="#" class="btn btn-primary" data-ja="App Store" data-en="App Store">App Store</a>
          <span class="coming-soon" data-ja="Google Play — 近日公開" data-en="Google Play — Coming Soon">Google Play — 近日公開</span>
        </div>
      </div>
      <div class="download-card">
        <h3 data-ja="PCサーバー" data-en="PC Server">PCサーバー</h3>
        <p data-ja="PCにインストールして接続" data-en="Install on your PC to connect">PCにインストールして接続</p>
        <div class="download-buttons">
          <a href="https://github.com/suraimukun777/RemoDeck/releases" class="btn btn-secondary">macOS (.app)</a>
          <span class="coming-soon" data-ja="Windows / Linux — 近日公開" data-en="Windows / Linux — Coming Soon">Windows / Linux — 近日公開</span>
        </div>
      </div>
    </div>
  </div>
</section>
```

- [ ] **Step 2: Add download CSS**

Append to `website/css/style.css`:

```css
/* ── Download ── */
.download-grid {
  display: grid;
  grid-template-columns: repeat(2, 1fr);
  gap: 24px;
}
@media (max-width: 640px) {
  .download-grid { grid-template-columns: 1fr; }
}
.download-card {
  background: var(--surface);
  border: 1px solid var(--border);
  border-radius: var(--radius-card);
  padding: 32px;
  text-align: center;
}
.download-card h3 { font-size: 20px; font-weight: 600; margin-bottom: 8px; }
.download-card p { color: var(--text-muted); font-size: 14px; margin-bottom: 24px; }
.download-buttons { display: flex; flex-direction: column; gap: 12px; align-items: center; }
.coming-soon {
  color: var(--text-muted);
  font-size: 13px;
  font-style: italic;
}
```

- [ ] **Step 3: Verify**

Two side-by-side cards on desktop. App Store + GitHub releases links work. "Coming Soon" labels for unavailable platforms.

- [ ] **Step 4: Commit**

```bash
git add website/
git commit -m "feat(website): add download section"
```

---

### Task 7: FAQ section

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`
- Modify: `website/js/main.js`

- [ ] **Step 1: Add FAQ HTML**

Replace `<section id="faq"></section>`:

```html
<section id="faq">
  <div class="container">
    <h2 class="section-title fade-in" data-ja="よくある質問" data-en="FAQ">よくある質問</h2>
    <div class="faq-list fade-in">
      <div class="faq-item">
        <button class="faq-q" data-ja="接続方法は？" data-en="How do I connect?">接続方法は？</button>
        <div class="faq-a"><p data-ja="1. PCでRemoDeck Serverを起動します。2. スマホアプリでQRコードを読み取るか、IPアドレスを手動入力します。3. 表示されたPINを入力して接続完了です。" data-en="1. Launch RemoDeck Server on your PC. 2. Scan the QR code or enter the IP address manually on your phone. 3. Enter the PIN shown on screen to connect.">1. PCでRemoDeck Serverを起動します。2. スマホアプリでQRコードを読み取るか、IPアドレスを手動入力します。3. 表示されたPINを入力して接続完了です。</p></div>
      </div>
      <div class="faq-item">
        <button class="faq-q" data-ja="対応OSは？" data-en="What OS is supported?">対応OSは？</button>
        <div class="faq-a"><p data-ja="モバイル: iOS（Android近日対応予定）。PC: macOS（Windows・Linux近日対応予定）。" data-en="Mobile: iOS (Android coming soon). PC: macOS (Windows & Linux coming soon).">モバイル: iOS（Android近日対応予定）。PC: macOS（Windows・Linux近日対応予定）。</p></div>
      </div>
      <div class="faq-item">
        <button class="faq-q" data-ja="無料ですか？" data-en="Is it free?">無料ですか？</button>
        <div class="faq-a"><p data-ja="基本機能は無料です。RemoDeck Proにアップグレードすると広告非表示・メディアコントロールなどの追加機能が使えます。" data-en="Core features are free. Upgrade to RemoDeck Pro to remove ads and unlock media controls and more.">基本機能は無料です。RemoDeck Proにアップグレードすると広告非表示・メディアコントロールなどの追加機能が使えます。</p></div>
      </div>
      <div class="faq-item">
        <button class="faq-q" data-ja="RemoDeck Proとは？" data-en="What is RemoDeck Pro?">RemoDeck Proとは？</button>
        <div class="faq-a"><p data-ja="広告なし、メディアコントロール、優先サポートが含まれる買い切りのプレミアムプランです。" data-en="A one-time premium upgrade with no ads, media controls, and priority support.">広告なし、メディアコントロール、優先サポートが含まれる買い切りのプレミアムプランです。</p></div>
      </div>
      <div class="faq-item">
        <button class="faq-q" data-ja="データは安全ですか？" data-en="Is my data safe?">データは安全ですか？</button>
        <div class="faq-a"><p data-ja="RemoDeckはローカルWi-Fiのみで通信し、外部サーバーにデータを送信しません。接続はPIN認証で保護されます。" data-en="RemoDeck communicates only over local Wi-Fi and never sends data to external servers. Connections are protected by PIN authentication.">RemoDeckはローカルWi-Fiのみで通信し、外部サーバーにデータを送信しません。接続はPIN認証で保護されます。</p></div>
      </div>
      <div class="faq-item">
        <button class="faq-q" data-ja="接続できない場合は？" data-en="Connection troubleshooting?">接続できない場合は？</button>
        <div class="faq-a"><p data-ja="スマホとPCが同じWi-Fiネットワークに接続されていることを確認してください。ファイアウォールでポート8765が許可されているか確認してください。" data-en="Make sure your phone and PC are on the same Wi-Fi network. Check that port 8765 is allowed through your firewall.">スマホとPCが同じWi-Fiネットワークに接続されていることを確認してください。ファイアウォールでポート8765が許可されているか確認してください。</p></div>
      </div>
    </div>
  </div>
</section>
```

- [ ] **Step 2: Add FAQ CSS**

Append to `website/css/style.css`:

```css
/* ── FAQ ── */
.faq-list { max-width: 720px; margin: 0 auto; }
.faq-item {
  border-bottom: 1px solid var(--border);
}
.faq-q {
  width: 100%;
  background: none;
  border: none;
  color: var(--text);
  font-size: 16px;
  font-weight: 500;
  text-align: left;
  padding: 20px 0;
  cursor: pointer;
  display: flex;
  justify-content: space-between;
  align-items: center;
}
.faq-q::after {
  content: '+';
  font-size: 22px;
  color: var(--text-muted);
  transition: transform 0.3s;
}
.faq-item.open .faq-q::after {
  transform: rotate(45deg);
}
.faq-a {
  max-height: 0;
  overflow: hidden;
  transition: max-height 0.3s ease;
}
.faq-item.open .faq-a {
  max-height: 200px;
}
.faq-a p {
  color: var(--text-muted);
  font-size: 14px;
  line-height: 1.7;
  padding-bottom: 20px;
}
```

- [ ] **Step 3: Add FAQ toggle JS**

Append to `website/js/main.js`:

```js
// ── FAQ Accordion ──
document.querySelectorAll('.faq-q').forEach(btn => {
  btn.addEventListener('click', () => {
    const item = btn.parentElement;
    // Close others
    document.querySelectorAll('.faq-item.open').forEach(el => {
      if (el !== item) el.classList.remove('open');
    });
    item.classList.toggle('open');
  });
});
```

- [ ] **Step 4: Verify**

FAQ questions expand/collapse on click. Only one open at a time. Language toggle swaps Q&A text.

- [ ] **Step 5: Commit**

```bash
git add website/
git commit -m "feat(website): add FAQ accordion section"
```

---

### Task 8: Footer

**Files:**
- Modify: `website/index.html`
- Modify: `website/css/style.css`

- [ ] **Step 1: Add footer HTML**

Replace `<footer id="footer"></footer>`:

```html
<footer id="footer">
  <div class="container footer-inner">
    <div class="footer-links">
      <a href="https://github.com/suraimukun777/RemoDeck/issues" target="_blank" rel="noopener" data-ja="問題を報告" data-en="Report an Issue">問題を報告</a>
      <a href="privacy.html" data-ja="プライバシーポリシー" data-en="Privacy Policy">プライバシーポリシー</a>
    </div>
    <p class="footer-copy">&copy; 2026 RemoDeck</p>
  </div>
</footer>
```

- [ ] **Step 2: Add footer CSS**

Append to `website/css/style.css`:

```css
/* ── Footer ── */
#footer {
  border-top: 1px solid var(--border);
  padding: 32px 0;
}
.footer-inner {
  display: flex;
  justify-content: space-between;
  align-items: center;
  flex-wrap: wrap;
  gap: 16px;
}
.footer-links {
  display: flex;
  gap: 24px;
}
.footer-links a {
  color: var(--text-muted);
  text-decoration: none;
  font-size: 14px;
  transition: color 0.2s;
}
.footer-links a:hover { color: var(--primary); }
.footer-copy {
  color: var(--text-muted);
  font-size: 13px;
}
```

- [ ] **Step 3: Verify**

Footer with links and copyright. Links open correctly.

- [ ] **Step 4: Commit**

```bash
git add website/
git commit -m "feat(website): add footer"
```

---

### Task 9: Deploy to Vercel

**Files:**
- Create: `website/vercel.json` (if needed)

- [ ] **Step 1: Install Vercel CLI**

```bash
npm i -g vercel
```

- [ ] **Step 2: Deploy**

```bash
cd website
vercel --prod
```

Follow prompts:
- Project name: `remodeck`
- Framework: Other
- Build command: (leave empty)
- Output directory: `.`

- [ ] **Step 3: Verify deployment**

Open `https://remodeck.vercel.app` in browser. All sections, language toggle, animations should work.

- [ ] **Step 4: Commit vercel config if created**

```bash
git add website/
git commit -m "chore(website): add vercel deployment config"
```
