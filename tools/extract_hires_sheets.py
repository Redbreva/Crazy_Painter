#!/usr/bin/env python3
"""Extracts 16 clean transparent RGBA PNG sprites from Monkey_Hi.png and Native_Set_Hi.png.

Each sheet is a 4x2 grid (2336x1752) on a white background with tan header labels
above each pose. Exterior BFS flood-fill removes only connected background white,
preserving bright interior whites (eyes, spear feathers, highlights). A gentle
1-pixel edge feather + dark-outline preservation removes white halos on dark
playfield backgrounds.
"""
from collections import deque
from pathlib import Path
import sys
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SPRITES_DIR = ROOT / "assets" / "sprites"
OUT_DIR = SPRITES_DIR / "hires"

TARGET_HEIGHT = 256
PADDING = 6


def is_bg_pixel(r: int, g: int, b: int) -> bool:
    hi = max(r, g, b)
    lo = min(r, g, b)
    return r >= 232 and g >= 232 and b >= 232 and (hi - lo) <= 22


def remove_background_floodfill(img: Image.Image) -> Image.Image:
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    visited = bytearray(w * h)
    q: deque[tuple[int, int]] = deque()

    def try_seed(x: int, y: int) -> None:
        idx = y * w + x
        if visited[idx]:
            return
        r, g, b, a = px[x, y]
        if a == 0 or is_bg_pixel(r, g, b):
            visited[idx] = 1
            q.append((x, y))

    for x in range(w):
        try_seed(x, 0)
        try_seed(x, h - 1)
    for y in range(h):
        try_seed(0, y)
        try_seed(w - 1, y)

    while q:
        x, y = q.popleft()
        px[x, y] = (0, 0, 0, 0)
        if x > 0:
            try_seed(x - 1, y)
        if x + 1 < w:
            try_seed(x + 1, y)
        if y > 0:
            try_seed(x, y - 1)
        if y + 1 < h:
            try_seed(x, y + 1)

    # Gentle 1-pixel edge anti-aliasing & defringe on foreground pixels adjacent to transparency
    edge_updates: list[tuple[int, int, tuple[int, int, int, int]]] = []
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            adj_bg = False
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < w and 0 <= ny < h and visited[ny * w + nx]:
                    adj_bg = True
                    break
            if not adj_bg:
                continue
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            sat = max(r, g, b) - min(r, g, b)
            # Clear faint white halo fringe pixels or attenuate bright neutral edges
            if lum >= 225 and sat <= 24:
                edge_updates.append((x, y, (0, 0, 0, 0)))
            elif lum >= 175 and sat <= 32:
                # Feather and darken slightly to avoid white fringe on dark backgrounds
                t = max(0.0, min(1.0, (225.0 - lum) / 50.0))
                new_a = int(a * t)
                scale = 0.65
                edge_updates.append((x, y, (int(r * scale), int(g * scale), int(b * scale), new_a)))
            elif lum >= 135 and sat <= 28:
                # Soften slightly on light gray AA edge
                edge_updates.append((x, y, (int(r * 0.8), int(g * 0.8), int(b * 0.8), int(a * 0.85))))

    for x, y, val in edge_updates:
        px[x, y] = val

    return rgba


def trim_and_scale(img: Image.Image, target_height: int = TARGET_HEIGHT, pad: int = PADDING) -> Image.Image:
    bbox = img.getbbox()
    if bbox is None:
        raise ValueError("Extracted sprite is completely empty")
    trimmed = img.crop(bbox)
    tw, th = trimmed.size
    inner_h = target_height - 2 * pad
    scale = inner_h / float(th)
    nw = max(1, int(round(tw * scale)))
    nh = max(1, int(round(th * scale)))
    resized = trimmed.resize((nw, nh), Image.Resampling.LANCZOS)

    canvas_w = nw + 2 * pad
    canvas = Image.new("RGBA", (canvas_w, target_height), (0, 0, 0, 0))
    canvas.paste(resized, (pad, pad), resized)
    return canvas


def extract_sheet(
    sheet_path: Path,
    mapping: list[tuple[int, int, str]],
    top_inset: int,
    side_inset: int = 12,
    bottom_inset: int = 12,
) -> list[tuple[str, Image.Image]]:
    sheet = Image.open(sheet_path).convert("RGBA")
    sw, sh = sheet.size
    cols, rows = 4, 2
    cell_w = sw // cols
    cell_h = sh // rows
    results: list[tuple[str, Image.Image]] = []

    for col, row, filename in mapping:
        x0 = col * cell_w + side_inset
        x1 = (col + 1) * cell_w - side_inset
        y0 = row * cell_h + top_inset
        y1 = (row + 1) * cell_h - bottom_inset
        cell = sheet.crop((x0, y0, x1, y1))

        # Safety check: verify top row of cropped cell has no dark non-bg pixels (clipped sprite/text)
        cp = cell.load()
        cw, ch = cell.size
        top_non_bg = sum(1 for x in range(cw) if not is_bg_pixel(*cp[x, 0][:3]))
        if top_non_bg > 0:
            print(f"WARNING: {filename} has {top_non_bg} non-bg pixels on top crop edge (top_inset={top_inset})")

        cleaned = remove_background_floodfill(cell)
        final = trim_and_scale(cleaned)
        out_path = OUT_DIR / filename
        final.save(out_path, "PNG")
        print(f"Saved {out_path.name}: {final.size[0]}x{final.size[1]} (from {cell.size[0]}x{cell.size[1]})")
        results.append((filename, final))

    return results


def build_contact_sheet(items: list[tuple[str, Image.Image]], out_path: Path) -> None:
    cols = 4
    rows = (len(items) + cols - 1) // cols
    cell_w, cell_h = 300, 310
    bg = Image.new("RGBA", (cols * cell_w, rows * cell_h), (0x12, 0x18, 0x20, 255))
    draw = ImageDraw.Draw(bg)

    for idx, (name, spr) in enumerate(items):
        c = idx % cols
        r = idx // cols
        cx = c * cell_w
        cy = r * cell_h
        draw.rectangle([cx + 4, cy + 4, cx + cell_w - 4, cy + cell_h - 4], outline=(50, 70, 90, 255), width=1)
        px = cx + (cell_w - spr.size[0]) // 2
        py = cy + 14 + (256 - spr.size[1]) // 2
        bg.paste(spr, (px, py), spr)
        draw.text((cx + 12, cy + 282), name, fill=(220, 235, 245, 255))

    bg.convert("RGB").save(out_path, "PNG")
    print(f"Wrote contact sheet: {out_path}")


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    monkey_map = [
        (0, 0, "monkey_front_0.png"),
        (1, 0, "monkey_front_1.png"),
        (2, 0, "monkey_left_0.png"),
        (3, 0, "monkey_left_1.png"),
        (0, 1, "monkey_right_0.png"),
        (1, 1, "monkey_right_1.png"),
        (2, 1, "monkey_climb_0.png"),
        (3, 1, "monkey_climb_1.png"),
    ]
    native_map = [
        (0, 0, "tribesman_down_0.png"),
        (1, 0, "tribesman_down_1.png"),
        (2, 0, "tribesman_up_0.png"),
        (3, 0, "tribesman_up_1.png"),
        (0, 1, "tribesman_left_0.png"),
        (1, 1, "tribesman_left_1.png"),
        (2, 1, "tribesman_right_0.png"),
        (3, 1, "tribesman_right_1.png"),
    ]

    extracted: list[tuple[str, Image.Image]] = []
    extracted.extend(extract_sheet(SPRITES_DIR / "Monkey_Hi.png", monkey_map, top_inset=175))
    extracted.extend(extract_sheet(SPRITES_DIR / "Native_Set_Hi.png", native_map, top_inset=185))
    build_contact_sheet(extracted, Path("/tmp/cp_hires_contact.png"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
