#!/usr/bin/env python3
"""Convert raw backgrounds / key art / audio into game-ready assets.

    python3 tools/art/build_env.py --raw /path/to/raw
Backgrounds are box-downscaled to a 360 px tall pixel grid and palette-reduced
so they match the sprite pipeline. Audio is trimmed/normalised to OGG Vorbis.
"""
import argparse, os, subprocess
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
BG_OUT = os.path.join(ROOT, "assets", "game", "bg")
UI_OUT = os.path.join(ROOT, "assets", "game", "ui")
SFX_OUT = os.path.join(ROOT, "assets", "game", "audio", "sfx")
BGM_OUT = os.path.join(ROOT, "assets", "game", "audio", "music")
BACKGROUNDS = ["street_a", "street_b", "street_c", "garage_a", "garage_b", "garage_c", "rooftop"]
MUSIC = ["bgm_title", "bgm_street", "bgm_garage", "bgm_boss"]


def pixelate(src, height, colors):
    im = Image.open(src).convert("RGB")
    w = round(im.width * height / im.height)
    small = im.resize((w, height), Image.BOX)
    return small.quantize(colors=colors, method=Image.MEDIANCUT, dither=Image.NONE).convert("RGB")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True)
    ap.add_argument("--skip-audio", action="store_true")
    a = ap.parse_args()
    for d in (BG_OUT, UI_OUT, SFX_OUT, BGM_OUT):
        os.makedirs(d, exist_ok=True)
    for name in BACKGROUNDS:
        img = pixelate(os.path.join(a.raw, "bg_%s.png" % name), 360, 128)
        if name.startswith("street"):
            # The generated facades sit low; lift them 40 px and extend the wet road
            # with a mirrored strip so the walkable depth band is deeper.
            shift = 40
            body = img.crop((0, shift, img.width, 360))
            strip = img.crop((0, 360 - shift, img.width, 360)).transpose(Image.FLIP_TOP_BOTTOM)
            out = Image.new("RGB", (img.width, 360))
            out.paste(body, (0, 0))
            out.paste(strip, (0, 360 - shift))
            img = out
        img.save(os.path.join(BG_OUT, name + ".png"), optimize=True)
        print("bg", name, img.size)
    # Title key art: 640x360 pixel grid, stored 2x nearest so UI can show it crisply.
    key = pixelate(os.path.join(a.raw, "keyart.png"), 360, 160)
    key.save(os.path.join(UI_OUT, "keyart.png"), optimize=True)
    key.resize((1280, 720), Image.NEAREST).save(os.path.join(ROOT, "assets", "game", "ui", "loading-background.webp"), quality=88)
    cover = Image.open(os.path.join(a.raw, "cover.png")).convert("RGB")
    cover.resize((1280, 720), Image.LANCZOS).save(os.path.join(UI_OUT, "cover.jpg"), quality=88)
    if a.skip_audio:
        return
    adir = os.path.join(a.raw, "audio")
    for f in sorted(os.listdir(adir)):
        stem, ext = os.path.splitext(f)
        if ext != ".mp3":
            continue
        src = os.path.join(adir, f)
        if stem in MUSIC:
            dst = os.path.join(BGM_OUT, stem.replace("bgm_", "") + ".ogg")
            flt = "loudnorm=I=-16:TP=-1.5:LRA=11"
            q = "4"
        else:
            dst = os.path.join(SFX_OUT, stem + ".ogg")
            flt = ("silenceremove=start_periods=1:start_threshold=-45dB,"
                   "areverse,silenceremove=start_periods=1:start_threshold=-50dB,areverse,"
                   "loudnorm=I=-14:TP=-1.0:LRA=7")
            q = "5"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", src, "-af", flt, "-ar", "44100",
                        "-ac", "1" if stem not in MUSIC else "2", "-c:a", "libvorbis", "-q:a", q, dst], check=True)
        print("audio", os.path.basename(dst))


if __name__ == "__main__":
    main()
