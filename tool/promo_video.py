"""Промо-ролик «Є Світло» 1080×1920, 30 к/с: справжні екрани застосунку,
3D-повороти телефонів, кільце графіка. Рендер: python3 tool/promo_video.py [кадр]"""
import math, subprocess, sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H, FPS = 1080, 1920, 30
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
F_DISPLAY = f'{ROOT}/assets/fonts/Unbounded.ttf'
F_BODY = f'{ROOT}/assets/fonts/GolosText.ttf'
BG = (18, 17, 15); INK = (239, 235, 226); MUTED = (141, 135, 124)
YEL = (242, 183, 5); OFF = (87, 83, 75); DARKINK = (28, 27, 24)

_fonts = {}
def font(path, size, w):
    k = (path, size, w)
    if k not in _fonts:
        f = ImageFont.truetype(path, size)
        try: f.set_variation_by_axes([w])
        except Exception: pass
        _fonts[k] = f
    return _fonts[k]

def clamp(x, a=0.0, b=1.0): return max(a, min(b, x))
def prog(t, a, b): return clamp((t - a) / (b - a))
def out_cubic(x): return 1 - (1 - x) ** 3
def inout(x): return 4 * x ** 3 if x < .5 else 1 - (-2 * x + 2) ** 3 / 2
def out_back(x, s=1.6): return 1 + (s + 1) * (x - 1) ** 3 + s * (x - 1) ** 2
def lerp(a, b, x): return a + (b - a) * x

# ---------- телефони ----------
def rounded(im, r):
    m = Image.new('L', im.size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, im.size[0] - 1, im.size[1] - 1], r, fill=255)
    out = Image.new('RGBA', im.size, (0, 0, 0, 0)); out.paste(im, (0, 0), m); return out

def make_phone(shot, h=1250):
    s = Image.open(f'{ROOT}/store/raw/{shot}.png').convert('RGB')
    sh = h - 40; sw = round(s.width * sh / s.height)
    s = s.resize((sw, sh), Image.LANCZOS)
    w = sw + 40
    body = Image.new('RGBA', (w, h), (0, 0, 0, 0)); d = ImageDraw.Draw(body)
    d.rounded_rectangle([0, 0, w - 1, h - 1], 78, fill=(30, 29, 26, 255), outline=(70, 67, 61, 255), width=3)
    d.rounded_rectangle([5, 5, w - 6, h - 6], 74, outline=(12, 12, 11, 255), width=4)
    scr = rounded(s, 58); body.alpha_composite(scr, (20, 20))
    d.rounded_rectangle([w // 2 - 70, 38, w // 2 + 70, 74], 18, fill=(8, 8, 8, 255))
    return body

def solve(A, b):
    n = len(b); M = [row[:] + [b[i]] for i, row in enumerate(A)]
    for c in range(n):
        p = max(range(c, n), key=lambda r: abs(M[r][c])); M[c], M[p] = M[p], M[c]
        for r in range(n):
            if r != c:
                f = M[r][c] / M[c][c]
                M[r] = [x - f * y for x, y in zip(M[r], M[c])]
    return [M[i][n] / M[i][i] for i in range(n)]

def coeffs(dst, src):
    A, b = [], []
    for (x, y), (X, Y) in zip(dst, src):
        A.append([x, y, 1, 0, 0, 0, -X * x, -X * y]); b.append(X)
        A.append([0, 0, 0, x, y, 1, -Y * x, -Y * y]); b.append(Y)
    return solve(A, b)

def place_3d(canvas, img, cx, cy, ry=0, rx=0, rz=0, scale=1.0, alpha=1.0, shadow=True):
    """Малює img з поворотом навколо осей Y/X (градуси) і перспективою."""
    if alpha <= 0: return
    w, h = img.size; hw, hh = w / 2 * scale, h / 2 * scale
    a, b, c = math.radians(ry), math.radians(rx), math.radians(rz)
    D = 2600
    pts = []
    for x, y in [(-hw, -hh), (hw, -hh), (hw, hh), (-hw, hh)]:
        x, y = x * math.cos(c) - y * math.sin(c), x * math.sin(c) + y * math.cos(c)
        X, Z = x * math.cos(a), x * math.sin(a)
        Y, Z = y * math.cos(b) - Z * math.sin(b), y * math.sin(b) + Z * math.cos(b)
        k = D / (D + Z); pts.append((cx + X * k, cy + Y * k))
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    x0, y0 = int(min(xs)) - 2, int(min(ys)) - 2; x1, y1 = int(max(xs)) + 2, int(max(ys)) + 2
    bw, bh = x1 - x0, y1 - y0
    if bw <= 0 or bh <= 0: return
    if shadow:
        sh = Image.new('RGBA', (bw + 240, 140), (0, 0, 0, 0))
        ImageDraw.Draw(sh).ellipse([120, 40, bw + 120, 100], fill=(0, 0, 0, int(150 * alpha)))
        sh = sh.filter(ImageFilter.GaussianBlur(28))
        canvas.alpha_composite(sh, (x0 - 120, min(H - 1, y1 - 50)))
    dst = [(p[0] - x0, p[1] - y0) for p in pts]
    src = [(0, 0), (w, 0), (w, h), (0, h)]
    t = img.transform((bw, bh), Image.PERSPECTIVE, coeffs(dst, src), Image.BICUBIC)
    if alpha < 1:
        t.putalpha(t.getchannel('A').point(lambda v: int(v * alpha)))
    canvas.alpha_composite(t, (x0, y0))

# ---------- кільце (як іконка й циферблат застосунку) ----------
PATTERN = [1] * 9 + [0] * 4 + [1] * 12 + [0] * 5 + [1] * 10 + [0] * 3 + [1] * 5
def ring(d, cx, cy, r, width, t_draw, pattern=PATTERN, on=YEL, off=OFF, rot=0.0):
    n = len(pattern); seg = 360 / n
    shown = int(n * clamp(t_draw))
    for i in range(shown):
        a0 = -90 + i * seg + rot + 0.9; a1 = a0 + seg - 1.8
        d.arc([cx - r, cy - r, cx + r, cy + r], a0, a1, fill=on if pattern[i] else off, width=width)

def text_c(d, y, s, f, fill, alpha=1.0, dy=0, x=None):
    if alpha <= 0: return
    tw = d.textlength(s, font=f)
    col = fill + (int(255 * alpha),)
    d.text(((W - tw) / 2 if x is None else x, y + dy), s, font=f, fill=col)

def lines(d, y, txt, f, fill, t, step=0.12, lh=None):
    """Рядки з'являються по черзі: прозорість + зсув угору."""
    lh = lh or int(f.size * 1.22)
    for i, line in enumerate(txt.split('\n')):
        k = out_cubic(clamp(t - i * step) / (1 - step * 0) if t > i * step else 0)
        k = clamp(k)
        text_c(d, y + i * lh, line, f, fill, alpha=k, dy=(1 - k) * 46)

def glow(canvas, cx, cy, r, color, a):
    pad = r // 2 + 40
    g = Image.new('RGBA', (r * 2 + pad * 2, r * 2 + pad * 2), (0, 0, 0, 0))
    ImageDraw.Draw(g).ellipse([pad, pad, pad + r * 2, pad + r * 2], fill=color + (int(a),))
    g = g.filter(ImageFilter.GaussianBlur(r // 3))
    canvas.alpha_composite(g, (int(cx - r - pad), int(cy - r - pad)))

PH = {}
def phones():
    if not PH:
        for k in ['1_menu', '2_place', '3_place_dark', '4_settings', '5_stats']:
            PH[k] = make_phone(k)
    return PH

TOTAL = 25 * FPS

# Час ролика (з озвучкою) → час анімації: сцени розтягнуто під фрази.
WARP = [(0, 0), (4.5, 3.3), (8.2, 7.3), (14.4, 11.4), (18.9, 15.8), (25, 21)]
def warp(T):
    for (a, x), (b, y) in zip(WARP, WARP[1:]):
        if T <= b:
            return x + (y - x) * (T - a) / (b - a)
    return WARP[-1][1]

def frame(fi):
    t = warp(fi / FPS)
    c = Image.new('RGBA', (W, H), BG + (255,))
    d = ImageDraw.Draw(c)
    P = phones()

    # ---- 1. Кільце й назва (0–3.4 с) ----
    if t < 3.6:
        out = prog(t, 2.9, 3.6)
        glow(c, W / 2, 760, 420, YEL, 38 * (1 - out))
        layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        dl = ImageDraw.Draw(layer)
        r = 300 * (1 + 0.6 * inout(out))
        ring(dl, W / 2, 760, r, 54, out_cubic(prog(t, 0.1, 1.5)), rot=12 * t)
        # «зараз» — крапка на кільці
        if t > 1.4:
            a = math.radians(-90 + 360 * 31 / len(PATTERN) + 12 * t)
            px, py = W / 2 + r * math.cos(a), 760 + r * math.sin(a)
            k = out_back(prog(t, 1.4, 1.8))
            dl.ellipse([px - 26 * k, py - 26 * k, px + 26 * k, py + 26 * k], fill=INK)
        if out > 0:
            layer.putalpha(layer.getchannel('A').point(lambda v: int(v * (1 - out))))
        c.alpha_composite(layer)
        d = ImageDraw.Draw(c)
        al = 1 - out
        lines(d, 1180, 'Є Світло', font(F_DISPLAY, 120, 700), INK, prog(t, 1.2, 2.0) * al)
        lines(d, 1350, 'Графіки відключень\nпо всій Україні', font(F_BODY, 50, 500), YEL, prog(t, 1.6, 2.5) * al)

    # ---- 2. Головний екран (3.4–7.6 с) ----
    if 3.5 <= t < 8.0:
        k_in = out_cubic(prog(t, 3.5, 4.7)); k_out = inout(prog(t, 7.2, 8.0))
        ry = lerp(38, -10, k_in) + lerp(0, -40, k_out) + 3 * math.sin(t * 1.3)
        cx = W / 2 + lerp(0, -900, k_out); cy = lerp(1900, 1170, k_in) + 10 * math.sin(t * 1.7)
        place_3d(c, P['1_menu'], cx, cy, ry=ry, rx=lerp(14, 4, k_in), scale=0.92)
        d = ImageDraw.Draw(c)
        lines(d, 150, 'Усі ваші графіки\nна одному екрані', font(F_DISPLAY, 66, 700), INK,
              prog(t, 3.7, 4.6) * (1 - prog(t, 7.0, 7.5)))
        lines(d, 345, 'дім · робота · батьки', font(F_BODY, 40, 500), YEL,
              prog(t, 4.1, 4.9) * (1 - prog(t, 7.0, 7.5)))

    # ---- 3. Циферблат (7.4–11.8 с) ----
    if 7.4 <= t < 12.2:
        k_in = out_cubic(prog(t, 7.4, 8.6)); k_out = inout(prog(t, 11.4, 12.2))
        ry = lerp(42, 8, k_in) + lerp(0, 50, k_out) - 3 * math.sin(t * 1.2)
        cx = lerp(W + 700, W / 2, k_in) + lerp(0, 900, k_out)
        cy = 1170 + 10 * math.sin(t * 1.5)
        sc = 0.92 + 0.05 * prog(t, 8.6, 11.4)
        place_3d(c, P['2_place'], cx, cy, ry=ry, rx=4, scale=sc)
        d = ImageDraw.Draw(c)
        a = prog(t, 7.8, 8.7) * (1 - prog(t, 11.2, 11.7))
        lines(d, 150, 'Коли вимкнуть\nі коли увімкнуть', font(F_DISPLAY, 66, 700), INK, a)
        lines(d, 345, 'черга за адресою · усі області', font(F_BODY, 40, 500), YEL,
              prog(t, 8.2, 9.0) * (1 - prog(t, 11.2, 11.7)))

    # ---- 4. Віяло з трьох телефонів (12–16 с) ----
    if 12.0 <= t < 16.4:
        k_out = inout(prog(t, 15.8, 16.4))
        specs = [('4_settings', -330, -16, 12.0), ('5_stats', 330, 16, 12.25), ('3_place_dark', 0, 0, 12.5)]
        for key, dx, rz, st in specs:
            k = out_cubic(prog(t, st, st + 1.1))
            cx = W / 2 + dx * k; cy = lerp(2300, 1200, k) + 8 * math.sin(t * 1.4 + dx) + 1500 * k_out
            place_3d(c, P[key], cx, cy, ry=lerp(30, dx / 40, k), rz=rz * k, rx=6, scale=0.74 if dx else 0.82)
        d = ImageDraw.Draw(c)
        a = prog(t, 12.4, 13.3) * (1 - prog(t, 15.6, 16.1))
        lines(d, 150, 'Нагадування, віджет,\nтемна тема', font(F_DISPLAY, 62, 700), INK, a)
        lines(d, 345, 'попередить про екстрені відключення', font(F_BODY, 38, 500), YEL,
              prog(t, 12.8, 13.6) * (1 - prog(t, 15.6, 16.1)))

    # ---- 5. Заклик: тестувальники (15.9–21 с) ----
    if t >= 15.9:
        k = inout(prog(t, 15.9, 16.8))
        R = int(2300 * k)
        if R > 0:
            m = Image.new('L', (W, H), 0)
            ImageDraw.Draw(m).ellipse([W / 2 - R, 1200 - R, W / 2 + R, 1200 + R], fill=255)
            c.paste(Image.new('RGBA', (W, H), YEL + (255,)), (0, 0), m)
        d = ImageDraw.Draw(c)
        if t > 16.4:
            ring(d, W / 2, 470, 150, 30, out_cubic(prog(t, 16.4, 17.4)),
                 on=DARKINK, off=(196, 150, 10), rot=10 * t)
        lines(d, 760, 'Стань\nтестувальником', font(F_DISPLAY, 88, 700), DARKINK, prog(t, 16.7, 17.6))
        lines(d, 1000, 'на Android', font(F_DISPLAY, 88, 700), (122, 88, 0), prog(t, 17.0, 17.8))
        lines(d, 1160, 'Отримай застосунок раніше за всіх', font(F_BODY, 42, 500), DARKINK, prog(t, 17.3, 18.1))
        # кнопка Telegram
        kb = prog(t, 17.9, 18.6)
        if kb > 0:
            s = out_back(kb)
            bw, bh = 760 * s, 190 * s; cx, cy = W / 2, 1450
            sh = Image.new('RGBA', (W, H), (0, 0, 0, 0))
            ImageDraw.Draw(sh).rounded_rectangle([cx - bw / 2, cy - bh / 2 + 18, cx + bw / 2, cy + bh / 2 + 18], bh / 2, fill=(0, 0, 0, 70))
            c.alpha_composite(sh.filter(ImageFilter.GaussianBlur(20)))
            d = ImageDraw.Draw(c)
            d.rounded_rectangle([cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2], bh / 2, fill=DARKINK)
            if kb > 0.6:
                a = prog(kb, 0.6, 1.0)
                f1 = font(F_BODY, 36, 500); f2 = font(F_DISPLAY, 66, 700)
                text_c(d, cy - 70, 'пиши в Telegram', f1, (200, 196, 186), alpha=a)
                text_c(d, cy - 22, '@quyura', f2, YEL, alpha=a)
        lines(d, 1640, 'безкоштовно · без реклами', font(F_BODY, 36, 500), (90, 70, 10), prog(t, 18.6, 19.4))
    return c.convert('RGB')

if __name__ == '__main__':
    if len(sys.argv) > 1:
        for s in sys.argv[1:]:
            frame(int(float(s) * FPS)).save(f'{ROOT}/store/video/frame_{s}.png')
        sys.exit()
    out = f'{ROOT}/store/video/YeSvitlo_promo_25s.mp4'
    p = subprocess.Popen(['ffmpeg', '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24',
                          '-s', f'{W}x{H}', '-r', str(FPS), '-i', '-', '-c:v', 'libopenh264', '-b:v', '9M',
                          '-pix_fmt', 'yuv420p', '-movflags', '+faststart', out], stdin=subprocess.PIPE)
    for fi in range(TOTAL):
        p.stdin.write(frame(fi).tobytes())
        if fi % 60 == 0: print(fi, '/', TOTAL, flush=True)
    p.stdin.close(); p.wait(); print('done', out)
