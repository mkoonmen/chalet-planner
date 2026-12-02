#!/usr/bin/env python3
"""Generates the surface textures in Model/: tiling normal maps for fabric, leather, carpet, tile and wood,
a wood-grain colour layer, and the soft contact shadow. Run from the repo root: python3 tools/make_textures.py"""
import numpy as np
from PIL import Image

rng = np.random.default_rng(7)

def lowpass(n, cutoff, power=2.0, aniso=(1.0, 1.0)):
    """Periodic band-limited noise in 0..1 (FFT filtered, so it tiles)."""
    f = np.fft.fft2(rng.standard_normal((n, n)))
    fy = np.fft.fftfreq(n)[:, None] * n * aniso[1]
    fx = np.fft.fftfreq(n)[None, :] * n * aniso[0]
    r = np.sqrt(fx * fx + fy * fy)
    f *= np.exp(-(r / cutoff) ** power)
    h = np.real(np.fft.ifft2(f))
    return (h - h.min()) / (h.max() - h.min())

def normal_map(h, strength):
    """Height field (0..1, tiling) to an RGB tangent-space normal map."""
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    nz = np.ones_like(h)
    l = np.sqrt(dx * dx + dy * dy + nz * nz)
    n = np.stack([-dx / l, dy / l, nz / l], -1)   # +Y up in image space (OpenGL style, what RealityKit expects)
    return Image.fromarray(np.uint8(np.clip(n * 0.5 + 0.5, 0, 1) * 255), 'RGB')

def save(img, name):
    img.save(f'Model/{name}.png', optimize=True)
    print(name, img.size)

# fabric: a plain weave (over-under threads) with a little fuzz
# (64 threads across a tile that covers 7 inches: an upholstery weave you notice up close, not from across the room)
n = 512; y, x = np.mgrid[0:n, 0:n] / n; N = 64
warp = np.abs(np.sin(np.pi * N * x)); weft = np.abs(np.sin(np.pi * N * y))
over = ((np.floor(x * N) + np.floor(y * N)) % 2).astype(float)
save(normal_map(over * warp + (1 - over) * weft + 0.25 * lowpass(n, 60), 1.15), 'n_fabric')

# leather: soft pebbled grain
n = 256
peb = lowpass(n, 22, 4.0); peb = np.abs(peb - 0.5) * 2
save(normal_map(1 - peb ** 0.6 + 0.2 * lowpass(n, 70), 1.6), 'n_leather')

# carpet: tufts
n = 512
save(normal_map(lowpass(n, 120, 2.0) * 0.6 + lowpass(n, 40, 2.0) * 0.4, 5.0), 'n_carpet')

# tile: 2 x 2 tiles per repeat with recessed grout, matching the tile colour texture (3 px grout at 256 px)
n = 256; t = np.ones((n, n))
for a in (0, 125, 253):
    lo, hi = (a, a + 3) if a in (0, 253) else (125, 131)
    t[lo:hi, :] = 0; t[:, lo:hi] = 0
from PIL import ImageFilter
tb = np.asarray(Image.fromarray(np.uint8(t * 255)).filter(ImageFilter.GaussianBlur(1.6)), dtype=float) / 255
save(normal_map(tb + 0.03 * lowpass(n, 30), 3.0), 'n_tile')

# wood: straight grain running along u (image x), gently wavy, with fine streaks
n = 512; y, x = np.mgrid[0:n, 0:n] / n
wav = lowpass(n, 3, 2.0, (1.0, 0.6)) * 0.5
rings = np.sin(2 * np.pi * (y * 7 + wav * 1.6)) * 0.5 + 0.5
fine = lowpass(n, 150, 2.0, (9.0, 0.35))
grain = 0.45 * rings + 0.55 * fine
save(normal_map(grain, 1.0), 'n_wood')
g = 0.78 + 0.22 * grain                                     # multiplied by each piece's own colour
save(Image.fromarray(np.uint8(np.clip(g, 0, 1) * 255), 'L').convert('RGB'), 'a_wood')

# contact shadow: a blurred box, stretched under each piece
n = 128; a = np.zeros((n, n)); a[26:102, 26:102] = 1
a = np.asarray(Image.fromarray(np.uint8(a * 255)).filter(ImageFilter.GaussianBlur(11)), dtype=float) / 255
rgba = np.zeros((n, n, 4), np.uint8); rgba[..., 3] = np.uint8(np.clip(a, 0, 1) ** 1.2 * 255)
save(Image.fromarray(rgba, 'RGBA'), 'shadow')
