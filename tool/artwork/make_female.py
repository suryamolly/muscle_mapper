"""Derives the female advanced SVGs from Ryan Graves' male ones (CC BY 4.0).

Reshapes the proportions of every path with one smooth function, so that
neighboring muscles stay joined and all IDs are kept. Run from the repo root:

    python3 tool/artwork/make_female.py
"""
import math
import re
def lerp(t, y):
    if y <= t[0][0]: return t[0][1]
    for (a, u), (b, v) in zip(t, t[1:]):
        if y <= b:
            k = (y - a) / (b - a); k = k * k * (3 - 2 * k); return u + (v - u) * k
    return t[-1][1]
# Horizontal scale of head, torso and legs by height.
TORSO = [(0,.95),(75,.93),(105,.88),(125,.80),(160,.70),(195,.76),(245,.81),(300,.83),(350,.79),(410,.745),(455,.85),(520,1.05),(580,1.07),(680,1.00),(780,.88),(900,.87),(1040,.82),(1140,.86)]
AXIS  = [(240,140),(300,145),(350,155),(400,175),(450,200),(500,222),(560,245),(640,260)]
THIN  = [(240,.78),(330,.74),(450,.72),(520,.74),(640,.82)]
SHIFT = [(240,28),(330,30),(520,34),(640,34)]
SPLIT = [(200,110),(300,108),(370,110),(400,118),(450,140),(520,160),(640,165)]
HALF  = [(200,60),(300,45),(370,16),(450,16),(520,30),(640,35)]
def warp(x, y, cx, front):
    s = -1 if x < cx else 1; dx = abs(x - cx)
    t = dx * lerp(TORSO, y)
    if 200 < y < 700:
        ax = lerp(AXIS, y); a = ax - lerp(SHIFT, y) + (dx - ax) * lerp(THIN, y)
        b, h = lerp(SPLIT, y), lerp(HALF, y)
        k = min(1, max(0, (dx - b + h) / (2 * h))); k = k * k * (3 - 2 * k)
        k *= lerp([(200, 0), (260, 1)], y)
        t = t * (1 - k) + a * k
    if front:  # fuller, rounder lower chest
        g = math.exp(-((dx - 62) / 40) ** 2 - ((y - 300) / 34) ** 2); y += 13 * g
    return cx + s * t, y
def convert(d, cx, front):
    out = []; x = y = 0; start = (0, 0)
    f = lambda px, py: '%.2f %.2f' % warp(px, py, cx, front)
    for c, a in re.findall(r'([MLHVCZ])([^MLHVCZ]*)', d):
        n = [float(v) for v in re.findall(r'-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?', a)]
        if c == 'Z': out.append('Z'); x, y = start; continue
        if c == 'M': x, y = n; start = (x, y); out.append('M' + f(x, y)); continue
        if c == 'C':
            for i in range(0, len(n), 6):
                out.append('C' + ' '.join(f(n[i+j], n[i+j+1]) for j in (0, 2, 4)))
            x, y = n[-2:]; continue
        pts = [(v, y) for v in n] if c == 'H' else [(x, v) for v in n] if c == 'V' else list(zip(n[::2], n[1::2]))
        for px, py in pts:
            k = max(1, math.ceil(math.hypot(px - x, py - y) / 12))
            for i in range(1, k + 1): out.append('L' + f(x + (px - x) * i / k, y + (py - y) * i / k))
            x, y = px, py
    return ''.join(out)

DIR = 'lib/src/assets/advanced/'
NOTE = ('<!-- Adapted from the male anatomy by Ryan Graves, CC BY 4.0. '
        'Changes: female proportions, added hair. -->')

for side in ('front', 'back'):
    front = side == 'front'
    cx = 293.4 if front else 297.8
    s = open(f'{DIR}male_{side}_muscle_anatomy.svg').read()
    def is_chest_circle(sub):
        n = [float(v) for v in re.findall(r'-?\d+\.?\d*', sub)]
        return len(n) > 20 and all(55 < abs(x - cx) < 80 for x in n[::2]) and all(275 < y < 295 for y in n[1::2])
    def path(m):
        d = ''.join('M' + p for p in m[2].split('M')[1:] if not (front and is_chest_circle(p)))
        return m[1] + convert(d, cx, front) + '"'
    s = re.sub(r'(\sd=")([^"]+)"', path, s)
    # Hair bun: behind the head from the front, on top of it from the back.
    def ellipse(x, y, rx, ry):
        k = .5523
        return (f'M{x-rx:.2f} {y:.2f}C{x-rx:.2f} {y-k*ry:.2f} {x-k*rx:.2f} {y-ry:.2f} {x:.2f} {y-ry:.2f}'
                f'C{x+k*rx:.2f} {y-ry:.2f} {x+rx:.2f} {y-k*ry:.2f} {x+rx:.2f} {y:.2f}'
                f'C{x+rx:.2f} {y+k*ry:.2f} {x+k*rx:.2f} {y+ry:.2f} {x:.2f} {y+ry:.2f}'
                f'C{x-k*rx:.2f} {y+ry:.2f} {x-rx:.2f} {y+k*ry:.2f} {x-rx:.2f} {y:.2f}Z')
    bun = (f'<path id="hair" d="{ellipse(cx, -6 if front else 2, 27, 23)}" fill="#E0E0E0" '
           'stroke="black" stroke-width="0.75"/>\n')
    root_end = re.search(r'<svg[^>]*>', s).end()
    s = s[:root_end] + '\n' + bun + s[root_end:] if front else s.replace('</svg>', bun + '</svg>')
    top, w, h = -32, 540, 1168 if front else 1164
    s = re.sub(r'(<svg[^>]*?)\bwidth="[^"]*"', rf'\1width="{w}"', s, count=1)
    s = re.sub(r'(<svg[^>]*?)\bheight="[^"]*"', rf'\1height="{h}"', s, count=1)
    s = re.sub(r'viewBox="[^"]*"', f'viewBox="{cx - w/2:.1f} {top} {w} {h}"', s, count=1)
    root_end = re.search(r'<svg[^>]*>', s).end()
    s = s[:root_end] + '\n' + NOTE + s[root_end:]
    open(f'{DIR}female_{side}_muscles_anatomy.svg', 'w').write(s)
