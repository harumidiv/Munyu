"""Collectibles and small landmarks. Dimensions match the course collision volumes."""
from mesh import Model, ring, sin, cos, pi, tau, sqrt


def bridge():
    m = Model('Bridge')
    for i in range(-5,6):
        m.box('ffcf88' if i%2 else 'e6a965',(.37*i,-.095,0),(.353,.19,2.2),.047)
        for s in [-1,1]:
            m.disk('b76e3b',(.37*i,-.004,s*.867),.042,.014,n=10)
    for s in [-1,1]:
        for x in [-1.7,0,1.7]:
            m.disk('9f643e',(x,.12,s*1.05),.10,.92,n=14)
            m.oval('ffe7ae',(x,.62,s*1.05),(.127,)*3,14)
            m.disk('f79264',(x,.498,s*1.05),.117,.076,n=14)
        m.box('bf874b',(0,.42,1.05*s),(3.56,.1,.12),.045)
    return m


def gate():
    m = Model('Gate')
    for s in [-1,1]:
        m.disk('d58644',(0,1.17,1.64*s),.49,2.34)
        for j in range(3):
            m.loop('ffeab3',(0,.28+.74*j,1.64*s),.474,.056,n=22)
    for i in range(13):
        a = i*pi/12
        y,z = 2.25+1.64*sin(a),1.64*cos(a)
        m.oval('d98643',(0,y,z),(.54,)*3,20)
        for s in [-1,1]:
            m.oval('ff85a5' if i%2==0 else 'fff3cc',(.47*s,y,z),(.16,.201,.201),14)
    return m


def lollipop():
    m = Model('Lollipop')
    m.disk('ffefd9',(0,.74,0),.072,1.48)
    m.oval('ff608a',(0,1.63,0),(.46,.46,.15),32,power=.88)
    for s in [-1,1]:
        points = []
        for i in range(101):
            a = i*.134
            r = .012+.00382*i
            points.append((r*sin(a),1.63+r*cos(a),.141*s*sqrt(1-(r/.46)**2)))
        m.pipe('fff5d8',points,.043)
    m.oval('ffac38',(0,1.082,0),(.13,.093,.097))
    return m


def portal():
    m = Model('Portal')
    m.loop('ffc94a',(0,1.3,0),1.12,.17,(pi/2,0,0),52)
    for j in range(12):
        a = j*pi/6
        m.oval('ff85a5' if j%2==0 else 'fff3cc',
               (1.12*sin(a),1.3+1.12*cos(a),.15),(.12,)*3,12)
    m.part('Sheet',(0,1.3,0))
    m.paint('Jelly','b7e3ff',.17)
    m.disk('Jelly',(0,0,0),1.05,.1,(pi/2,0,0),48)
    return m


def drop():
    m = Model('Drop')
    m.paint('Amber','ffb409',.21,.23)
    m.lathe('Amber',(0,0,0),[(.001,-.355),(.16,-.318),(.274,-.242),(.332,-.122),
                              (.351,-.02),(.334,.124),(.25,.262),(.126,.414),
                              (.038,.599),(.004,.647)],24)
    m.oval('ffffda',(-.129,.145,.277),(.061,.111,.035),14,(-.4,-.32,-.31))
    for i in range(4):
        a = i*pi/2
        m.oval('ffec78',ring(.57,.24*cos(a),a),(.045,.105,.045),10)
    return m


def berry():
    """A milk swirl piped over a plump berry, with two bunny-ear shoots."""
    m = Model('MunyuBerry')
    m.paint('Berry', 'f5375b', .32)
    m.paint('Milk', 'fff3d5', .29)
    m.paint('Pips', 'ffd16a', .31)
    m.paint('Sprout', '49c766', .48)
    m.paint('Vein', 'b4ec60', .43)
    m.paint('Glaze', 'fffafb', .18)

    def radius(y):
        h = (y+.07)/.525
        return .547*max(0,1-h*h)**.432*(1+.174*h)

    def body(i, a):
        y = -.07+.525*sin((i/26-.5)*(pi-.003))
        r = radius(y)
        return (r*sin(a), y, r*.88*cos(a))
    m.grid('Berry',48,27,body)

    # Both sides are decorated so the milk curl is readable while turning.
    for side in [-1,1]:
        curl = []
        for j in range(65):
            t = j/64
            a = -t*tau*1.31+.33
            r = .008+.32*t
            x = sin(a)*r
            y = -.045+cos(a)*r
            z = .88*sqrt(radius(y)**2-x*x)
            curl.append((x*side,y,z*side))
        m.pipe('Milk',curl,lambda t:.006+.058*sin(pi*t)**.47,10)
        for j in range(3):
            y = -.32+.236*j
            for k in range(5):
                a = side*pi/2+(k-2)*.309+.089*(j%2)
                r = radius(y)
                m.oval('Pips',(r*sin(a),y,.88*r*cos(a)),(.022,.041,.018),10,
                       (.18-y*.82,a,0),taper=-.19)
        m.oval('Glaze',(-.284*side,.239,.32*side),(.077,.039,.043),16,(-.66,side*-.61,.47))
        m.oval('Glaze',(-.369*side,.164,.308*side),(.029,)*3,12)

    for side in [-1,1]:
        # Narrow at the base and bowed outward towards the tips.
        def leaf(i,a):
            t = i/14
            w = .005+.156*sin(pi*t)**.76
            x = side*(.037+.39*t**1.29)
            y = .38+(.366 if side<0 else .298)*t+.085*sin(t*pi)
            return x+w*sin(a)*.78, y-side*w*sin(a)*.68, .058*t+w*cos(a)*.466
        m.grid('Sprout',16,15,leaf)
        m.pipe('Vein', [leaf(i,0) for i in range(1,13)],lambda t:.018*(1-.85*t),7)
    for j in range(4):
        a = j*pi/2+.42
        m.oval('Sprout', ring(.162,.416,a),(.098,.04,.207),16,(.355,a,0))
    return m
