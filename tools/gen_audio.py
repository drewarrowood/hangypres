"""WWI trench audio for Hang Ypres — layered SFX + formant speech cries (stdlib only)."""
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


def noise(dur, vol=0.3, decay=0.0, band=None):
    n = int(SR * dur)
    out = []
    prev = 0.0
    for i in range(n):
        x = random.random() * 2 - 1
        if band == "brown":
            prev = (prev + 0.02 * x) / 1.02
            x = prev * 3.5
        elif band == "pink":
            prev = 0.98 * prev + 0.02 * x
            x = prev * 2.5
        e = math.exp(-(i / SR) * decay) if decay > 0 else 1.0
        out.append(x * vol * e)
    return out


def tone(freq, dur, vol=0.2, a=0.01, d=0.05, s=0.4, r=0.15, harm=()):
    n = int(SR * dur)
    out = []
    for i in range(n):
        t = i / SR
        e = env_adsr(i, n, a, d, s, r)
        v = math.sin(2 * math.pi * freq * t)
        for h, amp in harm:
            v += amp * math.sin(2 * math.pi * freq * h * t)
        out.append(v * e * vol)
    return out


def mix(*tracks):
    n = max((len(t) for t in tracks), default=0)
    out = [0.0] * n
    for tr in tracks:
        for i, s in enumerate(tr):
            out[i] += s
    m = max(1e-6, max(abs(x) for x in out) if out else 1.0)
    if m > 0.95:
        out = [x * 0.95 / m for x in out]
    return out


def pad(seq, start_sec):
    z = [0.0] * int(SR * start_sec)
    return z + list(seq)


def softclip(seq, amt=0.85):
    return [math.tanh(s * amt) for s in seq]


# --- Formant speech (short war-cries) ---
# Approximate formants F1,F2,F3 for vowels
VOWELS = {
    "a": (700, 1200, 2500),
    "e": (500, 1800, 2500),
    "i": (300, 2300, 3000),
    "o": (500, 900, 2400),
    "u": (350, 700, 2200),
    "ah": (650, 1100, 2600),
    "eh": (550, 1600, 2500),
    "oh": (450, 800, 2300),
    "ay": (450, 1900, 2600),
}


def formant_vowel(vowel, dur, f0=120.0, vol=0.22):
    f1, f2, f3 = VOWELS.get(vowel, VOWELS["a"])
    n = int(SR * dur)
    out = []
    for i in range(n):
        t = i / SR
        # buzz source
        phase = 2 * math.pi * f0 * t
        src = 0.5 * math.sin(phase) + 0.25 * math.sin(2 * phase) + 0.12 * math.sin(3 * phase)
        src += (random.random() * 2 - 1) * 0.04
        # crude formant resonances via AM of band sines
        y = (
            0.55 * math.sin(2 * math.pi * f1 * t) * src
            + 0.35 * math.sin(2 * math.pi * f2 * t) * src
            + 0.18 * math.sin(2 * math.pi * f3 * t) * src
        )
        # envelope with slight open/close
        e = env_adsr(i, n, 0.04, 0.08, 0.75, 0.12)
        trem = 1.0 + 0.06 * math.sin(2 * math.pi * 5.5 * t)
        out.append(y * e * vol * trem)
    return softclip(out, 1.1)


def consonant_burst(kind="k", dur=0.04, vol=0.2):
    if kind in ("k", "t", "p"):
        return noise(dur, vol, decay=40, band=None)
    if kind in ("s", "sh"):
        return noise(dur * 2.5, vol * 0.7, decay=8, band="pink")
    if kind in ("g", "d", "b"):
        return mix(noise(dur, vol * 0.8, 35), tone(120, dur, vol * 0.3, a=0.001, r=0.05))
    if kind == "f":
        return noise(dur * 1.5, vol * 0.5, 12, "pink")
    if kind == "m" or kind == "n":
        return tone(140, dur * 1.2, vol * 0.35, a=0.02, r=0.05, harm=((2, 0.3),))
    return noise(dur, vol * 0.5, 20)


def speak_syllables(pattern, f0=120.0, pace=1.0):
    """pattern: list of ('C'|'V', symbol) e.g. [('C','g'),('V','a'),('C','s')]"""
    parts = []
    for kind, sym in pattern:
        if kind == "V":
            parts.append(formant_vowel(sym, 0.11 * pace, f0=f0, vol=0.24))
        else:
            parts.append(consonant_burst(sym, 0.035 * pace, 0.18))
        parts.append([0.0] * int(0.012 * SR * pace))
    # join
    out = []
    for p in parts:
        out.extend(p)
    return softclip(out)


# Phrase bank → phonetic-ish patterns
ALLIES_SPEECH = {
    "over_top": ([("C", "oh"), ("V", "oh"), ("C", "v"), ("V", "ah"), ("C", "t"), ("V", "o"), ("C", "p")], 125),
    "gas_gas": ([("C", "g"), ("V", "a"), ("C", "s"), ("C", "g"), ("V", "a"), ("C", "s")], 140),
    "keep_moving": ([("C", "k"), ("V", "ee"), ("C", "p"), ("C", "m"), ("V", "oo"), ("C", "v")], 118),
    "fix_bayonets": ([("C", "f"), ("V", "i"), ("C", "k"), ("C", "s"), ("C", "b"), ("V", "ay")], 122),
    "come_on": ([("C", "k"), ("V", "ah"), ("C", "m"), ("V", "o"), ("C", "n")], 130),
    "hold_line": ([("C", "h"), ("V", "oh"), ("C", "l"), ("C", "d"), ("C", "l"), ("V", "ay")], 115),
    "stretcher": ([("C", "s"), ("C", "t"), ("C", "r"), ("V", "e"), ("C", "ch")], 128),
    "charge": ([("C", "ch"), ("V", "ah"), ("C", "r"), ("C", "j")], 135),
}
GERMAN_SPEECH = {
    "feuer": ([("C", "f"), ("V", "oy"), ("V", "ah")], 110),
    "vorwarts": ([("C", "f"), ("V", "o"), ("C", "r"), ("C", "v"), ("V", "ah")], 108),
    "gasangriff": ([("C", "g"), ("V", "a"), ("C", "s"), ("V", "a"), ("C", "n")], 112),
    "halten": ([("C", "h"), ("V", "a"), ("C", "l"), ("C", "t"), ("V", "e")], 105),
    "deckung": ([("C", "d"), ("V", "e"), ("C", "k"), ("V", "u"), ("C", "ng")], 108),
    "feuer_frei": ([("C", "f"), ("V", "oy"), ("C", "f"), ("C", "r"), ("V", "ay")], 115),
    "granat": ([("C", "g"), ("C", "r"), ("V", "a"), ("C", "n"), ("V", "a")], 110),
    "angriff": ([("C", "a"), ("C", "n"), ("C", "g"), ("C", "r"), ("V", "i")], 112),
}
# map missing vowels
for k in list(VOWELS.keys()):
    pass
VOWELS["ee"] = VOWELS["i"]
VOWELS["oo"] = VOWELS["u"]
VOWELS["oy"] = (450, 900, 2200)
VOWELS["ch"] = VOWELS["e"]
VOWELS["ng"] = (400, 800, 1800)
VOWELS["j"] = VOWELS["i"]
VOWELS["v"] = VOWELS["u"]
VOWELS["l"] = (400, 1200, 2400)
VOWELS["r"] = (500, 1300, 1600)
VOWELS["h"] = (600, 1400, 2400)


def gen_speech_bank():
    for name, (pat, f0) in ALLIES_SPEECH.items():
        # fix symbols to known
        clean = []
        for k, s in pat:
            if k == "V" and s not in VOWELS:
                s = "a"
            if k == "C" and s in VOWELS:
                # treat as vowel burst
                clean.append(("V", s))
            else:
                clean.append((k, s))
        write_wav(os.path.join(OUT, f"speech_allies_{name}.wav"), speak_syllables(clean, f0=f0, pace=1.0))
    for name, (pat, f0) in GERMAN_SPEECH.items():
        clean = []
        for k, s in pat:
            if k == "V" and s not in VOWELS:
                s = "a"
            clean.append((k, s))
        write_wav(os.path.join(OUT, f"speech_german_{name}.wav"), speak_syllables(clean, f0=f0, pace=0.95))


# generic shout formants
def gen_shouts():
    for i, (f0, vow) in enumerate([(100, "a"), (130, "eh"), (90, "oh"), (150, "ay"), (110, "ah")]):
        s = formant_vowel(vow, 0.28, f0=f0, vol=0.28)
        s = mix(s, noise(0.28, 0.04, 6, "pink"))
        write_wav(os.path.join(OUT, f"sfx_shout_{i}.wav"), s)
    # scream
    scr = formant_vowel("ee", 0.4, f0=220, vol=0.2)
    scr = mix(scr, formant_vowel("a", 0.35, f0=180, vol=0.15), noise(0.4, 0.08, 5))
    write_wav(os.path.join(OUT, "sfx_scream.wav"), scr)
    # base shout
    write_wav(os.path.join(OUT, "sfx_shout.wav"), formant_vowel("ah", 0.22, f0=125, vol=0.26))


# --- Combat SFX ---
def gen_combat():
    # Rifle — sharp crack + body
    rif = mix(
        noise(0.045, 0.7, 55),
        tone(2200, 0.04, 0.2, a=0.001, r=0.03),
        tone(180, 0.08, 0.25, a=0.001, r=0.06, harm=((2, 0.3),)),
        pad(noise(0.12, 0.15, 18, "brown"), 0.02),
    )
    write_wav(os.path.join(OUT, "sfx_rifle.wav"), softclip(rif))

    # MG burst 10 rounds
    mg = []
    for b in range(10):
        crack = mix(noise(0.03, 0.45, 60), tone(1600, 0.025, 0.12, a=0.001, r=0.02))
        mg.extend(crack)
        mg.extend([0.0] * int(0.045 * SR))
    mg = mix(mg, pad(noise(0.55, 0.06, 4, "brown"), 0.0))
    write_wav(os.path.join(OUT, "sfx_mg.wav"), softclip(mg))

    # Artillery muzzle
    arty = mix(
        noise(0.18, 0.55, 10, "brown"),
        tone(70, 0.35, 0.35, a=0.005, r=0.25, harm=((2, 0.4), (3, 0.15))),
        tone(45, 0.4, 0.2),
        pad(noise(0.5, 0.2, 6, "pink"), 0.05),
    )
    write_wav(os.path.join(OUT, "sfx_arty.wav"), softclip(arty))

    # Explosion layered
    exp = mix(
        noise(0.15, 0.85, 12),
        noise(0.7, 0.45, 4, "brown"),
        tone(55, 0.6, 0.4, a=0.001, r=0.45),
        tone(35, 0.9, 0.25),
        pad(noise(0.4, 0.2, 8, "pink"), 0.08),
        pad(tone(90, 0.2, 0.15), 0.05),
    )
    write_wav(os.path.join(OUT, "sfx_explosion.wav"), softclip(exp))

    # Distant shell
    dist = mix(
        pad(noise(0.5, 0.25, 5, "brown"), 0.0),
        tone(60, 0.55, 0.18, a=0.02, r=0.3),
        noise(0.2, 0.15, 15),
    )
    write_wav(os.path.join(OUT, "sfx_shell_far.wav"), softclip(dist, 0.7))

    # Whistle — two-tone officer
    wh = []
    for i in range(int(0.42 * SR)):
        t = i / SR
        f = 2100 + 500 * math.sin(t * 22) + (300 if 0.12 < t < 0.28 else 0)
        e = 1.0 if t < 0.35 else max(0, 1 - (t - 0.35) / 0.07)
        wh.append(math.sin(2 * math.pi * f * t) * 0.28 * e)
    write_wav(os.path.join(OUT, "sfx_whistle.wav"), wh)

    # Tank rumble + clank
    tk = []
    for i in range(int(0.7 * SR)):
        t = i / SR
        e = env_adsr(i, int(0.7 * SR), 0.05, 0.1, 0.75, 0.15)
        v = 0.18 * math.sin(2 * math.pi * 42 * t)
        v += 0.1 * math.sin(2 * math.pi * 84 * t)
        v += 0.05 * math.sin(2 * math.pi * 126 * t)
        v += (random.random() * 2 - 1) * 0.06
        if int(t * 8) % 2 == 0:
            v += (random.random() * 2 - 1) * 0.04  # track clank grit
        tk.append(v * e)
    write_wav(os.path.join(OUT, "sfx_tank.wav"), softclip(tk))

    # Biplane: engine pulse + prop buzz
    pl = []
    for i in range(int(1.0 * SR)):
        t = i / SR
        eng = 0.14 * math.sin(2 * math.pi * 95 * t) * (1 + 0.3 * math.sin(2 * math.pi * 12 * t))
        prop = 0.08 * math.sin(2 * math.pi * 280 * t)
        buzz = (random.random() * 2 - 1) * 0.035
        wind = (random.random() * 2 - 1) * 0.02 * math.sin(t * 3)
        pl.append(eng + prop + buzz + wind)
    write_wav(os.path.join(OUT, "sfx_plane.wav"), softclip(pl, 0.9))

    # Gas hiss
    gas = []
    for i in range(int(1.4 * SR)):
        t = i / SR
        open_e = min(1.0, t * 3.0) * math.exp(-t * 0.45)
        gas.append((random.random() * 2 - 1) * 0.14 * open_e + 0.03 * math.sin(2 * math.pi * 800 * t) * open_e)
    write_wav(os.path.join(OUT, "sfx_gas.wav"), gas)

    # Whoosh / shell flyby
    whs = []
    for i in range(int(0.35 * SR)):
        t = i / SR
        f = 400 + 1800 * t
        e = math.sin(math.pi * t / 0.35) * math.exp(-t * 1.5)
        whs.append((math.sin(2 * math.pi * f * t) * 0.15 + (random.random() * 2 - 1) * 0.12) * e)
    write_wav(os.path.join(OUT, "sfx_whoosh.wav"), whs)

    # Bullet whip / crack nearby
    whip = mix(noise(0.06, 0.4, 45), tone(3200, 0.05, 0.15, a=0.001, r=0.03))
    write_wav(os.path.join(OUT, "sfx_bullet_whip.wav"), whip)

    # Dirt impact
    dirt = mix(noise(0.15, 0.35, 12, "brown"), tone(90, 0.12, 0.12, a=0.001, r=0.1))
    write_wav(os.path.join(OUT, "sfx_dirt.wav"), dirt)

    # Victory
    vic = mix(
        tone(392, 0.22, 0.18),
        pad(tone(523, 0.28, 0.16), 0.12),
        pad(tone(659, 0.4, 0.14), 0.28),
        pad(tone(784, 0.5, 0.12), 0.45),
    )
    write_wav(os.path.join(OUT, "sfx_victory.wav"), vic)

    # UI
    write_wav(os.path.join(OUT, "sfx_ui.wav"), mix(tone(880, 0.04, 0.12, a=0.001, r=0.03), noise(0.03, 0.08, 50)))

    # Reload / bolt
    bolt = mix(noise(0.05, 0.2, 40), tone(600, 0.06, 0.1), pad(noise(0.04, 0.15, 50), 0.06))
    write_wav(os.path.join(OUT, "sfx_bolt.wav"), bolt)


def gen_ambient():
    dur = 48.0
    n = int(SR * dur)
    amb = [0.0] * n
    for i in range(n):
        t = i / SR
        wind = (random.random() * 2 - 1) * 0.012 * (0.5 + 0.5 * math.sin(t * 0.15))
        rumble = 0.018 * math.sin(2 * math.pi * 36 * t) * (0.4 + 0.6 * math.sin(t * 0.05))
        rumble += 0.01 * math.sin(2 * math.pi * 55 * t + 1.2)
        amb[i] = wind + rumble
        # distant guns
        if random.random() < 0.00012:
            for j in range(int(0.55 * SR)):
                if i + j < n:
                    amb[i + j] += (random.random() * 2 - 1) * 0.07 * math.exp(-j / SR * 5)
                    amb[i + j] += 0.04 * math.sin(2 * math.pi * 50 * (j / SR)) * math.exp(-j / SR * 4)
        # rare MG chatter far
        if random.random() < 0.00004:
            for k in range(6):
                base = i + int(k * 0.07 * SR)
                for j in range(int(0.03 * SR)):
                    if base + j < n:
                        amb[base + j] += (random.random() * 2 - 1) * 0.035 * math.exp(-j / SR * 40)
    write_wav(os.path.join(OUT, "ambient_trench.wav"), softclip(amb, 0.8))


if __name__ == "__main__":
    gen_ambient()
    gen_combat()
    gen_shouts()
    gen_speech_bank()
    print("Done ->", OUT)
