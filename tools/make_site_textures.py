#!/usr/bin/env python3
"""Surface textures for the outside and the walls: lap siding, asphalt shingles, grass, asphalt, concrete, leaves,
bark and an eggshell paint finish. Each 'a_' file is a near-white colour layer that the material's own colour is
multiplied by (so colours stay editable in the model), each 'n_' file a tiling normal map.
Run from the repo root: python3 tools/make_site_textures.py   (needs numpy + Pillow)"""
import numpy as np
from PIL import Image

rng = np.random.default_rng(31)

def lowpass(n, cutoff, power=2.0, aniso=(1.0, 1.0)):
    f = np.fft.fft2(rng.standard_normal((n, n)))
    fy = np.fft.fftfreq(n)[:, None] * n * aniso[1]
    fx = np.fft.fftfreq(n)[None, :] * n * aniso[0]
    f *= np.exp(-(np.sqrt(fx * fx + fy * fy) / cutoff) ** power)
    h = np.real(np.fft.ifft2(f))
    return (h - h.min()) / (h.max() - h.min())

def normal_map(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    n = np.stack([-dx / l, dy / l, 1 / l], -1)
    return Image.fromarray(np.uint8(np.clip(n * 0.5 + 0.5, 0, 1) * 255), 'RGB')

def albedo(v, tint=(1, 1, 1)):
    v = np.clip(v, 0, 1)
    return Image.fromarray(np.uint8(np.stack([v * tint[0], v * tint[1], v * tint[2]], -1) * 255), 'RGB')

def save(img, name):
    img.save(f'Model/{name}.png', optimize=True)
    print('wrote', name)

# Lap siding: 8 laps across the tile (u runs up the wall, 4" exposure, tile = 32"). Each lap thickens toward its
# bottom edge and casts a thin shadow line under it; a faint woodgrain runs along the boards.
n = 512; y, x = np.mgrid[0:n, 0:n] / n
lap = (x * 8) % 1.0                      # 0 at a lap's bottom edge, 1 at its top
h = 1 - lap * 0.85 + 0.04 * lowpass(n, 90, aniso=(0.15, 1.0))
shade = 0.86 + 0.14 * np.clip(lap * 6, 0, 1) + 0.03 * (lowpass(n, 40, aniso=(0.2, 1.0)) - 0.5)
save(albedo(shade), 'a_siding'); save(normal_map(h, 6.0), 'n_siding')

# Asphalt shingles: rows along u (eaves direction), 5" exposure, 12" tabs offset by half a tab every row; granules.
n = 512; y, x = np.mgrid[0:n, 0:n] / n
rows = 7; tabs = 3
r = np.floor(y * rows); fy = (y * rows) % 1
fx = (x * tabs + 0.5 * (r % 2)) % 1
gran = lowpass(n, 160, 1.5)
h = (1 - fy) * 0.6 + 0.4 * (np.minimum(fx, 1 - fx) > 0.012) + 0.25 * gran
tone = 0.74 + 0.16 * gran + 0.1 * (rng.random((rows, tabs * 2))[r.astype(int), np.floor((x * tabs + 0.5 * (r % 2)) % tabs).astype(int)])
tone *= np.where(fy < 0.06, 0.62, 1.0) * np.where(np.minimum(fx, 1 - fx) < 0.012, 0.6, 1.0)
save(albedo(tone), 'a_shingle'); save(normal_map(h, 7.0), 'n_shingle')

# Grass: many fine blades (high-frequency streaks), clumps, and patches of lighter and browner turf.
n = 512
blades = lowpass(n, 220, 1.2, aniso=(1.0, 0.35)) * 0.5 + lowpass(n, 220, 1.2, aniso=(0.35, 1.0)) * 0.5
patch = lowpass(n, 6)
v = 0.5 + 0.5 * blades * (0.7 + 0.3 * patch)
save(albedo(v), 'a_grass'); save(normal_map(blades, 9.0), 'n_grass')

# Asphalt: dark aggregate with lighter stones and soft wear.
n = 512
stones = (lowpass(n, 140, 1.0) > 0.68).astype(float)
v = 0.78 + 0.1 * lowpass(n, 8) + 0.12 * stones + 0.06 * lowpass(n, 200, 1.0)
save(albedo(v), 'a_asphalt'); save(normal_map(lowpass(n, 180, 1.0), 3.0), 'n_asphalt')

# Concrete / paths: broom finish and a control joint every tile (48").
n = 512; y, x = np.mgrid[0:n, 0:n] / n
v = 0.82 + 0.1 * lowpass(n, 10) + 0.06 * lowpass(n, 160, 1.0, aniso=(1.0, 0.1))
joint = (np.minimum(y, 1 - y) < 0.004)
v = np.where(joint, 0.6, v)
save(albedo(v), 'a_concrete')

# Leaves: dense overlapping leaf blobs with light and shadow, so crowns read as foliage, not plastic balls.
n = 512
leaf = lowpass(n, 90, 1.0)
cells = (lowpass(n, 45, 1.0) > 0.5).astype(float)
v = 0.45 + 0.5 * leaf * (0.6 + 0.4 * cells)
save(albedo(v), 'a_leaf'); save(normal_map(leaf * 0.7 + cells * 0.3, 10.0), 'n_leaf')

# Bark: deep vertical furrows (u runs up the trunk).
n = 256
furrow = lowpass(n, 40, 1.2, aniso=(0.12, 1.0))
v = 0.55 + 0.45 * furrow
save(albedo(v), 'a_bark'); save(normal_map(furrow, 8.0), 'n_bark')

# Eggshell paint on drywall: a very faint orange-peel texture that catches raking light.
n = 256
save(normal_map(lowpass(n, 60, 1.5), 1.2), 'n_paint')
