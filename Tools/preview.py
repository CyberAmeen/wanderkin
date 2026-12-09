"""Render Wanderkin rig animations to GIFs without a Mac.

Uses the SAME rig JSON and creature JSON as the iPhone app and mirrors the math in
Wanderkin/Core (RigAnimation.swift + CreatureNode.swift). Usage:
  python3 Tools/preview.py <creature dir> <rig json> <out dir> [state ...]
"""
import json, math, sys, os
import numpy as np
from PIL import Image, ImageDraw

def wave(kind, t, period, phase):
    u = t / period + phase if period else 0
    if kind == 'const': return 1.0
    if kind == 'sin': return math.sin(2 * math.pi * u)
    if kind == 'abssin': return abs(math.sin(2 * math.pi * u))
    if kind == 'hop': return math.sin(math.pi * (u - math.floor(u)))
    if kind == 'blink':
        return 1.0 if (u - math.floor(u)) < 0.05 else 0.0
    if kind == 'twitch':
        f = u - math.floor(u); w = 0.12
        return math.sin(math.pi * f / w) if f < w else 0.0
    if kind == 'flight':
        f = min(max(u, 0.0), 1.0)
        e = f / 0.25 if f < 0.25 else ((1 - f) / 0.25 if f > 0.75 else 1.0)
        return e * e * (3 - 2 * e)
    raise ValueError(kind)

DEFAULT = {'angle': 0.0, 'dx': 0.0, 'dy': 0.0, 'sx': 1.0, 'sy': 1.0, 'alpha': 1.0}

def pose(anim, t, metrics, rig=None):
    p = {}
    for part, a in ((rig or {}).get('restAlpha') or {}).items():
        p[(part, 'alpha')] = a
    touched = {}
    for c in anim['channels']:
        k = metrics.get(c['scale'], 1.0) if c.get('scale') else 1.0
        v = (c.get('base', 0.0) + c.get('amp', 0.0) * metrics.get(f"amp:{c['part']}.{c['prop']}", 1.0) * wave(c['wave'], t, c.get('period', 1), c.get('phase', 0))) * k
        key = (c['part'], c['prop'])
        if key in p and key not in touched: del p[key]  # a clip channel replaces the rest value
        touched[key] = True
        # channels on the same part+prop add up; a 'base' replaces the default
        p[key] = p.get(key, 0.0 if c['prop'] in ('angle','dx','dy') or 'base' in c else DEFAULT[c['prop']]) + v
    return p

def get(p, part, prop): return p.get((part, prop), DEFAULT[prop])

def lerp_pose(a, b, f):
    keys = set(a) | set(b)
    return {k: get(a, *k) + (get(b, *k) - get(a, *k)) * f for k in keys}

def mat(tx=0, ty=0, ang=0, sx=1, sy=1):
    c, s = math.cos(math.radians(ang)), math.sin(math.radians(ang))
    return np.array([[c*sx, -s*sy, tx], [s*sx, c*sy, ty], [0, 0, 1]])

def conv(pt): return np.array([pt[0] - 512.0, 512.0 - pt[1]])

def render(spec, rig, imgs, p, size=1024, bg=(250,246,238,255), show_pivots=False):
    pv = spec['pivots']; world = {}
    root = mat(0, get(p, 'root', 'dy'))
    out = Image.new('RGBA', (size, size), bg)
    F = np.array([[1,0,512],[0,-1,512],[0,0,1.0]]); Finv = np.linalg.inv(F)
    def world_of(part):
        if part in world: return world[part]
        parent = rig['parents'][part]
        pw = world_of(parent) if parent else root
        rel = conv(pv[part]) - (conv(pv[parent]) if parent else np.zeros(2))
        local = mat(rel[0] + get(p, part, 'dx'), rel[1] + get(p, part, 'dy'), get(p, part, 'angle'), get(p, part, 'sx'), get(p, part, 'sy'))
        world[part] = pw @ local
        return world[part]
    parts = [pt for pt in rig['drawOrder'] if pt in imgs]
    for part in parts:
        if part not in pv: pv[part] = pv[rig['parents'][part]]  # shares parent's pivot
    for part in parts:
        off = conv(pv[part])
        M = F @ world_of(part) @ mat(-off[0], -off[1]) @ Finv
        inv = np.linalg.inv(M)
        alpha = get(p, part, 'alpha')
        if alpha <= 0.001: continue
        im = imgs[part].transform((size, size), Image.AFFINE, tuple(inv[:2].flatten()), resample=Image.BICUBIC)
        if alpha < 1:
            im.putalpha(im.getchannel('A').point(lambda v: int(v * alpha)))
        out.alpha_composite(im)
    if show_pivots:
        d = ImageDraw.Draw(out)
        for part in parts:
            x, y = (F @ world_of(part) @ np.array([0,0,1]))[:2]
            d.ellipse([x-6,y-6,x+6,y+6], fill=(230,30,60,255))
    return out

def main():
    cdir, rigpath, outdir = sys.argv[1:4]
    states = sys.argv[4:] or None
    spec = json.load(open(f'{cdir}/creature.json')); rig = json.load(open(rigpath))
    imgs = {pt: Image.open(f'{cdir}/{pt}.png').convert('RGBA') for pt in rig['drawOrder'] if os.path.exists(f'{cdir}/{pt}.png')}
    metrics = dict({'amp:' + k: v for k, v in spec.get('tuning', {}).items()}, legLength=spec['legLength'])
    os.makedirs(outdir, exist_ok=True)
    for name, anim in rig['animations'].items():
        if states and name not in states: continue
        dur = anim.get('duration') or max([c.get('period', 1) for c in anim['channels']] + [1.4])
        if name == 'sleep': dur = 4.0
        fps = 12; frames = []
        for i in range(int(dur * fps)):
            t = i / fps
            p = pose(anim, t, metrics, rig)
            frames.append(render(spec, rig, imgs, p).convert('RGB').resize((360, 360), Image.LANCZOS))
        frames[0].save(f'{outdir}/{spec["name"]}-{name}.gif', save_all=True, append_images=frames[1:], duration=1000//fps, loop=0)
        print('wrote', name, len(frames))

if __name__ == '__main__':
    main()
