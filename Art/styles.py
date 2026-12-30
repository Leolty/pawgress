"""The smooth styles. Each one turns the layers of a picture into colors from 0 to 1 with their opacity. `thick` is above 1 at the small size, where fine lines would get lost."""
from functools import lru_cache

import numpy as np
from scipy.ndimage import distance_transform_edt, gaussian_filter, map_coordinates
import shapes as s

LIGHT = np.array([-0.5, -0.68, 0.54])

def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)

def noise(size, seed):
    """Soft random values from 0 to 1 that stay where they are. `size` is in units."""
    return patch(size, seed, s.X.shape)

@lru_cache
def patch(size, seed, shape):
    grid = np.random.default_rng(seed).random((int(s.H / size) + 4, int(s.W / size) + 4))
    return np.clip(map_coordinates(grid, [s.Y / size + 1, s.X / size + 1], order=3, mode="nearest"), 0, 1)

def luminance(color): return color @ [0.3, 0.59, 0.11]

def saturated(color, by): return np.clip(luminance(color)[..., None] * (1 - by) + color * by, 0, 1)

def light_marks(p, color):
    """On dark bodies, dark eyes turn into light ones."""
    return np.where((luminance(color) < 0.3)[..., None], np.array([1, 0.95, 0.88]), color)

def under(rgba, layers, look):
    """Puts the loose bits behind the creature."""
    color, alpha = rgba
    color = color * alpha[..., None]
    for shape, paint, opacity in layers.extras:
        c, a = look(shape, paint / 255)
        a = a * opacity * (1 - np.maximum(alpha, layers.cover))
        color, alpha = color + c * a[..., None], alpha + a
    return color / np.maximum(alpha, 1e-4)[..., None], alpha

def plain(layers): return lambda shape, paint: (paint, layers.inside(shape))


def flat(p, thick):
    color = p.color / 255 * (1 - 0.1 * p.normal[..., 1] * (1 - p.mark_cover))[..., None]
    return under((color, p.cover), p, plain(p))

def glass(p, thick):
    c, n, body = p.color / 255, p.normal, 1 - np.maximum(p.mark_cover, p.dark * 0.6)
    rim, up, light = 1 - n[..., 2], n[..., 1], n @ LIGHT
    color = saturated(c, 1.25) * (1.0 + 0.1 * rim - 0.2 * smooth(-0.1, -0.8, up) * rim)[..., None]
    # Light comes in from above, and gathers at the lower edge.
    color = color + (0.55 * smooth(0.3, 0.95, rim) * smooth(0.1, 0.9, up) * body)[..., None] * (0.4 + 0.6 * c)
    color = color + (0.4 * smooth(0.6, 1, rim) * smooth(-0.2, -0.9, up) * body)[..., None]
    gy, gx = np.gradient(gaussian_filter(p.edge, 0.6 * p.unit))
    toward = -(gx * 0.55 + gy * 0.83) / (np.hypot(gx, gy) + 1e-6)
    shine = np.exp(-((p.edge + 2.7) / 0.85) ** 4) * smooth(0.72, 0.9, toward) * (1 - p.dark) * (1 - p.hard)
    window = smooth(0.94, 0.98, light) * smooth(0.12, 0.3, rim)
    color = color + (0.8 * np.maximum(shine, window * 0.7) * body)[..., None]
    color = np.where((p.mark_cover > 0.5)[..., None], c, color)
    return under((np.clip(color, 0, 1), p.cover * (1 - 0.1 * body * n[..., 2])), p, plain(p))

def plush(p, thick):
    fine, strand, soft = noise(0.42, 1), noise(0.75, 2), noise(2.6, 3)
    fuzz = p.edge - (0.35 + 1.15 * strand + 0.5 * fine - 0.45)
    fur = np.clip(0.5 - fuzz * 1.6, 0, 1)
    if (p.cover > 0.98).any():  # The hairs at the edge have the color of the body behind them.
        rows, columns = distance_transform_edt(p.cover < 0.98, return_distances=False, return_indices=True)
        c, n = p.color[rows, columns] / 255, p.normal[rows, columns]
    else: c, n = p.color / 255, p.normal
    marks, hard = p.mark_cover, p.hard
    shade = 0.66 + 0.4 * np.clip(n @ LIGHT, 0, 1) + 0.12 * soft
    color = saturated(c, 1.05) * (shade * (0.84 + 0.3 * strand * fine + 0.1 * fine))[..., None]
    # Eyes and signs are sewn on, and laptops have no fur.
    sleek = np.maximum(marks, hard)
    color = color * (1 - sleek[..., None]) + p.color / 255 * sleek[..., None]
    alpha = np.maximum(fur * (1 - hard) + p.cover * hard, marks)
    return under((np.clip(color, 0, 1), alpha), p, plain(p))

def chalk(p, thick):
    grain, coarse, wobble = noise(0.35, 4), noise(1.1, 5), noise(3.2, 6)
    push = [np.indices(s.X.shape)[0] + (wobble - 0.5) * 1.5 * p.unit, np.indices(s.X.shape)[1] + (noise(3.2, 7) - 0.5) * 1.5 * p.unit]
    drawn = map_coordinates(p.line, push, order=1, mode="nearest")
    if thick > 1: drawn = np.clip(gaussian_filter(drawn, 0.35 * p.unit) * 1.7, 0, 1)
    c = saturated(p.color / 255, 0.85)
    c = np.where((p.mark_cover > 0.5)[..., None], light_marks(p, p.color / 255), c * 0.75 + 0.25)
    hatch = 0.5 + 0.5 * np.sin((s.X + s.Y) * 2.6 + coarse * 3)
    fill = p.cover * (0.34 + 0.36 * hatch * grain + 0.2 * coarse) * (1 - 0.75 * p.dark)
    line = drawn * smooth(0.1, 0.55, grain + 0.35)
    marks = p.mark_cover * (0.72 + 0.28 * grain)
    alpha = np.maximum(np.maximum(fill, line), marks)
    color = c + ((1 - c) * 0.4) * (line * (1 - p.mark_cover))[..., None]
    return under((np.clip(color, 0, 1), np.clip(alpha, 0, 1)), p, lambda shape, paint: (paint * 0.8 + 0.2, p.inside(shape) * (0.55 + 0.45 * grain)))

def neon(p, thick):
    own = saturated(p.color / 255, 1.5)
    own = own / np.maximum(own.max(-1, keepdims=True), 0.35)
    marks = p.mark_cover
    # Lines on a dark mark would be dark. They take the color next to them.
    tube = np.where((marks > 0.5)[..., None], light_marks(p, p.color / 255), own)
    lit = np.clip(np.maximum(p.line ** (1 / thick), marks), 0, 1)
    glow = sum(np.dstack([gaussian_filter(tube[..., k] * lit, size * p.unit) for k in range(3)]) * strength for size, strength in ((0.7, 0.75), (1.9, 0.6)))
    core = tube * lit[..., None] + 0.45 * (smooth(0.75, 1, lit) * (1 - marks))[..., None]
    body = own * (0.13 * p.cover * (1 - p.dark * 0.8))[..., None]
    color = core + glow + body
    most = np.maximum(color.max(-1, keepdims=True), 1)
    color = np.clip(color / most + 0.07 * (most - 1), 0, 1)  # Too much light keeps its color.
    alpha = np.clip(np.maximum(color.max(-1), p.cover * 0.55), 0, 1)
    return under((np.clip(color / np.maximum(alpha, 1e-3)[..., None], 0, 1), alpha), p, plain(p))

STYLES = {"flat": flat, "glass": glass, "plush": plush, "chalk": chalk, "neon": neon}
