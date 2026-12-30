#!/usr/bin/env python3
"""Draws the creatures again after a change in "Art". Needs NumPy, SciPy and Pillow. The app does not: it only contains the finished pictures.

`scripts/draw.py pixel plush` only draws these two styles.
"""
import os, pathlib, sys
os.environ.setdefault("VECLIB_MAXIMUM_THREADS", "1")  # One process per picture is enough.
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")
os.environ.setdefault("MKL_NUM_THREADS", "1")
from multiprocessing import Pool

import numpy as np
from PIL import Image, ImageDraw

root = pathlib.Path(__file__).resolve().parent.parent
out = root / "Art/Pictures"
sys.dont_write_bytecode = True
sys.path.insert(0, str(root / "Art"))
import shapes
from brushes import Dots, Layers
from creatures import CREATURES, POSES, draw
from styles import STYLES

COLUMNS = 12  # Has to match Sheet.swift.
FINE = 4  # Smooth styles are painted this much larger, and then made smaller.
NAMES = ["pixel", *STYLES]  # In the order of the settings.
FRAMES = [(pose, i) for pose, count in POSES.items() for i in range(count)]

def dots(agent, pose, i, plain=False):
    shapes.use(1)
    brush = Dots()
    draw(brush, agent, pose, i, plain)
    return Image.fromarray(brush.pixels())

def painted(style, agent, pose, i):
    """One picture at the size of the notch, and one for the panel, which is twice as large."""
    shapes.use(FINE)
    layers = Layers()
    draw(layers, agent, pose, i)
    result = []
    for zoom, thick in ((1, 1.6), (2, 1)):
        color, alpha = STYLES[style](layers, thick)
        solid, n = np.dstack([color * alpha[..., None], alpha]), FINE // zoom
        small = solid.reshape(shapes.H * zoom, n, shapes.W * zoom, n, 4).mean((1, 3))
        small[..., :3] /= np.maximum(small[..., 3:], 1e-4)
        result.append(Image.fromarray((small * 255).round().clip(0, 255).astype(np.uint8)))
    return result

def framed(picture):
    """With an empty edge, so that nothing of a picture shows up beside its neighbor on the sheet."""
    empty = Image.new("RGBA", picture.size)
    empty.paste(picture.crop((1, 1, picture.width - 1, picture.height - 1)), (1, 1))
    return empty

def row(job):
    """One row of a sheet, small and large."""
    style, agent, start = job
    pictures = [[dots(agent, *frame)] if style == "pixel" else painted(style, agent, *frame) for frame in FRAMES[start:start + COLUMNS]]
    return [[framed(size) for size in picture] for picture in pictures]

def save(name, sheet): sheet.save(out / f"{name}.webp", lossless=name.endswith("pixel"), quality=100 if name.endswith("pixel") else 88, method=6)

def icon():
    """The three of them below the notch."""
    def rounded(corners, radius):
        mask = Image.new("L", (4096, 4096))
        ImageDraw.Draw(mask).rounded_rectangle([4 * c for c in corners], 4 * radius, fill=255)
        return mask.resize((1024, 1024), Image.LANCZOS)
    sky = shapes.blend(["#FFE9CF", "#FFC79E"], (np.arange(1024) - 100) / 824)[:, None]
    scene = Image.fromarray(np.broadcast_to(sky, (1024, 1024, 3)).astype(np.uint8)).convert("RGBA")
    scene.paste((0, 0, 0, 255), mask=rounded((292, 0, 732, 218), 56))
    for agent, x, y in (("gpt", 106, 190), ("gemini", 486, 190), ("claude", 296, 400)):
        scene.alpha_composite(dots(agent, "beam", 0, plain=True).resize((shapes.W * 8, shapes.H * 8), Image.NEAREST), (x, y))
    whole = Image.new("RGBA", (1024, 1024))
    whole.paste(scene, mask=rounded((100, 100, 924, 924), 185))
    return whole

if __name__ == "__main__":
    wanted = sys.argv[1:] or NAMES
    if unknown := set(wanted) - set(NAMES): raise SystemExit(f"There is no style called {', '.join(sorted(unknown))}. There are: {', '.join(NAMES)}")
    out.mkdir(exist_ok=True)
    jobs = [(style, agent, start) for style in wanted for agent in CREATURES for start in range(0, len(FRAMES), COLUMNS)]
    sheets = {}
    with Pool(max(1, (os.cpu_count() or 2) - 2)) as pool:
        for (style, agent, start), pictures in zip(jobs, pool.imap(row, jobs)):
            for size, name in enumerate([f"{agent}-pixel"] if style == "pixel" else [f"{agent}-{style}-small", f"{agent}-{style}-large"]):
                w, h = pictures[0][size].size
                sheet = sheets.setdefault(name, Image.new("RGBA", (w * COLUMNS, h * (len(FRAMES) // COLUMNS))))
                for i, picture in enumerate(pictures): sheet.paste(picture[size], (i * w, start // COLUMNS * h))
        pool.starmap(save, sheets.items())

    w, h = shapes.W * 2, shapes.H * 2
    def cell(agent, style, index):
        """One finished picture at the size of the panel."""
        name = f"{agent}-pixel" if style == "pixel" else f"{agent}-{style}-large"
        if name not in sheets: sheets[name] = Image.open(out / f"{name}.webp").convert("RGBA")
        cw, ch = sheets[name].width // COLUMNS, sheets[name].height * COLUMNS // len(FRAMES)
        x, y = index % COLUMNS * cw, index // COLUMNS * ch
        return sheets[name].crop((x, y, x + cw, y + ch)).resize((w, h), Image.NEAREST)

    # One resting creature of every kind, for the settings.
    samples = Image.new("RGBA", (w * len(NAMES), h * len(CREATURES)))
    for y, agent in enumerate(CREATURES):
        for x, style in enumerate(NAMES): samples.paste(cell(agent, style, FRAMES.index(("rest", 0))), (x * w, y * h))
    samples.save(out / "samples.webp", lossless=True, method=6)
    icon().save(out / "icon.webp", quality=95)

    # Everybody at work, for the readme.
    film = []
    for i in range(POSES["work"]):
        stage = Image.new("RGBA", ((w + 16) * len(NAMES) + 32, (h + 12) * len(CREATURES) + 28))
        ImageDraw.Draw(stage).rounded_rectangle((0, 0, stage.width - 1, stage.height - 1), 28, fill=(16, 16, 20, 255))
        for y, agent in enumerate(CREATURES):
            for x, style in enumerate(NAMES): stage.alpha_composite(cell(agent, style, i), (24 + x * (w + 16), 16 + y * (h + 12)))
        film.append(stage)
    (root / "docs").mkdir(exist_ok=True)
    film[0].save(root / "docs/styles.webp", save_all=True, append_images=film[1:], duration=83, loop=0, quality=80, method=6)
    pictures = list(out.glob("*.webp"))
    print(f"{len(pictures)} pictures, {sum(p.stat().st_size for p in pictures) // 1024} KB")
