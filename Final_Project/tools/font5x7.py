#!/usr/bin/env python3
"""5x7 pixel font: print Verilog row constants for a line of text.

turn_label.v and win_screen.v draw text from per-row bitmaps written into the
source as constants. This script makes those constants:

  python3 tools/font5x7.py "PIKACHU WINS!" 8

prints one line per font row (7 rows). Each character takes PITCH columns
(5 font columns + PITCH-5 blank), bit i of a row = column i from the left.
turn_label uses PITCH 6, win_screen uses PITCH 8 (so hardware can find the
column with a shift instead of a divide).
"""
import sys

FONT = {
    'A': [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    'C': [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    'E': ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    'G': [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".####"],
    'H': ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    'I': ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
    'K': ["#...#", "#..#.", "#.#..", "##...", "#.#..", "#..#.", "#...#"],
    'N': ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
    'O': [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    'P': ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
    'R': ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    'S': [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
    'T': ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "..#.."],
    'U': ["#...#", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    'W': ["#...#", "#...#", "#...#", "#.#.#", "#.#.#", "##.##", "#...#"],
    '!': ["..#..", "..#..", "..#..", "..#..", "..#..", ".....", "..#.."],
    ' ': ["....."] * 7,
}


def rows(text, pitch):
    """Return 7 integers, one per font row."""
    out = []
    for r in range(7):
        v = 0
        for i, ch in enumerate(text):
            for c in range(5):
                if FONT[ch][r][c] == '#':
                    v |= 1 << (i * pitch + c)
        out.append(v)
    return out


def main():
    text, pitch = sys.argv[1], int(sys.argv[2])
    width = len(text) * pitch
    digits = (width + 3) // 4
    for r, v in enumerate(rows(text, pitch)):
        art = "".join("#" if (v >> x) & 1 else "." for x in range(width))
        print(f"{width}'h{v:0{digits}x}  // {art}")


if __name__ == "__main__":
    main()
