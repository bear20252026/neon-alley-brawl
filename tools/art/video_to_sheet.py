#!/usr/bin/env python3
"""Turn a generated "walk in place on green screen" video into a 4x2 walk sheet.

Usage:
  python3 tools/art/video_to_sheet.py --video raw/video/nova_walk.mp4 \
      --out raw/walk/nova_walk_video.png [--frames 8] [--skip 0.6] [--preview /tmp/x.png]

Steps: extract every frame with ffmpeg, key out the green, find the gait period
(one full left+right cycle) from how similar the figure is to itself over time,
pick the most loop-friendly start frame (a wide-stance contact pose), and sample
N evenly spaced frames across one period into a transparent 4x2 sheet that
tools/art/build_sprites.py reads like any other walk sheet (cell 576x768).
"""
import argparse
import glob
import os
import shutil
import subprocess
import tempfile

import numpy as np
from PIL import Image
from scipy import ndimage

CELL_W, CELL_H = 576, 768


def extract(video, tmp):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-i", video, "-vsync", "0",
                    os.path.join(tmp, "f%04d.png")], check=True)
    return sorted(glob.glob(os.path.join(tmp, "f*.png")))


def key_green(rgb):
    r, g, b = [rgb[..., i].astype(np.int16) for i in range(3)]
    greenness = g - np.maximum(r, b)
    alpha = np.clip((90 - greenness) / 50.0, 0.0, 1.0)  # >=90 fully keyed, <=40 opaque
    solid = alpha > 0.5
    lab, n = ndimage.label(solid)
    if n:
        sizes = ndimage.sum(solid, lab, range(1, n + 1))
        keep = np.isin(lab, 1 + np.nonzero(sizes >= max(400, sizes.max() * 0.02))[0])
        alpha = alpha * keep
    alpha = ndimage.binary_erosion(alpha > 0.5, iterations=1).astype(np.float32)
    out = rgb.astype(np.float32).copy()
    # despill: pull residual green on the fringe down to the red/blue level
    spill = out[..., 1] > np.maximum(out[..., 0], out[..., 2])
    out[..., 1] = np.where(spill, np.maximum(out[..., 0], out[..., 2]), out[..., 1])
    rgba = np.dstack([out, alpha * 255]).astype(np.uint8)
    return rgba


def figure(rgba):
    ys, xs = np.nonzero(rgba[..., 3] > 0)
    top, bottom = ys.min(), ys.max()
    h = bottom - top
    band = (ys >= top + h * 0.12) & (ys <= top + h * 0.55)  # torso: stable x anchor
    cx = float(np.median(xs[band]))
    return cx, top, bottom


def signature(rgba, cx, bottom, size=48):
    """Legs+arms silhouette and colour, aligned on torso x and the feet line."""
    h = 420
    x0 = int(cx) - 260
    crop = np.zeros((h, 520, 4), np.uint8)
    src = rgba[max(0, bottom - h + 1):bottom + 1, max(0, x0):x0 + 520]
    crop[h - src.shape[0]:, :src.shape[1]] = src
    small = np.asarray(Image.fromarray(crop).resize((size, size * h // 520), Image.BILINEAR)).astype(np.float32) / 255
    return small


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--video", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--frames", type=int, default=8)
    ap.add_argument("--skip", type=float, default=0.6, help="seconds to skip while the motion settles")
    ap.add_argument("--min-period", type=int, default=14)
    ap.add_argument("--max-period", type=int, default=48)
    ap.add_argument("--preview")
    a = ap.parse_args()

    fps_txt = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                              "stream=r_frame_rate", "-of", "csv=p=0", a.video],
                             capture_output=True, text=True, check=True).stdout.strip()
    num, den = fps_txt.split("/")
    fps = float(num) / float(den)
    tmp = tempfile.mkdtemp()
    try:
        paths = extract(a.video, tmp)
        keyed = [key_green(np.asarray(Image.open(p).convert("RGB"))) for p in paths]
    finally:
        shutil.rmtree(tmp)
    start = int(a.skip * fps)
    info = [figure(k) for k in keyed]
    sigs = np.stack([signature(k, cx, b) for k, (cx, _, b) in zip(keyed, info)])
    n = len(sigs)
    flat = sigs.reshape(n, -1)

    def dist(i, j):
        return float(np.mean(np.abs(flat[i] - flat[j])))

    # gait period: the lag with the lowest average self-difference. A half cycle
    # (one step) also scores well, so prefer the larger lag when both are close.
    scores = {}
    for p in range(a.min_period // 2, min(a.max_period, n - start - 1) + 1):
        idx = range(start, n - p)
        scores[p] = float(np.mean([dist(i, i + p) for i in idx]))
    full = [p for p in scores if p >= a.min_period]
    period = min(full, key=lambda p: scores[p])
    half = round(period / 2)
    if half in scores and period * 2 in scores and scores[period * 2] < scores[period] * 1.15:
        period *= 2  # what we found was a single step; take both legs
    print("fps %.2f frames %d period %d (%.2fs) score %.4f  half-lag score %.4f" % (
        fps, n, period, period / fps, scores[period], scores.get(half, -1)))

    # start frame: best loop closure, then the widest stance (contact pose)
    cands = list(range(start, n - period))
    closure = np.array([dist(i, i + period) for i in cands])
    good = [c for c, s in zip(cands, closure) if s <= np.percentile(closure, 30)]

    def stance(i):
        k = keyed[i][..., 3] > 0
        ys, xs = np.nonzero(k)
        low = ys > ys.min() + (ys.max() - ys.min()) * 0.8
        return xs[low].max() - xs[low].min()

    t0 = max(good, key=stance)
    picks = [t0 + round(k * period / a.frames) for k in range(a.frames)]
    print("start", t0, "picks", picks)

    sheet = Image.new("RGBA", (CELL_W * 4, CELL_H * 2), (0, 0, 0, 0))
    heights = [info[i][2] - info[i][1] for i in picks]
    scale = min(1.0, (CELL_H - 40) / max(heights), (CELL_W - 40) / max(
        np.ptp(np.nonzero(keyed[i][..., 3])[1]) for i in picks))
    for k, i in enumerate(picks):
        img = Image.fromarray(keyed[i])
        cx, top, bottom = info[i]
        img = img.resize((int(img.width * scale), int(img.height * scale)), Image.LANCZOS)
        # same scale for every frame, feet on a shared line, torso centred:
        # the natural body bob from the video is kept
        ox = CELL_W * (k % 4) + CELL_W // 2 - int(cx * scale)
        oy = CELL_H * (k // 4) + CELL_H - 20 - int(bottom * scale)
        cell = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
        cell.paste(img, (ox, oy))
        box = (CELL_W * (k % 4), CELL_H * (k // 4), CELL_W * (k % 4 + 1), CELL_H * (k // 4 + 1))
        mask = Image.new("L", sheet.size, 0)
        mask.paste(255, box)
        sheet = Image.composite(cell, sheet, mask)
    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    sheet.save(a.out)
    print("wrote", a.out, "heights", heights)
    if a.preview:
        bg = Image.new("RGBA", sheet.size, (40, 36, 60, 255))
        bg.alpha_composite(sheet)
        bg.convert("RGB").resize((sheet.width // 2, sheet.height // 2)).save(a.preview)


if __name__ == "__main__":
    main()
