"""Frame the Duo screen with Apple's unfolded Duo bezel, put it behind the other devices, write site images.
Usage: python3 finish_duo.py SPLIT_DIR DUO_BEZEL.png SITE_MEDIA_DIR"""
import json, sys
from PIL import Image, ImageDraw, ImageFilter
d, bezel, media = sys.argv[1:4]
L = json.load(open(f"{d}/layout.json"))
bz = Image.open(bezel).convert("RGBA")
a = bz.split()[3].point(lambda v: 255 if v > 0 else 0)
ImageDraw.floodfill(a, (bz.width // 2, bz.height // 2), 128)
m = a.point(lambda v: 255 if v == 128 else 0); box = m.getbbox()
scr = Image.open(f"{d}/duo-screen.png").convert("RGBA").resize((box[2] - box[0], box[3] - box[1]), Image.LANCZOS)
dev = Image.new("RGBA", bz.size, (0, 0, 0, 0)); lay = Image.new("RGBA", bz.size, (0, 0, 0, 0))
lay.paste(scr, box[:2]); dev.paste(lay, (0, 0), m); dev.alpha_composite(bz)
h = L["duo_h"]; dev = dev.resize((round(dev.width * h / dev.height), h), Image.LANCZOS)
W, H = L["canvas"]; canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
blur, off, op = 40, 26, 90; pad = blur * 3  # same shadow as the other devices
sh = Image.new("RGBA", (dev.width + 2 * pad, dev.height + 2 * pad), (0, 0, 0, 0))
s = Image.new("RGBA", dev.size, (0, 0, 0, op)); s.putalpha(dev.split()[3].point(lambda v: v * op // 255))
sh.paste(s, (pad, pad + off), s); sh = sh.filter(ImageFilter.GaussianBlur(blur))
x, y = L["duo_x"], L["base"] - dev.height
canvas.alpha_composite(sh, (x - pad, y - pad)); canvas.alpha_composite(dev, (x, y))
canvas.alpha_composite(Image.open(f"{d}/front.png").convert("RGBA"))
canvas = canvas.crop(canvas.getbbox()); canvas.save(f"{d}/hero-full.png", optimize=True)
print("full", canvas.size)
for w in (960, 1600, 2400):
    r = canvas.resize((w, round(canvas.height * w / canvas.width)), Image.LANCZOS)
    r.save(f"{media}/neon-hero-devices-{w}.webp", quality=86, method=6)
    r.save(f"{media}/neon-hero-devices-{w}.avif", quality=70)
    print(w, r.size)
