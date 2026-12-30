"""Small drawings: eyes, mouths, signs. Each one exists twice, as dots for the Pixel style and as a shape for the smooth ones.

In the dots, "#" is the main color and "o" the second one. The shapes are drawn around their middle.
"""
from math import cos, pi, sin
import shapes as s

def smile(r=0.75, w=2.2, h=1.1): return lambda x, y: s.stroke(x, y, [(w * cos(a), h * (2 * sin(a) - 1)) for a in [pi * i / 8 for i in range(9)]], r)
def arc(r, w, h): return lambda x, y: s.stroke(x, y, [(-w * cos(a), h * (1 - 2 * sin(a))) for a in [pi * i / 8 for i in range(9)]], r)
def lines(r, *paths): return lambda x, y: s.union(*[s.stroke(x, y, path, r) for path in paths])
def slab(w, h, r): return lambda x, y: s.box(x, y, w, h, r)
def grin(x, y): return s.np.maximum(s.oval(x, y - 1.2, 2.7, 3), y - 1.2 - s.Y)

HAPPY = (["  #  ", " ### ", "## ##", "#   #"], arc(0.75, 2.2, 1.3), None)
SHUT = (["#   #", "## ##", " ### "], smile(), None)
CROSS = (["#   #", "## ##", " ### ", "## ##", "#   #"], lines(0.75, [(-1.8, -1.8), (1.8, 1.8)], [(-1.8, 1.8), (1.8, -1.8)]), None)

# name: (dots, shape of the main color, shape of the second one)
MARKS = {
    "happy": HAPPY, "shut": SHUT, "cross": CROSS,
    "claude open": (["###"] * 6, slab(3, 6, 0.8), None),
    "claude busy": (["###"] * 4, slab(3, 4, 0.8), None),
    "gpt open": ([" # ", "###", "###", "###", "###", " # "], slab(2.8, 6, 1.4), None),
    "gemini open": ([" ### ", "#oo##", "#oo##", "#####", "#####", "####o", " ### "], lambda x, y: s.oval(x, y, 2.5, 3.5), lambda x, y: s.union(s.circle(x - 0.7, y - 1.4, 1), s.circle(x + 1, y + 1.6, 0.5))),
    "gemini busy": ([" ### ", "#oo##", "#oo##", "#####", " ### "], lambda x, y: s.oval(x, y, 2.5, 2.6), lambda x, y: s.circle(x - 0.6, y - 0.8, 0.95)),
    "arrow": (["##   ", " ##  ", "  ## ", "   ##", "  ## ", " ##  ", "##   "], lines(0.95, [(-1.5, -2.6), (1.4, 0), (-1.5, 2.6)]), None),
    "cursor": (["######", "######"], slab(6, 1.9, 0.9), None),
    "tongue": (["####", " ## "], lambda x, y: s.np.maximum(s.oval(x, y - 1, 2, 2), y - 1 - s.Y), None),
    "grin": (["######", " oooo ", "  oo  "], grin, lambda x, y: grin(x, y) + 0.7),
    "smile": (["#  #", " ## "], smile(0.5, 1.4, 0.6), None),
    "paw": ([" # # ", "# # #", " ### ", " ### "], lambda x, y: s.union(s.oval(x, y + 0.9, 1.5, 1.2), *[s.circle(x + a, y + b, 0.55) for a, b in ((-2, -0.2), (-0.75, -1.4), (0.75, -1.4), (2, -0.2))]), None),
    "snore": (["####", "  # ", " #  ", "####"], lines(0.45, [(-1.5, -1.5), (1.5, -1.5), (-1.5, 1.5), (1.5, 1.5)]), None),
    "small snore": (["###", " # ", "###"], lines(0.4, [(-1, -1), (1, -1), (-1, 1), (1, 1)]), None),
    "star": ([" # ", "###", " # "], lambda x, y: (abs(s.X - x) + 1e-6) ** 0.6 + (abs(s.Y - y) + 1e-6) ** 0.6 - 1.5, None),
    "call": (["##", "##", "##", "  ", "##"], lambda x, y: s.union(s.stick(x, y - 2, x, y + 0.4, 0.95, 0.75), s.circle(x, y + 2.1, 0.95)), None),
    "logo arrow": (["##  ", " ## ", "  ##", " ## ", "##  "], lines(0.7, [(-1, -1.7), (0.9, 0), (-1, 1.7)]), None),
    "logo cursor": (["####"], slab(3.8, 1.3, 0.6), None),
    "spark 0": (["    #    ", " #  #  # ", "  # # #  ", "   ###   ", "#########", "   ###   ", "  # # #  ", " #  #  # ", "    #    "], None, None),
    "spark 1": (["  #   #  ", "  #   #  ", "## # # ##", "  #####  ", "   ###   ", "  #####  ", "## # # ##", "  #   #  ", "  #   #  "], None, None),
    "cloud": (["    ####     ", "  ########## ", " ############", " ############", "#############", "############ ", "#############", " ############", " ########### ", "  ########## ", "     ####    "],
              lambda x, y: s.union(*[s.circle(x + 13 * a, y + 13 * b, 3) for a, b in ((-0.085, -0.25), (0.195, -0.19), (0.26, 0.07), (0.075, 0.25), (-0.205, 0.19), (-0.26, -0.065))], s.circle(x, y, 3.6)), None),
    "arch": (["     ###     ", "    #####    ", "    #####    ", "   #######   ", "   #######   ", "  ###   ###  ", "  ##     ##  ", " ###     ### ", "###       ###", "##         ##"],
             lambda x, y: s.polygon((lambda right: [(x + a, y + b) for a, b in right] + [(x - a, y + b) for a, b in reversed(right)])(
                 s.curve([(0, -5.2), (2.4, -5.2), (3, -2.4), (3.8, 0.2)], [(3.8, 0.2), (4.4, 2.2), (5, 3), (6, 4)], [(6, 4), (6.8, 4.9), (5.8, 5.6), (4.8, 4.8)], [(4.8, 4.8), (2.8, 3.2), (2.6, 0.6), (0, 0.6)]) + [(0, 0.6)])), None),
}
def spark(angle): return lambda x, y: s.union(*[s.stick(x, y, x + 4.4 * cos(angle + pi * i / 4), y + 4.4 * sin(angle + pi * i / 4), 0.75, 0.45) for i in range(8)])
MARKS["spark 0"] = (MARKS["spark 0"][0], spark(0), None)
MARKS["spark 1"] = (MARKS["spark 1"][0], spark(pi / 8), None)
