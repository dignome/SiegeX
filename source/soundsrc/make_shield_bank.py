"""Shield Generator hum: shield-generator3.mp3 -> output/sound/sgx_shield.fev + .fsb + .soundinfo.

Event sound/sgx_shield.fev/shield/hum: 3D, loops, linear 3..14 m, category sfx.
Needs ffmpeg and numpy. FMOD's Windows tools are not needed: both files are written here in the
layout of output/sound/sgx_drain.*, which also supplies the event's settings. Every run first
rebuilds sgx_drain from its own parts and stops unless the result is identical.

usage: python make_shield_bank.py
"""
import hashlib
import os
import struct
import subprocess
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "output", "sound"))
SOURCE = "shield-generator3.mp3"
LEVEL = -41             # A-weighted dB of the wave (the first hum: -37.2); the game's volume is kHumVolume in ShieldGenerator.lua
LOWCUT = 60             # Hz; the source is nearly all rumble at 27 Hz, which speakers cannot play
STRIDE = 242            # bytes of one event


def u32(*v):
    return struct.pack("<%dI" % len(v), *v)


def text(s):
    s = s.encode() + b"\0"
    return u32(len(s)) + s


def chunk(tag, d):
    return tag + u32(len(d)) + d + (b"\0" if len(d) & 1 else b"")


def fev(template, project, group, waves, bankhash, guids, near, far, playbacks=1):
    """waves: (event name, length in ms). playbacks: how many of one event can sound at once."""
    n = len(waves)
    names = [w[0] for w in waves]
    chars = sum(len(x) + 1 for x in names)
    counts = list(struct.unpack_from("<67I", template, template.index(b"OBCT") + 8))
    for k, v in {8: n, 10: n, 13: n, 17: n, 19: len(project) + 1, 20: len(project) + 1, 22: len(group) + 1,
                 27: chars, 28: 4 * n, 30: chars + 4 * n, 32: chars + n}.items():
        counts[2 + 2 * k] = v
    at = template.index(b"LGCY") + 8
    old = template[at:at + struct.unpack_from("<I", template, at - 4)[0]]
    first = old.index(u32(16, 2))
    event = old[first:first + STRIDE]
    defs = first + 5 * STRIDE

    # old[8 + name : first]: bank flags, bank hash, 0, bank name, categories, the group with its event count
    name = text("sgx_drain")
    head = old[8 + len(name):first]
    h = head.index(name) - 12
    out = u32(24 * n, 32 * n) + text(project) + head[:h] + bankhash + head[h + 8:h + 12] + text(project)
    out += head[h + 12 + len(name):-4] + u32(n)
    for i, guid in enumerate(guids):
        e = bytearray(event)
        struct.pack_into("<I", e, 4, 2 + i)
        e[8:24] = guid
        struct.pack_into("<I", e, 44, playbacks)
        struct.pack_into("<ff", e, 56, near, far)
        struct.pack_into("<I", e, 172, i)
        out += e
    d = old.index(text("drain1.wav"))
    mark = old.rindex(u32(5, 7), defs, d)
    out += old[defs:mark] + u32(n)
    for i, (wave, ms) in enumerate(waves):
        out += u32(2 + n + i) + old[mark + 8:d] + text(wave + ".wav") + bankref(old, d, i, ms)
    out += old[-12:]                # 0, "comp"

    strings = ["", group] + names + ["/" + x for x in names]
    blob, offsets = b"", []
    for s in strings:
        offsets.append(len(blob))
        blob += s.encode() + b"\0"
    proj = b"PROJ" + chunk(b"OBCT", struct.pack("<67I", *counts)) + chunk(b"PROP", text(project)) + chunk(b"LGCY", out)
    proj += chunk(b"EPRP", u32(0)) + chunk(b"STRR", u32(len(strings), *offsets) + blob)
    proj += chunk(b"LANG", u32(1) + text("default") + u32(0))
    v = template.index(b"FMT ")
    body = b"FEV " + template[v:v + 12] + chunk(b"LIST", proj)
    return b"RIFF" + u32(len(body)) + body


def bankref(old, d, i, ms):
    """After a wave's name: bank 0, wave index, length."""
    d += len(text("drain1.wav"))
    return old[d:d + 4] + u32(i, ms)


def fsb(waves, hashes):
    """waves: (name, mono int16 samples at 48 kHz). FSB5, PCM16."""
    data, heads = b"", b""
    for _, pcm in waves:
        raw = pcm.astype("<i2").tobytes()
        heads += struct.pack("<Q", (9 << 1) | (len(data) // 32) << 7 | len(pcm) << 34)
        # each wave ends in at least 16 zero bytes and fills whole 32-byte blocks
        data += raw + bytes(-(len(raw) + 16) % 32 + 16)
    names, offsets = b"", []
    for name, _ in waves:
        offsets.append(4 * len(waves) + len(names))
        names += name.encode() + b"\0"
    table = u32(*offsets) + names
    table += bytes(-(60 + len(heads) + len(table)) % 32)
    return b"FSB5" + u32(1, len(waves), len(heads), len(table), len(data), 2) + bytes(8) + hashes + heads + table + data


def rebuilds(template, bank):
    """The old bank from its parts must come out as it is."""
    at = template.index(b"LGCY") + 8
    first = template.index(u32(16, 2), at)
    guids = [template[first + i * STRIDE + 8:first + i * STRIDE + 24] for i in range(5)]
    names = ["drain1", "drain2", "fill1", "fill2", "fill3"]
    base = 60 + 40 + struct.unpack_from("<I", bank, 16)[0]
    waves = []
    for i, name in enumerate(names):
        h = struct.unpack_from("<Q", bank, 60 + 8 * i)[0]
        waves.append((name, np.frombuffer(bank, "<i2", h >> 34, base + (h >> 7 & 0x7ffffff) * 32)))
    lengths = [(n, round(len(p) / 48)) for n, p in waves]
    a = fev(template, "sgx_drain", "sump", lengths, bank[36:44], guids, 6, 26)
    b = fsb(waves, bank[36:60])
    for new, old, what in ((a, template, "fev"), (b, bank, "fsb")):
        if new != old:
            where = next((i for i in range(min(len(new), len(old))) if new[i] != old[i]), "end")
            raise SystemExit("cannot rebuild sgx_drain.%s: %d and %d bytes, first difference at %s" % (what, len(new), len(old), where))


def prepare(x, rate=48000):
    """A clean loop: the MP3 clicks at both ends, so 10 ms go there and the last half second fades into the first."""
    x = x[rate // 100:-(rate // 100)].astype(float)
    n = rate // 2
    t = np.linspace(0, np.pi / 2, n)
    x = np.concatenate([x[-n:] * np.cos(t) + x[:n] * np.sin(t), x[n:-n]])
    # filtered as a circle, so the loop stays seamless
    spectrum, f = np.fft.rfft(x), np.fft.rfftfreq(len(x), 1 / rate)
    x = np.fft.irfft(spectrum / np.sqrt(1 + (LOWCUT / np.maximum(f, 1e-6)) ** 8), len(x))
    x *= 10 ** ((LEVEL - loudness(x, rate)) / 20)
    if np.abs(x).max() > 0.9:
        raise SystemExit("LEVEL is too high for this wave")
    return x


def loudness(x, rate=48000):
    """A-weighted level, dB below full scale."""
    p, f = np.abs(np.fft.rfft(x)) ** 2, np.fft.rfftfreq(len(x), 1 / rate) ** 2
    a = 1.2589 * 12194 ** 2 * f ** 2 / ((f + 20.6 ** 2) * np.sqrt((f + 107.7 ** 2) * (f + 737.9 ** 2)) * (f + 12194 ** 2))
    return 10 * np.log10(2 * np.sum(p * a ** 2) / len(x) ** 2)


def main():
    read = lambda n: open(os.path.join(OUT, n), "rb").read()
    template = read("sgx_drain.fev")
    rebuilds(template, read("sgx_drain.fsb"))
    print("sgx_drain rebuilt byte for byte")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", os.path.join(HERE, SOURCE), "-ac", "1", "-ar", "48000",
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = prepare(np.frombuffer(raw, "<f4"))
    pcm = np.clip(np.round(x * 32767), -32768, 32767).astype("<i2")
    seed = lambda s: hashlib.md5(("siegex shield bank " + s).encode()).digest()
    hashes = seed("bank") + seed("bank 2")[:8]
    ms = round(len(pcm) / 48)
    new = {"sgx_shield.fev": fev(template, "sgx_shield", "shield", [("hum", ms)], hashes[:8], [seed("hum")], 3, 14, 12),
           "sgx_shield.fsb": fsb([("hum", pcm)], hashes), "sgx_shield.soundinfo": b"/shield/hum\r\n-1\r\n"}
    for name, data in new.items():
        with open(os.path.join(OUT, name), "wb") as f:
            f.write(data)
        print("  %s  %d bytes" % (name, len(data)))


if __name__ == "__main__":
    main()
