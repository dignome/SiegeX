"""SiegeX: the Ninja Cloak's device (lua/siegex/Cloak.lua) - what lies on the floor, what is seen in
another marine's hand and what the marine holds in his own.

A stealth projector on a pistol grip: a faceted black shell, a shuriken-shaped shutter over the
lit phase core on its top, two fangs round the emitter in front, a hooded display at the back.

The arms and their movements are the game's own: its welder models are copied with this device
in the welder's place, on the same bone ("Builder_Root"). The grip follows the welder's grip,
measured from the game's file, so the hand closes on it. The files name the game's welder view
model as the place to take the movements from.

Run in a Python with Blender:  pip install bpy pillow numpy
    python make_ninja_device.py <folder with the three game models> <mod output> [--look <picture>]
The game models: models/marine/welder/welder_view_special.model, female_welder_view_special.model
and welder.model.

Places here are (across, forward, up) in metres from the top of the grip. Across is positive to
the marine's RIGHT. Blender has forward along -y, so what is seen there is the device mirrored.
"""
import math, os, struct, sys
import bpy
import numpy as np
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw, ImageFilter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import dds_blocks

NAME = "ninja_device"
SIZE = 1024
VIEW_AT = (-0.1425, -0.075, 0.505)            # the top of the welder's grip in its view model

# name: colour (linear), roughness (0..1), how fast its paint wears, surface relief
PAINT = {
    "shell":  ((0.030, 0.033, 0.038), 0.50, 0.55, "grain"),     # matt black composite
    "plate":  ((0.074, 0.081, 0.090), 0.42, 1.00, "grain"),     # the lighter armour on it
    "rubber": ((0.016, 0.016, 0.017), 0.85, 0.00, "hex"),       # the grip's pads
    "steel":  ((0.200, 0.205, 0.215), 0.28, 0.35, "brushed"),
    "dark":   ((0.012, 0.013, 0.015), 0.60, 0.15, "grain"),     # gaps and hollows
    "copper": ((0.330, 0.140, 0.040), 0.35, 0.20, "none"),
    "mark":   ((0.330, 0.210, 0.020), 0.55, 1.00, "none"),      # the marines' worn yellow
}
# Strength of what is lit, and its colour in the game's picture (sRGB 45,105,155 at 1: the game
# brightens it, a full blue would wash out).
LIT = {"glow": 1.0, "core": 1.45, "screen": 0.09, "well": 1.6}
LIT.update({"bar%d" % k: 1.45 for k in range(1, 7)})        # 1 to 5 the charge bars, bottom to top, 6 the star: the shader puts them out
BLUE = (0.026, 0.141, 0.328)
CORE = (0.0, 0.0425, 0.0)                     # middle of the core


def B(p):
    return Vector((p[0], -p[1], p[2]))


def material(name):
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    b = n["Principled BSDF"]
    if name in LIT:
        b.inputs["Base Color"].default_value = (0, 0, 0, 1)
        b.inputs["Emission Color"].default_value = (1, 1, 1, 1)
        b.inputs["Emission Strength"].default_value = LIT[name] / 2
        if name == "well":                                             # the core: bright in the middle, with rings, darker outside
            place, away, ramp = n.new("ShaderNodeTexCoord"), n.new("ShaderNodeVectorMath"), n.new("ShaderNodeValToRGB")
            away.operation = "DISTANCE"
            away.inputs[1].default_value = (CORE[0], -CORE[1], 0.0475)
            scale = n.new("ShaderNodeMath"); scale.operation = "MULTIPLY"
            wide = n.new("ShaderNodeMath"); wide.operation = "MULTIPLY"; wide.inputs[1].default_value = 1 / 0.0172
            e = ramp.color_ramp.elements
            e[0].position, e[0].color = 0.0, (1, 1, 1, 1)
            e[1].position, e[1].color = 1.0, (0.16, 0.16, 0.16, 1)
            for at, v in ((0.30, 0.95), (0.52, 0.52), (0.56, 0.20), (0.62, 0.20), (0.66, 0.55), (0.80, 0.34), (0.83, 0.12), (0.88, 0.12), (0.91, 0.40)):
                q = e.new(at); q.color = (v, v, v, 1)
            l.new(place.outputs["Object"], away.inputs[0])
            l.new(away.outputs["Value"], wide.inputs[0])
            l.new(wide.outputs[0], ramp.inputs[0])
            l.new(ramp.outputs[0], scale.inputs[0])
            scale.inputs[1].default_value = LIT[name] / 2
            l.new(scale.outputs[0], b.inputs["Emission Strength"])
        return mat
    colour, rough, _, relief = PAINT[name]
    b.inputs["Base Color"].default_value = colour + (1,)
    b.inputs["Roughness"].default_value = rough
    # Rounded edges and fine relief: they end up in the normal map.
    bevel = n.new("ShaderNodeBevel")
    bevel.samples = 8
    bevel.inputs["Radius"].default_value = 0.0011
    out = bevel.outputs["Normal"]
    if relief != "none":
        place = n.new("ShaderNodeTexCoord")
        bump = n.new("ShaderNodeBump")
        if relief == "hex":
            tex = n.new("ShaderNodeTexVoronoi")
            tex.feature = "DISTANCE_TO_EDGE"
            tex.inputs["Scale"].default_value = 330
            tex.inputs["Randomness"].default_value = 0.0
            height = n.new("ShaderNodeMath")
            height.operation = "MINIMUM"
            height.inputs[1].default_value = 0.22
            l.new(tex.outputs["Distance"], height.inputs[0])
            l.new(place.outputs["Object"], tex.inputs["Vector"])
            l.new(height.outputs[0], bump.inputs["Height"])
            bump.inputs["Strength"].default_value = 0.9
            bump.inputs["Distance"].default_value = 0.0022
        else:
            tex = n.new("ShaderNodeTexNoise")
            tex.inputs["Scale"].default_value = 1400
            stretch = n.new("ShaderNodeMapping")
            stretch.inputs["Scale"].default_value = (1, 1, 1) if relief == "grain" else (1, 0.06, 1)
            l.new(place.outputs["Object"], stretch.inputs["Vector"])
            l.new(stretch.outputs[0], tex.inputs["Vector"])
            l.new(tex.outputs[0], bump.inputs["Height"])
            bump.inputs["Strength"].default_value = 0.16
            bump.inputs["Distance"].default_value = 0.0004
        l.new(out, bump.inputs["Normal"])
        out = bump.outputs["Normal"]
    l.new(out, b.inputs["Normal"])
    return mat


# --------------------------------------------------------------------------------- shapes

def solid(verts, faces, mat, bevel=0.0, smooth=False, segments=1):
    """verts in Blender's axes."""
    import bmesh
    me = bpy.data.meshes.new("p")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("p", me)
    bpy.context.scene.collection.objects.link(ob)
    return finish(ob, mat, bevel, smooth, segments)


def finish(ob, mat, bevel=0.0, smooth=False, segments=1):
    ob.data.materials.clear()
    ob.data.materials.append(material(mat))
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    if bevel:
        m = ob.modifiers.new("b", "BEVEL")
        m.width, m.segments, m.limit_method, m.angle_limit = bevel, segments, "ANGLE", math.radians(28)
        bpy.ops.object.modifier_apply(modifier="b")
    if smooth:
        for f in ob.data.polygons:
            f.use_smooth = True
        ob.data.set_sharp_from_angle(angle=math.radians(42))
    return ob


def loft(rings, mat, bevel=0.0, smooth=False):
    """rings: lists of the same number of (across, forward, up)."""
    n, verts, faces = len(rings[0]), [], []
    for ring in rings:
        verts += [B(p) for p in ring]
    for r in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    faces += [tuple(range(n))[::-1], tuple(range((len(rings) - 1) * n, len(rings) * n))]
    return solid(verts, faces, mat, bevel, smooth)


def facet(f, xc, z0, z1, w, top, bottom, tilt=0.0):
    """An eight-cornered section across the body at 'forward' f. top, bottom: size of the cut
    corners (across, up). tilt leans the section forward at its top."""
    h = w / 2
    pts = [(-h + bottom[0], z0), (h - bottom[0], z0), (h, z0 + bottom[1]), (h, z1 - top[1]),
           (h - top[0], z1), (-h + top[0], z1), (-h, z1 - top[1]), (-h, z0 + bottom[1])]
    return [(xc + x, f + tilt * (z - z0), z) for x, z in pts]


def rounded(f0, f1, x0, x1, z, power=3.2, n=20, slope=0.0):
    """A soft rectangle round the grip at height z."""
    out = []
    for k in range(n):
        a = 2 * math.pi * k / n
        c, s = math.cos(a), math.sin(a)
        c, s = math.copysign(abs(c) ** (2 / power), c), math.copysign(abs(s) ** (2 / power), s)
        fwd = (f0 + f1) / 2 + (f1 - f0) / 2 * s
        out.append(((x0 + x1) / 2 + (x1 - x0) / 2 * c, fwd, z + slope * (fwd - (f0 + f1) / 2)))
    return out


def prism(outline, axis, lo, hi, mat, bevel=0.0):
    """outline: (forward, up) for axis 'x', (across, forward) for axis 'z'."""
    put = (lambda p, d: (d, p[0], p[1])) if axis == "x" else (lambda p, d: (p[0], p[1], d))
    return loft([[put(p, lo) for p in outline], [put(p, hi) for p in outline]], mat, bevel)


def lathe(profile, at, mat, sides=32, axis="z", bevel=0.0, smooth=True):
    """profile: (radius, along); closed at both ends."""
    rings = []
    for r, d in profile:
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides
            u, v = max(r, 1e-5) * math.cos(a), max(r, 1e-5) * math.sin(a)
            ring.append((at[0] + u, at[1] + v, at[2] + d) if axis == "z" else (at[0] + u, at[1] + d, at[2] + v))
        rings.append(ring)
    return loft(rings, mat, bevel, smooth)


def ring(r0, r1, z0, z1, at, mat, sides=32, axis="z", c=0.0012):
    """A hollow ring with cut edges."""
    prof = [(r0, z0), (r1, z0), (r1, z1 - c), (r1 - c, z1), (r0 + c, z1), (r0, z1 - c)]
    n, verts, faces = len(prof), [], []
    for k in range(sides):
        a = 2 * math.pi * k / sides
        for r, d in prof:
            u, v = r * math.cos(a), r * math.sin(a)
            verts.append(B((at[0] + u, at[1] + v, at[2] + d) if axis == "z" else (at[0] + u, at[1] + d, at[2] + v)))
    for k in range(sides):
        for i in range(n):
            j, m = (i + 1) % n, (k + 1) % sides
            faces.append((k * n + i, k * n + j, m * n + j, m * n + i))
    return solid(verts, faces, mat, smooth=True)


def tube(points, r, mat, sides=8, flat=1.0):
    """A bar along points lying in the plane across=const; flat squeezes it across."""
    pts = [Vector(p) for p in points]
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = Vector((1, 0, 0))
        up = side.cross(t).normalized()
        rings.append([tuple(p + side * (r * flat * math.cos(2 * math.pi * k / sides)) + up * (r * math.sin(2 * math.pi * k / sides))) for k in range(sides)])
    return loft(rings, mat, smooth=True)


def arc(p0, p1, p2, p3, n):
    out = []
    for k in range(n + 1):
        t = k / n
        out.append(tuple(sum(c * q[i] for c, q in zip(((1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3), (p0, p1, p2, p3))) for i in range(3)))
    return out


def moved(obs, matrix):
    for o in obs:
        o.data.transform(matrix)
        o.data.update()
    return obs


def blade(turn, inner, outer, sweep, lift, at, mat, thick=0.0016):
    """One curved blade of the shutter: from the ring to a point near the middle."""
    n, a, b = 7, [], []
    for k in range(n + 1):
        t = k / n
        r = outer + (inner - outer) * t
        lead = turn + sweep * t ** 1.25
        wide = 0.66 * (1 - t) ** 0.85 + 0.02
        a.append((r * math.cos(lead), r * math.sin(lead)))
        b.append((r * math.cos(lead - wide), r * math.sin(lead - wide)))
    outline = a + b[::-1]
    low = [(at[0] + x, at[1] + y, at[2]) for x, y in outline]
    top = [(at[0] + x * 0.995, at[1] + y * 0.995, at[2] + thick + lift * (1 - math.hypot(x, y) / outer)) for x, y in outline]
    return loft([low, top], mat)


# --------------------------------------------------------------------------------- the device

def build():
    p = []
    # --- The grip, as the welder's: (height, back, front, right, left)
    grip = [(0.016, -0.0130, 0.0240, -0.0130, 0.0185), (0.004, -0.0165, 0.0230, -0.0150, 0.0190), (-0.008, -0.0185, 0.0235, -0.0145, 0.0190),
            (-0.020, -0.0220, 0.0215, -0.0165, 0.0205), (-0.034, -0.0245, 0.0215, -0.0190, 0.0205),
            (-0.048, -0.0268, 0.0212, -0.0200, 0.0200), (-0.066, -0.0302, 0.0186, -0.0200, 0.0195),
            (-0.084, -0.0330, 0.0156, -0.0200, 0.0188), (-0.098, -0.0352, 0.0140, -0.0200, 0.0184)]
    p.append(loft([rounded(b, f, r, l, z) for z, b, f, r, l in grip], "shell", smooth=True))
    # rubber pads on both cheeks and down the back
    pad = [(-0.020, -0.017, 0.006), (-0.030, -0.0195, 0.014), (-0.060, -0.0245, 0.0135), (-0.088, -0.0290, 0.0085), (-0.092, -0.0265, 0.004)]
    outline = [(f1, z) for z, _, f1 in pad] + [(f0, z) for z, f0, _ in pad[::-1]]
    p.append(prism(outline, "x", 0.0165, 0.0212, "rubber", 0.0012))
    p.append(prism(outline, "x", -0.0210, -0.0155, "rubber", 0.0012))
    for k in range(6):                                                 # finger ribs behind
        z = -0.030 - k * 0.0095
        back = np.interp(-z, [0.02, 0.034, 0.048, 0.066, 0.084], [-0.0220, -0.0245, -0.0268, -0.0302, -0.0330])
        p.append(loft([[(x, back + 0.004, z - 0.0030), (x, back - 0.0012, z - 0.0016), (x, back - 0.0012, z + 0.0016), (x, back + 0.004, z + 0.0030)] for x in (-0.0095, 0.0095)], "rubber"))
    # the foot: a cut cap with a steel sole and a lanyard eye
    p.append(loft([rounded(-0.0365, 0.0185, -0.0220, 0.0200, -0.096, 4.5, slope=0.12), rounded(-0.0385, 0.0235, -0.0235, 0.0205, -0.102, 4.5, slope=0.12),
                   rounded(-0.0390, 0.0240, -0.0235, 0.0205, -0.114, 4.5, slope=0.12), rounded(-0.0360, 0.0200, -0.0200, 0.0175, -0.121, 4.5, slope=0.12)], "plate", smooth=True))
    p.append(loft([rounded(-0.033, 0.017, -0.0175, 0.0150, -0.1195, 4.5, slope=0.12), rounded(-0.031, 0.015, -0.0160, 0.0135, -0.1250, 4.5, slope=0.12)], "steel", smooth=True))
    p.append(ring(0.0030, 0.0052, -0.0016, 0.0016, (-0.0015, -0.0400, -0.1090), "steel", 14, "z", 0.0006))

    # --- trigger and guard
    p.append(loft([[(x * w, f - 0.0035, z), (x * w, f + d, z)][::1] + [(-x * w, f + d, z), (-x * w, f - 0.0035, z)] for x, w, f, d, z in
                   ((1, .0050, .0235, .0045, .000), (1, .0050, .0245, .0035, -.012), (1, .0048, .0262, .0030, -.024), (1, .0042, .0300, .0022, -.035), (1, .0034, .0325, .0012, -.040))], "steel", 0.0008))
    guard = arc((0, 0.0640, 0.002), (0, 0.0660, -0.030), (0, 0.0560, -0.054), (0, 0.0160, -0.0520), 14)
    p.append(tube(guard, 0.0030, "shell", 8, 1.7))

    # --- the body: a wedge in front, a tail behind that is cut back on the thumb's side
    p.append(loft([facet(-0.006, 0.000, -0.001, 0.034, 0.040, (0.009, 0.008), (0.006, 0.006)),
                   facet(0.012, 0.000, -0.003, 0.040, 0.052, (0.013, 0.011), (0.009, 0.008)),
                   facet(0.064, 0.000, -0.002, 0.041, 0.054, (0.013, 0.011), (0.010, 0.009)),
                   facet(0.082, 0.000, 0.003, 0.036, 0.046, (0.011, 0.010), (0.010, 0.009)),
                   facet(0.092, 0.000, 0.008, 0.031, 0.034, (0.008, 0.007), (0.008, 0.007))], "shell", 0.0010))
    p.append(loft([facet(-0.041, 0.0035, 0.021, 0.034, 0.024, (0.006, 0.005), (0.006, 0.004)),
                   facet(-0.034, 0.0035, 0.017, 0.038, 0.034, (0.009, 0.008), (0.007, 0.005)),
                   facet(-0.014, 0.0035, 0.012, 0.041, 0.040, (0.011, 0.009), (0.007, 0.006)),
                   facet(0.016, 0.0020, 0.002, 0.041, 0.043, (0.011, 0.009), (0.007, 0.006))], "shell", 0.0010))
    p.append(loft([facet(-0.022, 0.0060, 0.006, 0.022, 0.024, (0.004, 0.004), (0.006, 0.006)),
                   facet(0.010, 0.0040, 0.000, 0.024, 0.032, (0.004, 0.004), (0.006, 0.006))], "shell", 0.0010))
    # power cell under the nose
    p.append(loft([facet(0.0680, 0, -0.011, 0.004, 0.022, (0.002, 0.002), (0.005, 0.004)), facet(0.0880, 0, -0.007, 0.010, 0.022, (0.002, 0.002), (0.005, 0.004))], "plate", 0.0008))
    for f in (0.0725, 0.0775, 0.0825):
        p.append(prism([(f, -0.0145 + (f - .068) * .2), (f + 0.0022, -0.0141 + (f - .068) * .2), (f + 0.0022, 0.002), (f, 0.002)], "x", -0.0118, 0.0118, "dark"))

    # --- armour plates on the flanks, with a lit seam under them
    for s in (-1, 1):
        def flank(o, d0, d1, mat, bevel=0.0):
            lo, hi = sorted((s * d0, s * d1))
            return prism(o, "x", lo, hi, mat, bevel)
        p.append(flank([(0.012, 0.0265), (0.040, 0.0295), (0.075, 0.0245), (0.080, 0.0185), (0.066, 0.0085), (0.044, 0.0060), (0.018, 0.0065)], 0.0240, 0.0287, "plate", 0.0011))
        p.append(flank([(0.0225, 0.0225), (0.0400, 0.0240), (0.0445, 0.0200), (0.0410, 0.0120), (0.0225, 0.0115)], 0.0270, 0.0290, "dark"))
        for k in range(4):                                             # louvres in it
            f = 0.0243 + k * 0.0045
            p.append(flank([(f, 0.0125), (f + 0.0018, 0.0122), (f + 0.0034, 0.0222), (f + 0.0016, 0.0220)], 0.0275, 0.0299, "steel"))
        p.append(flank([(0.0490, 0.0225), (0.0705, 0.0197), (0.0722, 0.0178), (0.0490, 0.0200)], 0.0280, 0.0291, "glow"))
        p.append(flank([(0.0490, 0.0150), (0.0600, 0.0140), (0.0590, 0.0126), (0.0490, 0.0128)], 0.0280, 0.0290, "mark"))
        for f, z in ((0.0165, 0.0235), (0.0165, 0.0100), (0.0460, 0.0096)):
            p.append(flank([(f + 0.0017 * math.cos(a * math.pi / 3), z + 0.0017 * math.sin(a * math.pi / 3)) for a in range(6)], 0.0280, 0.0296, "steel"))
        # shoulder plates on the top, either side of the core
        q = [(s * 0.0100, 0.0790), (s * 0.0165, 0.0765), (s * 0.0205, 0.0640), (s * 0.0205, 0.0100), (s * 0.0150, -0.0060), (s * 0.0060, -0.0060), (s * 0.0060, 0.0790)]
        p.append(prism(q, "z", 0.0360, 0.0432, "plate", 0.0012))
        p.append(prism([(s * 0.0125, 0.0010), (s * 0.0155, 0.0030), (s * 0.0155, 0.0140), (s * 0.0125, 0.0140)], "z", 0.0425, 0.0439, "dark"))
    # lit spine between the shoulder plates
    p.append(prism([(-0.0032, -0.004), (0.0032, -0.004), (0.0032, 0.078), (-0.0032, 0.078)], "z", 0.0380, 0.0420, "glow"))
    for f in (0.002, 0.0105, 0.0735):
        p.append(prism([(-0.0068, f), (0.0068, f), (0.0068, f + 0.0030), (-0.0068, f + 0.0030)], "z", 0.0390, 0.0438, "steel", 0.0005))

    # --- the core: lit well, collar, four-bladed shutter
    C = CORE
    p.append(lathe([(0.0262, 0.0390), (0.0262, 0.0440), (0.0240, 0.0465), (0.0, 0.0465)], C, "shell", 8, bevel=0.0008, smooth=False))
    p.append(ring(0.0185, 0.0228, 0.0450, 0.0528, C, "steel", 40))
    p.append(ring(0.0165, 0.0190, 0.0460, 0.0512, C, "dark", 40))
    p.append(lathe([(0.0172, 0.0460), (0.0172, 0.0478), (0.0, 0.0484)], C, "well", 32))
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        p.append(blade(a, 0.0032, 0.0180, 0.85, 0.0016, (C[0], C[1], 0.0496), "plate"))
        # clamps on the collar
        c, s_ = math.cos(a), math.sin(a)
        quad = [(0.0195, -0.0034), (0.0245, -0.0026), (0.0245, 0.0026), (0.0195, 0.0034)]
        p.append(prism([(C[0] + r * c - t * s_, C[1] + r * s_ + t * c) for r, t in quad], "z", 0.0450, 0.0545, "shell", 0.0007))
    p.append(lathe([(0.0040, 0.0490), (0.0040, 0.0530), (0.0028, 0.0545), (0.0, 0.0545)], C, "steel", 16))
    p.append(lathe([(0.0016, 0.0540), (0.0016, 0.0550), (0.0, 0.0552)], C, "glow", 10))

    # --- the emitter in front: coil, lit eye and two fangs that close round it
    E = (0.0, 0.0, 0.0195)
    p.append(lathe([(0.0115, 0.086), (0.0115, 0.099), (0.0098, 0.101), (0.0, 0.101)], E, "dark", 24, "y"))
    for f in (0.0925, 0.0955, 0.0985):
        p.append(ring(0.0105, 0.0129, f - 0.0010, f + 0.0010, E, "copper", 24, "y", 0.0007))
    p.append(ring(0.0072, 0.0112, 0.1000, 0.1045, E, "steel", 24, "y"))
    p.append(lathe([(0.0074, 0.1005), (0.0074, 0.1025), (0.0, 0.1050)], E, "core", 20, "y"))
    for s in (-1, 1):
        def section(f, x, z, w, h, up=0.0):
            return [(s * (x - w), f, z - h * 0.55), (s * (x + w * 0.4), f, z - h), (s * (x + w), f, z - h * 0.3), (s * (x + w), f, z + h * 0.3), (s * (x + w * 0.4), f, z + h), (s * (x - w), f, z + h * 0.55)]
        path = [(0.0780, 0.0205, 0.0195, 0.0044, 0.0110), (0.0920, 0.0215, 0.0195, 0.0044, 0.0100), (0.1060, 0.0205, 0.0197, 0.0036, 0.0078),
                (0.1190, 0.0168, 0.0200, 0.0026, 0.0052), (0.1290, 0.0118, 0.0204, 0.0014, 0.0026), (0.1335, 0.0088, 0.0206, 0.0004, 0.0008)]
        p.append(loft([section(*q) for q in path], "plate", 0.0006))
        p.append(loft([[(s * (x - w - 0.0009), f, z - 0.0013 * k), (s * (x - w + 0.0012), f, z - 0.0013 * k), (s * (x - w + 0.0012), f, z + 0.0013 * k), (s * (x - w - 0.0009), f, z + 0.0013 * k)]
                       for (f, x, z, w, h), k in zip(path[1:5], (1, 1, 0.9, 0.6))], "glow"))
        p.append(prism([(0.0860, 0.0225), (0.0890, 0.0225), (0.0915, 0.0165), (0.0885, 0.0165)], "x", *sorted((s * 0.0245, s * 0.0265)), "mark"))

    # --- the display at the back, tipped up to the marine's eye, under a small hood
    d = []
    d.append(loft([[(-0.0185, 0.000, -0.0115), (0.0185, 0.000, -0.0115), (0.0185, 0.000, 0.0085), (0.0145, 0.000, 0.0125), (-0.0145, 0.000, 0.0125), (-0.0185, 0.000, 0.0085)],
                   [(-0.0170, -0.0080, -0.0100), (0.0170, -0.0080, -0.0100), (0.0170, -0.0080, 0.0075), (0.0135, -0.0080, 0.0110), (-0.0135, -0.0080, 0.0110), (-0.0170, -0.0080, 0.0075)]], "shell", 0.0009))
    d.append(prism([(-0.0100, 0.0112), (0.0, 0.0142), (0.0, 0.0108), (-0.0078, 0.0094)], "x", -0.0150, 0.0150, "plate", 0.0006))
    face = lambda pts, depth, mat: loft([[(x, -0.0070, z) for x, z in pts], [(x, -0.0080 - depth, z) for x, z in pts]], mat)
    d.append(face([(-0.0150, -0.0082), (0.0150, -0.0082), (0.0150, 0.0068), (0.0125, 0.0092), (-0.0125, 0.0092), (-0.0150, 0.0068)], 0.0002, "screen"))
    star = []
    for k in range(8):                                                 # a throwing star, at the left
        a, r = math.pi / 2 + k * math.pi / 4, (0.0064, 0.0020)[k % 2]
        star.append((-0.0078 + r * math.cos(a + (0.35 if k % 2 else 0)), 0.0008 + r * math.sin(a + (0.35 if k % 2 else 0))))
    d.append(face(star, 0.0005, "bar6"))
    for k in range(5):                                                 # and a charge bar beside it
        z = -0.0060 + k * 0.0026
        d.append(face([(0.0008, z), (0.0070 + k * 0.0013, z), (0.0070 + k * 0.0013, z + 0.0016), (0.0008, z + 0.0016)], 0.0005, "bar%d" % (k + 1)))
    tip = Matrix.Translation(B((0.0035, -0.0330, 0.0420))) @ Matrix.Rotation(math.radians(38), 4, "X")
    p += moved(d, tip)
    # the neck that carries it
    p.append(loft([[(x, -0.0385, 0.028), (x, -0.0395, 0.0360), (x, -0.0330, 0.0450), (x, -0.0245, 0.0500), (x, -0.0190, 0.0400), (x, -0.0190, 0.028)] for x in (-0.0065, 0.0135)], "plate", 0.0009))
    for s in (-1, 1):
        p.append(prism([(-0.0290 + 0.0026 * math.cos(a * math.pi / 5), 0.0395 + 0.0026 * math.sin(a * math.pi / 5)) for a in range(10)], "x", *sorted((0.0035 + s * 0.0095, 0.0035 + s * 0.0112)), "steel"))
    # two switches between the display and the core
    p.append(lathe([(0.0034, 0.0400), (0.0034, 0.0462), (0.0026, 0.0470), (0.0, 0.0470)], (0.0125, -0.0120, 0), "copper", 12))
    p.append(lathe([(0.0026, 0.0400), (0.0026, 0.0450), (0.0, 0.0452)], (-0.0055, -0.0120, 0), "glow", 10))
    return p


def join(parts):
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = NAME
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris(quad_method="BEAUTY", ngon_method="BEAUTY")
    bpy.ops.mesh.dissolve_degenerate(threshold=0.00002)
    bpy.ops.mesh.quads_convert_to_tris(quad_method="BEAUTY", ngon_method="BEAUTY")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.0025, area_weight=0.3)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


# --------------------------------------------------------------------------------- its pictures

def srgb(a):
    a = np.clip(a, 0, 1)
    return np.where(a <= 0.0031308, a * 12.92, 1.055 * a ** (1 / 2.4) - 0.055)


def bake(ob):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 6

    def run(kind, samples, **more):
        scene.cycles.samples = samples
        image = bpy.data.images.new(kind + str(samples), SIZE, SIZE, alpha=False, float_buffer=True, is_data=True)
        for mat in ob.data.materials:
            n = mat.node_tree.nodes
            node = n.get("bake") or n.new("ShaderNodeTexImage")
            node.name, node.image = "bake", image
            n.active = node
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.bake(type=kind, **more)
        px = np.empty(SIZE * SIZE * 4, np.float32)
        image.pixels.foreach_get(px)
        return px.reshape(SIZE, SIZE, 4)[::-1, :, :3].copy()

    normal = run("NORMAL", 12, normal_space="TANGENT")
    colour = run("DIFFUSE", 1, pass_filter={"COLOR"})
    light = run("EMIT", 1)[..., :1] * 2
    scene.world = scene.world or bpy.data.worlds.new("w")
    scene.world.light_settings.distance = 0.03
    shade = run("AO", 32)[..., :1]

    # Roughness and wear of each paint, and where the edges are, as plain light.
    keep = {}
    for mat in ob.data.materials:
        keep[mat.name] = mat.node_tree.nodes["Material Output"].inputs["Surface"].links[0].from_socket
    def as_light(make):
        for mat in ob.data.materials:
            t = mat.node_tree
            e = t.nodes.get("as_light") or t.nodes.new("ShaderNodeEmission")
            e.name = "as_light"
            make(mat, t, e)
            t.links.new(e.outputs[0], t.nodes["Material Output"].inputs["Surface"])
    def props(mat, t, e):
        q = PAINT.get(mat.name.split(".")[0])
        e.inputs["Color"].default_value = ((q[1], q[2], 0) if q else (0.3, 0, 1)) + (1,)
    as_light(props)
    kind = run("EMIT", 1)
    def which(mat, t, e):
        name = mat.name.split(".")[0]
        v = int(name[3:]) / 7 if name.startswith("bar") else 1.0
        e.inputs["Color"].default_value = (v, v, v, 1)
    as_light(which)
    bar = run("EMIT", 1)[..., :1]
    bar = np.where(bar < 0.05, 1.0, bar)                               # (where nothing was painted)
    def edges(mat, t, e):
        b = t.nodes.new("ShaderNodeBevel"); b.samples = 8; b.inputs["Radius"].default_value = 0.0016
        g = t.nodes.new("ShaderNodeNewGeometry")
        d = t.nodes.new("ShaderNodeVectorMath"); d.operation = "DOT_PRODUCT"
        t.links.new(b.outputs[0], d.inputs[0]); t.links.new(g.outputs["Normal"], d.inputs[1])
        m = t.nodes.new("ShaderNodeMath"); m.operation = "SUBTRACT"; m.inputs[0].default_value = 1
        t.links.new(d.outputs["Value"], m.inputs[1])
        e.inputs["Color"].default_value = (1, 1, 1, 1)
        t.links.new(m.outputs[0], e.inputs["Strength"])
    as_light(edges)
    edge = run("EMIT", 24)[..., :1]
    for mat in ob.data.materials:
        mat.node_tree.links.new(keep[mat.name], mat.node_tree.nodes["Material Output"].inputs["Surface"])

    rng = np.random.default_rng(7)
    def cloud(blur):
        im = Image.fromarray((rng.random((SIZE, SIZE)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(blur))
        a = np.asarray(im, np.float32)
        return ((a - a.min()) / (a.max() - a.min()))[..., None]
    rough, wear, lit = kind[..., :1], kind[..., 1:2], kind[..., 2:] > 0.5

    strokes = Image.new("L", (SIZE, SIZE), 0)
    draw = ImageDraw.Draw(strokes)
    for _ in range(420):
        x, y = rng.random(2) * SIZE
        a, n = rng.normal(0.5, 0.6), rng.uniform(5, 34)
        draw.line([x, y, x + math.cos(a) * n, y + math.sin(a) * n], fill=int(rng.uniform(50, 190)))
    scratch = np.asarray(strokes, np.float32)[..., None] / 255 * wear
    # paint gone along the edges, broken up; bare metal under it
    chips = np.clip((np.clip((edge - 0.05) / 0.22, 0, 1) * (0.35 + 1.1 * cloud(3)) - 0.40) * 3.2, 0, 1) * wear
    bare = np.clip(chips * 0.85 + scratch * 0.35, 0, 1)
    paint = colour * (0.86 + 0.28 * cloud(22))
    paint = paint * (1 - bare) + np.array([0.20, 0.205, 0.215], np.float32) * bare
    shade = np.clip(shade, 0, 1)
    grime = np.clip((1 - shade) * 0.8, 0, 0.75)
    paint = paint * (1 - grime * 0.6)
    albedo = np.where(lit, np.array(BLUE, np.float32) * 0.25, paint * (0.50 + 0.50 * shade))
    gloss = np.clip((1 - rough) + 0.22 * bare - 0.30 * grime + 0.10 * (cloud(9) - 0.5), 0.06, 0.92)
    metal = np.clip(0.10 + 0.62 * gloss ** 1.3, 0, 1)
    tint = np.where(colour.max(axis=2, keepdims=True) > 0.12, colour / np.maximum(colour.max(axis=2, keepdims=True), 1e-4), 1.0)
    spec = np.where(lit, 0.12, metal * tint * (0.35 + 0.65 * shade))
    glow = light * np.array(BLUE, np.float32) * np.where(light > 1.2, np.array([1.5, 1.05, 0.95], np.float32), 1.0)
    # (the game's green runs the other way from Blender's)
    normal[..., 1] = 1 - normal[..., 1]
    n = normal * 2 - 1
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-6
    pic = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    return {"": pic(srgb(albedo)), "_emissive": pic(np.dstack([srgb(glow), bar])), "_normal": pic(n * 0.5 + 0.5), "_spec": pic(np.dstack([srgb(spec), gloss]))}


# --------------------------------------------------------------------------------- the game's files

def read(path):
    d = open(path, "rb").read()
    assert d[:4] == b"MDL\x07"
    o, ch = 4, []
    while o < len(d):
        cid, n = struct.unpack_from("<II", d, o)
        ch.append([cid, d[o + 8:o + 8 + n]])
        o += 8 + n
    return ch


def chunk(ch, cid):
    return next(b for c, b in ch if c == cid)


def bones(ch):
    b, o, out = chunk(ch, 6), 4, []
    for _ in range(struct.unpack_from("<I", b, 0)[0]):
        n = struct.unpack_from("<I", b, o)[0]
        out.append((b[o + 4:o + 4 + n].decode(), struct.unpack_from("<15f", b, o + 8 + n)))
        o += 68 + n
    return out


def arrays(ob):
    """Corners of the triangles, joined where they agree: position, normal, tangent, binormal as
    (across, up, forward), texture place, and the triangles."""
    me = ob.data
    me.calc_tangents()
    uv = me.uv_layers.active.data
    seen, rows, tris = {}, [], []
    for poly in me.polygons:
        t = []
        for i in poly.loop_indices:
            loop = me.loops[i]
            co, n, ta = me.vertices[loop.vertex_index].co, loop.normal, loop.tangent
            b = n.cross(ta) * loop.bitangent_sign * -1                 # down the picture, as the game's
            u, v = uv[i].uv
            g = lambda q: (q.x, q.z, -q.y)
            row = g(co) + g(n) + g(ta) + g(b) + (u, 1 - v)
            key = tuple(round(c, 5) for c in row[:3]) + tuple(round(c, 2) for c in row[3:12]) + tuple(round(c, 5) for c in row[12:])
            if key not in seen:
                seen[key] = len(rows)
                rows.append(row)
            t.append(seen[key])
        tris.append(t)
    return np.array(rows, np.float32), np.array(tris, np.uint32)


def vertices(a):
    out = np.zeros((len(a), 23), np.float32)
    out[:, :14] = a
    raw = out.view(np.uint32)
    raw[:, 14] = 0xFFFFFFFF
    out[:, 15] = 1.0
    return out.tobytes()


def box_of(points):
    return struct.pack("<6f", *points.min(0), *points.max(0))


def remake(base, out, device, tris, keep, materials, movements=None):
    """The game's model 'base' with the device in place of everything but the first face set
    (the arms) if keep is true."""
    ch = read(base)
    raw = chunk(ch, 1)
    verts = np.frombuffer(raw, np.uint8, offset=4).reshape(-1, 92)
    index = np.frombuffer(chunk(ch, 2), "<u4", offset=4).reshape(-1, 3)
    fs = np.frombuffer(chunk(ch, 3), "<u4")
    names = [b[0] for b in bones(ch)]
    vb, ib, sets = b"", [], []
    if keep:
        _, first, count, n = (int(x) for x in fs[1:5])
        tri = index[first:first + count]
        used, inverse = np.unique(tri, return_inverse=True)
        vb, ib = verts[used].tobytes(), [inverse.reshape(-1, 3).astype(np.uint32)]
        sets.append((0, 0, count, [int(b) for b in fs[5:5 + n]]))
    sets.append((len(sets), sum(len(i) for i in ib), len(tris), [names.index("Builder_Root")]))
    ib.append(tris + len(vb) // 92)
    vb += vertices(device)
    ib = np.concatenate(ib).astype("<u4")
    new = {1: struct.pack("<I", len(vb) // 92) + vb, 2: struct.pack("<I", ib.size) + ib.tobytes(),
           3: struct.pack("<I", len(sets)) + b"".join(struct.pack("<4I", m, f, c, len(q)) + struct.pack("<%dI" % len(q), *q) for m, f, c, q in sets),
           4: struct.pack("<I", len(materials)) + b"".join(struct.pack("<I", len(m)) + m.encode() for m in materials)}
    if movements:
        new[19] = struct.pack("<I", len(movements)) + movements.encode()
    if keep == 0:
        old = struct.unpack("<6f", chunk(ch, 17))
        print("  box of the welder", np.round(old, 3), "device", np.round(struct.unpack("<6f", box_of(device[:, :3])), 3))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "wb") as f:
        f.write(b"MDL\x07")
        for cid, body in ch:
            body = new.get(cid, body)
            f.write(struct.pack("<II", cid, len(body)) + body)
    print("%s: %d vertices, %d triangles" % (os.path.basename(out), len(vb) // 92, ib.size // 3))


def turned(a, how):
    """how: function on (n, 3) arrays, for directions."""
    b = a.copy()
    for k in (0, 3, 6, 9):
        b[:, k:k + 3] = how(a[:, k:k + 3])
    return b


def frame(path):
    values = next(v for n, v in bones(read(path)) if n == "Builder_Root")
    x, y, z, w = values[3:7]
    return np.array(values[:3], np.float32), np.array(
        [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]], np.float32)


def write_game(ob, game, output):
    a, tris = arrays(ob)
    flipped = tris[:, ::-1].copy()                                     # (across is mirrored on the way: the faces turned back)
    models = os.path.join(output, "models", "siege")
    view = turned(a, lambda q: q * np.array([-1, 1, 1], np.float32))
    view[:, :3] += np.array(VIEW_AT, np.float32)
    male = os.path.join(game, "welder_view_special.model")
    place, turn = frame(male)
    own = view.copy()
    own[:, :3] -= place
    own = turned(own, lambda q: q @ turn)
    for sex, file, anim in (("", male, "welder_view"), ("_female", os.path.join(game, "female_welder_view_special.model"), "female_welder_view")):
        first = chunk(read(file), 4)
        hands = "models/marine/hands/hands.material" if not sex else first[8:8 + struct.unpack_from("<I", first, 4)[0]].decode()
        place, turn = frame(file)
        put = turned(own, lambda q: q @ turn.T)
        put[:, :3] += place
        remake(file, os.path.join(models, "%s_view%s.model" % (NAME, sex)), put, flipped, 1,
               [hands, "materials/siege/%s_view.material" % NAME], "models/marine/welder/%s.model" % anim)
    # on the floor and in other marines' hands the grip lies along x and the device points along z
    world = turned(a, lambda q: q[:, [1, 0, 2]])
    world[:, :3] += np.array([0.072, 0, 0.005], np.float32)
    remake(os.path.join(game, "welder.model"), os.path.join(models, NAME + ".model"), world, flipped, 0, ["materials/siege/%s.material" % NAME])


def write_materials(pics, output):
    folder = os.path.join(output, "materials", "siege")
    os.makedirs(folder, exist_ok=True)
    for suffix, im in pics.items():
        dds_blocks.write(im, os.path.join(folder, NAME + suffix + ".dds"), alpha=suffix in ("_spec", "_emissive"))


# --------------------------------------------------------------------------------- a look at it

def look(ob, pics, path, views, size=900, samples=48):
    scene = bpy.context.scene
    mat = bpy.data.materials.new("painted")
    mat.use_nodes = True
    n, l = mat.node_tree.nodes, mat.node_tree.links
    b = n["Principled BSDF"]
    def tex(im, data):
        im = im.convert("RGBA")
        img = bpy.data.images.new("t", SIZE, SIZE)
        if data:
            img.colorspace_settings.name = "Non-Color"
        img.pixels.foreach_set((np.asarray(im, np.float32)[::-1] / 255).ravel())
        t = n.new("ShaderNodeTexImage"); t.image = img
        return t.outputs["Color"]
    l.new(tex(pics[""], 0), b.inputs["Base Color"])
    l.new(tex(pics["_emissive"].convert("RGB"), 0), b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 4.5
    b.inputs["Metallic"].default_value = 0.55
    spec = np.asarray(pics["_spec"])
    l.new(tex(Image.fromarray(255 - spec[..., 3]), 1), b.inputs["Roughness"])
    nm = np.array(pics["_normal"]); nm[..., 1] = 255 - nm[..., 1]
    m = n.new("ShaderNodeNormalMap")
    l.new(tex(Image.fromarray(nm), 1), m.inputs["Color"])
    l.new(m.outputs[0], b.inputs["Normal"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    ob.data.polygons.foreach_set("material_index", [0] * len(ob.data.polygons))
    scene.cycles.samples, scene.cycles.use_denoising = samples, True
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("look")
    scene.world.use_nodes = True
    bg = scene.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value, bg.inputs[1].default_value = (0.32, 0.40, 0.52, 1), 0.35
    aim = Vector((0, -0.035, -0.02))
    for at, energy, wide, c in (((0.5, -0.5, 0.7), 12, 0.4, (1, 0.95, 0.88)), ((-0.6, 0.1, 0.4), 7, 0.4, (0.7, 0.85, 1)), ((0.1, 0.7, 0.5), 9, 0.5, (0.9, 0.95, 1))):
        d = bpy.data.lights.new("l", "AREA"); d.energy, d.size, d.color = energy, wide, c
        o = bpy.data.objects.new("l", d); scene.collection.objects.link(o)
        o.location = at; o.rotation_euler = (aim - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    cd = bpy.data.cameras.new("c"); cd.lens = 70
    cam = bpy.data.objects.new("c", cd); scene.collection.objects.link(cam); scene.camera = cam
    scene.render.resolution_x = scene.render.resolution_y = size
    for name, yaw, pitch, dist in views:
        y, q = math.radians(yaw), math.radians(pitch)
        cam.location = aim + Vector((math.cos(q) * math.cos(y), math.cos(q) * math.sin(y), math.sin(q))) * dist
        cam.rotation_euler = (aim - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = "%s_%s.png" % (path, name)
        bpy.ops.render.render(write_still=True)


def main():
    game, output = sys.argv[1], sys.argv[2]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    ob = join(build())
    print("triangles", len(ob.data.polygons))
    pics = bake(ob)
    write_materials(pics, output)
    write_game(ob, game, output)
    if "--look" in sys.argv:
        look(ob, pics, sys.argv[sys.argv.index("--look") + 1], (("front", -50, 24, 0.52), ("back", 118, 32, 0.50), ("side", 180, 6, 0.55), ("top", 90, 72, 0.45)))


if __name__ == "__main__":
    main()
