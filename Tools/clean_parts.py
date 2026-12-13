"""Remove leftover ghosts from a creature's part images (Amin, Dec 13: "you can see another him when he moves").

The art pipeline sometimes leaves a copy of the head's outer edge (fur tufts, ear rims, muzzle outline) in body.png,
hidden under the head at rest. When the head bobs, turns or sleeps, that copy peeks out as a second outline. It also
leaves faint, half-transparent strokes (old outlines of the tail) floating in the body image.

This removes, in place:
  1. body pixels that are a copy of the head/ears pixel drawn over them (same colour), plus that copy's soft edge,
     above the neck (the head pivot minus a margin), so the neck join keeps its overlap;
  2. faint body pixels (alpha < 160) near the tail or head that aren't next to solid art (stray strokes, not edge
     antialiasing). Other parts are left alone: rare hybrids have soft glows that must stay.

Usage: python3 Tools/clean_parts.py <creature dir> [...]   (also cleans <dir>/coats/*). --check only reports.
"""
import json, os, sys
import numpy as np
from PIL import Image, ImageFilter

NECK_MARGIN = 80   # canvas px above the head pivot where body pixels under the head are kept
HALO = 3           # the copied outline's soft outer edge, just outside the head/ears
CUT_KEEP = 36      # keep the body copy this close to a cut edge of the head art
COPY_DIFF = 60     # summed RGB difference under which a body pixel counts as a copy of the head pixel above it

def mask_img(a): return Image.fromarray((a * 255).astype(np.uint8))
def grow(a, px): return np.array(mask_img(a).filter(ImageFilter.MaxFilter(2 * px + 1))) > 0

def load(d, part):
    f = os.path.join(d, part + '.png')
    return np.array(Image.open(f).convert('RGBA')) if os.path.exists(f) else None

def clean_dir(d, pivots, check=False):
    changed = {}
    head, ears = load(d, 'head'), load(d, 'ears')
    body = load(d, 'body')
    if body is not None and head is not None and 'head' in pivots:
        # A ghost is a COPY of the head: same colour at the same spot. Different art under the head (hedgehog
        # spines, a far ear, a mane) is a real underlay and stays.
        top = head.copy()
        if ears is not None:
            e = ears[:, :, 3] > 128
            top[e] = ears[e]
        cover = top[:, :, 3] > 128
        diff = np.abs(body[:, :, :3].astype(int) - top[:, :, :3].astype(int)).sum(axis=2)
        copy = cover & (body[:, :, 3] > 128) & (diff < COPY_DIFF)
        # Grow the copy into its own soft edge (the ring's antialiasing), but only over pixels the head covers
        # or that sit right at the head's edge.
        copy |= grow(copy, 2) & grow(cover, HALO) & (body[:, :, 3] > 0)
        upper = np.arange(body.shape[0])[:, None] < pivots['head'][1] - NECK_MARGIN
        # Where the head art is CUT (its edge runs on into body art, like hedgehog spines or a mane), the body copy
        # hides that cut edge: keep it there. A real ghost sits under a head edge with nothing beyond it.
        rim = grow(cover, 3) & ~cover
        cut = rim & (body[:, :, 3] > 200) & ~copy
        kill = copy & upper & ~grow(cut, CUT_KEEP)
        if kill.any():
            body[kill] = 0
            changed['body'] = body
    # Faint stray strokes in the body near the tail or head (an old outline of them). Only the body: other parts
    # carry soft magic glows (rare hybrids) that must stay.
    tail = load(d, 'tail')
    a = changed.get('body', body)
    if a is not None:
        near = np.zeros(a.shape[:2], bool)
        for other in (tail, head, ears):
            if other is not None: near |= other[:, :, 3] > 128
        al = a[:, :, 3]
        stray = (al > 0) & (al < 160) & ~grow(al >= 200, 3) & grow(near, 14)
        if stray.any():
            a[stray] = 0
            changed['body'] = a
    report = {p: int(((load(d, p)[:, :, 3] > 0) & (a[:, :, 3] == 0)).sum()) for p, a in changed.items()}
    if not check:
        for p, a in changed.items():
            Image.fromarray(a, 'RGBA').save(os.path.join(d, p + '.png'), optimize=True)
    return report

def main():
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    check = '--check' in sys.argv
    for c in args:
        pivots = json.load(open(os.path.join(c, 'creature.json')))['pivots']
        dirs = [c] + sorted(os.path.join(c, 'coats', x) for x in (os.listdir(os.path.join(c, 'coats')) if os.path.isdir(os.path.join(c, 'coats')) else []))
        for d in dirs:
            r = clean_dir(d, pivots, check)
            if r: print(os.path.relpath(d, os.path.dirname(c.rstrip('/'))), r)

if __name__ == '__main__':
    main()
