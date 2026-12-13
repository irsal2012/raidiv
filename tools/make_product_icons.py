"""Draws the 14 developer product icons (weapons, backpacks, Coin packs) into
assets/marketing/products/, one per `key` in src/shared/Config/Monetization.luau. Same look and
helpers as the pass images in make_icons.py. Weapon colours follow src/shared/Art/WeaponArt.luau.

Roblox crops these to a circle, so everything that matters stays within 0.45 of the centre.

    pip install pillow numpy
    python tools/make_product_icons.py
"""

import math
import os

import numpy as np

import make_icons as art
from make_icons import badge_text, bezier, box, glow, light_rays, paste, radial, rotated, specks, vignette

OUTLINE = (8, 14, 22)
STEEL, STEEL_LIGHT, STEEL_DARK = (196, 206, 220), (240, 246, 252), (128, 142, 162)
GOLD, GOLD_LIGHT, GOLD_DARK = (236, 180, 60), (255, 226, 130), (160, 106, 26)


def stage(colour, seed):
    """Background: a pool of light in the item's colour, fading to deep water."""
    art.canvas(1536, 1536)
    art.rng = np.random.default_rng(seed)
    img = radial((0.5, 0.45), tuple(int(v * 0.62) for v in colour), (4, 10, 18), radius=0.72)
    img = light_rays(img, (0.5, -0.25), 5, (200, 235, 240), 20)
    return specks(img, 60)


def halo(img, colour, radius=0.3, strength=0.55):
    return glow(img, lambda d: d.ellipse(box(0.5 - radius, 0.5 - radius, 0.5 + radius, 0.5 + radius), fill=colour), 0.09, strength)


def shapes(img, T, parts, outline=0.014):
    """Draws ("poly", points, fill) and ("ball", x, y, r, fill) parts, outlined as one object.
    A part ending in "flat" is a highlight or shadow and gets no outline."""

    def points(part):
        if part[0] == "poly":
            return [T(x, y) for x, y in part[1]]
        _, x, y, r = part[:4]
        return [T(x + r * math.cos(a / 24 * math.pi), y + r * math.sin(a / 24 * math.pi)) for a in range(48)]

    def draw(d):
        width = int(outline * art.S)
        for part in parts:
            if part[-1] != "flat":
                pts = points(part)
                d.line(pts + pts[:2], fill=OUTLINE, width=width * 2, joint="curve")
        for part in parts:
            d.polygon(points(part), fill=part[-2] if part[-1] == "flat" else part[-1])

    return paste(img, draw)


def rect(x0, y0, x1, y1, fill, *flat):
    return ("poly", [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], fill, *flat)


def sparkles(img, spots):
    def draw(d):
        for x, y, r in spots:
            q = r * 0.22
            d.polygon([art.P(x + a * r if b == 0 else x + a * q, y + b * r if a == 0 else y + b * q)
                       for a, b in ((0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1))], fill=(255, 250, 220))

    return paste(img, draw)


def save(img, key):
    art.save(vignette(img, 0.45), f"products/{key}.png", (512, 512))


# --- weapons: drawn point up around (0, 0), then tilted -------------------------------------------

def weapon(key, colour, parts, seed, tilt=40, shift=(0, 0), neon=None, stars=()):
    img = halo(stage(colour, seed), colour)
    T = rotated(0.5 + shift[0], 0.5 + shift[1], tilt)
    if neon:  # parts that light up the water around them
        img = glow(img, lambda d: [d.polygon([T(x, y) for x, y in p], fill=neon[0]) for p in neon[1]], 0.035, 1.3)
    img = shapes(img, T, parts)
    save(sparkles(img, stars), key)


def knife():
    blade = [(-0.065, 0.08), (-0.065, -0.2), (0.0, -0.38), (0.065, -0.26), (0.065, 0.08)]
    weapon("Weapon_DiversKnife", (70, 170, 190), [
        ("poly", blade, STEEL),
        ("poly", [(0.0, 0.08), (0.0, -0.38), (0.065, -0.26), (0.065, 0.08)], STEEL_DARK, "flat"),
        ("poly", [(-0.045, 0.06), (-0.045, -0.19), (-0.03, -0.23), (-0.03, 0.06)], STEEL_LIGHT, "flat"),
        rect(-0.05, 0.12, 0.05, 0.36, (235, 170, 50)),
        rect(0.015, 0.12, 0.05, 0.36, (196, 128, 30), "flat"),
        *[rect(-0.05, y, 0.05, y + 0.016, (140, 88, 20), "flat") for y in (0.18, 0.23, 0.28)],
        ("ball", 0, 0.36, 0.055, (70, 60, 56)),
        rect(-0.13, 0.07, 0.13, 0.125, (70, 60, 56)),
    ], 1, stars=((0.71, 0.31, 0.05),))


def cutlass():
    back = bezier((-0.05, 0.12), (-0.1, -0.2), (0.11, -0.43))
    edge = bezier((0.11, -0.43), (0.11, -0.15), (0.06, 0.12))
    mid = bezier((0.11, -0.43), (0.02, -0.16), (0.02, 0.12))
    guard = bezier((-0.11, 0.14), (-0.24, 0.3), (-0.01, 0.36)) + bezier((-0.01, 0.325), (-0.17, 0.28), (-0.07, 0.14))
    weapon("Weapon_Cutlass", (190, 130, 60), [
        ("poly", guard, GOLD),
        ("poly", back + edge, STEEL),
        ("poly", mid + list(reversed(edge)), STEEL_LIGHT, "flat"),
        rect(-0.04, 0.16, 0.04, 0.34, (92, 50, 40)),
        *[rect(-0.04, y, 0.04, y + 0.014, (52, 28, 24), "flat") for y in (0.205, 0.25, 0.295)],
        ("ball", 0, 0.36, 0.05, GOLD),
        ("ball", -0.014, 0.346, 0.018, GOLD_LIGHT, "flat"),
        rect(-0.13, 0.11, 0.13, 0.165, GOLD),
        rect(-0.13, 0.11, 0.13, 0.128, GOLD_LIGHT, "flat"),
    ], 2, stars=((0.77, 0.36, 0.05),))


def coral():
    pink, light, dark = (255, 120, 130), (255, 190, 200), (206, 70, 96)
    spikes = [("poly", [(s * 0.05, y), (s * 0.16, y - 0.12), (s * 0.05, y - 0.1)], (255, 160, 150))
              for s, y in ((-1, 0.05), (1, 0.0), (-1, -0.1), (1, -0.14))]
    blade = [(-0.07, 0.1), (-0.07, -0.24), (0.0, -0.42), (0.07, -0.24), (0.07, 0.1)]
    core = [(-0.018, 0.08), (-0.018, -0.24), (0.0, -0.32), (0.018, -0.24), (0.018, 0.08)]
    weapon("Weapon_CoralBlade", (225, 90, 120), [
        *spikes,
        ("poly", blade, pink),
        ("poly", [(0, 0.1), (0, -0.42), (0.07, -0.24), (0.07, 0.1)], dark, "flat"),
        ("poly", core, light, "flat"),
        rect(-0.042, 0.16, 0.042, 0.36, (110, 60, 100)),
        *[rect(-0.042, y, 0.042, y + 0.014, (70, 36, 66), "flat") for y in (0.21, 0.255, 0.3)],
        ("ball", 0, 0.37, 0.048, (255, 205, 175)),
        ("ball", -0.1, 0.13, 0.045, (255, 205, 175)),
        ("ball", 0.1, 0.13, 0.045, (255, 205, 175)),
        rect(-0.1, 0.1, 0.1, 0.165, (255, 205, 175)),
    ], 3, neon=((255, 110, 130), [blade]), stars=((0.8, 0.34, 0.04), (0.6, 0.17, 0.035)))


def harpoon():
    cyan = (110, 230, 255)
    weapon("Weapon_HarpoonGun", (60, 130, 170), [
        ("poly", [(0.01, 0.16), (0.09, 0.14), (0.2, 0.33), (0.11, 0.37)], (134, 90, 56)),  # grip
        ("poly", [(0.13, 0.35), (0.2, 0.33), (0.145, 0.235), (0.1, 0.27)], (100, 64, 38), "flat"),
        rect(-0.02, -0.3, 0.02, -0.1, STEEL),  # the harpoon
        ("poly", [(0, -0.45), (0.075, -0.29), (0.0, -0.325), (-0.075, -0.29)], STEEL_LIGHT),
        rect(-0.06, -0.14, 0.06, 0.34, (120, 134, 150)),  # barrel
        rect(0.02, -0.14, 0.06, 0.34, (82, 94, 110), "flat"),
        rect(-0.045, -0.13, -0.028, 0.33, (176, 190, 204), "flat"),
        rect(-0.085, -0.15, 0.085, -0.09, (62, 66, 78)),
        rect(-0.09, 0.09, 0.09, 0.2, (62, 66, 78)),
        rect(-0.075, 0.31, 0.075, 0.36, (62, 66, 78)),
        ("ball", 0, 0.145, 0.036, cyan),
        ("ball", -0.01, 0.135, 0.014, (235, 255, 255), "flat"),
    ], 4, shift=(-0.01, 0.01), neon=(cyan, [[(-0.07, 0.07), (0.07, 0.07), (0.07, 0.22), (-0.07, 0.22)]]), stars=((0.83, 0.3, 0.035),))


def trident():
    teal, glowing = (50, 150, 168), (150, 250, 250)
    tines = [[(x - 0.045, y + 0.1), (x, y), (x + 0.045, y + 0.1)] for x, y in ((0, -0.44), (-0.14, -0.35), (0.14, -0.35))]
    weapon("Weapon_TideTrident", (40, 170, 185), [
        rect(-0.026, -0.1, 0.026, 0.42, teal),
        rect(0.004, -0.1, 0.026, 0.42, (30, 104, 122), "flat"),
        *[rect(-0.036, y, 0.036, y + 0.03, GOLD) for y in (0.08, 0.3)],
        ("ball", 0, 0.42, 0.036, GOLD),
        rect(-0.022, -0.36, 0.022, -0.1, STEEL),
        rect(-0.162, -0.27, -0.118, -0.1, STEEL),
        rect(0.118, -0.27, 0.162, -0.1, STEEL),
        ("poly", [(-0.175, -0.15), (0.175, -0.15), (0.175, -0.1), (0.06, -0.04), (-0.06, -0.04), (-0.175, -0.1)], GOLD),
        rect(-0.175, -0.15, 0.175, -0.132, GOLD_LIGHT, "flat"),
        *[("poly", t, glowing) for t in tines],
        ("ball", 0, -0.095, 0.042, (90, 230, 235)),
        ("ball", -0.012, -0.108, 0.015, (240, 255, 255), "flat"),
    ], 5, neon=((70, 230, 235), tines), stars=((0.62, 0.8, 0.03),))


def greatsword():
    slate, violet = (60, 48, 96), (190, 130, 255)
    blade = [(-0.095, 0.12), (-0.095, -0.28), (0.0, -0.44), (0.095, -0.28), (0.095, 0.12)]
    core = [(-0.026, 0.1), (-0.026, -0.26), (0.0, -0.34), (0.026, -0.26), (0.026, 0.1)]
    weapon("Weapon_AbyssalGreatsword", (120, 60, 210), [
        ("poly", blade, slate),
        ("poly", [(0, 0.12), (0, -0.44), (0.095, -0.28), (0.095, 0.12)], (38, 30, 66), "flat"),
        ("poly", [(-0.095, 0.12), (-0.095, -0.28), (0.0, -0.44), (0.0, -0.405), (-0.075, -0.27), (-0.075, 0.12)], (126, 106, 180), "flat"),
        ("poly", core, violet, "flat"),
        ("poly", [(-0.008, 0.08), (-0.008, -0.25), (0.008, -0.25), (0.008, 0.08)], (244, 230, 255), "flat"),
        rect(-0.04, 0.17, 0.04, 0.36, (54, 38, 80)),
        *[rect(-0.04, y, 0.04, y + 0.013, (112, 84, 160), "flat") for y in (0.215, 0.26, 0.305)],
        ("ball", 0, 0.38, 0.05, violet),
        ("ball", -0.014, 0.366, 0.018, (250, 240, 255), "flat"),
        ("poly", [(-0.2, 0.05), (-0.15, 0.11), (0.15, 0.11), (0.2, 0.05), (0.17, 0.17), (-0.17, 0.17)], (112, 96, 158)),
    ], 6, neon=((150, 80, 255), [blade]), stars=((0.83, 0.4, 0.035), (0.52, 0.14, 0.04)))


# --- backpacks ---------------------------------------------------------------------------------

def rounded(x0, y0, x1, y1, r):
    """Outline of a rounded rectangle."""
    pts = []
    for cx, cy, start in ((x1 - r, y0 + r, -90), (x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180)):
        pts += [(cx + r * math.cos(math.radians(start + a)), cy + r * math.sin(math.radians(start + a))) for a in range(0, 91, 10)]
    return pts


def backpack(key, slots, size, main, seed, pockets=False, roll=None, treasure=False):
    shade = tuple(int(v * 0.68) for v in main)
    light = tuple(min(255, int(v * 1.18) + 18) for v in main)
    trim = GOLD if treasure else (94, 62, 40)
    img = halo(stage(main, seed), (255, 190, 70) if treasure else main, strength=0.75 if treasure else 0.5)
    T = rotated(0.5, 0.45, 0)
    w, h = 0.2 * size, 0.25 * size
    parts = [("poly", rounded(-0.07, -h - 0.075, 0.07, -h + 0.06, 0.05), trim),
             ("poly", rounded(-0.04, -h - 0.045, 0.04, -h + 0.06, 0.03), tuple(int(v * 0.45) for v in main), "flat")]
    if treasure:  # too full to close
        parts += [("ball", x, -h + y, r, c) for x, y, r, c in (
            (-0.15, 0.0, 0.06, GOLD), (0.15, 0.0, 0.06, GOLD), (-0.07, -0.045, 0.065, (120, 230, 240)),
            (0.075, -0.045, 0.065, (255, 120, 150)), (0.0, -0.075, 0.055, GOLD_LIGHT))]
    if pockets:
        parts += [("poly", rounded(s * (w + 0.01) - 0.06, -0.02, s * (w + 0.01) + 0.06, h - 0.02, 0.04), shade) for s in (-1, 1)]
    parts += [
        ("poly", rounded(-w, -h, w, h, 0.07), main),
        ("poly", rounded(w - 0.075, -h + 0.03, w, h - 0.02, 0.035), shade, "flat"),
        ("poly", rounded(-w * 0.72, 0.03, w * 0.72, h - 0.035, 0.04), light),
        ("poly", rounded(-w - 0.012, -h - 0.012, w + 0.012, -h * 0.12, 0.06), shade),
        ("poly", rounded(-w + 0.012, -h + 0.012, w - 0.012, -h * 0.12 - 0.045, 0.045), main, "flat"),
    ]
    for s in (-1, 1):
        x = s * w * 0.5
        parts += [rect(x - 0.019, -h * 0.6, x + 0.019, 0.05, trim), ("poly", rounded(x - 0.032, 0.005, x + 0.032, 0.06, 0.01), GOLD)]
    if roll:  # bedroll strapped underneath
        parts += [("poly", rounded(-w * 0.95, h - 0.02, w * 0.95, h + 0.065, 0.04), roll)]
    img = shapes(img, T, parts)
    # Capacity badge.
    bx, by, bw = 0.5, 0.775, 0.15 if slots >= 100 else 0.12
    img = paste(img, lambda d: d.rounded_rectangle(box(bx - bw, by - 0.085, bx + bw, by + 0.085), radius=0.05 * art.S,
                                                   fill=(70, 190, 90), outline=(16, 66, 28), width=int(0.014 * art.S)))
    img = badge_text(img, str(slots), (bx, by), 0.14, (255, 255, 255), (16, 66, 28))
    if treasure:
        img = sparkles(img, ((0.22, 0.28, 0.045), (0.79, 0.24, 0.05), (0.82, 0.56, 0.03)))
    save(img, key)


# --- Coin packs -----------------------------------------------------------------------------------

def coin(img, x, y, r):
    """A coin facing us, with the game's drawn-coin look: rim, face and a shine."""
    T = rotated(x, y, 0)
    img = shapes(img, T, [
        ("ball", 0, 0, r, GOLD), ("ball", 0, 0, r * 0.76, GOLD_DARK, "flat"), ("ball", r * 0.04, r * 0.05, r * 0.7, (250, 200, 80), "flat"),
        ("poly", [(0, -r * 0.42), (r * 0.3, 0), (0, r * 0.42), (-r * 0.3, 0)], GOLD_DARK, "flat"),
    ], 0.011)
    return paste(img, lambda d: d.arc(box(x - r * 0.88, y - r * 0.88, x + r * 0.88, y + r * 0.88), 195, 255, fill=(255, 246, 200), width=int(r * 0.12 * art.S)))


def stack(img, x, base, count, r):
    """Coins lying flat on each other, seen a little from above."""
    thick, squash = r * 0.36, 0.34

    def draw(d):
        for i in range(count):
            y = base - i * thick
            for dy, fill in ((thick * 0.92, GOLD_DARK), (0, GOLD if i < count - 1 else (250, 206, 92))):
                d.ellipse(box(x - r, y - r * squash + dy, x + r, y + r * squash + dy), fill=fill, outline=OUTLINE, width=int(0.007 * art.S))
        y = base - (count - 1) * thick
        d.ellipse(box(x - r * 0.68, y - r * squash * 0.68, x + r * 0.68, y + r * squash * 0.68), outline=GOLD_DARK, width=int(0.008 * art.S))

    return paste(img, draw)


def chest(img, overflowing):
    wood, dark = (142, 84, 44), (92, 52, 28)
    T = rotated(0.5, 0.46, 0)
    img = shapes(img, T, [  # lid, thrown open behind the coins
        ("poly", rounded(-0.27, -0.25, 0.27, 0.02, 0.09), wood),
        ("poly", rounded(-0.22, -0.2, 0.22, 0.02, 0.06), (56, 30, 18), "flat"),
        rect(-0.27, -0.04, 0.27, 0.0, GOLD),
    ])
    rows = [(0.0, -0.13, 0.085), (-0.12, -0.09, 0.08), (0.12, -0.09, 0.08)] if overflowing else []
    rows += [(-0.19, -0.02, 0.07), (0.19, -0.02, 0.07), (-0.07, -0.035, 0.078), (0.07, -0.035, 0.078)]
    img = glow(img, lambda d: d.ellipse(box(0.26, 0.22, 0.74, 0.54), fill=(255, 180, 40)), 0.05, 0.6 if overflowing else 0.4)
    for x, y, r in rows:
        img = coin(img, 0.5 + x, 0.46 + y, r)
    return shapes(img, T, [
        ("poly", rounded(-0.28, 0.02, 0.28, 0.23, 0.03), wood),
        rect(-0.28, 0.12, 0.28, 0.133, dark, "flat"),
        rect(-0.29, 0.01, 0.29, 0.055, GOLD),
        rect(-0.29, 0.01, 0.29, 0.024, GOLD_LIGHT, "flat"),
        rect(-0.2, 0.055, -0.155, 0.23, GOLD_DARK), rect(0.155, 0.055, 0.2, 0.23, GOLD_DARK),
        ("poly", rounded(-0.05, 0.03, 0.05, 0.13, 0.018), GOLD),
        ("ball", 0, 0.07, 0.016, (60, 36, 12), "flat"), rect(-0.007, 0.07, 0.007, 0.108, (60, 36, 12), "flat"),
    ])


def coins(key, label, seed, draw, stars):
    img = halo(stage((170, 120, 40), seed), (255, 180, 50), strength=0.5)
    img = draw(img)
    y, half = 0.8, 0.1 + 0.024 * len(label)
    img = paste(img, lambda d: d.rounded_rectangle(box(0.5 - half, y - 0.075, 0.5 + half, y + 0.075), radius=0.04 * art.S,
                                                   fill=(24, 66, 84), outline=(255, 214, 110), width=int(0.011 * art.S)))
    img = badge_text(img, label, (0.5, y), 0.115, (255, 255, 255), (8, 26, 36))
    save(sparkles(img, stars), key)


def few(img):
    for x, y, r in ((0.36, 0.5, 0.13), (0.64, 0.5, 0.13), (0.5, 0.4, 0.155)):
        img = coin(img, x, y, r)
    return img


def stacks(img):
    for x, base, count in ((0.5, 0.5, 6), (0.31, 0.58, 4), (0.69, 0.58, 5)):
        img = stack(img, x, base, count, 0.115)
    return coin(img, 0.5, 0.58, 0.105)


if __name__ == "__main__":
    os.makedirs(os.path.join(art.OUT, "products"), exist_ok=True)
    for draw_weapon in (knife, cutlass, coral, harpoon, trident, greatsword):
        draw_weapon()
    backpack("Backpack_15", 15, 0.88, (196, 136, 78), 11)
    backpack("Backpack_25", 25, 0.98, (64, 158, 110), 12, pockets=True)
    backpack("Backpack_30", 30, 1.02, (60, 120, 210), 13, pockets=True, roll=(226, 110, 70))
    backpack("Backpack_100", 100, 1.0, (126, 70, 190), 14, pockets=True, treasure=True)
    coins("Coins1000", "1,000", 21, few, ((0.71, 0.26, 0.045),))
    coins("Coins5500", "5,500", 22, stacks, ((0.26, 0.3, 0.04), (0.75, 0.24, 0.045)))
    coins("Coins15000", "15,000", 23, lambda img: chest(img, False), ((0.75, 0.16, 0.04),))
    coins("Coins35000", "35,000", 24, lambda img: chest(img, True), ((0.2, 0.2, 0.045), (0.8, 0.2, 0.045), (0.5, 0.12, 0.04)))
