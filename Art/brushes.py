"""What the creatures look like in each style. `Dots` draws the Pixel style, and `Layers` collects what the smooth styles in "styles.py" paint."""
import numpy as np
import shapes as s
from marks import MARKS
from shapes import rgb

def as_rgb(color): return rgb(color) if isinstance(color, str) else color


class Dots:
    """Puts dots straight onto the grid. Everything sits on whole dots."""
    soft = 0

    def __init__(self): self.color, self.alpha = np.zeros((s.H, s.W, 3)), np.zeros((s.H, s.W))

    def snap(self, value): return round(value)

    def fill(self, where, color):
        color = as_rgb(color)
        self.color[where] = color if color.ndim == 1 else color[where]
        self.alpha[where] = 255

    def flat(self, shape, color, screen=False): self.fill(shape < 0, color)

    def behind(self, shape, color, alpha=1.0):
        where = (shape < 0) & (self.alpha == 0)
        self.color[where], self.alpha[where] = rgb(color), round(alpha * 255)

    def crease(self, where): self.color[where] *= [0.8, 0.82, 0.95]

    def part(self, shape, paint, line, depth=6.0, tones=(0.78, 0.45, -0.45), hard=False):
        """A solid part with a dark line around it, lit from the upper left. `paint` is one color for every dot, or four tones from light to dark."""
        self.fill((shape >= 0) & (shape < 1), line)
        gy, gx = np.gradient(shape)
        light = -(gx * 0.45 + gy * 0.9) / (np.hypot(gx, gy) + 1e-6) * np.clip(1 + shape / depth, 0, 1) ** 1.3
        tone = np.select([light > t for t in tones], [0, 1, 2], 3)
        if isinstance(paint, list):
            color = np.array([rgb(p) for p in paint])[tone]
        else:
            color = np.round(paint / 12) * 12
            for index, change in ((0, lambda c: c + (255 - c) * 0.42), (1, lambda c: c + (255 - c) * 0.1), (3, lambda c: c * [0.74, 0.74, 0.86])):
                color = np.where((tone == index)[..., None], change(color), color)
        self.fill(shape < 0, color)

    def mark(self, name, x, y, color, second=None, solid=False):
        rows = MARKS[name][0]
        x, y = round(x - len(rows[0]) / 2), round(y - len(rows) / 2)
        for letter, paint in (("#", color), ("o", second)):
            where = np.zeros((s.H, s.W), bool)
            for j, row in enumerate(rows):
                for i, found in enumerate(row):
                    if found == letter and 0 <= y + j < s.H and 0 <= x + i < s.W: where[y + j, x + i] = True
            if where.any(): self.fill(where, paint)

    def pixels(self): return np.dstack([self.color, self.alpha]).clip(0, 255).astype(np.uint8)


class Layers:
    """Collects what a smooth style needs to know about every dot: its color, which way it faces, how far the edge is, and where the lines and lights are."""
    soft = 1

    def __init__(self):
        shape = s.X.shape
        self.color, self.normal = np.zeros((*shape, 3)), np.zeros((*shape, 3))
        self.cover, self.mark_cover, self.line = np.zeros(shape), np.zeros(shape), np.zeros(shape)
        self.edge, self.dark, self.hard = np.full(shape, 1e3), np.zeros(shape), np.zeros(shape)
        self.normal[..., 2] = 1
        self.unit = 1 / (s.X[0, 1] - s.X[0, 0])
        self.extras = []

    def snap(self, value): return value

    def inside(self, shape): return np.clip(0.5 - shape * self.unit, 0, 1)

    def mix(self, target, value, by): target += (value - target) * (by[..., None] if target.ndim == 3 else by)

    def part(self, shape, paint, line=None, depth=6.0, tones=None, hard=False):
        by = self.inside(shape)
        # What lies in front leaves a soft shadow on what is behind it.
        self.color *= (1 - 0.3 * np.exp(-np.maximum(shape, 0) / 1.1) * self.cover * (1 - by))[..., None]
        gy, gx = np.gradient(shape)
        length, bend = np.hypot(gx, gy) + 1e-6, np.clip(1 + shape / (depth * 1.25), 0, 1)
        side = bend ** 1.6
        self.mix(self.normal, np.dstack([gx / length * side, gy / length * side, np.sqrt(np.maximum(0, 1 - side ** 2))]), by)
        self.mix(self.color, rgb(paint[1]) * 0.5 + rgb(paint[2]) * 0.5 if isinstance(paint, list) else paint, by)
        self.finish(shape, by)
        self.mix(self.mark_cover, 0.0, by)
        self.mix(self.hard, float(hard), self.inside(shape - 2.5) if hard else by)

    def finish(self, shape, by):
        self.mix(self.line, 0.0, by)
        self.line = np.maximum(self.line, np.exp(-(np.abs(shape + 0.6) / 0.62) ** 2))
        self.cover = np.maximum(self.cover, by)
        self.edge = np.minimum(self.edge, shape)
        self.mix(self.dark, 0.0, by)

    def flat(self, shape, color, screen=False):
        by = self.inside(shape)
        self.mix(self.color, as_rgb(color), by)
        self.mix(self.normal, np.array([0.0, 0, 1]), by)
        if screen: self.mix(self.dark, 1.0, by)
        else: self.finish(shape, by)

    def crease(self, where): pass

    def behind(self, shape, color, alpha=1.0): self.extras.append((shape - 0.2, rgb(color), alpha))

    def mark(self, name, x, y, color, second=None, solid=False):
        """`solid` marks have an outline of their own where others are only a line."""
        _, first, inner = MARKS[name]
        if solid: return self.part(first(x, y), color, depth=2.5, hard=True)
        for shape, paint in ((first(x, y), color), (inner(x, y) if inner else None, second)):
            if shape is None: continue
            by, paint = self.inside(shape), as_rgb(paint)
            self.mix(self.color, paint, by)
            self.mix(self.normal, np.array([0.0, 0, 1]), by)
            self.mix(self.line, 0.0, by)
            self.mark_cover = np.maximum(self.mark_cover, by)
            self.cover = np.maximum(self.cover, by)
