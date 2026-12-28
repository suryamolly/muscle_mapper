"""Refines the male advanced SVGs by Ryan Graves, in place.

- Cuts away parts of shapes that are hidden below their neighbors.
- Splits the chest into an upper and a mid/lower part.
- Adds regions for the lower back, soleus and feet to the back view.

Running it again changes nothing.
"""
from shapes import *
OVER={'lateral_deltoid':['anterior_deltoid','posterior_deltoid'],'trapezius_middle':['trapezius_upper','trapezius_lower'],
      'infraspinatus':['lateral_deltoid','posterior_deltoid','trapezius_middle','latissimus_dorsi']}
def path(g): return ''.join('M'+'L'.join(f'{x:.2f} {y:.2f}' for x,y in r.simplify(.08).coords[:-1])+'Z' for p in parts(g,15) for r in [p.exterior,*p.interiors])
for v in('front','back'):
    s=open(f'{ADVANCED}male_{v}_muscle_anatomy.svg').read()
    P={k:poly(x) for k,x in load(f'{ADVANCED}male_{v}_muscle_anatomy.svg').items()}
    for k,over in OVER.items():
        for side in 'lr':
            i=f'{k}_{side}'
            if i not in P: continue
            cut=unary_union([P[o+'_'+side] for o in over if o+'_'+side in P])
            if P[i].intersection(cut).area<10: continue
            g=P[i].difference(cut).buffer(-.4).buffer(.4)
            d=path(g)
            def rep(m): return re.sub(r'(\sd=")[^"]+"',lambda n:n[1]+d+'"',m[0]) if f'id="{i}"' in m[0] else m[0]
            s=re.sub(r'<path[^>]*>',rep,s)
    if v=='front':
        for i in('pectoralis_major_l','pectoralis_major_r'):
            if i not in P: continue
            up,low=split_chest(P[i],center(True))
            new=''.join(f'<path id="{n}{i[-2:]}" d="{path(g)}" fill="#BDBDBD"/>' for n,g in(('mid_lower_pectoralis',low),('upper_pectoralis',up)))
            s=re.sub(r'<path[^>]*>',lambda m:new if f'id="{i}"' in m[0] else m[0],s)
    elif 'lowerback' not in P:
        body=silhouette(P); cx=center(False)
        free=body.difference(unary_union([g for k,g in P.items() if k!='underlayer']).buffer(.6))
        back=unary_union([p for p in parts(opened(free,2)) if p.contains(Point(cx,430))])
        calves=unary_union([P['gastrocnemius_l'],P['gastrocnemius_r']])
        soleus=body.intersection(box(0,900,700,1046)).difference(calves.buffer(.6))
        feet=body.intersection(box(0,1046,700,1200))
        # Same color as the layer below, so they are only visible when highlighted.
        new=''.join(f'<path id="{n}" d="{path(g)}" fill="#E0E0E0"/>\n' for n,g in(('lowerback',back),('soleus',soleus),('feet',feet)))
        s=s.replace('<g id="non_muscle"',new+'<g id="non_muscle"',1); assert new in s
    open(f'{ADVANCED}male_{v}_muscle_anatomy.svg','w').write(s)
