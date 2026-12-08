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

# Hybrids with neutral colours (Amin's rule) have their own coat folders named <body parent>_<coat>; "own" = base art.
for hybrid in sorted(os.listdir(f'{ART}/creatures')):
    cdir = f'{ART}/creatures/{hybrid}/coats'
    if hybrid in cfg or not os.path.isdir(cdir) or not os.path.isdir(f'{APP}/{hybrid}'):
        continue
    for coat in sorted(os.listdir(cdir)):
        if coat == 'own' or not os.path.isdir(f'{cdir}/{coat}'):
            continue
        dst = f'{APP}/{hybrid}/coats/{coat}'
        os.makedirs(dst, exist_ok=True)
        n = 0
        for f in os.listdir(f'{cdir}/{coat}'):
            if f.startswith(hybrid + '_') and f.endswith('.png'):
                shutil.copy(f'{cdir}/{coat}/{f}', f'{dst}/{f[len(hybrid) + 1:]}'); n += 1
        print(hybrid, coat, n, 'parts')
