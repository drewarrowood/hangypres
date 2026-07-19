"""Generate WWI trench ambient + battle SFX for Hang Ypres (stdlib only)."""
import wave, math, struct, os, random

OUT = os.path.join(os.path.dirname(__file__), "..", "godot", "audio")
os.makedirs(OUT, exist_ok=True)
SR = 22050
random.seed(1917)


def write_wav(path, samples, sr=SR):
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(v * 32767))
        w.writeframes(frames)
    print(os.path.basename(path), f"{len(samples)/sr:.2f}s")


def env_adsr(i, n, a=0.01, d=0.08, s=0.5, r=0.2):
    t = i / max(n, 1)
    if t < a:
        return t / max(a, 1e-6)
    if t < a + d:
        return 1.0 - (1.0 - s) * ((t - a) / max(d, 1e-6))
    if t < 1.0 - r:
        return s
    return s * max(0.0, (1.0 - t) / max(r, 1e-6))


def noise_burst(dur, vol=0.3, decay=10.0):
    n = int(SR * dur)
    return [(random.random() * 2 - 1) * vol * math.exp(-(i / SR) * decay) for i in range(n)]


def tone(freq, dur, vol=0.2, a=0.01, d=0.05, s=0.4, r=0.15):
    n = int(SR * dur)
    out = []
    for i in range(n):
        t = i / SR
        e = env_adsr(i, n, a, d, s, r)
        out.append(math.sin(2 * math.pi * freq * t) * e * vol)
    return out


def mix(*tracks):
    n = max(len(t) for t in tracks)
    out = [0.0] * n
    for tr in tracks:
        for i, s in enumerate(tr):
            out[i] += s
    m = max(1e-6, max(abs(x) for x in out))
    if m > 0.95:
        out = [x * 0.95 / m for x in out]
    return out


def pad(seq, n):
    if len(seq) >= n:
        return seq[:n]
    return seq + [0.0] * (n - len(seq))


# Ambient trench: distant rumbles + wind-ish noise
dur = 40.0
n = int(SR * dur)
amb = [0.0] * n
for i in range(n):
    t = i / SR
    wind = (random.random() * 2 - 1) * 0.015 * (0.6 + 0.4 * math.sin(t * 0.2))
    rumble = 0.02 * math.sin(2 * math.pi * 38 * t) * (0.5 + 0.5 * math.sin(t * 0.07))
    # occasional far shell
    if random.random() < 0.00015:
        for j in range(int(0.4 * SR)):
            if i + j < n:
                amb[i + j] += (random.random() * 2 - 1) * 0.08 * math.exp(-j / SR * 6)
    amb[i] += wind + rumble
write_wav(os.path.join(OUT, "ambient_trench.wav"), amb)

# Rifle crack
rif = mix(noise_burst(0.08, 0.55, 40), tone(1800, 0.05, 0.15, a=0.001, r=0.04))
write_wav(os.path.join(OUT, "sfx_rifle.wav"), rif)

# MG burst
mg = []
for b in range(8):
    crack = noise_burst(0.04, 0.35, 50)
    mg.extend(crack)
    mg.extend([0.0] * int(0.05 * SR))
write_wav(os.path.join(OUT, "sfx_mg.wav"), mg)

# Artillery fire (muzzle)
arty = mix(
    noise_burst(0.25, 0.5, 8),
    tone(80, 0.3, 0.25, a=0.005, r=0.2),
    tone(55, 0.35, 0.15),
)
write_wav(os.path.join(OUT, "sfx_arty.wav"), arty)

# Explosion
exp = mix(
    noise_burst(0.6, 0.7, 5),
    tone(60, 0.5, 0.3, a=0.001, r=0.4),
    tone(40, 0.7, 0.2),
    noise_burst(0.3, 0.3, 12),
)
write_wav(os.path.join(OUT, "sfx_explosion.wav"), exp)

# Officer whistle
wh = []
for i in range(int(0.35 * SR)):
    t = i / SR
    f = 2200 + 400 * math.sin(t * 30)
    wh.append(math.sin(2 * math.pi * f * t) * 0.25 * math.exp(-t * 2))
write_wav(os.path.join(OUT, "sfx_whistle.wav"), wh)

# Tank rumble
tk = []
for i in range(int(0.5 * SR)):
    t = i / SR
    tk.append(
        (0.15 * math.sin(2 * math.pi * 45 * t) + 0.08 * math.sin(2 * math.pi * 90 * t)
         + (random.random() * 2 - 1) * 0.05) * env_adsr(i, int(0.5 * SR), 0.05, 0.1, 0.7, 0.2)
    )
write_wav(os.path.join(OUT, "sfx_tank.wav"), tk)

# Biplane drone + buzz
pl = []
for i in range(int(0.8 * SR)):
    t = i / SR
    pl.append(
        (0.12 * math.sin(2 * math.pi * 120 * t) + 0.06 * math.sin(2 * math.pi * 240 * t)
         + (random.random() * 2 - 1) * 0.03) * (0.5 + 0.5 * math.sin(t * 8))
    )
write_wav(os.path.join(OUT, "sfx_plane.wav"), pl)

# Gas hiss
gas = []
for i in range(int(1.2 * SR)):
    t = i / SR
    gas.append((random.random() * 2 - 1) * 0.12 * (0.3 + 0.7 * min(1.0, t * 2)) * math.exp(-t * 0.6))
write_wav(os.path.join(OUT, "sfx_gas.wav"), gas)

# Whoosh
whs = []
for i in range(int(0.25 * SR)):
    t = i / SR
    whs.append((random.random() * 2 - 1) * 0.2 * math.sin(math.pi * t / 0.25) * math.exp(-t * 3))
write_wav(os.path.join(OUT, "sfx_whoosh.wav"), whs)

# Victory fanfare-ish
vic = mix(tone(392, 0.25, 0.2), pad(tone(523, 0.3, 0.18), int(0.15 * SR)), pad(tone(659, 0.45, 0.16), int(0.35 * SR)))
write_wav(os.path.join(OUT, "sfx_victory.wav"), vic)

# UI click
ui = noise_burst(0.04, 0.2, 60)
write_wav(os.path.join(OUT, "sfx_ui.wav"), ui)

# Scream / shout
scr = mix(tone(420, 0.2, 0.15), noise_burst(0.25, 0.2, 8))
write_wav(os.path.join(OUT, "sfx_scream.wav"), scr)
sh = mix(tone(280, 0.15, 0.18), noise_burst(0.12, 0.15, 15))
write_wav(os.path.join(OUT, "sfx_shout.wav"), sh)

print("Done ->", OUT)
