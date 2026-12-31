"""SiegeX: the Ninja Cloak's two pictures for an armory buy menu, in the form Siege2.0-TEH's menu takes (its
ButtonPath and BigInfoPath). SiegeX itself does not sell the device; they are there for a mod that does.

    ui/buymenu_marine/NinjaCloak_Button.dds    882 x 114: the tile, plain and lit, one row of the game's buttons.dds
    ui/buymenu_marine/NinjaCloak_Bigicon.dds   660 x 334: the picture beside the description

Run in a Python with Blender, after make_ninja_device.py (it uses the textures that one wrote):
    python make_ninja_menu.py <mod output> [picture to look at]
"""
import os, sys
import bpy
import numpy as np
from PIL import Image, ImageFilter, ImageOps
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_ninja_device as D
import make_ninja_icon as I

def tile():
    """The weapon bar's shape, larger, pointing left and standing where the game's weapons stand."""
    s = ImageOps.mirror(I.shape(192, 96, True))
    s = s.crop(s.getbbox())
    cells = []
    for lit in (False, True):
        a = Image.new("L", (441, 114), 0)
        a.paste(s, (420 - s.width, (114 - s.height) // 2 - 4))
        core = np.asarray(a, np.float32) / 255
        if lit:                                            # white, with a pale blue glow
            soft = np.maximum(np.asarray(a.filter(ImageFilter.GaussianBlur(5)), np.float32), np.asarray(a.filter(ImageFilter.GaussianBlur(2)), np.float32)) / 255
            alpha = np.maximum(core, soft * 0.85)
            rgb = np.array([170, 235, 240]) * (1 - core[..., None]) + np.array([252, 255, 255]) * core[..., None]
        else:
            alpha, rgb = core, np.broadcast_to(np.array([209, 251, 255]), (114, 441, 3))
        cells.append(np.dstack([rgb, alpha * 255]).round().astype(np.uint8))
    return Image.fromarray(np.concatenate(cells, axis=1))

def big(output):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = D.join(D.build())
    bpy.context.scene.render.engine = "CYCLES"
    bpy.context.scene.cycles.device = "CPU"
    folder = os.path.join(output, "materials", "siege", D.NAME)
    pics = {k: Image.open(folder + k + ".dds").convert("RGBA" if k == "_spec" else "RGB") for k in ("", "_emissive", "_normal", "_spec")}
    bpy.context.scene.render.film_transparent = True
    D.look(ob, pics, "/tmp/ninja_menu", (("big", 200, 36, 0.44),), size=1500, samples=96)
    im = ImageOps.mirror(Image.open("/tmp/ninja_menu_big.png").convert("RGBA"))            # (Blender has it mirrored)
    im = im.crop(im.getchannel("A").point(lambda v: 255 if v > 20 else 0).getbbox())
    # The menu is dark: lifted, as the game's own pictures are.
    a = np.asarray(im, np.float32) / 255
    v = np.clip(a[..., :3] * 1.55, 0, 1)
    a[..., :3] = v + (v * v * (3 - 2 * v) - v) * 0.75
    im = Image.fromarray((a * 255).astype(np.uint8))
    k = min(560 / im.width, 300 / im.height)
    im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    out = Image.new("RGBA", (660, 334), (0, 0, 0, 0))
    out.paste(im, ((660 - im.width) // 2, (334 - im.height) // 2))
    # the thin light line round it
    mask = out.getchannel("A")
    line = np.asarray(mask.filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.GaussianBlur(0.6)), np.float32)[..., None] / 255
    a = np.asarray(out, np.float32) / 255
    alpha = np.maximum(a[..., 3:], line)
    rgb = (a[..., :3] * a[..., 3:] + np.array([0.55, 0.86, 0.96]) * np.clip(line - a[..., 3:], 0, 1)) / np.maximum(alpha, 1e-3)
    return Image.fromarray((np.dstack([np.clip(rgb, 0, 1), alpha]) * 255).round().astype(np.uint8))

if __name__ == "__main__":
    output = sys.argv[1]
    folder = os.path.join(output, "ui", "buymenu_marine")
    os.makedirs(folder, exist_ok=True)
    button, picture = tile(), big(output)
    I.write(button, os.path.join(folder, "NinjaCloak_Button.dds"))
    I.write(picture, os.path.join(folder, "NinjaCloak_Bigicon.dds"))
    if len(sys.argv) > 2:
        s = Image.new("RGB", (900, 480), (18, 38, 46))
        s.paste(button, (10, 10), button); s.paste(picture, (120, 135), picture)
        s.save(sys.argv[2])
