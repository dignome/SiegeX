"""Themed pre-combat arenas: meshes, matching collision, props, lights, effects.

Usage: python arenas.py <mod folder> <ns2 folder of the game> [mod output folder as Windows sees it]
Writes  source/precombat/arena_build/<name>.dae + .model_compile   (compile these)
        output/materials/siegex/precombat/arenas/*.material and sky textures
        output/lua/siegex/precombat/Arenas.lua
        source/precombat/arena_build/preview.json                  (only with --preview, for offline checks)

Room space: marines hold -X, aliens +X, floor at Y 0. Placement.lua guarantees a
clear box X +-34, Z +-24, Y -3.5..12.5, so everything here stays inside
X +-31.6, Z +-21.6, Y -3.1..11.9. The Server needs these places free:
  spawns (+-25, 0, z) for z 0 +-3 +-6 +-11 +-15, pads (+-29, 0, 0),
  shops (-29, 0, z) for z +-5 +-12, eggs (29, 0, +-5.5).
"""
import json, math, random, struct, sys
from math import sin, cos, pi, ceil, hypot, radians, atan2, degrees, sqrt
from pathlib import Path

MAT = 'materials/siegex/precombat/arenas/'
STOCK = {}      # alias -> (stock material, metres per texture repeat or None for a strip, aspect)
def stock(alias, path, tile=3.25, aspect=1):
    STOCK[alias] = ('materials/' + path, tile, aspect)

R = 'refinery/refinery_'
for a, p, t in [
    ('f_plate', R+'floor_13', 3.25), ('f_steel', R+'floor_01', 3.25), ('f_grate', R+'floor_07', 1.6),
    ('w_stripe', R+'wall_16_b', 3.25), ('w_dark', R+'wall_02', 3.6), ('w_panel', R+'wall_09_c', 3.25),
    ('w_heavy', R+'wall_08', 3.25), ('w_slab', R+'wall_03', 3.25), ('w_rust', R+'wall_17_a', 3.25),
    ('w_slat', R+'wall_06', 3.25), ('c_truss', R+'ceiling_01', 6.5), ('c_panel', R+'ceiling_02', 6.5),
    ('hazard', R+'trim_10_b', 1.0), ('pipes', R+'pipes_01', 3.25),
    ('t_grate', 'tanith/tanith_floor_07', 3.25), ('t_blue', 'tanith/tanith_floor_02b', 3.25),
    ('t_floor', 'tanith/tanith_floor_05', 3.25), ('t_wblue', 'tanith/tanith_wall_16_b_blue', 3.25),
    ('t_wred', 'tanith/tanith_wall_16_b', 3.25), ('t_wall', 'tanith/tanith_wall_16_c', 3.25),
    ('t_rail', 'tanith/tanith_wall_11_b', 3.25), ('tile', R+'floor_08', 3.25), ('tile_moss', R+'floor_09', 3.25),
    ('b_tile', 'biodome/biodome_floor_tile_01', 3.25), ('b_floor', 'biodome/biodome_floor_02', 3.25),
    ('b_deck', 'biodome/biodome_floor_panel_01b', 3.25), ('grass', 'biodome/biodome_grass', 4.0),
    ('soil', 'biodome/biodome_ground', 4.0), ('b_white', 'biodome/biodome_wall_07a', 3.25),
    ('b_frame', 'biodome/biodome_wall_01', 3.25),
    ('rock', R+'rock_common', 4.0), ('rock_net', R+'rock_net', 4.0), ('rock_mid', R+'rock_mid', 4.0),
    ('drip', R+'rocks_stalagtite_02', 5.0), ('gravel', R+'gravel_01', 4.0),
]: stock(a, p, t)
stock('s_orange', R+'trim_06c', None, 8)
stock('s_yellow', R+'trim_24', None, 8)
stock('s_white', 'biodome/biodome_lightstrip_01', None, 8)
CUSTOM = {'lava': 4.0, 'sky': None, 'horizon': None, 'deck': None}
GLOW = {'blue': 4, 'amber': 5, 'green': 6, 'white': 7}     # tiles of the shared deck atlas

HAZE = random.Random(77)
_lat = [HAZE.uniform(-1, 1) for _ in range(4096)]
def noise(x, y, z):
    """Smooth value noise in -1..1. The same point always moves the same way, so seams stay closed."""
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x-ix, y-iy, z-iz
    fx, fy, fz = [f*f*(3-2*f) for f in (fx, fy, fz)]
    t = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                h = ((ix+a)*73856093 ^ (iy+b)*19349663 ^ (iz+c)*83492791) & 4095
                t += _lat[h]*(fx if a else 1-fx)*(fy if b else 1-fy)*(fz if c else 1-fz)
    return t
def fractal(x, y, z, s):
    return .65*noise(x/s, y/s, z/s) + .35*noise(x*2.1/s+9, y*2.1/s, z*2.1/s-5)

def axes(yaw, tilt):
    """Local axes: tilt lifts local +X, then yaw turns about Y as the engine does."""
    cy, sy, ct, st = cos(yaw), sin(yaw), cos(tilt), sin(tilt)
    def turn(v):
        x, y, z = v
        return (x*cy+z*sy, y, -x*sy+z*cy)
    return turn((ct, st, 0)), turn((-st, ct, 0)), turn((0, 0, 1))

class Arena:
    def __init__(self, name, height, blurb):
        self.name, self.key, self.h, self.blurb = name, name.lower(), height, blurb
        self.faces, self.boxes, self.props, self.lights = {}, [], [], []
        self.fx, self.sounds, self.water, self.hazard = [], [], [], None
    # --- drawing
    def poly(self, mat, pts, uvs, normals=None):
        if normals is None:
            a, b, d = pts[0], pts[1], pts[-1]
            u, v = [b[i]-a[i] for i in range(3)], [d[i]-a[i] for i in range(3)]
            n = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
            l = sqrt(sum(k*k for k in n)) or 1
            normals = [tuple(k/l for k in n)]*len(pts)
        f = self.faces.setdefault(mat, [])
        for i in range(1, len(pts)-1):
            f.append([(pts[j], normals[j], uvs[j]) for j in (0, i, i+1)])
    def quad(self, mat, pts, size=None, origin=None):
        """Corners anticlockwise seen from the front, first edge = texture U."""
        if mat in GLOW:
            t = (GLOW[mat]+.5)/8
            return self.poly('deck', pts, [(t, .5)]*4)
        a, b, c, d = pts
        w = sqrt(sum((b[i]-a[i])**2 for i in range(3)))
        h = sqrt(sum((d[i]-a[i])**2 for i in range(3)))
        if mat in ('sky', 'horizon'):
            r = size or (0, 0, 1, 1)
            return self.poly(mat, pts, [(r[0], r[1]), (r[2], r[1]), (r[2], r[3]), (r[0], r[3])])
        if mat in STOCK and STOCK[mat][1] is None:      # a strip: full height, repeats along its length
            k = w/(h*STOCK[mat][2])
            return self.poly(mat, pts, [(0, 0), (k, 0), (k, 1), (0, 1)])
        T = CUSTOM.get(mat) or STOCK[mat][1]
        # Texture coordinates follow room space, so neighbouring pieces line up.
        ux = [(b[i]-a[i])/w for i in range(3)]
        vx = [(d[i]-a[i])/h for i in range(3)]
        def at(p): return (sum(p[i]*ux[i] for i in range(3))/T, sum(p[i]*vx[i] for i in range(3))/T)
        self.poly(mat, pts, [at(p) for p in pts])
    def box(self, x, y, z, w, h, d, mat, top=None, bottom=None, yaw=0, tilt=0, solid=True, draw=True, skip=''):
        """Centre and full size. skip lists hidden faces: x X y Y z Z (lower case = negative side)."""
        if solid:
            self.boxes.append([x, y, z, w, h, d] + ([yaw, tilt] if yaw or tilt else []))
        if not draw: return
        X, Y, Z = axes(yaw, tilt)
        def P(a, b, c):
            return tuple((x, y, z)[i]+X[i]*a*w/2+Y[i]*b*h/2+Z[i]*c*d/2 for i in range(3))
        sides = {
            'X': (mat, [P(1,-1,1), P(1,-1,-1), P(1,1,-1), P(1,1,1)]),
            'x': (mat, [P(-1,-1,-1), P(-1,-1,1), P(-1,1,1), P(-1,1,-1)]),
            'Z': (mat, [P(-1,-1,1), P(1,-1,1), P(1,1,1), P(-1,1,1)]),
            'z': (mat, [P(1,-1,-1), P(-1,-1,-1), P(-1,1,-1), P(1,1,-1)]),
            'Y': (top or mat, [P(-1,1,1), P(1,1,1), P(1,1,-1), P(-1,1,-1)]),
            'y': (bottom or mat, [P(-1,-1,-1), P(1,-1,-1), P(1,-1,1), P(-1,-1,1)]),
        }
        for k, (m, pts) in sides.items():
            if k not in skip: self.quad(m, pts)
    def deco(self, *a, **k):
        self.box(*a, solid=False, **k)
    def solid(self, *a, **k):
        self.box(*a, None, draw=False, **k)
    def ramp(self, x0, y0, x1, y1, z, width, mat, side=None, yaw=0, thick=.3, **k):
        """Walkable top from (x0,y0) up to (x1,y1). With yaw the x values run along the turned axis."""
        run, rise = x1-x0, y1-y0
        length, t = hypot(run, rise), math.atan(rise/run)
        X, Y, Z = axes(0, t)
        cx, cy = (x0+x1)/2-Y[0]*thick/2, (y0+y1)/2-Y[1]*thick/2
        if yaw:
            c, s = cos(yaw), sin(yaw)
            self.box(cx*c+z*s, cy, -cx*s+z*c, length, thick, width, side or mat, top=mat, yaw=yaw, tilt=t, **k)
        else:
            self.box(cx, cy, z, length, thick, width, side or mat, top=mat, tilt=t, **k)
    def cyl(self, mat, x, y0, y1, z, r, n=20, r1=None, cap=None, inward=False):
        r1 = r if r1 is None else r1
        T = (STOCK[mat][1] if mat in STOCK else 0) or 1
        t = (GLOW[mat]+.5)/8 if mat in GLOW else None
        for i in range(n):
            a, b = 2*pi*i/n, 2*pi*(i+1)/n
            pts = [(x+cos(b)*r, y0, z+sin(b)*r), (x+cos(a)*r, y0, z+sin(a)*r),
                   (x+cos(a)*r1, y1, z+sin(a)*r1), (x+cos(b)*r1, y1, z+sin(b)*r1)]
            ns = [(cos(b), 0, sin(b)), (cos(a), 0, sin(a)), (cos(a), 0, sin(a)), (cos(b), 0, sin(b))]
            uv = [(-b*r/T, y0/T), (-a*r/T, y0/T), (-a*r/T, y1/T), (-b*r/T, y1/T)]
            if t: uv = [(t, .5)]*4
            self.poly('deck' if t else mat, pts, uv, ns)
        if cap:
            ct = (GLOW[cap]+.5)/8 if cap in GLOW else None
            C = (STOCK[cap][1] if cap in STOCK else CUSTOM.get(cap)) or 1
            ring = [(x+cos(-2*pi*i/n)*r1, y1, z+sin(-2*pi*i/n)*r1) for i in range(n)]
            self.poly('deck' if ct else cap, ring, [(ct, .5) if ct else (p[0]/C, -p[2]/C) for p in ring])
    def octagon(self, x, y, z, r, h, mat=None, top=None):
        """Solid octagon (inner radius r) from four crossed slabs, drawn as one clean prism."""
        for i in range(4):
            self.solid(x, y, z, 2*r, h, 2*r*math.tan(pi/8), yaw=i*pi/4)
        if mat:
            R8 = r/cos(pi/8)
            pts = [(x+cos(pi/8+i*pi/4)*R8, z+sin(pi/8+i*pi/4)*R8) for i in range(8)]
            for i in range(8):
                p, q = pts[(i+1) % 8], pts[i]
                self.quad(mat, [(p[0], y-h/2, p[1]), (q[0], y-h/2, q[1]), (q[0], y+h/2, q[1]), (p[0], y+h/2, p[1])])
            for yy, m, order in ((y+h/2, top or mat, -1), (y-h/2, mat, 1)):
                T = STOCK[m][1]
                ring = [(p[0], yy, p[1]) for p in pts[::order]]
                self.poly(m, ring, [(p[0]/T, -p[2]/T) for p in ring])
    # --- dressing
    def prop(self, model, x, y, z, yaw=0, scale=1, tilt=0):
        self.props.append([model, x, y, z, yaw, scale, tilt])
    def pipe(self, model, starts, y, z, scale=1):
        """A straight run of the stock 8.128 m pipe along X, solid. Three boxes stand in for the round tube."""
        for x in starts: self.prop(model, x, y, z, scale=scale)
        x0, x1, r = min(starts), max(starts)+8.128*scale, .95*scale
        for h, d in ((.93, .38), (.38, .93), (.71, .71)):
            self.solid((x0+x1)/2, y, z, x1-x0, 2*r*h, 2*r*d)
    def light(self, x, y, z, radius, power, rgb, kind=0):
        self.lights.append([kind, x, y, z, radius, power, *rgb])
    def ambient(self, radius, power, up, down, side):
        self.lights.append([1, 0, 4, 0, radius, power, up, down, side])
    def effect(self, name, x, y, z, yaw=0):
        self.fx.append([name, x, y, z, yaw])
    def sound(self, name, x, y, z, volume, near, far):
        self.sounds.append([name, x, y, z, volume, near, far])

MARINE, ALIEN = (.55, .78, 1), (1, .74, .48)
def team(s): return MARINE if s < 0 else ALIEN
def trim(s): return 'blue' if s < 0 else 'amber'
QUADS = [(sx, sz) for sx in (-1, 1) for sz in (-1, 1)]

HX, HZ = 31, 21             # inside half-size
def at(s, x, z):
    """Both halves are one layout turned half way round, so neither team gets the better side."""
    return (x, z) if s < 0 else (-x, -z)
def lamp(a, s, x, y, z, radius, power, rgb=None):
    x, z = at(s, x, z); a.light(x, y, z, radius, power, rgb or team(s))
def block(a, s, x, y, z, w, h, d, mat, **k):
    x, z = at(s, x, z); a.box(x, y, z, w, h, d, mat, **k)
def climb(a, s, x0, y0, x1, y1, z, width, mat, side=None, yaw=0, **k):
    a.ramp(x0, y0, x1, y1, z, width, mat, side, yaw=yaw+(pi if s > 0 else 0), **k)

def wall(a, s, along, pos, lo, hi, holes, base, upper, top=None, bottom=0, thick=1, band=3.25, frame=True):
    """A wall along 'x' (at z=pos) or 'z' (at x=pos). Holes are (from, to, low, high) and may overlap in plan."""
    top = a.h if top is None else top
    if s > 0:
        pos, lo, hi = -pos, -hi, -lo
        holes = [(-q, -p, y0, y1) for p, q, y0, y1 in holes]
    def put(u0, u1, y0, y1, mat, **k):
        c, w = (u0+u1)/2, u1-u0
        if along == 'x': a.box(c, (y0+y1)/2, pos, w, y1-y0, thick, mat, **k)
        else: a.box(pos, (y0+y1)/2, c, thick, y1-y0, w, mat, **k)
    cuts = sorted({lo, hi, *[max(lo, min(hi, v)) for h in holes for v in h[:2]]})
    for u0, u1 in zip(cuts, cuts[1:]):
        if u1-u0 < 1e-6: continue
        y = bottom
        for h0, h1 in sorted((h[2], h[3]) for h in holes if h[0] < u1-1e-6 and h[1] > u0+1e-6)+[(top, top)]:
            if h0-y > 1e-6:
                put(u0, u1, y, h0, None, draw=False)
                # A door sill level with the floor or deck through it would flicker. Draw it just below.
                sill = .02 if any(h[1]-h[0] >= 2 and abs(h[2]-h0) < 1e-6 and h[0] < u1-1e-6 and h[1] > u0+1e-6 for h in holes) else 0
                for y0, y1, m in ((y, min(h0-sill, band), base), (max(y, band), h0-sill, upper)):
                    if y1-y0 > 1e-6: put(u0, u1, y0, y1, m, solid=False)
            y = max(y, h1)
    if not frame: return
    for p, q, y0, y1 in holes:
        for side in (-1, 1):
            tone = trim(pos if along == 'z' and abs(pos) > 1 else side if along == 'z' else s)
            small = q-p < 2
            tone = 'green' if small else tone
            w = .07 if small else .12
            def strip(u0, u1, v0, v1):
                c, d = (u0+u1)/2, pos+side*(thick/2+.025)
                if along == 'x': a.deco(c, (v0+v1)/2, d, u1-u0, v1-v0, .05, tone)
                else: a.deco(d, (v0+v1)/2, c, .05, v1-v0, u1-u0, tone)
            strip(p-w, q+w, y1, y1+w)
            if small: strip(p-w, q+w, y0-w, y0)
            strip(p-w, p, y0, y1); strip(q, q+w, y0, y1)

def shell(a, upper, ceiling, base, band=3.25):
    """Outer walls and roof. Only the inner faces are drawn."""
    H = a.h
    a.solid(0, H+.2, 0, 63.2, .4, 43.2)
    a.quad(ceiling, [(-HX, H, -HZ), (HX, H, -HZ), (HX, H, HZ), (-HX, H, HZ)])
    for s in (-1, 1):
        a.solid(31.3*s, H/2, 0, .6, H, 43.2); a.solid(0, H/2, 21.3*s, 63.2, H, .6)
        for lo, hi, m in ((0, band, base[s]), (band, H, upper)):
            x = HX*s
            a.quad(m, [(x, lo, -HZ*s), (x, lo, HZ*s), (x, hi, HZ*s), (x, hi, -HZ*s)])
        for z in (-1, 1):
            p = sorted((0, HX*s), reverse=z > 0)
            for lo, hi, m in ((0, band, base[s]), (band, H, upper)):
                a.quad(m, [(p[0], lo, HZ*z), (p[1], lo, HZ*z), (p[1], hi, HZ*z), (p[0], hi, HZ*z)])

def spawns(a, screen, cover, power=2.4):
    """Blast screens and cover that keep both starting ends protected."""
    for s in (-1, 1):
        a.box(23*s, 2.5, 0, 1, 5, 8, screen[s])
        a.deco(23*s, 4.7, 0, 1.06, .1, 8.06, trim(s)); a.deco(23*s, .35, 0, 1.06, .07, 8.06, trim(s))
        for z in (-1, 1):
            a.box(27*s, 1.5, 9*z, 2, 3, 3, cover[s])
            a.deco(27*s, 2.75, 9*z, 2.05, .08, 3.05, trim(s))
            a.light(27*s, 6, 6*z, 12, power, team(s)); a.light(27*s, 6, 15.5*z, 11, power, team(s))

# ---------------------------------------------------------------- FOUNDRY
def foundry():
    a = Arena('Foundry', 10.5, 'The lava kills. You respawn at your own end')
    base = {-1: 't_wblue', 1: 'w_stripe'}
    shell(a, 'w_panel', 'c_truss', base)
    spawns(a, base, {-1: 'w_heavy', 1: 'w_heavy'})
    a.hazard = -.9      # feet almost at the surface
    for s in (-1, 1):
        a.box(17.3*s, -.3, 0, 28.6, .6, 43.2, 'f_steel', top='f_plate', skip='yzZ')
        a.box(3.3*s, -1.4, 0, .6, 1.6, 43.2, 'w_slat', skip='yYzZ')
        a.deco(3.22*s, .012, 0, .44, .03, 42, 'hazard')
        a.deco(3.0*s, -.95, 0, .06, .1, 42, 'amber')
    a.solid(0, -2.4, 0, 7.2, .4, 43.2)
    for i in range(14):
        z0, z1 = -21+3*i, -18+3*i
        for x0, x1 in ((-3, 0), (0, 3)):
            a.quad('lava', [(x0, -1.05, z1), (x1, -1.05, z1), (x1, -1.05, z0), (x0, -1.05, z0)])
    # One crossing in each of the three channel halls.
    for z, w in ((0, 5), (14.2, 3.6), (-14.2, 3.6)):
        a.box(0, -.18, z, 6, .36, w, 'w_rust', top='f_grate')
        for e in (-1, 1): a.deco(0, .015, z+e*(w/2-.16), 6, .03, .3, 'hazard')
    for s in (-1, 1):
        # Channel hall against the workshops: ground doors, the deck door, three crawl holes.
        # Holes into the workshops stay under their low roof (underside 5.1).
        wall(a, s, 'z', -9.5, -21, 21, [(1.4, 4.6, 0, 3.2), (8.4, 11.6, 0, 3.2), (-19.8, -16.6, 0, 3.2), (-2.2, 1, 3.6, 6.8),
             (16.4, 17.8, 3.5, 4.9), (-11.2, -9.8, 3.5, 4.9), (4.9, 6.3, 5.6, 7)], base[s], 'w_panel')
        # Workshop dividers.
        wall(a, s, 'x', 7, -22.5, -10, [(-21.4, -18.2, 0, 3.2), (-13, -11.6, 3.5, 4.9)], base[s], 'w_panel')
        wall(a, s, 'x', -7, -22.5, -10, [(-14, -10.8, 0, 3.2), (-20.6, -19.2, 3.6, 5)], base[s], 'w_panel')
        # Hall dividers run down into the channel, so no view follows the lava from end to end.
        wall(a, s, 'x', 7, -9, 0, [(-8.8, -5.9, 0, 3.2), (-5.4, -4, 4.4, 5.8)], 'w_heavy', 'w_heavy', thick=1.2)
        wall(a, s, 'x', -7, -9, 0, [(-6, -3.7, 0, 3.2)], 'w_heavy', 'w_heavy', thick=1.2)
        x, z = at(s, 0, 7); a.box(0, -1.1, z, 6.0, 2.2, 1.2, 'w_slat')
        # Deck: up from the workshop, through the wall, across to the central stack.
        climb(a, s, -21, 0, -14, 3.6, -4.6, 3, 'f_plate', 'w_rust')
        block(a, s, -17.4, .72, -4.6, .9, 1.44, 2.6, 'w_slat')
        block(a, s, -12, 3.45, -2, 4, .3, 8.2, 'w_rust', top='f_grate')
        for z in (-3.6, -.2): block(a, s, -10.45, 1.65, z, .9, 3.3, .9, 'w_heavy')      # against the wall, clear of both doors
        block(a, s, -13.85, 4.15, 0, .3, 1.1, 4, 'w_slab')
        block(a, s, -4.6, 3.45, -.6, 9.2, .3, 5.6, 'w_rust', top='f_grate')
        for e in (-3.36, 2.16): block(a, s, -4.6, 3.45, e, 8.8, .34, .06, 'hazard', solid=False)
        block(a, s, -6.4, 4.2, .9, .4, 1.2, 2.4, 'w_slab')
        # Workshops: a furnace to fight around, low roofs, stores in the corners.
        for z0, z1 in ((7.5, 21), (-21, -7.5)):
            block(a, s, -16.25, 7.8, (z0+z1)/2, 12.5, 5.4, z1-z0, 'w_heavy', bottom='c_panel', skip='Y')
        for x, z in ((-15.6, 14.4), (-17, -14)):
            block(a, s, x, 2.55, z, 3.2, 5.1, 3.6, 'w_heavy')
            for f in (-1, 1):
                block(a, s, x+1.62*f, 1.25, z, .05, .9, 2, 'lava', solid=False)
                block(a, s, x+1.65*f, 1.25, z, .08, .08, 2.2, 'w_slab', solid=False)
                lamp(a, s, x+2.5*f, 1.3, z, 5, 3, (1, .4, .1))
            for f in (-1, 1): lamp(a, s, x+1.5, 4.2, z+4.4*f, 7.5, 2.3)
            block(a, s, x+.4, 5.04, z+4.4, 1.8, .08, .3, trim(s), solid=False)
            block(a, s, x+.4, 5.04, z-4.4, 1.8, .08, .3, trim(s), solid=False)
        block(a, s, -11.2, .75, 19.6, 2.2, 1.5, 1.7, 'w_rust'); block(a, s, -21, .7, 19.8, 2, 1.4, 1.8, 'w_slab')
        block(a, s, -11.3, 1.2, 12.9, 1.5, 2.4, 1.8, 'w_rust'); block(a, s, -21.2, 1.2, -9.2, 1.8, 2.4, 1.8, 'w_rust')
        block(a, s, -11.4, .7, -13.4, 1.7, 1.4, 1.7, 'w_slab'); block(a, s, -21, 1, 3.2, 1.5, 2, 1.8, 'w_rust')
        block(a, s, -16.3, 1.3, 2.8, 1.6, 2.6, 2.6, 'w_rust')
        x, z = at(s, -11.4, -13.4); a.prop('models/props/generic/generic_crate_01.model', x, 1.4, z, .4, .8)
        a.solid(x, 1.9, z, 1.06, 1, 1.06, yaw=.4)
        # Channel halls.
        block(a, s, -7.6, 1.3, 14.9, 1.4, 2.6, 2.6, 'w_rust'); block(a, s, -5.4, .6, 19.8, 2.4, 1.2, 1.4, 'w_slab')
        block(a, s, -7.4, 1.3, -12.4, 1.6, 2.6, 1.6, 'w_rust'); block(a, s, -5, .6, -19.4, 1.8, 1.2, 1.6, 'w_slab')
        block(a, s, -6.8, 1, -3.4, 1.6, 2, 1.6, 'w_slab')
        lamp(a, s, -17, 7.6, .5, 11, 2.2); lamp(a, s, -12, 2.8, 0, 6, 2.2)
        for z in (-14, 14): lamp(a, s, -6.5, 6.5, z, 9.5, 1.9)
        lamp(a, s, -6, 7, .5, 9, 1.9)
    # Central stack: blocks the view along the deck and the middle bridge's roof.
    a.box(0, 6.91, 0, 2.4, 7.18, 2.2, 'w_heavy', bottom='w_heavy')
    for s in (-1, 1):
        a.deco(1.22*s, 5.1, 0, .05, 1.1, 1.4, 'lava'); a.light(2.6*s, 5, 0, 5, 3, (1, .4, .1))
    for e in (-1, 1):
        a.box(0, 6.1, 20.6*e, 5.2, 1.3, .8, 'w_heavy')
        for s in (-1, 1):
            a.box(2.3*s, 2.2, 20.7*e, .7, 6.5, .6, 'w_heavy'); a.deco(1.93*s, 2.2, 20.42*e, .05, 6.3, .07, 'amber')
        x = 1.95*e
        a.quad('lava', [(x, -1.05, 20.75*e), (-x, -1.05, 20.75*e), (-x, 5.5, 20.75*e), (x, 5.5, 20.75*e)])
        a.effect('cinematics/environment/refinery/lavafall_basemist_refined_lite.cinematic', 0, -.95, 20*e)
        a.light(0, 1.8, 18.4*e, 8.5, 4.6, (1, .36, .07)); a.light(0, .3, 11*e, 7.5, 4.6, (1, .33, .06))
        a.light(0, .3, 3.6*e, 7.5, 4.6, (1, .33, .06))
        a.effect('cinematics/environment/origin/lava_mist01.cinematic', 0, -.9, 10.5*e)
        a.pipe('models/props/refinery/refinery_bigpipes_02_str1.model', (-9, 0), 8.4, 11.5*e, 9/8.128)      # wall to wall
    for x in range(-27, 28, 9): a.deco(x, 10.05, 0, .5, .9, 42, 'w_heavy')
    a.ambient(56, .32, (.30, .34, .42), (.9, .38, .14), (.42, .34, .32))
    a.sound('sound/NS2.fev/ambient/refinery/lava_falls_3d', 0, 0, 0, .05, 4, 16)
    a.sound('sound/NS2.fev/ambient/room with pipes', 0, 6, 0, .15, 5, 18)
    return a

# ---------------------------------------------------------------- FLOODWORKS
def floodworks():
    a = Arena('Floodworks', 9, 'Swim the canals under the walls, or take the gallery above')
    base = {-1: 't_wblue', 1: 't_wred'}
    shell(a, 't_wall', 'c_panel', base)
    spawns(a, base, base)
    top, bed = -.35, -2.8
    H = a.h
    a.box(0, -.3, 0, 63.2, .6, 20.8, 't_wall', top='t_floor', skip='yxX')
    for z in (-1, 1):
        a.box(0, -.3, 18.6*z, 63.2, .6, 6, 't_wall', top='t_floor', skip='yxX')
        for s in (-1, 1):
            a.box(25.8*s, -.3, 13*z, 11.6, .6, 5.2, 't_wall', top='t_floor', skip='yzZ')
            a.ramp(20*s, 0, 14*s, bed, 13*z, 5.2, 'tile_moss')
            a.deco(20.1*s, .012, 13*z, .3, .03, 5.2, 'hazard')
        a.box(0, bed-.15, 13*z, 28.6, .3, 5.8, 'tile_moss', skip='yxXzZ')
        for e in (-1, 1):
            a.box(0, -1.85, (13+2.9*e)*z, 40.4, 2.5, .6, 'tile', skip='yYxX')
            a.deco(0, -.31, (13+2.58*e)*z, 39.6, .1, .05, 's_white')
        a.water.append([0, bed, 13*z, 40, top-bed, 5.2])
        for x in (-15, -8, -2.7, 2.7, 8, 15): a.light(x, -1.2, 13*z, 5.5, 3.6, (.10, .75, .9))
    LINTEL = (-3.1, -.55)
    for s in (-1, 1):
        culverts = [(10.38, 12.9, *LINTEL), (-12.9, -10.38, *LINTEL)]     # .02 behind the canal wall, so the two never share a surface
        # Outer bulkhead: middle door, one lane door, two crawl holes. The other lane is reached by water or from inside.
        wall(a, s, 'z', -11, -21, 21, [(-1.6, 1.6, 0, 3.2), (7.1, 10.1, 0, 3.2), (-5.6, -4.2, 3.4, 4.7), (-9.6, -8.2, 3.6, 5), (17.6, 19, 1.4, 2.8)]+culverts,
             base[s], 't_wall', bottom=-3.1)
        # Inner walls between the dry core and the canal lanes.
        wall(a, s, 'x', 6.5, -22.5, -11.5, [(-20.6, -17.4, 0, 3.2), (-14, -12.6, 3.2, 4.6)], base[s], 't_wall')
        wall(a, s, 'x', -6.5, -22.5, -11.5, [(-15.4, -12.2, 0, 3.2), (-20.8, -19.4, 3.2, 4.6)], base[s], 't_wall')
        wall(a, s, 'x', 6.5, -10.5, -.5, [(-5.4, -2.2, 0, 3.2)], base[s], 't_wall')
        wall(a, s, 'x', -6.5, -10.5, -.5, [(-9.9, -6.7, 0, 3.2), (-3.4, -2, 3.2, 4.6)], base[s], 't_wall')
        # Low roof over the core.
        block(a, s, -5.75, 7.1, 0, 9.5, 3.8, 12, 't_wall', bottom='c_panel', skip='Y')
        # Core room: glowing settling tank to fight around.
        x, z = at(s, -5.7, -.6)
        a.octagon(x, 2.6, z, 1.5, 5.2)
        a.cyl('t_wall', x, 0, .7, z, 1.62, cap='t_grate'); a.cyl('blue' if s < 0 else 'amber', x, .7, 3, z, 1.25)
        a.cyl('t_wall', x, 3, 5.2, z, 1.62)
        for i in range(8):
            t = i*pi/4; a.deco(x+cos(t)*1.45, 1.85, z+sin(t)*1.45, .14, 2.4, .2, 't_wall', yaw=-t)
        glow = (.12, .65, 1) if s < 0 else (1, .5, .16)
        for e in (-1, 1): lamp(a, s, -5.7, 2, -.6+2.9*e, 6.5, 3, glow)
        block(a, s, -9.3, .7, 5, 1.6, 1.4, 1.6, base[s]); block(a, s, -4.4, 1.1, -5.1, 1.4, 2.2, 1.6, base[s])
        # Foyer.
        block(a, s, -17, 1.4, 1.6, 2.2, 2.8, 3.4, base[s]); block(a, s, -18.3, .7, -5, 1.6, 1.4, 1.8, base[s])
        block(a, s, -21.2, .8, .2, 1.8, 1.6, 1.6, base[s]); block(a, s, -14, 1.2, 5, 1.5, 2.4, 1.6, base[s])
        lamp(a, s, -17, 6.6, -2.5, 11, 2.3); lamp(a, s, -13, 5.5, 3, 8, 1.8)
        # Canal lanes.
        for z in (-1, 1):
            climb(a, s, -4.8, bed, -10.4, 0, 14.35*z, 2.5, 'tile_moss')
            block(a, s, -2.6, -.14, 13*z, 2.4, .28, 5.2, 't_wall', top='t_grate')
            for e in (-1, 1): block(a, s, -2.6+1.12*e, .015, 13*z, .14, .03, 5.3, 's_yellow', solid=False)
            block(a, s, -16.4, 1.1, 8.4*z, 1.6, 2.2, 1.5, base[s]); block(a, s, -14.4, 1.2, 18.4*z, 2, 2.4, 2.4, base[s])
            block(a, s, -7.2 if z > 0 else -4.4, 1.2, 7.9*z, 1.4, 2.4, 1.6, base[s])
            block(a, s, -19.6, 1.2, 19.6*z, 1.8, 2.4, 1.8, 't_wall')
            lamp(a, s, -16.5, 5.6, 13*z, 10.5, 2.2); lamp(a, s, -5.5, 5.6, 9*z, 8.5, 1.8)
            # Gallery along the outer wall, over the lane floor.
            climb(a, s, -9.4, 0, -2.6, 3.6, 19.4*z, 3, 't_grate', 't_wall')
            block(a, s, -5.6, .72, 19.4*z, .8, 1.44, 2.8, 't_wall')
            block(a, s, -1.45, 3.45, 19.4*z, 2.9, .3, 3.2, 't_wall', top='t_grate')
            lamp(a, s, -4.4, 6.4, 18.8*z, 7.5, 2)
            x, z1 = at(s, -7, 13*z)
            a.effect('cinematics/environment/water_drips_rapid_long.cinematic', x, 7, z1)
            a.effect('cinematics/environment/water_puddle_01.cinematic', x, top+.02, z1)
    # Middle bulkhead: a pair of core doors, lane doors beside the gallery, gallery doors above.
    doors = [(e*2.1, e*5.3) for e in (-1, 1)]
    wall(a, -1, 'z', 0, -21, 21, [(min(d), max(d), 0, 3.2) for d in doors]+[(15.7, 17.9, 0, 3.2), (-17.9, -15.7, 0, 3.2),
         (17.9, 20.9, 3.6, 6.6), (-20.9, -17.9, 3.6, 6.6), (10.38, 15.62, *LINTEL), (-15.62, -10.38, *LINTEL),
         (7.4, 8.8, 3.6, 5), (-8.8, -7.4, 3.6, 5)], 't_rail', 't_wall', bottom=-3.1)
    for z in (-1, 1):
        a.pipe('models/props/tanith/tanith_bigpipes_02_str1.model', [8.128*(i-2.5) for i in range(5)], 7.7, 13*z)
        for s in (-1, 1): a.box(20.6*s, 7.75, 13*z, .7, 2.5, 2.4, 't_wall', skip='Y')     # closes the pipe's end
    a.ambient(56, .34, (.40, .52, .62), (.12, .42, .48), (.30, .42, .48))
    for z in (-13, 13): a.sound('sound/NS2.fev/ambient/waterfall mid', 0, 0, z, .16, 4, 14)
    a.sound('sound/NS2.fev/ambient/room with pipes', 0, 6, 0, .15, 5, 18)
    return a

# ---------------------------------------------------------------- GREENHOUSE
def greenhouse():
    a = Arena('Greenhouse', 11.4, 'Hedge maze: crawl through the burrows or fight from the terraces')
    rnd = random.Random(5)
    H, TALL = a.h, 4.2
    a.box(0, -.3, 0, 63.2, .6, 43.2, 'b_tile', skip='yxXzZ')
    a.solid(0, H+.2, 0, 63.2, .4, 43.2)
    for i in range(4):
        x0, x1 = -HX+15.5*i, -15.5+15.5*i
        a.quad('sky', [(x0, H, -HZ), (x1, H, -HZ), (x1, H, HZ), (x0, H, HZ)], (i/4, 0, (i+1)/4, .62))
    for s in (-1, 1):
        a.solid(31.3*s, H/2, 0, .6, H, 43.2); a.solid(0, H/2, 21.3*s, 63.2, H, .6)
        x, z = HX*s, HZ*s
        a.quad('b_white', [(x, 0, -z), (x, 0, z), (x, 3.25, z), (x, 3.25, -z)])
        a.quad('horizon', [(x, 3.25, -z), (x, 3.25, z), (x, H, z), (x, H, -z)], (0, 0, 1, 1))
        a.quad('b_white', [(HX*s, 0, z), (-HX*s, 0, z), (-HX*s, 3.25, z), (HX*s, 3.25, z)])
        a.quad('horizon', [(HX*s, 3.25, z), (-HX*s, 3.25, z), (-HX*s, H, z), (HX*s, H, z)], (0, 0, 2, 1))
        a.deco(30.9*s, 3.3, 0, .3, .22, 42, 'b_frame'); a.deco(0, 3.3, 20.9*s, 61.5, .22, .3, 'b_frame')
        for i in range(7): a.deco(30.92*s, (3.25+H)/2, -21+7*i, .22, H-3.25, .28, 'b_frame')
        for i in range(9): a.deco(-HX+7.75*i, (3.25+H)/2, 20.9*s, .28, H-3.25, .22, 'b_frame')
        a.deco(0, 7.3, 20.92*s, 61.7, .16, .16, 'b_frame'); a.deco(30.93*s, 7.3, 0, .16, .16, 42, 'b_frame')
    for i in range(9): a.deco(-HX+7.75*i, H-.18, 0, .3, .36, 42, 'b_frame')
    for i in range(-2, 3): a.deco(0, H-.1, 7*i, 62, .2, .22, 'b_frame')
    both = {-1: 'b_white', 1: 'b_white'}
    spawns(a, both, {-1: 'b_deck', 1: 'b_deck'}, 1.2)
    def bush(kind, x, y, z, scale):
        a.prop('models/props/biodome/%s.model' % kind, x, y, z, rnd.uniform(0, 6), scale)
    def hedge(s, along, pos, lo, hi, burrows=()):
        """Too tall to see over. Burrows are skulk-sized gaps at ground level."""
        wall(a, s, along, pos, lo, hi, [(b, b+1.5, 0, 1.4) for b in burrows], 'grass', 'grass', top=TALL, thick=1.1, frame=False)
        n = max(2, round((hi-lo)/1.5))
        for i in range(n):
            u = lo+.5+(hi-lo-1)*i/(n-1)
            x, z = at(s, *((u, pos) if along == 'x' else (pos, u)))
            bush('biodome_plant_05_01_high', x, TALL-.35, z, .85)
        for b in burrows:
            for e in (-.75, .75):
                x, z = at(s, *((b+.75, pos+e) if along == 'x' else (pos+e, b+.75)))
                bush('biodome_plant_07_high', x, -.05, z, .55)
    for s in (-1, 1):
        # Courtyard round the old tree, one gap at the end of every side.
        hedge(s, 'x', 6.2, -6.75, 3, [-3.6]); hedge(s, 'z', -6.2, -6.75, 2.6, [-1.6])
        # Second ring, turning the other way.
        hedge(s, 'z', -14, -9.6, 13.4, [6.4]); hedge(s, 'x', 13, -9.6, 14.55, [1.2])
        # Spurs break up the corridors between and outside the rings.
        hedge(s, 'x', .6, -10.4, -6.75); hedge(s, 'z', -1.4, 9.4, 12.45); hedge(s, 'x', 9.4, -13.45, -9.8)
        hedge(s, 'x', 5.4, -18.4, -14.55); hedge(s, 'x', -3, -22.5, -17.6, [-20.4]); hedge(s, 'x', -9, -18.4, -14.55)
        hedge(s, 'x', 11.6, -22.5, -17.7)
        # Potting shed: a roofed room with two doors in the outer corner.
        wall(a, s, 'z', -20.5, -21, -14.3, [(-19.4, -16.4, 0, 3)], 'b_deck', 'b_deck', top=4.2, thick=.6, frame=False)
        wall(a, s, 'x', -14, -20.8, -13.2, [(-17.9, -14.9, 0, 3), (-20.1, -18.7, 2, 3.4)], 'b_deck', 'b_deck', top=4.2, thick=.6, frame=False)
        wall(a, s, 'z', -12.9, -21, -13.7, [(-19.6, -16.4, 0, 3)], 'b_deck', 'b_deck', top=4.2, thick=.6, frame=False)
        block(a, s, -16.7, 4.35, -17.4, 8.4, .3, 7.4, 'b_frame', top='b_floor')
        block(a, s, -16.8, .5, -18.4, 2.6, 1, 1, 'b_white', top='soil')
        lamp(a, s, -16.7, 3.3, -17.4, 7, 2.2, (1, .82, .5)); block(a, s, -16.7, 4.16, -17.4, 2, .08, .3, 'white', solid=False)
        # Raised bank behind the second ring, a ramp at each end.
        block(a, s, -4.5, 1.1, 17.6, 11, 2.2, 6.8, 'b_deck', top='grass', skip='y')
        climb(a, s, -16, 0, -10, 2.2, 17.8, 5.4, 'grass', 'b_deck', thick=.5)
        climb(a, s, 7, 0, 1, 2.2, 17.8, 5.4, 'grass', 'b_deck', thick=.5)
        block(a, s, -6.6, 3.5, 16.2, 1, 2.6, 3.4, 'grass'); block(a, s, -2.2, 2.75, 15.2, 3, 1.1, 1, 'b_white', top='soil')
        for u in (-3.2, -2.2, -1.2):
            x, z = at(s, u, 15.2); bush('biodome_plant_05_01_high', x, 3.2, z, .8)
        x, z = at(s, -4.4, 20); a.solid(x, 5.2, z, .8, 6, .8); bush('biodome_container_tree_0%d' % (3 if s < 0 else 1), x, 2.35, z, .98)
        for k in range(5):
            x, z = at(s, rnd.uniform(-9.6, .4), rnd.uniform(14.8, 20.4)); bush('biodome_grass_01_01', x, 2.2, z, 1)
        # Planters and undergrowth on the ground.
        for u, v, k in ((-10, -3.6, 'biodome_plant_02_high'), (-18.4, 1.4, 'biodome_plant_02_high'), (-9.6, 10.6, 'biodome_plant_01_high'),
                        (-18.6, 14.6, 'biodome_plant_04_01_red_high'), (3.4, 10.4, 'biodome_plant_07_high'), (-20.8, 8.6, 'biodome_plant_07_high'),
                        (-12.4, -11.8, 'biodome_plant_04_01_red_high')):
            x, z = at(s, u, v); bush(k, x, 0, z, 1)
        block(a, s, -10.2, .5, 3.6, 1, 1, 2.6, 'b_white', top='soil'); block(a, s, -18.2, .5, -7.2, 2.6, 1, 1, 'b_white', top='soil')
        for u, v in ((-10.2, 3), (-10.2, 4.2), (-18.8, -7.2), (-17.6, -7.2)):
            x, z = at(s, u, v); bush('biodome_plant_05_01_high', x, .95, z, .8)
        x, z = at(s, -10, -8.6); a.octagon(x, .45, z, 1.3, .9, 'b_white', 'soil'); a.solid(x, 3.6, z, .5, 5.4, .5)
        bush('biodome_tree_01_high', x, .85, z, 1.35)
    a.octagon(0, .45, 0, 2.1, .9, 'b_white', 'soil')
    a.solid(0, 4.4, 0, 1.1, 7, 1.1)
    a.prop('models/props/origin/psyk_tree1.model', -.3, .95, 0, .5, .92)
    for i in range(6):
        t = 2*pi*i/6
        bush('biodome_special_plant_01' if i % 3 == 0 else 'biodome_plant_07_high', cos(t)*1.45, .88, sin(t)*1.45, .5 if i % 3 == 0 else .65)
    for x in (-21, -7, 7, 21):
        a.light(x, 10.4, 10, 20, 1.8, (1, .92, .74)); a.light(x, 10.4, -10, 20, 1.2, (.72, .88, 1))
    a.ambient(58, .7, (.62, .74, .86), (.34, .38, .24), (.50, .56, .56))
    a.effect('cinematics/environment/biodome/leaves_folliage_01.cinematic', 0, 7.5, 0)
    a.effect('cinematics/environment/dust_motes.cinematic', 0, 4, 0)
    a.sound('sound/NS2.fev/ambient/equalised/natural bird atmosphere', 0, 7, 0, .25, 6, 20)
    a.sound('sound/NS2.fev/ambient/beter wind', 0, 9, 0, .12, 6, 20)
    return a

# ---------------------------------------------------------------- HOLLOW
def hollow():
    a = Arena('Hollow', 9.6, 'Crystal warren: tunnels, ledges and open rock overhead')
    rnd = random.Random(12)
    H = a.h
    def wrap(mat, x0, x1, y0, y1, n0, n1, fn, su=1, sv=1):
        """Grid over (u,v), fn gives the displaced point. Smooth normals from neighbours."""
        P = [[fn(x0+(x1-x0)*i/n0, y0+(y1-y0)*j/n1) for j in range(n1+1)] for i in range(n0+1)]
        N = [[None]*(n1+1) for _ in range(n0+1)]
        for i in range(n0+1):
            for j in range(n1+1):
                p, q = P[min(i+1, n0)][j], P[max(i-1, 0)][j]
                r, t = P[i][min(j+1, n1)], P[i][max(j-1, 0)]
                u, v = [p[k]-q[k] for k in range(3)], [r[k]-t[k] for k in range(3)]
                n = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
                l = sqrt(sum(k*k for k in n)) or 1
                N[i][j] = tuple(k/l for k in n)
        T = STOCK[mat][1]
        def uv(i, j): return ((x0+(x1-x0)*i/n0)*su/T, (y0+(y1-y0)*j/n1)*sv/T)
        for i in range(n0):
            for j in range(n1):
                c = [(i, j), (i+1, j), (i+1, j+1), (i, j+1)]
                a.poly(mat, [P[k][l] for k, l in c], [uv(*k) for k in c], [N[k][l] for k, l in c])
    def rock(x, y, z, w, h, d, mat='rock', top='gravel', yaw=0, tilt=0, rough=.16, cut=.75, solid=True, bottom=True):
        """A boulder-like slab: collision box, drawn as a displaced block with worn edges."""
        if solid: a.solid(x, y, z, w, h, d, yaw=yaw, tilt=tilt)
        X, Y, Z = axes(yaw, tilt)
        size = (w, h, d)
        for axis in range(3):
            s1, t1 = (axis+1) % 3, (axis+2) % 3
            n1, n2 = max(2, round(size[s1]/cut)), max(2, round(size[t1]/cut))
            for sign in (-1, 1):
                if axis == 1 and sign < 0 and not bottom: continue
                walk = axis == 1 and sign > 0
                def at(i, j):
                    p = [0, 0, 0]
                    p[axis] = size[axis]*sign/2
                    p[s1] = size[s1]*(i/n1-.5)*sign; p[t1] = size[t1]*(j/n2-.5)
                    near = sum(1 for k in range(3) if abs(abs(p[k])-size[k]/2) < 1e-6)
                    q = [(x, y, z)[k]+X[k]*p[0]+Y[k]*p[1]+Z[k]*p[2] for k in range(3)]
                    e = fractal(q[0], q[1], q[2], 1.6)*rough
                    on_top = abs(p[1]-size[1]/2) < 1e-6
                    c = [x, y, z]
                    dirn = [q[0]-c[0], 0, q[2]-c[2]]; l = hypot(dirn[0], dirn[2]) or 1
                    if near == 1 and on_top: return (q[0], q[1]+e*.25, q[2])
                    k = e if near == 1 else e-.10
                    return (q[0]+dirn[0]/l*k, q[1]-(.10 if on_top and near > 1 else 0), q[2]+dirn[2]/l*k)
                m = top if walk else mat
                T = STOCK[m][1]
                for i in range(n1):
                    for j in range(n2):
                        c = [at(i, j), at(i+1, j), at(i+1, j+1), at(i, j+1)]
                        dom = axis
                        uv = [((p[0] if dom != 0 else p[2])/T, (p[1] if dom != 1 else p[2])/T) for p in c]
                        for tri in ((0, 1, 2), (0, 2, 3)):
                            a.poly(m, [c[k] for k in tri], [uv[k] for k in tri])
    def spire(x, z, r, h, y=0, up=1, solid=True, mat='drip'):
        """A stalagmite: ragged cone, two stacked boxes for collision."""
        if solid:
            a.solid(x, y+h*.25, z, r*1.45, h*.5, r*1.45, yaw=.4)
            a.solid(x, y+h*.62, z, r*.75, h*.3, r*.75, yaw=.4)
        def at(t, v):
            k = 1-v
            rr = r*(.55*k**2.2+.45*k**.75)*(1+.42*fractal(cos(t)*1.5+x, v*h*.5+z, sin(t)*1.5, 1)) + .015
            return (x+cos(t)*rr+.22*r*v*sin(x*3), y+up*h*v, z-up*sin(t)*rr+.22*r*v*cos(z*3))
        wrap(mat, 0, 2*pi, 0, 1, 14, 8, at, max(1, round(2*pi*r/STOCK[mat][1]))*STOCK[mat][1]/(2*pi), h)
    def crystals(x, z, kind, n=5, size=1.2, y=0, spread=.8):
        b = 'b' if kind < 0 else ''
        for i in range(n):
            t = 2*pi*i/n+rnd.uniform(-.4, .4)
            r = spread*(0 if i == 0 else rnd.uniform(.5, 1))
            a.prop('models/props/unearthed/unearthed_ore_crystal_0%d%s.model' % (i % 3+1, b), x+cos(t)*r, y-.12, z-sin(t)*r,
                   t, size*(1.25 if i == 0 else rnd.uniform(.55, 1)), 0 if i == 0 else rnd.uniform(-.55, -.25))
        a.light(x, y+1.5*size, z, 5.5, 4.2, (.12, .78, 1) if kind < 0 else (.95, .16, .85))
    # Floor, roof and walls. The visible rock is only ever cut back from the collision, never past it.
    a.solid(0, -.3, 0, 63.2, .6, 43.2); a.solid(0, H, 0, 63.2, .6, 43.2)
    calm = lambda x: max(0, min(1, (23-abs(x))/3))
    wrap('gravel', -31.4, 31.4, -21.4, 21.4, 44, 30, lambda u, v: (u, .05*fractal(u, 0, v, 3)*calm(u), -v))
    wrap('drip', -31.4, 31.4, -21.4, 21.4, 38, 26, lambda u, v: (u, H-.35+.5*fractal(u, 40, v, 5), v))
    for s in (-1, 1):
        a.solid(31.2*s, H/2, 0, .8, H, 43.2); a.solid(0, H/2, 21*s, 63.2, H, 1.2)
        bulge = lambda p, y, k: .62*(.55+fractal(p, y, k, 2.8))
        wrap('drip', -31.4, 31.4, -.2, H+.2, 60, 11, lambda u, y: (-u*s, y, s*(20.42+bulge(u, y, 60*s))))
        wrap('drip', -21.6, 21.6, -.2, H+.2, 38, 10, lambda u, y: (s*(30.8+.7*bulge(u, y, 90*s)), y, u*s))
    for s in (-1, 1):
        rock(23*s, 2.5, 0, 1, 5, 8, bottom=False, top='rock')
        a.deco(23*s, 3.6, 0, 1.36, .07, 7.2, trim(s))
        for z in (-1, 1):
            rock(27*s, 1.5, 9*z, 2, 3, 3, 'rock_net', 'rock', bottom=False)
            a.light(27*s, 6, 6*z, 12, 2.2, team(s)); a.light(27*s, 6, 15.5*z, 11, 2, team(s))
            crystals(29.9*s, 18.9*z, s, 4, 1.0)
    # The great pillar and the ring ledge.
    a.octagon(0, H/2, 0, 2.2, H)
    def pillar(u, y):
        r = 2.25+1.5*max(0, (y-5.5)/4.1)**2+.35*max(0, (1.4-y)/1.4)**2+.22*fractal(cos(u)*2, y, sin(u)*2, 1.5)
        return (cos(u)*r, y, -sin(u)*r)
    wrap('rock_mid', 0, 2*pi, -.1, H, 28, 14, pillar, 3*STOCK['rock_mid'][1]/(2*pi))
    for i in range(4): a.solid(0, 3.35, 0, 9.6, .5, 9.6*math.tan(pi/8), yaw=i*pi/4)
    def ring(u, v):
        e = .22*fractal(cos(u)*3, 3, sin(u)*3, 1.1)
        r, y = [(1.6, 3.6), (3.6, 3.62), (4.75+e, 3.56), (4.9+e, 3.3), (4.3+e, 2.95), (3.0, 2.7), (1.7, 2.0)][round(v)]
        return (cos(u)*r, y, -sin(u)*r)
    wrap('rock', 0, 2*pi, 6, 0, 32, 6, ring, 6*STOCK['rock'][1]/(2*pi))
    for s in (-1, 1):
        def mass(x, z, w, d, yaw=0, h=6.6, mat='rock_mid'):
            """Solid rock between the tunnels. It stops short of the roof, so climbers and fliers can cross over."""
            x, z = at(s, x, z); rock(x, h/2, z, w, h, d, mat, 'rock_net', yaw=yaw, rough=.34, cut=1.1, bottom=False)
        mass(-13.6, 6.6, 7.4, 5, .22); mass(-13, -7.4, 6, 6.4, -.2); mass(-3.6, 15.6, 9, 4, .1)
        mass(-18.6, -.6, 3.2, 5.6, .12); mass(-19, 14.6, 4.6, 5.4, -.15); mass(-20, -14, 3.4, 5, .1)
        mass(-6.2, -13.4, 4.2, 5.4, .25); mass(-12.4, 17.6, 3, 5.4, .1); mass(-12.6, -17, 4.6, 3.2, -.1)
        mass(-7.6, 9.8, 2.6, 3.2, .3, 4.6, 'rock')
        # Climb along the inner side of the south rocks to the ring.
        rr = 3.6/6.4; t = math.atan(rr); L = hypot(6.4, 3.6)
        yaw = -pi/2+(0 if s < 0 else pi)
        X, Y, Z = axes(yaw, t)
        x, z = at(s, -7.7, -4.4)
        rock(x-Y[0]*.25, 1.8-Y[1]*.25, z-Y[2]*.25, L, .5, 3, yaw=yaw, tilt=t, rough=.1)
        x, z = at(s, -6, .3); rock(x, 3.35, z, 6.4, .5, 3, rough=.1)
        x, z = at(s, -8.2, .6); rock(x, 1.55, z, 1.2, 3.1, 1.2, bottom=False)
        # Loose spires, crystals and the light they throw.
        for px, pz, r, h in ((-21.2, 2.6, .8, 2.6), (-16.2, -11, .7, 2.4), (-21, 7.2, .9, 2.8), (-2.6, 8.6, .8, 2.4),
                             (-16.4, 18.8, .8, 2.6), (-9.4, -11.2, .7, 2.2), (-21.4, -7.4, .8, 2.4)):
            x, z = at(s, px, pz); spire(x, z, r, h)
        for px, pz, n, sz, y in ((-16, 1.6, 4, .9, 0), (-9.2, 6.2, 3, .8, 0), (-16.4, -13.6, 5, 1.2, 0), (-8.6, 19, 5, 1.1, 0),
                                 (-3, 3.2, 3, .8, 0), (-9.2, -19.2, 4, 1, 0), (-21.6, 18.6, 4, 1, 0), (-15.4, 11.4, 4, 1, 0), (-4, 12, 3, .8, 0), (-14.6, -2.9, 3, .8, 0)):
            x, z = at(s, px, pz); crystals(x, z, s, n, sz, y)
        for k in range(14):
            x, z = at(s, rnd.uniform(-22, 0), rnd.uniform(-19, 19)); spire(x, z, rnd.uniform(.4, .8), rnd.uniform(.8, 1.9), H-.1, -1, False)
        for px, pz, k in ((-8, -2, 1), (-17, 10, 5), (-2, 11, 3), (-10, -13, 5), (-20, -5, 1), (-4, -9, 3), (-15, -18, 3)):
            x, z = at(s, px, pz)
            a.prop('models/props/unearthed/massive_vine_cluster%s.model' % ('' if k == 1 else k), x, H-.3, z, rnd.uniform(0, 6), 1.05)
        for px, pz in ((-8, -3), (-17, 9), (-3, 11)): lamp(a, s, px, H-2, pz, 8, 1.6, (.5, .22, 1))
        x, z = at(s, -10, 1.5)
        a.effect('cinematics/environment/unearthed/insect1_swarm_glow_big.cinematic', x, 5, z)
    a.ambient(56, .46, (.30, .30, .50), (.24, .18, .38), (.26, .25, .42))
    a.effect('cinematics/environment/unearthed/crystalsmoke.cinematic', 0, .2, 0)
    a.sound('sound/NS2.fev/ambient/cave/cave_drips loop', 0, 5, 0, .25, 5, 18)
    a.sound('sound/NS2.fev/ambient/cave/cave eerie', 0, 5, 0, .18, 6, 20)
    return a

# ---------------------------------------------------------------- output
def dds(path, w, h, rgb):
    buf = bytearray()
    for r, g, b in rgb: buf += bytes((max(0, min(255, int(b))), max(0, min(255, int(g))), max(0, min(255, int(r))), 255))
    words = [124, 0x100f, h, w, w*4, 0, 0]+[0]*11+[32, 0x41, 0, 32, 0xff0000, 0xff00, 0xff, 0xff000000, 0x1000, 0, 0, 0, 0]
    path.write_bytes(b'DDS '+struct.pack('<31I', *words)+buf)

def skies(folder):
    mix = lambda a, b, t: tuple(a[i]+(b[i]-a[i])*t for i in range(3))
    W = 512
    px = []
    for y in range(256):
        for x in range(W):          # wraps in x: walk a circle through the noise
            t = 2*pi*x/W
            n = fractal(cos(t)*3.2+7, y/42, sin(t)*3.2, 1)*.6+fractal(cos(t)*8, y/17, sin(t)*8, 1)*.4
            px.append(mix((92, 146, 205), (236, 240, 244), max(0, min(1, .32+n*1.5))))
    dds(folder/'sky.dds', W, 256, px)
    H = 256
    ridge = [H*(.62+.10*fractal(cos(2*pi*x/W)*2, 3, sin(2*pi*x/W)*2, 1)) for x in range(W)]
    trees = [H*(.80+.05*fractal(cos(2*pi*x/W)*5, 9, sin(2*pi*x/W)*5, 1)+.035*fractal(cos(2*pi*x/W)*24, 9, sin(2*pi*x/W)*24, 1)) for x in range(W)]
    px = []
    for y in range(H):
        for x in range(W):
            t = 2*pi*x/W
            if y > trees[x]:
                k = .75+.35*noise(cos(t)*40, y/5, sin(t)*40)
                px.append((34*k+8, 58*k+10, 30*k+8))
            elif y > ridge[x]: px.append(mix((120, 150, 160), (86, 118, 108), (y-ridge[x])/(H*.25)))
            else:
                n = fractal(cos(t)*4, y/40, sin(t)*4, 1)
                px.append(mix(mix((100, 152, 208), (222, 230, 232), y/(H*.7)), (240, 242, 244), max(0, min(1, n*1.3))))
    dds(folder/'horizon.dds', W, H, px)

def material(alias, game):
    """Copy the stock maps into a model-shader material. Stock files are referenced, never shipped."""
    import re
    path = STOCK[alias][0]
    text = (game/(path+'.material')).read_text(errors='replace')
    get = lambda k: (re.search(k+r'\s*=\s*"([^"]+)"', text) or [None, None])[1]
    glow = get('emissiveMap')
    lines = ['shader = "shaders/Model%s.surface_shader"' % ('_emissive' if glow else ''),
             'albedoMap = "%s"' % get('albedoMap'), 'normalMap = "%s"' % (get('normalMap') or 'materials/dev/dev_normal.dds'),
             'specularMap = "%s"' % (get('specularMap') or 'materials/dev/black.dds')]
    if glow: lines.append('emissiveMap = "%s"' % glow)
    return '\n'.join(lines+['surface = "%s"' % (get('surface') or 'metal')])+'\n'

EXTRA = {
    'lava': 'shader = "materials/refinery/refinery_lava.surface_shader"\n'
            'LavaTexture = "materials/effects/mesh_effects/waterfall_tile_03.dds"\nNoiseTexture = "materials/effects/mesh_effects/fire_tile_01.dds"\n'
            'SurfaceTint = [0.1,0.02,0]\nSurfaceTintDark = [0,0,0]\nGlowIntensity = 48\nScrollSpeedMultiplier = .5\nWaveIntensity = 0\nsurface = "organic"\ndecals = 0.5\n',
}
for k in ('sky', 'horizon'):
    EXTRA[k] = ('shader = "shaders/Model_emissive.surface_shader"\nalbedoMap = "materials/dev/black.dds"\nnormalMap = "materials/dev/dev_normal.dds"\n'
                'specularMap = "materials/dev/black.dds"\nemissiveMap = "%s%s.dds"\nemissiveMod = 1.3\nsurface = "glass"\n' % (MAT, k))

def dae(a, root):
    def tex(m): return root+'/materials/siegex/precombat/deck.dds' if m == 'deck' else root+'/'+MAT+m+'.dds'
    pos, nor, tuv, order = {}, {}, {}, {k: [] for k in a.faces}
    def ix(d, v, n):
        k = tuple(round(c, n)+0. for c in v)
        return d.setdefault(k, len(d))
    for m, tris in a.faces.items():
        for tri in tris:
            for p, n, t in tri: order[m] += [ix(pos, p, 4), ix(nor, n, 4), ix(tuv, t, 5)]
    def src(n, d, labels):
        v = ' '.join('%g' % c for k in d for c in k)
        ps = ''.join('<param name="%s" type="float"/>' % l for l in labels)
        return '<source id="%s"><float_array id="%s-a" count="%d">%s</float_array><technique_common><accessor source="#%s-a" count="%d" stride="%d">%s</accessor></technique_common></source>' % (n, n, len(d)*len(labels), v, n, len(d), len(labels), ps)
    ms = list(a.faces)
    img = ''.join('<image id="i%d"><init_from>%s</init_from></image>' % (i, tex(m)) for i, m in enumerate(ms))
    eff = ''.join('<effect id="e%d"><profile_COMMON><newparam sid="f%d"><surface type="2D"><init_from>i%d</init_from></surface></newparam><newparam sid="s%d"><sampler2D><source>f%d</source></sampler2D></newparam><technique sid="common"><lambert><diffuse><texture texture="s%d" texcoord="UV"/></diffuse></lambert></technique></profile_COMMON></effect>' % ((i,)*6) for i in range(len(ms)))
    mat = ''.join('<material id="m%d" name="%s"><instance_effect url="#e%d"/></material>' % (i, m, i) for i, m in enumerate(ms))
    pl = ''.join('<polylist material="s%d" count="%d"><input semantic="VERTEX" source="#v" offset="0"/><input semantic="NORMAL" source="#n" offset="1"/><input semantic="TEXCOORD" source="#t" offset="2" set="0"/><vcount>%s</vcount><p>%s</p></polylist>' % (i, len(a.faces[m]), '3 '*len(a.faces[m]), ' '.join(map(str, order[m]))) for i, m in enumerate(ms))
    bind = ''.join('<instance_material symbol="s%d" target="#m%d"><bind_vertex_input semantic="UV" input_semantic="TEXCOORD" input_set="0"/></instance_material>' % (i, i) for i in range(len(ms)))
    return ('<?xml version="1.0" encoding="utf-8"?>\n<COLLADA xmlns="http://www.collada.org/2005/11/COLLADASchema" version="1.4.1"><asset><unit name="meter" meter="1"/><up_axis>Y_UP</up_axis></asset>'
        '<library_images>'+img+'</library_images><library_effects>'+eff+'</library_effects><library_materials>'+mat+'</library_materials><library_geometries><geometry id="g" name="room"><mesh>'
        + src('p', pos, 'XYZ')+src('n', nor, 'XYZ')+src('t', tuv, 'ST')+'<vertices id="v"><input semantic="POSITION" source="#p"/></vertices>'+pl +
        '</mesh></geometry></library_geometries><library_visual_scenes><visual_scene id="scene"><node id="room" name="room" type="NODE"><matrix sid="transform">1 0 0 0 0 1 0 0 0 0 1 0 0 0 0 1</matrix><instance_geometry url="#g"><bind_material><technique_common>'
        + bind+'</technique_common></bind_material></instance_geometry></node></visual_scene></library_visual_scenes><scene><instance_visual_scene url="#scene"/></scene></COLLADA>')

def lua(rooms):
    def v(x):
        if isinstance(x, str): return '"%s"' % x
        if isinstance(x, (list, tuple)): return '{'+','.join(v(k) for k in x)+'}'
        return '%g' % round(x, 4)
    out = ['-- Generated with the arena meshes by source/precombat/arenas.py. Edit that file.',
           '-- boxes: x,y,z, width,height,depth [,yaw,tilt]. props: model,x,y,z,yaw,scale,tilt.',
           '-- lights: kind(0 point, 1 ambient),x,y,z,radius,intensity,colour. fx: file,x,y,z,yaw.',
           '-- sounds: event,x,y,z,volume,near,far. water: x,bed,z,width,depth,length.',
           'SiegeXRooms = {}']
    for a in rooms:
        out.append('SiegeXRooms[#SiegeXRooms+1] = { name="%s", hint="%s",%s' % (a.name, a.blurb, ' hazard=%g,' % a.hazard if a.hazard else ''))
        for key in ('boxes', 'props', 'lights', 'fx', 'sounds', 'water'):
            rows = getattr(a, key)
            if rows:
                out.append('    %s={' % key)
                out += ['        '+v(r)+',' for r in rows]
                out.append('    },')
        out.append('}')
    return '\n'.join(out)+'\n'

ROOMS = [foundry, floodworks, greenhouse, hollow]
def main():
    mod, game = Path(sys.argv[1]), Path(sys.argv[2])
    args = [x for x in sys.argv[1:] if not x.startswith('--')]
    root = args[2] if len(args) > 2 else (mod/'output').resolve().as_posix()
    build, mats = mod/'source/precombat/arena_build', mod/'output'/MAT
    build.mkdir(parents=True, exist_ok=True); mats.mkdir(parents=True, exist_ok=True)
    (mod/'output/lua/siegex/precombat').mkdir(parents=True, exist_ok=True)
    rooms, used = [f() for f in ROOMS], set()
    for a in rooms:
        used |= set(a.faces)-{'deck'}
        for b in a.boxes:
            X, Y, Z = axes(*(b[6:] or (0, 0)))
            for i, lim in ((0, 31.61), (1, None), (2, 21.61)):
                r = abs(X[i])*b[3]/2+abs(Y[i])*b[4]/2+abs(Z[i])*b[5]/2
                if lim: assert abs(b[i])+r <= lim, (a.name, b)
                else: assert b[1]-r >= -3.3 and b[1]+r <= 11.95, (a.name, b)
        (build/(a.key+'.dae')).write_text(dae(a, root))
        (build/(a.key+'.model_compile')).write_text('material_path_replace "%s/" ""\ngeometry "%s.dae"\n' % (root, a.key))
        print(a.name, sum(map(len, a.faces.values())), 'triangles', len(a.boxes), 'boxes', len(a.props), 'props', len(a.lights), 'lights')
    for m in sorted(used):
        (mats/(m+'.material')).write_text(EXTRA.get(m) or material(m, game))
    skies(mats)
    (mod/'output/lua/siegex/precombat/Arenas.lua').write_text(lua(rooms))
    if '--preview' in sys.argv: (build/'preview.json').write_text(json.dumps([dict(name=a.key, faces=a.faces, boxes=a.boxes, props=a.props, lights=a.lights, water=a.water, h=a.h) for a in rooms]))
if __name__ == '__main__': main()
