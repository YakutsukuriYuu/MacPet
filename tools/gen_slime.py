#!/usr/bin/env python3
"""Generate the 24x28 slime pack and two enlarged contact sheets.

Run from anywhere: python3 /path/to/tools/gen_slime.py
Sprite PNGs use only the standard library; contact sheets use installed Pillow.
All poses share a floor at y=27. Motion is drawn into the pixels, not the engine.
"""
import json
import math
import os
import struct
import zlib

W, H = 24, 28
TRANS = (0, 0, 0, 0)
OUTLINE = (18, 68, 49, 255)
LIT_EDGE = (37, 130, 78, 255)
DEEP = (32, 135, 107, 255)
SHADOW = (56, 185, 139, 255)
MID = (95, 218, 155, 255)
FILL = (144, 239, 169, 255)
LIGHT = (201, 255, 194, 255)
GLEAM = (250, 255, 243, 255)
CHEEK = (255, 148, 149, 255)
EYE = (24, 39, 34, 255)
WHITE = (248, 255, 225, 255)

# A rounded crown opens into a broad skirt, then a flat contact patch.
# Unlike an ellipse, the body keeps its weight on the floor while leaning.
GROUND_PROFILE = (
    (0.00, 0.26), (0.06, 0.44), (0.17, 0.65), (0.32, 0.82),
    (0.50, 0.93), (0.72, 1.00), (0.90, 1.00), (1.00, 0.86),
)
HANG_PROFILE = (
    (0.00, 0.32), (0.09, 0.51), (0.26, 0.58), (0.44, 0.64),
    (0.63, 0.82), (0.80, 1.00), (0.92, 0.94), (1.00, 0.65),
)
HIGHLIGHT = (
    (-0.58, 0.14), (-0.40, 0.10), (-0.03, 0.10), (0.10, 0.17),
    (0.02, 0.27), (-0.43, 0.27), (-0.61, 0.22),
)


def write_png(path, pixels):
    height, width = len(pixels), len(pixels[0])
    raw = b"".join(b"\0" + bytes(c for pixel in row for c in pixel) for row in pixels)

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(
            ">I", zlib.crc32(tag + data) & 0xFFFFFFFF
        )

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


# Independent 16x16 game props, generated without Pillow or character frames.
GAME_DEFAULTS = {
    "snackImage": "games/snack.png", "bonusImage": "games/bonus.png",
    "catchAnimation": "happy",
    "finishLines": ["能量满满，咕噜～", "金色能量真好吃！", "再一起接一轮吧！"],
}
ORB_ROWS = (
    "................", "............g...", ".....oooo..ggg..", "...ooLLFFoo.g...",
    "..oLwwLLFFFo....", "..oLwwLFFFFo....", ".oLLLLFFffffo...", ".oLLLFFffffso...",
    ".oLLFFffwffso...", ".oFFFFfwwwfso...", "..oFFfffwfso....", "..offffffsso....",
    "...oossssoo.....", ".....oooo.......", "................", "................",
)


def export_game_assets():
    pack_dir = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Resources", "Pets", "slime"))
    games_dir = os.path.join(pack_dir, "games")
    os.makedirs(games_dir, exist_ok=True)
    for bonus, filename in ((False, "snack.png"), (True, "bonus.png")):
        colours = {
            ".": TRANS, "o": (36, 81, 71, 255), "L": (189, 255, 189, 255),
            "F": (114, 229, 156, 255), "f": (66, 192, 143, 255),
            "s": (38, 137, 109, 255), "w": (241, 255, 215, 255), "g": TRANS,
        }
        if bonus:
            colours.update(o=(117, 72, 21, 255), L=(255, 245, 161, 255),
                           F=(255, 216, 76, 255), f=(242, 175, 38, 255),
                           s=(203, 124, 24, 255), w=(255, 255, 224, 255),
                           g=(255, 229, 108, 255))
        assert len(ORB_ROWS) == 16 and all(len(row) == 16 for row in ORB_ROWS)
        write_png(os.path.join(games_dir, filename), [[colours[ch] for ch in row] for row in ORB_ROWS])
    manifest_path = os.path.join(pack_dir, "pet.json")
    with open(manifest_path, encoding="utf-8") as f:
        manifest = json.load(f)
    config = manifest.setdefault("games", {}).setdefault("catchSnacks", {})
    for key, value in GAME_DEFAULTS.items():
        config.setdefault(key, value)
    with open(manifest_path, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    return manifest["games"]


def interpolate(points, t):
    for (a, va), (b, vb) in zip(points, points[1:]):
        if t <= b:
            return va + (vb - va) * (t - a) / (b - a)
    return points[-1][1]


def in_polygon(x, y, points):
    inside = False
    previous = points[-1]
    for current in points:
        ax, ay = previous
        bx, by = current
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            inside = not inside
        previous = current
    return inside


def pose(height=19, radius=10.2, lean=0.0, bow=0.0, **kwargs):
    return dict(height=height, radius=radius, lean=lean, bow=bow, **kwargs)


def draw_slime(height=19, radius=10.2, lean=0.0, bow=0.0,
               eye="open", mouth="neutral", hanging=False):
    pixels = [[TRANS] * W for _ in range(H)]
    top = H - height
    profile = HANG_PROFILE if hanging else GROUND_PROFILE

    def row_geometry(y):
        t = (y - top) / (height - 1)
        # The floor is pinned. The crown leads and the belly lags behind it.
        center = W / 2 + lean * (1 - t) ** 1.35 + bow * math.sin(math.pi * t)
        half_width = radius * interpolate(profile, t)
        return t, center, half_width

    rows = {y: row_geometry(y) for y in range(top, H)}
    inside = set()
    for y, (_, center, half_width) in rows.items():
        for x in range(W):
            if abs(x + 0.5 - center) <= half_width:
                inside.add((x, y))

    for x, y in inside:
        t, center, half_width = rows[y]
        u = (x + 0.5 - center) / half_width
        edge = any((x + dx, y + dy) not in inside
                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if edge:
            color = LIT_EDGE if u < 0.1 and t < 0.48 else OUTLINE
        elif t > 0.88:
            color = DEEP
        elif t > 0.73 or (u > 0.63 and t > 0.27) or (u < -0.85 and t > 0.42):
            color = SHADOW
        elif (t > 0.56 and u > -0.27) or (u > 0.35 and t > 0.25):
            color = MID
        else:
            color = FILL

        if not edge:
            # Coherent specular blocks follow the same material coordinates.
            if in_polygon(u, t, HIGHLIGHT):
                color = LIGHT
                if -0.48 <= u <= -0.18 and 0.13 <= t <= 0.21:
                    color = GLEAM
            elif 0.63 < u < 0.80 and 0.32 < t < 0.43:
                color = LIGHT
            elif -0.66 < u < -0.24 and 0.78 < t < 0.87:
                color = MID
        pixels[y][x] = color

    # Fold the leaves sideways when the body stretches up to the canvas edge.
    leaves = (".ooo.......", "owllo..ooo.", "ollllolwllo", ".ossoolllo.", "...oooooo..", ".....o.....")
    if top < len(leaves):
        leaves = (".ooo...ooo.", "owlloollllo", ".ossolosso.", "...ooooo...")
    colors = {"o": OUTLINE, "l": (179, 229, 36, 255), "s": (95, 164, 31, 255), "w": WHITE}
    root = round(rows[top][1]) - 1
    for dy, row in enumerate(leaves):
        y = top + 1 - len(leaves) + dy
        shift = round(lean * (top - y) / len(leaves))
        for dx, ink in enumerate(row):
            if ink != ".":
                pixels[y][root + dx - 5 + shift] = colors[ink]

    # Features attach to row centers, so eyes, cheeks and mouth all inherit
    # horizontal shear, belly lag and the vertical squash of each pose.
    face_y = int(math.floor(top + (height - 1) * 0.43 + 0.5))
    # Do not magnify one-pixel features: forward rasterization would open gaps.
    face_scale = min(1.0, max(0.68, rows[face_y][2] / 9.05))
    vertical_scale = min(1.0, max(0.62, height / 19))

    def face_pixel(local_x, local_y, color):
        y = face_y + int(math.floor(local_y * vertical_scale + 0.5))
        if y not in rows:
            return
        x = int(math.floor(rows[y][1] + local_x * face_scale))
        if (x, y) in inside and pixels[y][x] not in (OUTLINE, LIT_EDGE):
            pixels[y][x] = color

    for start in (-4.5, 2.5):
        if eye in ("open", "wide"):
            eye_height = 4 if eye == "wide" else 3
            for yy in range(eye_height):
                for xx in range(3):
                    face_pixel(start + xx, yy, EYE)
            face_pixel(start, 0, WHITE)
        elif eye == "half":
            for yy in (1, 2):
                for xx in range(3):
                    face_pixel(start + xx, yy, EYE)
        elif eye == "closed":
            for xx in range(3):
                face_pixel(start + xx, 1, EYE)
        elif eye == "happy":
            face_pixel(start + 1, 0, EYE)
            face_pixel(start, 1, EYE)
            face_pixel(start + 2, 1, EYE)

    for xx in (-5.5, -4.5, 4.5, 5.5):
        face_pixel(xx, 4 if eye == "wide" else 3, CHEEK)
    if mouth == "neutral" and eye == "open":
        for xx, yy in ((-2, 3), (-1, 4), (0, 4), (1, 3)):
            face_pixel(xx, yy, EYE)
    elif mouth == "neutral":
        for xx in (-1, 0):
            face_pixel(xx, 4, EYE)
    elif mouth == "smile":
        for xx, yy in ((-2, 4), (-1, 5), (0, 5), (1, 4)):
            face_pixel(xx, yy, EYE)
    elif mouth == "open":
        for xx in (-1, 0):
            for yy in (4, 5):
                face_pixel(xx, yy, EYE)
    return pixels


# These are authored deformations, not translations of one sprite. Width and
# height trade off during ordinary motion; puff deliberately inflates volume.
# The first/last sway and puff poses are byte-identical to idle0.
ANIMATIONS = {
    "idle": (3.0, True, [
        pose(),
        pose(20, 9.9, -0.2, 0.15),
        pose(20, 10.0, 0.3, -0.15),
        pose(18, 10.6, 0.4, 0.15),
        pose(20, 9.9, -0.4, -0.20),
        pose(19, 10.2, 0.2, 0.15),
    ]),
    "blink": (14.0, False, [pose(eye="half"), pose(eye="closed")]),
    "walk": (8.0, True, [
        pose(17, 10.8, -2.0, 0.25),  # load the rear of the body
        pose(20, 9.6, 2.2, -0.60),   # push forward over the contact patch
        pose(22, 8.8, 3.0, -0.45),   # the crown leads the belly
        pose(16, 10.9, 2.0, -0.35),  # weight lands and spreads
        pose(20, 9.9, -1.3, 0.40),   # elastic overshoot
        pose(18, 10.5, -0.6, 0.15),
    ]),
    "sleep": (1.25, True, [
        pose(12, 11.0, 0.0, 0.0, eye="closed"),
        pose(13, 10.8, 0.2, 0.1, eye="closed"),
        pose(12, 11.0, 0.0, 0.0, eye="closed"),
        pose(11, 11.2, -0.2, -0.1, eye="closed"),
    ]),
    "happy": (6 / 0.9, False, [
        pose(eye="happy", mouth="smile"),
        pose(16, 10.9, -0.7, 0.2, eye="happy", mouth="smile"),
        pose(22, 9.4, 0.8, -0.2, eye="happy", mouth="smile"),
        pose(17, 10.8, 0.5, 0.2, eye="happy", mouth="smile"),
        pose(20, 9.9, -0.7, -0.2, eye="happy", mouth="smile"),
        pose(eye="happy", mouth="smile"),
    ]),
    "drag": (4.0, True, [
        pose(24, 7.8, -0.8, 0.6, hanging=True, eye="wide", mouth="open"),
        pose(25, 7.5, 1.2, -0.4, hanging=True, eye="wide", mouth="open"),
        pose(24, 7.8, 0.4, -0.3, hanging=True, eye="wide", mouth="open"),
    ]),
    "fall": (5.0, True, [
        pose(24, 8.2, 1.2, -0.4, eye="wide", mouth="open"),
        pose(23, 8.6, -0.8, 0.5, eye="wide", mouth="open"),
    ]),
    "sway": (6.0, False, [
        pose(),
        pose(18, 10.5, -0.7, 0.2),
        pose(20, 9.8, -3.2, 0.5),
        pose(19, 10.2, 0.6, -1.1),
        pose(20, 9.8, 3.2, -0.5),
        pose(18, 10.5, -1.8, 0.5),
        pose(20, 10.0, 0.6, -0.3),
        pose(),
    ]),
    "puff": (6.5, False, [
        pose(),
        pose(16, 10.9, -0.4, 0.15, eye="half"),
        pose(18, 10.7, 0.0, 0.0, mouth="open"),
        pose(22, 10.1, 0.0, 0.0, mouth="open"),
        pose(23, 10.0, 0.0, 0.0, mouth="open"),
        pose(17, 10.9, -0.3, 0.25, mouth="smile"),
        pose(20, 9.9, 0.5, -0.25),
        pose(),
    ]),
}


def write_contact_sheet(path, rendered, scale=5):
    from PIL import Image, ImageDraw, ImageFont

    label_width, gap, header = 122, 12, 76
    cell_width, row_height = W * scale + gap, H * scale + 34
    width = label_width + 8 * cell_width + 12
    height = header + len(rendered) * row_height + 28
    sheet = Image.new("RGB", (width, height), "#F2F4EB")
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default(size=13)
    title_font = ImageFont.load_default(size=21)
    draw.text((16, 13), "SLIME / PIXEL MOTION", fill="#24492F", font=title_font)
    draw.text((16, 44), f"24 x 28  |  {scale}x nearest  |  floor y=27  |  no procedural motion",
              fill="#526550", font=font)
    notes = {
        "idle": "breathe / settle", "blink": "half / closed",
        "walk": "load / lean / recoil", "sleep": "soft breathing",
        "happy": "squash / swell", "drag": "hanging jelly",
        "fall": "stretch / flutter", "sway": "rock / recover",
        "puff": "gather / inflate",
    }
    for row, (name, frames) in enumerate(rendered.items()):
        y0 = header + row * row_height
        fps = ANIMATIONS[name][0]
        draw.text((14, y0 + 29), name.upper(), fill="#24492F", font=font)
        draw.text((14, y0 + 50), f"{len(frames)} fr / {fps:.3g} fps", fill="#526550", font=font)
        draw.text((14, y0 + 72), notes[name], fill="#526550", font=font)
        for i, pixels in enumerate(frames):
            x0 = label_width + i * cell_width
            # Checkerboard makes transparency and the pinned baseline visible.
            tile = Image.new("RGB", (W * scale, H * scale), "#E4E8DC")
            grid = ImageDraw.Draw(tile)
            for yy in range(0, H * scale, 2 * scale):
                for xx in range(0, W * scale, 2 * scale):
                    if (xx // (2 * scale) + yy // (2 * scale)) % 2 == 0:
                        grid.rectangle((xx, yy, xx + 2 * scale - 1, yy + 2 * scale - 1),
                                       fill="#D6DECF")
            sprite = Image.frombytes("RGBA", (W, H), bytes(c for r in pixels for p in r for c in p))
            sprite = sprite.resize((W * scale, H * scale), Image.Resampling.NEAREST)
            tile.paste(sprite, (0, 0), sprite)
            sheet.paste(tile, (x0, y0))
            floor_y = y0 + H * scale
            draw.line((x0, floor_y, x0 + W * scale - 1, floor_y), fill="#9BAC87")
            draw.text((x0 + 3, floor_y + 6), f"{i:02d}", fill="#526550", font=font)
    draw.text((16, height - 22), "SWAY + PUFF: first and last frames match IDLE 00.",
              fill="#526550", font=font)
    sheet.save(path, optimize=True)


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--games-only", action="store_true", help="rebuild game props without touching frames or previews")
    args = parser.parse_args()
    games = export_game_assets()
    if args.games_only:
        print("Wrote slime game props; preserved frames and existing game settings.")
        return
    here = os.path.dirname(os.path.abspath(__file__))
    pack_dir = os.path.normpath(os.path.join(here, "..", "Resources", "Pets", "slime"))
    frames_dir = os.path.join(pack_dir, "frames")
    os.makedirs(frames_dir, exist_ok=True)

    rendered = {}
    for name, (_, _, poses) in ANIMATIONS.items():
        rendered[name] = [draw_slime(**p) for p in poses]
        for i, pixels in enumerate(rendered[name]):
            write_png(os.path.join(frames_dir, f"{name}{i}.png"), pixels)

    # Keep legacy frame filenames for packs or collaborators that still use them.
    manifest = {
        "formatVersion": 1,
        "id": "slime",
        "name": "史莱姆",
        "author": "DeskPet",
        "description": "头顶嫩芽的薄荷色史莱姆，会摇摆、鼓气和趴着打盹。",
        "canvas": {"width": W, "height": H},
        "rendering": {
            "defaultScale": 5,
            "presets": [4, 5, 6],
            "mirrorForFacing": True,
            "squashStretch": True,
            "proceduralMotion": False,
        },
        "animations": {
            name: {
                "frames": [f"frames/{name}{i}.png" for i in range(len(poses))],
                "fps": fps,
                "loop": loop,
            }
            for name, (fps, loop, poses) in ANIMATIONS.items()
        },
        "behavior": {
            "walkSpeed": 40,
            "walkDuration": {"min": 1.2, "max": 2.8},
            "idleDelay": {"min": 2.2, "max": 4.2},
            "sleepAfter": 120,
            "autoSleep": True,
            "happyDuration": 0.9,
            "jumpVelocity": 520,
            "gravity": 1900,
            "blinkEvery": {"min": 2.5, "max": 6.5},
            "blinkDuration": 0.14,
            "idleActionsEnabled": True,
            "idleActionEvery": {"min": 8, "max": 16},
        },
        "idleActions": [
            {"animation": "sway", "weight": 2, "cooldown": 22},
            {"animation": "puff", "weight": 1, "cooldown": 30},
        ],
        "effects": {
            "hearts": {"enabled": True, "tint": "#7ED957"},
            "zzz": {"enabled": True, "tint": "#D7F7C0"},
            "dust": {"enabled": True, "tint": "#B8C4A8"},
            "sweat": {"enabled": True},
            "exclaim": {"enabled": True},
            "sparkles": {"enabled": True, "tint": "#B8EA9A"},
        },
        "shadow": {"enabled": True, "width": 14, "height": 3, "opacity": 0.55},
        "anchors": {"speech": [0.5, 0.96]},
        "speech": {
            "enabled": True,
            "every": {"min": 50, "max": 120},
            "duration": 4.0,
            "maxWidth": 220,
            "bubble": {"background": "#F2FFE4", "text": "#1E3A1A", "border": "#2E5A2A"},
            "lines": {
                "idle": [
                    "咕噜咕噜…",
                    "我是果冻",
                    "摸摸我～",
                    "今天的湿度不错",
                    "软乎乎",
                    "要不要戳一下？",
                ],
                "walk": ["移动中…", "咕叽咕叽"],
                "click": ["噗！", "好痒"],
                "drag": ["要变形了！", "轻一点…"],
            },
        },
    }
    manifest["games"] = games
    with open(os.path.join(pack_dir, "pet.json"), "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")

    preview_path = os.path.join(here, "slime-preview.png")
    docs_path = os.path.normpath(os.path.join(here, "..", "docs", "images", "slime.png"))
    write_contact_sheet(preview_path, rendered, scale=5)
    write_contact_sheet(docs_path, rendered, scale=3)
    print(f"wrote {sum(map(len, rendered.values()))} frames to {frames_dir}")
    print(f"preview: {preview_path}")
    print(f"docs: {docs_path}")


if __name__ == "__main__":
    main()
