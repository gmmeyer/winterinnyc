"""Cut the crowd's clothes and sculpt heads in figure.bin bind space (meters).
Run python3 tools/tailor.py in web with numpy. No source art or city data needed.
Each LOD is a set of rings. Profiles specify height, radii and fore/aft offset.
The shader tailors the cut, picks accessories and shades in these rest coordinates.
"""
from math import sin, cos, pi, exp
from pathlib import Path
import struct
import numpy as np

# Material / garment numbers shared with person.wgsl.
(FACE, EAR, HAIR, BOB, HAT, POM, HOOD, FUR, SCARF, COAT, ARM, CUFF,
 JEAN, SHOE, SOLE, MITT, ZIP, PACK, STRAP, TOTE, HANDLE, PHONE, CUP,
 LID, LAPEL, BUTTON, COLLAR, POCKET, LACE, BRIM, BEARD, NECK, TAIL) = range(33)


def unit(p):
    return p / np.maximum(1e-10, np.linalg.norm(p, axis=-1, keepdims=True))


def skin(x, y, z, tag):
    """A chain of overlapping blend zones. Coat tails follow the nearest thigh."""
    if tag in (FACE, EAR, HAIR, BOB, HAT, POM, HOOD, FUR, BRIM, BEARD):
        return 6
    if tag == NECK:
        return (5, 6, (y-1.54)/.07)
    if tag in (SCARF, COLLAR):
        return (4, 5, min(0.7, max(0, (y-1.49)*9)))
    side = int(x < 0)
    if tag in (CUP, LID, PHONE, TOTE, HANDLE, MITT):
        return 10+19*side
    if tag in (ARM, CUFF):
        a = 8+19*side
        if abs(x) < .29:
            return (4, a, (abs(x)-.128)/.15)
        return (a, a+1, (abs(x)-.395)/.15)
    if tag in (JEAN, SHOE, SOLE, LACE):
        b = 45+side*4
        if y < .12:
            return (b+2, b+3, (z-.07)/.10)
        if y < .35:
            return (b+2, b+1, (y-.12)/.08)
        if y < .76:
            return (b+1, b, (y-.44)/.17)
        return (b, 1, (y-.84)/.12)
    if y < .98:
        return (1, 45+side*4, max(0, (.97-y)*5)*min(1, abs(x)*11))
    if y < 1.10:
        return (1, 2, (y-.98)/.12)
    if y < 1.23:
        return (2, 3, (y-1.1)/.13)
    return (3, 4, (y-1.23)/.13)


class Mesh:
    def __init__(self, lod):
        self.lod = lod
        self.vertices, self.faces = [], []

    def rings(self, tag, points, shade=1):
        rows, n, _ = np.shape(points)
        xyz = np.reshape(points, (-1, 3))
        faces = []
        for i in range(rows-1):
            for j in range(n):
                a = i*n+j
                b = i*n+(j+1) % n
                faces.extend(((a, b, a+n), (a+n, b, b+n)))
        faces = np.asarray(faces)
        a, b, c = xyz[faces.T]
        normals = np.cross(b-a, c-a)
        acc = np.zeros_like(xyz)
        for f in faces.T:
            np.add.at(acc, f, unit(normals))
        self.faces.extend(faces+len(self.vertices))
        for p, normal in zip(xyz, unit(acc)):
            bones = skin(*p, tag)
            a, b, t = (bones, 0, 0) if isinstance(bones, int) else bones
            w = round(255*max(0, min(1, t)))
            ao = shade(*p) if callable(shade) else shade
            self.vertices.append(struct.pack('<3h3b5B', *np.rint(p*15000).astype(int),
                *np.rint(normal*127).astype(int), tag, round(255*ao), a, b, w))

    def loft(self, tag, profile, count, x=0, warp=None, shade=1, power=1):
        def signed(v):
            return np.copysign(abs(v)**power, v)
        points = []
        for y, rx, rz, z in profile:
            ring = []
            for i in range(count):
                t = 2*pi*i/count
                p = (x+rx*signed(sin(t)), y, z+rz*signed(cos(t)))
                ring.append(warp(*p, t) if warp else p)
            points.append(ring)
        self.rings(tag, points, shade)

    def oval(self, tag, x, y, z, a, b, c, n, m, warp=None, shade=1):
        self.loft(tag, [(y+b*sin(t), a*cos(t), c*cos(t), z)
                        for t in np.linspace(-1.53, 1.53, m+1)], n, x, warp, shade)

    def cord(self, tag, path, radius, n=6, shade=1):
        # Transport the cross-section around a curve without twisting.
        out = []
        u = None
        for j, p in enumerate(np.array(path)):
            v = unit(np.subtract(path[min(j+1, len(path)-1)], path[max(j-1, 0)]))
            if u is None:
                u = np.eye(3)[np.argmin(abs(v))]
            u = unit(u-v*np.dot(u, v))
            w = np.cross(u, v)
            out.append([p+radius*(sin(a)*u+cos(a)*w) for a in np.arange(n)*2*pi/n])
        self.rings(tag, out, shade)

    def head(self):
        l = self.lod
        n = (44, 18, 8, 5)[l]
        # Jaw, chin, muzzle, orbital rims, temples and cranium. The nose grows
        # out of the same surface to keep the shading continuous in profile.
        profile = [
            (1.569,.019,.016,.073), (1.575,.037,.040,.050),
            (1.584,.051,.063,.029), (1.600,.062,.077,.018),
            (1.609,.064,.082,.015), (1.621,.068,.087,.009),
            (1.633,.071,.092,.004), (1.642,.073,.095,.002),
            (1.649,.075,.095,.001), (1.656,.076,.096,.000),
            (1.668,.078,.098,-.002), (1.683,.079,.099,-.004),
            (1.692,.080,.100,-.005), (1.704,.081,.103,-.004),
            (1.715,.082,.104,-.005), (1.744,.082,.102,-.006),
            (1.768,.077,.096,-.007), (1.797,.059,.076,-.006),
            (1.812,.035,.041,-.006), (1.819,.002,.003,-.005)]
        ids = (range(20), [0,2,4,6,8,9,11,13,15,17,19], [0,3,10,15,19], [0,9,18])[l]

        def sculpt(x, y, z, t):
            def hill(a, b, rx, ry):
                return exp(-((abs(x)-a)/rx)**2-((y-b)/ry)**2)
            if z > .02:
                z += (.015*hill(0,1.660,.012,.028)+.010*hill(0,1.650,.014,.010)
                      +.008*hill(.012,1.645,.006,.006)-.006*hill(.032,1.685,.020,.013)
                      +.006*hill(.041,1.659,.021,.018)+.004*hill(.03,1.705,.026,.008)
                      +.005*hill(0,1.610,.022,.009)+.005*hill(0,1.582,.021,.011))
            return x, y, z
        self.loft(FACE, [profile[i] for i in ids], n, warp=sculpt)
        if l < 2:
            for s in [-1, 1]:
                self.oval(EAR,.079*s,1.659,.001,.015,.031,.018,12-l*6,7-l*4,
                          lambda x,y,z,t:(x-s*.006*exp(-((y-1.66)/.019)**2-(z/.011)**2),y,z))
            self.oval(BEARD,0,1.592,.059,.058,.042,.042,16-l*8,6-l*3,
                      lambda x,y,z,t: (x,y+.021*(x/.058)**2,z-.55*abs(x)))
        if l<3:
            self.loft(NECK,[(1.46,.065,.064,0),(1.613,.059,.060,.001)],(14,9,6)[l])
        def hairline(x,y,z,t):
            front = max(0, min(1, (cos(t)+.1)*1.28))
            f = min(1, max(0, (1.827-y)/.22))
            return x,y+f*(.133*front+.008*sin(t*4)+.006*sin(t*7)),z+.018*front*f
        self.loft(HAIR,[(1.59,.064,.072,-.026),(1.624,.084,.101,-.016),
                  (1.693,.094,.113,-.012),(1.753,.095,.115,-.011),
                  (1.797,.082,.098,-.008),(1.826,.056,.07,-.004),(1.841,.002,.003,0)][::1 if l<2 else 2],
                  (24,14,8,5)[l], warp=hairline)
        if l==3:
            return
        k = (20,9,6)[l]
        self.oval(BOB,0,1.658,-.047,.107,.174,.094,k,(9,5,3)[l],
                  lambda x,y,z,t: (x*(1+.09*sin(t*8+y*6)),y,z-.008*cos(t*7)))
        # Knit cap, doubled ribbed band and optional pom.
        self.loft(HAT,[(1.73,.093,.112,-.005),(1.774,.095,.114,-.008),
            (1.818,.083,.10,-.018),(1.85,.053,.066,-.029),(1.864,.005,.006,-.035)][::2 if l==2 else 1],
            k,warp=lambda x,y,z,t:(x,y+.20*z,z))
        if l < 2:
            self.loft(BRIM,[(1.706,.087,.103,-.005),(1.71,.098,.118,-.005),
                (1.752,.098,.118,-.005),(1.757,.090,.11,-.005)],k,
                warp=lambda x,y,z,t:(x,y+.20*z,z))
            self.oval(POM,0,1.875,-.034,.045,.042,.045,12-l*6,6-l*3)
        self.loft(HOOD,[(-.19,.003,.004,0),(-.157,.099,.142,0),(-.068,.142,.193,0),
              (.023,.146,.20,0),(.074,.131,.179,0)][::2 if l else 1], k,
              warp=lambda x,y,z,t:(x,1.68-z,y-.14*z))
        path = [(.127*sin(t),1.681+.179*cos(t),.072+.024*cos(t)) for t in np.linspace(-2.62,2.62,(36,13,7)[l])]
        self.cord(FUR,path,.035,(9,5,4)[l])

    def body(self):
        l = self.lod
        n = (26,12,7,6)[l]
        body = [( .825,.183,.135,-.004),(.828,.212,.16,-.004),(.85,.219,.164,-.005),
                (.93,.214,.162,-.006),(1.1,.189,.15,.000),(1.27,.215,.165,-.009),
                (1.37,.234,.168,-.021),(1.43,.228,.149,-.032),(1.477,.202,.116,-.039),
                (1.509,.104,.095,-.029),(1.519,.046,.053,-.01)]
        # Extra rows for the down jacket's shaped baffles.
        if l == 0:
            b = np.array(body)
            ys = sorted(list(b[:,0])+list(np.arange(.865,1.43,.019)))
            body = [(y, *(np.interp(y,b[:,0],a) for a in b.T[1:])) for y in ys]
        elif l==2:
            body=body[1::2]+[body[-1]]
        elif l==3:
            body=[body[i] for i in [1,6,9]]

        def crease(x,y,z,t):
            r = 1+.015*sin(t*9+y*13)+.011*sin(t*6-y*27)
            return x*r,y+.005*sin(t*3+y*8),z*r
        self.loft(COAT,body,n,warp=crease,shade=lambda x,y,z:min(1,.69+abs(y-1.54)*3, .76+abs(y-.82)*5))
        self.loft(COLLAR,[(1.425,.129,.12,-.02),(1.55,.113,.106,-.011),(1.588,.061,.067,0)],n,
                  warp=lambda x,y,z,t:(x,y-.24*z,z),shade=.8)
        if l==3:
            return
        self.loft(SCARF,[(1.437,.118,.113,.02),(1.475,.151,.149,.008),
             (1.511,.149,.145,.012),(1.528,.137,.137,.011),(1.551,.15,.14,.012),
             (1.581,.141,.134,.01),(1.593,.084,.089,.011)][::2 if l else 1],n,
             warp=lambda x,y,z,t:(x,y+x*.13-.29*z+.007*sin(3*t+y*21),z))
        if l==2:
            return
        self.loft(TAIL,[(1.048,.047,.008,.179),(1.059,.054,.009,.181),(1.17,.051,.013,.177),
                       (1.322,.055,.016,.172),(1.435,.049,.018,.151),(1.475,.04,.016,.129)],
                  10-l*4, -.044, lambda x,y,z,t:(x+.035*sin(y*9),y+.12*x,z-x*x*.7), power=.58)
        self.cord(ZIP,[(0,y,z+r+.009) for y,_,r,z in body[::2] if .83<y<1.47],.006,5)
        for s in [-1,1]:
            # Folded revers, broad below the notch and tapering to the button.
            self.loft(LAPEL,[(1.21,.003,.006,.161),(1.29,.022,.010,.162),
                       (1.368,.046,.012,.153),(1.412,.047,.011,.135),
                       (1.417,.031,.010,.129),(1.453,.042,.009,.109),(1.491,.014,.009,.081)],
                       8-l*2,warp=lambda x,y,z,t:(x+s*(y-1.21)*.372,y,z-s*x*.39-.67*(y-1.21)**2),shade=.87,power=.56)
            self.cord(POCKET,[(.15*s,.929,.115),(.12*s,1.014,.135),(.096*s,1.075,.14)],.009,5,.52)
            for y in [.936,1.04,1.144,1.248]:
                self.oval(BUTTON,.045*s,y,.154,.011,.011,.006,7-l*3,3-l)
        self.loft(PACK,[(.953,.112,.06,-.2),(.986,.163,.09,-.207),(1.26,.165,.098,-.212),
                  (1.366,.133,.09,-.196),(1.401,.084,.045,-.19)],n,power=.56)
        self.loft(PACK,[(.99,.115,.03,-.3),(1.017,.141,.036,-.305),(1.17,.142,.037,-.306),
                 (1.187,.123,.031,-.296)],n,power=.55,shade=.79)
        for s in [-1,1]:
            self.cord(STRAP,[(x*s,y,z) for x,y,z in [(.107,1.34,-.2),(.135,1.485,-.14),
                (.142,1.51,-.044),(.142,1.478,.054),(.146,1.367,.121),(.17,1.24,.094),
                (.202,1.167,.012),(.176,1.111,-.133),(.11,1.089,-.224)]],.022,8-l*3)

    def limbs(self, s):
        l=self.lod
        n=(14,7,5,4)[l]
        leg=[(.136,.068,.067,-.04),(.174,.071,.073,-.041),(.195,.075,.071,-.038),
             (.211,.067,.066,-.037),(.238,.072,.072,-.036),(.344,.074,.082,-.04),
             (.441,.069,.069,-.024),(.503,.066,.069,-.01),(.53,.072,.072,.001),
             (.553,.07,.07,.003),(.586,.075,.076,.009),(.718,.086,.089,.006),
             (.818,.092,.109,.001),(.903,.083,.098,0),(.932,.068,.087,-.006)]
        ids=(range(15),[0,2,4,5,7,8,10,12,14],[0,5,8,12,14],[0,8,14])[l]
        self.loft(JEAN,[leg[i] for i in ids],n,.092*s,
             lambda x,y,z,t:(x,y+.009*cos(t*2+y*32),z+.004*cos(t*3+y*49)),
             lambda x,y,z:min(1,.68+abs(x)*6,.68+abs(.87-y)*3))
        boot=[(.022,.064,.151,.049),(.055,.065,.149,.048),(.076,.064,.139,.042),
              (.091,.06,.112,.023),(.112,.059,.078,-.008),(.148,.061,.068,-.033),
              (.188,.067,.072,-.035),(.196,.059,.065,-.033)]
        self.loft(SHOE,[boot[i] for i in (range(8),[0,2,4,6],[0,2,6],[0,6])[l]],n,.092*s,power=.73)
        if l<2:
            self.loft(SOLE,[(.0,.06,.143,.048),(.007,.067,.154,.048),(.032,.067,.154,.048),
                      (.036,.06,.144,.048)],n,.092*s,power=.68)
        if l==0:
            for i in range(4):
                self.cord(LACE,[(.092*s+x,.098+.016*i-abs(x)*.26,.105-.022*i-abs(x)*.4)
                                for x in [-.034,0,.034]],.003,5)
        # Run the sleeve rings out along the arm, mirroring the winding too.
        arm=[(.123,.031),(.168,.086),(.207,.101),(.258,.093),(.302,.086),
             (.425,.08),(.46,.081),(.489,.076),(.61,.069),(.684,.069),(.715,.053)]
        if not l:
            a=np.array(arm)
            arm=[(x,np.interp(x,*a.T)) for x in sorted(list(a[:,0])+list(np.arange(.232,.695,.02)))]
        elif l==2:
            arm=arm[::2]
        elif l==3:
            arm=[arm[i] for i in (1,5,10)]
        def sleeve(x,y,z,t):
            return s*(y+.006*sin(3*t+30*y)),1.441-s*x,-.057+z+.003*sin(t*5+y*14)
        self.loft(ARM,[(x,r,r,0) for x,r in arm],n,warp=sleeve)
        if l<2:
            self.loft(CUFF,[(.68,.056,.056,0),(.735,.052,.052,0),(.742,.035,.035,0)],n,warp=sleeve)
        self.oval(MITT,s*.787,1.44,-.061,.089,.034,.054,n,(6,4,3,2)[l],shade=.82)
        if l==0:
            for i in range(4):
                self.oval(MITT,s*(.852-.005*abs(i-1)),1.433,-.097+.024*i,
                          .049,.024,.015,7,4,shade=.78)
        if l<2:
            self.oval(MITT,s*.795,1.414,-.014,.057,.025,.023,9-l*4,5-l*2)

    def carry(self):
        if self.lod>1:
            return
        n=12-self.lod*5
        # Hand props: held with hand bone's bind X pointing forward and Y up.
        self.loft(CUP,[(1.375,.032,.032,-.067),(1.499,.043,.043,-.067)],n,.845)
        self.loft(LID,[(1.493,.046,.046,-.067),(1.512,.044,.044,-.067),(1.513,.002,.002,-.067)],n,.845)
        self.loft(PHONE,[(1.403,.013,.035,-.066),(1.547,.013,.035,-.066),(1.55,.001,.033,-.066)],n,.847,power=.4)
        self.loft(TOTE,[(1.011,.142,.06,-.065),(1.037,.168,.074,-.065),
                       (1.281,.166,.068,-.065),(1.287,.15,.059,-.065)],n,-.82,power=.45)
        for z in [-.118,-.014]:
            self.cord(HANDLE,[(-.82+.094*cos(t),1.257+.193*sin(t),z) for t in np.linspace(0,pi,11)],.011)

    def build(self):
        self.head()
        self.body()
        for s in [-1,1]:
            self.limbs(s)
        self.carry()
        print(f'level {self.lod}: {len(self.vertices)} vertices, {len(self.faces)} triangles')
        assert len(self.vertices)<65536
        return (struct.pack('<II',len(self.vertices),3*len(self.faces))+b''.join(self.vertices)
                +np.array(self.faces,dtype='<u2').tobytes())


if __name__ == '__main__':
    folder = Path(__file__).resolve().parents[1]/'public/people'
    (folder/'wardrobe.bin').write_bytes(b''.join(Mesh(i).build() for i in range(4)))
