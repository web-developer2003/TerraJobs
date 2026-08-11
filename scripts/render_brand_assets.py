#!/usr/bin/env python3
"""Render TerraJobs brand assets (app icon + splash logo) with Pillow.

Usage:
    scripts/.venv/bin/python scripts/render_brand_assets.py

Outputs (overwritten on each run):
    mobile/assets/brand/app_icon.png     1024x1024 launcher icon
    mobile/assets/brand/splash_logo.png   512x512 native-splash mark

Mark: a brand-blue (#3C5BE2) rounded square carrying the white "Tj"
monogram. The icon sits on a solid navy backdrop (#070B17) because iOS
launcher icons must not contain alpha; the splash logo keeps transparent
corners (the splash background color is supplied by flutter_native_splash
per mode).

The monogram geometry mirrors the web mark's 64-unit viewBox
(terrajobs-website components/ui/Logo.tsx) so both stay in sync.
"""
import math
from pathlib import Path

from PIL import Image, ImageDraw

OUT_DIR = Path(__file__).resolve().parents[1] / "mobile" / "assets" / "brand"

NAVY = (7, 11, 23)        # #070B17 — dark page background (icon backdrop)
BRAND = (60, 91, 226)     # #3C5BE2 — rounded-square fill
WHITE = (255, 255, 255)   # monogram

# Supersampling factor: the arc and round caps are drawn at 4x and then
# downscaled, which is what keeps the curves clean at icon sizes.
SS = 4


def _stroke(d: ImageDraw.ImageDraw, points, w) -> None:
    """Polyline with round caps and joins.

    ImageDraw has no stroke-cap/join control and its thick `arc` renders as
    visible stair-steps, so every stroke — straight or curved — is drawn as
    a segment list with a disc stamped at each vertex.
    """
    r = w / 2
    d.line([c for p in points for c in p], fill=255, width=int(round(w)))
    for x, y in points:
        d.ellipse([x - r, y - r, x + r, y + r], fill=255)


def _arc_points(cx, cy, r, start_deg, end_deg, steps=64):
    """Sample an arc into points; angles are clockwise from 3 o'clock."""
    span = end_deg - start_deg
    return [
        (
            cx + r * math.cos(math.radians(start_deg + span * i / steps)),
            cy + r * math.sin(math.radians(start_deg + span * i / steps)),
        )
        for i in range(steps + 1)
    ]


def tj_monogram_mask(size: int) -> Image.Image:
    """Greyscale mask of the Tj monogram, antialiased via supersampling."""
    n = size * SS
    m = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(m)
    u = n / 64  # one unit of the 64-wide reference viewBox
    w = 11 * u  # stroke width

    # T: bar, then stem.
    _stroke(d, [(12 * u, 17.5 * u), (38 * u, 17.5 * u)], w)
    _stroke(d, [(21.5 * u, 17.5 * u), (21.5 * u, 34 * u)], w)

    # j: descender → quarter-turn arc → short tail, drawn as one polyline
    # so the joins stay seamless.
    r = 14 * u  # arc radius, centred at (33u, 37u)
    hook = [(47 * u, 29 * u)]
    hook += _arc_points(33 * u, 37 * u, r, 0, 90)
    hook += [(29 * u, 51 * u)]
    _stroke(d, hook, w)

    # j: the dot.
    dot = 5.6 * u
    d.ellipse(
        [47 * u - dot, 16 * u - dot, 47 * u + dot, 16 * u + dot], fill=255
    )

    return m.resize((size, size), Image.LANCZOS)


def render(size: int, corner_ratio: float, filename: str, backdrop=None) -> None:
    bg = backdrop + (255,) if backdrop else (0, 0, 0, 0)
    img = Image.new("RGBA", (size, size), bg)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle(
        [0, 0, size - 1, size - 1],
        radius=int(size * corner_ratio),
        fill=BRAND + (255,),
    )
    img.paste(
        Image.new("RGBA", (size, size), WHITE + (255,)),
        (0, 0),
        tj_monogram_mask(size),
    )
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    img.save(OUT_DIR / filename)
    print(f"wrote {OUT_DIR / filename} ({size}x{size})")


if __name__ == "__main__":
    render(1024, 0.22, "app_icon.png", backdrop=NAVY)  # no alpha for iOS
    render(512, 0.24, "splash_logo.png")               # transparent corners
