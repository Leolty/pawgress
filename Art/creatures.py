"""The three creatures, their props and how they act. A brush from "brushes.py" decides what that looks like.

All three are equally tall and carry their logo at the same height. At the notch, one unit is one dot of the screen.
"""
import numpy as np
from math import cos, pi, radians, sin
import shapes as s
from shapes import blend, block, box, circle, curve, limb, oval, polygon, rgb, turned, union

MIDDLE, GROUND, TOP = 27, 59, 25  # Everybody stands between TOP and GROUND.
LOGO = 18

# Has to match Sheet.swift: the poses in the order of the sheet, and how many pictures each one has.
POSES = {"work": 12, "jump": 16, "beam": 8, "rest": 24, "sleep": 12, "wait": 12, "stop": 12}


# MARK: Props

def logo(brush, agent, x, y, step=0, gray=False):
    def color(paint): return paint @ np.full((3, 3), 1 / 3) * 0.45 + 60 if gray else paint
    if agent == "claude":
        brush.mark(f"spark {step % 2}", x, y, color(rgb("#FF9A72")))
    elif agent == "gpt":
        brush.mark("cloud", x, y, color(blend(["#C2B8FF", "#7F9CFF", "#4A50FF"], (s.Y - y + 5.5) / 11)), solid=True)
        brush.mark("logo arrow", x - 2.5, y, color(rgb("#FFFFFF")))
        if step % 2 == 0: brush.mark("logo cursor", x + 2.5, y + 2, color(rgb("#FFFFFF")))
    else:
        low = np.clip((s.Y - y + 5) / 10 * 1.7 - 0.15, 0, 1)[..., None]
        brush.mark("arch", x, y, color(blend(["#7ED36B", "#F6C140", "#FF5B45"], ((s.X - x) / 13 + 0.5) * 1.6 - 0.3) * (1 - low) + rgb("#4B9BFF") * low))

def laptop(brush, bright):
    x, y, line = MIDDLE, GROUND - 1, "#131735"
    lid = polygon([(x - 12, y - 12), (x + 12, y - 12), (x + 13.5, y - 1), (x - 13.5, y - 1)])
    brush.part(lid, ["#8D97C8", "#5B659B", "#454E80", "#363E6B"], line, depth=2, hard=True)
    brush.flat(np.maximum(lid, s.Y - y + 11), "#A9F3FF" if bright else "#6FC9EE")
    brush.mark("paw", x, y - 6, rgb("#DCE6FF" if bright else "#A9B6EC"))
    brush.part(box(x, y + 0.5, 31, 3, 1.2), ["#AEB7E0", "#8D97C8", "#6B75AB", "#6B75AB"], line, depth=2, hard=True)

CONFETTI = ["#7DF0C8", "#FFD166", "#FF9EC4", "#8FB8FF"]

def bits(brush, t):
    """Small pieces of finished work that pop up from the keyboard."""
    for i in range(4):
        u = (t + i / 4) % 1
        size = 1.6 if u < 0.75 else 1
        brush.behind(block(brush.snap(MIDDLE + (-1 if i % 2 else 1) * (20 + 3 * sin(i * 2.1 + u * 3))), brush.snap(GROUND - 14 - u * 22), size, size), CONFETTI[i])

def confetti(brush, t):
    for i in range(14):
        angle, far = i * 2.4 + 0.3, 16 + 8 * (1 - (1 - t) ** 2) * (0.75 + 0.25 * sin(i * 5.0))
        x, y = MIDDLE + cos(angle) * far, 32 + sin(angle) * far + 18 * t * t - 6
        if t < 0.85 or i % 2: brush.behind(block(brush.snap(x), brush.snap(y), 1.6 if i % 3 else 1, 1.6 if i % 2 else 2), CONFETTI[i % 4])

def snores(brush, t, x, y):
    for i in range(2):
        u = (t + i / 2) % 1
        if u < 0.86: brush.mark("snore" if u > 0.4 else "small snore", x + (2 if u > 0.4 else 1.5) + u * 5 + 1.5 * sin(u * 6), y + (2 if u > 0.4 else 1.5) - u * 13, rgb("#8FA2FF"))

def stars(brush, t, y):
    for i in range(3):
        angle = 2 * pi * (t + i / 3)
        brush.mark("star", MIDDLE + 16 * cos(angle), y + 3 * sin(angle), rgb("#FFD45E" if sin(angle) > -0.3 else "#B98B2E"))

def call(brush, t):
    x, y = 8, 18 - brush.snap(abs(sin(t * 2 * pi)) * 2)
    brush.part(circle(x, y, 5.6), ["#FFE08A", "#FFC93C", "#FFB01F", "#E88F0C"], "#5A3206", depth=4, hard=True)
    brush.mark("call", x, y, rgb("#5A3206"))

def shadow(brush, width): brush.behind(oval(MIDDLE, GROUND + 0.5, width, 1.9), "#5B66B8", 0.275)


# MARK: Acting. All three follow the same few numbers.

def act(pose, i):
    """up: units above the ground. squash: units shorter. left, right: the arms, from 0 (down) to 1 (up)."""
    a = dict(up=0, squash=0, left=0.0, right=0.0, face="open", look=0, tilt=0, lies=False, floats=0)
    if pose == "work":
        tap = i % 3 == 0
        a.update(up=int(i % 6 < 3), left=0.22 * tap, right=0.22 * (not tap), face="busy", look=(-1, 0, 1, 1)[i // 3], floats=2)
    elif pose == "jump":
        up, squash, arms = [(0, 3, 0), (0, 5, 0.1), (3, -1, 0.8), (6, -2, 1), (7, -1, 1), (6, 0, 1), (4, 0, 1), (0, 4, 0.8), (0, 2, 0.7),
                            (2, -1, 0.9), (3, 0, 1), (0, 3, 0.8), (0, 1, 0.7), (0, 0, 0.7), (0, 0, 0.4), (0, 0, 0)][i]
        a.update(up=up, squash=squash, left=arms, right=arms, face="happy")
    elif pose == "beam":
        a.update(face="happy", squash=int(i >= 4))
    elif pose == "rest":
        a.update(squash=int(i % 12 >= 6), face="shut" if i in (4, 17) else "open", look=-2 if 8 <= i < 13 else 2 if 19 <= i < 23 else 0)
    elif pose == "sleep":
        a.update(squash=2 * (0 < i < 7), face="shut", lies=True)
    elif pose == "wait":
        a.update(up=(0, 0, 2, 4, 2, 0)[i % 6], squash=2 * (i % 6 == 0), left=0.1, right=1.0 if i % 4 < 2 else 0.72, floats=1)
    elif pose == "stop":
        a.update(face="cross", tilt=(-4, -2, 2, 4, 2, -2)[i // 2], squash=1, left=-0.1, right=-0.1)
    return a, i / POSES[pose]


# MARK: The creatures. Each one returns where its head ends.

def eyes(brush, agent, a, y, gap, ink, second=None):
    name = a["face"] if a["face"] in ("happy", "shut", "cross") else f"{agent} {a['face']}"
    for side in (-1, 1): brush.mark(name, MIDDLE + a["look"] + side * gap, y + side * a["tilt"] * 0.13, rgb(ink), second)

def claude(brush, a, t):
    line, legs = "#43190F", 2 if a["lies"] else 7
    bottom, height, width = GROUND - legs - a["up"], 27 - a["squash"], 34 + 2 * (a["squash"] >= 2)
    top, tilt, soft = bottom - height, a["tilt"], brush.soft
    for x in (-13.5, -7.5, 7.5, 13.5): brush.part(box(MIDDLE + x, bottom + legs / 2 - 1, 3 + soft, legs + 2, soft), ["#D97757", "#D97757", "#CC6B4A", "#B9583C"], line, depth=1.5)
    def arm(side, up): return box(MIDDLE + side * (width / 2 + 2), top + 17 - brush.snap(up * 10), 7, 6, 2 * soft)
    body = box(MIDDLE, (top + bottom) / 2, width, height, 4 * soft, tilt, (MIDDLE, bottom))
    brush.part(union(body, arm(-1, a["left"]), arm(1, a["right"])), ["#E9906E", "#DE7F5E", "#D97757", "#C2623F"], line, depth=3, tones=(0.45, 0.3, -0.4))
    eyes(brush, "claude", a, top + 10, 10, "#2B0F09")
    return top

PUFFS = [(-6.2, -6.8, 7), (5.4, -7.4, 7.6), (-12.2, 0.4, 6.8), (12.4, -0.4, 6.9), (-8.4, 5.8, 6.2), (8.6, 5.8, 6.2), (0, 4.6, 7.6), (0, -1.6, 9)]

def codex(brush, a, t):
    line, low, squash = "#141A52", ["#B4C1FF", "#8399FF", "#6481F8", "#4C62DA"], a["squash"]
    hip = GROUND - (2 if a["lies"] else 4) - a["up"]
    neck = hip - (3 if a["lies"] else 6) + squash * 0.5
    y, tilt = neck - 10 + squash * 0.5, a["tilt"]
    def arm(side, up):
        raised = up >= 0.6
        degrees = 30 + (up - 0.6) * 42 if raised else (0 if a["lies"] or squash > 2 else -58) + up * 90
        brush.part(limb(MIDDLE + side * 7, neck + (0.5 if a["lies"] else 2.5), 11.5 if raised else 5.5, degrees, side, 2.2, 2.6), low, line, depth=3)
    arms = [(-1, a["left"]), (1, a["right"])]
    for side in (-1, 1): brush.part(box(MIDDLE + side * (6 if a["lies"] else 4.2), GROUND - 2.5 - a["up"], 6, 6, 2.2), low, line, depth=3.5)
    brush.part(box(MIDDLE, (hip + neck) / 2, 14 + squash * 0.5, hip - neck + 5, 4), low, line, depth=4)
    for side, up in arms:
        if up < 0.6: arm(side, up)
    c, n = cos(radians(tilt)), sin(radians(tilt))
    puffs = [circle(MIDDLE + px * c - (y + py - neck) * n, neck + px * n + (y + py - neck) * c, r) for px, py, r in PUFFS]
    height = (s.Y - y + 15) / 28
    brush.part(union(*puffs), blend(["#D4CDFF", "#97A8FF", "#5F7EFB"], height if brush.soft else np.round(height * 7) / 7), line, tones=(0.74, 0.4, -0.36))
    brush.crease((abs(puffs[0] + 0.3) < 0.55) & (union(*puffs) < -0.5) & (s.Y < y - 6.5) & (s.X > MIDDLE - 3))
    screen = box(MIDDLE, y + 1.5, 23, 14, 4.5, tilt, (MIDDLE, neck))
    brush.flat(screen - 1, "#4356D6")
    brush.flat(screen, "#171D56", screen=True)
    brush.flat(np.maximum(screen + 1.2, s.Y - y + 3), "#232B74", screen=True)
    for side, up in arms:
        if up >= 0.6: arm(side, up)
    middle, ink = brush.snap(y + 1.5), "#8CF5F0"
    if a["face"] == "busy":
        brush.mark("arrow", MIDDLE - 5.5, middle - 0.5, rgb(ink))
        if int(t * 4) % 2 == 0: brush.mark("cursor", MIDDLE + 4, middle + 2, rgb(ink))
    else:
        eyes(brush, "gpt", a, middle - (a["face"] == "happy"), 5.5, ink)
        if a["face"] == "happy": brush.mark("tongue", MIDDLE, middle + 3, rgb("#FF9EC4"))
    return y - 15

SPOTS = [(0, 0, "#FFA62B"), (8, 5, "#FF5747"), (-8, 5, "#E9D53C"), (-14, 14, "#62D27A"), (14, 14, "#FF6F9A"), (0, 13, "#FFB45A"), (-5, 14, "#B4DB62"),
         (6, 14, "#FF8F78"), (-14, 23, "#2FC3CF"), (14, 23, "#A07FFF"), (0, 24, "#62ABFF"), (-10, 34, "#3E9BFF"), (10, 34, "#5B82FF")]

def gemini(brush, a, t):
    lies, tilt = a["lies"], a["tilt"]
    base = GROUND - a["up"] - (a["floats"] and a["floats"] - 1 + brush.snap(sin(4 * pi * t) * 0.5 + 0.5))
    height, w = (23 if lies else GROUND - TOP) - a["squash"], 15 + a["squash"] * 0.5 + 3 * lies
    top, door = base - height, base - (4.5 if lies else 7)
    at = lambda x, y: (MIDDLE + x * w, y)
    right = curve([at(0, top), at(0.62, top), at(0.9, top + height * 0.22), at(0.96, top + height * 0.5)],
                  [at(0.96, top + height * 0.5), at(1, top + height * 0.7), at(1.08, top + height * 0.8), at(1.1, base - 3)],
                  [at(1.1, base - 3), at(1.1, base), at(1, base), at(0.8, base)], [at(0.8, base), at(0.45, base), at(0.36, base), at(0.34, base - 2)],
                  [at(0.34, base - 2), at(0.3, door + 1.5), at(0.18, door), at(0, door)])
    px, py = turned(tilt, MIDDLE, base)
    body = polygon(right + [at(0, door)] + [(2 * MIDDLE - x, y) for x, y in reversed(right)], px, py)
    arm = lambda side, up: limb(MIDDLE + side * w * 0.92, top + height * 0.56, 5.5 + up * 2.5, -42 + up * 100, side, 2.5, 2.8)
    color, total = np.zeros((*s.X.shape, 3)), np.zeros(s.X.shape)
    for x, y, spot in SPOTS:
        near = 1 / ((px - MIDDLE - x * w / 15.5) ** 2 + (py - top - y * height / 37) ** 2 + 10) ** 1.7
        color, total = color + rgb(spot) * near[..., None], total + near
    brush.part(union(body, arm(-1, a["left"]), arm(1, a["right"])), color / total[..., None], "#1C2150", tones=(0.78, 0.45, -0.5))
    y, ink = brush.snap(top + height * 0.4), "#11142F"
    eyes(brush, "gemini", a, y, 6, ink, "#FFFFFF")
    if a["face"] == "happy": brush.mark("grin", MIDDLE, y + 4.5, rgb(ink), "#FF6F8E")
    elif a["face"] == "open": brush.mark("smile", MIDDLE + a["look"], y + 5, rgb(ink))
    return top

CREATURES = {"claude": claude, "gpt": codex, "gemini": gemini}

def draw(brush, agent, pose, i, plain=False):
    """One picture. A plain one has only the creature."""
    a, t = act(pose, i)
    top = CREATURES[agent](brush, a, t)
    if plain: return
    if pose == "work":
        laptop(brush, i % 4 < 2)
        logo(brush, agent, MIDDLE, LOGO - brush.snap(abs(sin(2 * pi * t)) * 1.4), i // 2)
        bits(brush, t)
    elif pose == "jump":
        toss = brush.snap(5 * sin(pi * (i - 2) / 8)) if 2 <= i <= 10 else 0
        logo(brush, agent, MIDDLE, max(6, LOGO - a["up"] - toss), i // 2 if i < 11 else 0)
        if i >= 3: confetti(brush, (i - 3) / 13)
    elif pose == "sleep": snores(brush, t, MIDDLE + 15, top)
    elif pose == "stop":
        logo(brush, agent, MIDDLE + a["tilt"] * 0.4, LOGO, gray=True)
        stars(brush, t, top + 2)
    else:
        logo(brush, agent, MIDDLE, LOGO - a["up"] + (a["squash"] > 0))
        if pose == "wait": call(brush, t)
    if pose in ("work", "jump", "wait"): shadow(brush, 14 if a["up"] < 3 else 10)
