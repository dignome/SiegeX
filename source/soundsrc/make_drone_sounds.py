"""Drone sounds, third round: four propellers, each at its own slightly wandering speed.

Each propeller gives a buzz at its blade rate with many overtones, a weaker one at its shaft rate
(no propeller is perfectly even), air noise chopped by the blades, and a faint motor whine.
Writes drone_takeoff.wav and drone_fly.wav (a seamless loop) here, and puts them in place of the old
ones in output/sound/siege345.fev + .fsb; the other sounds in there stay byte for byte. Needs numpy;
FMOD's Windows tools are not needed.

usage: python make_drone_sounds.py
"""
import os, re, struct, wave
import numpy as np
SR = 44100
LOOP, TAKE = 6.0, 1.9           # seconds
AFTER, SWELL = 1.1, 0.6         # droneFlyAfter, droneFlySwell: the loop comes in over these

# blade: blade rate Hz; spread: how far apart the four are; tilt: overtone fall-off; top: Hz where
# overtones fade; shaft, air, whine: strength of each part; order: motor whine per blade rate
QUAD = dict(blade=205, spread=.045, tilt=1.05, top=2600, shaft=.22, air=.55, airband=(500, 5200), whine=.035, order=7, spool=.33, low=90)
LEVEL = -23     # A-weighted dB of the waves; how loud the game plays them: droneFlyVolume, droneTakeoffVolume

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "output", "sound"))


def circ_noise(n, lo, hi, rng):
    f = np.fft.rfftfreq(n, 1/SR)
    s = np.fft.rfft(rng.standard_normal(n))
    s *= 1/np.sqrt(1 + (lo/np.maximum(f, 1))**4) / np.sqrt(1 + (f/hi)**4) / np.sqrt(np.maximum(f, 50))
    x = np.fft.irfft(s, n); return x/x.std()

def wander(n, amount, rng, top=3.0):
    """Slow random drift that closes over n samples."""
    t = np.arange(n)/n; length = n/SR; x = np.zeros(n)
    for k in range(1, int(top*length)+1):
        x += np.sin(2*np.pi*(k*t + rng.random()))/np.sqrt(k)
    return amount*x/x.std()

def render(p, speed, rng, closed):
    """speed: the motors' speed over time, 1 = flying."""
    n = len(speed); out = np.zeros(n)
    for r, off in enumerate((-1.0, -.35, .3, 1.0)):
        rate = p['blade']*(1 + off*p['spread'])*speed*(1 + wander(n, .0045, rng))
        turns = np.cumsum(rate)/SR
        if closed:                                          # whole number of turns of the shaft
            want = 2*round(turns[-1]/2); turns *= want/turns[-1]
        ph = 2*np.pi*turns
        x = np.zeros(n); fmean = p['blade']
        for h in range(1, int(5000/fmean)):
            f = rate*h
            x += h**-p['tilt'] / (1 + (f/p['top'])**2) * np.sin(h*ph + rng.random()*6.283)
        for h in (1, 3, 5, 7):                              # shaft rate: half the blade rate
            x += p['shaft']*h**-.6*np.sin(h*ph/2 + rng.random()*6.283)
        chop = (.5 + .5*np.cos(ph + rng.random()*6.283))**2
        x += p['air']*circ_noise(n, *p['airband'], rng)*(.35 + 1.1*chop)*np.minimum(speed, 1.2)
        for h, a in ((1, 1), (2, .3)):
            x += p['whine']*a*np.sin(h*p['order']*ph + 1.5*np.sin(ph/2))
        out += x*(1 + wander(n, .06, rng, 5))*speed**2
    f = np.fft.rfftfreq(n if closed else 2*n, 1/SR)         # low cut and gentle top, no phase shift
    m = len(out); s = np.fft.rfft(out, m if closed else 2*m)
    s *= 1/np.sqrt(1 + (p['low']/np.maximum(f, 1e-6))**6)/np.sqrt(1 + (f/6500)**4)
    return np.fft.irfft(s, m if closed else 2*m)[:m]

def aweight(x):
    f = np.fft.rfftfreq(len(x), 1/SR)**2
    a = 12194**2*f*f/((f+20.6**2)*np.sqrt((f+107.7**2)*(f+737.9**2))*(f+12194**2))*1.259
    return 10*np.log10(np.mean(np.fft.irfft(np.fft.rfft(x)*a, len(x))**2))

def bank(new, rate=SR):
    """new: wave name -> int16 samples at the given rate (44100 or 48000). Every other wave is copied as it is."""
    fsb, fev = (open(os.path.join(OUT, "siege345" + e), "rb").read() for e in (".fsb", ".fev"))
    version, n, heads, table, size, mode = struct.unpack_from("<6I", fsb, 4)
    if fsb[:4] != b"FSB5" or (version, mode, heads) != (1, 2, 8*n) or len(fsb) != 60 + heads + table + size:
        raise SystemExit("siege345.fsb is not laid out as expected")
    names = fsb[60+heads:60+heads+table]; base = 60 + heads + table
    fev = bytearray(fev); head = data = b""; done = set()
    for i in range(n):
        at = struct.unpack_from("<I", names, 4*i)[0]
        name = names[at:names.index(b"\0", at)].decode()
        h = struct.unpack_from("<Q", fsb, 60 + 8*i)[0]
        if h & 1 or h >> 5 & 3:
            raise SystemExit(name + ": not a plain mono wave")
        if name in new:
            raw, freq, count = new[name].astype("<i2").tobytes(), {44100: 8, 48000: 9}[rate], len(new[name])
            tag = name.encode() + b".wav\0"
            if fev.count(tag) != 1:
                raise SystemExit(name + " is not once in siege345.fev")
            ms = fev.index(tag) + len(tag) + 8                              # after bank and wave index
            old = round((h >> 34)/{8: 44.1, 9: 48}[h >> 1 & 15])
            if abs(struct.unpack_from("<I", fev, ms)[0] - old) > 1:
                raise SystemExit(name + ": its length is not where it should be in siege345.fev")
            struct.pack_into("<I", fev, ms, round(count/rate*1000)); done.add(name)
        else:
            freq, count = h >> 1 & 15, h >> 34
            start = base + (h >> 7 & 0x7ffffff)*32; raw = fsb[start:start + 2*count]
        head += struct.pack("<Q", freq << 1 | (len(data)//32) << 7 | count << 34)
        data += raw + bytes(-(len(raw) + 16) % 32 + 16)
    if done != set(new):
        raise SystemExit("not in the bank: %s" % (set(new) - done))
    return bytes(fev), fsb[:20] + struct.pack("<I", len(data)) + fsb[24:60] + head + names + data


def main():
    p = QUAD; rng = np.random.default_rng(12)
    fly = render(p, np.ones(int(LOOP*SR)), rng, True)
    t = np.arange(int(TAKE*SR))/SR
    s = 1/(1 + np.exp(-(t - .42)/(p['spool']*.33)))         # the motors catch, run up...
    s = (s - s[0])/(1 - s[0])
    s *= 1 + .10*np.exp(-((t - 1.0)/.22)**2)                # ...and push a little to lift off
    take = render(p, np.maximum(s, .02), rng, False)
    gain = 10**((LEVEL - aweight(fly))/20); fly *= gain; take *= gain
    k = np.clip((t - AFTER)/SWELL, 0, 1)
    take *= np.sqrt(1 - k*k)*np.clip(t/.03, 0, 1)           # leaves as the loop comes in
    pcm = lambda x: np.clip(np.round(x*32767), -32768, 32767).astype("<i2")
    waves = {"drone_takeoff": pcm(take), "drone_fly": pcm(fly)}
    fev, fsb = bank(waves)
    for name, x in waves.items():
        with wave.open(os.path.join(HERE, name + ".wav"), "wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(x.tobytes())
    info = open(os.path.join(OUT, "siege345.soundinfo"), "rb").read()
    info, n = re.subn(rb"(/siege/drone_takeoff\r\n)\d+", lambda m: m[1] + b"%d" % round(TAKE*1000), info)
    if n != 1: raise SystemExit("drone_takeoff is not in siege345.soundinfo")
    for ext, d in ((".fev", fev), (".fsb", fsb), (".soundinfo", info)):
        with open(os.path.join(OUT, "siege345" + ext), "wb") as f: f.write(d)
        print("siege345%s  %d bytes" % (ext, len(d)))


if __name__ == "__main__":
    main()
