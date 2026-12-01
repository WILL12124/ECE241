#!/usr/bin/env python3
"""Build the start screen ("PRESS ENTER") data for title_screen.v.

The start screen is split into two layers so it fits in on-chip memory next to
the 640x480x9 frame buffer:

  * shape layer  - cream background, navy ground band, two semicircles, two player
                   squares and the PRESS ENTER button. title_screen.v computes these
                   with comparators, so they cost no memory.
  * ink layer    - the "GRAPH WAR" title, the dashed trajectory, the P1 / P2 labels
                   and the button text. These are hard to compute, so they are
                   rendered here (anti-aliased at 4x, then thresholded) and stored as
                   a 1-bit-per-pixel ROM: 640*480 bits = 38,400 bytes.

title_screen.v picks the ink colour from where the pixel is (navy above the ground,
P1 / P2 colour for the labels, navy on the button).

Outputs:
  quartus/title_ink.mem    $readmemh file, 38,400 lines, one byte per line.
                           byte k covers pixels 8k .. 8k+7 of the raster (y*640 + x);
                           bit i of the byte is pixel x = 8*(k mod 80) + i.
  docs/title_screen.png    preview of what the hardware draws (prompt on), in 9-bit colour.
  docs/title_screen_off.png  same with the prompt off (second blink phase).

Layout constants below must match the localparams in src/title_screen.v.

Usage (from Final_Project/):
  python3 tools/build_title_screen.py
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFont

W, H = 640, 480
SS = 4  # supersampling factor for the ink layer

# ---------------------------------------------------------------- layout (= title_screen.v)
GY = 300                                # top of the navy ground band
S1_X, S1_R = 150, 100                   # P1 semicircle (centre on the ground line)
S2_X, S2_R = 490, 80                    # P2 semicircle
SQ = 11                                 # player square: x = cx-11 .. cx+10, y = GY-20 .. GY-1
SQ_H = 20
BTN_X0, BTN_X1, BTN_Y0, BTN_Y1 = 215, 424, 400, 435
MID_X = 320                             # labels left of this are P1, right are P2

# ink-only layout (not needed by the hardware)
TITLE = "GRAPH WAR"
TITLE_SIZE, TITLE_BASE = 72, 112
PEAK_Y = 160                            # highest point of the trajectory
DASH_ON, DASH_OFF, DASH_W = 14, 10, 5
LABEL_SIZE, LABEL_Y = 18, 334
PROMPT = "PRESS ENTER"
PROMPT_SIZE, PROMPT_Y = 18, 418

# ---------------------------------------------------------------- colours (9-bit, = params.vh)
C_BG = 0b000_001_001     # navy
C_P1 = 0b010_101_101     # teal
C_P2 = 0b111_010_010     # orange-red
C_CREAM = 0b111_111_110  # cream

FONT_DIR = "/System/Library/Fonts/Supplemental"
FONT_TITLE = os.path.join(FONT_DIR, "Arial Black.ttf")
FONT_LABEL = os.path.join(FONT_DIR, "Arial Bold.ttf")


def font(path, size):
    try:
        return ImageFont.truetype(path, size * SS)
    except OSError:
        sys.exit(f"font not found: {path} (edit FONT_DIR in this script)")


def trajectory_y(x):
    """Parabola from the top of the P1 square to the top of the P2 square."""
    y0 = GY - SQ_H
    a = (y0 - PEAK_Y) / ((S2_X - S1_X) / 2) ** 2
    return y0 - a * (x - S1_X) * (S2_X - x)


def draw_ink():
    img = Image.new("L", (W * SS, H * SS), 0)
    d = ImageDraw.Draw(img)

    # title, centred, baseline at TITLE_BASE
    d.text((W / 2 * SS, TITLE_BASE * SS), TITLE, font=font(FONT_TITLE, TITLE_SIZE),
           fill=255, anchor="ms")

    # dashed trajectory: dashes measured along the arc length
    pts = []
    x = float(S1_X)
    while x <= S2_X:
        pts.append((x, trajectory_y(x)))
        x += 0.25
    dist, seg = 0.0, []
    period = DASH_ON + DASH_OFF
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        on = (dist % period) < DASH_ON
        if on:
            seg.append((x0 * SS, y0 * SS))
        elif len(seg) > 1:
            d.line(seg, fill=255, width=DASH_W * SS)
            seg = []
        else:
            seg = []
        dist += math.hypot(x1 - x0, y1 - y0)
    if len(seg) > 1:
        d.line(seg, fill=255, width=DASH_W * SS)

    # P1 / P2 labels under the ground line
    lf = font(FONT_LABEL, LABEL_SIZE)
    d.text((S1_X * SS, LABEL_Y * SS), "P1", font=lf, fill=255, anchor="mm")
    d.text((S2_X * SS, LABEL_Y * SS), "P2", font=lf, fill=255, anchor="mm")

    # button text + arrow, centred on the button as one group
    pf = font(FONT_LABEL, PROMPT_SIZE)
    gap, arrow_w = 14 * SS, 16 * SS
    tw = d.textlength(PROMPT, font=pf)
    left = ((BTN_X0 + BTN_X1 + 1) / 2) * SS - (tw + gap + arrow_w) / 2
    cy = PROMPT_Y * SS
    d.text((left, cy), PROMPT, font=pf, fill=255, anchor="lm")
    ax0 = left + tw + gap
    ax1 = ax0 + arrow_w
    d.line([(ax0, cy), (ax1 - 2 * SS, cy)], fill=255, width=3 * SS)
    d.polygon([(ax1, cy), (ax1 - 7 * SS, cy - 6 * SS), (ax1 - 7 * SS, cy + 6 * SS)], fill=255)

    small = img.resize((W, H), Image.BOX)
    px = small.load()
    return [[px[x, y] >= 128 for x in range(W)] for y in range(H)]


def colour_at(x, y, ink, prompt_on):
    """Exactly the colour logic of title_screen.v."""
    if y >= GY:
        if BTN_X0 <= x <= BTN_X1 and BTN_Y0 <= y <= BTN_Y1:
            return C_CREAM if (prompt_on and not ink) else C_BG
        if ink:
            return C_P1 if x < MID_X else C_P2
        return C_BG
    if ink:
        return C_BG
    if S1_X - SQ <= x <= S1_X + SQ - 1 and y >= GY - SQ_H:
        return C_BG
    if S2_X - SQ <= x <= S2_X + SQ - 1 and y >= GY - SQ_H:
        return C_CREAM
    dy = y - GY
    if (x - S1_X) ** 2 + dy * dy <= S1_R * S1_R:
        return C_P1
    if (x - S2_X) ** 2 + dy * dy <= S2_R * S2_R:
        return C_P2
    return C_CREAM


def to_rgb(c):
    r, g, b = (c >> 6) & 7, (c >> 3) & 7, c & 7
    return (round(r * 255 / 7), round(g * 255 / 7), round(b * 255 / 7))


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    ink = draw_ink()

    mem_path = os.path.join(root, "quartus", "title_ink.mem")
    with open(mem_path, "w") as f:
        for y in range(H):
            for k in range(W // 8):
                byte = 0
                for i in range(8):
                    if ink[y][8 * k + i]:
                        byte |= 1 << i
                f.write(f"{byte:02x}\n")

    for prompt_on, name in ((True, "title_screen.png"), (False, "title_screen_off.png")):
        img = Image.new("RGB", (W, H))
        px = img.load()
        for y in range(H):
            for x in range(W):
                px[x, y] = to_rgb(colour_at(x, y, ink[y][x], prompt_on))
        img.save(os.path.join(root, "docs", name))

    n = sum(map(sum, ink))
    print(f"wrote {mem_path} ({W * H // 8} bytes, {n} ink pixels)")
    print("wrote docs/title_screen.png, docs/title_screen_off.png")


if __name__ == "__main__":
    main()
