"""Mesh brushes for the Munyu model library. Author at game scale, +Y up, +Z forward."""
from math import sin, cos, pi, sqrt, tau, exp


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def scale(a, s):
    return tuple(s*x for x in a)


def cross(a, b):
    x, y, z = a
    i, j, k = b
    return y*k-z*j, z*i-x*k, x*j-y*i


def unit(v):
    return scale(v, 1/max(1e-12, sqrt(sum(x*x for x in v))))


def ring(r, y, a):
    return r*sin(a), y, r*cos(a)


def rotate(p, xyz):
    x, y, z = p
    a, b, c = xyz
    y, z = cos(a)*y-sin(a)*z, sin(a)*y+cos(a)*z
    z, x = cos(b)*z-sin(b)*x, sin(b)*z+cos(b)*x
    return cos(c)*x-sin(c)*y, sin(c)*x+cos(c)*y, z


def color(hexcode):
    return tuple((int(hexcode[i:i+2], 16)/255)**2.2 for i in (0, 2, 4))


class Model:
    def __init__(self, name):
        self.name = name
        self.parts = {}
        self.meshes = {}
        self.paints = {}
        self.part("Root", parent=None)

    def part(self, name, position=(0, 0, 0), parent="Root"):
        self.active = name
        if name not in self.parts:
            self.parts[name] = (parent, position)

    def paint(self, name, hexcode, rough=0.47, metal=0, opacity=1):
        self.paints[name] = color(hexcode), rough, metal, opacity

    def grid(self, mat, sides, rows, sample, closed=False):
        if mat not in self.paints:
            self.paint(mat, mat)
        verts, faces = self.meshes.setdefault((self.active, mat), ([], []))
        base = len(verts)
        for j in range(rows):
            for i in range(sides):
                verts.append(sample(j, i*tau/sides))
        for j in range(rows if closed else rows-1):
            bottom = base+j*sides
            top = base+((j+1)%rows)*sides
            for i in range(sides):
                k = (i+1)%sides
                faces.append((bottom+i,bottom+k,top+k,top+i))
        if not closed:
            faces.append(tuple(base+i for i in reversed(range(sides))))
            faces.append(tuple(base+(rows-1)*sides+i for i in range(sides)))

    def lathe(self, mat, center, profile, n=36, rot=(0,0,0)):
        self.grid(mat, n, len(profile), lambda i,a:
                  add(center, rotate(ring(*profile[i], a), rot)))

    def oval(self, mat, c, radii, n=16, rot=(0,0,0), taper=0, power=1):
        rows = n//2
        def surface(i, a):
            v = (i/rows-0.5)*(pi-0.004)
            h, r = sin(v), cos(v)**power*(1-taper*sin(v))
            p = (radii[0]*r*sin(a), radii[1]*h, radii[2]*r*cos(a))
            return add(c, rotate(p, rot))
        self.grid(mat, n, rows+1, surface)

    def disk(self, mat, c, radius, height, rot=(0,0,0), n=32):
        h, b = height/2, min(radius*0.14, height*0.27)
        self.lathe(mat,c,[(.001,-h),(radius-b,-h),(radius,-h+b),
                          (radius,h-b),(radius-b,h),(.001,h)],n,rot)

    def box(self, mat, c, size, bevel=.03, rot=(0,0,0)):
        x,y,z = (v/2 for v in size)
        b = min(x*.95,y*.95,z*.95,bevel)
        def surface(j,a):
            index = round(a*16/tau)
            q,k = divmod(index,4)
            angle = (q+k/3)*pi/2
            v = min(3,max(0,min(j,9-j)-1))*pi/6
            u = (x-b)*(1 if q<2 else -1)+b*sin(v)*sin(angle)
            w = (z-b)*(1 if q in (0,3) else -1)+b*sin(v)*cos(angle)
            h = (y-b+b*cos(v))*(-1 if j<5 else 1)
            r = .001 if j in (0,9) else 1
            return add(c,rotate((u*r,h,w*r),rot))
        self.grid(mat,16,10,surface)

    def pipe(self, mat, points, radius, n=8):
        # Parallel-transport the tube frame along a stroke.
        east = None
        frames = []
        for i,p in enumerate(points):
            tangent = unit(sub(points[min(i+1,len(points)-1)],points[max(0,i-1)]))
            if east is None:
                east = (1,0,0) if abs(tangent[0])<.9 else (0,0,1)
            north = unit(cross(east,tangent))
            east = unit(cross(tangent,north))
            frames.append((east,north))
        def surface(i,a):
            e,b = frames[i]
            r = radius(i/(len(points)-1)) if callable(radius) else radius
            return add(points[i],add(scale(e,r*sin(a)),scale(b,r*cos(a))))
        closed = all(abs(v)<1e-6 for v in sub(points[0],points[-1]))
        self.grid(mat,n,len(points)-int(closed),surface,closed)

    def loop(self, mat, c, radius, tube, rot=(0,0,0), n=40):
        self.pipe(mat,[add(c,rotate(ring(radius,0,i*tau/n),rot)) for i in range(n+1)],tube)

