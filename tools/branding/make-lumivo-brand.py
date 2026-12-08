"""Generates the Lumivo brand assets: the mark, the logo lock-ups, the app icon and the
in-app images that carry the brand. Run from the repository root:

    python tools/branding/make-lumivo-brand.py

The mark: a rounded square with a restrained blue -> violet diagonal, holding a white play
glyph cut by two fine horizontal scan lines (three bands: resolution, scaling). Everything
is geometry, rendered 4x and downsampled, so the output is reproducible and needs no
artwork. Fonts: Segoe UI Semibold (Windows) for the raster wordmark.

Outputs
  assets/brand/lumivo-mark.svg          vector mark
  assets/brand/lumivo-mark-1024.png     mark, 1024 px
  assets/brand/lumivo-logo-dark.png     mark + wordmark for dark backgrounds (README)
  assets/brand/lumivo-logo-light.png    mark + wordmark for light backgrounds (README)
  assets/brand/social-preview.png       1280x640 GitHub social preview
  assets/lumivo.ico                     Windows icon, 16..256 px
  assets/lumivo-app-icon.png            1254 px app icon
  assets/lumivo-logo.png                1536x1024 logo on transparency
  qml/Lumivo/logo.png, logo-dusk.png, logo-light.png     in-app logo per palette (3:2)
  qml/Lumivo/wordmark-dusk*.png         Midnight home wordmark and intro layers
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
BRAND = ROOT / "assets" / "brand"
QML = ROOT / "qml" / "Lumivo"
SS = 4  # supersampling

BLUE = (0x5B, 0x8C, 0xFF)
VIOLET = (0x8B, 0x6C, 0xFF)
INK = (0x0B, 0x0D, 0x14)
TEXT = (0xEE, 0xF0, 0xF6)
GRAPHITE = (0x1A, 0x1E, 0x28)
TAGLINE = "Beyond native resolution."
FONT_DIR = Path("C:/Windows/Fonts")


def font(size, weight="semibold"):
    names = {"semibold": ["seguisb.ttf", "segoeuib.ttf", "arialbd.ttf"],
             "regular": ["segoeui.ttf", "arial.ttf"]}[weight]
    for name in names:
        if (FONT_DIR / name).is_file():
            return ImageFont.truetype(str(FONT_DIR / name), size)
    raise SystemExit("No suitable font found in C:/Windows/Fonts")


def diagonal_gradient(size, c0, c1):
    """size x size RGB gradient from the top-left c0 to the bottom-right c1."""
    t = (np.add.outer(np.arange(size), np.arange(size)) / (2 * size - 2))[..., None]
    rgb = np.array(c0) * (1 - t) + np.array(c1) * t
    return Image.fromarray(rgb.round().astype(np.uint8), "RGB")


# Glyph geometry, in units of the mark's side (shared by the raster and the SVG).
TRI = [(0.385, 0.295), (0.385, 0.705), (0.725, 0.50)]
TRI_INSET = 0.90        # the corners are rounded by stroking the inset triangle
TRI_ROUND = 0.026       # corner radius
CUTS = (0.442, 0.558)   # the two scan lines (centres)
CUT_GAP = 0.021


def glyph_points():
    cx = sum(p[0] for p in TRI) / 3
    cy = sum(p[1] for p in TRI) / 3
    return [(cx + (x - cx) * TRI_INSET, cy + (y - cy) * TRI_INSET) for x, y in TRI]


def glyph_mask(size):
    """The play glyph with its two scan-line cuts, as an L mask on a size x size box."""
    big = size * SS
    m = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(m)
    pts = [(x * big, y * big) for x, y in glyph_points()]
    r = TRI_ROUND * big
    d.polygon(pts, fill=255)
    d.line(pts + [pts[0]], fill=255, width=round(2 * r), joint="curve")
    for x, y in pts:
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    for yc in CUTS:
        d.rectangle((0, (yc - CUT_GAP / 2) * big, big, (yc + CUT_GAP / 2) * big), fill=0)
    return m.resize((size, size), Image.LANCZOS)


def rounded_square_mask(size, radius_frac=0.225):
    big = size * SS
    m = Image.new("L", (big, big), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, big - 1, big - 1), radius=radius_frac * big, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def mark(size, style="gradient"):
    """The app mark as RGBA. style: gradient (brand), graphite (light UI), mono (classic UI)."""
    if style == "gradient":
        body = diagonal_gradient(size, BLUE, VIOLET)
        glyph_colour = (255, 255, 255)
    elif style == "graphite":
        body = Image.new("RGB", (size, size), GRAPHITE)
        glyph_colour = (255, 255, 255)
    else:  # mono: white tile, ink glyph
        body = Image.new("RGB", (size, size), (0xF3, 0xF3, 0xF5))
        glyph_colour = (0x0B, 0x0B, 0x0E)
    out = body.convert("RGBA")
    out.putalpha(rounded_square_mask(size))
    glyph = Image.new("RGBA", (size, size), glyph_colour + (0,))
    glyph.putalpha(glyph_mask(size))
    out.alpha_composite(glyph)
    return out


def text_image(text, size, colour, weight="semibold", tracking=0.0):
    f = font(size * SS, weight)
    widths = [f.getlength(ch) for ch in text]
    total = sum(widths) + tracking * size * SS * (len(text) - 1)
    asc, desc = f.getmetrics()
    img = Image.new("RGBA", (int(total) + 24 * SS, asc + desc), colour + (0,))
    d = ImageDraw.Draw(img)
    x = 0.0
    for ch, w in zip(text, widths):
        d.text((x, 0), ch, font=f, fill=colour + (255,))
        x += w + tracking * size * SS
    box = img.getbbox()
    img = img.crop(box)
    return img.resize((max(1, img.width // SS), max(1, img.height // SS)), Image.LANCZOS)


def lockup(height, text_colour):
    """Mark + 'Lumivo' side by side, transparent background."""
    m = mark(height)
    word = text_image("Lumivo", int(height * 0.62), text_colour, tracking=-0.01)
    gap = int(height * 0.32)
    w = m.width + gap + word.width + int(height * 0.06)
    out = Image.new("RGBA", (w, height), (0, 0, 0, 0))
    out.alpha_composite(m, (0, 0))
    out.alpha_composite(word, (m.width + gap, (height - word.height) // 2 + int(height * 0.02)))
    return out


def on_canvas(img, canvas, height_frac, alpha_scale=1.0):
    """Centre img on a transparent canvas (w, h) at height_frac of the canvas height."""
    cw, ch = canvas
    scale = ch * height_frac / img.height
    im = img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)
    out = Image.new("RGBA", canvas, (0, 0, 0, 0))
    out.alpha_composite(im, ((cw - im.width) // 2, (ch - im.height) // 2))
    return out


def soft_glow(img, sigma, lift=0.45, strength=0.8):
    """A blurred, lightened copy of img's colours (premultiplied blur), alpha scaled."""
    a = np.asarray(img, dtype=np.float64) / 255
    pm = a.copy()
    pm[..., :3] *= pm[..., 3:4]
    chans = [Image.fromarray((pm[..., i] * 255).round().astype(np.uint8)).filter(ImageFilter.GaussianBlur(sigma))
             for i in range(4)]
    b = np.dstack([np.asarray(c, dtype=np.float64) / 255 for c in chans])
    alpha = np.clip(b[..., 3], 1e-6, 1)
    rgb = b[..., :3] / alpha[..., None]
    rgb = rgb + (1 - rgb) * lift
    out = np.dstack([rgb, np.clip(b[..., 3] * strength, 0, 1)])
    return Image.fromarray((out * 255).round().astype(np.uint8), "RGBA")


def save(img, path, **kw):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, optimize=True, **kw)
    print(path.relative_to(ROOT), img.size)


def main():
    BRAND.mkdir(parents=True, exist_ok=True)

    # --- vector mark ---------------------------------------------------------
    u = 256
    path = "M" + " L".join(f"{x * u:.1f} {y * u:.1f}" for x, y in glyph_points()) + " Z"
    cuts = "\n".join(f'      <rect y="{(c - CUT_GAP / 2) * u:.1f}" width="{u}" height="{CUT_GAP * u:.1f}" fill="#000"/>'
                     for c in CUTS)
    hexc = lambda c: "#%02X%02X%02X" % c
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {u} {u}" role="img" aria-label="Lumivo">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="{hexc(BLUE)}"/>
      <stop offset="1" stop-color="{hexc(VIOLET)}"/>
    </linearGradient>
    <mask id="cuts">
      <rect width="{u}" height="{u}" fill="#fff"/>
{cuts}
    </mask>
  </defs>
  <rect width="{u}" height="{u}" rx="{0.225 * u:.1f}" fill="url(#g)"/>
  <path d="{path}" fill="#fff" stroke="#fff" stroke-width="{2 * TRI_ROUND * u:.1f}" stroke-linejoin="round" mask="url(#cuts)"/>
</svg>
"""
    (BRAND / "lumivo-mark.svg").write_text(svg, encoding="utf-8", newline="\n")
    print("assets/brand/lumivo-mark.svg")

    m1024 = mark(1024)
    save(m1024, BRAND / "lumivo-mark-1024.png")
    save(lockup(160, TEXT), BRAND / "lumivo-logo-dark.png")
    save(lockup(160, INK), BRAND / "lumivo-logo-light.png")

    # --- social preview: calm dark card -------------------------------------
    sp = Image.new("RGBA", (1280, 640), INK + (255,))
    lu = lockup(132, TEXT)
    sp.alpha_composite(lu, ((1280 - lu.width) // 2, 196))
    tag = text_image(TAGLINE, 40, (0x9A, 0xA3, 0xB5), weight="regular")
    sp.alpha_composite(tag, ((1280 - tag.width) // 2, 380))
    sub = text_image("Free, open-source real-time video upscaling and frame generation", 26,
                     (0x6E, 0x77, 0x8A), weight="regular")
    sp.alpha_composite(sub, ((1280 - sub.width) // 2, 446))
    line = diagonal_gradient(1280, BLUE, VIOLET).resize((1280, 1)).resize((240, 2))
    sp.paste(line, ((1280 - 240) // 2, 560))
    save(sp.convert("RGB"), BRAND / "social-preview.png")

    # --- app icons ----------------------------------------------------------
    save(mark(1254), ROOT / "assets" / "lumivo-app-icon.png")
    icon_sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    ico = mark(256)
    ico.save(ROOT / "assets" / "lumivo.ico", sizes=[(s, s) for s in icon_sizes])
    print("assets/lumivo.ico", icon_sizes)
    save(on_canvas(m1024, (1536, 1024), 0.72), ROOT / "assets" / "lumivo-logo.png")

    # --- in-app logos (3:2, same canvases as before) -------------------------
    save(on_canvas(mark(512, "mono"), (360, 240), 0.78), QML / "logo.png")
    save(on_canvas(m1024, (720, 480), 0.78), QML / "logo-dusk.png")
    save(on_canvas(mark(1024, "graphite"), (720, 480), 0.78), QML / "logo-light.png")
    # Square, tight marks for the home hero and LumivoIntro.qml (no canvas margin).
    save(mark(256, "mono"), QML / "mark.png")
    save(m1024.resize((256, 256), Image.LANCZOS), QML / "mark-dusk.png")
    save(mark(256, "graphite"), QML / "mark-light.png")

    # --- Midnight wordmark + intro layers (canvas 1164x969, see DuskIntro.qml) --
    W, H = 1164, 969
    layer_mark = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    mk = mark(360)
    layer_mark.alpha_composite(mk, ((W - mk.width) // 2, 70))
    layer_word = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    word = text_image("Lumivo", 250, TEXT, tracking=-0.01)
    layer_word.alpha_composite(word, ((W - word.width) // 2, 500))
    layer_tag = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    tag = text_image(TAGLINE.upper().rstrip("."), 44, (0xA9, 0xB4, 0xD6), weight="regular", tracking=0.18)
    layer_tag.alpha_composite(tag, ((W - tag.width) // 2, 830))
    full = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for layer in (layer_mark, layer_word, layer_tag):
        full.alpha_composite(layer)
    # Intro layers keep their historical file names: n, r, lumivo (stacked = the wordmark).
    save(layer_mark, QML / "wordmark-dusk-n.png")
    save(layer_tag, QML / "wordmark-dusk-r.png")
    save(layer_word, QML / "wordmark-dusk-lumivo.png")
    save(full, QML / "wordmark-dusk.png")
    # Glow: canvas = wordmark box grown by 0.16 x width on every side, at half size.
    pad = round(0.16 * W)
    grown = Image.new("RGBA", (W + 2 * pad, H + 2 * pad), (0, 0, 0, 0))
    grown.alpha_composite(full, (pad, pad))
    grown = grown.resize((round(grown.width / 2), round(grown.height / 2)), Image.LANCZOS)
    tint = Image.new("RGBA", grown.size, BLUE + (0,))
    tint.putalpha(grown.getchannel("A"))
    save(soft_glow(tint, sigma=0.03 * W / 2, lift=0.25, strength=0.55), QML / "wordmark-dusk-glow.png")


if __name__ == "__main__":
    main()
