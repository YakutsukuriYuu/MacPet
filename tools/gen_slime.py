#!/usr/bin/env python3
"""Generates the second sample pack: a 24x28 slime.

Run from anywhere:  python3 tools/gen_slime.py
"""
import json
import os
import struct
import zlib

W, H = 24, 28

TRANS = (0, 0, 0, 0)
OUTLINE = (46, 90, 42, 255)
FILL = (143, 212, 106, 255)
LIGHT = (184, 234, 154, 255)
SHADOW = (111, 181, 78, 255)
EYE = (28, 44, 24, 255)
WHITE = (255, 255, 255, 255)

BAYER = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def dither(x, y):
    return (BAYER[y % 4][x % 4] / 16.0 - 0.5) * 0.22


def write_png(path, pixels):
    raw = bytearray()
    for y in range(H):
        raw.append(0)
        for x in range(W):
            raw.extend(pixels[y][x])

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(
            ">I", zlib.crc32(tag + data) & 0xFFFFFFFF
        )

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def draw_slime(rx, ry, cx, eye="open", mouth="neutral", dx=0.0):
    pixels = [[TRANS] * W for _ in range(H)]
    inside = [[False] * W for _ in range(H)]
    cy = 27.5 - ry

    for y in range(H):
        for x in range(W):
            nx = (x + 0.5 - cx - dx) / rx
            ny = (y + 0.5 - cy) / ry
            inside[y][x] = nx * nx + ny * ny <= 1.0

    for y in range(H):
        for x in range(W):
            if not inside[y][x]:
                continue
            edge = False
            for ox, oy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                xx, yy = x + ox, y + oy
                if xx < 0 or xx >= W or yy < 0 or yy >= H or not inside[yy][xx]:
                    edge = True
                    break
            if edge:
                pixels[y][x] = OUTLINE
                continue
            nx = (x + 0.5 - cx - dx) / rx
            ny = (y + 0.5 - cy) / ry
            value = -(nx * 0.5 + ny * 0.95) + dither(x, y)
            if value > 0.42:
                pixels[y][x] = LIGHT
            elif value < -0.30:
                pixels[y][x] = SHADOW
            else:
                pixels[y][x] = FILL

    def put(x, y, color):
        if 0 <= x < W and 0 <= y < H:
            pixels[y][x] = color

    eye_y = int(round(cy - 4))
    left_x, right_x = int(cx) - 5, int(cx) + 2
    if eye == "open":
        for ex in (left_x, right_x):
            for yy in range(eye_y, eye_y + 3):
                for xx in range(ex, ex + 3):
                    put(xx, yy, EYE)
            put(ex + 1, eye_y, WHITE)
    elif eye == "closed":
        for ex in (left_x, right_x):
            for xx in range(ex, ex + 3):
                put(xx, eye_y + 1, EYE)
    elif eye == "happy":
        for ex in (left_x, right_x):
            put(ex + 1, eye_y, EYE)
            put(ex, eye_y + 1, EYE)
            put(ex + 2, eye_y + 1, EYE)
    elif eye == "wide":
        for ex in (left_x, right_x):
            for yy in range(eye_y - 1, eye_y + 3):
                for xx in range(ex, ex + 3):
                    put(xx, yy, EYE)
            put(ex + 1, eye_y - 1, WHITE)

    mouth_y = eye_y + 4
    if mouth == "neutral":
        put(int(cx) - 1, mouth_y, EYE)
        put(int(cx), mouth_y, EYE)
    elif mouth == "smile":
        put(int(cx) - 2, mouth_y, EYE)
        put(int(cx) - 1, mouth_y + 1, EYE)
        put(int(cx), mouth_y + 1, EYE)
        put(int(cx) + 1, mouth_y, EYE)
    elif mouth == "open":
        for xx in range(int(cx) - 1, int(cx) + 1):
            put(xx, mouth_y, EYE)
            put(xx, mouth_y + 1, EYE)

    return pixels


FRAMES = {
    "idle1": dict(rx=9.0, ry=10.0, cx=12.0, eye="open", mouth="neutral"),
    "idle2": dict(rx=9.5, ry=9.5, cx=12.0, eye="open", mouth="neutral"),
    "walk0": dict(rx=9.5, ry=9.0, cx=12.0, eye="open", mouth="neutral", dx=-0.6),
    "walk1": dict(rx=8.6, ry=10.5, cx=12.0, eye="open", mouth="neutral", dx=0.4),
    "walk2": dict(rx=9.5, ry=9.0, cx=12.0, eye="open", mouth="neutral", dx=0.6),
    "walk3": dict(rx=8.6, ry=10.5, cx=12.0, eye="open", mouth="neutral", dx=-0.4),
    "sleep": dict(rx=10.0, ry=8.0, cx=12.0, eye="closed", mouth="neutral"),
    "happy": dict(rx=9.0, ry=10.0, cx=12.0, eye="happy", mouth="smile"),
    "drag": dict(rx=8.0, ry=11.0, cx=12.0, eye="wide", mouth="open"),
    "fall": dict(rx=10.0, ry=9.0, cx=12.0, eye="wide", mouth="open"),
}


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    pack_dir = os.path.normpath(os.path.join(here, "..", "Resources", "Pets", "slime"))
    frames_dir = os.path.join(pack_dir, "frames")
    os.makedirs(frames_dir, exist_ok=True)

    for name, kwargs in FRAMES.items():
        pixels = draw_slime(**kwargs)
        write_png(os.path.join(frames_dir, f"{name}.png"), pixels)

    manifest = {
        "formatVersion": 1,
        "id": "slime",
        "name": "史莱姆",
        "author": "DeskPet",
        "description": "第二个示例角色：24×28 的小史莱姆，用来验证角色包与橘猫完全无关。",
        "canvas": {"width": W, "height": H},
        "rendering": {
            "defaultScale": 5,
            "presets": [4, 5, 6],
            "mirrorForFacing": True,
            "squashStretch": True,
        },
        "animations": {
            "idle": {"frames": ["frames/idle1.png", "frames/idle2.png"], "fps": 1.2, "loop": True},
            "walk": {"frames": [f"frames/walk{i}.png" for i in range(4)], "fps": 8, "loop": True},
            "sleep": {"frames": ["frames/sleep.png"], "fps": 0.8, "loop": True},
            "happy": {"frames": ["frames/happy.png"], "fps": 4, "loop": True},
            "drag": {"frames": ["frames/drag.png"], "fps": 4, "loop": True},
            "fall": {"frames": ["frames/fall.png"], "fps": 4, "loop": True},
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
        },
        "effects": {
            "hearts": {"enabled": True, "tint": "#7ED957"},
            "zzz": {"enabled": True, "tint": "#D7F7C0"},
            "dust": {"enabled": True, "tint": "#B8C4A8"},
            "sweat": {"enabled": True},
            "exclaim": {"enabled": True},
            "sparkles": {"enabled": True, "tint": "#B8EA9A"},
        },
        "shadow": {"enabled": True, "width": 14, "height": 3, "opacity": 0.55},
        "anchors": {"speech": [0.5, 0.78]},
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
    with open(os.path.join(pack_dir, "pet.json"), "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")

    print("wrote Resources/Pets/slime")


if __name__ == "__main__":
    main()
