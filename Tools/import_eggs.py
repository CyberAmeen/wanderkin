"""Copy egg art from the art folder into the app, shrunk to 512x512.
  python3 Tools/import_eggs.py /mnt/project-files/art/eggs
"""
import os, sys
from PIL import Image
src = sys.argv[1]
dst = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wanderkin', 'Resources', 'Eggs')
os.makedirs(dst, exist_ok=True)
names = sorted(f[:-4] for f in os.listdir(src) if f.endswith('.png') and 'preview' not in f)
_unused = ['starter_1', 'starter_2', 'starter_3', 'gift', 'crack_1', 'crack_2', 'crack_3', 'shell_top', 'shell_bottom']
names += [f'shell_{h}_{e}' for h in ('top', 'bottom') for e in ('starter_1', 'starter_2', 'starter_3', 'gift')]
for n in names:
    Image.open(f'{src}/{n}.png').convert('RGBA').resize((512, 512), Image.LANCZOS).save(f'{dst}/{n}.png', optimize=True)
print('imported', len(names))
