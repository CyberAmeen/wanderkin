"""Copy a split creature from the art folders into the app.

  python3 Tools/import_creature.py <split dir> [display name]

<split dir> holds <name>_<part>.png (8 parts, 1024x1024) and <name>_pivots.json, as made by
art/creatures/ (made by the art pipeline). Writes Wanderkin/Resources/Creatures/<name>/ with creature.json:
leg length is measured from the leg images, and the body pivot is set between the leg tops.
"""
import json, os, shutil, sys
import numpy as np
from PIL import Image

RIGS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wanderkin', 'Resources', 'Rigs')

def detect_rig(src, name):
    """Pick the rig whose required parts all exist in the folder (bird before small_quad)."""
    for rig_id in ['bird', 'small_quad']:
        rig = json.load(open(f'{RIGS_DIR}/{rig_id}.json'))
        needed = [p for p in rig['drawOrder'] if p not in rig.get('optionalParts', [])]
        if all(os.path.exists(f'{src}/{name}_{p}.png') for p in needed):
            return rig
    raise SystemExit(f'{name}: parts match no rig')

def main():
    src = sys.argv[1].rstrip('/')
    name = os.path.basename(src)
    display = sys.argv[2] if len(sys.argv) > 2 else name.capitalize()
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wanderkin', 'Resources', 'Creatures', name)
    os.makedirs(root, exist_ok=True)
    rig = detect_rig(src, name)
    LEGS = rig['legs']
    PARTS = [p for p in rig['drawOrder'] if p not in rig.get('optionalParts', [])]
    OPTIONAL = rig.get('optionalParts', [])
    pv = json.load(open(f'{src}/{name}_pivots.json'))
    lengths = []
    for p in LEGS:
        a = np.array(Image.open(f'{src}/{name}_{p}.png').convert('RGBA'))[:, :, 3] > 128
        if a.any():  # an empty leg image (e.g. hidden far leg) doesn't count
            lengths.append(int(np.where(a)[0].max()) - pv[p][1])
    # Body pivot between the leg tops. A leg posed off the ground (e.g. a raised batting paw pivoted higher at the
    # shoulder) is left out so it doesn't pull the body pivot up.
    top = max(pv[p][1] for p in LEGS)
    standing = [p for p in LEGS if pv[p][1] >= top - 30]
    if len(standing) < len(LEGS) - 1: standing = LEGS  # mid-leap poses: no single raised leg, use all legs
    pv['body'] = [round(sum(pv[p][0] for p in standing) / len(standing)), round(sum(pv[p][1] for p in standing) / len(standing))]
    for p in PARTS:
        im = Image.open(f'{src}/{name}_{p}.png')
        assert im.size == (1024, 1024), f'{p} is {im.size}, expected 1024x1024'
        shutil.copy(f'{src}/{name}_{p}.png', f'{root}/{p}.png')
    for extra in OPTIONAL + ['eyes_mask']:  # optional parts; eyes_mask = open iris/pupil, for morph eye tints
        if os.path.exists(f'{src}/{name}_{extra}.png'):
            shutil.copy(f'{src}/{name}_{extra}.png', f'{root}/{extra}.png')
    spec = {'name': name, 'displayName': display, 'rig': rig['id'], 'canvas': 1024,
            'legLength': max(lengths), 'pivots': {k: pv[k] for k in sorted(pv)}}
    old = f'{root}/creature.json'
    if os.path.exists(old):  # keep hand-set tuning across re-imports
        prev = json.load(open(old))
        if prev.get('tuning'): spec['tuning'] = prev['tuning']
        if len(sys.argv) <= 2 and prev.get('displayName'): spec['displayName'] = prev['displayName']
    json.dump(spec, open(f'{root}/creature.json', 'w'), indent=1)
    # Strip ghost copies of the head and stray outline strokes left in the body art (see clean_parts.py).
    import clean_parts
    clean_parts.clean_dir(root, spec['pivots'])
    print(name, rig['id'], 'legLength', spec['legLength'], 'body pivot', pv['body'])

if __name__ == '__main__':
    main()
