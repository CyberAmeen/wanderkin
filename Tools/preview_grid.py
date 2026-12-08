"""One GIF per animation with every animal in a grid.
  python3 Tools/preview_grid.py <out dir> [animation]
"""
import json, os, sys, math
from PIL import Image, ImageDraw
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import preview

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wanderkin', 'Resources')
CELL = 240

def main():
    out = sys.argv[1]; only = sys.argv[2:] or None
    rig = json.load(open(f'{ROOT}/Rigs/small_quad.json'))
    names = sorted(os.listdir(f'{ROOT}/Creatures'))
    animals = []
    for n in names:
        d = f'{ROOT}/Creatures/{n}'
        spec = json.load(open(f'{d}/creature.json'))
        imgs = {pt: Image.open(f'{d}/{pt}.png').convert('RGBA') for pt in rig['drawOrder'] if os.path.exists(f'{d}/{pt}.png')}
        animals.append((spec, imgs))
    cols = 3; rows = math.ceil(len(animals) / cols)
    os.makedirs(out, exist_ok=True)
    for name, anim in rig['animations'].items():
        if only and name not in only: continue
        dur = anim.get('duration') or (4.0 if name == 'sleep' else 3.7 if name == 'idle' else 1.4)
        fps = 12; frames = []
        for i in range(int(dur * fps)):
            t = i / fps
            sheet = Image.new('RGB', (cols * CELL, rows * CELL + 30), (250, 246, 238))
            dr = ImageDraw.Draw(sheet)
            dr.text((8, rows * CELL + 8), f'{name}  (t={t:.2f}s)', fill=(90, 70, 50))
            for k, (spec, imgs) in enumerate(animals):
                p = preview.pose(anim, t, {'legLength': spec['legLength']}, rig)
                im = preview.render(dict(spec, pivots=dict(spec['pivots'])), rig, imgs, p).convert('RGB').resize((CELL, CELL), Image.BILINEAR)
                sheet.paste(im, ((k % cols) * CELL, (k // cols) * CELL))
                dr.text(((k % cols) * CELL + 8, (k // cols) * CELL + 6), spec['displayName'], fill=(90, 70, 50))
            frames.append(sheet)
        frames[0].save(f'{out}/all-{name}.gif', save_all=True, append_images=frames[1:], duration=1000 // fps, loop=0)
        print('wrote', name, len(frames), flush=True)

if __name__ == '__main__':
    main()
