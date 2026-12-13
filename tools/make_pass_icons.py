"""Draws the 10 cosmetic game pass icons (trails, tails, crown, wings) into assets/marketing/ as
pass_<name>.png. Deluxe Base and VIP Diver are drawn by make_icons.py. Colours come from
src/shared/Config/Cosmetics.luau and the shapes follow SwimCosmeticsController, so each icon
shows what the buyer will actually wear.

Roblox crops these to a circle, so everything that matters stays within 0.45 of the centre.

    pip install pillow numpy
    python tools/make_pass_icons.py
"""

import colorsys
import math

from PIL import Image, ImageDraw

import make_icons as art
from make_icons import box, glow, paste, rotated, vignette
from make_product_icons import GOLD, halo, rounded, shapes, sparkles, stage


def save(img, name):
    art.save(vignette(img, 0.45), f"pass_{name}.png", (512, 512))


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def cubic(p0, p1, p2, p3, steps=80):
    out = []
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        out.append(tuple(u**3 * p0[k] + 3 * u * u * t * p1[k] + 3 * u * t * t * p2[k] + t**3 * p3[k] for k in (0, 1)))
    return out


def sides(path, width):
    """The two edges of a band along `path`; width(t) is its half-width."""
    left, right = [], []
    for i, (x, y) in enumerate(path):
        (ax, ay), (bx, by) = path[max(0, i - 1)], path[min(len(path) - 1, i + 1)]
        n = math.hypot(bx - ax, by - ay) or 1
        nx, ny, w = -(by - ay) / n, (bx - ax) / n, width(i / (len(path) - 1))
        left.append((x + nx * w, y + ny * w))
        right.append((x - nx * w, y - ny * w))
    return left, right


def leaf(x, y, rx, ry, angle=0.0):
    """Outline of a rotated ellipse."""
    a = math.radians(angle)
    return [(x + rx * math.cos(t) * math.cos(a) - ry * math.sin(t) * math.sin(a),
             y + rx * math.cos(t) * math.sin(a) + ry * math.sin(t) * math.cos(a))
            for t in (i / 24 * math.pi for i in range(48))]


# --- trails: a diver racing up and to the right ------------------------------------------------------

SUIT, SUIT_LIGHT, SUIT_DARK = (46, 68, 84), (84, 116, 134), (30, 46, 60)


def swimmer(img, x, y, tilt=48, size=1.0):
    T0 = rotated(x, y, tilt)

    def T(a, b):
        return T0(a * size, b * size)

    return shapes(img, T, [
        ("poly", [(-0.05, 0.2), (-0.015, 0.2), (-0.02, 0.33), (-0.105, 0.33)], GOLD),  # fins
        ("poly", [(0.015, 0.2), (0.05, 0.2), (0.105, 0.33), (0.02, 0.33)], GOLD),
        ("poly", rounded(-0.055, 0.06, -0.008, 0.22, 0.02), SUIT),  # legs
        ("poly", rounded(0.008, 0.06, 0.055, 0.22, 0.02), SUIT_DARK),
        ("poly", leaf(-0.085, 0.04, 0.024, 0.085, 22), SUIT),  # arms, swept back
        ("poly", leaf(0.085, 0.04, 0.024, 0.085, -22), SUIT_DARK),
        ("poly", rounded(-0.065, -0.07, 0.065, 0.11, 0.04), SUIT),
        ("poly", rounded(-0.034, -0.055, 0.034, 0.09, 0.03), (222, 96, 70)),  # tank
        ("poly", rounded(-0.026, -0.045, -0.01, 0.08, 0.008), (255, 160, 130), "flat"),
        ("ball", 0, -0.115, 0.07, (214, 168, 84)),  # helmet
        ("ball", -0.022, -0.137, 0.026, (255, 228, 160), "flat"),
    ], 0.012)


PATH = cubic((0.69, 0.33), (0.2, 0.42), (0.95, 0.72), (0.2, 0.8), 120)  # from the diver back to the tail end


def ribbon(img, colour, width=0.1, strength=0.8):
    """The trail itself: widest and brightest just behind the diver. `colour(t)` runs along its length."""
    left, right = sides(PATH, lambda t: width * (1 - 0.88 * t) * min(1, 0.15 + 5 * t))
    n = len(PATH) - 1

    def band(d, scale, alpha):
        for i in range(n):
            t = i / n
            quad = []
            for edge, j in ((left, i), (left, i + 1), (right, i + 1), (right, i)):
                cx, cy = PATH[j]
                quad.append(art.P(cx + (edge[j][0] - cx) * scale, cy + (edge[j][1] - cy) * scale))
            c = colour(t)
            d.polygon(quad, fill=c if alpha is None else mix(c, (255, 255, 255), 0.35) + (int(alpha * (1 - t)),))

    img = glow(img, lambda d: band(d, 1.5, None), 0.03, strength)
    img = paste(img, lambda d: band(d, 1, None))
    return paste(img, lambda d: band(d, 0.36, 210), 0.004)


def trail(name, background, seed, draw):
    img = halo(stage(background, seed), background, strength=0.35)
    img = draw(img)
    save(swimmer(img, 0.735, 0.285, 52, 0.62), name)


def bubble_stream(img):
    def draw(d):
        for i in range(44):
            t = (i / 43) ** 0.9
            x, y = PATH[int(t * (len(PATH) - 1))]
            spread = 0.04 + 0.05 * t
            x, y = x + art.rng.uniform(-spread, spread), y + art.rng.uniform(-spread, spread) - 0.03 * t
            r = art.rng.uniform(0.018, 0.045) * (1.15 - 0.45 * t)
            d.ellipse(box(x - r, y - r, x + r, y + r), fill=(150, 220, 255, 90), outline=(225, 250, 255, 255), width=int(0.006 * art.S))
            d.ellipse(box(x - r * 0.55, y - r * 0.6, x - r * 0.1, y - r * 0.15), fill=(255, 255, 255, 240))

    img = glow(img, lambda d: [d.ellipse(box(x - 0.06, y - 0.06, x + 0.06, y + 0.06), fill=(60, 120, 150)) for x, y in PATH[::8]], 0.04, 0.8)
    return paste(img, draw)


def sparks(img, count, spread, colour=None):
    for i in range(count):
        t = (i + 0.5) / count
        x, y = PATH[int(t * (len(PATH) - 1))]
        side = 1 if i % 2 else -1
        x, y = x + art.rng.uniform(-0.03, 0.03), y + side * art.rng.uniform(0.5, 1) * spread
        img = sparkles(img, ((x, y, art.rng.uniform(0.02, 0.045) * (1.1 - 0.4 * t)),))
    return img


def rainbow(t):
    return tuple(int(v * 255) for v in colorsys.hsv_to_rgb(t * 6 / 7, 0.75, 1))


# --- mermaid tails ---------------------------------------------------------------------------------

def tail(name, main, accent, background, seed, stars):
    fin = accent
    img = halo(stage(background, seed), background, strength=0.5)
    path = cubic((0.6, 0.17), (0.72, 0.46), (0.42, 0.46), (0.45, 0.68))
    left, right = sides(path, lambda t: 0.125 * (1 - t) ** 0.8 + 0.03 + 0.012 * math.sin(math.pi * t))
    whole = left + right[::-1]
    T = rotated(0, 0, 0)

    # Fluke: two wide fins spreading from the end of the tail.
    ex, ey = path[-1]
    lobes = []
    for s in (-1, 1):
        outer = cubic((ex, ey - 0.03), (ex + s * 0.08, ey - 0.03), (ex + s * 0.17, ey - 0.02), (ex + s * 0.29, ey - 0.09), 24)
        inner = cubic((ex + s * 0.29, ey - 0.09), (ex + s * 0.27, ey + 0.14), (ex + s * 0.13, ey + 0.22), (ex, ey + 0.09), 24)
        lobes.append(outer + inner)
    img = glow(img, lambda d: [d.polygon([art.P(*p) for p in lobe], fill=fin) for lobe in lobes], 0.035, 0.8)
    img = shapes(img, T, [("poly", lobe, fin) for lobe in lobes])

    def rays(d):
        for s in (-1, 1):
            for k in range(5):
                a = math.radians(-12 + k * 17)
                end = (ex + s * math.cos(a) * 0.21, ey + 0.015 + math.sin(a) * 0.13)
                d.line([art.P(ex + s * 0.02, ey + 0.01), art.P(*end)], fill=mix(fin, main, 0.55), width=int(0.006 * art.S))

    img = paste(img, rays)
    img = shapes(img, T, [("poly", whole, main)])

    # Body colour shifts toward the accent on the way down, with rows of scales and a soft shine.
    skin = art.layer()
    d = ImageDraw.Draw(skin)
    n = len(path) - 1
    for i in range(n):
        d.polygon([art.P(*p) for p in (left[i], left[i + 1], right[i + 1], right[i])], fill=mix(main, accent, i / n * 0.45) + (255,))
    for row, i in enumerate(range(3, n, 4)):
        (lx, ly), (rx, ry) = left[i], right[i]
        for k in range(-1, 6):
            t = (k + (0.5 if row % 2 else 0)) / 5
            x, y = lx + (rx - lx) * t, ly + (ry - ly) * t
            r = math.hypot(rx - lx, ry - ly) / 5 * 0.62
            d.arc(box(x - r, y - r, x + r, y + r), 10, 170, fill=mix(accent, (255, 255, 255), 0.15) + (190,), width=int(0.0065 * art.S))
    shade = [(x + (cx - x) * 0.55, y + (cy - y) * 0.55) for (x, y), (cx, cy) in zip(left, path)]
    d2 = art.layer()
    ImageDraw.Draw(d2).polygon([art.P(*p) for p in left + shade[::-1]], fill=(0, 0, 20, 70))
    skin = Image.alpha_composite(skin, d2)
    mask = Image.new("L", (art.CW, art.CH), 0)
    ImageDraw.Draw(mask).polygon([art.P(*p) for p in whole], fill=255)
    skin.putalpha(Image.composite(skin.getchannel("A"), Image.new("L", mask.size, 0), mask))
    img = Image.alpha_composite(img, skin)

    # Belt of shells at the waist.
    (ax, ay), (bx, by) = left[0], right[0]
    img = glow(img, lambda d: d.line([art.P(ax, ay), art.P(bx, by)], fill=accent, width=int(0.06 * art.S)), 0.025, 0.7)
    img = shapes(img, T, [("ball", ax + (bx - ax) * k / 6, ay + (by - ay) * k / 6 + (0.012 if k % 2 else 0), 0.033,
                           accent if k % 2 else mix(accent, (255, 255, 255), 0.35)) for k in range(7)], 0.01)
    save(sparkles(img, stars), name)


# --- crown and wings --------------------------------------------------------------------------------

def coral_crown():
    main, accent = (255, 110, 130), (255, 225, 170)
    dark = mix(main, (90, 10, 50), 0.45)
    img = halo(stage((200, 80, 110), 41), main, strength=0.55)
    T = rotated(0.5, 0.64, 0)
    back, front, tips = [], [], []
    for i in range(9):  # nine branches around a ring, seen a little from above
        a = math.radians(i * 40 + 90)
        x, y = 0.29 * math.cos(a), 0.075 * math.sin(a)
        tall = (0.4, 0.24, 0.32, 0.2, 0.34, 0.34, 0.2, 0.32, 0.24)[i]
        tx, ty = x * 1.22, y - tall
        near = math.sin(a) > -0.1
        colour = main if near else dark
        foot = y if near else 0.06  # far branches run down behind the ring
        branch = [("poly", [(x - 0.026, foot), (tx - 0.015, ty), (tx + 0.015, ty), (x + 0.026, foot)], colour)]
        for s, h in ((-1, 0.45), (1, 0.65)):  # side twigs, like real coral
            bx, by = x + (tx - x) * h, y + (ty - y) * h
            branch.append(("poly", [(bx, by + 0.02), (bx + s * 0.052, by - 0.052), (bx + s * 0.034, by - 0.062), (bx, by - 0.018)], colour))
        tip = ("ball", tx, ty, 0.034, accent if near else mix(accent, dark, 0.35))
        (front if near else back).extend(branch + [tip])
        tips.append((0.5 + tx, 0.64 + ty))
    img = glow(img, lambda d: [d.ellipse(box(x - 0.06, y - 0.06, x + 0.06, y + 0.06), fill=(255, 190, 120)) for x, y in tips], 0.03, 0.8)
    img = shapes(img, T, back, 0.011)
    # Ring: the front half in front of the far branches.
    ring = [(0.325 * math.cos(math.radians(a)), 0.085 * math.sin(math.radians(a)) - 0.025) for a in range(0, 181, 5)]
    ring += [(0.325 * math.cos(math.radians(a)), 0.085 * math.sin(math.radians(a)) + 0.055) for a in range(180, -1, -5)]
    img = shapes(img, T, front, 0.011)
    img = shapes(img, T, [("poly", ring, main)] + [
        ("ball", 0.3 * math.cos(math.radians(a)), 0.085 * math.sin(math.radians(a)) + 0.015, 0.028, accent) for a in range(15, 166, 25)], 0.011)
    save(sparkles(img, ((0.24, 0.2, 0.04), (0.78, 0.17, 0.035))), "coral_crown")


def diver_back(img, y=0.53):
    """A diver from behind, so wings have something to hang on."""
    return shapes(img, rotated(0.5, y, 0), [
        ("poly", rounded(-0.075, 0.1, -0.008, 0.29, 0.025), SUIT),
        ("poly", rounded(0.008, 0.1, 0.075, 0.29, 0.025), SUIT_DARK),
        ("poly", rounded(-0.095, -0.07, 0.095, 0.15, 0.045), SUIT),
        ("poly", rounded(-0.048, -0.05, 0.048, 0.125, 0.035), SUIT_LIGHT),
        ("ball", 0, -0.135, 0.085, (214, 168, 84)),
        ("ball", -0.028, -0.163, 0.03, (255, 228, 160), "flat"),
    ], 0.012)


def manta_wings():
    main, accent = (30, 60, 110), (80, 220, 255)
    img = halo(stage((40, 110, 160), 42), accent, 0.36, 0.4)
    T = rotated(0.5, 0.5, 0)
    parts, edges, glows = [], [], []
    for s in (-1, 1):
        top = cubic((s * 0.04, -0.06), (s * 0.14, -0.26), (s * 0.3, -0.24), (s * 0.43, -0.02), 40)
        bottom = cubic((s * 0.43, -0.02), (s * 0.3, 0.0), (s * 0.2, 0.06), (s * 0.04, 0.2), 40)
        parts.append(("poly", top + bottom, main))
        inner = [(x * 0.86 + s * 0.01, y * 0.72 + 0.02) for x, y in top + bottom]
        parts.append(("poly", inner, mix(main, (70, 130, 190), 0.45), "flat"))
        left, right = sides(top, lambda t: 0.006 + 0.015 * math.sin(math.pi * min(1, t + 0.08)))
        edges.append(("poly", left + right[::-1], accent, "flat"))
        for k in (0.3, 0.52, 0.74):  # glowing veins
            x, y = top[int(k * 40)]
            edges.append(("poly", [(s * 0.07, 0.06), (x * 0.93, y * 0.72), (s * 0.075, 0.072)], accent, "flat"))
        edges.append(("ball", s * 0.425, -0.02, 0.027, (190, 245, 255)))
        glows.append(left + right[::-1])
    img = glow(img, lambda d: [d.polygon([T(*p) for p in g], fill=accent) for g in glows], 0.03, 1.5)
    img = shapes(img, T, parts)
    img = shapes(img, T, edges, 0.008)
    save(diver_back(img), "manta_wings")


def seraph_wings():
    main, accent = (255, 240, 200), (160, 110, 255)
    img = halo(stage((110, 80, 190), 43), (255, 225, 160), 0.36, 0.45)
    T = rotated(0.5, 0.49, 0)
    wings = []
    for level in (3, 2, 1):  # three pairs, the longest on top
        long = (0.42, 0.4, 0.33)[level - 1]
        tilt = (40, 5, -30)[level - 1]
        for s in (-1, 1):
            a = math.radians(tilt)
            ox, oy = s * 0.035, -0.06 + level * 0.035
            cx, cy = ox + s * math.cos(a) * long / 2, oy - math.sin(a) * long / 2
            turn = -s * tilt
            ux, uy = s * math.sin(a), math.cos(a)  # toward the underside of the wing
            wings.append([
                ("poly", leaf(cx + ux * 0.03, cy + uy * 0.034, long * 0.42, 0.05, turn), accent),
                ("poly", leaf(cx, cy, long / 2, 0.054, turn), main),
                ("poly", leaf(cx - ux * 0.016, cy - uy * 0.016, long * 0.38, 0.018, turn), (255, 255, 244), "flat"),
            ])
    img = glow(img, lambda d: [d.polygon([T(*p) for p in w[1][1]], fill=(190, 150, 110)) for w in wings], 0.035, 0.9)
    for w in wings:
        img = shapes(img, T, w, 0.01)
    img = diver_back(img)
    save(sparkles(img, ((0.5, 0.15, 0.045), (0.2, 0.78, 0.03), (0.8, 0.78, 0.03))), "seraph_wings")


if __name__ == "__main__":
    trail("trail_bubbles", (60, 150, 200), 31, bubble_stream)
    trail("trail_coral", (130, 60, 80), 32, lambda i: ribbon(i, lambda t: mix((255, 120, 110), (255, 190, 90), t)))
    trail("trail_aurora", (40, 90, 120), 33, lambda i: ribbon(i, lambda t: mix((80, 255, 190), (150, 100, 255), t)))
    trail("trail_gold", (120, 90, 40), 34,
          lambda i: sparks(ribbon(i, lambda t: mix((255, 215, 90), (255, 245, 190), t), 0.05), 18, 0.11))
    trail("trail_rainbow", (60, 60, 110), 35, lambda i: sparks(ribbon(i, rainbow, 0.11), 8, 0.16))
    tail("mermaid_tail", (40, 190, 180), (120, 240, 220), (40, 120, 150), 36, ((0.3, 0.3, 0.04), (0.8, 0.62, 0.035)))
    tail("royal_tail", (110, 60, 200), (255, 205, 80), (100, 60, 150), 37, ((0.3, 0.28, 0.05), (0.82, 0.6, 0.04)))
    coral_crown()
    manta_wings()
    seraph_wings()
