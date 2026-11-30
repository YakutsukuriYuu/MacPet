#!/usr/bin/env python3
"""Authoring tool for the orange cat pack. Produces preview PNGs and Resources/Pets/orange-cat.

Art is defined as 32x32 character grids with a small palette and a rim-lighting
pass (light from the top-left). '.' is transparent; every other character maps
to a colour in PALETTE. Run from anywhere:

    python3 tools/gen_cat.py
"""
import json
import os
import struct
import zlib

W = H = 32

PALETTE = {
    "o": (58, 42, 36, 255),      # silhouette outline
    "n": (110, 64, 44, 255),     # interior dark line (paw tops, mouth)
    "f": (243, 164, 94, 255),    # fur base
    "F": (248, 178, 110, 255),   # fur highlight
    "s": (228, 146, 80, 255),    # fur shadow
    "d": (214, 127, 63, 255),    # fur stripes
    "l": (255, 230, 199, 255),   # cream base
    "L": (255, 241, 220, 255),   # cream highlight
    "m": (243, 212, 178, 255),   # cream shadow
    "p": (240, 140, 148, 255),   # pink nose / inner ear
    "b": (247, 178, 166, 255),   # blush
    "e": (42, 27, 23, 255),      # eyes
    "w": (255, 255, 255, 255),   # eye highlight
    "h": (229, 82, 110, 255),    # heart
}


def blank():
    return [["."] * W for _ in range(H)]


def put(c, y, x, text):
    for i, ch in enumerate(text):
        assert 0 <= x + i < W, f"row {y} overflow at {x + i}"
        assert ch == "." or ch in PALETTE, f"unknown palette char {ch!r}"
        c[y][x + i] = ch


def copy(c):
    return [row[:] for row in c]


def check(c, name):
    for y, row in enumerate(c):
        assert len(row) == W, f"{name}: row {y} has {len(row)} cells"


BAYER = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def soft_shade(c):
    """Top-left key light: ordered dithering between base/highlight/shadow."""
    out = copy(c)
    cx, cy = 16.0, 18.0
    for y in range(H):
        for x in range(W):
            ch = c[y][x]
            if ch not in ("f", "l"):
                continue
            nx = (x - cx) / 13.0
            ny = (y - cy) / 15.0
            value = -(nx * 0.40 + ny * 1.00)
            b = (BAYER[y % 4][x % 4] + 0.5) / 16.0
            if value >= 0:
                lit = "F" if ch == "f" else "L"
                out[y][x] = lit if b < min(1.0, value * 1.1) else ch
            else:
                dark = "s" if ch == "f" else "m"
                out[y][x] = dark if b < min(1.0, -value * 1.1) else ch
    # Crisp rim light on top silhouette.
    for y in range(H):
        for x in range(W):
            if c[y][x] in ("f", "l") and y > 0 and c[y - 1][x] == "o":
                out[y][x] = "F" if c[y][x] == "f" else "L"
    return out


def draw_head_and_torso(c):
    # Ears
    put(c, 2, 10, "o")
    put(c, 2, 21, "o")
    put(c, 3, 9, "ofo")
    put(c, 3, 20, "ofo")
    put(c, 4, 8, "ofpfo")
    put(c, 4, 19, "ofpfo")
    put(c, 5, 7, "offpffo")
    put(c, 5, 18, "offpffo")

    # Head top + tabby stripes
    put(c, 6, 7, "o" + "f" * 16 + "o")
    put(c, 7, 5, "o" + "f" * 6 + "d" + "f" * 3 + "d" + "f" * 3 + "d" + "f" * 5 + "o")
    put(c, 8, 4, "o" + "f" * 6 + "d" * 2 + "f" * 2 + "d" * 2 + "f" * 2 + "d" * 2 + "f" * 6 + "o")
    put(c, 9, 4, "o" + "f" * 22 + "o")
    put(c, 10, 4, "o" + "f" * 22 + "o")

    # Eyes: 4x4 with a small glint
    put(c, 11, 4, "o" + "fff" + "eeee" + "f" * 8 + "eeee" + "fff" + "o")
    put(c, 12, 4, "o" + "fff" + "ewee" + "f" * 8 + "ewee" + "fff" + "o")
    put(c, 13, 4, "o" + "fff" + "eeee" + "f" * 8 + "eeee" + "fff" + "o")
    put(c, 14, 4, "o" + "fff" + "eeee" + "f" * 8 + "eeee" + "fff" + "o")

    # Muzzle, nose, mouth, blush
    put(c, 15, 4, "o" + "f" * 9 + "l" * 4 + "f" * 9 + "o")
    put(c, 16, 4, "o" + "f" * 8 + "ll" + "pp" + "ll" + "f" * 8 + "o")
    put(c, 17, 4, "o" + "f" + "bb" + "f" * 4 + "ll" + "n" + "ll" + "n" + "ll" + "f" * 4 + "bb" + "f" + "o")
    put(c, 18, 4, "o" + "f" * 7 + "l" * 8 + "f" * 7 + "o")

    # Belly
    for y in range(19, 25):
        put(c, y, 4, "o" + "f" * 7 + "l" * 8 + "f" * 7 + "o")
    put(c, 25, 5, "o" + "f" * 6 + "l" * 8 + "f" * 6 + "o")
    put(c, 26, 6, "o" + "f" * 5 + "l" * 8 + "f" * 5 + "o")


def draw_paws(c, pose):
    if pose == "stand":
        put(c, 27, 7, "o" + "f" + "n" * 5 + "f" * 4 + "n" * 5 + "f" + "o")
        put(c, 28, 8, "o" + "l" * 5 + "f" * 4 + "l" * 5 + "o")
        put(c, 29, 9, "o" + "l" * 4 + "f" * 4 + "l" * 4 + "o")
        put(c, 30, 10, "o" * 12)
    elif pose == "left":
        # Left leg lifted: its silhouette ends two rows above the right foot.
        put(c, 26, 6, "o" + "ff" + "nnnnn" + "l" * 6 + "f" * 5 + "o")
        put(c, 27, 7, "o" + "f" + "l" * 5 + "f" * 4 + "n" * 5 + "f" + "o")
        put(c, 28, 8, "o" + "o" * 5 + "f" * 4 + "l" * 5 + "o")
        put(c, 29, 14, "o" + "fff" + "llll" + "o")
        put(c, 30, 14, "o" * 8)
    elif pose == "right":
        # Right leg lifted: mirror of the left pose.
        put(c, 26, 6, "o" + "f" * 5 + "l" * 6 + "nnnnn" + "ff" + "o")
        put(c, 27, 7, "o" + "f" + "n" * 5 + "f" * 4 + "l" * 5 + "f" + "o")
        put(c, 28, 8, "o" + "l" * 5 + "f" * 4 + "o" * 5 + "o")
        put(c, 29, 10, "o" + "llll" + "fff" + "o")
        put(c, 30, 10, "o" * 8)
    else:
        raise ValueError(pose)


def draw_tail(c, phase):
    if phase == 0:
        rows = [(29, 22, "offo"), (28, 23, "offo"), (27, 24, "offo"),
                (26, 25, "offo"), (25, 26, "ofo"), (24, 27, "oo")]
    elif phase == 1:
        rows = [(29, 22, "offo"), (28, 23, "offo"), (27, 24, "offo"),
                (26, 24, "offo"), (25, 25, "ofo"), (24, 26, "oo")]
    elif phase == 2:
        rows = [(29, 22, "offo"), (28, 23, "offo"), (27, 24, "offo"),
                (26, 25, "offo"), (25, 26, "offo"), (24, 27, "offo"),
                (23, 28, "oo")]
    else:
        raise ValueError(phase)
    for y, x, s in rows:
        put(c, y, x, s)


def draw_face(c, eye, mouth):
    if eye == "blink":
        put(c, 12, 8, "f" * 16)
        put(c, 13, 8, "f" + "eee" + "f" * 8 + "eee" + "f")
        put(c, 14, 8, "f" * 16)
    elif eye == "happy":
        put(c, 12, 8, "f" * 16)
        put(c, 13, 8, "f" * 16)
        put(c, 12, 10, "e")
        put(c, 12, 21, "e")
        put(c, 13, 9, "e")
        put(c, 13, 11, "e")
        put(c, 13, 20, "e")
        put(c, 13, 22, "e")
    elif eye == "wide":
        put(c, 11, 8, "weee" + "f" * 8 + "eeew")
        put(c, 12, 8, "eeee" + "f" * 8 + "eeee")
        put(c, 13, 8, "eeee" + "f" * 8 + "eeee")
        put(c, 14, 8, "eeee" + "f" * 8 + "eeee")
    elif eye == "open":
        pass
    else:
        raise ValueError(eye)

    if mouth == "smile":
        put(c, 18, 15, "nn")
    elif mouth == "open":
        put(c, 18, 14, "lnnl")
    elif mouth == "neutral":
        put(c, 18, 15, "nn")
    else:
        raise ValueError(mouth)


def add_local_shading(c):
    # Muzzle top highlight
    put(c, 15, 14, "LLLL")


def base_cat(paw="stand", tail=0, eye="open", mouth="neutral", heart=False):
    c = blank()
    draw_head_and_torso(c)
    draw_tail(c, tail)
    draw_paws(c, paw)
    draw_face(c, eye, mouth)
    c = soft_shade(c)
    add_local_shading(c)
    if heart:
        put(c, 0, 13, ".hh.hh.")
        put(c, 1, 13, "hhhhhhh")
        put(c, 2, 13, "hhhhhhh")
        put(c, 3, 13, ".hhhhh.")
        put(c, 4, 13, "..hhh..")
    return c


FRAMES = {
    "idle1": dict(paw="stand", tail=0, eye="open", mouth="neutral"),
    "idle2": dict(paw="stand", tail=1, eye="open", mouth="neutral"),
    "idle3": dict(paw="stand", tail=2, eye="open", mouth="neutral"),
    "blink": dict(paw="stand", tail=0, eye="blink", mouth="neutral"),
    "walk0": dict(paw="stand", tail=0, eye="open", mouth="neutral"),
    "walk1": dict(paw="left", tail=1, eye="open", mouth="neutral"),
    "walk2": dict(paw="stand", tail=2, eye="open", mouth="neutral"),
    "walk3": dict(paw="right", tail=0, eye="open", mouth="neutral"),
    "happy1": dict(paw="stand", tail=1, eye="happy", mouth="smile", heart=True),
    "happy2": dict(paw="stand", tail=2, eye="happy", mouth="open", heart=True),
    "sleep1": dict(paw="stand", tail=0, eye="blink", mouth="smile"),
    "sleep2": dict(paw="stand", tail=1, eye="blink", mouth="smile"),
    "drag1": dict(paw="stand", tail=0, eye="wide", mouth="open"),
    "drag2": dict(paw="stand", tail=2, eye="wide", mouth="open"),
    "fall": dict(paw="stand", tail=2, eye="wide", mouth="open"),
}


def frames():
    out = {}
    for name, kwargs in FRAMES.items():
        c = base_cat(**kwargs)
        check(c, name)
        out[name] = c
    return out


# ---------------------------------------------------------------- preview ----

def blend(dst, src):
    sa = src[3] / 255
    if sa >= 1:
        return src
    da = dst[3] / 255
    out_a = sa + da * (1 - sa)
    if out_a == 0:
        return (0, 0, 0, 0)
    return tuple(
        round((src[i] * sa + dst[i] * da * (1 - sa)) / out_a) for i in range(3)
    ) + (round(out_a * 255),)


def checker(x, y, cell=8):
    return (226, 226, 226, 255) if ((x // cell) + (y // cell)) % 2 == 0 else (198, 198, 198, 255)


img = None


def render_frame(c, scale, bx, by, w, h, squash=1.0):
    """Bottom-aligned vertical scaling, matching the Swift renderer."""
    content = 31
    scaled = max(1, min(32, int(round(content * squash))))
    for oy in range(scaled):
        src = 30 - (oy * content // scaled)
        if src < 0:
            continue
        for x in range(W):
            ch = c[src][x]
            if ch == ".":
                continue
            col = PALETTE[ch]
            py = by + (scaled - 1 - oy) * scale
            for dy in range(scale):
                for dx in range(scale):
                    px = bx + x * scale + dx
                    yy = py + dy
                    if 0 <= px < w and 0 <= yy < h:
                        img[yy][px] = blend(img[yy][px], col)


def write_rgba(path, w, h, pixels):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            raw.extend(pixels[y][x])

    def chunk(tag, data):
        out = struct.pack(">I", len(data)) + tag + data
        return out + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def write_png(path, w, h):
    write_rgba(path, w, h, img)


def export_pack(fs, here):
    pack_dir = os.path.normpath(os.path.join(here, "..", "Resources", "Pets", "orange-cat"))
    frames_dir = os.path.join(pack_dir, "frames")
    os.makedirs(frames_dir, exist_ok=True)

    for name, c in fs.items():
        pixels = []
        for y in range(36):
            if y < 5:
                pixels.append([(0, 0, 0, 0)] * 32)
                continue
            src = y - 5
            row = []
            for x in range(32):
                ch = c[src][x]
                row.append((0, 0, 0, 0) if ch == "." else PALETTE[ch])
            pixels.append(row)
        write_rgba(os.path.join(frames_dir, f"{name}.png"), 32, 36, pixels)

    manifest = {
        "formatVersion": 1,
        "id": "orange-cat",
        "name": "像素橘猫",
        "author": "DeskPet",
        "description": "引擎自带的示例角色：会走会睡、可拖拽抛掷的像素橘猫。",
        "canvas": {"width": 32, "height": 36},
        "rendering": {
            "defaultScale": 4,
            "presets": [3, 4, 5],
            "mirrorForFacing": True,
            "squashStretch": True,
        },
        "animations": {
            "idle": {"frames": [f"frames/{n}.png" for n in ["idle1", "idle2", "idle3"]], "fps": 0.6, "loop": True},
            "blink": {"frames": ["frames/blink.png"], "fps": 8, "loop": False},
            "walk": {"frames": [f"frames/{n}.png" for n in ["walk0", "walk1", "walk2", "walk3"]], "fps": 8, "loop": True},
            "sleep": {"frames": [f"frames/{n}.png" for n in ["sleep1", "sleep2"]], "fps": 0.67, "loop": True},
            "happy": {"frames": [f"frames/{n}.png" for n in ["happy1", "happy2"]], "fps": 8, "loop": True},
            "drag": {"frames": [f"frames/{n}.png" for n in ["drag1", "drag2"]], "fps": 6, "loop": True},
            "fall": {"frames": ["frames/fall.png"], "fps": 1, "loop": True},
        },
        "behavior": {
            "walkSpeed": 55,
            "walkDuration": {"min": 1.4, "max": 3.4},
            "idleDelay": {"min": 2.0, "max": 4.5},
            "sleepAfter": 90,
            "autoSleep": True,
            "happyDuration": 0.95,
            "jumpVelocity": 560,
            "gravity": 2200,
            "blinkEvery": {"min": 2.5, "max": 6.5},
            "blinkDuration": 0.14,
        },
        "effects": {
            "hearts": {"enabled": True, "tint": "#E5526E"},
            "zzz": {"enabled": True, "tint": "#FFEBCD"},
            "dust": {"enabled": True, "tint": "#AC9680"},
            "sweat": {"enabled": True},
            "exclaim": {"enabled": True},
            "sparkles": {"enabled": True, "tint": "#FFE28C"},
        },
        "shadow": {"enabled": True, "width": 20, "height": 4, "opacity": 0.62},
        "anchors": {"speech": [0.5, 0.96]},
        "speech": {
            "enabled": True,
            "every": {"min": 45, "max": 110},
            "duration": 4.2,
            "maxWidth": 220,
            "lines": {
                "idle": [
                    "喵～",
                    "今天也要加油呀",
                    "摸鱼一下？",
                    "盯——",
                    "有点困了…",
                    "记得喝水",
                    "你在忙什么？",
                    "尾巴甩甩",
                ],
                "walk": ["散步中…", "去那边看看", "巡视领地"],
                "click": ["喵！", "别戳啦～", "在呢在呢"],
                "drag": ["哇啊啊——", "放我下来！"],
            },
        },
    }
    with open(os.path.join(pack_dir, "pet.json"), "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")


def main():
    global img
    here = os.path.dirname(os.path.abspath(__file__))
    fs = frames()

    scale = 6
    gap = 10
    cols = 5
    rows = (len(fs) + cols - 1) // cols
    cw, chh = W * scale, H * scale
    w = cols * cw + (cols + 1) * gap
    h = rows * chh + (rows + 1) * gap
    img = [[checker(x, y) for x in range(w)] for y in range(h)]

    for i, (name, c) in enumerate(fs.items()):
        col, row = i % cols, i // cols
        bx = gap + col * (cw + gap)
        by = gap + row * (chh + gap)
        render_frame(c, scale, bx, by, w, h)

    write_png(os.path.join(here, "preview.png"), w, h)
    export_pack(fs, here)

    # Squash / stretch lineup for the idle frame
    scale = 8
    gap = 10
    variants = [0.8, 0.9, 1.0, 1.1]
    cw, chh = W * scale, H * scale
    w2 = len(variants) * cw + (len(variants) + 1) * gap
    h2 = chh + 2 * gap
    img = [[checker(x, y) for x in range(w2)] for y in range(h2)]
    for i, s in enumerate(variants):
        render_frame(fs["idle1"], scale, gap + i * (cw + gap), gap, w2, h2, squash=s)
    write_png(os.path.join(here, "preview-squash.png"), w2, h2)
    print("wrote preview.png, preview-squash.png and Resources/Pets/orange-cat")


if __name__ == "__main__":
    main()
