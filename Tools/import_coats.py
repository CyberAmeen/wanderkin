"""Copy real-world coats from the art folders into the app.

  python3 Tools/import_coats.py

Reads art/coats/coats.json and art/creatures/<species>/coats/<coat>/<species>_<part>.png, and writes
Wanderkin/Resources/Creatures/<species>/coats/<coat>/<part>.png. The original coat is the base art, so it isn't copied.
"""
import json, os, shutil
ART = '/mnt/project-files/art'
APP = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wanderkin', 'Resources', 'Creatures')
cfg = json.load(open(f'{ART}/coats/coats.json'))
for species, v in cfg.items():
    for coat, c in v['coats'].items():
        if c.get('original'):
            continue
        src = f'{ART}/creatures/{species}/coats/{coat}'
        if not os.path.isdir(src):
            print('missing', src); continue
        dst = f'{APP}/{species}/coats/{coat}'
        os.makedirs(dst, exist_ok=True)
        n = 0
        for f in os.listdir(src):
            if f.startswith(species + '_') and f.endswith('.png'):
                shutil.copy(f'{src}/{f}', f'{dst}/{f[len(species) + 1:]}'); n += 1
        print(species, coat, n, 'parts')
