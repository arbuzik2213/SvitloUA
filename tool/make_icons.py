#!/usr/bin/env python3
"""Малює варіанти іконки «Світло» і розкладає їх для Android, iOS і застосунку.

Запуск з кореня проєкту:  python3 tool/make_icons.py
"""
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
INK, PAPER = (28, 27, 24), (243, 239, 230)

# key: (фон, «світло є», «немає», крапка, обвідка крапки)
VARIANTS = {
    'classic': (INK, (242, 183, 5), (74, 71, 64), PAPER, INK),
    'orange': (INK, (242, 140, 40), (74, 71, 64), PAPER, INK),
    'green': (INK, (61, 190, 110), (74, 71, 64), PAPER, INK),
    'blue': (INK, (61, 155, 233), (74, 71, 64), PAPER, INK),
    'violet': (INK, (155, 107, 242), (74, 71, 64), PAPER, INK),
    'pink': (INK, (240, 98, 146), (74, 71, 64), PAPER, INK),
    'light': (PAPER, (242, 183, 5), (200, 191, 168), INK, PAPER),
    'sun': ((242, 183, 5), INK, (201, 154, 4), PAPER, (242, 183, 5)),
}
OFF = {10, 11, 12, 13, 14, 30, 31, 32, 33}


def draw(key, size=1024):
    bg, on, off, dot, edge = VARIANTS[key]
    s = size * 4  # згладжування: малюємо вчетверо більше
    img = Image.new('RGB', (s, s), bg)
    d = ImageDraw.Draw(img)
    c, r, w = s / 2, s * 0.31, s * 0.105
    box = [c - r - w / 2, c - r - w / 2, c + r + w / 2, c + r + w / 2]
    step = 360 / 48
    for i in range(48):
        a0 = -90 + i * step + 0.6
        a1 = a0 + step - 1.2
        d.arc(box, a0, a1, fill=off if i in OFF else on, width=int(w))
    a = math.radians(-90 + 21.5 * step)
    px, py = c + math.cos(a) * r, c + math.sin(a) * r
    for rad, col in ((w * 0.72, edge), (w * 0.5, dot)):
        d.ellipse([px - rad, py - rad, px + rad, py + rad], fill=col)
    return img.resize((size, size), Image.LANCZOS)


def main():
    out = ROOT / 'assets/icon/variants'
    out.mkdir(parents=True, exist_ok=True)
    res = ROOT / 'android/app/src/main/res'
    xc = ROOT / 'ios/Runner/Assets.xcassets'
    mip = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
    for key in VARIANTS:
        big = draw(key)
        big.resize((180, 180), Image.LANCZOS).save(out / f'{key}.png')
        if key == 'classic':
            continue  # основна іконка вже згенерована flutter_launcher_icons
        for folder, px in mip.items():
            big.resize((px, px), Image.LANCZOS).save(res / f'mipmap-{folder}' / f'ic_launcher_{key}.png')
        aset = xc / f'AppIcon-{key}.appiconset'
        aset.mkdir(exist_ok=True)
        big.save(aset / 'icon-1024.png')
        (aset / 'Contents.json').write_text(json.dumps({
            'images': [{'filename': 'icon-1024.png', 'idiom': 'universal',
                        'platform': 'ios', 'size': '1024x1024'}],
            'info': {'author': 'xcode', 'version': 1},
        }, indent=2))
    print('ok:', ', '.join(VARIANTS))


if __name__ == '__main__':
    main()
