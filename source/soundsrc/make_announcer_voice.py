"""The announcer's voices, with the tone and echo of the classic lines.

voice1: siege345's recordings without the chime, lowered. voice2: announcer/isabella_*.wav, not lowered (Kokoro's
bf_isabella, British, speed 1.0, the same words).
Writes announcer/voice1_front.wav, voice1_siege.wav, voice1_sudden.wav and the same for voice2 (48 kHz mono); make_door_bank.py puts them in the bank.
Measured on the classic lines (original_siege/): the voice comes back after 500, 1250 and 1500 ms at 0.475, 0.243 and
0.097, the same in all three. Taken back out (undo), its pitch is about 175 Hz where voice1's is 200, and its throat about
8 % longer (formants). The tone is what is left of the difference in spectrum, at most 7 dB, nothing added over 9 kHz.
Praat's lowering has some chance in it: voice1 comes out a little different each run, so only run this to change something.
Needs numpy, scipy, praat-parselmouth and ffmpeg.

usage: python make_announcer_voice.py
"""
import os, subprocess, wave
import numpy as np, parselmouth
from parselmouth.praat import call
from scipy import signal
from make_door_bank import HERE, OUT, read, waves_of
R = 48000
PITCH, THROAT = .87, .92
TAPS = ((.5, .475), (1.25, .243), (1.5, .097))
LOUD, PEAK = -18, .89           # LUFS over the three lines, and the limiter
LINES = {"front": ("front_door_open", "front", 1.35), "siege": ("siege_door_open", "siege", 1.6), "sudden": ("sudden_death", "SD", 1.45)}     # ours, the classic, where its dry voice ends (s)

def undo(m):
    v = m.copy(); D = R//4
    for k in range(0, len(m), D):
        for d, g in TAPS:
            i = k - int(d*R)
            if i >= 0: n = len(v[k:k+D]); v[k:k+D] -= g*v[i:i+n]
    return v

def echo(x):
    y = np.zeros(len(x) + int(TAPS[-1][0]*R)); y[:len(x)] += x
    for d, g in TAPS: i = int(d*R); y[i:i+len(x)] += g*x
    return y

def lower(x):
    s = parselmouth.Sound(np.pad(x, 2400), R); f = s.to_pitch(.005, 75, 500).selected_array["frequency"]
    return call(s, "Change gender", 75, 500, THROAT, np.median(f[f > 0])*PITCH, 1.0, 1.0).values[0][2400:2400+len(x)]

def tone(ours, theirs):
    f, a = signal.welch(theirs, R, nperseg=2048); _, b = signal.welch(ours, R, nperseg=2048)
    d, o = 10*np.log10(a/b), np.log2(np.maximum(f, 20))
    s = np.array([np.average(d[1:], weights=np.exp(-.5*((o[1:] - c)/.33)**2)/np.maximum(f[1:], 50)) for c in o])
    s = np.clip(s - s[(f > 200) & (f < 4000)].mean(), -7, 7); s[f > 9000] = np.minimum(s[f > 9000], 0)
    return signal.firwin2(1025, f/(R/2), 10**(s/20))

def ffmpeg(x, *args):
    raw = x.astype("<f4").tobytes()
    return subprocess.run(["ffmpeg", "-hide_banner", "-f", "f32le", "-ar", str(R), "-ac", "1", "-i", "-", *args], input=raw, capture_output=True, check=True)

def main():
    have, classic = waves_of(read(os.path.join(OUT, "siege345.fsb"))), waves_of(read(os.path.join(HERE, "original_siege", "siegeroom_bank02.fsb")))
    low, high, dry = {}, {}, []
    for key, (ours, theirs, end) in LINES.items():
        x = have[ours][0]; loud = np.flatnonzero(x); low[key] = lower(x[loud[int(np.diff(loud).argmax()) + 1]:]/32768)
        with wave.open(os.path.join(HERE, "announcer", "isabella_%s.wav" % key)) as w: high[key] = np.frombuffer(w.readframes(w.getnframes()), "<i2")/32768
        m, rate, channels = classic[theirs]; m = m.reshape(-1, channels).mean(1)/32768
        if rate != R: m = signal.resample_poly(m, R//300, rate//300)
        dry.append(undo(m)[:int(end*R)])
    build("voice1", low, np.concatenate(dry)); build("voice2", high, np.concatenate(dry))

def build(name, voice, dry):
    h = tone(np.concatenate(list(voice.values())), dry); fade = np.linspace(0, 1, R//100); done = {}
    for key, x in voice.items():
        x = signal.fftconvolve(x, h)[512:512+len(x)]; x[:len(fade)] *= fade; x[-len(fade):] *= fade[::-1]
        y = echo(x); done[key] = y/abs(y).max()*.7
    said = ffmpeg(np.concatenate(list(done.values())), "-af", "ebur128", "-f", "null", "-").stderr.decode()
    gain = LOUD - float([l for l in said.splitlines() if l.strip().startswith("I:")][-1].split()[1])
    for key, y in done.items():
        z = np.frombuffer(ffmpeg(y, "-af", "volume=%.2fdB,alimiter=limit=%g:level=false" % (gain, PEAK), "-ar", str(R), "-f", "s16le", "-").stdout, "<i2")
        with wave.open(os.path.join(HERE, "announcer", "%s_%s.wav" % (name, key)), "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes(z.tobytes())
        print("%s_%s.wav  %.2f s  peak %.2f  gain %.1f dB" % (name, key, len(z)/R, abs(z.astype(int)).max()/32768, gain))

if __name__ == "__main__": main()
