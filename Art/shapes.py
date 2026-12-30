"""Shapes on a grid of 54 by 62 units. Each one is the distance to its edge, negative inside."""
import numpy as np
from math import cos, radians, sin

W, H = 54, 62
X = Y = np.zeros((1, 1))

def use(scale):
    """Sets how many dots a unit has. A style of pixels needs one, and a smooth one needs several."""
    global X, Y
    Y, X = (np.mgrid[0:H * scale, 0:W * scale] + 0.5) / scale

def rgb(text): return np.array([int(text[i:i + 2], 16) for i in (1, 3, 5)], float)

def blend(stops, at):
    """A gradient through evenly spaced colors, for places from 0 to 1."""
    at = np.clip(at, 0, 1) * (len(stops) - 1)
    return np.stack([np.interp(at, range(len(stops)), channel) for channel in np.array([rgb(s) for s in stops]).T], -1)

def circle(x, y, r): return np.hypot(X - x, Y - y) - r

def oval(x, y, a, b): return (np.hypot((X - x) / a, (Y - y) / b) - 1) * min(a, b)

def block(x, y, a, b): return np.maximum(abs(X - x) - a, abs(Y - y) - b)

def turned(degrees, x, y):
    c, s = cos(radians(degrees)), sin(radians(degrees))
    return x + (X - x) * c + (Y - y) * s, y - (X - x) * s + (Y - y) * c

def box(x, y, w, h, r=0.0, tilt=0, about=None):
    px, py = turned(tilt, *(about or (x, y)))
    dx, dy = abs(px - x) - w / 2 + r, abs(py - y) - h / 2 + r
    return np.hypot(np.maximum(dx, 0), np.maximum(dy, 0)) + np.minimum(np.maximum(dx, dy), 0) - r

def stick(x0, y0, x1, y1, r0, r1=None):
    dx, dy = x1 - x0, y1 - y0
    t = np.clip(((X - x0) * dx + (Y - y0) * dy) / (dx * dx + dy * dy), 0, 1)
    return np.hypot(X - x0 - dx * t, Y - y0 - dy * t) - (r0 + ((r0 if r1 is None else r1) - r0) * t)

def limb(x, y, length, degrees, side, r0, r1):
    return stick(x, y, x + side * length * cos(radians(degrees)), y - length * sin(radians(degrees)), r0, r1)

def stroke(x, y, points, r): return union(*[stick(x + a, y + b, x + c, y + d, r) for (a, b), (c, d) in zip(points, points[1:])])

def polygon(points, px=None, py=None):
    px, py = X if px is None else px, Y if py is None else py
    distance, inside = np.full(X.shape, 1e9), np.zeros(X.shape, bool)
    for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
        ex, ey = bx - ax, by - ay
        t = np.clip(((px - ax) * ex + (py - ay) * ey) / max(ex * ex + ey * ey, 1e-9), 0, 1)
        distance = np.minimum(distance, np.hypot(px - ax - ex * t, py - ay - ey * t))
        if ay != by: inside ^= ((ay > py) != (by > py)) & (px < ex * (py - ay) / ey + ax)
    return np.where(inside, -distance, distance)

def curve(*parts, steps=14):
    return [tuple(sum(w * p[k] for w, p in zip(((1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3), part)) for k in (0, 1))
            for part in parts for t in np.arange(steps) / steps]

def union(*shapes): return np.minimum.reduce(shapes)
