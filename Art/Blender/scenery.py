"""Confectionery architecture and ice cream trees."""
from mesh import Model, add, ring, rotate, tau, sin, cos, pi

vanilla, pink, berry, gold, cookie = 'fff1d6','ff9db8','ed5276','ffd24f','ab5843'


def tree(matcha):
    m = Model('Matcha' if matcha else 'Tree')
    m.lathe('dc9651',(0,0,0),[(.001,0),(.276,0),(.434,1.91),(.001,1.91)],20)
    for s in [-1,1]:
        for j in range(6):
            m.pipe('ffca79',[ring(.275+.154*t,1.84*t,j*tau/6+s*3.87*t)
                              for t in (i/14 for i in range(15))],.021,5)
    m.disk('ffce7a',(0,1.72,0),.484,.167,n=20)
    if matcha:
        for j in range(3):
            r = 1-j*.197
            m.lathe(['4bab69','70c75a','99d64e'][j],(0,1.535+j*.54,0),
                    [(.01,0),(.74*r,0),(.92*r,.055),(r,.185),(.95*r,.336),(.48*r,.84),
                     (.18*r,1.04),(.008,1.08)],28)
        m.loop('cce66c',(0,2.305,0),.792,.043,n=26)
    else:
        m.paint('Tint','fc9db6',.63)
        m.oval('Tint',(0,2.409,0),(1.04,.931,1.04),26,power=.86)
        for j in range(11):
            m.oval('Tint',ring(.827,1.927,tau*j/11),(.269,.217,.269),12)
        m.oval(vanilla,(0,3.063,0),(.782,.332,.782),22)
        for j in range(8):
            m.oval(vanilla,ring(.681,3.025,tau*j/8),(.175,.265+.098*sin(j*5),.173),12)
        m.oval(berry,(0,3.501,0),(.228,)*3,16)
        m.pipe('73a748',[(0,3.674,0),(.051,3.782,0),(.196,3.891,0)],.031)
    return m


def cornice(m, x, z, r, y):
    m.disk(pink,(x,y,z),r+.118,.277)
    m.loop(berry,(x,y-.107,z),r+.094,.058)
    n = int(r*11+6)
    for j in range(n):
        m.oval(vanilla,add((x,y,z),ring(r+.037,-.121,j*tau/n)),
               (.165,.171+.181*(j%2),.165),12)
        if j%2 == 0:
            m.oval(gold,add((x,y,z),ring(r+.129,.057,j*tau/n)),(.069,)*3,10)


def spire(m,x,z,r,y,h):
    m.lathe(berry,(x,y,z),[(.01,0),(r*.98,0),(r,.046*h),(r*.974,.111*h),
                            (.699*r,.309*h),(.346*r,.601*h),(.07*r,h),(.001,h)],40)
    for j in range(10):
        m.pipe('ff7c92',[add((x,y,z),ring(r*w,h*t,j*tau/10))
                          for w,t in [(.991,.061),(.976,.111),(.699,.309),(.346,.601),(.07,1)]],
               lambda t:.046*(1-.78*t))
    m.oval(gold,(x,y+h,z),(.161,)*3)


def arch(m, center, w, a=0, door=False):
    def p(x,y,z):
        return add(center,rotate((x*w,y*w,z*w),(0,a,0)))
    m.box(cookie if door else '623955',p(0,0,0),(w,w*1.17,w*.25),.04,(0,a,0))
    m.disk(cookie if door else '623955',p(0,.58,0),w*.497,w*.25,(pi/2,a,0),24)
    rim = [p(-.5,-.57,.145)]
    for j in range(17):
        t = j*pi/16
        rim.append(p(-.5*cos(t),.58+.5*sin(t),.145))
    m.pipe(pink,rim+[p(.5,-.57,.145)],.079*w)
    m.box(gold,p(0,.162,.14),(w*.053,w*1.57,w*.039),.012,(0,a,0))
    if door:
        for s in [-1,1]:
            m.oval(gold,p(s*.146,.04,.145),(.072*w,)*3)
    else:
        m.box(gold,p(0,.36,.147),(w,w*.064,w*.041),.012,(0,a,0))


def castle():
    m = Model('Castle')
    for x,z,r,y,h in [(0,0,2.5,0,3.6),(0,0,1.6,3.6,2.1),(-3.1,.5,.95,0,4.6),(3.1,.5,.95,0,4.6)]:
        m.disk('ffe2ec' if x else vanilla,(x,y+h/2,z),r,h,n=48)
        m.disk(pink,(x,y+.169,z),r+.08,.32)
        cornice(m,x,z,r,y+h)
        if x or y:
            spire(m,x,z,r+.19,y+h+.107,1.905 if x else 2.258)
        n = 6 if x else 10
        for j in range(n):
            a = j*tau/n
            door = not (x or y or j)
            arch(m,add((x,y,z),ring(r,.762 if door else h*.56,a)),
                 1.283 if door else .484,a,door)
    return m


def windmill():
    m = Model('Windmill')
    m.lathe(vanilla,(0,0,0),[(.001,0),(1.22,0),(.78,3.65),(.001,3.65)],48)
    m.disk(pink,(0,.143,0),1.251,.28)
    cornice(m,0,0,.969,3.48)
    spire(m,0,0,1.207,3.545,1.49)
    arch(m,(0,.536,1.166),.883,door=True)
    for j in range(1,8):
        a = j*tau/8
        arch(m,ring(1.043,1.381,a),.461,a)
    m.part('Wheel',(0,3.23,1.427))
    for j in range(4):
        a = j*pi/2
        def bar(mat, x, y, z, size):
            m.box(mat,rotate((x,y,z),(0,0,a)),size,.034,(0,0,a))
        bar(cookie,0,1.21,0,(.152,2.46,.192))
        bar(vanilla,.35,1.576,0,(.63,1.632,.114))
        for k in range(5):
            bar('df9566',.352,.791+.39*k,.059,(.674,.074,.067))
        bar(cookie,.68,1.575,0,(.086,1.663,.155))
        bar(pink,.35,2.42,0,(.763,.162,.19))
    m.disk(gold,(0,0,-.09),.314,.751,(pi/2,0,0))
    m.oval(berry,(0,0,.201),(.245,)*3)
    m.part('Lock',(0,3.23,1.94))
    m.loop('adbfd5',(0,.19,0),.285,.072,(pi/2,0,0))
    m.box('414366',(0,-.14,0),(.92,.65,.25),.091)
    m.box('625688',(0,-.14,.13),(.81,.54,.044))
    m.oval(gold,(0,-.075,.17),(.11,.11,.04))
    m.box(gold,(0,-.22,.17),(.115,.2,.04))
    return m
