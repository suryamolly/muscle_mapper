"""Reads SVG paths as shapely polygons. Needs `pip install shapely`."""
import math
import re
from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union
def subpaths(d):
    out=[];cur=[];x=y=0
    for c,a in re.findall(r'([MLHVCZ])([^MLHVCZ]*)',d):
        n=[float(v) for v in re.findall(r'-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?',a)]
        if c=='Z': continue
        if c=='M':
            if len(cur)>2: out.append(cur)
            x,y=n[:2]; cur=[(x,y)]
        elif c=='C':
            for i in range(0,len(n),6):
                p=[(x,y)]+[(n[i+j],n[i+j+1]) for j in(0,2,4)]
                for k in range(1,9):
                    t=k/8;u=1-t
                    cur.append(tuple(u**3*p[0][q]+3*u*u*t*p[1][q]+3*u*t*t*p[2][q]+t**3*p[3][q] for q in(0,1)))
                x,y=n[i+4:i+6]
        else:
            for px,py in ([(v,y) for v in n] if c=='H' else [(x,v) for v in n] if c=='V' else zip(n[::2],n[1::2])): cur.append((px,py)); x,y=px,py
    if len(cur)>2: out.append(cur)
    return out
def load(f):
    s=open(f).read(); r={}
    for t in re.findall(r'<path[^>]*>',s):
        i=re.search(r'\sid="([^"]+)"',t)
        if i: r[i[1]]=subpaths(re.search(r'\sd="([^"]+)"',t)[1])
    return r
def poly(subs): return unary_union([Polygon(p).buffer(0) for p in subs])

ADVANCED='lib/src/assets/advanced/'; MINIMAL='lib/src/assets/minimal/'
def parts(g,m=60): return [p for p in getattr(g,'geoms',[g]) if p.geom_type=='Polygon' and p.area>m]
def opened(g,r): return g.buffer(-r).buffer(r)
def close(g,r): return g.buffer(r).buffer(-r)
def center(front): return 293.4 if front else 297.8
def silhouette(P): return unary_union([Polygon(p.exterior) for p in parts(close(unary_union(list(P.values())),1.5))])
def split_chest(p,cx):
    """Splits one side of the chest into the upper and the mid/lower part."""
    x0,y0,x1,y1=p.bounds; s=1 if (x0+x1)/2>cx else -1; inn,out=(x0,x1) if s>0 else (x1,x0); h=y1-y0; w=x1-x0
    line=[(inn-s*9,y0+.34*h),(inn+s*.18*w,y0+.375*h),(inn+s*.35*w,y0+.395*h),(inn+s*.52*w,y0+.40*h),(inn+s*.7*w,y0+.39*h),(out+s*9,y0+.34*h)]
    top=Polygon([(inn-s*9,y0-9)]+line+[(out+s*9,y0-9)]).buffer(0)
    return p.intersection(top),p.difference(top)
