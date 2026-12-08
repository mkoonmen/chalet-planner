#!/usr/bin/env python3
"""Model/ surface textures from real scanned materials (Poly Haven, CC0), plus the sky and the room light.

The scans are fetched on GitHub by the "Real models" workflow (ci/assets.json lists them; results land on the
assets-results branch). Check that branch out somewhere and run, from the repo root:

    git archive origin/assets-results tex hdri | tar -x -C /tmp/assets/raw
    python3 tools/make_real_textures.py --src /tmp/assets/raw

What it writes (the app loads these by name, see MeshLibrary.material):
  a_<class>.jpg   the material's colour detail with its own colour taken out: weave, grain and blotches around a mean of
                  0.8 (linear), so the app can tint it with each piece's colour (times 1.25)
  n_<class>.jpg   the scan's normal map (OpenGL convention), toned down where the real relief would shout
  a_marble.jpg, a_tile.png + n_tile.png, a_rug.jpg   made here (no scan matches these), at a size that stands a close look
  sky.jpg         a real photographed sky (what you see out of the windows and from outside)
  room-light.jpg  a real photographed empty room with one big window: the light and reflections indoors

Needs numpy, Pillow and opencv-python-headless (to read the .hdr)."""
import argparse, os
import numpy as np
from PIL import Image, ImageFile
ImageFile.MAXBLOCK = 1 << 24   # big, busy JPEGs need the room when saved with optimize

ap = argparse.ArgumentParser()
ap.add_argument('--src', default='/tmp/assets/raw')
ap.add_argument('--out', default='Model')
A = ap.parse_args()
rng = np.random.default_rng(11)

def to_lin(c): return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def to_srgb(c): return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - 0.055)
def load(name, size=None):
    for ext in ('jpg', 'png'):
        p = f'{A.src}/tex/{name}.{ext}'
        if os.path.exists(p):
            im = Image.open(p).convert('RGB')
            if size: im = im.resize((size, size), Image.LANCZOS)
            return np.asarray(im, dtype=np.float64) / 255
    raise SystemExit('missing ' + name)
def save(arr, name, q=90):
    im = Image.fromarray(np.uint8(np.clip(arr, 0, 1) * 255 + 0.5), 'RGB')
    path = f'{A.out}/{name}'
    if name.endswith('.jpg'): im.save(path, quality=q, subsampling=0, optimize=True)
    else: im.save(path, optimize=True)
    print(f'{name:22s} {im.size[0]}x{im.size[1]}  {os.path.getsize(path) // 1024} KB')

def detail(scan, size, chroma=0.0, contrast=1.0, mean=0.8, flatten=0.0):
    """A scan's colour map with its own colour divided out. chroma: how much of its colour variation to keep;
    flatten: how much of its slow light-to-dark drift to remove (so a tiled wall doesn't show a repeating blotch)."""
    lin = to_lin(load(scan + '_diff', size))
    lum = (lin @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    lin = lum + (lin - lum) * chroma
    lin = lin / lin.reshape(-1, 3).mean(0)
    if flatten > 0:
        f = np.fft.fft2(lin.mean(-1)); n = size
        fy = np.fft.fftfreq(n)[:, None] * n; fx = np.fft.fftfreq(n)[None, :] * n
        low = np.real(np.fft.ifft2(f * np.exp(-((fx * fx + fy * fy) / (2.5 ** 2)))))
        lin = lin / (1 + (low[..., None] - 1) * flatten)
    lin = 1 + (lin - 1) * contrast
    return to_srgb(np.clip(lin * mean, 0, 1))

def normal(scan, size, strength=1.0):
    n = load(scan + '_nor', size) * 2 - 1
    n[..., 0] *= strength; n[..., 1] *= strength
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5

def noise(n, cutoff, power=2.0, m=None):
    """Tiling band-limited noise in 0..1."""
    m = m or n
    f = np.fft.fft2(rng.standard_normal((m, n)))
    fy = np.fft.fftfreq(m)[:, None] * m; fx = np.fft.fftfreq(n)[None, :] * n
    f *= np.exp(-((np.sqrt(fx * fx + fy * fy)) / cutoff) ** power)
    h = np.real(np.fft.ifft2(f))
    return (h - h.min()) / (h.max() - h.min())

def height_normal(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    l = np.sqrt(dx * dx + dy * dy + 1)
    return np.stack([-dx / l, dy / l, 1 / l], -1) * 0.5 + 0.5

# ---- scanned surfaces -------------------------------------------------------------------------------------------
save(detail('rough_linen', 512, chroma=0.0, contrast=1.0), 'a_fabric.jpg');          save(normal('rough_linen', 512, 1.0), 'n_fabric.jpg', 86)
save(detail('velour_velvet', 512, chroma=0.0, contrast=1.2), 'a_velvet.jpg');        save(normal('velour_velvet', 512, 1.0), 'n_velvet.jpg', 86)
save(detail('leather_white', 512, chroma=0.0, contrast=1.0), 'a_leather.jpg');       save(normal('leather_white', 512, 0.9), 'n_leather.jpg', 86)
save(detail('dirty_carpet', 1024, chroma=0.1, contrast=0.4, flatten=0.9), 'a_carpet.jpg'); save(normal('dirty_carpet', 1024, 1.0), 'n_carpet.jpg', 86)
save(detail('oak_veneer_01', 1024, chroma=0.35, contrast=1.0), 'a_wood.jpg');        save(normal('oak_veneer_01', 1024, 0.8), 'n_wood.jpg', 86)
save(detail('painted_plaster_wall', 1024, chroma=0.0, contrast=0.22, flatten=0.8), 'a_paint.jpg'); save(normal('painted_plaster_wall', 1024, 0.3), 'n_paint.jpg', 86)
save(detail('asphalt_02', 1024, chroma=0.3, contrast=0.9, flatten=0.5), 'a_asphalt.jpg');   save(normal('asphalt_02', 1024, 1.0), 'n_asphalt.jpg', 86)
save(detail('sparse_grass', 1024, chroma=0.3, contrast=0.8, flatten=0.7), 'a_grass.jpg');   save(normal('sparse_grass', 1024, 1.0), 'n_grass.jpg', 86)
save(detail('grey_roof_01', 1024, chroma=0.3, contrast=0.9, flatten=0.6), 'a_shingle.jpg'); save(normal('grey_roof_01', 1024, 1.0), 'n_shingle.jpg', 86)
save(detail('concrete_floor_02', 1024, chroma=0.2, contrast=0.45, flatten=0.6), 'a_concrete.jpg'); save(normal('concrete_floor_02', 1024, 0.6), 'n_concrete.jpg', 86)

# ---- marble: a white top with soft grey streaks running one way, the way a honed Carrara slab looks -------------------
W, H = 1024, 512
def streaks(along, across, angle):
    """Noise stretched along one direction (cycles across the picture: few along the grain, many across it)."""
    f = np.fft.fft2(rng.standard_normal((H, W)))
    fy = np.fft.fftfreq(H)[:, None] * H; fx = np.fft.fftfreq(W)[None, :] * W * (H / W)
    c, s = np.cos(angle), np.sin(angle)
    a, b = fx * c + fy * s, -fx * s + fy * c
    h = np.real(np.fft.ifft2(f * np.exp(-(a / along) ** 2 - (b / across) ** 2)))
    return (h - h.min()) / (h.max() - h.min())
ang = np.radians(28)
img = 0.95 - 0.05 * (streaks(1.2, 5, ang) - 0.5) - 0.03 * (noise(W, 3, m=H) - 0.5) - 0.012 * (noise(W, 60, m=H) - 0.5)
for (along, across, power, depth, cut) in [(1.5, 7, 9, 0.16, 2.5), (2.5, 14, 14, 0.11, 4), (4, 30, 18, 0.07, 6)]:
    ridge = 1 - np.abs(2 * streaks(along, across, ang + rng.uniform(-0.12, 0.12)) - 1)      # 1 along the middle of each streak
    fade = np.clip((noise(W, cut, m=H) - 0.38) * 3.5, 0, 1)
    img -= depth * ridge ** power * fade
marble = np.stack([img * 1.000, img * 1.004, img * 1.012], -1)       # the grey leans a touch blue
save(np.clip(marble, 0, 1), 'a_marble.jpg', 93)

# ---- floor tile: four tiles to a repeat (the same layout the model's tile floors are mapped for) ---------------------
n = 512
yy, xx = np.mgrid[0:n, 0:n]
cx, cy = xx % 256, yy % 256
edge = np.minimum(np.minimum(cx, 255 - cx), np.minimum(cy, 255 - cy)).astype(np.float64)   # distance to the tile's edge, px
tile = np.clip((edge - 5) / 4, 0, 1)                                                      # 0 in the grout, 1 on the tile, eased over the bevel
tone = np.zeros((n, n))
for i in range(2):
    for j in range(2):
        tone[j * 256:(j + 1) * 256, i * 256:(i + 1) * 256] = rng.uniform(0.965, 1.03)
face = tone * (0.97 + 0.06 * noise(n, 5)) * (0.985 + 0.03 * noise(n, 60))
alb = tile * face + (1 - tile) * 0.62 * (0.95 + 0.1 * noise(n, 30))
alb = alb / to_lin(alb).mean() ** (1 / 2.2) * 0.8 ** (1 / 2.2)
save(np.repeat(np.clip(alb, 0, 1)[..., None], 3, -1), 'a_tile.png')
save(height_normal(tile * 1.0 + 0.02 * noise(n, 90), 2.2), 'n_tile.png')

# ---- area rug: a flat-woven wool rug, oatmeal field, a darker band inside the edge, fringe ends ------------------------
RW, RH = 1024, 716
ry, rx = np.mgrid[0:RH, 0:RW].astype(np.float64)
weave = 0.5 + 0.5 * np.sin(rx * np.pi / 1.5) * np.sin(ry * np.pi / 1.5)
yarn = noise(RW, 120, m=RH); slub = noise(RW, 9, m=RH); blot = noise(RW, 2.5, m=RH)
field = np.array([0.80, 0.75, 0.66])[None, None, :] * (0.93 + 0.05 * weave + 0.06 * (yarn - 0.5) + 0.07 * (slub - 0.5) + 0.05 * (blot - 0.5))[..., None]
d_edge = np.minimum(np.minimum(rx, RW - 1 - rx) / RW * (RW / RH), np.minimum(ry, RH - 1 - ry) / RH)      # 0 at the edge, in rug heights
band = np.exp(-((d_edge - 0.085) / 0.018) ** 2) + 0.6 * np.exp(-((d_edge - 0.135) / 0.006) ** 2)
band_col = np.array([0.42, 0.36, 0.29])[None, None, :] * (0.95 + 0.1 * (yarn - 0.5))[..., None]
rug = field * (1 - np.clip(band, 0, 1)[..., None]) + band_col * np.clip(band, 0, 1)[..., None]
stripe = 0.035 * (0.5 + 0.5 * np.sin(rx * 2 * np.pi / 46)) * (d_edge > 0.17)
rug *= (1 - stripe)[..., None]
fr = np.minimum(rx, RW - 1 - rx)                                                                        # fringe on the two short ends
fringe = (fr < 14) * (0.75 + 0.25 * np.sign(np.sin(ry * np.pi / 2.2)))
rug = np.where((fr < 14)[..., None], np.array([0.86, 0.82, 0.74])[None, None, :] * fringe[..., None], rug)
save(np.clip(rug, 0, 1), 'a_rug.jpg', 90)

# ---- the sky: the photographed panorama, sized for a phone -----------------------------------------------------------
sky = Image.open(f'{A.src}/hdri/kloofendal_48d_partly_cloudy_puresky_tonemapped.jpg').convert('RGB').resize((4096, 2048), Image.LANCZOS)
# the published picture is exposed for drama (a deep, dark blue): out of a window a daytime sky is light, so lift it and
# take a little of the blue out
s = np.asarray(sky, dtype=np.float64) / 255
s = s ** 0.62
grey = s.mean(-1, keepdims=True)
s = grey + (s - grey) * 0.85
sky = Image.fromarray(np.uint8(np.clip(s, 0, 1) * 255 + 0.5), 'RGB')
sky.save(f'{A.out}/sky.jpg', quality=88, optimize=True)
print('sky.jpg', sky.size, os.path.getsize(f'{A.out}/sky.jpg') // 1024, 'KB')

# ---- the room light: a real empty white room with one window, turned so the window sits where the Chalet's front window is
import cv2
hdr = cv2.imread(f'{A.src}/hdri/lebombo_2k.hdr', cv2.IMREAD_UNCHANGED)[:, :, ::-1].astype(np.float64)   # BGR -> RGB, linear radiance
h, w = hdr.shape[:2]
lum = hdr @ np.array([0.2126, 0.7152, 0.0722])
col = np.argmax(np.clip(lum, 0, 30)[int(h * 0.3):int(h * 0.6)].sum(0))          # the window: the brightest column around eye height
hdr = np.roll(hdr, -col, axis=1)                                                 # window to the seam (u = 0), i.e. straight behind the picture's centre
lum = hdr @ np.array([0.2126, 0.7152, 0.0722])
# the photographed room has a warm wood floor; the Chalet's is grey carpet: take most of the colour out and balance to neutral
hdr = lum[..., None] + (hdr - lum[..., None]) * 0.35
top = hdr[:h // 2].reshape(-1, 3)
hdr = hdr / (np.median(top, axis=0) / np.median(top))
# exposure: the walls sit low (0.06) so the window can be sixteen times brighter than they are before it clips to white;
# that keeps the light coming mostly from the window, as it does in a room. The app scales the whole thing back up
# (SceneController.envExponent). Tried against walls at mid-grey: flatter, everything lit equally from everywhere.
expo = 0.06 / np.median(lum[int(h * 0.25):int(h * 0.5)])
ldr = to_srgb(np.clip(hdr * expo, 0, 1))
Image.fromarray(np.uint8(ldr * 255 + 0.5), 'RGB').resize((2048, 1024), Image.LANCZOS).save(f'{A.out}/room-light.jpg', quality=92, optimize=True)
print('room-light.jpg window column', col, 'of', w, 'exposure', round(float(expo), 3), os.path.getsize(f'{A.out}/room-light.jpg') // 1024, 'KB')
