#!/usr/bin/env python3
"""Пишет дополнительные паки и иконку. Запускать из корня репозитория."""
import struct
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def svg(name, mood, fill, stroke, accent, body):
    lids = {"idle": "0", "happy": "0", "bored": "0.65", "sleepy": "1", "alert": "0"}[mood]
    mouth = {
        "idle": "M230 332 Q256 352 282 332",
        "happy": "M214 318 Q256 372 298 318",
        "bored": "M226 342 L286 342",
        "sleepy": "M234 338 Q256 330 278 338",
        "alert": "M238 324 Q256 344 274 324",
    }[mood]
    return f'''<?xml version="1.0" encoding="UTF-8"?>
<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
  <title>{name} {mood}</title>
  <g id="shadow"><ellipse id="shadowShape" cx="256" cy="430" rx="110" ry="14" fill="#1B1B2B" opacity="0.18"/></g>
  <g id="character" transform="translate(256 405) scale(1 1) translate(-256 -405)">
    <g id="parts">{body["parts"]}</g>
    <g id="body">
      <path id="bodyShape" d="{body["shape"]}" fill="{fill}"/>
      <path id="bodyOutline" d="{body["shape"]}" fill="none" stroke="{stroke}" stroke-width="12" stroke-linejoin="round"/>
    </g>
    <g id="cheeks">
      <ellipse id="cheekL" cx="168" cy="312" rx="18" ry="11" fill="{accent}" opacity="0.5"/>
      <ellipse id="cheekR" cx="344" cy="312" rx="18" ry="11" fill="{accent}" opacity="0.5"/>
    </g>
    <g id="eyes">
      <circle id="eyeL" cx="206" cy="268" r="28" fill="#FFFFFF" stroke="{stroke}" stroke-width="7"/>
      <circle id="eyeR" cx="306" cy="268" r="28" fill="#FFFFFF" stroke="{stroke}" stroke-width="7"/>
    </g>
    <g id="pupils">
      <g id="pupilL" data-eye-center="206 268" data-max-travel="6"><circle id="pupilLDot" cx="206" cy="268" r="12" fill="{stroke}"/><circle id="pupilLGlint" cx="201" cy="262" r="4" fill="#FFFFFF"/></g>
      <g id="pupilR" data-eye-center="306 268" data-max-travel="6"><circle id="pupilRDot" cx="306" cy="268" r="12" fill="{stroke}"/><circle id="pupilRGlint" cx="301" cy="262" r="4" fill="#FFFFFF"/></g>
    </g>
    <g id="eyelids">
      <path id="lidLTop" d="M178 268 A28 28 0 0 1 234 268 Z" fill="{fill}" stroke="{stroke}" stroke-width="6" opacity="{lids}"/>
      <path id="lidLBottom" d="M178 268 A28 28 0 0 0 234 268 Z" fill="{fill}" opacity="0"/>
      <path id="lidRTop" d="M278 268 A28 28 0 0 1 334 268 Z" fill="{fill}" stroke="{stroke}" stroke-width="6" opacity="{lids}"/>
      <path id="lidRBottom" d="M278 268 A28 28 0 0 0 334 268 Z" fill="{fill}" opacity="0"/>
    </g>
    <g id="mouth"><path id="mouthShape" d="{mouth}" fill="none" stroke="{stroke}" stroke-width="7" stroke-linecap="round"/></g>
  </g>
</svg>
'''


BODIES = {
    "nori": {"shape": "M256 118 C360 118 420 190 420 280 C420 370 350 410 256 410 C162 410 92 370 92 280 C92 190 152 118 256 118 Z", "parts": ""},
    "pip": {"shape": "M256 150 C340 150 390 210 390 286 C390 362 330 408 256 408 C182 408 122 362 122 286 C122 210 172 150 256 150 Z", "parts": '<circle id="antennaBall" cx="256" cy="108" r="16" fill="#FFE08A" stroke="#3A2A12" stroke-width="8"/><path id="antenna" d="M256 124 L256 150" stroke="#3A2A12" stroke-width="8"/>'},
    "ink": {"shape": "M150 140 H362 Q400 140 400 180 V360 Q400 410 350 410 H162 Q112 410 112 360 V180 Q112 140 150 140 Z", "parts": ""},
    "pebble": {"shape": "M256 160 C390 150 430 250 410 330 C390 410 300 420 256 416 C180 410 90 380 100 290 C110 190 160 168 256 160 Z", "parts": ""},
    "bean": {"shape": "M210 130 C300 110 400 180 392 280 C384 380 300 420 230 400 C140 376 120 250 160 180 C176 150 186 136 210 130 Z", "parts": ""},
    "quill": {"shape": "M170 150 H342 Q390 150 390 210 V340 Q390 410 320 410 H190 Q122 410 122 340 V210 Q122 150 170 150 Z", "parts": '<path id="feather" d="M300 150 C340 80 390 70 400 110 C360 120 330 150 310 180" fill="none" stroke="#5C4632" stroke-width="8"/>'},
    "mica": {"shape": "M256 120 L390 200 L360 380 L256 420 L150 380 L122 200 Z", "parts": ""},
    "nova": {"shape": "M256 128 L300 220 L400 230 L324 300 L348 400 L256 346 L164 400 L188 300 L112 230 L212 220 Z", "parts": ""},
    "ore": {"shape": "M140 180 H372 V390 H140 Z", "parts": '<rect id="bolt" x="236" y="130" width="40" height="50" rx="8" fill="#D7DEE8" stroke="#243044" stroke-width="8"/>'},
    "puff": {"shape": "M180 220 C180 160 240 140 256 170 C280 130 360 150 360 220 C410 230 410 310 350 330 C340 390 220 400 190 340 C120 330 120 240 180 220 Z", "parts": ""},
}

PALETTE = {
    "nori": ("#D7E4FF", "#243044", "#8FB4FF"),
    "pip": ("#FFE08A", "#3A2A12", "#FF9B6A"),
    "ink": ("#1E2A4A", "#F4E7C5", "#F4E7C5"),
    "pebble": ("#C9E4C5", "#243028", "#F2B6A0"),
    "bean": ("#F4A3B5", "#4A2430", "#FFE1C4"),
    "quill": ("#F6E7C1", "#5C4632", "#E7B3A0"),
    "mica": ("#E4D7FF", "#32244A", "#B9A0E8"),
    "nova": ("#FFE7A8", "#4A3418", "#FFB45A"),
    "ore": ("#D7DEE8", "#243044", "#8FD0C2"),
    "puff": ("#F7D0E4", "#4A2438", "#FFFFFF"),
}

PACKS = {
    "pals": ("Приятели", True, ["nori", "pip", "ink", "pebble", "bean"], ["free", "friends"]),
    "studio": ("Студия", False, ["quill", "mica", "nova", "ore", "puff"], ["pro", "studio"]),
}


def write_packs():
    moods = ["idle", "happy", "bored", "sleepy", "alert"]
    for pack_id, (title, free, names, tags) in PACKS.items():
        root = ROOT / "Packs" / pack_id
        root.mkdir(parents=True, exist_ok=True)
        tag_json = ", ".join(f'"{tag}"' for tag in tags)
        names_json = ", ".join(f'"{name}"' for name in names)
        (root / "pack.json").write_text(
            '{"id":"%s","name":"%s","version":1,"author":"Stikki","free":%s,"characters":[%s],"tags":[%s]}\n'
            % (pack_id, title, "true" if free else "false", names_json, tag_json),
            encoding="utf-8",
        )
        for name in names:
            folder = root / name
            folder.mkdir(exist_ok=True)
            fill, stroke, accent = PALETTE[name]
            for mood in moods:
                text = svg(name, mood, fill, stroke, accent, BODIES[name])
                (folder / f"{name}_{mood}.svg").write_text(text, encoding="utf-8")


def chunk(tag, data):
    return tag + struct.pack(">I", 8 + len(data)) + data


def png(size, pixels):
    def raw():
        rows = []
        stride = size * 4
        for y in range(size):
            row = bytearray([0])
            row.extend(pixels[y * stride:(y + 1) * stride])
            rows.append(bytes(row))
        return b"".join(rows)

    def block(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + block(b"IHDR", ihdr) + block(b"IDAT", zlib.compress(raw(), 9)) + block(b"IEND", b"")


def downsample(src, src_size, dst_size):
    out = bytearray(dst_size * dst_size * 4)
    scale = src_size / dst_size
    for y in range(dst_size):
        for x in range(dst_size):
            sx = min(src_size - 1, int(x * scale))
            sy = min(src_size - 1, int(y * scale))
            i = (sy * src_size + sx) * 4
            j = (y * dst_size + x) * 4
            out[j:j + 4] = src[i:i + 4]
    return out


def icon_pixels(size):
    pixels = bytearray(size * size * 4)
    for y in range(size):
        for x in range(size):
            nx = (x + 0.5) / size * 512
            ny = (y + 0.5) / size * 512
            dx = nx - 256
            dy = ny - 250
            inside = (dx * dx) / (150 * 150) + (dy * dy) / (170 * 170) <= 1
            eye = (nx - 206) ** 2 + (ny - 236) ** 2 <= 22 * 22 or (nx - 306) ** 2 + (ny - 236) ** 2 <= 22 * 22
            i = (y * size + x) * 4
            if inside and not eye:
                pixels[i:i + 4] = bytes((255, 228, 196, 255))
            elif inside and eye:
                pixels[i:i + 4] = bytes((36, 28, 28, 255))
    return pixels


def write_icon():
    master = icon_pixels(1024)
    sizes = {1024: master, 512: downsample(master, 1024, 512), 256: downsample(master, 1024, 256), 128: downsample(master, 1024, 128), 64: downsample(master, 1024, 64), 32: downsample(master, 1024, 32)}
    types = [(b"ic10", 1024), (b"ic09", 512), (b"ic14", 512), (b"ic08", 256), (b"ic13", 256), (b"ic07", 128), (b"ic12", 64), (b"ic11", 32)]
    body = b""
    for tag, side in types:
        body += chunk(tag, png(side, sizes[side]))
    data = b"icns" + struct.pack(">I", 8 + len(body)) + body
    path = ROOT / "App" / "Support" / "Stikki.icns"
    path.write_bytes(data)
    print(path, len(data))


if __name__ == "__main__":
    write_packs()
    write_icon()
