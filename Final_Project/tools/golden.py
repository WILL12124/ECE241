#!/usr/bin/env python3
"""Graph War golden model (docs/manual.md §5, §6.2, Appendix B).

Mirrors the hardware bit-for-bit: Python ints, `>>` floors like Verilog `>>>`.

Usage:
  python3 tools/golden.py eval  -a -100 -b 300 -n 300 [-c 0] [-o sim/expected/eval.hex]
      y_int after each eval_step (n lines, 16-bit two's complement hex).
  python3 tools/golden.py shoot -a -162 -b 91 --y1 300 --y2 300 [--p2] [--nofill] [--obs 240,320,50/390,140,45/480,380,40]
      Result of one shot: ('hit' | 'wall' | 'off', pixels_plotted).
      --nofill models the M1 walker (no FILL state).
      --obs sets the 3 circles as cx,cy,r/cx,cy,r/cx,cy,r (default: OBS_DEFAULT, the first-round map).
"""
import argparse

FRAC, W, H, PR = 26, 640, 480, 8
P1X, P2X = 32, 607
OBS_DEFAULT = [(240, 320, 50), (390, 140, 45), (480, 380, 40)]  # (cx, cy, r), params.vh OBS_DEFAULT
OBS = list(OBS_DEFAULT)
A_SHIFT, B_SHIFT = 9, 19


def wall(x, y):
    """obstacle_map: inside a circle <=> (x-cx)^2 + (y-cy)^2 <= r*(r+1)."""
    return any((x - cx) ** 2 + (y - cy) ** 2 <= r * (r + 1) for cx, cy, r in OBS)


def eval_poly(a, b, c, n):
    """func_eval_poly: y_int after each of n eval_steps."""
    A, B, C = a << A_SHIFT, b << B_SHIFT, c
    Y, D1, D2, D3 = 0, C + A + B, 6 * C + 2 * A, 6 * C
    out = []
    for _ in range(n):
        Y, D1, D2 = Y + D1, D1 + D2, D2 + D3
        out.append(Y >> FRAC)
    return out


def shoot(a, b, c, x0, y0, tx, ty, dirn, fill=True):
    """curve_walker. Returns (result, pixels_plotted).

    fill=True : M2 walker, fills every row between consecutive points (FILL state).
    fill=False: M1 walker, checks and plots only (sx, ny) in each column.
    Columns inside the shooter's own box (|sx - x0| <= PR) are checked but not plotted.
    """
    A, B, C = a << A_SHIFT, b << B_SHIFT, c
    Y, D1, D2, D3 = 0, C + A + B, 6 * C + 2 * A, 6 * C
    sx, cy, n = x0, y0, 0
    while True:
        sx += -1 if dirn else 1                       # WAIT_TICK
        Y, D1, D2 = Y + D1, D1 + D2, D2 + D3
        ny = y0 - (Y >> FRAC)                         # CALC (ny is a wire)
        if not 0 <= sx < W:
            return 'off', n
        if fill:
            step = 1 if ny > cy else -1
            rows = [cy] if ny == cy else range(cy + step, ny + step, step)
        else:
            rows = [ny]
        for fy in rows:                               # FILL (or single check)
            if not 0 <= fy < H:
                return 'off', n
            if wall(sx, fy):
                return 'wall', n
            if abs(sx - tx) <= PR and abs(fy - ty) <= PR:
                return 'hit', n
            if abs(sx - x0) > PR:                     # don't draw over own box
                n += 1
        cy = ny


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest='cmd', required=True)

    e = sub.add_parser('eval', help='expected y_int sequence for tb_func_eval_poly')
    e.add_argument('-a', type=int, required=True)
    e.add_argument('-b', type=int, required=True)
    e.add_argument('-c', type=int, default=0)
    e.add_argument('-n', type=int, default=300, help='number of steps')
    e.add_argument('-o', help='write $readmemh file here instead of printing')

    s = sub.add_parser('shoot', help='simulate one shot')
    s.add_argument('-a', type=int, required=True)
    s.add_argument('-b', type=int, required=True)
    s.add_argument('-c', type=int, default=0)
    s.add_argument('--y1', type=int, default=300, help='P1 centre y')
    s.add_argument('--y2', type=int, default=300, help='P2 centre y')
    s.add_argument('--p2', action='store_true', help='P2 fires (leftward)')
    s.add_argument('--nofill', action='store_true', help='M1 walker: no vertical fill')
    s.add_argument('--obs', help='circles as cx,cy,r/cx,cy,r/cx,cy,r (default: OBS_DEFAULT)')

    args = p.parse_args()
    if args.cmd == 'eval':
        ys = eval_poly(args.a, args.b, args.c, args.n)
        if args.o:
            with open(args.o, 'w') as f:
                f.write(''.join(f'{y & 0xFFFF:04x}\n' for y in ys))
            print(f'wrote {len(ys)} values to {args.o}')
        else:
            for t, y in enumerate(ys, 1):
                print(t, y)
    else:
        if args.obs:
            OBS[:] = [tuple(int(v) for v in c.split(',')) for c in args.obs.split('/')]
        if args.p2:
            print(shoot(args.a, args.b, args.c, P2X, args.y2, P1X, args.y1, 1, not args.nofill))
        else:
            print(shoot(args.a, args.b, args.c, P1X, args.y1, P2X, args.y2, 0, not args.nofill))


if __name__ == '__main__':
    main()
