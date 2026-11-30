#!/usr/bin/env python3
"""Neon Alley Brawl sprite pipeline.

Turns high-resolution pose sheets (4x2 grids, transparent PNG, character facing
right) into true low-resolution pixel-art atlases that the game loads at runtime.

    python3 tools/art/build_sprites.py --raw /path/to/raw_sheets

For every character it writes assets/game/sprites/<name>.png plus <name>.json:
uniform cells, one shared anchor (feet centre) and a frame-name -> index map.
Swap a raw sheet, rerun this script and the game picks the new frames up.
"""
import argparse, json, os
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "game", "sprites")
OUTLINE = (14, 8, 26, 255)

# 8-frame walk cycles (contact, down, passing, up for each leg) live in their own
# sheets under raw/walk/. Every frame of such a sheet is scaled to the character's
# walk_height, whatever size the generated art was drawn at. Sheets whose name ends in
# "_video" were cut from a generated clip (tools/art/video_to_sheet.py); their frames
# already agree in size, so the whole cycle shares one scale.
WALK8 = ["walk%d" % i for i in range(1, 9)]
FIT_SHEETS_HEIGHT = 0.98  # a walking stride stands a touch lower than the idle pose
# relative figure height per walk phase: contact, down, passing, up (x2). Feet stay on
# the ground line, so these ratios are what makes the head bob through the cycle.
WALK_PHASE_HEIGHT = [1.0, 0.95, 1.02, 0.99, 1.0, 0.95, 1.02, 0.99]

# name -> list of (sheet, [8 frame names or None], options)
CHARACTERS = {
    "nova": {
        "height": 100, "walk_height": 100, "ref": ("player_a", "idle1"), "colors": 56,
        "sheets": [
            ("player_a", ["idle1", "idle2", None, None, None, None, "jump", "jumpkick"]),
            # cut from a generated video with tools/art/video_to_sheet.py (image-model
            # version: walk/nova_walk)
            ("walk/nova_walk_video", WALK8),
            ("player_b", ["jab", "cross", "highkick", "uppercut", "heavy_windup", "sidekick", "roll", "hurt"]),
            ("player_c", ["down", "getup", "grab", "grab_knee", "throw", "pickup", "victory", "dizzy"]),
            ("player_d", ["crate_hold", "crate_walk", "crate_throw", "sign_idle", "sign_windup", "sign_swing", "sign_smash", "sign_walk"]),
        ],
        # per-sheet scale multipliers relative to the reference sheet (measured)
        "sheet_scale": {},
        "largest_only": ["crate_throw"],
    },
    "grunt": {"height": 96, "walk_height": 96, "ref": ("grunt", "idle"), "colors": 40,
              "sheets": [("grunt", ["idle", None, None, None, "windup", "punch", "hurt", "down"]),
                         ("walk/grunt_walk", WALK8)]},
    "shield": {"height": 102, "walk_height": 97, "ref": ("shield", "idle"), "colors": 44,
               "sheets": [("shield", ["idle", None, None, "windup", "bash", "guardbreak", "hurt", "down"]),
                          ("walk/shield_walk", WALK8)]},
    "knife": {"height": 100, "ref": ("knife", "idle"), "ref_height": 87, "walk_height": 100, "colors": 40,
              "sheets": [("knife", ["idle", None, None, "windup", "throw", "backflip", "hurt", "down"]),
                         ("walk/knife_walk", WALK8)]},
    "boss": {"height": 148, "walk_height": 139, "ref": ("boss_a", "idle"), "colors": 56,
             "sheets": [("boss_a", ["idle", None, None, "punch_windup", "punch", "slam_windup", "slam", "charge"]),
                        ("walk/boss_walk", WALK8),
                        ("boss_b", ["hurt", "down", "getup", "roar", "dizzy", "grab", "swipe", "defeated"])]},
}
# Standalone objects: sheet -> {name: target_size_px (longest side)}
OBJECTS = {
    "props": (["crate", "crate_broken", "sign", "knife", "noodle", "can", "trashcan", "tires"],
              {"crate": 30, "crate_broken": 34, "sign": 58, "knife": 16, "noodle": 18, "can": 15, "trashcan": 34, "tires": 34}, 48),
    "fx": (["spark", "burst", "dust", "slash", "shockwave", "block", "orb", "stars"],
           {"spark": 30, "burst": 58, "dust": 30, "slash": 46, "shockwave": 72, "block": 32, "orb": 22, "stars": 30}, 40),
}
LYING = {"down", "crate_broken"}


def load_components(path, cols=4, rows=2):
    img = Image.open(path).convert("RGBA")
    arr = np.asarray(img).astype(np.float32)
    alpha = arr[..., 3]
    mask = alpha > 40
    # merge nearby parts (weapons, flying debris) with a dilation before labelling
    grown = ndimage.binary_dilation(mask, iterations=10)
    labels, n = ndimage.label(grown)
    h, w = mask.shape
    cw, ch = w / cols, h / rows
    cells = {i: [] for i in range(cols * rows)}
    objs = ndimage.find_objects(labels)
    next_label = n + 1
    pieces = []
    for idx, sl in enumerate(objs, start=1):
        if sl is None:
            continue
        if (sl[1].stop - sl[1].start) > cw * 1.25:
            # dilation bridged two neighbouring poses: split by raw connectivity
            sub, sn = ndimage.label(mask[sl] & (labels[sl] == idx), structure=np.ones((3, 3)))
            for j, ssl in enumerate(ndimage.find_objects(sub), start=1):
                region = (sub[ssl] == j)
                full = (slice(sl[0].start + ssl[0].start, sl[0].start + ssl[0].stop),
                        slice(sl[1].start + ssl[1].start, sl[1].start + ssl[1].stop))
                labels[full][region] = next_label
                pieces.append((next_label, full))
                next_label += 1
            continue
        pieces.append((idx, sl))
    for idx, sl in pieces:
        comp = (labels[sl] == idx) & mask[sl]
        area = int(comp.sum())
        if area < 400:
            continue
        ys, xs = np.nonzero(comp)
        cy = ys.mean() + sl[0].start
        cx = xs.mean() + sl[1].start
        cell = int(min(rows - 1, cy // ch)) * cols + int(min(cols - 1, cx // cw))
        cells[cell].append((area, idx, sl))
    return arr, mask, labels, cells


def frame_mask(mask, labels, comps, largest_only=False):
    comps = sorted(comps, reverse=True)
    if largest_only:
        comps = comps[:1]
    m = np.zeros_like(mask)
    for _, idx, sl in comps:
        m[sl] |= (labels[sl] == idx) & mask[sl]
    ys, xs = np.nonzero(m)
    return m, (ys.min(), ys.max() + 1, xs.min(), xs.max() + 1)


def downscale(arr, m, box, scale):
    y0, y1, x0, x1 = box
    crop = arr[y0:y1, x0:x1].copy()
    crop[..., 3] *= m[y0:y1, x0:x1]
    a = crop[..., 3:4] / 255.0
    prem = np.concatenate([crop[..., :3] * a, crop[..., 3:4]], axis=2)
    tw = max(1, int(round((x1 - x0) * scale)))
    th = max(1, int(round((y1 - y0) * scale)))
    chans = [np.asarray(Image.fromarray(prem[..., c].astype(np.float32), mode="F").resize((tw, th), Image.BOX)) for c in range(4)]
    out = np.stack(chans, axis=2)
    alpha = out[..., 3]
    rgb = out[..., :3] / np.maximum(alpha[..., None] / 255.0, 1e-3)
    solid = alpha > 110
    res = np.zeros((th, tw, 4), np.uint8)
    res[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    res[..., 3] = np.where(solid, 255, 0)
    return res


def add_outline(img):
    a = img[..., 3] > 0
    pad = np.pad(a, 1)
    neigh = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
    ring = neigh & ~a
    img[ring] = OUTLINE
    return img


def darken_edges(img):
    # interior pixels touching transparency get pulled toward the outline colour
    a = img[..., 3] > 0
    pad = np.pad(a, 1)
    edge = a & ~(pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:])
    img[edge, :3] = (img[edge, :3].astype(np.float32) * 0.55 + np.array(OUTLINE[:3]) * 0.45).astype(np.uint8)
    return img


def quantize(frames, colors):
    # shared palette across all frames of one character
    widths = sum(f.shape[1] + 2 for f in frames)
    hmax = max(f.shape[0] for f in frames)
    strip = np.zeros((hmax, widths, 4), np.uint8)
    x = 0
    for f in frames:
        strip[:f.shape[0], x:x + f.shape[1]] = f
        x += f.shape[1] + 2
    solid = strip[..., 3] > 0
    rgb = Image.fromarray(strip[..., :3])
    pal = rgb.quantize(colors=colors, method=Image.MEDIANCUT, dither=Image.NONE)
    out = []
    for f in frames:
        q = Image.fromarray(f[..., :3]).quantize(palette=pal, dither=Image.NONE).convert("RGB")
        g = np.asarray(q).copy()
        res = np.zeros_like(f)
        res[..., :3] = g
        res[..., 3] = f[..., 3]
        out.append(res)
    return out


def anchor_of(img, name):
    a = img[..., 3] > 0
    ys, xs = np.nonzero(a)
    bottom = ys.max() + 1
    if name in LYING or name.startswith("down"):
        return (xs.min() + xs.max()) / 2.0, bottom
    h = bottom - ys.min()
    band = (ys >= ys.min() + h * 0.12) & (ys <= ys.min() + h * 0.55)
    cx = float(np.median(xs[band])) if band.any() else float(np.median(xs))
    return cx, bottom


def build_character(raw, name, spec):
    ref_sheet, ref_frame = spec["ref"]
    sheet_data = {}
    for sheet, names in spec["sheets"]:
        sheet_data[sheet] = (names, load_components(os.path.join(raw, sheet + ".png")))
    names, (arr, mask, labels, cells) = sheet_data[ref_sheet]
    _, rb = frame_mask(mask, labels, cells[names.index(ref_frame)])
    # ref_height: target height of the reference frame when it is not a full standing pose
    base_scale = spec.get("ref_height", spec["height"]) / float(rb[1] - rb[0])
    frames, fnames, report = [], [], []
    for sheet, names in spec["sheets"]:
        names, (arr, mask, labels, cells) = sheet_data[sheet]
        scale = base_scale * spec.get("sheet_scale", {}).get(sheet, 1.0)
        fit = sheet.startswith("walk/")
        if sheet.endswith("_video"):
            # sheets cut from a video (tools/art/video_to_sheet.py) are already
            # consistent in size: one scale for the whole cycle keeps the real bob
            hs = [frame_mask(mask, labels, cells[i])[1] for i in range(len(names)) if cells[i]]
            med = float(np.median([b[1] - b[0] for b in hs]))
            scale = spec.get("walk_height", spec["height"] * FIT_SHEETS_HEIGHT) / med
            fit = False
        for i, fname in enumerate(names):
            if fname is None or not cells[i]:
                continue
            m, box = frame_mask(mask, labels, cells[i], fname in spec.get("largest_only", []))
            if fit:
                # generated figures drift in size from cell to cell; give every walk
                # frame the same height (scaled by its walk phase)
                target = spec.get("walk_height", spec["height"] * FIT_SHEETS_HEIGHT) * WALK_PHASE_HEIGHT[i]
                scale = target / float(box[1] - box[0])
            img = downscale(arr, m, box, scale)
            frames.append(img)
            fnames.append(fname)
            report.append((sheet, fname, box[1] - box[0], img.shape))
    frames = quantize(frames, spec["colors"])
    frames = [add_outline(np.pad(darken_edges(f), ((2, 2), (2, 2), (0, 0)))) for f in frames]
    anchors = [anchor_of(f, n) for f, n in zip(frames, fnames)]
    left = max(ax for ax, _ in anchors)
    right = max(f.shape[1] - ax for f, (ax, _) in zip(frames, anchors))
    up = max(ay for _, ay in anchors)
    down = max(f.shape[0] - ay for f, (_, ay) in zip(frames, anchors))
    cw, ch = int(np.ceil(left + right)) + 2, int(np.ceil(up + down)) + 2
    ax0, ay0 = int(np.ceil(left)) + 1, int(np.ceil(up)) + 1
    cols = 8
    rows = (len(frames) + cols - 1) // cols
    atlas = np.zeros((rows * ch, cols * cw, 4), np.uint8)
    for k, (f, (ax, ay)) in enumerate(zip(frames, anchors)):
        ox = (k % cols) * cw + ax0 - int(round(ax))
        oy = (k // cols) * ch + ay0 - int(round(ay))
        atlas[oy:oy + f.shape[0], ox:ox + f.shape[1]] = np.where(f[..., 3:4] > 0, f, atlas[oy:oy + f.shape[0], ox:ox + f.shape[1]])
    Image.fromarray(atlas).save(os.path.join(OUT, name + ".png"), optimize=True)
    meta = {"cell": [cw, ch], "anchor": [ax0, ay0], "cols": cols,
            "frames": {n: k for k, n in enumerate(fnames)}}
    with open(os.path.join(OUT, name + ".json"), "w") as fh:
        json.dump(meta, fh, indent=1)
    for r in report:
        print(name, *r)
    print(name, "cell", cw, ch, "frames", len(frames))


def build_objects(raw, sheet, names, sizes, colors):
    arr, mask, labels, cells = load_components(os.path.join(raw, sheet + ".png"))
    frames = []
    for i, n in enumerate(names):
        m, box = frame_mask(mask, labels, cells[i])
        longest = max(box[1] - box[0], box[3] - box[2])
        frames.append(downscale(arr, m, box, sizes[n] / float(longest)))
    frames = quantize(frames, colors)
    for n, f in zip(names, frames):
        f = np.pad(f, ((1, 1), (1, 1), (0, 0)))
        if sheet == "props":
            f = add_outline(np.pad(darken_edges(f), ((1, 1), (1, 1), (0, 0))))
        Image.fromarray(f).save(os.path.join(OUT, "%s_%s.png" % (sheet, n)), optimize=True)
        print(sheet, n, f.shape)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True)
    ap.add_argument("--only", default="")
    args = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    for name, spec in CHARACTERS.items():
        if not args.only or name in args.only.split(","):
            build_character(args.raw, name, spec)
    for sheet, (names, sizes, colors) in OBJECTS.items():
        if not args.only or sheet in args.only.split(","):
            build_objects(args.raw, sheet, names, sizes, colors)


if __name__ == "__main__":
    main()
