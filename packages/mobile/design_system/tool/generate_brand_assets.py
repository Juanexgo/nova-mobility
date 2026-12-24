"""Deterministic rasterization of the original NovaBrand vector. Requires Pillow.
Run from any folder. No network or generated imagery.
"""
from pathlib import Path
import json
from PIL import Image, ImageDraw
ROOT = Path(__file__).resolve().parents[4]
APP = ROOT / 'apps/rider_mobile'
BG = '#09090B'

def mark(size, background=None, inset=0):
    factor = 4
    image = Image.new('RGBA', (size*factor, size*factor), background or (0,0,0,0))
    draw = ImageDraw.Draw(image)
    unit = size*factor*(1-2*inset)
    origin = size*factor*inset
    pts = [(origin+unit*x, origin+unit*y) for x,y in [(0.18,0.79),(0.18,0.22),(0.80,0.79),(0.80,0.22)]]
    width = round(unit*0.115)
    draw.line(pts, fill='white', width=width, joint='curve')
    # Square stroke end caps consistent with Flutter mark.
    half = width/2
    for x,y in (pts[0],pts[-1]): draw.rectangle((x-half,y-half,x+half,y+half), fill='white')
    cx,cy=origin+unit*.8,origin+unit*.08
    r=unit*.055
    draw.ellipse((cx-r,cy-r,cx+r,cy+r),fill='white')
    return image.resize((size,size), Image.Resampling.LANCZOS)

icons=APP/'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for entry in json.loads((icons/'Contents.json').read_text())['images']:
    size = round(float(entry['size'].split('x')[0])*float(entry['scale'][:-1]))
    mark(size,BG,.2).convert('RGB').save(icons/entry['filename'])
launch=APP/'ios/Runner/Assets.xcassets/LaunchImage.imageset'
for entry in json.loads((launch/'Contents.json').read_text())['images']:
    mark(96*int(entry['scale'][:-1])).save(launch/entry['filename'])
res=APP/'android/app/src/main/res'
for density,size in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
    mark(size,BG,.2).convert('RGB').save(res/f'mipmap-{density}/ic_launcher.png')
(ROOT/'assets/branding/nova-symbol.svg').write_text('''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><path d="M18 79V22L80 79V22" fill="none" stroke="#fff" stroke-width="11.5" stroke-linejoin="round" stroke-linecap="square"/><circle cx="80" cy="8" r="5.5" fill="#fff"/></svg>\n''')
print('Generated iOS app icons and 1x/2x/3x splash; Android legacy icons; canonical SVG')
for size in (192,512):
    mark(size,BG,.2).convert('RGB').save(APP/f'web/icons/Icon-{size}.png')
    mark(size,BG,.25).convert('RGB').save(APP/f'web/icons/Icon-maskable-{size}.png')
mark(32,BG,.15).convert('RGB').save(APP/'web/favicon.png')
manifest_path=APP/'web/manifest.json'
manifest=json.loads(manifest_path.read_text())
manifest.update(name='NOVA Mobility',short_name='NOVA',background_color=BG,theme_color=BG,description='Tu ciudad. Tu movimiento. NOVA Rider — fase de desarrollo.')
manifest_path.write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
print('Generated web app/favicons and NOVA manifest')
