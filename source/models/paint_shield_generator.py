"""Shield Generator: paints its textures and gives the core a material of its own.

Shape, texture layout and animations stay SiegeX++'s (make_shield_generator.py there). The old colour
picture supplies wear, grime and shadow; panels, stripes, relief and glow are painted over it from where
each texel lies on the model. Writes output/materials/siege/shield_generator* and re-sorts the model's
triangles so that the core is drawn with shield_generator_core.material.

usage: python paint_shield_generator.py <folder with the old .model and .dds>      (needs numpy, pillow, opencv)
"""
import os, struct, sys
import cv2
import numpy as np
from PIL import Image
import dds_blocks as D

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "output"))
OLD, S = sys.argv[1], 2048
MAT = "materials/siege/shield_generator"

# --- the model ---------------------------------------------------------------------------------------
raw = open(os.path.join(OLD, "shield_generator.model"), "rb").read()
parts, o = [], 4
while o + 8 <= len(raw):
    k, n = struct.unpack_from("<II", raw, o); parts.append((k, raw[o + 8:o + 8 + n])); o += 8 + n
R = dict(parts)
V = np.frombuffer(R[1], np.uint8, offset=4).reshape(-1, 92)
F = V[:, :56].copy().view("<f4").reshape(-1, 14)
idx = np.frombuffer(R[2], "<u4", offset=4).reshape(-1, 3)
_, inv = np.unique(np.c_[np.round(F[:, :3], 4), V[:, 64:68].copy().view("<u4")], axis=0, return_inverse=True)
inv = inv.ravel(); par = list(range(inv.max() + 1))
def root(a):
    while par[a] != a: par[a] = par[par[a]]; a = par[a]
    return a
for a, b, c in inv[idx]:
    par[root(b)] = root(a); par[root(c)] = root(a)
_, comp = np.unique([root(i) for i in inv], return_inverse=True)
tcomp = comp[idx[:, 0]]; NC = comp.max() + 1

# --- where each texel lies ---------------------------------------------------------------------------
P = np.zeros((S, S, 3), np.float32); N = np.zeros((S, S, 3), np.float32); C = np.full((S, S), -1, np.int32)
for t, tri in enumerate(idx):
    uv = F[tri, 12:14] * S - 0.5
    lo = np.maximum(np.floor(uv.min(0)).astype(int) - 2, 0); hi = np.minimum(np.ceil(uv.max(0)).astype(int) + 3, S)
    e = uv[1:] - uv[0]; det = e[0, 0] * e[1, 1] - e[0, 1] * e[1, 0]
    if abs(det) < 1e-9: continue
    x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
    dx, dy = x - uv[0, 0], y - uv[0, 1]
    b = (dx * e[1, 1] - dy * e[1, 0]) / det; c = (dy * e[0, 0] - dx * e[0, 1]) / det
    m = (b >= -0.002) & (c >= -0.002) & (b + c <= 1.002)
    w = np.stack([1 - b - c, b, c], -1)[m]
    P[y[m], x[m]] = w @ F[tri, :3]; N[y[m], x[m]] = w @ F[tri, 3:6]; C[y[m], x[m]] = tcomp[t]
N /= np.linalg.norm(N, axis=-1, keepdims=True) + 1e-9
inside = C >= 0

up = lambda n: cv2.resize(np.asarray(Image.open(os.path.join(OLD, n)).convert("RGBA"), np.float32) / 255, (S, S), interpolation=cv2.INTER_CUBIC).clip(0, 1)
old, oldspec, oldglow = up("shield_generator.dds")[..., :3], up("shield_generator_spec.dds"), up("shield_generator_emissive.dds")[..., :3]

rng = np.random.default_rng(345)
def cloud(blur):
    a = cv2.GaussianBlur(rng.random((S, S), np.float32), (0, 0), blur); a -= a.min(); return a / a.max()
def st(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def line(x, half, soft): return 1 - st(half, half + soft, np.abs(x))
def saw(x, step): return (x / step + 0.5) % 1 * step - step / 2          # distance to the nearest multiple
def hexes(x, y, size):
    """Distance to the nearest cell wall (0 at it), and a number per cell."""
    q = np.stack([x, y], -1) / size; r = np.array([1, 3 ** 0.5])
    a = (q + r / 2) % r - r / 2; b = q % r - r / 2
    near = (a ** 2).sum(-1) < (b ** 2).sum(-1); g = np.where(near[..., None], a, b); h = np.abs(g)
    ids = q - g
    return (0.5 - np.maximum(h[..., 0], h @ (r / 2))) * size, (np.sin(ids[..., 0] * 12.9898 + ids[..., 1] * 78.233) * 43758.5453) % 1

H = np.zeros((S, S), np.float32)            # height, in metres
seam = np.zeros((S, S), np.float32)         # dirt in grooves
tint = np.ones((S, S, 3), np.float32); paint = np.zeros((S, S, 4), np.float32)
lit = np.zeros((S, S, 3), np.float32); phase = np.zeros((S, S), np.float32); shiny = np.zeros((S, S), np.float32)
YELLOW, BLACK, WHITE = np.array([0.62, 0.45, 0.10]), np.array([0.07, 0.07, 0.07]), np.array([0.62, 0.64, 0.60])
DEEP, MID, HOT = np.array([0.02, 0.09, 0.20]), np.array([0.13, 0.42, 0.66]), np.array([0.55, 0.88, 1.0])

core = None
for k in range(NC):
    s = C == k
    if not s.any(): continue
    v = F[comp == k, :3]; lo, hi = v.min(0), v.max(0); size = hi - lo; mid = (lo + hi) / 2
    p, n = P[s], N[s]; at = np.hypot(mid[0], mid[2])
    glow = np.median(oldglow[s][:, 2]) > 0.3
    colour = np.median(old[s], 0); yellow = not glow and colour[0] > colour[2] * 1.5
    yellow |= at < 0.05 and abs(lo[1] - 0.10) < 0.01 and abs(hi[1] - 0.13) < 0.01      # mostly hidden: its colour is lost
    x, y, z = p.T; r = np.hypot(x, z); th = np.arctan2(z, x)
    h = np.zeros(len(p)); g = np.zeros(len(p)); e = np.zeros((len(p), 3)); ph = np.zeros(len(p)); sh = np.zeros(len(p))
    pa = np.zeros((len(p), 4))
    def stripes(q, wide=0.055):
        a = st(-0.0012, 0.0012, np.abs(saw(q, wide)) - wide / 4); pa[:, :3] = YELLOW * a[:, None] + BLACK * (1 - a[:, None]); pa[:, 3] = 1
    if glow and at < 0.02 and lo[1] > 1:                        # the core
        core = k; continue
    if at < 0.05:                                               # round parts, about the middle
        if glow and size[1] < 0.012:                            # the emitter in the bowl
            d, cell = hexes(x, z, 0.052); wall = 1 - st(0.0015, 0.005, d); rim = st(0.262, 0.272, r) * (1 - st(0.288, 0.296, r))
            level = np.exp(-(r / 0.17) ** 2)
            e = DEEP * (0.5 + 0.7 * cell[:, None]) + (MID * 0.75) * (wall * (0.35 + 0.65 * level))[:, None] + HOT * (0.5 * level ** 3)[:, None]
            e = np.where((r > 0.250)[:, None], DEEP * 0.35, e) + MID * rim[:, None]; h = -0.003 * wall; ph = r / 0.3; sh += 0.5
        elif glow:                                              # the band round the drum: 24 lamps
            a = saw(th, np.pi / 12) * 0.385; body = line(a, 0.036, 0.004) * line(y - 0.22, 0.012, 0.003)
            e = DEEP * 0.25 + (MID * (0.75 + 0.5 * line(y - 0.22, 0.003, 0.006))[:, None]) * body[:, None]; h = 0.004 * body; ph = (th / (2 * np.pi)) % 1; sh += 0.4
        elif yellow: stripes(th * 0.47 + y * 1.0, 0.0820)       # hazard ring on the plinth: 36 round
        elif lo[1] < 0.02:                                      # plinth: tread plate on top, framed sides
            top = n[:, 1] > 0.7
            u, w = (x + z) * 0.7071, (x - z) * 0.7071
            row = np.floor(u / 0.022); bar = line(saw(w + 0.011 * (row % 2), 0.022), 0.008, 0.002) * line(saw(u + 0.011, 0.022), 0.0022, 0.0016)
            h += np.where(top, 0.0022 * bar, 0); sh += np.where(top, 0.25 * bar, 0)
            a = saw(th - np.pi / 6, np.pi / 3) * r; g += np.where(top, 0, line(np.abs(a) - 0.02, 0.0015, 0.002) + line(y - 0.022, 0.0015, 0.002)); 
            side = ~top & (np.abs(y - 0.055) < 0.022); slot = line(saw(a, 0.03), 0.007, 0.003) * line(y - 0.055, 0.012, 0.003) * (np.abs(a) > 0.08) * (np.abs(a) < 0.22); h -= side * 0.006 * slot; g += side * slot
        elif hi[1] < 0.36:                                      # drum: twelve plates, every other one louvred
            i = np.floor(th / (np.pi / 6)); a = (th - (i + 0.5) * np.pi / 6) * r; edge = np.pi / 12 * r - np.abs(a)
            g += line(edge, 0.0018, 0.002) * (np.abs(n[:, 1]) < 0.8) + line(y - 0.185, 0.0015, 0.0015) + line(y - 0.255, 0.0015, 0.0015)
            louvre = (i % 2 == 0) * line(a, 0.055, 0.004) * line(y - 0.293, 0.026, 0.002) * line(saw(y, 0.013), 0.0032, 0.002); h -= 0.007 * louvre; g += louvre
            for sx in (-1, 1): h += 0.0025 * (i % 2 != 0) * (1 - st(0.006, 0.0085, np.hypot(a - sx * 0.07, y - 0.325))); h += 0.0025 * (i % 2 != 0) * (1 - st(0.006, 0.0085, np.hypot(a - sx * 0.07, y - 0.27)))
            tag = (i == 1) | (i == 5) | (i == 9); d = np.abs(a) * 0.9 + np.abs(y - 0.297) - 0.001
            pa[:, :3] = WHITE; pa[:, 3] = 0.75 * tag * (line(d - 0.022, 0.0022, 0.001) + (d < 0.011))
        elif lo[1] > 0.55:                                      # post under the core: coil windings
            w = saw(y, 0.016); h += 0.004 * line(w, 0.004, 0.004); g += line(np.abs(w) - 0.008, 0.001, 0.002); pa[:, :3] = [0.50, 0.30, 0.12]; pa[:, 3] = 0.75 * line(w, 0.005, 0.002); sh += 0.2
        elif hi[1] < 0.46: a = saw(th, np.pi / 18) * r; h -= 0.006 * line(a, 0.006, 0.005) * (np.abs(n[:, 1]) < 0.75); g += 0.6 * line(a, 0.005, 0.005)   # collar: flutes
        else:                                                   # bowl: sixteen petals, a bright lip
            a = saw(th, np.pi / 8) * r; g += line(a, 0.0018, 0.002); g += line(y - 0.535, 0.0015, 0.0015)
            slot = line(np.abs(a) - 0.032, 0.004, 0.002) * line(y - 0.495, 0.018, 0.003); h -= 0.005 * slot; g += slot
            lip = st(0.553, 0.558, y); pa[:, :3] = [0.36, 0.37, 0.36]; pa[:, 3] = 0.7 * lip; sh += 0.3 * lip
    else:                                                       # parts round the rim, in their own directions
        yaw = np.arctan2(mid[2], mid[0]); cy, sy = np.cos(yaw), np.sin(yaw)
        side = -sy * x + cy * z; out = cy * x + sy * z; ns = -sy * n[:, 0] + cy * n[:, 2]; no = cy * n[:, 0] + sy * n[:, 2]
        vo = cy * v[:, 0] + sy * v[:, 2]; vs = -sy * v[:, 0] + cy * v[:, 2]; bar = size[1] > 0.25
        hw = np.abs(vs).max()
        if bar:                                                 # along a leaning bar
            q = np.c_[vo, v[:, 1]]; q0 = q.mean(0); _, _, ax = np.linalg.svd(q - q0, full_matrices=False); L = ax[0] * np.sign(ax[0][1]); W = np.array([L[1], -L[0]])
            l = (out - q0[0]) * L[0] + (y - q0[1]) * L[1]; d = (out - q0[0]) * W[0] + (y - q0[1]) * W[1]
            vl = (q - q0) @ L; vd = (q - q0) @ W; hl, hd = np.abs(vl).max(), np.abs(vd).max()
            nd = no * W[0] + n[:, 1] * W[1]; face = np.abs(nd) > 0.75; flank = np.abs(ns) > 0.75
        if glow and size.max() > 0.12:                          # the tips: rings running to the core
            q = (p - np.array([0, 1.22, 0])); far = np.linalg.norm(q, axis=1); t = (far - far.min()) / np.ptp(far)
            ring = line(saw(t, 0.2), 0.045, 0.03); e = MID * (0.35 + 0.55 * (1 - t))[:, None] + HOT * (0.45 * st(0.35, 0.0, t))[:, None]; e *= (1 - 0.75 * ring)[:, None]; h -= 0.003 * ring; ph = 1.0 + 0.4 * (1 - t); sh += 0.4
        elif glow:                                              # little status lamps
            d = np.hypot(out - at, side); e = MID * 0.5 + HOT * (0.6 * (1 - st(0.0, 0.02, d)))[:, None]; ph[:] = 0.5
        elif bar and yellow: stripes(l + side * np.where(face, 1, 0) + d * flank, 0.056)
        elif bar and hw > 0.075:                                # armour plates: a frame, screws, a mark
            inset = np.minimum(hl - np.abs(l), hw - np.abs(side)) - 0.016
            g += face * line(inset, 0.0016, 0.002); h += face * 0.0022 * st(0.002, 0.005, inset)
            for a in (-1, 1):
                for b in (-1, 1): h += face * 0.0025 * (1 - st(0.0045, 0.0065, np.hypot(l - a * (hl - 0.03), side - b * (hw - 0.03))))
            top = mid[1] > 0.8
            if top:
                d6, _ = hexes(side, l, 0.030); m = face * (inset > 0.012); h -= 0.0016 * m * (1 - st(0.001, 0.003, d6)); g += 0.6 * m * (1 - st(0.001, 0.003, d6))
            else:
                t = l + 0.02; hx = np.maximum(np.abs(side) * 0.866 + np.abs(t) * 0.5, np.abs(t)); mark = line(hx - 0.034, 0.003, 0.001) + (hx < 0.017)
                pa[:, :3] = WHITE; pa[:, 3] = face * 0.8 * np.clip(mark, 0, 1)
                w = face * line(l - (hl - 0.075), 0.022, 0.002) * line(side, 0.042, 0.003) * line(saw(l, 0.011), 0.0028, 0.0018); h -= 0.006 * w; g += w
            g += flank * line(saw(l, 0.09), 0.0014, 0.0016)
        elif bar and hw < 0.03:                                 # rib down the inside: cooling fins
            w = saw(l, 0.018); h -= 0.005 * st(0.003, 0.006, np.abs(w)); g += st(0.005, 0.008, np.abs(w)); sh += 0.15 * line(w, 0.003, 0.002)
        elif bar:                                               # the pylon itself: joints, and a lit conduit up each side
            g += line(saw(l, 0.115), 0.0016, 0.002) * (face | flank)
            run = flank * line(d, 0.0085, 0.002) * (y > 0.33); h -= 0.005 * run; g += 0.8 * run
            wire = flank * line(d, 0.0034, 0.0016) * (y > 0.34) * line(saw(l, 0.0575), 0.024, 0.002)
            e = MID[None] * (0.95 * wire)[:, None] + HOT * (0.25 * flank * line(d, 0.001, 0.0016) * (wire > 0.5))[:, None]; ph = np.clip((y - 0.33) / 1.2, 0, 1)
        elif size.max() > 0.11 and not yellow:                  # feet, power boxes, hinge blocks
            hy = size[1] / 2; ho = np.ptp(vo) / 2; ty, to = y - mid[1], out - (vo.min() + vo.max()) / 2
            topf, outf, sidef = n[:, 1] > 0.8, no > 0.8, np.abs(ns) > 0.8
            inset = np.where(topf, np.minimum(ho - np.abs(to), hw - np.abs(side)), np.where(outf, np.minimum(hy - np.abs(ty), hw - np.abs(side)), np.minimum(hy - np.abs(ty), ho - np.abs(to))))
            flat = topf | outf | sidef; g += flat * line(inset - 0.013, 0.0014, 0.0016)
            if hi[1] < 0.1:
                h += topf * 0.002 * line(saw(to, 0.022), 0.005, 0.002) * (inset > 0.018)
            elif abs(size[1] - 0.16) < 0.02:
                w = sidef * line(saw(to, 0.017), 0.0045, 0.002) * line(ty, 0.045, 0.004) * (np.abs(to) < ho - 0.028); h -= 0.007 * w; g += w
                h += topf * 0.0025 * (1 - st(0.032, 0.036, np.hypot(to, side))) ; g += topf * line(np.hypot(to, side) - 0.037, 0.0014, 0.0016)
        elif yellow: stripes(side + y, 0.04)
    H[s] = h - 0.0035 * np.clip(g, 0, 1); seam[s] = np.clip(g, 0, 1); lit[s] = e; phase[s] = ph; shiny[s] = sh; paint[s] = pa

# --- colour ------------------------------------------------------------------------------------------
grain = cv2.GaussianBlur(rng.random((S, S), np.float32), (0, 0), 0.8) - 0.5; blot = cloud(30)
lum = old.mean(-1, keepdims=True); smooth = cv2.GaussianBlur(old, (0, 0), 14).mean(-1, keepdims=True)
wear = np.clip((lum - smooth * 1.25 - 0.02) * 9, 0, 1)                          # chips and scratches of the old paint
col = old * (0.90 + 0.35 * blot[..., None]) * 1.45
q = paint[..., 3:] * (1 - 0.9 * wear) * np.clip(0.35 + 1.3 * cloud(5)[..., None] + 0.25, 0, 1)
shade = np.clip(smooth / 0.20, 0.55, 1.15)
col = col * (1 - q) + paint[..., :3] * shade * q
steel = np.array([0.46, 0.47, 0.46])
edge = np.clip((H - cv2.GaussianBlur(H, (0, 0), 3)) * 900, 0, 1)[..., None]     # raised edges rub bare
col = col * (1 - 0.35 * edge) + steel * 0.35 * edge
groove = cv2.GaussianBlur(seam, (0, 0), 1.0)[..., None]; run = cv2.GaussianBlur(seam, (0, 0), 9)[..., None]
col *= (1 - 0.72 * groove) * (1 - 0.30 * run); col += grain[..., None] * 0.045
glowing = np.clip(lit.max(-1, keepdims=True) * 4, 0, 1); isglow = np.clip(oldglow.max(-1, keepdims=True) * 4, 0, 1)
col = np.where(isglow > 0.5, np.array([0.03, 0.06, 0.09]), col * (1 - 0.7 * glowing))
gloss = oldspec[..., 3] + 0.22 * edge[..., 0] - 0.25 * groove[..., 0] + shiny * 0.4 + 0.10 * (blot - 0.5) + grain * 0.12
gloss = np.clip(np.where(isglow[..., 0] > 0.5, 0.75, gloss), 0.05, 0.92)
spec = np.clip(oldspec[..., :3] * 0.8 + 0.25 * edge - 0.12 * groove + 0.10 * shiny[..., None], 0.02, 0.8)

# --- relief ------------------------------------------------------------------------------------------
def grow(a, mask, steps=12):
    """Carries the edge texels out into the gaps, for the smaller mip levels."""
    a, mask = a.astype(np.float32).copy(), mask.copy()
    if a.ndim == 2: a = a[..., None]
    for _ in range(steps):
        w = cv2.blur(mask.astype(np.float32), (3, 3)); b = cv2.blur(a * mask[..., None], (3, 3)).reshape(a.shape)
        new = ~mask & (w > 1e-4); a[new] = b[new] / w[new][:, None]; mask |= new
    return a if a.shape[2] > 1 else a[..., 0]
# metres per texel, from the triangles
e1 = np.linalg.norm(F[idx[:, 1], :3] - F[idx[:, 0], :3], axis=1).sum(); e2 = np.linalg.norm(F[idx[:, 1], 12:14] - F[idx[:, 0], 12:14], axis=1).sum() * S
per = e1 / e2; print("%.2f mm a texel" % (per * 1000))
Hg = grow(H + (cloud(2) - 0.5) * 0.0005 + (blot - 0.5) * 0.002, inside)
gx = cv2.Sobel(Hg, cv2.CV_32F, 1, 0, ksize=3) / 8 / per; gy = cv2.Sobel(Hg, cv2.CV_32F, 0, 1, ksize=3) / 8 / per
flip = np.sign((np.cross(F[idx[:, 1], :3] - F[idx[:, 0], :3], F[idx[:, 2], :3] - F[idx[:, 0], :3]) * F[idx[:, 0], 3:6]).sum(1))
# which way the tangents run against the picture's axes
a, b = F[idx[:, 1]] - F[idx[:, 0]], F[idx[:, 2]] - F[idx[:, 0]]; det = a[:, 12] * b[:, 13] - a[:, 13] * b[:, 12]
du = (a[:, :3] * b[:, 13:14] - b[:, :3] * a[:, 13:14]) / det[:, None]; dv = (b[:, :3] * a[:, 12:13] - a[:, :3] * b[:, 12:13]) / det[:, None]
sx = np.sign((du * F[idx[:, 0], 6:9]).sum(1)); sy = np.sign((dv * F[idx[:, 0], 9:12]).sum(1))
print("tangent along u: %.2f, bitangent along v: %.2f" % (sx.mean(), sy.mean()))
nm = np.dstack([-gx * np.sign(sx.mean()), -gy * np.sign(sy.mean()), np.ones_like(gx)]); nm /= np.linalg.norm(nm, axis=-1, keepdims=True)

def save(name, a, alpha):
    a = grow(a, inside); im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA" if a.shape[2] == 4 else "RGB")
    D.write(im, os.path.join(OUT, MAT + name), **({"alpha": True} if alpha else {})); return im
save(".dds", col, False); save("_normal.dds", nm * 0.5 + 0.5, False); save("_spec.dds", np.dstack([spec, gloss]), True)
save("_emissive.dds", np.dstack([lit, phase / 2]), True)

# --- the core's energy: three seamless noises ----------------------------------------------------------
M = 256
def tile(seed, octaves, ridged):
    r2 = np.random.default_rng(seed); a = np.zeros((M, M)); amp = 1
    for k in range(octaves):
        c = 4 << k; g = r2.random((c, c)); i = np.arange(M) * c / M; f = i - np.floor(i); f = f * f * (3 - 2 * f); i = i.astype(int)
        g = (g[i] * (1 - f)[:, None] + g[(i + 1) % c] * f[:, None]); g = g[:, i] * (1 - f) + g[:, (i + 1) % c] * f
        a += amp * ((1 - np.abs(2 * g - 1)) ** 2 if ridged else g); amp *= 0.5
    a -= a.min(); return a / a.max()
noise = np.dstack([tile(1, 5, False), tile(2, 5, False), tile(3, 4, True)])
D.write(Image.fromarray((noise * 255).astype(np.uint8), "RGB"), os.path.join(OUT, MAT + "_core.dds"))

# --- materials and model ---------------------------------------------------------------------------------
def text(name, s):
    with open(os.path.join(OUT, MAT + name), "w", newline="\n") as f: f.write(s)
text(".material", 'shader = "%s.surface_shader"\nalbedoMap = "%s.dds"\nnormalMap = "%s_normal.dds"\nspecularMap = "%s_spec.dds"\nemissiveMap = "%s_emissive.dds"\nsurface = "metal"\n' % ((MAT,) * 5))
text("_core.material", 'shader = "%s_core.surface_shader"\nnoiseMap = "%s_core.dds"\nsurface = "metal"\n' % (MAT, MAT))
isc = tcomp == core; order = np.r_[np.flatnonzero(~isc), np.flatnonzero(isc)]; nb, nc = int((~isc).sum()), int(isc.sum())
pal = R[3][20:]; assert struct.unpack_from("<5I", R[3]) == (1, 0, 0, len(idx), 5)
R[2] = R[2][:4] + idx[order].astype("<u4").tobytes()
R[3] = struct.pack("<I", 2) + struct.pack("<4I", 0, 0, nb, 5) + pal + struct.pack("<4I", 1, nb, nc, 5) + pal
names = [MAT + ".material", MAT + "_core.material"]
R[4] = struct.pack("<I", 2) + b"".join(struct.pack("<I", len(x)) + x.encode() for x in names)
with open(os.path.join(OUT, "models/siege/shield_generator.model"), "wb") as f:
    f.write(raw[:4] + b"".join(struct.pack("<II", k, len(R[k])) + R[k] for k, _ in parts))
print("core: %d of %d triangles" % (nc, len(idx)))
