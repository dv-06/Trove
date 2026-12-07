"""Derive TROVE's launcher icons, splash mark and in-app brand assets from Logo.

Reads the canonical `Logo` image at the repository root without redrawing or
substituting artwork, strips only the outer paper margin outside the rounded
tile, and extracts the anti-aliased foreground glyph for Android adaptive icons.
"""
from collections import deque
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
LOGO_PATH = ROOT / "Logo"
RES = ROOT / "android" / "app" / "src" / "main" / "res"
BRANDING_DIR = ROOT / "assets" / "branding"

DENSITIES = {
    "mdpi": 1.0,
    "hdpi": 1.5,
    "xhdpi": 2.0,
    "xxhdpi": 3.0,
    "xxxhdpi": 4.0,
}


def extract_squircle(logo: Image.Image) -> tuple[Image.Image, tuple[int, int, int]]:
    """Return (transparent-outer squircle RGBA, sampled tile RGB)."""
    rgb = logo.convert("RGB")
    w, h = rgb.size
    px = rgb.load()

    # Sample the tile color inside the squircle near top-left interior.
    tile_rgb = px[int(w * 0.24), int(h * 0.24)]

    # Flood-fill the outer light margin connected to the image edges.
    visited = bytearray(w * h)
    outer = bytearray(w * h)
    q: deque[tuple[int, int]] = deque()

    def is_outer_margin(r: int, g: int, b: int) -> bool:
        return r > 205 and g > 195 and b > 190

    for x in range(w):
        for y in (0, h - 1):
            if is_outer_margin(*px[x, y]):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    outer[idx] = 1
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            if is_outer_margin(*px[x, y]):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    outer[idx] = 1
                    q.append((x, y))

    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx]:
                    visited[idx] = 1
                    if is_outer_margin(*px[nx, ny]):
                        outer[idx] = 1
                        q.append((nx, ny))

    rgba = rgb.convert("RGBA")
    out_px = rgba.load()
    corner_bg = px[0, 0]
    bg_luma = (corner_bg[0] * 299 + corner_bg[1] * 587 + corner_bg[2] * 114) / 1000.0
    tile_luma = (tile_rgb[0] * 299 + tile_rgb[1] * 587 + tile_rgb[2] * 114) / 1000.0

    min_x, min_y, max_x, max_y = w, h, 0, 0
    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if outer[idx]:
                # Feather 1px border pixels smoothly if they touch the squircle.
                touches_tile = False
                for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                    if 0 <= nx < w and 0 <= ny < h and not outer[ny * w + nx]:
                        touches_tile = True
                        break
                if touches_tile:
                    r, g, b = px[x, y]
                    luma = (r * 299 + g * 587 + b * 114) / 1000.0
                    alpha = max(0.0, min(1.0, (bg_luma - luma) / max(1.0, bg_luma - tile_luma)))
                    out_px[x, y] = (*tile_rgb, int(round(alpha * 255)))
                else:
                    out_px[x, y] = (0, 0, 0, 0)
            else:
                if x < min_x:
                    min_x = x
                if y < min_y:
                    min_y = y
                if x > max_x:
                    max_x = x
                if y > max_y:
                    max_y = y

    bw = max_x - min_x + 1
    bh = max_y - min_y + 1
    side = max(bw, bh)
    cropped = rgba.crop((min_x, min_y, max_x + 1, max_y + 1))
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(cropped, ((side - bw) // 2, (side - bh) // 2))
    return square, tile_rgb


def extract_foreground_glyph(logo: Image.Image, tile_rgb: tuple[int, int, int]) -> Image.Image:
    """Extract the centered ivory glyph from inside the tile on transparent RGBA."""
    rgb = logo.convert("RGB")
    w, h = rgb.size
    # Restrict strictly inside the squircle interior so outer margins are excluded.
    margin = int(w * 0.18)
    interior = rgb.crop((margin, margin, w - margin, h - margin))
    iw, ih = interior.size
    ipx = interior.load()

    glyph_rgb = ipx[iw // 2, ih // 2]
    tile_luma = (tile_rgb[0] * 299 + tile_rgb[1] * 587 + tile_rgb[2] * 114) / 1000.0
    glyph_luma = (glyph_rgb[0] * 299 + glyph_rgb[1] * 587 + glyph_rgb[2] * 114) / 1000.0

    fg = Image.new("RGBA", (iw, ih), (0, 0, 0, 0))
    fpx = fg.load()
    min_x, min_y, max_x, max_y = iw, ih, 0, 0
    for y in range(ih):
        for x in range(iw):
            r, g, b = ipx[x, y]
            luma = (r * 299 + g * 587 + b * 114) / 1000.0
            t = (luma - tile_luma) / max(1.0, glyph_luma - tile_luma)
            if t <= 0.03:
                continue
            alpha = int(round(max(0.0, min(1.0, t)) * 255))
            fpx[x, y] = (*glyph_rgb, alpha)
            if alpha > 16:
                if x < min_x:
                    min_x = x
                if y < min_y:
                    min_y = y
                if x > max_x:
                    max_x = x
                if y > max_y:
                    max_y = y

    bw = max_x - min_x + 1
    bh = max_y - min_y + 1
    side = max(bw, bh)
    cropped = fg.crop((min_x, min_y, max_x + 1, max_y + 1))
    square = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    square.paste(cropped, ((side - bw) // 2, (side - bh) // 2))
    return square


def adaptive_foreground(glyph: Image.Image, size: int) -> Image.Image:
    """Place the extracted glyph inside Android's 66% safe zone."""
    # ~46% of the 108dp canvas matches the Logo's proportions when masked to 72dp.
    glyph_size = int(round(size * 0.46))
    resized = glyph.resize((glyph_size, glyph_size), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    offset = (size - glyph_size) // 2
    canvas.alpha_composite(resized, (offset, offset))
    return canvas


def main() -> None:
    if not LOGO_PATH.exists():
        raise FileNotFoundError(f"Missing Logo asset at {LOGO_PATH}")

    logo = Image.open(LOGO_PATH)
    squircle, tile_rgb = extract_squircle(logo)
    glyph = extract_foreground_glyph(logo, tile_rgb)

    for density, scale in DENSITIES.items():
        legacy_size = int(round(48 * scale))
        squircle.resize((legacy_size, legacy_size), Image.LANCZOS).save(
            RES / f"mipmap-{density}" / "ic_launcher.png"
        )
        fg_size = int(round(108 * scale))
        adaptive_foreground(glyph, fg_size).save(
            RES / f"mipmap-{density}" / "ic_launcher_foreground.png"
        )

    # Splash screen mark (pre-API 31) and in-app assets using the exact Logo.
    splash = squircle.resize((288, 288), Image.LANCZOS)
    splash.save(RES / "drawable" / "splash_mark.png")
    splash.save(RES / "drawable-v21" / "splash_mark.png")

    BRANDING_DIR.mkdir(parents=True, exist_ok=True)
    squircle.resize((256, 256), Image.LANCZOS).save(BRANDING_DIR / "trove_mark.png")
    squircle.resize((1024, 1024), Image.LANCZOS).save(BRANDING_DIR / "trove_icon.png")

    print(f"branding written; tile_rgb=#{tile_rgb[0]:02X}{tile_rgb[1]:02X}{tile_rgb[2]:02X}")


if __name__ == "__main__":
    main()
