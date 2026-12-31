"""Drone Carrier and its drone: lays out and paints their textures.

The shapes stay SiegeX++'s (make_drone_carrier.py there). Every flat face gets a place of its own in one
picture per model, and is painted as the part it is: armour plates, flight deck, landing pads, bridge glass,
turbines, exhausts, rotors. Relief goes into the normal map, contact shadow is worked out from the shape.
Writes output/materials/siege/drone_carrier* and siege_drone*, and both models with the new layout.

usage: python paint_drone_carrier.py <folder with drone_carrier.model and siege_drone.model; output/models/siege will do>
       (needs numpy, pillow, opencv; about a minute)
"""
import os, struct, sys
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import dds_blocks as D

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "output"))
OLD = sys.argv[1]
c3 = lambda *a: np.array(a, np.float32)

# Colours as they stand in the picture (sRGB, 0 to 1).
GUN, DARK, ARMOUR, PANEL = c3(.205, .210, .205), c3(.105, .107, .110), c3(.345, .375, .310), c3(.46, .465, .43)
YELLOW, BLACK, WHITE = c3(.66, .48, .10), c3(.075, .075, .075), c3(.74, .74, .69)
STEEL, GLASS = c3(.52, .52, .50), c3(.035, .050, .058)
AMBER, HEAT, JET = c3(.95, .50, .10), c3(1.0, .36, .06), c3(.50, .74, .92)

# Parts in the order they stand in the model file: (painter, faces). The faces of a box: bottom, top, back,
# right, front, left (its x is the left side). Of a drum: its sides, top, bottom.
CARRIER = [("belly", 6), ("armour", 6), ("belt", 6), ("deck", 6)] + [("pad", 10)]*4 + \
          [("bridge", 6), ("mast", 6), ("mast", 6)] + [("arm", 6), ("pod", 12)]*4 + [("engine", 6)] + \
          [("hub", 10)]*4 + [("hatch", 6), ("visor", 6)] + [("jet", 12)]*4 + [("exhaust", 6)]
DRONE = [("keel", 6), ("back", 6), ("nose", 6), ("fin", 6)] + [("mount", 6), ("duct", 40)]*2 + \
        [("blade", 6), ("blade", 6), ("cap", 10)]*2 + [("lens", 6), ("burner", 6)]
BURIED = {("belly", 1): .1, ("armour", 0): .1, ("armour", 1): .45, ("belt", 0): .3, ("belt", 1): .3, ("deck", 0): .1, ("bridge", 0): .1,
          ("pad", 9): .1, ("hub", 9): .1, ("jet", 10): .1, ("engine", 0): .2, ("keel", 1): .2, ("back", 0): .2}   # share of the usual sharpness
SHARED = {"arm", "pod", "jet", "hub", "mount", "duct", "blade", "cap"}      # painted once, used by every copy

def st(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def line(x, half, soft): return 1 - st(half, half + soft, np.abs(x))
def saw(x, step): return (x / step + .5) % 1 * step - step / 2            # distance to the nearest multiple
def noise(shape, blur, rng):
    k = max(1, int(blur / 3)); a = rng.random((shape[0] // k + 8, shape[1] // k + 8), np.float32)
    a = cv2.GaussianBlur(a, (0, 0), max(blur / k, .5)); a = cv2.resize(a, (shape[1], shape[0]), interpolation=cv2.INTER_CUBIC)
    a -= a.mean(); return a / (a.std() + 1e-9)

def words(s, t, text, high, cs=0., ct=0.):
    """Stencilled text, high metres tall, its middle at (cs, ct)."""
    font = ImageFont.load_default(96); box = font.getbbox(text)
    im = Image.new("L", (box[2] + 24, box[3] - box[1] + 24)); ImageDraw.Draw(im).text((12 - box[0], 12 - box[1]), text, 255, font)
    a = cv2.GaussianBlur(np.asarray(im, np.float32) / 255, (0, 0), 1.2); k = (box[3] - box[1]) / high
    return cv2.remap(a, ((s - cs) * k + a.shape[1] / 2).astype(np.float32), (-(t - ct) * k + a.shape[0] / 2).astype(np.float32), cv2.INTER_LINEAR, borderValue=0)


class Face:
    """What a painter works on: one face, laid flat. s runs right, t up, in metres from its middle."""
    def __init__(f, s, t, edge, P, n, rng, i, which, half, mid):
        f.s, f.t, f.edge, f.P, f.n, f.rng, f.i, f.which = s, t, edge, P, n, rng, i, which
        f.x, f.y, f.z = (P - mid).transpose(2, 0, 1); f.hs, f.ht = half
        z = lambda *a: np.zeros(s.shape + a, np.float32)
        f.col, f.h, f.g, f.lit, f.gloss, f.metal, f.keep = z(3), z(), z(), z(3), z(), z(), z()
    top = property(lambda f: f.n[1] > .9); bottom = property(lambda f: f.n[1] < -.9)
    def fill(f, colour, gloss=.30, metal=.15):
        f.col[:] = colour; f.gloss[:] = gloss; f.metal[:] = metal; f.base = colour
    def paint(f, colour, m, gloss=None):
        m = np.clip(m, 0, 1); f.col = f.col * (1 - m[..., None]) + np.asarray(colour) * m[..., None]
        if gloss is not None: f.gloss = f.gloss * (1 - m) + gloss * m
    def groove(f, m, deep=.004): f.g = np.maximum(f.g, np.clip(m, 0, 1)); f.h -= deep * np.clip(m, 0, 1)
    def panel(f, inset=.02, wide=.0022): f.groove(line(f.edge - inset, wide, .002))
    def seams(f, ss=(), ts=(), wide=.0022):
        """Panel lines; every panel gets a shade of its own."""
        for a in ss: f.groove(line(f.s - a, wide, .002))
        for a in ts: f.groove(line(f.t - a, wide, .002))
        k = np.digitize(f.s, sorted(ss)) * 7 + np.digitize(f.t, sorted(ts)) + f.i * 3
        f.col *= (.93 + .16 * ((np.sin(k * 12.9898) * 43758.5453) % 1))[..., None]
    def bolts(f, points, r=.0065):
        for a, b in points:
            d = np.hypot(f.s - a, f.t - b); f.h += .0025 * (1 - st(r * .75, r, d)); f.groove(line(d - r * 1.25, r * .12, r * .3), .001)
            f.paint(STEEL * .8, .6 * (1 - st(r * .6, r * .9, d)))
    def corners(f, inset, r=.0065): f.bolts([(a * (f.hs - inset), b * (f.ht - inset)) for a in (-1, 1) for b in (-1, 1)], r)
    def stripes(f, q, step, m=1.):
        a = st(-.0015, .0015, np.abs(saw(q, step)) - step / 4)[..., None]; f.paint(YELLOW * a + BLACK * (1 - a), np.ones_like(f.s) * m, .32)
    def slots(f, q, step, m, share=.32, deep=.007):
        w = line(saw(q, step), step * share, step * .1) * m; f.groove(w, deep); f.paint(DARK * .5, w * .9); return w
    def light(f, colour, m): f.lit = np.maximum(f.lit, colour * np.clip(m, 0, 1)[..., None]); f.keep = np.maximum(f.keep, np.clip(m * 3, 0, 1))

# --- the carrier ---------------------------------------------------------------------------------------
def belly(f):
    f.fill(GUN * .85, .25)
    if f.bottom:
        f.seams((-.35, 0, .35), (-.75, -.25, .25, .75), .003)
        for a in (-.5, .5): f.slots(f.t - a, .03, line(f.s, .22, .004) * line(f.t - a, .14, .004))
    else:
        f.seams(np.arange(-1, 1.01, .4), ()); f.panel(.022)
        f.slots(f.s, .018, line(saw(f.s - .2, .8), .11, .003) * line(f.t, .05, .003))

def armour(f):
    f.fill(ARMOUR)
    if f.bottom: return
    if f.top:                                               # only its front shows, beside the bridge
        f.seams((-.45, .45), (.62, .85)); f.panel(.02); return
    long = f.hs > 1; f.seams((-.86, -.34, .34, .86) if long else (-.42, .42)); f.panel(.024)
    for a in ((-.60, .60) if long else ()):                 # grey service hatches, each with louvres and four bolts
        d = np.maximum(np.abs(f.s - a) - .19, np.abs(f.t) - .085); f.paint(PANEL, d < 0, .35); f.groove(line(d, .002, .002)); f.h += .002 * (d < -.004)
        f.slots(f.s, .016, line(f.s - a - .07, .075, .002) * line(f.t, .052, .002))
        f.bolts([(a + u * .172, v * .068) for u in (-1, 1) for v in (-1, 1)], .006)
    if long:
        f.paint(WHITE, words(f.s, f.t, "DC-04", .105, 0, .005)); f.paint(YELLOW, line(f.t + .105, .007, .001) * line(f.s, .26, .001))
        f.bolts([(a, b) for a in (-1.10, -.92, .92, 1.10) for b in (-.095, .095)])
    else:
        front = f.n[2] > 0
        if front:
            f.paint(YELLOW, line(np.abs(f.s) - .56, .012, .001) + line(np.abs(f.s) - .60, .005, .001))
            f.slots(f.t, .022, line(f.s, .30, .003) * line(f.t + .02, .075, .003))
        else: f.slots(f.s, .024, (line(np.abs(f.s) - .60, .10, .003)) * line(f.t, .09, .003))
        f.bolts([(a, b) for a in (-.70, -.46, .46, .70) for b in (-.10, .10)])

def belt(f):
    f.fill(GUN)
    if f.top or f.bottom: return
    f.stripes(f.s + f.t, .16); f.groove(line(saw(f.s - .1, .52), .002, .002)); f.bolts([(a, 0) for a in np.arange(-1.17, 1.2, .26) if abs(a) < f.hs - .03], .007)

def deck(f):
    f.fill(GUN * .95, .28)
    if not f.top: return
    x, z = f.P[..., 0], f.P[..., 2]                         # tread plate, landing lines, drains
    u, w = (x + z) * .7071, (x - z) * .7071; row = np.floor(u / .030)
    bar = line(saw(w + .015 * (row % 2), .030), .010, .002) * line(saw(u + .015, .030), .0028, .0018)
    clear = st(.035, .04, f.edge) * st(.018, .022, np.abs(x)) * st(.018, .022, np.abs(z + .25))
    f.h += .002 * bar * clear; f.gloss += .16 * bar * clear; f.col += (.07 * bar * clear)[..., None]
    f.groove(line(np.abs(x) - .018, .002, .002) + line(np.abs(z + .25) - .018, .002, .002)); f.panel(.036)
    f.slots(z, .020, line(x, .014, .002)); f.slots(x, .020, line(z + .25, .014, .002) * (np.abs(x) > .02))
    f.paint(YELLOW, line(f.edge - .055, .009, .001) * (np.abs(saw(x + z, .12)) < .045))
    for sx in (-.4, .4):
        for sz in (.12, -.62): f.paint(WHITE, .85 * line(np.hypot(x - sx, z - sz) - .305, .006, .001) * (np.abs(saw(np.arctan2(z - sz, x - sx), np.pi / 4)) < .28))
    f.corners(.02, .008)

def pad(f):
    f.fill(GUN)
    if f.which < 8: f.stripes(f.s + f.t, .07); f.gloss[:] = .3; return
    if not f.top: return
    r, a = np.hypot(f.x, f.z), np.arctan2(f.z, f.x); f.fill(c3(.135, .137, .138), .16, .06)      # rubber
    f.h += .0012 * line(saw(r, .012), .003, .002) * (r < .18) * (r > .085)
    f.paint(WHITE, line(r - .205, .0085, .001) * (np.abs(saw(a, np.pi / 2)) > .16)); f.paint(YELLOW, line(r - .205, .0085, .001) * (np.abs(saw(a, np.pi / 2)) < .10))
    f.groove(line(r - .228, .002, .002)); f.groove(line(r - .080, .002, .002))
    f.paint(WHITE, words(f.s, f.t, str(f.i + 1), .062, 0, .137) + words(f.s, f.t, str(f.i + 1), .062, 0, -.137))
    f.bolts([(.246 * np.cos(k * np.pi / 4), .246 * np.sin(k * np.pi / 4)) for k in range(8)], .008)
    for k in range(4): d = np.hypot(f.x - .180 * np.cos(k * np.pi / 2 + np.pi / 4), f.z - .180 * np.sin(k * np.pi / 2 + np.pi / 4)); f.paint(DARK, d < .011); f.light(AMBER * .8, 1 - st(.004, .008, d))

def hub(f):                                                 # the clamp that holds a docked drone
    f.fill(STEEL * .55, .45, .4)
    if f.which < 8 or f.bottom: return
    r, a = np.hypot(f.x, f.z), np.arctan2(f.z, f.x)
    f.groove(line(r - .052, .0015, .0015)); f.slots(a, np.pi / 4, line(r - .040, .008, .002), .22, .004)
    f.paint(DARK, r < .024, .5); f.h -= .003 * (1 - st(.020, .024, r)); f.paint(STEEL, line(r - .012, .003, .001))

def bridge(f):
    f.fill(ARMOUR * .92)
    if f.bottom: return
    if f.top: f.panel(.014); f.corners(.03); return
    f.panel(.020); front, back = f.n[2] > .5, f.n[2] < -.5
    if back:                                                # a door between two vents
        d = np.maximum(np.abs(f.s) - .085, np.abs(f.t + .01) - .115); f.paint(PANEL * .85, d < 0); f.groove(line(d, .0025, .002)); f.groove(line(f.s, .0014, .0014) * (d < 0), .002)
        f.slots(f.t, .018, line(np.abs(f.s) - .20, .06, .003) * line(f.t, .07, .003)); f.light(AMBER * .7, line(f.s - .105, .004, .002) * line(f.t, .014, .002))
    elif front: f.seams((-.16, .16)); f.paint(WHITE, words(f.s, f.t, "04", .06, .23, .06)); f.bolts([(a, .11) for a in (-.12, .12)])
    else: f.slots(f.t, .02, line(f.s, .07, .003) * line(f.t + .02, .06, .003)); f.paint(YELLOW, line(f.t - .085, .006, .001) * (f.edge > .03))

def mast(f):
    f.fill(GUN * 1.15, .35)
    if f.hs < .05 and f.ht > .1: f.paint(YELLOW, np.abs(saw(f.t, .11)) < .0275); f.groove(line(saw(f.t, .11), .0015, .0015))

def hatch(f):                                               # sensor housing on the bridge roof
    f.fill(GUN * 1.1, .35)
    if not f.top: return
    f.panel(.012); f.corners(.008, .004)
    d = np.maximum(np.abs(f.s) - .115, np.abs(f.t) - .048); f.paint(GLASS, d < 0, .85); f.groove(line(d - .002, .002, .0015)); f.h -= .003 * (d < -.001)
    for a in (-.0575, .0575): f.paint(GUN, line(f.s - a, .003, .001) * (d < 0), .3)
    f.paint(c3(.16, .21, .22), .8 * (d < -.004) * line(f.s * .7 + f.t - .03 * np.sign(f.s), .012, .012), .9)
    f.slots(f.s, .010, (line(np.abs(f.s) - .162, .026, .002)) * line(f.t, .045, .002))

def visor(f):                                               # the bridge windows
    f.fill(GUN * 1.05, .35)
    if f.top or f.bottom: f.panel(.012); f.bolts([(a, 0) for a in np.arange(-.4, .41, .16)], .005); return
    if f.n[2] < -.5: return
    glass = st(.008, .010, f.edge); f.paint(GLASS, glass, .88); f.h -= .003 * glass; f.keep = np.maximum(f.keep, glass)
    f.paint(c3(.14, .19, .205), glass * st(-.01, .034, f.t) * .75, .9)                          # sky in the glass
    f.paint(c3(.24, .30, .31), glass * .55 * line(saw(f.s - f.t * .8, .23), .022, .014), .9)
    f.light(c3(.10, .20, .19), glass * st(.012, -.030, f.t) * (.35 + .65 * (noise(f.s.shape, 14, f.rng) > .2)))   # instruments below
    f.light(AMBER * .55, glass * line(f.t + .021, .0022, .0012) * line(saw(f.s, .031), .004, .0015) * (np.sin(np.floor(f.s / .031) * 7.3) > .1))
    if f.hs > .2: p = line(saw(f.s, .153), .0045, .0015); f.paint(GUN * 1.05, p, .35); f.h += .004 * p; f.lit *= (1 - p)[..., None]

def arm(f):
    f.fill(ARMOUR)
    if np.abs(f.n[0]) > .9: return
    f.seams((0,) if f.hs > .12 else ()); f.panel(.013); f.corners(.026, .006)
    if f.top: f.paint(YELLOW, line(np.abs(f.t if f.hs > f.ht else f.s) - .055, .006, .001) * (f.edge > .02))

def pod(f):
    f.fill(GUN)
    if f.which < 10:                                        # sides: a yellow lip, cooling fins, a bolted band
        y = f.t; f.paint(ARMOUR, y > .085); f.groove(line(y - .085, .002, .002)); f.groove(line(y + .105, .002, .002))
        f.slots(f.s, .0185, line(y + .010, .070, .003) * line(f.s, .072, .002), .28, .008)
        f.stripes(f.s + y, .062, line(y - .143, .013, .001)); f.bolts([(a, -.132) for a in (-.06, .06)] + [(a, .107) for a in (-.06, .06)], .005)
        return
    if f.bottom: return
    f.fill(ARMOUR); r, a = np.hypot(f.x, f.z), np.arctan2(f.z, f.x); LID[CAP](f, r, a)

def cap_hatch(f, r, a):                                     # a closed armoured lid with a service hatch
    f.groove(line(r - .262, .002, .002)); f.bolts([(.275 * np.cos(k * np.pi / 5), .275 * np.sin(k * np.pi / 5)) for k in range(10)], .006)
    ring = (r > .125) & (r < .250); f.groove(line(r - .250, .002, .002)); f.groove(line(saw(a, np.pi / 3) * r, .002, .002) * ring)
    f.col *= (.95 + .10 * (np.floor(a / (np.pi / 3) + .5) % 2) * ring)[..., None]
    f.slots(r, .016, line(saw(a, 2 * np.pi / 3) * r, .050, .003) * line(r - .188, .036, .002))
    f.bolts([(q * np.cos(k * np.pi / 3 + np.pi / 6 + d), q * np.sin(k * np.pi / 3 + np.pi / 6 + d)) for k in range(6) for q in (.145, .232) for d in (-.14 * .2 / q, .14 * .2 / q)], .0045)
    f.paint(YELLOW, line(r - .125, .006, .001)); lid = 1 - st(.110, .114, r); f.paint(GUN * 1.15, lid, .35); f.h += .005 * lid
    f.groove(line(r - .114, .002, .002)); f.groove(line(r - .078, .0015, .0015)); f.bolts([(.096 * np.cos(k * np.pi / 3), .096 * np.sin(k * np.pi / 3)) for k in range(6)], .006)
    grip = np.maximum(np.abs(f.s) - .042, np.abs(f.t) - .013); f.groove(line(grip, .002, .002)); f.paint(STEEL * .75, grip < -.003, .5); f.h += .004 * (grip < -.003)

def cap_louvre(f, r, a):                                    # straight armoured louvres in a round frame
    f.groove(line(r - .262, .002, .002)); f.bolts([(.275 * np.cos(k * np.pi / 5), .275 * np.sin(k * np.pi / 5)) for k in range(10)], .006)
    hole = 1 - st(.222, .226, r); f.paint(GUN, line(r - .236, .012, .001), .35); q = (f.t / .050) % 1          # each slat leans: bright lip, dark gap
    f.paint(DARK * .45, hole, .2); slat = hole * st(.24, .27, q); f.paint(ARMOUR * (.55 + .50 * q[..., None]), slat, .32); f.h += hole * (.012 * q * (q > .25) - .008)
    f.paint(STEEL * .9, hole * line(q - .97, .02, .02) * .7, .45); beam = line(np.abs(f.s) - .085, .009, .002) * hole
    f.paint(GUN * 1.1, beam, .35); f.h = np.where(beam > .5, .004, f.h); f.keep = np.maximum(f.keep, hole * (q < .24) * (1 - beam))

def cap_core(f, r, a):                                      # stepped heat rings with a faint warm core
    f.groove(line(r - .262, .002, .002)); f.bolts([(.275 * np.cos(k * np.pi / 5), .275 * np.sin(k * np.pi / 5)) for k in range(10)], .006)
    hole = 1 - st(.240, .244, r); f.paint(DARK * .6, hole, .25); w = saw(r - .012, .038); rib = line(w, .0125, .002) * hole * (r > .06)
    f.paint(GUN * (1.25 - 1.6 * r[..., None]), rib, .42); f.h += .010 * rib - .03 * (hole * (.24 - np.minimum(r, .24)))
    for k in range(3): b = line(np.sin(a - k * np.pi / 3) * r, .008, .002) * hole * (r > .05); f.paint(GUN * 1.1, b, .35); f.h += .006 * b
    f.light(HEAT * .55, hole * (1 - rib) * st(.17, .05, r) * (r > .045) * (1 - np.max([line(np.sin(a - k * np.pi / 3) * r, .008, .002) for k in range(3)], 0)))
    f.paint(STEEL * .6, r < .047, .45); f.h += .004 * (1 - st(.03, .047, r)); f.groove(line(r - .028, .0015, .0015))

LID = {"hatch": cap_hatch, "louvre": cap_louvre, "core": cap_core}; CAP = "core"      # what the pods wear on top

def jet(f):                                                 # the thruster seen from below
    f.fill(GUN * .7, .3)
    if not f.bottom: return
    r, a = np.hypot(f.x, f.z), np.arctan2(f.z, f.x); q = (a - r * 2.5) % (2 * np.pi / 14) / (2 * np.pi / 14)
    ring = st(.062, .070, r) * (1 - st(.176, .184, r)); vane = line(q - .5, .27, .06) * ring
    f.paint(DARK * .5, ring); f.paint(GUN * 1.1, vane, .4); f.h += .006 * vane - .006 * ring; f.groove(line(r - .198, .002, .002))
    f.light(JET, ring * (1 - vane) * (.25 + .55 * st(.176, .075, r))); f.light(JET * .22, vane * st(.17, .07, r)); f.keep *= ring
    f.paint(STEEL * .7, r < .060, .4); f.h += .006 * (1 - st(.030, .062, r)); f.groove(line(r - .035, .0015, .0015))

def engine(f):
    f.fill(ARMOUR * .92)
    if f.bottom: return
    f.seams((-.25, .25)); f.panel(.014); f.corners(.028, .006)
    if not f.top and f.hs > .3: f.slots(f.s, .017, line(np.abs(f.s) - .375, .075, .003) * line(f.t, .045, .003)); f.paint(YELLOW, words(f.s, f.t, "HOT", .045))
    if f.top: f.slots(f.t, .016, line(np.abs(f.s) - .12, .08, .003) * line(f.t, .04, .003))

def grille(f, step, frame):
    """Slats with the burn behind them, hottest in the middle."""
    f.fill(GUN * .9, .35); hole = st(frame, frame + .003, f.edge); gap = line(saw(f.t, step), step * .27, step * .08) * hole
    f.paint(DARK * .5, hole); f.paint(c3(.30, .24, .20), hole * (1 - gap), .35); f.h += .005 * hole * (1 - gap) - .006 * hole
    warm = np.exp(-(f.s / f.hs / .62) ** 2) * (.8 + .2 * np.clip(noise(f.s.shape, 25, f.rng), -1, 1))
    f.light(HEAT, gap * (.10 + .75 * warm)); f.light(c3(1, .78, .35), gap * .55 * warm ** 3 * line(saw(f.t, step), step * .08, step * .14)); f.light(HEAT * .10, hole * (1 - gap) * warm)
    f.keep = np.maximum(f.keep, hole * .6)

def exhaust(f):
    if f.n[2] < -.5:
        grille(f, .030, .016)
        for a in (-.2, 0, .2): p = line(f.s - a, .008, .002); f.paint(GUN, p); f.lit *= (1 - p)[..., None]; f.h += .006 * p
    else: f.fill(GUN)

# --- the drone -------------------------------------------------------------------------------------------
def keel(f):
    f.fill(GUN, .3)
    if f.top: return
    f.panel(.010, .0012)
    if f.bottom: f.seams((), (-.08, .08), .0012); f.slots(f.t, .012, line(f.s, .025, .002) * line(f.t, .05, .002), deep=.004)
    elif np.abs(f.n[0]) > .5: f.slots(f.s, .009, line(f.s, .06, .002) * line(f.t, .014, .0015), deep=.003); f.bolts([(a, 0) for a in (-.16, -.09, .09, .16)], .0035)

def back(f):
    f.fill(ARMOUR)
    if f.bottom: return
    if f.top: f.seams((), (-.05, -.105), .0012); f.panel(.007, .0010); f.slots(f.t, .009, line(f.s, .035, .002) * line(f.t + .078, .018, .001), deep=.003); return
    f.panel(.009, .0012)
    if np.abs(f.n[0]) > .3:
        f.seams((-.115, .115), (), .0012); fore = f.s * -np.sign(f.n[0])
        f.paint(YELLOW, line(fore - .150, .008, .0008) * (f.edge > .009)); f.paint(YELLOW, line(fore - .170, .003, .0008) * (f.edge > .009))
        f.paint(WHITE, words(f.s, f.t, "D-04", .024, 0, .002)); f.bolts([(a, b) for a in (-.10, .10) for b in (-.022, .022)], .0032)
    elif f.n[2] > 0: f.paint(DARK, f.edge > .012)

def nose(f):                                                # the warhead
    f.fill(YELLOW)
    if f.n[2] > .9: f.fill(STEEL * .7, .5, .4); return
    if f.n[2] < -.9: return
    q = f.P[..., 2] - .24; f.stripes(q + .0, .060, (q > .012) * (q < .118)); f.groove(line(q - .010, .0011, .0011)); f.groove(line(q - .121, .0011, .0011))
    f.paint(STEEL * .75, q > .150, .5); f.groove(line(q - .149, .001, .001)); f.h += .0015 * (q > .150)

def fin(f):
    f.fill(ARMOUR)
    if np.abs(f.n[0]) > .9: f.paint(YELLOW, f.t > .045); f.paint(BLACK, line(f.t - .045, .004, .0008)); f.panel(.007, .001); f.groove(line(f.t + .03, .001, .001)); f.paint(WHITE, words(f.s, f.t, "04", .026, 0, .004))

def mount(f): f.fill(GUN * 1.2, .35); f.panel(.004, .0008)

def duct(f):
    ring = f.which % 4; f.fill(GUN * 1.1, .35)
    if ring == 0: f.paint(ARMOUR, np.abs(f.t) < .022); f.groove(line(np.abs(f.t) - .022, .001, .001)); f.stripes(f.s + f.t, .024, line(f.t - .0285, .0045, .0008)); f.bolts([(0, 0)], .0035)
    elif ring == 1: f.fill(DARK * 1.1, .3); f.groove(line(saw(f.t, .014), .001, .001), .002)
    elif ring == 2: f.fill(ARMOUR * .9)

def blade(f):
    f.fill(c3(.13, .135, .14), .45, .1); along = f.s if f.hs > f.ht else f.t
    if np.abs(f.n[1]) > .9:
        f.paint(YELLOW, st(.066, .067, np.abs(along)) * (np.abs(along) < .080)); across = f.t if f.hs > f.ht else f.s
        f.paint(STEEL * .8, .7 * st(.009, .0145, across * np.sign(along)), .5); f.h += .002 * np.cos(across / .016 * 1.4)

def cap(f):
    f.fill(STEEL * .7, .5, .45)
    if f.top: r = np.hypot(f.x, f.z); f.groove(line(r - .017, .0008, .0008), .001); f.paint(DARK, r < .007); f.h += .003 * (1 - st(.0, .02, r))

def lens(f):                                                # the drone's eye: a dark lens in a housing
    f.fill(GUN * 1.05, .35)
    if not f.top: return
    f.panel(.004, .0008); r = np.hypot(f.s, f.t - .008); f.corners(.008, .0028)
    f.groove(line(r - .0335, .0009, .0009), .002); f.paint(STEEL * .6, line(r - .030, .0024, .0008), .5); inside = 1 - st(.0262, .0274, r); f.paint(GLASS, inside, .92)
    f.h += .004 * np.sqrt(np.clip(1 - (r / .027) ** 2, 0, 1)) * inside; f.keep = np.maximum(f.keep, inside)
    f.paint(c3(.16, .10, .20), inside * line(r - .017, .004, .004) * .7); f.paint(c3(.50, .55, .56), inside * .7 * line(np.hypot(f.s + .010, f.t - .018) - .004, .003, .003))
    f.light(c3(.80, .10, .03), inside * (1 - st(.003, .009, r)) * .9); f.paint(DARK, line(f.t + .040, .004, .001) * line(f.s, .022, .001)); f.light(AMBER * .8, line(f.t + .040, .0022, .001) * line(saw(f.s, .012), .003, .001) * (np.abs(f.s) < .019))

def burner(f):
    if f.n[2] < -.5: grille(f, .013, .006)
    else: f.fill(GUN)


# --- layout, shadow and the files ---------------------------------------------------------------------------
def read(name):
    raw = open(os.path.join(OLD, name + ".model"), "rb").read(); parts, o = [], 4
    while o + 8 <= len(raw):
        k, n = struct.unpack_from("<II", raw, o); parts.append((k, raw[o + 8:o + 8 + n])); o += 8 + n
    return raw[:4], parts

def shadow(P, n, tri, reach, rng, rays=40):
    """How much of the open air each point sees (0 to 1)."""
    a = np.where(abs(n[:, 1:2]) < .9, [[0., 1, 0]], [[1., 0, 0]]); u = np.cross(a, n); u /= np.linalg.norm(u, axis=1, keepdims=True); w = np.cross(n, u)
    k = np.arange(rays) + .5; r, th = np.sqrt(k / rays), k * 2.39996; d0 = np.c_[r * np.cos(th), r * np.sin(th), np.sqrt(1 - k / rays)]
    v0, e1, e2 = tri[:, 0], tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]; out = np.zeros(len(P)); O = P + n * .0015
    for k in range(rays):
        d = d0[k, 0] * u + d0[k, 1] * w + d0[k, 2] * n
        for s in range(0, len(P), 4096):
            o, dd = O[s:s + 4096, None], d[s:s + 4096, None]
            q = np.cross(dd, e2[None]); det = (e1 * q).sum(-1); det = np.where(np.abs(det) < 1e-12, 1e-12, det); tv = o - v0
            b = (tv * q).sum(-1) / det; qv = np.cross(tv, e1[None]); c = (dd * qv).sum(-1) / det; t = (e2 * qv).sum(-1) / det
            hit = (b >= 0) & (c >= 0) & (b + c <= 1) & (t > 1e-5); t = np.where(hit, t, 9).min(1); out[s:s + 4096] += np.clip(t / reach, 0, 1)
    return out / rays

def shelves(sizes, S, gap):
    """Rows of rectangles, tallest first; None when they do not fit."""
    at, x, y, row = {}, gap, gap, 0
    for k in sorted(sizes, key=lambda k: (-sizes[k][1], -sizes[k][0])):
        w, h = sizes[k]
        if x + w + gap > S: x, y, row = gap, y + row + gap, 0
        if y + h + gap > S or w + 2 * gap > S: return None
        at[k] = (x, y); x += w + gap; row = max(row, h)
    return at

def model(name, PARTS, S, reach, gap):
    magic, parts = read(name); R = dict(parts); V = np.frombuffer(R[1], np.uint8, offset=4).reshape(-1, 92).copy()
    F = V[:, :56].copy().view("<f4").reshape(-1, 14); idx = np.frombuffer(R[2], "<u4", offset=4).reshape(-1, 3)
    faces = []
    for t in idx:
        if faces and t[0] == faces[-1][0]: faces[-1].append(int(t[2]))
        else: faces.append([int(i) for i in t])
    if len(faces) != sum(n for _, n in PARTS): raise SystemExit(name + ": not the model this was written for")
    # which part each face belongs to, and which place in the picture it uses
    jobs, home, seen, k = {}, [], {}, 0
    for part, n in PARTS:
        c = seen[part] = seen.get(part, -1) + 1; pts = np.concatenate([F[faces[k + j], :3] for j in range(n)]); mid = (pts.min(0) + pts.max(0)) / 2
        copy = c % 2 if part == "blade" else 0 if part in SHARED else c
        for j in range(n):
            key = (part, copy, j); home.append(key); v = F[faces[k + j], :3]; nrm = F[faces[k + j][0], 3:6]
            up = c3(0, 0, 1) if abs(nrm[1]) > .9 else c3(0, 1, 0); right = np.cross(up, nrm); right /= np.linalg.norm(right); up = np.cross(nrm, right)
            q = np.c_[v @ right, v @ up]; m = (q.min(0) + q.max(0)) / 2; q -= m
            if key not in jobs: jobs[key] = dict(q=q, size=np.ptp(q, 0), o=v[0] - q[0, 0] * right - q[0, 1] * up, right=right, up=up, n=nrm, mid=mid, copy=copy)
            faces[k + j] = (faces[k + j], q, right, up, key)
        k += n
    tri = F[idx, :3].astype(np.float64)
    for j in jobs.values():                                   # buried faces and undersides need less room
        g = np.stack(np.meshgrid([.04, .3, .5, .7, .96], [.04, .3, .5, .7, .96]), -1).reshape(-1, 2) - .5
        P = j["o"] + (g[:, :1] * j["size"][0]) * j["right"] + (g[:, 1:] * j["size"][1]) * j["up"]
        seen = shadow(P, np.repeat(j["n"][None].astype(float), len(P), 0), tri, reach, None, 24).max()
        j["fine"] = .10 if seen < .06 else .6 if j["n"][1] < -.9 and j["size"].max() > 1 else 1.
    for key, j in jobs.items(): j["fine"] = BURIED.get((key[0], key[2]), j["fine"])
    lo, hi = 50., 8000.                                       # the most texels a metre that still fit
    for _ in range(40):
        d = (lo + hi) / 2; at = shelves({k: tuple(np.ceil(j["size"] * d * j["fine"] + 1).astype(int)) for k, j in jobs.items()}, S, gap)
        lo, hi = (d, hi) if at else (lo, d)
    d = lo; at = shelves({k: tuple(np.ceil(j["size"] * d * j["fine"] + 1).astype(int)) for k, j in jobs.items()}, S, gap)
    print("%s: %d faces, %d places, %.2f mm a texel" % (name, len(faces), len(jobs), 1000 / d))

    col = np.zeros((S, S, 3), np.float32); nm = np.zeros((S, S, 3), np.float32); nm[..., 2] = 1; spec = np.zeros((S, S, 4), np.float32); lit = np.zeros((S, S, 3), np.float32)
    most = d
    for no, (key, j) in enumerate(jobs.items()):
        d = most * j["fine"]; fine = np.clip(d / 450, .3, 1.0); rng = np.random.default_rng(345 + no); (x0, y0), pad_ = at[key], gap // 2
        w, h = np.ceil(j["size"] * d + 1).astype(int)
        px, py = np.meshgrid(np.arange(-pad_, w + pad_), np.arange(-pad_, h + pad_))
        s, t = (px + .5) / d - w / d / 2, h / d / 2 - (py + .5) / d
        q = j["q"]; edge = np.full(s.shape, 9.); area = 0
        for a, b in zip(q, np.roll(q, -1, 0)):
            e = b - a; l = np.hypot(*e); area += a[0] * b[1] - a[1] * b[0]
            if l > 1e-6: edge = np.minimum(edge, ((s - a[0]) * -e[1] + (t - a[1]) * e[0]) / l)
        if area < 0: raise SystemExit("face turned round")
        P = j["o"] + s[..., None] * j["right"] + t[..., None] * j["up"]
        f = Face(s.astype(np.float32), t.astype(np.float32), edge.astype(np.float32), P, j["n"], rng, j["copy"], key[2], j["size"] / 2, j["mid"])
        globals()[key[0]](f)
        # contact shadow, on a coarse grid
        gs, gt = (max(3, int(v / 22) + 2) for v in s.shape); r, c = np.linspace(0, s.shape[0] - 1, gs).astype(int), np.linspace(0, s.shape[1] - 1, gt).astype(int)
        inner = np.clip(P[np.ix_(r, c)], None, None); m = inner.reshape(-1, 3)
        ao = shadow(m, np.repeat(j["n"][None].astype(float), len(m), 0), tri, reach, rng).reshape(gs, gt).astype(np.float32)
        ao = cv2.resize(ao, s.shape[::-1], interpolation=cv2.INTER_LINEAR); ao = np.clip(cv2.GaussianBlur(ao, (0, 0), 5), 0, 1)
        # use: rounded edges, chips, scratches, dirt
        bev = .006 if name == "drone_carrier" else .003; ed = np.clip(edge, 0, None); keep = f.keep
        f.h -= bev * .55 * (1 - np.clip(ed / bev, 0, 1)) ** 2
        n1, n2, n3 = noise(s.shape, 2.2 * fine, rng), noise(s.shape, 9 * fine, rng), noise(s.shape, 45 * fine, rng)
        ridge = np.clip((f.h - cv2.GaussianBlur(f.h, (0, 0), 3)) * 700, 0, 1)
        chip = st(1.55, 1.95, n1 * .50 + n2 * .50 + 1.55 * np.exp(-ed / (bev * .8)) + .45 * ridge - .15) * (1 - keep) * (1 - f.g)
        cut = np.zeros(s.shape, np.uint8)
        for _ in range(int(s.size / 9000) + 1):
            a = rng.random(2) * s.shape[::-1]; b = a + rng.normal(0, 1, 2) * 26 * fine * [1, .5]; cv2.line(cut, tuple(int(v * 8) for v in a), tuple(int(v * 8) for v in b), int(rng.uniform(40, 170)), 1, cv2.LINE_AA, 3)
        cut = cut.astype(np.float32) / 255 * (1 - keep) * (1 - f.g)
        c = f.col * (1 + (.05 * n3 + .035 * n2) * (1 - keep))[..., None]
        c = c * (1 - .85 * chip[..., None]) + (STEEL * (.80 + .10 * n1[..., None])) * .85 * chip[..., None]
        c = c * (1 - .30 * cut[..., None]) + STEEL * .30 * cut[..., None]
        run = noise((1, s.shape[1]), 6 * fine, rng)[0][None] if abs(j["n"][1]) < .9 else 0          # streaks down the sides
        dirt = np.clip(.12 + .75 * (1 - ao) + .13 * n3 + .09 * n2 + .10 * run + .5 * cv2.GaussianBlur(f.g, (0, 0), 6 * fine), 0, .85) * (1 - keep)
        c = c * (1 - .55 * dirt[..., None]) + c3(.085, .075, .060) * .55 * dirt[..., None]
        c *= (.42 + .58 * ao)[..., None] * (1 - .70 * cv2.GaussianBlur(f.g, (0, 0), .7))[..., None]
        c += (rng.random(s.shape, np.float32) - .5)[..., None] * .022
        gl = np.clip(f.gloss + .25 * chip + .10 * cut - .22 * dirt - .15 * f.g + .035 * n2 * (1 - keep), .04, .95)
        sp = np.clip((.13 + .35 * f.metal + .32 * chip + .10 * cut + .25 * (f.gloss > .8)) * (.45 + .55 * ao) * (1 - .6 * f.g), .02, .8)
        height = (cv2.GaussianBlur(f.h, (0, 0), .7) + (.00022 * n1 + .00025 * n2) / fine * (1 - keep) - .0007 * chip / fine).astype(np.float32)
        gx, gy = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3) / 8 * d, cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3) / 8 * d
        z = np.dstack([-gx, -gy, np.ones_like(gx)]); z /= np.linalg.norm(z, axis=-1, keepdims=True)
        box = np.s_[y0 - pad_:y0 + h + pad_, x0 - pad_:x0 + w + pad_]
        col[box], nm[box], lit[box] = c, z, f.lit; spec[box] = np.dstack([sp, sp, sp, gl])

    for corner, q, right, up, key in faces:                    # the vertices' new places
        d = most * jobs[key]["fine"]; w, h = np.ceil(jobs[key]["size"] * d + 1).astype(int); x0, y0 = at[key]
        F[corner, 12] = (x0 + w / 2 + q[:, 0] * d) / S; F[corner, 13] = (y0 + h / 2 - q[:, 1] * d) / S
        F[corner, 6:9] = right; F[corner, 9:12] = -up           # along u, and along v (which runs down)
    V[:, :56] = F.astype("<f4").view(np.uint8).reshape(-1, 56); R[1] = R[1][:4] + V.tobytes()
    last = R[3][4:]; bones = struct.unpack_from("<I", last, 12)[0]
    R[3] = struct.pack("<I", 1) + struct.pack("<4I", 0, 0, len(idx), bones) + last[16:16 + 4 * bones]      # one material
    mat = "materials/siege/" + name; R[4] = struct.pack("<II", 1, len(mat) + 9) + mat.encode() + b".material"
    with open(os.path.join(OUT, "models/siege", name + ".model"), "wb") as o:
        o.write(magic + b"".join(struct.pack("<II", k, len(R[k])) + R[k] for k, _ in parts))
    def save(end, a):
        im = Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8), "RGBA" if a.shape[2] == 4 else "RGB"); D.write(im, os.path.join(OUT, mat + end), alpha=a.shape[2] == 4)
    save(".dds", col); save("_normal.dds", nm * .5 + .5); save("_spec.dds", spec); save("_emissive.dds", lit)
    with open(os.path.join(OUT, mat + ".material"), "w", newline="\n") as o:
        o.write('shader = "shaders/Model_emissive.surface_shader"\nalbedoMap = "%s.dds"\nnormalMap = "%s_normal.dds"\nspecularMap = "%s_spec.dds"\nemissiveMap = "%s_emissive.dds"\nsurface = "metal"\n' % ((mat,) * 4))

if __name__ == "__main__":
    model("drone_carrier", CARRIER, 2048, .45, 8)
    model("siege_drone", DRONE, 1024, .12, 6)
