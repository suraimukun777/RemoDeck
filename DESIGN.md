# Design System -- RemoDeck

## Product Context
- **What this is:** Smartphone remote control app for PC (mouse, keyboard, media, clipboard)
- **Who it's for:** People who want to control their PC from their phone daily
- **Space/industry:** Remote control / input device apps (Remote Mouse, Unified Remote, KDE Connect)
- **Project type:** Mobile app (Flutter, iOS/Android)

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
- **Primary Glow:** rgba(59, 130, 246, 0.15) -- subtle glow behind primary elements
- **Text:** #E2E8F0
- **Text Muted:** #64748B
- **Text Dim:** #475569
- **Semantic:**
  - Connected/Success: #22C55E
  - Warning/Connecting: #F59E0B
  - Disconnected/Error: #EF4444
  - Info: #3B82F6 (same as primary)
- **Dark mode:** This IS dark mode first. Light mode is Phase 4 (future).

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
| 2026-04-05 | Dark mode first, no light mode in v1 | Competitors are all light-first. Dark reduces screen glare during PC use and creates premium feel. |
| 2026-04-05 | Electric blue (#3B82F6) as sole accent | Blue = connected/active. Restrained palette keeps focus on the control surface. |
| 2026-04-05 | Cabinet Grotesk for display | Geometric, modern, distinctive from competitors' generic sans-serif. |
| 2026-04-05 | JetBrains Mono for technical data | IP addresses and PIN codes feel more professional in monospace. |
| 2026-04-05 | Glass-like trackpad surface | Key differentiator from competitors' flat gray rectangles. Makes the main interaction surface feel premium. |
| 2026-04-05 | Landscape orientation support | User requirement. All screens must adapt to horizontal layout. |
