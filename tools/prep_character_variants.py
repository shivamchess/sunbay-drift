#!/usr/bin/env python3
"""
Generates realistic cohesive street/role uniform diffuse variants from Soldier.glb's
Vanguard armor texture so player, police, SWAT, construction workers, street cleaners,
paramedics, and commuters all share realistic Mixamo proportions and PBR shading instead
of looking like sci-fi tan clones or mismatched cartoon characters.
"""
import os
import numpy as np
from PIL import Image

SRC = "/home/antigravity/shivamchess/sunbay-drift/assets/models/chars/soldier_vanguard_vanguard_diffuse_tga.jpg"
OUT_DIR = "/home/antigravity/shivamchess/sunbay-drift/assets/models/chars/variants"
os.makedirs(OUT_DIR, exist_ok=True)

img = Image.open(SRC).convert("RGB")
arr = np.asarray(img, dtype=np.float32) / 255.0

# Detect armor tan plates vs dark undersuit/cloth vs red stripes
r, g, b = arr[:, :, 0], arr[:, :, 1], arr[:, :, 2]
lum = 0.299 * r + 0.587 * g + 0.114 * b
tan_mask = np.clip((r - b - 0.10) * 4.0, 0.0, 1.0) * np.clip((lum - 0.22) * 3.0, 0.0, 1.0)
red_stripe = np.clip((r - g - 0.22) * 5.0, 0.0, 1.0) * np.clip((r - b - 0.22) * 5.0, 0.0, 1.0)
olive_mask = np.clip((g - r - 0.01) * 8.0, 0.0, 1.0) * np.clip((lum - 0.10) * 4.0, 0.0, 1.0)

def recolor(name, plate_rgb, stripe_rgb, cloth_rgb, bright=1.0, sat_desat=0.18):
    out = arr.copy()
    # Keep micro-wear/scratches by multiplying target tint with normalized luminance detail
    detail = np.clip(lum / 0.62, 0.25, 1.35)[..., None]
    plate_col = np.array(plate_rgb, dtype=np.float32) * detail * bright
    stripe_col = np.array(stripe_rgb, dtype=np.float32) * np.clip(lum / 0.45, 0.4, 1.3)[..., None]
    cloth_col = np.array(cloth_rgb, dtype=np.float32) * np.clip(lum / 0.28, 0.35, 1.35)[..., None]

    # Soft desaturate base first
    out = out * (1.0 - sat_desat) + lum[..., None] * sat_desat
    out = out * (1.0 - olive_mask[..., None]) + cloth_col * olive_mask[..., None]
    out = out * (1.0 - tan_mask[..., None]) + plate_col * tan_mask[..., None]
    out = out * (1.0 - red_stripe[..., None]) + stripe_col * red_stripe[..., None]

    out = np.clip(out * 255.0, 0, 255).astype(np.uint8)
    path = os.path.join(OUT_DIR, f"uniform_{name}.jpg")
    Image.fromarray(out).save(path, "JPEG", quality=86)
    print("Saved", path, os.path.getsize(path) // 1024, "KB")

# Cohesive real-world calibrated albedos (avoid pure 0 or 1)
recolor("player",       (0.20, 0.24, 0.29), (0.76, 0.22, 0.20), (0.14, 0.16, 0.19), bright=0.95)
recolor("police",       (0.11, 0.16, 0.28), (0.82, 0.72, 0.28), (0.09, 0.11, 0.17), bright=0.92)
recolor("swat",         (0.13, 0.14, 0.15), (0.28, 0.32, 0.36), (0.08, 0.09, 0.10), bright=0.88)
recolor("construction", (0.82, 0.60, 0.12), (0.86, 0.34, 0.08), (0.19, 0.23, 0.28), bright=1.02)
recolor("paramedic",    (0.76, 0.78, 0.80), (0.82, 0.18, 0.16), (0.16, 0.26, 0.38), bright=0.98)
recolor("cleaner",      (0.16, 0.44, 0.42), (0.76, 0.78, 0.24), (0.14, 0.18, 0.20), bright=0.96)
recolor("commuter",     (0.30, 0.28, 0.26), (0.20, 0.34, 0.48), (0.16, 0.18, 0.22), bright=0.92)
