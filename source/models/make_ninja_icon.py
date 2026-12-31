"""SiegeX: the Ninja Cloak's picture for the weapon bar, ui/siegex_ninja_icon.dds, in the style of the game's
ui/inventory_icons.dds: 128 x 64, one flat pale blue shape pointing right, details cut out, a thin blue halo.
It is the device of make_ninja_device.py from the side, simplified, with its throwing-star shutter turned to the viewer.

Run:  python make_ninja_icon.py <the game's inventory_icons.dds> <mod output> [picture to look at]
"""
import math, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

def shape(width=128, height=64, fine=False):
    """The device, white on black. fine: with details that only a larger picture can hold (make_ninja_menu.py)."""
    K = 8 * width // 128
    im = Image.new("L", (128 * K, 64 * K), 0)
    d = ImageDraw.Draw(im)
    poly = lambda pts, v=255: d.polygon([(x * K, y * K) for x, y in pts], fill=v)
    def line(pts, w, v=255):
        d.line([(x * K, y * K) for x, y in pts], fill=v, width=round(w * K), joint="curve")
        for x, y in (pts[0], pts[-1]): d.ellipse([(x - w / 2) * K, (y - w / 2) * K, (x + w / 2) * K, (y + w / 2) * K], fill=v)
    disc = lambda x, y, r, v=255: d.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=v)
    curve = lambda a, b, c, e, n=24: [tuple((1 - t) ** 3 * a[i] + 3 * t * (1 - t) ** 2 * b[i] + 3 * t * t * (1 - t) * c[i] + t ** 3 * e[i] for i in (0, 1)) for t in (k / n for k in range(n + 1))]
    # guard and trigger
    line(curve((77, 38), (78, 47), (68, 52), (55, 49)), 2.8)
    poly([(59.5, 38), (64.5, 38), (63.5, 42), (65.3, 46), (62, 46.6), (59.5, 43)])
    # grip and foot
    poly([(39, 34), (59, 34), (53.6, 53), (55.5, 54.5), (54, 60), (31.5, 58), (32.5, 51.5), (34.5, 51)])
    # body, tail and the display on its neck
    poly([(23, 27), (30, 21.5), (80, 20), (87, 23), (87, 36), (81, 40.5), (39, 40.5), (36, 36), (26, 33.5)])
    poly([(25, 27), (28, 18), (38, 18), (42, 24)])
    poly([(17, 19.5), (26, 8.5), (33.5, 14.5), (30, 22), (25, 26)])
    # two fangs that close round the emitter
    poly(curve((84, 19.5), (97, 17.5), (108, 20.5), (114, 28.2)) + curve((114, 28.2), (105, 26.3), (97, 25.4), (84, 27)))
    poly(curve((84, 40.8), (97, 42.5), (108, 39.5), (114, 31.8)) + curve((114, 31.8), (105, 33.7), (97, 34.6), (84, 33)))
    poly([(86, 27.4), (96, 27.4), (98, 30), (96, 32.6), (86, 32.6)])
    # the core: a collar that stands out of the body, the throwing star cut out of it
    cx, cy = 60, 20.5
    disc(cx, cy, 15.2)
    star = []
    for k in range(4):                                     # four curved blades
        a = math.radians(45 + 90 * k)
        at = lambda r, t: (cx + r * math.cos(a + math.radians(t)), cy + r * math.sin(a + math.radians(t)))
        star += [at(4.9, -45), at(8.6, -20), at(12.2, 6), at(8.6, 13), at(5.4, 28)]
    poly(star, 0)
    disc(cx, cy, 2.3)
    if fine:
        for x in (41, 45, 49): line([(x, 38), (x + 1.2, 31.5)], 1.3, 0)                    # louvres
        line([(81.3, 21.5), (81.3, 39)], 1.0, 0)                                           # where the fangs begin
        for y in (43, 46.5, 50): line([(35.5 - (y - 43) * 0.15, y), (38.5, y)], 1.0, 0)     # ribs of the grip
        line([(34, 54.2), (53, 55.6)], 1.0, 0)                                             # the foot
    return im.resize((width, height), Image.BOX)

def coloured(core, stock):
    """The stock icons' colour for every strength, taken from their marine weapons, and their halo."""
    a = np.concatenate([np.asarray(stock.crop((0, i * 64, 128, i * 64 + 64))).reshape(-1, 4) for i in (1, 3, 4, 9)]).astype(np.float32)
    ramp = np.zeros((256, 3), np.float32)
    known = [v for v in range(1, 256) if (a[:, 3] == v).sum() > 2]
    for c in range(3): ramp[:, c] = np.interp(np.arange(256), [0] + known, [0] + [a[a[:, 3] == v][:, c].mean() for v in known])
    glow = np.asarray(core.filter(ImageFilter.GaussianBlur(2.2)), np.float32) * 0.8
    alpha = np.maximum(np.asarray(core, np.float32), glow).round().astype(np.uint8)
    return Image.fromarray(np.dstack([ramp[alpha].round().astype(np.uint8), alpha]))

def write(im, path):
    w, h = im.size
    head = struct.pack("<4s7I44x", b"DDS ", 124, 0x100F, h, w, w * 4, 0, 1) + struct.pack("<8I", 32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000) + struct.pack("<5I", 0x1000, 0, 0, 0, 0)
    assert len(head) == 128
    with open(path, "wb") as f: f.write(head + np.asarray(im)[..., [2, 1, 0, 3]].tobytes())

if __name__ == "__main__":
    stock = Image.open(sys.argv[1]).convert("RGBA")
    icon = coloured(shape(), stock)
    write(icon, sys.argv[2] + "/ui/siegex_ninja_icon.dds")
    if len(sys.argv) > 3:
        cells = [stock.crop((0, i * 64, 128, i * 64 + 64)) for i in (1, 3, 4)] + [icon, stock.crop((0, 640, 128, 704))]
        sheet = Image.new("RGB", (5 * 116 * 3, 48 * 3 + 40 + 64 * 5), (46, 50, 56))
        for i, c in enumerate(cells):                      # as large as the bar shows them, three times enlarged
            c = c.resize((96, 48), Image.BILINEAR).resize((288, 144), Image.NEAREST); sheet.paste(c, (i * 348 + 30, 10), c)
        for i, c in enumerate((stock.crop((0, 192, 128, 256)), icon)):
            c = c.resize((640, 320), Image.NEAREST); sheet.paste(c, (120 + i * 760, 180), c)
        sheet.save(sys.argv[3])
