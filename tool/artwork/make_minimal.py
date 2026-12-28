"""Draws the minimal SVGs from the advanced ones."""
from shapes import *
INK='#484a68'
G={'neck':'sternocleidomastoid platysma sternohyoid','upper-trapezius':'trapezius_upper','traps-middle':'trapezius_middle infraspinatus',
'lower-trapezius':'trapezius_lower','lats':'latissimus_dorsi','posterior-deltoid':'posterior_deltoid','lateral-deltoid':'lateral_deltoid','anterior-deltoid':'anterior_deltoid',
'upper-pectoralis':'upper_pectoralis','mid-lower-pectoralis':'mid_lower_pectoralis','upper-abdominals':'rectus_abdominis_4 rectus_abdominis_2','lower-abdominals':'rectus_abdominis_3 rectus_abdominis_1',
'obliques':' '.join(f'external_oblique_{i}' for i in range(1,9)),'long-head-bicep':'biceps_brachii_caput_longum','short-head-bicep':'biceps_brachii_caput_breve',
'long-head-triceps':'triceps_brachii_caput_longum','lateral-head-triceps':'triceps_brachii_caput_laterale','medial-head-triceps':'triceps_brachii_caput_mediale',
'wrist-extensors':'extensor_carpi_radialis_longus extensor_digitorum extensor_carpi_ulnaris brachioradialis anconeus',
'wrist-flexors':'flexor_carpi_radialis flexor_carpi_ulnaris palmaris_longus flexor_digitorum_superficialis pronator_teres pronator_quadratus',
'hands':'hand wrist palm','groin':'pectineus','inner-thigh':'sartoris adductor_longus adductor_magnus gracilis',
'outer-quadricep':'vastus_lateralis iliotibial_tract','rectus-femoris':'rectus_femoris','inner-quadricep':'vastus_medialis',
'lateral-hamstrings':'biceps_femoris','medial-hamstrings':'semitendinosus semimembranosus_1 semimembranosus_2',
'gluteus-maximus':'gluteus_maximus','gluteus-medius':'gluteus_medius_1 gluteus_medius_2','gastrocnemius':'gastrocnemius','soleus':'soleus','lowerback':'lowerback',
'tibialis':'tibialis_anterior extensor_digitorum_longus fibularis_longus extensor_hallucis_longus','feet':'foot ankle feet'}
# Earlier entries win where shapes overlap.
FIRST=['hands','feet','anterior-deltoid','posterior-deltoid','lateral-deltoid','long-head-bicep','short-head-bicep','wrist-extensors']
def curve(ring,tol=.7):
    """Smooth closed curve through the ring, keeping sharp corners."""
    p=list(ring.simplify(tol).coords)[:-1]; n=len(p)
    if n<4: return ''
    def tan(i):
        a,b,c=p[i-1],p[i],p[(i+1)%n]
        u=(b[0]-a[0],b[1]-a[1]);v=(c[0]-b[0],c[1]-b[1]);lu,lv=math.hypot(*u),math.hypot(*v)
        if (u[0]*v[0]+u[1]*v[1])/(lu*lv)<math.cos(math.radians(50)): return (0,0)
        t=(u[0]/lu+v[0]/lv,u[1]/lu+v[1]/lv); l=math.hypot(*t); return (t[0]/l,t[1]/l)
    T=[tan(i) for i in range(n)]; d=f'M{p[0][0]:.1f} {p[0][1]:.1f}'
    for i in range(n):
        j=(i+1)%n; k=min(math.dist(p[i],p[j])/3,6)
        d+=f'C{p[i][0]+T[i][0]*k:.1f} {p[i][1]+T[i][1]*k:.1f} {p[j][0]-T[j][0]*k:.1f} {p[j][1]-T[j][1]*k:.1f} {p[j][0]:.1f} {p[j][1]:.1f}'
    return d+'Z'
def dof(g,tol=.7): return ''.join(curve(r,tol) for p in parts(g) for r in [p.exterior,*[i for i in p.interiors if Polygon(i).area>60]])
for sex in('male','female'):
  for v in('front','back'):
    fn=f'{sex}_{v}_{"muscle" if sex=="male" else "muscles"}_anatomy.svg'
    raw=open(ADVANCED+fn).read(); P={k:poly(s) for k,s in load(ADVANCED+fn).items()}
    front=v=='front'; cx=center(front)
    bun=P.pop('hair',None)
    body=silhouette(P)
    M={}
    for name,ids in G.items():
        g=[P[k] for i in ids.split() for k in(i,i+'_l',i+'_r') if k in P]
        if name=='medial-hamstrings' and front or not g: continue
        M[name]=unary_union(g)
    if front:
        M['upper-abdominals']=close(M['upper-abdominals'],8); M['lower-abdominals']=close(M['lower-abdominals'],8).difference(M['upper-abdominals'])
        k=.93 if sex=='female' else 1
        chin=Polygon([(cx+36*k*math.cos(a/16*math.pi),92+53*math.sin(a/16*math.pi)) for a in range(32)])
        M['neck']=M['neck'].union(body.intersection(box(cx-34*k,120,cx+34*k,150))).difference(chin)
    M['obliques']=close(M['obliques'],5)
    for n in('wrist-flexors','wrist-extensors','hands','neck','tibialis','medial-hamstrings','inner-thigh','feet','lats','outer-quadricep'):
        if n in M: M[n]=close(M[n],2.5)
    def cut(y0,y1): return body.intersection(box(-50,y0,700,y1))
    if front: M['feet']=unary_union([M['feet'],cut(1056,1200)])
    # Resolve overlaps, then close the thin gaps between neighbors.
    order=FIRST+[n for n in M if n not in FIRST]; order=[n for n in order if n in M]
    done=Point(-999,-999).buffer(.1); vis={}
    for n in order: vis[n]=M[n].difference(done); done=done.union(vis[n])
    if front:  # Give loose bits of the forearm at the elbow to the biceps.
        bits=[p for p in parts(vis['wrist-flexors'],0) if p.area<700]
        vis['wrist-flexors']=vis['wrist-flexors'].difference(unary_union(bits)); vis['short-head-bicep']=unary_union([vis['short-head-bicep'],*bits])
    out={}
    for n in order:
        others=unary_union([out.get(o,vis[o]) for o in order if o!=n])
        out[n]=opened(vis[n].buffer(2.6,join_style=2).difference(others).intersection(body),1.2)
    out={n:unary_union(parts(g,130)) for n,g in out.items() if parts(g,130)}
    allm=unary_union(list(out.values()))
    L=[]; fold=[]
    def stroke(d,w,extra=''): L.append(f'<path d="{d}" fill="none" stroke="{INK}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"{extra}/>')
    for g in out.values(): stroke(dof(g),1.4)
    if front:
        u,l=out['upper-abdominals'].bounds,out['lower-abdominals'].bounds
        stroke(f'M{cx} {u[1]+7:.1f}V{l[3]-24:.1f}',1.1)
        rows=[(P['rectus_abdominis_4_l'].bounds[3]+P['rectus_abdominis_2_l'].bounds[1])/2,(P['rectus_abdominis_3_l'].bounds[3]+P['rectus_abdominis_1'].bounds[1])/2]
        hw=(u[2]-u[0])/2-9
        fold=[LineString([(cx,u[1]+7),(cx,l[3]-24)])]+[LineString([(cx-hw,y),(cx-hw/2,y+2.5),(cx,y),(cx+hw/2,y+2.5),(cx+hw,y)]) for y in rows]
        for y in rows: stroke(f'M{cx-hw:.1f} {y:.1f}Q{cx-hw/2:.1f} {y+5:.1f} {cx} {y:.1f}Q{cx+hw/2:.1f} {y+5:.1f} {cx+hw:.1f} {y:.1f}',1.1)
        X=lambda dx:f'{cx+dx*k:.1f}'
        if sex=='male': stroke(f'M{X(-47)} 62C{X(-40)} 56 {X(-42)} 42 {X(-34)} 34C{X(-18)} 38 {X(12)} 40 {X(30)} 28C{X(40)} 38 {X(39)} 54 {X(47)} 62',2)
        else: stroke(f'M{X(-49)} 66C{X(-40)} 60 {X(-30)} 38 {X(0)} 24C{X(30)} 38 {X(40)} 60 {X(49)} 66',2)
    stroke(dof(body),3.4)
    if bun is not None:
        stroke(dof(bun.difference(body)),3)
    vb=re.search(r'viewBox="([^"]+)"',raw)[1]; x,y,w,h=map(float,vb.split())
    vb=f'{x-3:g} {y-3:g} {w+6:g} {h+6:g}'
    # Keep fills clear of the lines, so that these stay visible in highlights.
    lines=unary_union([Point(-999,-999),*fold]).buffer(.7)
    fill=lambda g: g.buffer(-.8).difference(lines)
    s=f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}">\n<!-- Simplified from the anatomy by Ryan Graves, CC BY 4.0. -->\n'
    for n in sorted(out): s+=f'<g id="{n}"><path fill="currentColor" d="{dof(fill(out[n]),.3)}"/></g>\n'
    s+='<g id="body">\n'+'\n'.join(L)+'\n</g>\n</svg>\n'
    open(MINIMAL+fn,'w').write(s)
