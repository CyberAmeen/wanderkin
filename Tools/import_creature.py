"""Copy a split creature from the art folders into the app.

  python3 Tools/import_creature.py <split dir> [display name]

<split dir> holds <name>_<part>.png (8 parts, 1024x1024) and <name>_pivots.json, as made by
art/creatures/ (made by the art pipeline). Writes Wanderkin/Resources/Creatures/<name>/ with creature.json:
leg length is measured from the leg images, and the body pivot is set between the leg tops.
"""
import json, os, shutil, sys
import numpy as np
from PIL import Image

LEGS = ['near_front_leg', 'far_front_leg', 'near_back_leg', 'far_back_leg']
PARTS = ['body', 'head', 'ears', 'tail'] + LEGS

def main():
    src = sys.argv[1].rstrip('/')
    name = os.path.basename(src)
    display = sys.argv[2] if len(sys.argv) > 2 else name.capitalize()
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wanderkin', 'Resources', 'Creatures', name)
    os.makedirs(root, exist_ok=True)
    pv = json.load(open(f'{src}/{name}_pivots.json'))
    lengths = []
    for p in LEGS:
        a = np.array(Image.open(f'{src}/{name}_{p}.png').convert('RGBA'))[:, :, 3] > 128
        lengths.append(int(np.where(a)[0].max()) - pv[p][1])
    pv['body'] = [round(sum(pv[p][0] for p in LEGS) / 4), round(sum(pv[p][1] for p in LEGS) / 4)]
    for p in PARTS:
        im = Image.open(f'{src}/{name}_{p}.png')
        assert im.size == (1024, 1024), f'{p} is {im.size}, expected 1024x1024'
        shutil.copy(f'{src}/{name}_{p}.png', f'{root}/{p}.png')
    for extra in ['eyes_closed']:  # optional parts
        if os.path.exists(f'{src}/{name}_{extra}.png'):
            shutil.copy(f'{src}/{name}_{extra}.png', f'{root}/{extra}.png')
    spec = {'name': name, 'displayName': display, 'rig': 'small_quad', 'canvas': 1024,
            'legLength': max(lengths), 'pivots': {k: pv[k] for k in sorted(pv)}}
    json.dump(spec, open(f'{root}/creature.json', 'w'), indent=1)
    print(name, 'legLength', spec['legLength'], 'body pivot', pv['body'])

if __name__ == '__main__':
    main()
