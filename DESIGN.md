# Design System -- RemoDeck

## Product Context
- **What this is:** iPhone app that turns the phone into a trackpad and keyboard for a Mac (plus media keys and clipboard)
- **Who it's for:** People who want to control their Mac from their iPhone every day
- **Space/industry:** Remote control / input device apps (Remote Mouse, Unified Remote, KDE Connect)
- **Project type:** iPhone app (Flutter) + macOS menu-bar app (Swift)

## Aesthetic Direction
- **Direction:** Industrial/Premium
- **Decoration level:** Intentional -- subtle gradients and glass-like surface treatments
- **Mood:** Precision control deck. Like a DJ controller or high-end remote. Professional but not cold. Every surface should feel intentional and satisfying to touch.
- **Reference sites:** remotemouse.net (what NOT to do -- generic utility feel), kdeconnect.kde.org (functional but plain)

## Typography
- **Display/Hero:** Cabinet Grotesk Bold -- geometric, modern, conveys "deck" feel. Used for app title, screen headers.
- **Body:** DM Sans -- readable at small sizes, slight tech feel without being cold. Used for descriptions, labels, button text.
- **UI/Labels:** DM Sans (same as body)
- **Data/Tables:** JetBrains Mono -- for IP addresses, PIN codes, connection info. Supports tabular-nums.
- **Code:** JetBrains Mono
- **Loading:** Google Fonts (DM Sans, JetBrains Mono). Cabinet Grotesk via CDN Fonts or bundled.
- **Scale:**
  - Display: 32px (1.1 line-height)
  - H1: 24px
  - H2: 20px
  - Body: 16px (1.6 line-height)
  - Caption: 13px
  - Label: 11px (uppercase, 2px letter-spacing)
  - Mono/Data: 14-15px

## Color
- **Approach:** Restrained -- dark base, accent is signal not decoration
- **Background:** #0F1117 -- blue-tinted near-black
- **Surface:** #1A1D27 -- elevated cards and panels
- **Surface Hover:** #242836
- **Border:** #2A2E3B
- **Primary:** #3B82F6 -- electric blue. Means "active", "connected", "interactive"
- **Primary Dim:** #2563EB -- pressed/hover state
- **Primary Fill:** #2563EB -- background of filled buttons / selected keys under white text (#3B82F6 under white is only 3.68:1)
- **Primary Glow:** rgba(59, 130, 246, 0.15) -- subtle glow behind primary elements
- **Text:** #E2E8F0
- **Text Muted:** #8B98AD (raised from #64748B for AA)
- **Text Dim:** #7C8AA0 (raised from #475569; hints such as the live-keyboard hint carry information)
- **Semantic:**
  - Connected/Success: #22C55E
  - Warning/Connecting: #F59E0B
  - Disconnected/Error: #F87171 (raised from #EF4444, which was 4.47:1 on Surface)
  - Info: #3B82F6 (same as primary)
- **Dark mode:** Dark first. Light mode ships in v1 (Settings → 表示 / Appearance: 自動 (System) / ライト / ダーク; 自動 follows the iPhone).
- **Light mode (v1):** Same Industrial/Premium direction -- cool slate neutrals, white panels. Primary and semantic colors use darker light-only shades so every text pair meets WCAG AA 4.5:1 (dark keeps the values above).
  - Background: #F3F5F9
  - Surface: #FFFFFF
  - Surface Hover: #E8ECF3
  - Border: #D4DAE4
  - Text: #0F172A
  - Text Muted: #526075
  - Text Secondary (small captions): #334155 (dark: #94A3B8)
  - Text Dim (hints): #5F6B7E (dark: #7C8AA0)
  - Primary: #2563EB, Primary Dim: #1D4ED8, Primary Fill: #2563EB (dark: #3B82F6 / #2563EB / #2563EB)
  - Success: #15803D, Warning: #B45309, Error: #B91C1C (dark: #22C55E / #F59E0B / #F87171)
  - Trackpad gradient: #FFFFFF → #E9EDF4 (dark: #1E2230 → #1A1D27), border primary at 18% (dark 8%)
  - WCAG contrast (light, all ≥ 4.5:1, asserted in `test/theme_test.dart`): Text on Background 16.36:1 / on Surface 17.85:1; Text Muted 5.85 / 6.39; Text Secondary 9.49 / 10.35; Text Dim 4.94 / 5.40; Primary 4.74 / 5.17; Primary Dim 6.14 / 6.70; Error 5.93 / 6.47; Warning 4.60 / 5.02; Success 4.60 / 5.02. White on Primary 5.17:1, on Primary Dim 6.70:1, on the error SnackBar fill (#B91C1C) 6.47:1.
  - WCAG contrast (dark, all ≥ 4.5:1, asserted in `test/theme_test.dart`), on Background / Surface: Text 15.31 / 13.64; Text Muted 6.46 / 5.76; Text Secondary 7.36 / 6.56; Text Dim 5.39 / 4.80; Primary 5.13 / 4.57; Success 8.28 / 7.38; Warning 8.79 / 7.83; Error 6.82 / 6.08. White on Primary Fill (#2563EB) 5.17:1, on the error SnackBar fill 6.47:1. No dark token is decorative-only: every text color is AA.
- **Tokens in code:** `RemoDeckColors` (`remodeck-app/lib/theme.dart`), a ThemeExtension read with `RemoDeckColors.of(context)`; no widget hardcodes colors.

## Spacing
- **Base unit:** 4px
- **Density:** Compact -- maximize trackpad area, controls are dense but not cramped
- **Scale:** 2xs(2) xs(4) sm(8) md(16) lg(24) xl(32) 2xl(48) 3xl(64)

## Layout
- **Approach:** Grid-disciplined -- precision controls need predictable alignment
- **Navigation:** Bottom navigation bar with 4 tabs (Trackpad, Keyboard, Media, Clipboard)
- **Trackpad area:** Must fill all available vertical space. Minimize chrome.
- **Landscape support:** All screens MUST work in both portrait and landscape orientation.
  - Trackpad: in landscape, mouse buttons move to the side (right edge) instead of bottom
  - Keyboard: horizontal layout with wider key buttons
  - Media: controls center in available space
  - Bottom nav remains at bottom but shrinks vertically in landscape
- **Border radius:**
  - sm: 6px (keys, small buttons)
  - md: 10px (cards, inputs, buttons)
  - lg: 16px (panels, trackpad surface, dialogs)
  - full: 9999px (status badges, chips)

## Motion
- **Approach:** Minimal-functional -- haptic feedback over visual animation
- **Easing:** enter(ease-out) exit(ease-in) move(ease-in-out)
- **Duration:** micro(50-100ms) short(150-250ms) medium(250-400ms)
- **Haptics:** Light haptic on tap, medium on click buttons, none during trackpad drag
- **No long animations.** State transitions only: connected/disconnected status, tab switches, dialog open/close.

## Surface Treatments
- **Trackpad surface:** Subtle gradient (linear-gradient 135deg, slightly lighter at top-left). Faint blue border (primary at 8% opacity). Glass-like highlight at top (white at 2% opacity, fading down).
- **Cards/Panels:** Solid surface color with 1px border. No shadows (dark backgrounds don't need them).
- **Buttons:** Primary gets a subtle glow (box-shadow with primary-glow). Secondary has border only.
- **Status badges:** Colored background at 10% opacity + colored border at 20% opacity + colored text.

## Pro vs Free Visual Differences
- **Locked features:** Show a small lock icon (16px) next to the label. Keep the UI element visible but with reduced opacity (0.4) and disabled state.
- **Ad placement:** Banner at bottom of screen, NEVER during trackpad use. Only on keyboard and clipboard tabs.
- **Upgrade prompt:** Settings screen has a clear "Upgrade to Pro" row, not a popup or nag screen.

## Decisions Log
| Date | Decision | Rationale |
|------|----------|-----------|
| 2026-04-05 | Dark mode first | Competitors are all light-first. Dark reduces screen glare during PC use and creates premium feel. |
| 2026-11-28 | Dark AA pass: Text Muted #8B98AD, Text Dim #7C8AA0, Error #F87171, filled buttons on Primary Fill #2563EB | Final review I6: dark muted/hint text and white-on-#3B82F6 fills were below 4.5:1. |
| 2026-11-28 | Light mode added in v1 (System / Light / Dark), darker light-only primary + status shades | Owner request; light palette keeps the cool-slate premium feel and meets WCAG AA 4.5:1 for all text (ruling B8). |
| 2026-11-28 | Japanese + English UI, every label single-line at 375pt | Enforced by `test/layout/no_wrap_test.dart` (ja/en, 375x667). |
| 2026-04-05 | Electric blue (#3B82F6) as sole accent | Blue = connected/active. Restrained palette keeps focus on the control surface. |
| 2026-04-05 | Cabinet Grotesk for display | Geometric, modern, distinctive from competitors' generic sans-serif. |
| 2026-04-05 | JetBrains Mono for technical data | IP addresses and PIN codes feel more professional in monospace. |
| 2026-04-05 | Glass-like trackpad surface | Key differentiator from competitors' flat gray rectangles. Makes the main interaction surface feel premium. |
| 2026-04-05 | Landscape orientation support | User requirement. All screens must adapt to horizontal layout. |
