"""Recolour the olive water effects: writes cinematics/siegex_water/<colour>/ beside the originals.

Only the particle colours change. Each keeps its own brightness. The blue is the hue of
sg_fort_siege_v2's water, measured in a screenshot. Usage: python make_water_colours.py
"""
import colorsys
import struct
from pathlib import Path

COLOURS = {'blue': (.548, .50), 'clear': (.548, .08)}      # hue, saturation
folder = Path(__file__).resolve().parents[1] / 'output/cinematics/siegex_water'
KEY = struct.pack('<I', 14) + b'Particle Color'


def recolour(data, hue, saturation):
    data = bytearray(data)
    at = count = 0
    while True:
        at = data.find(KEY, at)
        if at < 0:
            return bytes(data), count
        kind, parts, animated = struct.unpack_from('<III', data, at + len(KEY))
        assert (kind, parts) == (5, 3)
        pos = at + len(KEY) + 12
        places = []
        for _ in range(3):
            places.append(pos)
            pos += 4
            if animated:
                version, keys = struct.unpack_from('<II', data, pos)
                assert keys == 0, 'animated colour'
                pos += 8
        value = max(struct.unpack_from('<f', data, p)[0] for p in places)
        for p, v in zip(places, colorsys.hsv_to_rgb(hue, saturation, value)):
            struct.pack_into('<f', data, p, v)
        count += 1
        at = pos


for name, look in COLOURS.items():
    (folder / name).mkdir(exist_ok=True)
    for file in sorted(folder.glob('*.cinematic')):
        data, count = recolour(file.read_bytes(), *look)
        assert count
        (folder / name / file.name).write_bytes(data)
        print(name, file.name, count, 'colours')
