"""Soft platforms. Material names select the corresponding Finish in SceneKit."""
from mesh import Model, add, scale, ring, sin, cos, pi, tau, sqrt


def macaron():
    m = Model('Macaron')
    m.paint('biscuit','ff99ad',.79)
    m.paint('syrup','c63055',.18)
    m.paint('cream','fff4d6')
    shell = [(.001,.115),(1.26,.115),(1.42,.13),(1.494,.183),(1.452,.238),
             (1.523,.267),(1.54,.32),(1.51,.395),(1.43,.46),(1.29,.505),
             (1.13,.53),(.94,.545),(.74,.552),(.55,.557),(.36,.559),(.18,.56),(.001,.56)]
    for s in [-1,1]:
        m.lathe('biscuit',(0,0,0),[(r,y*s) for r,y in shell[::s]],64)
        for j in range(74):
            a = tau*j/74+s*.31
            m.oval('biscuit',ring(1.476+.017*cos(a*15),s*(.19+.023*sin(23*a)),a),
                   (.066,.034+.019*abs(sin(7*a)),.042),8,(0,a,.19*cos(j)))
        m.pipe('cream',[ring(1.321+.013*cos(21*a),s*.086+.011*cos(a*13),a)
                        for a in (j*tau/100 for j in range(101))],.094,10)
    m.loop('syrup',(0,0,0),1.334,.068,n=72)
    return m


def pudding():
    m = Model('Pudding')
    m.paint('custard','ffd577',.35)
    m.paint('caramel','a33a0b',.15,opacity=.81)
    shape = [(.001,-.56),(1.16,-.56),(1.266,-.54),(1.317,-.488),(1.31,-.428),
             (1.283,-.29),(1.22,-.07),(1.161,.149),(1.11,.32),(1.075,.45),
             (1.05,.49),(1.01,.518),(.91,.51),(.72,.5),(.55,.49),(.31,.47),(.001,.45)]
    def flute(r,h,a):
        return ring(r*(1+.036*cos(14*a)),h,a)
    m.grid('custard',112,len(shape),lambda i,a:flute(*shape[i],a))
    def caramel(i,a):
        drip = sum(d*max(0,cos(a-t))**p for t,d,p in
                   [(.16,.441,148),(1.1,.28,118),(2.54,.49,199),(3.21,.18,99),
                    (4.29,.312,148),(5.35,.475,136),(5.68,.185,220)])
        end = .371+.027*sin(9*a)-drip
        if i < 6:
            h = end+(.461-end)*max(0,i-1)/4
            r = 1.04+(.56-h)*.274+(-.035 if i==0 else .036 if i==1 else .022)
            return flute(r,h,a)
        return flute(*[(1.07,.506),(1.03,.544),(.941,.551),(.78,.557),(.61,.56),
                       (.44,.561),(.273,.562),(.132,.563),(.001,.563)][i-6],a)
    m.grid('caramel',168,15,caramel)
    return m


def foam():
    m = Model('Foam')
    m.paint('cream','abe6f7')
    m.paint('film','9aeaff',.14,opacity=.68)
    m.paint('glint','ffffff')
    m.oval('cream',(0,-.046,0),(1.19,.471,1.19),36)
    for i in range(55):
        a = 2.39996*i
        r = sqrt(i/54)*1.24
        p = ring(r,.352-.484*(r/1.24)**3,a)
        s = .108+.175*abs(cos(a*4.21))
        m.oval('film',p,(s,)*3,16 if s>.19 else 10)
        m.oval('glint',add(p,scale((-.37,.719,.593),s)),scale((.173,.086,.095),s),8)
        m.oval('glint',add(p,scale((-.599,.576,.562),s)),(.06*s,)*3,8)
    return m


def gummy(slime):
    m = Model('Slime' if slime else 'Jelly')
    paint = 'syrup' if slime else 'gel'
    m.paint(paint,'76e490' if slime else '56ccfa',.19,opacity=1 if slime else .55)
    m.paint('glint','fffadc')
    if not slime:
        m.paint('film','c4f5ff',.17,opacity=.68)
    shape = [(.001,-.56),(1.12,-.56),(1.23,-.54),(1.28,-.49),(1.30,-.4),
             (1.29,-.23),(1.24,.16),(1.2,.33),(1.15,.44),(1.06,.515),
             (.94,.55),(.79,.557),(.63,.56),(.48,.56),(.32,.56),(.16,.56),(.001,.56)]
    def surface(i,a):
        r,h = shape[i]
        ripple = .078*sin(5*a+h*1.7)+.036*cos(3*a-h) if slime else .049*sin(9*a)
        return ring(r*(1+ripple),h,a)
    m.grid(paint,90,len(shape),surface)
    for j in range(30):
        a = 2.39996*j
        s = .019+.071*abs(sin(8*a))**3
        if slime:
            m.oval('glint',add(surface(10,a),(0,.006,0)),(.056,.017,.023),10,(0,a+.29*j,0))
        else:
            p = ring(.79+.223*sin(2*a),-.33+.62*abs(sin(3*a)),a)
            m.oval('film',p,(s,)*3,12)
            m.oval('glint',add(p,scale((-.22,.65,.7),s)),(.324*s,)*3,8)
    return m


def bonbon(cracked):
    m = Model('WaxCracked' if cracked else 'Wax')
    m.paint('syrup','fa437b',.19)
    m.paint('wax','ffe2aa',.33)
    m.lathe('syrup',(0,0,0),[(.001,-.56),(1.08,-.56),(1.24,-.52),(1.32,-.4),(1.345,-.24),
                              (1.34,.18),(1.32,.33),(1.27,.43),(1.15,.499),(.98,.535),
                              (.82,.55),(.64,.555),(.46,.559),(.28,.56),(.14,.56),(.001,.56)],72)
    def shell(i,a):
        end = .953+.079*sin(11*a)+.049*cos(24*a)+.061*sin(33*a)
        edge = .587-.069*(end-.96)
        rim = [(1.27,.01),(1.355,.08+.053*sin(6*a)),(1.375,.21),(1.36,.35),(1.31,.465),
               (1.2,.552),(1.14,.56)]
        if cracked:
            rim += [(end+.012,edge),(end,edge-.02),(end,.441)]
        else:
            rim += [(.93,.578),(.74,.582),(.55,.586),(.36,.587),(.18,.587),(.001,.587)]
        return ring(*rim[i],a)
    m.grid('wax',132,10 if cracked else 13,shell)
    return m
