#!/usr/bin/env python3
"""Makes the pictures of the README and the web page. Needs Pillow, Node 22 and Google Chrome, and the app has to be built.

`scripts/pictures.py banner film` only makes these two.
"""
import pathlib, subprocess, sys, tempfile
from PIL import Image, ImageDraw

root = pathlib.Path(__file__).resolve().parent.parent
out, web = root / "docs/pictures", root / "docs/page"
AGENTS = ["claude", "gpt", "gemini"]
STYLES = ["pixel", "flat", "glass", "plush", "chalk", "neon"]

def save(frames, name, rate, **options):
    """A film. `rate` is in pictures per second, or a list with the length of every picture."""
    durations = rate if isinstance(rate, list) else [round(1000 * (i + 1) / rate) - round(1000 * i / rate) for i in range(len(frames))]
    frames[0].save(out / f"{name}.webp", save_all=True, append_images=frames[1:], duration=durations, loop=0, method=6, **options)

def rounded(size, radius, part=1):
    mask = Image.new("L", (size[0] * 4, size[1] * 4))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, size[0] * 4 - 1, size[1] * 4 - 1), radius * 4, fill=255)
    return mask.resize(size, Image.LANCZOS)

def pictures(folder): return [Image.open(path).convert("RGBA") for path in sorted(folder.glob("*.png"))]

def banner(frames, name):
    mask = rounded(frames[0].size, 28)
    for frame in frames: frame.putalpha(mask)
    save(frames, name, 12, quality=82, minimize_size=True)

def cells(agent, style):
    """All pictures of a creature, twice as large as in the panel."""
    sheet = Image.open(web / f"creatures/{agent}-{style}.webp").convert("RGBA")
    w, h = sheet.width // 12, sheet.height // 8
    return [sheet.crop((i % 12 * w, i // 12 * h, (i % 12 + 1) * w, (i // 12 + 1) * h)).resize((216, 248), Image.NEAREST) for i in range(96)]

def moods():
    """One tile for everything that a creature does."""
    clips = {"working": ("claude", range(0, 12), 1), "waiting": ("gpt", range(72, 84), 1), "done": ("gemini", [*range(12, 28), *range(28, 36), *range(28, 36)], 5.5), "resting": ("claude", range(36, 60), 6),
             "asleep": ("gpt", range(60, 72), 4), "faded": ("gemini", range(60, 72), 4), "stopped": ("claude", range(84, 96), 2)}
    for name, (agent, order, seconds) in clips.items():
        all_cells, frames = cells(agent, "pixel"), []
        for i in order:
            tile = Image.new("RGBA", (312, 312), (0, 0, 0, 255))
            pet = all_cells[i].copy()
            if name == "faded": pet.putalpha(pet.getchannel("A").point(lambda a: a // 2))
            tile.alpha_composite(pet, (48, 30))
            tile.putalpha(rounded(tile.size, 40))
            frames.append(tile)
        rate = [88] * 16 + [300] * 16 if name == "done" else len(frames) / seconds
        save(frames, name, rate, lossless=True)

def styles():
    """Everybody at work, in every style."""
    table = [[cells(agent, style)[:12] for style in STYLES] for agent in AGENTS]
    frames = []
    for i in range(12):
        stage = Image.new("RGBA", (6 * 236 + 44, 3 * 262 + 40), (8, 7, 18, 255))
        for y, line in enumerate(table):
            for x, clip in enumerate(line): stage.alpha_composite(clip[i], (32 + x * 236, 14 + y * 262))
        stage.putalpha(rounded(stage.size, 48))
        frames.append(stage)
    save(frames, "styles", 12, quality=72)

def pointer():
    """The arrow of a Mac, three times too large and then made smaller."""
    points = [(0, 0), (0, 51), (12, 40), (20, 59), (29, 55), (21, 37), (37, 37)]
    arrow = Image.new("RGBA", (180, 240))
    pen = ImageDraw.Draw(arrow)
    shape = [(x * 3 + 18, y * 3 + 18) for x, y in points]
    pen.line([*shape, shape[0], shape[1]], fill="white", width=18, joint="curve")
    pen.polygon(shape, fill="black")
    return arrow.resize((45, 60), Image.LANCZOS)

def film(frames, land):
    """The app's own animations in front of a landscape, with a pointer that shows why the panel opens."""
    arrow, mask = pointer(), rounded(land.size, 28)
    bar = Image.new("RGBA", (land.width, 64), (24, 18, 60, 96))
    path = [(0, 1130, 640), (3.1, 1130, 640), (3.8, 900, 40), (5.1, 900, 40), (5.8, 760, 300), (7.2, 760, 300), (7.9, 1130, 640), (9, 1130, 640)]
    done = []
    for i, frame in enumerate(frames):
        at = i / 20
        (a, x0, y0), (b, x1, y1) = next(pair for pair in zip(path, path[1:]) if pair[0][0] <= at <= pair[1][0])
        u = (at - a) / (b - a)
        u = u * u * (3 - 2 * u)
        stage = land.copy()
        stage.alpha_composite(bar)
        stage.alpha_composite(frame.crop((0, 0, frame.width, min(frame.height, stage.height))), ((stage.width - frame.width) // 2, 0))
        stage.alpha_composite(arrow, (round(x0 + (x1 - x0) * u), round(y0 + (y1 - y0) * u)))
        stage.putalpha(mask)
        done.append(stage)
    save(done, "film", 20, quality=80)

if __name__ == "__main__":
    browser = {"banner": ["banner"], "banner-dark": ["banner-dark"], "download": ["download"], "play": ["play"], "card": ["card"], "film": ["land"], "dmg": ["dmg"]}
    wanted = sys.argv[1:] or [*browser, "moods", "styles"]
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as name:
        folder = pathlib.Path(name)
        if parts := [part for one in wanted for part in browser.get(one, [])]: subprocess.run(["node", root / "scripts/frames.mjs", folder, *parts], check=True)
        for one in wanted:
            if one.startswith("banner"): banner(pictures(folder / one), one)
            elif one in ("download", "play"): Image.open(folder / f"{one}.png").save(out / f"{one}.png", optimize=True)
            elif one == "card": Image.open(folder / "card.png").convert("RGB").save(web / "card.png", optimize=True)
            elif one == "dmg": # For sharp and for normal screens
                large = Image.open(folder / "dmg.png").convert("RGB")
                large.save(folder / "2.png", dpi=(144, 144))
                large.resize((600, 400), Image.LANCZOS).save(folder / "1.png", dpi=(72, 72))
                subprocess.run(["tiffutil", "-cathidpicheck", folder / "1.png", folder / "2.png", "-out", root / "App/dmg-background.tiff"], check=True, capture_output=True)
            elif one == "film":
                pawshot = subprocess.run(["swift", "build", "-c", "release", "--product", "pawshot", "--show-bin-path"], cwd=root, check=True, capture_output=True, text=True).stdout.strip() + "/pawshot"
                subprocess.run([pawshot, "film", folder / "app"], cwd=root, check=True)
                film(pictures(folder / "app"), Image.open(folder / "land.png").convert("RGBA"))
            elif one == "moods": moods()
            elif one == "styles": styles()
            else: raise SystemExit(f"There is no picture called {one}.")
    for path in sorted([*out.iterdir(), web / "card.png"]): print(f"{path.stat().st_size // 1024:6} KB  {path.name}")
