#!/usr/bin/env python3
"""Draw the orange cat's 32x36 pixel art, manifest, and enlarged contact sheets.

Run with ``python3 -I tools/gen_cat.py`` from any directory. Only the standard
library is needed. Shapes use a one-pixel contour and deliberately placed colour
planes; faces are drawn on a clean head, never over a previous pair of eyes.
Old, unreferenced frame filenames are intentionally kept for other collaborators.
"""
from pathlib import Path
import json
import struct
import zlib

W, H = 32, 36
HERE = Path(__file__).resolve().parent
PACK = HERE.parent / "Resources" / "Pets" / "orange-cat"

PALETTE = {
    ".": (0, 0, 0, 0),
    "o": (73, 34, 26, 255),      # warm, single-pixel contour
    "n": (142, 79, 45, 255),     # small interior seams
    "f": (255, 158, 56, 255),    # orange fur
    "F": (255, 197, 96, 255),   # broad lit planes, no dithering
    "s": (233, 111, 40, 255),    # fur shadow
    "d": (182, 75, 29, 255),    # deliberate tabby markings
    "l": (255, 237, 207, 255),   # cream muzzle, bib, paws, tail tip
    "L": (255, 251, 237, 255),   # cream light
    "m": (228, 192, 143, 255),   # cream shadow
    "p": (250, 120, 118, 255),   # inner ears and nose
    "b": (255, 141, 132, 255),   # restrained cheek warmth
    "e": (59, 27, 22, 255),     # eyes / open mouth
    "a": (183, 94, 42, 255),    # reflected warmth at the eye bottom
    "w": (255, 250, 229, 255),  # one eye glint
    "j": (22, 188, 157, 255),   # jade collar
    "g": (255, 187, 18, 255),   # brass bell
    "t": (242, 156, 146, 255),   # tongue, never a floating effect
}


def blank(w=W, h=H, fill="."):
    return [[fill] * w for _ in range(h)]


def pixel(c, x, y, ink):
    if 0 <= y < len(c) and 0 <= x < len(c[0]):
        c[y][x] = ink


def line_points(a, b):
    x, y = a
    end_x, end_y = b
    dx, dy = abs(end_x - x), -abs(end_y - y)
    sx, sy = (1 if x < end_x else -1), (1 if y < end_y else -1)
    error = dx + dy
    points = []
    while True:
        points.append((x, y))
        if (x, y) == (end_x, end_y):
            return points
        twice = 2 * error
        if twice >= dy:
            error += dy
            x += sx
        if twice <= dx:
            error += dx
            y += sy


def path_points(points):
    out = []
    for a, b in zip(points, points[1:]):
        out.extend(line_points(a, b)[:-1])
    return out + [points[-1]]


def expanded(mask, radius=1):
    return {(x + dx, y + dy) for x, y in mask
            for dy in range(-radius, radius + 1)
            for dx in range(-radius, radius + 1)
            if dx * dx + dy * dy <= radius * radius}


def boundary(mask):
    return {(x, y) for x, y in mask
            if any((x + dx, y + dy) not in mask
                   for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)))}


def paint(c, mask, ink, clip=None):
    for x, y in mask if clip is None else mask & clip:
        pixel(c, x, y, ink)


def silhouette(c, mask, ink="f"):
    rim = boundary(mask)
    paint(c, mask, ink)
    paint(c, rim, "o")
    return mask - rim


def rectangle(x0, y0, x1, y1):
    return {(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)}


def rect(c, x0, y0, x1, y1, ink, clip=None):
    paint(c, rectangle(x0, y0, x1, y1), ink, clip)


def polygon(points):
    mask = set(path_points(points + [points[0]]))
    for y in range(min(p[1] for p in points), max(p[1] for p in points) + 1):
        crossings = []
        for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
            if (ay <= y < by) or (by <= y < ay):
                crossings.append(ax + (y - ay) * (bx - ax) / (by - ay))
        crossings.sort()
        for left, right in zip(crossings[::2], crossings[1::2]):
            for x in range(int(left + 0.9999), int(right) + 1):
                mask.add((x, y))
    return mask


def poly(c, points, ink, clip=None):
    paint(c, polygon(points), ink, clip)


def oval(x0, y0, x1, y1):
    rx, ry = (x1 - x0 + 1) / 2, (y1 - y0 + 1) / 2
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    return {(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1)
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1}


def stroke(c, points, ink, clip=None):
    paint(c, set(path_points(points)), ink, clip)


def tube(c, points, radius=2, ink="f", cream_tip=False):
    path = path_points(points)
    mask = expanded(set(path), radius)
    inside = silhouette(c, mask, ink)
    # A single connected lit edge, rather than an automatic shading texture.
    paint(c, {(x - 1, y) for x, y in path}, "F" if ink == "f" else ink, inside)
    if cream_tip:
        paint(c, expanded(set(path[-3:]), max(1, radius - 1)), "l", inside)
    return inside


def paw(c, x, bottom, raised=False):
    inside = silhouette(c, oval(x - 2, bottom - 3, x + 2, bottom), "l")
    rect(c, x - 1, bottom - 2, x, bottom - 2, "L", inside)
    pixel(c, x + 1, bottom - 1, "p" if raised else "m")


# Head silhouette: triangular ears, rounded cheek tufts, a real jaw under them.
# Coordinates are local, so head movement never drags the paws off the baseline.
FRONT_ROWS = [
    [(4, 4), (21, 21)], [(4, 5), (20, 21)],
    [(3, 6), (19, 22)], [(3, 7), (18, 22)],
    [(3, 22)], [(2, 23)], [(2, 23)], [(1, 24)], [(1, 24)],
    [(0, 25)], [(0, 25)], [(0, 25)], [(0, 25)], [(0, 25)],
    [(1, 24)], [(1, 24)], [(2, 23)], [(3, 22)], [(5, 20)], [(7, 18)],
]
SIDE_ROWS = [
    [(10, 10)], [(9, 11)], [(3, 3), (9, 12)], [(3, 5), (8, 12)],
    [(2, 13)], [(2, 15)], [(1, 16)], [(1, 17)], [(0, 18)],
    [(0, 18)], [(0, 18)], [(0, 18)], [(0, 19)], [(0, 19)],
    [(1, 19)], [(1, 18)], [(2, 17)], [(4, 15)], [(6, 13)],
]


def row_mask(rows, ox, oy, ear=0):
    mask = set()
    for y, spans in enumerate(rows):
        for left, right in spans:
            if ear and y < 2 and ((ear < 0 and right < 10) or (ear > 0 and left > 15)):
                continue
            mask.update((ox + x, oy + y) for x in range(left, right + 1))
    return mask


def eye(c, x, y, mode="open", gaze=0, small=False):
    if mode == "closed":
        stroke(c, [(x, y + 1), (x + 1, y + 2), (x + 2, y + 2), (x + 3, y + 1)], "e")
    elif mode == "happy":
        stroke(c, [(x, y + 2), (x + 1, y + 1), (x + 2, y + 1), (x + 3, y + 2)], "e")
    elif mode == "half":
        rect(c, x, y + 1, x + 3, y + 1, "n")
        rect(c, x + 1, y + 2, x + 2, y + 3, "e")
        pixel(c, x + 1, y + 2, "w")
    else:
        x += gaze
        height = 5
        mask = oval(x, y - (mode == "wide"), x + (2 if small else 3), y + height - 1)
        paint(c, mask, "e")
        # Keep the glint inside the dark eye, so its silhouette stays an oval.
        pixel(c, x + 1, y + 1, "w")
        if not small:
            pixel(c, x + 2, y + height - 2, "a")


def collar(c, x, y, side=False):
    left, right = (-7, 1) if side else (-5, 4)
    rect(c, x + left, y, x + right, y + 1, "o")
    rect(c, x + left + 1, y, x + right - 1, y, "j")
    for dy, row in enumerate((".ooo.", "owggo", "ogego", ".oeo.")):
        for dx, ink in enumerate(row):
            if ink != ".":
                pixel(c, x - 2 + dx, y + dy, ink)


def front_head(c, ox=2, oy=7, eyes="open", mouth="smile", gaze=0, ear=0):
    collar(c, ox + 13, oy + 20)
    inside = silhouette(c, row_mask(FRONT_ROWS, ox, oy, ear))
    def patch(points, ink):
        poly(c, [(ox + x, oy + y) for x, y in points], ink, inside)
    def box(x0, y0, x1, y1, ink):
        rect(c, ox + x0, oy + y0, ox + x1, oy + y1, ink, inside)

    patch([(3, 5), (10, 4), (17, 5), (17, 7), (8, 7), (4, 10), (2, 10)], "F")
    patch([(23, 7), (24, 9), (24, 14), (21, 17), (17, 18), (7, 18),
           (5, 17), (18, 17), (22, 14)], "s")
    box(1, 10, 2, 12, "F")
    patch([(4, 3), (5, 4), (7, 5), (5, 6), (4, 5)], "p")
    patch([(20, 3), (21, 2), (21, 5), (19, 6), (18, 5)], "p")
    # Just three forehead bars and two short cheek stripes: readable at 1x.
    box(10, 5, 11, 7, "d")
    box(13, 4, 14, 6, "d")
    box(17, 5, 18, 7, "d")
    box(1, 11, 3, 11, "d")
    box(22, 11, 24, 11, "d")
    box(2, 13, 3, 13, "s")
    box(22, 13, 23, 13, "d")
    box(6, 7, 7, 7, "L")
    box(18, 7, 19, 7, "L")
    patch([(4, 14), (9, 14), (12, 11), (13, 11), (16, 14), (21, 14),
           (22, 16), (18, 18), (7, 18), (3, 16)], "L")
    box(3, 14, 5, 15, "b")
    box(20, 14, 22, 15, "b")
    # Clean cream cheeks are laid down before any nose, mouth, or eyes.
    patch([(11, 13), (14, 13), (15, 14), (16, 14), (17, 15), (17, 16),
           (15, 18), (10, 18), (8, 16), (8, 15), (10, 14)], "l")
    box(10, 14, 11, 15, "L")
    box(14, 14, 15, 15, "L")
    box(11, 18, 14, 18, "m")
    left_eye, right_eye = eyes if isinstance(eyes, tuple) else (eyes, eyes)
    eye(c, ox + 5, oy + 10, left_eye, gaze)
    eye(c, ox + 17, oy + 10, right_eye, gaze)
    box(12, 14, 13, 14, "p")
    if mouth in ("o", "yawn", "yelp"):
        width, height = {"o": (3, 3), "yawn": (5, 4), "yelp": (4, 3)}[mouth]
        mx = ox + 13 - width // 2
        paint(c, oval(mx, oy + 15, mx + width - 1, oy + 14 + height), "e")
        if mouth != "o":
            rect(c, mx + 1, oy + 13 + height, mx + width - 2, oy + 13 + height, "t")
    else:
        box(12, 15, 13, 15, "n")
        box(11, 16, 11, 16, "n")
        box(14, 16, 14, 16, "n")
        if mouth == "smile" and eyes in ("happy", "open"):
            box(12, 16, 13, 16, "t")
            box(12, 17, 13, 17, "n")
        if mouth == "lick":
            rect(c, ox + 14, oy + 17, ox + 15, oy + 18, "t")


def side_head(c, ox=11, oy=8, eyes="open", mouth="smile"):
    collar(c, ox + 11, oy + 19, side=True)
    inside = silhouette(c, row_mask(SIDE_ROWS, ox, oy))
    def patch(points, ink):
        poly(c, [(ox + x, oy + y) for x, y in points], ink, inside)
    def box(x0, y0, x1, y1, ink):
        rect(c, ox + x0, oy + y0, ox + x1, oy + y1, ink, inside)
    patch([(3, 5), (9, 4), (12, 5), (15, 7), (13, 8), (5, 8), (2, 10)], "F")
    patch([(1, 11), (3, 15), (8, 17), (13, 17), (13, 18), (6, 18), (1, 15)], "s")
    patch([(10, 3), (11, 4), (11, 6), (9, 7), (9, 5)], "p")
    box(3, 4, 4, 5, "s")
    box(5, 7, 6, 8, "d")
    box(8, 6, 9, 7, "d")
    box(2, 11, 4, 11, "d")
    box(3, 13, 5, 13, "d")
    patch([(14, 11), (17, 11), (18, 12), (18, 14), (16, 16), (12, 16),
           (11, 15), (12, 13)], "l")
    box(14, 12, 16, 12, "L")
    box(8, 14, 10, 14, "b")
    eye(c, ox + 10, oy + 9, eyes)
    eye(c, ox + 16, oy + 9, eyes, small=True)
    box(18, 12, 18, 12, "p")
    if mouth == "o":
        box(16, 14, 17, 15, "e")
    else:
        stroke(c, [(ox + 17, oy + 14), (ox + 16, oy + 15), (ox + 15, oy + 15)], "n")


def curled_tail(c, phase=0):
    # A readable open curl with a cream tip, separate from the round haunch.
    variants = [
        [(22, 32), (26, 32), (29, 30), (30, 27), (30, 25), (28, 23), (25, 23), (24, 25), (26, 26)],
        [(22, 32), (26, 32), (29, 30), (30, 27), (30, 24), (28, 22), (26, 22), (25, 24), (26, 25)],
        [(22, 32), (26, 32), (29, 30), (30, 27), (30, 25), (28, 23), (26, 23), (25, 25), (27, 26)],
        [(22, 32), (26, 32), (29, 30), (30, 28), (30, 26), (28, 24), (25, 24), (24, 26), (26, 27)],
    ]
    points = path_points(variants[phase % 4])
    inside = silhouette(c, expanded(set(points)), "f")
    paint(c, set(points[:5]), "s", inside)
    paint(c, set(points[8:10]), "d", inside)
    paint(c, set(points[-4:]), "l", inside)
    pixel(c, *points[-1], "L")


def seated_body(c, breath=0, paws="down"):
    top = 23 - breath
    mask = polygon([(12, top), (18, top), (21, 25), (22, 28), (24, 31),
                    (24, 33), (22, 35), (8, 35), (6, 33), (7, 30), (9, 26)])
    inside = silhouette(c, mask)
    poly(c, [(9, 26), (11, top + 1), (15, top + 1), (12, 29), (8, 31), (8, 33)], "F", inside)
    poly(c, [(21, 27), (21, 31), (23, 32), (22, 34), (10, 34), (9, 33), (19, 33)], "s", inside)
    poly(c, [(12, top + 1), (18, top + 1), (19, 27), (17, 30), (13, 30), (11, 27)], "l", inside)
    rect(c, 13, top + 1, 16, 26, "L", inside)
    stroke(c, [(8, 31), (10, 30), (11, 31), (11, 33)], "d", inside)
    stroke(c, [(22, 31), (21, 30), (20, 31)], "d", inside)
    # Separate front legs in front of the belly; haunches remain behind them.
    for x in (13, 18):
        if paws != "down" and ((paws == "right" and x == 18) or paws == "both"):
            continue
        rect(c, x - 2, 28, x + 1, 33, "f", inside)
        stroke(c, [(x - 2, 28), (x - 2, 32)], "n", inside)
        paw(c, x, 35)


def seated(*, head_x=0, head_y=0, breath=0, tail=0, eyes="open", mouth="smile", gaze=0, ear=0, arm=None):
    c = blank()
    curled_tail(c, tail)
    seated_body(c, breath, "right" if arm else "down")
    front_head(c, 2 + head_x, 7 + head_y, eyes, mouth, gaze, ear)
    if arm:
        tube(c, [(18, 30), (20, 27), arm], cream_tip=True)
        paw(c, arm[0], arm[1] + 1, raised=True)
    return c


def happy_pose(index):
    if index in (0, 5):
        return seated(tail=0 if index == 0 else 1)
    if index in (1, 4):
        return seated(head_y=1 if index == 1 else 0, eyes="happy", tail=3 if index == 1 else 2, breath=1)
    c = blank()
    curled_tail(c, 1 if index == 2 else 2)
    seated_body(c, 1, "both")
    front_head(c, 2, 6, "happy", "o" if index == 3 else "smile")
    for points in ([(12, 29), (9, 27), (7, 24 - (index == 3))],
                   [(18, 29), (22, 27), (24, 24 - (index == 2))]):
        tube(c, points, cream_tip=True)
        paw(c, points[-1][0], points[-1][1] + 1, raised=True)
    return c


def walk_tail(c, phase, lift=0):
    tip = [0, 0, 1, 1, 0, -1, -1, 0][phase % 8]
    points = [(8, 28 - lift), (5, 26 - lift), (3, 23 - lift),
              (3, 19 - lift), (5, 17 - lift + tip), (7, 18 - lift + tip), (7, 20 - lift + tip)]
    path = path_points(points)
    inside = silhouette(c, expanded(set(path)), "f")
    paint(c, set(path[:4]), "s", inside)
    paint(c, set(path[7:9]), "d", inside)
    paint(c, set(path[-4:]), "l", inside)


def leg(c, hip, elbow, foot, far=False):
    inside = tube(c, [hip, elbow, (foot[0], foot[1] - 1)], radius=2, ink="s" if far else "f")
    rect(c, foot[0] - 1, foot[1] - 3, foot[0] + 1, foot[1] - 1, "m" if far else "l", inside)
    paw(c, foot[0] + 1, foot[1])
    if far:
        paint(c, rectangle(foot[0], foot[1] - 2, foot[0] + 2, foot[1] - 1), "m", inside)


def walking(phase):
    c = blank()
    bob = [0, 1, 1, 0, 0, -1, -1, 0][phase]
    sway = [0, 0, 0, -1, -1, 0, 0, 0][phase]
    # Each planted paw travels six pixels backwards relative to the body
    # over four frames. Diagonal pairs share this path, half a cycle apart.
    stride_x = [3, 2, 0, -1, -3, -2, 0, 2]
    paw_y = [35, 35, 35, 35, 35, 32, 32, 33]
    opposite = (phase + 4) % 8
    walk_tail(c, phase)
    # Rear legs first. The supporting pairs alternate, with lifted passing paws.
    leg(c, (18, 27 + bob), (20, 31), (22 + stride_x[opposite], paw_y[opposite]), True)
    leg(c, (10, 27 + bob), (11, 31), (10 + stride_x[phase], paw_y[phase]), True)
    inside = silhouette(c, polygon([(8, 21 + bob), (15, 21 + bob), (21 + sway, 23 + bob),
                                  (24, 27 + bob), (21, 31 + bob), (9, 31 + bob),
                                  (5, 28 + bob), (5, 25 + bob)]))
    poly(c, [(8, 22 + bob), (15, 22 + bob), (18, 24 + bob), (7, 25 + bob)], "F", inside)
    poly(c, [(6, 28 + bob), (11, 30 + bob), (21, 29 + bob), (21, 31 + bob), (9, 31 + bob)], "s", inside)
    poly(c, [(18, 25 + bob), (22, 25 + bob), (22, 29 + bob), (17, 30 + bob), (15, 29 + bob)], "l", inside)
    stroke(c, [(9, 23 + bob), (10, 25 + bob), (12, 26 + bob)], "d", inside)
    stroke(c, [(13, 23 + bob), (14, 25 + bob)], "d", inside)
    leg(c, (10, 27 + bob), (9, 31 + (phase in (1, 2))),
        (10 + stride_x[opposite], paw_y[opposite]))
    leg(c, (21 + sway, 27 + bob), (22 + sway, 30 + (phase in (1, 2))),
        (23 + stride_x[phase], paw_y[phase]))
    side_head(c, 11 + sway, 8 + bob)
    return c


def sleeping(phase):
    c = blank()
    breath = [0, 1, 1, 0][phase]
    inside = silhouette(c, oval(6, 20 - breath, 30, 35))
    poly(c, [(10, 22 - breath), (19, 21 - breath), (25, 23 - breath), (24, 25),
             (15, 25), (9, 28)], "F", inside)
    poly(c, [(28, 24), (29, 28), (28, 32), (23, 34), (11, 34), (10, 33), (24, 32)], "s", inside)
    stroke(c, [(24, 23 - breath), (25, 25), (27, 26)], "d", inside)
    stroke(c, [(25, 28), (27, 29), (27, 30)], "d", inside)
    paw(c, 12, 34)
    rows = [
        [(3, 3), (14, 14)], [(3, 4), (13, 14)], [(2, 5), (12, 15)],
        [(2, 16)], [(1, 17)], [(0, 18)], [(0, 18)], [(0, 18)],
        [(0, 19)], [(0, 19)], [(1, 18)], [(1, 18)], [(2, 17)], [(4, 16)], [(6, 13)],
    ]
    ox, oy = 3, 17 - (phase == 2)
    face = silhouette(c, row_mask(rows, ox, oy))
    poly(c, [(ox + 3, oy + 4), (ox + 9, oy + 3), (ox + 15, oy + 5),
             (ox + 13, oy + 6), (ox + 3, oy + 6)], "F", face)
    poly(c, [(ox + 2, oy + 10), (ox + 6, oy + 13), (ox + 13, oy + 13),
             (ox + 13, oy + 14), (ox + 5, oy + 13)], "s", face)
    rect(c, ox + 3, oy + 3, ox + 4, oy + 4, "p", face)
    rect(c, ox + 13, oy + 2, ox + 14, oy + 4, "p", face)
    rect(c, ox + 8, oy + 4, ox + 9, oy + 5, "d", face)
    rect(c, ox + 12, oy + 5, ox + 13, oy + 6, "d", face)
    paint(c, oval(ox + 7, oy + 9, ox + 14, oy + 12), "l", face)
    rect(c, ox + 3, oy + 10, ox + 5, oy + 10, "b", face)
    rect(c, ox + 15, oy + 10, ox + 17, oy + 10, "b", face)
    eye(c, ox + 4, oy + 7, "closed")
    eye(c, ox + 13, oy + 7, "closed")
    rect(c, ox + 10, oy + 10, ox + 11, oy + 10, "p", face)
    pixel(c, ox + 10, oy + 11, "n")
    # The thick tail wraps around the feet, completing the sleeping circle.
    tail = tube(c, [(28, 28), (28, 31), (25, 33), (20, 34), (12, 34), (8, 33),
                    (6, 31 + (phase == 3))], radius=1, cream_tip=True)
    rect(c, 22, 33, 23, 34, "d", tail)
    rect(c, 15, 33, 16, 34, "s", tail)
    return c


def dangling(phase):
    c = blank()
    sway = [-1, 0, 1][phase]
    tube(c, [(19, 29), (23, 30), (25 + sway, 32), (25 + sway, 34), (23 + sway, 34)], radius=1, cream_tip=True)
    inside = silhouette(c, polygon([(12, 21), (18, 21), (21, 26), (20, 32),
                                   (18, 34), (12, 34), (10, 31), (10, 26)]))
    rect(c, 11, 24, 13, 30, "F", inside)
    rect(c, 18, 25, 20, 32, "s", inside)
    poly(c, [(13, 23), (17, 23), (18, 29), (16, 32), (13, 30)], "l", inside)
    for x, dx in ((13, -1), (18, 1)):
        tube(c, [(x, 30), (x + dx, 33)], radius=2)
        paw(c, x + dx, 35)
    tube(c, [(10, 23), (8 + sway, 27), (9 + sway, 31)], cream_tip=True)
    paw(c, 9 + sway, 32)
    tube(c, [(21, 23), (23 + sway, 27), (22 + sway, 31)], cream_tip=True)
    paw(c, 22 + sway, 32)
    front_head(c, 2 + sway, 3, "wide", "o", ear=-1 if phase == 0 else 1)
    return c


def falling(phase):
    c = blank()
    curled_tail(c, [1, 0, 2][phase])
    inside = silhouette(c, polygon([(12, 23), (19, 23), (22, 27), (23, 31),
                                   (19, 33), (12, 33), (8, 31), (9, 27)]))
    poly(c, [(12, 25), (18, 25), (20, 29), (17, 32), (12, 31), (11, 28)], "l", inside)
    for x, end_x in ((12, 8 - (phase == 2)), (19, 24 + (phase == 0))):
        tube(c, [(x, 30), (end_x, 33)], radius=2)
        paw(c, end_x, 35, raised=True)
    front_head(c, 2, 6 + (phase == 1), "wide", "yelp")
    for points in ([(10, 27), (7, 27), (4, 24 + phase)],
                   [(21, 27), (25, 27), (28, 25 - phase)]):
        tube(c, points, cream_tip=True)
        paw(c, points[-1][0], points[-1][1] + 1, raised=True)
    return c


def grooming(phase):
    poses = [
        {},
        dict(eyes="half", head_y=1, arm=(21, 27), tail=1),
        dict(eyes=("half", "happy"), head_x=-1, head_y=1, mouth="lick", arm=(19, 24), tail=1),
        dict(eyes="closed", head_x=-1, mouth="lick", arm=(21, 22), tail=2),
        dict(eyes=("half", "closed"), head_x=-1, arm=(25, 20), tail=2),
        dict(eyes="closed", head_x=-1, head_y=1, arm=(23, 16), tail=3),
        dict(eyes="happy", head_y=1, arm=(21, 25), tail=1),
        {},
    ]
    return seated(**poses[phase])


def stretching(phase):
    if phase in (0, 7):
        return seated()
    if phase == 1:
        return seated(head_y=1, eyes="half", breath=1, tail=1)
    if phase == 6:
        return seated(head_y=-1, eyes="happy", breath=1, tail=2)
    c = blank()
    deep = {2: 0, 3: 1, 4: 2, 5: 0}[phase]
    walk_tail(c, phase, lift=1)
    leg(c, (10, 26), (10, 30), (9, 35), True)
    inside = silhouette(c, polygon([(8, 22), (12, 22), (17, 25 + deep), (23, 28 + deep),
                                   (23, 32), (18, 32), (12, 28), (7, 28), (5, 26)]))
    poly(c, [(8, 23), (12, 23), (17, 27 + deep), (13, 27), (7, 25)], "F", inside)
    stroke(c, [(9, 23), (10, 25)], "d", inside)
    leg(c, (8, 27), (8, 31), (7, 35))
    tube(c, [(18, 29), (21, 32), (27, 33)], radius=2)
    paw(c, 28, 35)
    tube(c, [(15, 29), (18, 33), (23, 34)], radius=1)
    paw(c, 24, 35)
    side_head(c, 11, 11 + deep, "closed" if deep else "half")
    return c


def looking(phase):
    poses = [
        {}, dict(head_x=-1, eyes="half", gaze=-1, tail=1),
        dict(head_x=-1, gaze=-1, ear=-1, tail=1),
        dict(head_x=-1, head_y=-1, gaze=-1, tail=2),
        dict(head_x=1, head_y=-1, gaze=1, tail=2),
        dict(head_x=1, gaze=1, ear=1, tail=3),
        dict(eyes="half", tail=1), {},
    ]
    return seated(**poses[phase])


def yawning(phase):
    poses = [
        {}, dict(eyes="half", head_y=1, tail=1),
        dict(eyes="closed", mouth="o", head_y=0, breath=1, tail=1),
        dict(eyes="closed", mouth="yawn", head_y=-1, breath=1, tail=2),
        dict(eyes="closed", mouth="yawn", head_y=0, breath=1, tail=2),
        dict(eyes="happy", mouth="o", head_y=1, tail=3),
        dict(eyes="half", head_y=1, tail=1), {},
    ]
    return seated(**poses[phase])


def make_frames():
    # These are authored poses. Timing below reuses them for deliberate holds.
    return {
        "idle": [seated(), seated(tail=1, breath=1), seated(tail=2, breath=1, head_y=-1),
                 seated(tail=2, breath=1), seated(tail=3, ear=1), seated(tail=1)],
        "blink": [seated(eyes="half"), seated(eyes="closed"), seated(eyes="half", tail=1)],
        "walk": [walking(i) for i in range(8)],
        "sleep": [sleeping(i) for i in range(4)],
        "happy": [happy_pose(i) for i in range(6)],
        "drag": [dangling(i) for i in range(3)],
        "fall": [falling(i) for i in range(3)],
        "groom": [grooming(i) for i in range(8)],
        "stretch": [stretching(i) for i in range(8)],
        "look": [looking(i) for i in range(8)],
        "yawn": [yawning(i) for i in range(8)],
    }


# Explicit exposure lists give anticipation, action, and a quiet return to idle.
# The manifest protocol uses a fixed fps, so a held pose repeats its filename.
TIMING = {
    "idle": (4, True, [0] * 5 + [1] * 4 + [2] * 3 + [3] * 4 + [4] + [5] * 3 + [0] * 4),
    "blink": (12, False, [0, 1, 1, 2]),
    "walk": (10, True, list(range(8))),
    "sleep": (2, True, [0] * 4 + [1] * 3 + [2] * 4 + [3] * 3),
    "happy": (8, False, [0, 1, 2, 2, 3, 3, 4, 4, 5, 5]),
    "drag": (5, True, [0, 1, 1, 2, 1, 1]),
    "fall": (7, True, [0, 1, 2, 1]),
    "groom": (8, False, [0] * 3 + [1] * 2 + [2] * 3 + [3] * 2 + [2] * 2 +
              [4] * 3 + [5] * 2 + [4] * 2 + [6] * 3 + [7] * 4),
    "stretch": (8, False, [0] * 3 + [1] * 3 + [2] * 2 + [3] * 3 + [4] * 5 +
                [3] * 2 + [5] * 2 + [6] * 3 + [7] * 4),
    "look": (8, False, [0] * 3 + [1] * 2 + [2] * 5 + [3] * 3 + [4] * 4 +
             [5] * 4 + [6] * 2 + [7] * 4),
    "yawn": (8, False, [0] * 3 + [1] * 3 + [2] * 2 + [3] * 3 + [4] * 4 +
             [5] * 3 + [6] * 3 + [7] * 4),
}


def frame_path(name, index):
    return f"frames/{name}_{index + 1:02d}.png"


def rgba(c):
    return [[PALETTE[ch] for ch in row] for row in c]


def png_chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)


def write_png(path, pixels):
    height, width = len(pixels), len(pixels[0])
    raw = b"".join(b"\x00" + bytes(channel for p in row for channel in p) for row in pixels)
    image = b"\x89PNG\r\n\x1a\n"
    image += png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    image += png_chunk(b"IDAT", zlib.compress(raw, 9))
    image += png_chunk(b"IEND", b"")
    path.write_bytes(image)


# The game props have their own 16x16 canvas; no character poses are redrawn.
GAME_DEFAULTS = {
    "snackImage": "games/snack.png", "bonusImage": "games/bonus.png",
    "catchAnimation": "happy",
    "finishLines": ["吃饱啦，喵～", "小鱼干大丰收！", "下次还要一起接！"],
}
FISH_ROWS = (
    "................", "............g...", "...........ggg..", "............g...",
    ".....oo.........", "...ooFFoo.....o.", "..oLLLLFFoo..oso", ".oLLeLLFFFoooofo",
    ".oLLLLnFFFsfffso", "..oLLLFnFooosfso", "...ooFFoo...ooso", ".....oo.......o.",
    "................", "................", "................", "................",
)


def export_game_assets():
    games_dir = PACK / "games"
    games_dir.mkdir(parents=True, exist_ok=True)
    for bonus, filename in ((False, "snack.png"), (True, "bonus.png")):
        colours = {
            ".": (0, 0, 0, 0), "o": (91, 59, 40, 255), "e": (43, 35, 29, 255),
            "L": (255, 233, 179, 255), "F": (222, 183, 121, 255),
            "f": (198, 145, 77, 255), "s": (164, 105, 54, 255),
            "n": (165, 119, 66, 255), "g": (0, 0, 0, 0),
        }
        if bonus:
            colours.update(o=(112, 66, 19, 255), L=(255, 248, 181, 255),
                           F=(255, 214, 69, 255), f=(243, 174, 36, 255),
                           s=(207, 121, 22, 255), n=(210, 141, 29, 255),
                           g=(255, 229, 108, 255))
        assert len(FISH_ROWS) == 16 and all(len(row) == 16 for row in FISH_ROWS)
        write_png(games_dir / filename, [[colours[ch] for ch in row] for row in FISH_ROWS])
    manifest_path = PACK / "pet.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    config = manifest.setdefault("games", {}).setdefault("catchSnacks", {})
    for key, value in GAME_DEFAULTS.items():
        config.setdefault(key, value)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def export_pack(groups):
    frames_dir = PACK / "frames"
    frames_dir.mkdir(parents=True, exist_ok=True)
    for name, poses in groups.items():
        for i, c in enumerate(poses):
            assert len(c) == H and all(len(row) == W for row in c)
            assert any(ch != "." for ch in c[-1]), f"{name}/{i}: missing floor baseline"
            assert all(ch in PALETTE for row in c for ch in row)
            write_png(PACK / frame_path(name, i), rgba(c))
    # Preserve the pack's speech/effects/anchors and any fields added by others.
    manifest_path = PACK / "pet.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    manifest.update(id="orange-cat", canvas={"width": W, "height": H},
                    description="戴青色铃铛项圈的卷尾橘猫：会散步、团睡、舔毛、伸懒腰、张望和打哈欠。")
    manifest.setdefault("rendering", {}).update(proceduralMotion=False, squashStretch=False)
    animations = manifest.setdefault("animations", {})
    for name, (fps, loop, sequence) in TIMING.items():
        assert set(sequence) == set(range(len(groups[name]))), f"{name}: unused authored pose"
        animations[name] = {"frames": [frame_path(name, i) for i in sequence], "fps": fps, "loop": loop}
    animations["walk"]["stridePixels"] = 12
    manifest.setdefault("behavior", {}).update(
        idleActionsEnabled=True, idleActionEvery={"min": 8, "max": 16},
        happyDuration=len(TIMING["happy"][2]) / TIMING["happy"][0],
        blinkDuration=len(TIMING["blink"][2]) / TIMING["blink"][0],
    )
    manifest["idleActions"] = [
        {"animation": "groom", "weight": 2, "cooldown": 28},
        {"animation": "stretch", "weight": 1, "cooldown": 35},
        {"animation": "look", "weight": 2, "cooldown": 20},
        {"animation": "yawn", "weight": 1, "cooldown": 40, "beforeSleep": True},
    ]
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


# A small bitmap font keeps the labelled contact sheets reproducible without PIL.
FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01111", "10000", "10000", "10000", "10000", "10000", "01111"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01111", "10000", "10000", "10111", "10001", "10001", "01110"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "10010", "10010", "01100"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "10101", "01010"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "10000", "11110", "00001", "00001", "11110"],
    "6": ["01110", "10000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
    "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    ".": ["00000", "00000", "00000", "00000", "00000", "00110", "00110"],
    " ": ["00000"] * 7,
}

BG = (247, 240, 225, 255)
INK = (84, 64, 52, 255)
MUTED = (141, 116, 92, 255)


def image_rect(image, x, y, w, h, colour):
    for yy in range(max(0, y), min(len(image), y + h)):
        image[yy][max(0, x):min(len(image[0]), x + w)] = [colour] * max(0, min(len(image[0]), x + w) - max(0, x))


def text(image, value, x, y, scale=1, colour=INK):
    for ch in value.upper():
        for dy, row in enumerate(FONT[ch]):
            for dx, bit in enumerate(row):
                if bit == "1":
                    image_rect(image, x + dx * scale, y + dy * scale, scale, scale, colour)
        x += 6 * scale


def sprite(image, c, x, y, scale=4, checker=True):
    for sy, row in enumerate(c):
        for sx, ch in enumerate(row):
            if ch == ".":
                if not checker:
                    continue
                col = (240, 233, 219, 255) if ((sx // 2 + sy // 2) % 2) else (247, 242, 230, 255)
            else:
                col = PALETTE[ch]
            image_rect(image, x + sx * scale, y + sy * scale, scale, scale, col)


def preview(groups):
    scale, left, top, gap = 4, 132, 78, 12
    cw, rh = W * scale + gap, H * scale + 40
    width, height = left + 8 * cw + 16, top + len(groups) * rh + 20
    image = [[BG] * width for _ in range(height)]
    text(image, "ORANGE CAT / POSE CONTACT SHEET", 20, 18, 2)
    text(image, "32 X 36 / 4X NEAREST / 65 AUTHORED POSES / REPEATED FRAMES HOLD THE ACTION", 20, 48, 1, MUTED)
    for row, (name, poses) in enumerate(groups.items()):
        y = top + row * rh
        fps, loop, exposures = TIMING[name]
        text(image, name, 20, y + 50, 2)
        text(image, f"{len(poses)} POSES", 20, y + 74, 1, MUTED)
        text(image, f"{fps} FPS", 20, y + 87, 1, MUTED)
        text(image, "LOOP" if loop else "ONCE", 20, y + 100, 1, MUTED)
        for i, c in enumerate(poses):
            x = left + i * cw
            sprite(image, c, x, y, scale)
            text(image, f"{i + 1:02d}", x, y + H * scale + 8, 1, MUTED)
        image_rect(image, 20, y + rh - 10, width - 40, 1, (224, 211, 191, 255))
    write_png(HERE / "preview.png", image)

    # A compact, larger showcase replaces the old documentation image.
    picks = [("IDLE", "idle", 0), ("WALK", "walk", 1), ("SLEEP", "sleep", 0),
             ("HAPPY", "happy", 3), ("GROOM", "groom", 4), ("STRETCH", "stretch", 4)]
    scale, cell_w, cell_h = 7, 272, 302
    width, height = 3 * cell_w + 32, 2 * cell_h + 64
    hero = [[BG] * width for _ in range(height)]
    text(hero, "ORANGE CAT / LITTLE DAILY RITUALS", 26, 18, 2)
    for i, (label, name, index) in enumerate(picks):
        x, y = 28 + (i % 3) * cell_w, 60 + (i // 3) * cell_h
        sprite(hero, groups[name][index], x, y, scale, checker=False)
        text(hero, label, x + 8, y + H * scale + 16, 2, MUTED)
    write_png(HERE.parent / "docs" / "images" / "cat.png", hero)


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--games-only", action="store_true", help="rebuild game props without touching frames or previews")
    args = parser.parse_args()
    export_game_assets()
    if args.games_only:
        print("Wrote orange-cat game props; preserved frames and existing game settings.")
        return
    groups = make_frames()
    export_pack(groups)
    preview(groups)
    print("Wrote 65 authored frames; kept legacy filenames; updated orange-cat/pet.json.")
    for name, poses in groups.items():
        fps, loop, sequence = TIMING[name]
        print(f"{name:8} {len(poses):2} poses / {len(sequence):2} exposures / {len(sequence) / fps:.2f}s / {'loop' if loop else 'once'}")
    print(f"Contact sheet: {HERE / 'preview.png'}")
    print(f"Showcase: {HERE.parent / 'docs' / 'images' / 'cat.png'}")


if __name__ == "__main__":
    main()
