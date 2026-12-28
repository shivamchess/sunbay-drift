#!/usr/bin/env python3
"""Generate crisp textures (asphalt, sidewalk, grass, sand) and procedural SFX audio for Sunbay Drift."""
import os
import wave
import numpy as np
from PIL import Image, ImageDraw

TEX_DIR = "/home/antigravity/sunbay_city/assets/textures"
AUD_DIR = "/home/antigravity/sunbay_city/assets/audio"
os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(AUD_DIR, exist_ok=True)
SR = 22050


def save_normal(gray_f: np.ndarray, out_name: str, strength: float = 2.4):
    gx = (np.roll(gray_f, -1, axis=1) - np.roll(gray_f, 1, axis=1)) * 0.5 * strength
    gy = (np.roll(gray_f, -1, axis=0) - np.roll(gray_f, 1, axis=0)) * 0.5 * strength
    nz = np.ones_like(gray_f)
    norm = np.sqrt(gx * gx + gy * gy + nz * nz) + 1e-8
    nm = np.stack([(-gx / norm) * 0.5 + 0.5, (gy / norm) * 0.5 + 0.5, (nz / norm) * 0.5 + 0.5], axis=-1)
    Image.fromarray(np.clip(nm * 255, 0, 255).astype(np.uint8), "RGB").save(os.path.join(TEX_DIR, out_name))


def make_textures():
    rng = np.random.default_rng(7)
    s = 512

    # 1) Asphalt road (clean aggregate grain, matte charcoal)
    n1 = rng.normal(0, 1, (s, s)).astype(np.float32)
    base = 46.0 + n1 * 9.0
    # Slight tire wear sheen streaks vertically
    x = np.linspace(0, 2 * np.pi, s)[None, :]
    wear = -5.0 * (np.exp(-((x - 1.7) ** 2) / 0.16) + np.exp(-((x - 4.6) ** 2) / 0.16))
    lum = np.clip(base + wear, 24, 92)
    rgb = np.stack([lum * 0.98, lum * 1.0, lum * 1.04], axis=-1)
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(os.path.join(TEX_DIR, "asphalt.png"))
    save_normal(lum / 255.0, "asphalt_normal.png", strength=3.0)

    # 2) Sidewalk concrete pavers
    sw = np.full((s, s, 3), [172, 169, 161], dtype=np.float32) + rng.normal(0, 5.5, (s, s, 1))
    img_sw = Image.fromarray(np.clip(sw, 0, 255).astype(np.uint8))
    d = ImageDraw.Draw(img_sw)
    for k in range(0, s, 128):
        d.line([(k, 0), (k, s)], fill=(116, 113, 107), width=3)
        d.line([(0, k), (s, k)], fill=(116, 113, 107), width=3)
    img_sw.save(os.path.join(TEX_DIR, "sidewalk.png"))

    # 3) Muted sunny coastal grass
    g = np.zeros((s, s, 3), dtype=np.float32)
    noise = rng.normal(0, 1, (s, s)).astype(np.float32)
    yy, xx = np.mgrid[0:s, 0:s]
    patch = np.sin(xx * 0.025) * np.cos(yy * 0.025) * 10.0
    g[:, :, 0] = np.clip(88 + patch + noise * 7.0, 58, 130)
    g[:, :, 1] = np.clip(118 + patch * 1.1 + noise * 8.0, 82, 160)
    g[:, :, 2] = np.clip(62 + patch * 0.5 + noise * 5.0, 40, 96)
    Image.fromarray(g.astype(np.uint8)).save(os.path.join(TEX_DIR, "coastal_grass.png"))

    # 4) Warm coastal sand
    snd = np.zeros((s, s, 3), dtype=np.float32)
    sn = rng.normal(0, 4.5, (s, s))
    snd[:, :, 0] = np.clip(212 + sn, 180, 236)
    snd[:, :, 1] = np.clip(192 + sn, 160, 218)
    snd[:, :, 2] = np.clip(148 + sn, 120, 174)
    Image.fromarray(snd.astype(np.uint8)).save(os.path.join(TEX_DIR, "beach_sand.png"))

    # 5) Crisp Sunbay Drift app icon (minimalist golden coastal sunset + sports coupe silhouette)
    ic = Image.new("RGB", (512, 512), (24, 34, 52))
    di = ImageDraw.Draw(ic)
    for y in range(512):
        f = y / 511.0
        r = int(28 + f * 210) if y < 290 else int(24 + (1.0 - f) * 70)
        g_c = int(58 + f * 100) if y < 290 else int(52 + (1.0 - f) * 85)
        b_c = int(108 + f * 20) if y < 290 else int(96 + (1.0 - f) * 75)
        di.line([(0, y), (512, y)], fill=(min(255, r), min(255, g_c), min(255, b_c)))
    di.ellipse([176, 150, 336, 310], fill=(255, 224, 152))
    di.rectangle([0, 292, 512, 512], fill=(22, 46, 74))
    for rx in range(6):
        rw = 140 - rx * 16
        di.rectangle([256 - rw, 304 + rx * 20, 256 + rw, 312 + rx * 20], fill=(248, 206, 124))
    # Road wedge & car taillights
    di.polygon([(140, 512), (210, 340), (302, 340), (372, 512)], fill=(26, 28, 34))
    di.polygon([(185, 425), (327, 425), (305, 368), (207, 368)], fill=(18, 20, 24))
    di.ellipse([198, 396, 224, 412], fill=(235, 58, 48))
    di.ellipse([288, 396, 314, 412], fill=(235, 58, 48))
    ic.save(os.path.join(TEX_DIR, "app_icon.png"))
    print("Generated textures & app icon!")


def save_wav(name: str, data: np.ndarray):
    path = os.path.join(AUD_DIR, name)
    pcm = (np.clip(data, -0.98, 0.98) * 32767).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    print(f"Saved {name}")


def make_audio():
    rng = np.random.default_rng(11)

    # Loopable car engine hum (smooth warm saw-like harmonic blend)
    t = np.linspace(0, 1.5, int(SR * 1.5), endpoint=False)
    eng_car = 0.45 * np.sin(2 * np.pi * 62 * t) + 0.28 * np.sin(2 * np.pi * 124 * t) + 0.14 * np.sin(2 * np.pi * 186 * t) + rng.normal(0, 0.04, len(t))
    save_wav("engine_car.wav", eng_car * 0.48)

    # Higher revving bike engine
    eng_bike = 0.40 * np.sin(2 * np.pi * 112 * t) + 0.30 * np.sin(2 * np.pi * 224 * t) + 0.18 * np.sin(2 * np.pi * 336 * t) + rng.normal(0, 0.06, len(t))
    save_wav("engine_bike.wav", eng_bike * 0.44)

    # Deep diesel truck rumble
    eng_trk = 0.55 * np.sin(2 * np.pi * 44 * t) + 0.28 * np.sin(2 * np.pi * 88 * t) + rng.normal(0, 0.08, len(t))
    save_wav("engine_truck.wav", eng_trk * 0.55)

    # Heavy metal crash crunch
    tc = np.linspace(0, 0.65, int(SR * 0.65))
    crash = (
        np.sin(2 * np.pi * (92 * np.exp(-tc * 4.0) + 32) * tc) * np.exp(-tc * 9.0) * 0.85
        + rng.normal(0, 1, len(tc)) * np.exp(-tc * 11.0) * 0.65
    )
    save_wav("crash_impact.wav", crash * 0.85)

    # Crisp pistol crack
    tp = np.linspace(0, 0.24, int(SR * 0.24))
    pistol = (
        np.sin(2 * np.pi * (180 * np.exp(-tp * 14) + 55) * tp) * np.exp(-tp * 26) * 0.72
        + rng.normal(0, 1, len(tp)) * np.exp(-tp * 28) * 0.65
    )
    save_wav("gun_pistol.wav", pistol * 0.85)

    # Boomier shotgun blast
    ts = np.linspace(0, 0.42, int(SR * 0.42))
    shotgun = (
        np.sin(2 * np.pi * (120 * np.exp(-ts * 9) + 38) * ts) * np.exp(-ts * 12) * 0.88
        + rng.normal(0, 1, len(ts)) * np.exp(-ts * 14) * 0.72
    )
    save_wav("gun_shotgun.wav", shotgun * 0.88)

    # Police siren loop (classic two-tone Yelp/Wail)
    tw = np.linspace(0, 2.0, int(SR * 2.0), endpoint=False)
    freq = 690 + 230 * np.sin(2 * np.pi * 0.5 * tw)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    siren = np.sin(phase) * 0.35 + np.sin(phase * 2.0) * 0.12
    save_wav("police_siren.wav", siren * 0.52)

    # Car door thud
    td = np.linspace(0, 0.28, int(SR * 0.28))
    door = np.sin(2 * np.pi * (105 * np.exp(-td * 12) + 45) * td) * np.exp(-td * 22) * 0.8
    save_wav("car_door.wav", door)

    # Soft coastal ocean wave wash loop
    to = np.linspace(0, 6.0, int(SR * 6.0), endpoint=False)
    wn = rng.normal(0, 1, len(to)).astype(np.float32)
    acc = 0.0
    for i in range(len(wn)):
        acc += 0.04 * (wn[i] - acc)
        wn[i] = acc
    env = 0.45 + 0.55 * (0.5 + 0.5 * np.sin(2 * np.pi * to / 6.0))
    save_wav("ocean_ambience.wav", wn * env * 0.9)


if __name__ == "__main__":
    make_textures()
    make_audio()
    print("All Sunbay Drift textures & audio generated!")
