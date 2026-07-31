#!/usr/bin/env python3
"""Render TerraJobs brand assets (app icon + splash logo) with Pillow.

Usage:
    scripts/.venv/bin/python scripts/render_brand_assets.py

Outputs (overwritten on each run):
    mobile/assets/brand/app_icon.png     1024x1024 launcher icon
    mobile/assets/brand/splash_logo.png   512x512 native-splash mark

Mark: indigo (#231655) rounded square with a cyan(#4FD1FF)->violet(#7C5CFF)
gradient "H" monogram. The icon sits on a solid deep-indigo backdrop
(#0E0B24) because iOS launcher icons must not contain alpha; the splash
logo keeps transparent corners (the splash background color is supplied
by flutter_native_splash per mode).
"""
from pathlib import Path

from PIL import Image, ImageDraw

OUT_DIR = Path(__file__).resolve().parents[1] / "mobile" / "assets" / "brand"

DEEP = (14, 11, 36)       # #0E0B24 — dark page background (icon backdrop)
INDIGO = (35, 22, 85)     # #231655 — rounded-square fill
CYAN = (79, 209, 255)     # #4FD1FF — gradient start
VIOLET = (124, 92, 255)   # #7C5CFF — gradient end


def horizontal_gradient(size: int, left: tuple, right: tuple) -> Image.Image:
    """Left-to-right RGBA gradient square."""
    mask = Image.linear_gradient("L").rotate(90).resize((size, size))
    a = Image.new("RGBA", (size, size), left + (255,))
    b = Image.new("RGBA", (size, size), right + (255,))
    return Image.composite(b, a, mask)


def h_monogram_mask(size: int) -> Image.Image:
    """Greyscale mask of a stylized H: two uprights + crossbar, round caps."""
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    stroke = size * 0.14
    r = stroke / 2
    top, bottom = size * 0.26, size * 0.74
    left, right = size * 0.30, size * 0.70
    mid = size * 0.50
    d.rounded_rectangle([left - r, top, left + r, bottom], radius=r, fill=255)
    d.rounded_rectangle([right - r, top, right + r, bottom], radius=r, fill=255)
    d.rounded_rectangle([left - r, mid - r, right + r, mid + r], radius=r, fill=255)
    return m


def render(size: int, corner_ratio: float, filename: str, backdrop=None) -> None:
    bg = backdrop + (255,) if backdrop else (0, 0, 0, 0)
    img = Image.new("RGBA", (size, size), bg)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(
        [0, 0, size - 1, size - 1],
        radius=int(size * corner_ratio),
        fill=INDIGO + (255,),
    )
    img.paste(horizontal_gradient(size, CYAN, VIOLET), (0, 0), h_monogram_mask(size))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    img.save(OUT_DIR / filename)
    print(f"wrote {OUT_DIR / filename} ({size}x{size})")


if __name__ == "__main__":
    render(1024, 0.22, "app_icon.png", backdrop=DEEP)  # no alpha for iOS
    render(512, 0.24, "splash_logo.png")               # transparent corners
