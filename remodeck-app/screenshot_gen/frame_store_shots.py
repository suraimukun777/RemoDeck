"""Frames the raw store screenshots with a headline and an iPhone outline.

Usage: python3 screenshot_gen/frame_store_shots.py [ja|en]  (from remodeck-app/)
Reads  ../screenshots/v1/<lang>/0N-*.png  (1320x2868)
Writes ../screenshots/v1/<lang>-framed/0N-*.png  (1320x2868, App Store 6.9")
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2] / "screenshots" / "v1"
LANG = sys.argv[1] if len(sys.argv) > 1 else "ja"
SRC, OUT = ROOT / LANG, ROOT / f"{LANG}-framed"
W, H = 1320, 2868
FONT_BOLD = "/System/Library/Fonts/ヒラギノ角ゴシック W8.ttc"
SCREEN_W = 900  # whole screen fits above the bottom edge
FONT_REG = "/System/Library/Fonts/ヒラギノ角ゴシック W4.ttc"

BG_TOP, BG_BOTTOM = (15, 17, 35), (30, 52, 120)
ACCENT = (96, 165, 250)
TEXT, SUB = (248, 250, 252), (186, 198, 220)

# (file, accent line, headline, subline)
SHOTS_JA = [
    ("03-trackpad", "トラックパッド", "iPhoneがMacの\nトラックパッドに", "トラックパッドもキーボードも、これひとつで"),
    ("01-connect", "かんたん接続", "同じWi-FiのMacを\n自動で見つける", "IPアドレスもPINも入力不要"),
    ("02-pairing", "安心のペアリング", "Macで「許可」を\n押すだけ", "6桁のコードで本人確認"),
    ("04-shortcuts", "ショートカット", "よく使う操作を\nワンタップで", "コピー・貼り付け・デスクトップ切替"),
    ("05-media", "メディア操作", "音楽も音量も\n手元で", "再生・曲送り・音量を離れた場所から"),
    ("06-settings", "カスタマイズ", "ライトもダークも\n好みに合わせて", "感度やスクロールの向きも調整"),
]

SHOTS_EN = [
    ("03-trackpad", "TRACKPAD", "Your iPhone becomes\na Mac trackpad", "Trackpad and keyboard in one app"),
    ("01-connect", "EASY SETUP", "Finds your Mac\non the same Wi-Fi", "No IP address or PIN to type"),
    ("02-pairing", "SECURE PAIRING", "Just click Allow\non your Mac", "A 6-digit code confirms it's you"),
    ("04-shortcuts", "SHORTCUTS", "Everyday actions\nin one tap", "Copy, paste, switch desktops"),
    ("05-media", "MEDIA", "Music and volume\nin your hand", "Play, skip and set the volume from afar"),
    ("06-settings", "CUSTOMIZE", "Light or dark,\nyour way", "Tune sensitivity and scroll direction"),
]

SHOTS = SHOTS_EN if LANG == "en" else SHOTS_JA


def gradient() -> Image.Image:
    bg = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(bg)
    for y in range(H):
        t = y / (H - 1)
        d.line([(0, y), (W, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM)))
    # soft glow behind the phone
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse((160, 1100, W - 160, 2500), fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(220))
    return Image.composite(Image.new("RGB", (W, H), (59, 130, 246)), bg, glow)


def centered(d: ImageDraw.ImageDraw, y: int, text: str, font, fill, spacing=0) -> int:
    box = d.multiline_textbbox((0, 0), text, font=font, align="center", spacing=spacing)
    d.multiline_text(((W - (box[2] - box[0])) / 2 - box[0], y), text, font=font,
                     fill=fill, align="center", spacing=spacing)
    return y + (box[3] - box[1])


def fitted(d: ImageDraw.ImageDraw, text: str, path: str, size: int, margin: int = 80):
    """The font at [size], shrunk until every line fits inside the margins."""
    while True:
        font = ImageFont.truetype(path, size)
        box = d.multiline_textbbox((0, 0), text, font=font)
        if box[2] - box[0] <= W - 2 * margin or size <= 40:
            return font
        size -= 4


def phone(shot: Image.Image, screen_w: int) -> Image.Image:
    sh = int(shot.height * screen_w / shot.width)
    screen = shot.resize((screen_w, sh), Image.LANCZOS)
    bezel, r = 26, 118
    pw, ph = screen_w + bezel * 2, sh + bezel * 2
    body = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    d = ImageDraw.Draw(body)
    d.rounded_rectangle((0, 0, pw - 1, ph - 1), r, fill=(10, 11, 16, 255), outline=(78, 86, 110, 255), width=5)
    mask = Image.new("L", screen.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, screen_w - 1, sh - 1), r - bezel, fill=255)
    body.paste(screen, (bezel, bezel), mask)
    return body


def touch_hint(img: Image.Image, cx: int, cy: int) -> None:
    """A finger mark with a short trail on the empty trackpad."""
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for i in range(14):
        t = i / 13
        x, y = cx - 260 + 260 * t, cy + 150 - 150 * t * t
        rr = 10 + 18 * t
        d.ellipse((x - rr, y - rr, x + rr, y + rr), fill=(147, 197, 253, int(30 + 90 * t)))
    d.ellipse((cx - 62, cy - 62, cx + 62, cy + 62), fill=(147, 197, 253, 90), outline=(191, 219, 254, 220), width=6)
    img.alpha_composite(layer)


def frame(name: str, accent: str, head: str, sub: str) -> Image.Image:
    img = gradient().convert("RGBA")
    d = ImageDraw.Draw(img)
    y = centered(d, 190, accent, ImageFont.truetype(FONT_BOLD, 50), ACCENT)
    y = centered(d, y + 50, head, fitted(d, head, FONT_BOLD, 112), TEXT, spacing=26)
    centered(d, y + 50, sub, fitted(d, sub, FONT_REG, 52), SUB)

    shot = Image.open(SRC / f"{name}.png").convert("RGB")
    body = phone(shot, SCREEN_W)
    top = H - body.height - 110
    if name == "03-trackpad":
        s = SCREEN_W / shot.width
        touch_hint(body, 26 + int(820 * s), 26 + int(1500 * s))
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        ((W - body.width) // 2 + 10, top + 30, (W + body.width) // 2 + 10, top + body.height + 30),
        118, fill=(0, 0, 0, 150))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(40)))
    img.alpha_composite(body, ((W - body.width) // 2, top))
    return img.convert("RGB")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*.png"):
        old.unlink()
    # Output is numbered in store order (the trackpad leads).
    for i, (name, accent, head, sub) in enumerate(SHOTS, 1):
        out = OUT / f"{i:02d}-{name[3:]}.png"
        frame(name, accent, head, sub).save(out, optimize=True)
        print(out)


if __name__ == "__main__":
    main()
