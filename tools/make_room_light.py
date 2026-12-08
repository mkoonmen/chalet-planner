#!/usr/bin/env python3
"""Model/room-light.png: the light the furniture is lit by indoors (an equirectangular image, like sky.png).
The sky image is blue above and green below, which tinted everything inside blue; this one is a neutral daylight
room: a bright, very slightly warm ceiling, light walls with a brighter patch where the front window is, and a
mid-grey floor. sky.png is still what you see out the windows, and what lights the outside views.
Run from the repo root: python3 tools/make_room_light.py   (needs numpy + Pillow)"""
import numpy as np
from PIL import Image

W, H = 512, 256
v = np.linspace(0, 1, H)[:, None]            # 0 = straight up, 1 = straight down
u = np.linspace(0, 1, W)[None, :]            # around the room
ceiling = np.array([1.00, 0.985, 0.96])
walls = np.array([0.86, 0.85, 0.83])
floor = np.array([0.46, 0.45, 0.44])
img = np.zeros((H, W, 3))
for c in range(3):
    up = ceiling[c] + (walls[c] - ceiling[c]) * np.clip(v / 0.5, 0, 1) ** 1.6
    down = walls[c] + (floor[c] - walls[c]) * np.clip((v - 0.5) / 0.22, 0, 1) ** 0.8
    img[:, :, c] = np.where(v < 0.5, up, down) * np.ones_like(u)
# daylight from the window wall: a soft bright patch on one side, at eye height
window = np.exp(-(((u - 0.25) / 0.10) ** 2) - (((v - 0.44) / 0.09) ** 2))
img += window[:, :, None] * np.array([0.55, 0.57, 0.60])
img = np.clip(img, 0, 1.6) / 1.6 * 1.45       # keep some headroom; the app sets the overall level
Image.fromarray(np.uint8(np.clip(img, 0, 1) * 255), 'RGB').save('Model/room-light.png')
print('wrote Model/room-light.png')
