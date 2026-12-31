"""The announcements without the chime, and those of the old Siege mods -> output/sound/sgx_doors.fev + .fsb + .soundinfo.

Events sound/sgx_doors.fev/doors/...: voice1_front, voice1_siege, voice1_sudden and the same with voice2
(announcer/*.wav, made by make_announcer_voice.py: two voices with the echo of the old lines), classic_front, classic_siege, classic_sudden (SiegePlusPlus,
Workshop 876735654: sound/siegeroom, from original_siege/, only CLASSIC_DB louder: they are 13 dB under the other lines). All 2D one-shots, category sfx.
siege345 itself has the lines with the chime. Which set is played: "announcer" in SiegeX.json.
Needs numpy. FMOD's Windows tools are not needed: the layout is that of siege345.*. Every run first rebuilds siege345
from its own parts and stops unless the result is identical.

usage: python make_door_bank.py
"""
import hashlib, os, struct, sys, wave
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "output", "sound"))
CLASSIC_DB = 13
STRIDE = 242            # bytes of one event
RATES = {8: 44100, 9: 48000}
u32 = lambda *v: struct.pack("<%dI" % len(v), *v)
text = lambda s: u32(len(s) + 1) + s.encode() + b"\0"
chunk = lambda tag, d: tag + u32(len(d)) + d + (b"\0" if len(d) & 1 else b"")
read = lambda p: open(p, "rb").read()

def waves_of(bank):
    """name -> (int16 samples, rate, channels), in the bank's order. Stereo is left, right, left, right..."""
    n, heads, table = struct.unpack_from("<3I", bank, 8); out = {}
    if bank[:4] != b"FSB5" or struct.unpack_from("<I", bank, 24)[0] != 2: raise SystemExit("not an FSB5 bank of PCM16")
    names = bank[60+heads:60+heads+table]; at = 60
    for i in range(n):
        h = struct.unpack_from("<Q", bank, at)[0]; at += 8
        channels = (h >> 5 & 3) + 1
        if h & 1 or channels > 2: raise SystemExit("not a plain mono or stereo wave")
        o = struct.unpack_from("<I", names, 4*i)[0]
        out[names[o:names.index(b"\0", o)].decode()] = (np.frombuffer(bank, "<i2", (h >> 34)*channels, 60+heads+table + (h >> 7 & 0x7ffffff)*32), RATES[h >> 1 & 15], channels)
    return out

def fsb(waves, tail):
    data = heads = names = b""; offsets = []
    for name, (pcm, rate, channels) in waves.items():
        raw = pcm.astype("<i2").tobytes()
        heads += struct.pack("<Q", {v: k for k, v in RATES.items()}[rate] << 1 | channels - 1 << 5 | len(data)//32 << 7 | len(pcm)//channels << 34)
        data += raw + bytes(-(len(raw) + 16) % 32 + 16)
        offsets.append(4*len(waves) + len(names)); names += name.encode() + b"\0"
    table = u32(*offsets) + names
    table += bytes(-(60 + len(heads) + len(table)) % 32)
    return b"FSB5" + u32(1, len(waves), len(heads), len(table), len(data), 2) + tail + heads + table + data

def fev(old_file, project, group, events, bankhash):
    """events: (event name, wave name, index of the wave in the bank, ms, the old event's index it is modelled on, guid)."""
    n = len(events); names = [e[0] for e in events]; chars = sum(len(x) + 1 for x in names)
    counts = list(struct.unpack_from("<67I", old_file, old_file.index(b"OBCT") + 8))
    for k, v in {8: n, 10: n, 13: n, 17: n, 19: len(project)+1, 20: len(project)+1, 22: len(group)+1, 27: chars, 28: 4*n, 30: chars+4*n, 32: chars+n}.items(): counts[2+2*k] = v
    at = old_file.index(b"LGCY") + 8; old = old_file[at:at + struct.unpack_from("<I", old_file, at-4)[0]]
    first = old.index(u32(16, 2)); defs = first + 5*STRIDE; name = text("siege345")
    head = old[8+len(name):first]; h = head.index(name) - 12
    out = u32(24*n, 32*n) + text(project) + head[:h] + bankhash + head[h+8:h+12] + text(project) + head[h+12+len(name):-4] + u32(n)
    for i, (_, _, _, _, like, guid) in enumerate(events):
        e = bytearray(old[first+like*STRIDE:first+(like+1)*STRIDE])
        struct.pack_into("<I", e, 4, 2+i); e[8:24] = guid or e[8:24]; struct.pack_into("<I", e, 172, i); out += e
    d = old.index(text("front_door_open.wav")); mark = old.rindex(u32(5, 7), defs, d)
    out += old[defs:mark] + u32(n); after = d + len(text("front_door_open.wav"))
    for i, (_, wav, index, ms, _, _) in enumerate(events):
        out += u32(2+n+i) + old[mark+8:d] + text(wav + ".wav") + old[after:after+4] + u32(index, ms)
    out += old[-12:]
    blob, offsets = b"", []
    for s in ["", group] + names + ["/" + x for x in names]: offsets.append(len(blob)); blob += s.encode() + b"\0"
    proj = (b"PROJ" + chunk(b"OBCT", struct.pack("<67I", *counts)) + chunk(b"PROP", text(project)) + chunk(b"LGCY", out)
            + chunk(b"EPRP", u32(0)) + chunk(b"STRR", u32(len(offsets), *offsets) + blob) + chunk(b"LANG", u32(1) + text("default") + u32(0)))
    v = old_file.index(b"FMT "); body = b"FEV " + old_file[v:v+12] + chunk(b"LIST", proj)
    return b"RIFF" + u32(len(body)) + body

def main():
    T, K = read(os.path.join(OUT, "siege345.fev")), read(os.path.join(OUT, "siege345.fsb")); have = waves_of(K); order = list(have)
    ms = lambda w: len(w[0])//w[2]*1000//w[1]
    lines = ["front_door_open", "siege_door_open", "sudden_death"]
    same = fev(T, "siege345", "siege", [(x, x, order.index(x), ms(have[x]), i, None) for i, x in enumerate(lines + ["drone_takeoff", "drone_fly"])], K[36:44])
    for new, old, what in ((same, T, "fev"), (fsb(have, K[28:60]), K, "fsb")):
        if new != old: raise SystemExit("cannot rebuild siege345.%s: %d and %d bytes, first difference at %s" % (what, len(new), len(old), next((i for i in range(min(len(new), len(old))) if new[i] != old[i]), "end")))
    classic = waves_of(read(os.path.join(HERE, "original_siege", "siegeroom_bank02.fsb"))); waves = {}
    for name in [v + "_" + key for v in ("voice1", "voice2") for key in ("front", "siege", "sudden")]:
        with wave.open(os.path.join(HERE, "announcer", name + ".wav")) as w:
            if (w.getnchannels(), w.getsampwidth()) != (1, 2): raise SystemExit(name + ".wav: mono, 16 bit")
            waves[name] = (np.frombuffer(w.readframes(w.getnframes()), "<i2"), w.getframerate(), 1)
    for key, name in (("front", "front"), ("siege", "siege"), ("sudden", "SD")): x, rate, channels = classic[name]; x = np.round(x*10**(CLASSIC_DB/20)); assert abs(x).max() < 32767, "CLASSIC_DB is too high"; waves["classic_" + key] = (x.astype("<i2"), rate, channels)
    raw = b"".join(w[0].tobytes() for w in waves.values()); tail = K[28:36] + hashlib.sha256(raw).digest()[:24]
    guid = lambda x: hashlib.md5(("sgx_doors/" + x).encode()).digest()
    files = {".fev": fev(T, "sgx_doors", "doors", [(x, x, i, ms(w), 0, guid(x)) for i, (x, w) in enumerate(waves.items())], tail[8:16]), ".fsb": fsb(waves, tail),
             ".soundinfo": b"".join(b"/doors/%s\r\n%d\r\n" % (x.encode(), ms(w)) for x, w in waves.items())}
    for ext, d in files.items():
        with open(os.path.join(OUT, "sgx_doors" + ext), "wb") as f: f.write(d)
        print("sgx_doors%s  %d bytes" % (ext, len(d)))
    if len(sys.argv) > 1:           # a folder for WAV files of all, to listen to
        for name, (x, rate, channels) in {**{"chime_" + k: have[n] for k, n in zip(("front", "siege", "sudden"), lines)}, **waves}.items():
            with wave.open(os.path.join(sys.argv[1], name + ".wav"), "wb") as w: w.setnchannels(channels); w.setsampwidth(2); w.setframerate(rate); w.writeframes(x.tobytes())
            y = x/32768.; print("  %-15s %.2f s  %d Hz  peak %.1f  rms of loud part %.1f dB" % (name, len(x)/channels/rate, rate, 20*np.log10(abs(y).max()), 20*np.log10(np.sqrt(np.mean(y[abs(y) > .02]**2)))))

if __name__ == "__main__": main()
