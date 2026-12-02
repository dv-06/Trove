"""Generate TROVE's launcher icon, splash mark and in-app wordmark glyph.

Everything is drawn geometrically at 4x supersampling, so the output is crisp
at every density and the glyph is identical across the icon, splash and header.
"""
from PIL import Image, ImageDraw

IVORY = (251, 249, 245, 255)
TERRACOTTA = (151, 66, 33, 255)
SS = 4  # supersampling factor


def chest(draw, size, color):
    """Draw the TROVE chest glyph inside a `size` x `size` box."""
    s = size

    def r(x0, y0, x1, y1, radius):
        draw.rounded_rectangle(
            [x0 * s, y0 * s, x1 * s, y1 * s],
            radius=radius * s,
            fill=color,
        )

    # Lid, body and latch form a treasury chest: archival, and readable at 48dp.
    r(0.195, 0.285, 0.805, 0.435, 0.050)
    r(0.225, 0.435, 0.775, 0.735, 0.040)
    r(0.448, 0.395, 0.552, 0.545, 0.014)
    # Keyhole punched back to the background tone.
    draw.ellipse(
        [0.482 * s, 0.600 * s, 0.518 * s, 0.636 * s],
        fill=(0, 0, 0, 0),
    )


def glyph_png(size, fg, bg):
    img = Image.new("RGBA", (size, size), bg)
    draw = ImageDraw.Draw(img)
    chest(draw, size, fg)
    return img


def transparent_glyph(size, color, inset=0.0):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    box = int(size * (1 - inset * 2))
    layer = Image.new("RGBA", (box, box), (0, 0, 0, 0))
    chest(ImageDraw.Draw(layer), box, color)
    offset = int(size * inset)
    img.alpha_composite(layer, (offset, offset))
    return img


def rounded_icon(size, radius_ratio=0.20):
    """Legacy square icon: terracotta tile with an ivory chest."""
    big = glyph_png(size * SS, IVORY, TERRACOTTA)
    big = big.resize((size, size), Image.LANCZOS)
    mask = Image.new("L", (size * SS, size * SS), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size * SS - 1, size * SS - 1],
        radius=size * SS * radius_ratio,
        fill=255,
    )
    mask = mask.resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(big, (0, 0), mask)
    return out


def adaptive_foreground(size):
    """Adaptive foreground: glyph inside the 66% safe zone, transparent margins."""
    # 108dp canvas, glyph should occupy ~48% of it.
    glyph_box = int(size * 0.50)
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    layer = Image.new("RGBA", (glyph_box, glyph_box), (0, 0, 0, 0))
    chest(ImageDraw.Draw(layer), glyph_box, IVORY)
    offset = (size - glyph_box) // 2
    img.alpha_composite(layer, (offset, offset))
    return img


DENSITIES = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}
RES = "android/app/src/main/res"

for density, scale in DENSITIES.items():
    legacy = int(48 * scale)
    rounded_icon(legacy).save(f"{RES}/mipmap-{density}/ic_launcher.png")
    adaptive_foreground(int(108 * scale)).save(
        f"{RES}/mipmap-{density}/ic_launcher_foreground.png"
    )

# Splash: a square mark on the ivory launch background.
transparent_glyph(288, TERRACOTTA).save(f"{RES}/drawable/splash_mark.png")
transparent_glyph(288, TERRACOTTA).save(f"{RES}/drawable-v21/splash_mark.png")

# In-app brand mark (transparent, terracotta) at 3x for crisp header rendering.
transparent_glyph(256, TERRACOTTA).save("assets/branding/trove_mark.png")

# Store icon for the README / report.
rounded_icon(1024).save("assets/branding/trove_icon.png")
print("branding written")
