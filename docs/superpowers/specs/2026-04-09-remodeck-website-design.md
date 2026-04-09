# RemoDeck Website Design Spec

## Goal

RemoDeck (smartphone-to-PC remote control app) landing page. Communicate the app's value, provide downloads, and host the privacy policy required for App Store submission.

## Hosting

- **Platform:** Vercel (free tier)
- **URL:** `remodeck.vercel.app`
- **Deployment:** Static HTML/CSS/JS, no framework, no build step

## Pages

1. **`index.html`** — Landing page (single-page scroll)
2. **`privacy.html`** — Privacy policy (existing bilingual page, already complete)

## Design System

Matches the mobile app's design tokens:

| Token | Value |
|-------|-------|
| Background | `#0F1117` |
| Surface | `#1A1D27` |
| Primary | `#3B82F6` |
| Text | `#E2E8F0` |
| Text Muted | `#64748B` |
| Border | `#2A2E3B` |
| Green | `#22C55E` |
| Red | `#EF4444` |

- **Font:** Inter (Google Fonts) for headings, system font stack for body
- **Border radius:** 12-16px for cards, 8px for buttons
- **Max content width:** 1080px, centered

## Language

- Japanese and English toggle
- Button in header (fixed nav) and footer
- JS toggles `lang` attribute and swaps text via `data-en` / `data-ja` attributes
- Default: Japanese

## Landing Page Sections

### 1. Header (fixed)

- RemoDeck logo text (left)
- Language toggle button (right)
- Transparent background, blur on scroll

### 2. Hero

- App icon (256px, centered)
- Catchphrase:
  - JA: "スマホがPCのリモコンに"
  - EN: "Your Phone, Your PC's Remote"
- Subtitle:
  - JA: "Wi-Fi経由でトラックパッド、キーボード、メディアコントロールをスマホから操作"
  - EN: "Control trackpad, keyboard, and media from your phone over Wi-Fi"
- App Store badge + "Download Server" button
- Blue glow effect behind icon (radial gradient)

### 3. Features

- 2-column grid on desktop, 1-column on mobile
- Each feature: icon + title + description in a surface-colored card
- Features:
  1. Trackpad — smooth cursor control with sensitivity adjustment
  2. Keyboard — text input, special keys, arrow keys, shortcuts
  3. Scroll — two-finger scroll, natural scrolling
  4. Hold & Drag — long-press to drag windows, resize
  5. Space Switch — switch macOS desktop spaces
  6. Clipboard — sync clipboard between phone and PC
- Cards have subtle border and hover effect (slight elevation)

### 4. Screenshots

- Horizontal scroll / carousel of app screenshots
- 5-7 screenshots showing: connect, trackpad, keyboard, media, clipboard
- Phone mockup frame optional (simple border + rounded corners)
- Scroll snap for mobile

### 5. Download

- Two sections side by side:
  - **Mobile App:** App Store badge (Google Play badge placeholder for future)
  - **PC Server:** Download buttons per OS (macOS .app, Windows .exe, Linux .AppImage)
  - Note: Currently macOS only, other OS buttons show "Coming Soon"
- QR code for quick app download (optional)

### 6. FAQ

- Accordion (click to expand)
- Questions:
  1. How to connect? / 接続方法は？
  2. Supported OS? / 対応OSは？
  3. Is it free? / 無料ですか？
  4. What is RemoDeck Pro? / RemoDeck Proとは？
  5. Is my data safe? / データは安全ですか？
  6. Connection troubleshooting / 接続できない場合は？

### 7. Footer

- "Report an issue" link → GitHub Issues
- Privacy policy link → privacy.html
- Language toggle
- Copyright notice

## Animations

- **Scroll fade-in:** Sections fade in + slide up on scroll (Intersection Observer, CSS transitions)
- **Hero glow:** Animated blue radial gradient pulse (CSS animation)
- **FAQ accordion:** Smooth height transition (CSS max-height)
- **No external animation libraries**

## Responsive Breakpoints

| Breakpoint | Layout |
|------------|--------|
| < 640px | Mobile: single column, stacked |
| 640-1024px | Tablet: 2-col features |
| > 1024px | Desktop: 2-col features, side-by-side download |

## Assets Required

- `icon.png` — App icon (from `remodeck-app/assets/icon.png`)
- `screenshots/*.png` — App screenshots (from `screenshots/`)
- App Store badge SVG
- `privacy.html` — Existing file (copy to website root)

## File Structure

```
website/
  index.html
  privacy.html
  css/
    style.css
  js/
    main.js
  images/
    icon.png
    screenshots/
      *.png
    app-store-badge.svg
```

## Deployment

1. Create `website/` directory with all files
2. `vercel.json` for configuration (if needed)
3. Deploy via Vercel CLI or GitHub integration
