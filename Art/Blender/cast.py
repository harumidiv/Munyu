"""The strawberry rider, clockwork guards and sugar creatures."""
from mesh import Model, add, sub, scale, cross, unit, ring, pi, tau, sin, cos, sqrt

milk, blush, cocoa = 'fff9ed', 'ff97a7', '50233b'
mint, yellow = '1dcab0', 'ffb331'
sides = [(-1, 'L'), (1, 'R')]


def rider():
    m = Model('Munyu')
    m.paint('Honey', 'ffc34d', .26, .38)
    m.paint('Velvet', 'f3395d', .6)
    m.paint('Iris', '401c31', .21)
    m.lathe('354560', (0,0,0), [(.001,0),(.122,0),(.172,.038),(.168,.102),(.12,.14),(.001,.14)])
    m.disk(mint,(0,.133,0),.155,.071)
    m.part('Coil',(0,.147,0))
    m.disk('65728b',(0,.18,0),.053,.36)
    m.pipe('Honey',[ring(.12,.36*i/96,i*tau*3.6/96) for i in range(97)],.028,10)
    m.part('Rider',(0,.507,0))
    m.box(mint,(0,0,0),(.999,.095,.337),.045)
    m.box('077d84',(0,-.042,0),(.866,.049,.277),.02)
    m.oval(milk,(0,.382,-.146),(.357,.354,.31),32,taper=.09)
    m.oval(milk,(0,.303,-.46),(.167,.16,.165),20)
    m.pipe('Honey',[(0,0,0),(0,.421,.382)],.064,20)
    m.disk(mint,(0,.421,.382),.075,.99,(0,0,pi/2))
    m.loop(mint,(0,.577,-.119),.314,.066)
    for i in range(2):
        m.oval(mint,(-.127+i*.21,.489,-.467),(.085,.214,.061),16,(.39,0,-.4+i*.74))
    for s,_ in sides:
        m.oval(yellow,(s*.252,.161,.045),(.183,.144,.215),24,(.09,s*.23,0))
        m.oval('ffdf82',(s*.252,.086,.056),(.173,.059,.21),18,(0,s*.23,0))
        m.oval(milk,(s*.32,.413,.163),(.119,.14,.265),20,(-.08,.04*s,0))
        m.oval(milk,(s*.337,.421,.364),(.119,.138,.117),20)
        m.disk('Velvet',(s*.49,.421,.382),.093,.066,(0,0,pi/2),20)
    m.part('Head',(0,.93,-.105),'Rider')
    m.oval('Velvet',(0,0,0),(.648,.58,.58),48,taper=.05,power=.91)
    m.oval(milk,(0,-.036,.354),(.576,.458,.362),48,taper=.052,power=.91)
    # Delicate rolled seam around the open side of the strawberry.
    m.pipe('ff6380',[(.567*sin(a),-.027+.451*cos(a),.339-.049*sin(a)**2)
                     for a in (i*tau/72 for i in range(73))],.021)
    for j in range(4):
        v = -.79+j*.48
        for i in range(13):
            a = (i+j*.5)*tau/13
            if cos(a) > .43:
                continue
            r = cos(v)**.91*(1-.05*sin(v))
            p = (.648*r*sin(a),.58*sin(v),.58*r*cos(a))
            m.oval('ffca76',p,(.028,.054,.023),10,(-v,a,0),taper=.19)
    # The calyx curls down over the hood. The flower is offset to one side.
    for j in range(7):
        a = j*tau/7+.32
        m.oval('6ac745' if j%2 else '40ab58',ring(.196,.536,a),
               (.103,.048,.232),18,(.39,a,0))
    m.oval('56b94e',(0,.612,0),(.069,.126,.069),16,(0,0,.27))
    for i in range(6):
        a = i*tau/6
        m.oval(milk,(.441+.089*sin(a),.277+.089*cos(a),.388-.052*sin(a)-.038*cos(a)),
               (.064,.066,.062),14)
    m.oval(yellow,(.472,.306,.442),(.075,.076,.069),16)
    for s,_ in sides:
        m.oval(blush,(s*.33,-.102,.647),(.079,.044,.015),20,(.15,s*.42,0))
        m.pipe(cocoa,[(s*.081*t,-.079-.032*sin(t*pi),.716-.006*t)
                      for t in (i/12 for i in range(13))],.012)
    m.oval(cocoa,(0,-.069,.722),(.036,.023,.018),16,taper=-.3)
    for s,side in sides:
        m.part('Ear'+side,(s*.315,.407,-.04),'Head')
        m.oval(milk,(0,.221,0),(.139,.322,.118),28,taper=.064)
        m.oval(blush,(0,.246,.075),(.09,.245,.055),24)
        m.part('Eye'+side,(s*.222,.015,.682),'Head')
        m.oval('Iris',(0,0,0),(.066,.092,.044),24,(0,s*.24,0))
        m.oval('ffffff',(-.015,.034,.041),(.021,.024,.011),12)
        m.oval('ffb8bb',(.012,-.041,.037),(.012,.011,.007),10)
    return m


def guard(king):
    m = Model('King' if king else 'Guard')
    m.paint('Armor','695788' if king else '8194ac',.36,.56)
    m.paint('Trim','ffc24e' if king else 'c4d6e1',.29,.54)
    m.paint('Brass','ffcb48',.29,.36)
    m.paint('Glass','211f3b',.19,.31)
    sole = '373553'
    m.box('Armor',(0,.475,0),(1.06,.68,.91),.096)
    m.box(sole,(0,.173,0),(.95,.122,.847))
    m.box('Trim',(0,.741,0),(1.095,.091,.953))
    m.box('Glass',(0,.49,.443),(.923,.328,.098),.046)
    for i in range(-1,2):
        m.box('Trim',(.112*i,.259,.459),(.058,.083,.034),.008)
    for s,_ in sides:
        m.box('ff562a',(.195*s,.518,.5),(.232,.067,.029),.014,(0,0,.335*s))
        m.box('ffb33e',(.197*s,.519,.518),(.171,.023,.009),.004,(0,0,.335*s))
        m.box('Trim',(.206*s,.654,.481),(.449,.043,.053),.011,(0,0,.107*s))
        m.box(sole,(.321*s,.096,0),(.321,.185,.731),.045)
        for k in range(-2,3):
            m.box('Glass',(.321*s,.056,.141*k),(.352,.071,.081),.022)
        m.box('Trim',(.522*s,.423,0),(.096,.403,.652))
        for k in range(-1,2):
            m.box(sole,(s*.571,.429,.157*k),(.019,.24,.075),.009,(.26,0,0))
        for z in [-1,1]:
            m.disk('Trim',(.408*s,.258,.458*z),.035,.025,(pi/2,0,0),8)
            m.box(sole,(.408*s,.258,.471*z),(.041,.009,.007),.003,(0,0,.72*s))
    if king:
        m.box('da7729',(0,.834,0),(.814,.158,.69))
        for j in range(3):
            m.box('Brass',((j-1)*.314,.926,.361),(.224,.224,.105),.023,(0,0,pi/4))
            m.part('Jewel'+str(j),((j-1)*.314,.926,.425))
            m.box('f82968',(0,0,0),(.117,.117,.042),.012,(0,0,pi/4))
            m.box('ff95aa',(-.022,.025,.023),(.035,.019,.007),.003,(0,0,pi/4))
            m.part('Root')
        for s,side in sides:
            m.part('Fist'+side,(s*.68,.355,0))
            m.box(sole,(0,0,0),(.342,.44,.635),.079)
            m.box('Trim',(0,0,.147),(.366,.477,.128),.039)
            for k in range(-1,2):
                m.box('Armor',(.105*k,0,.316),(.101,.34,.122),.032)
            m.disk('Brass',(s*.17,0,-.09),.107,.061,(0,0,pi/2),12)
    m.part('Lid',(0,.99 if king else .84,0))
    m.box('Brass',(0,0,0),(.84,.1,.75),.027)
    m.disk('b8681a',(0,.051,0),.282,.012)
    m.disk('Brass',(0,.068,0),.249,.031)
    for s,_ in sides:
        m.box('fff6ca',(.072*s,.085,0),(.167,.009,.054),.004,(0,.54*s,0))
    return m


def sweet(name):
    m = Model(name)
    if name == 'Mochi':
        m.oval('ffc5d9',(0,.43,0),(.62,.43,.62),36,taper=.1,power=.74)
        for s,_ in sides:
            m.oval('72ba5f',(.14*s,.84,-.04),(.211,.041,.121),18,(0,0,-.31*s))
            m.oval('aad75b',(.16*s,.882,-.04),(.147,.009,.011),12,(0,0,-.31*s))
        for j in range(5):
            a = j*tau/5
            m.oval('fff1ee',(.19+.071*sin(a),.782+.071*cos(a),.319-.069*cos(a)),
                   (.047,.044,.046),10)
        m.oval('ffd95b',(.20,.795,.345),(.05,.05,.049),12)
        depth = .609
    elif name == 'Konpeito':
        m.paint('Candy','9a7bf0',.24)
        m.part('Core',(0,.5,0))
        m.oval('Candy',(0,0,0),(.48,)*3,32)
        m.part('Spikes',(0,.5,0))
        for j in range(26):
            h = 1-2*(j+.5)/26
            axis = ring(sqrt(1-h*h),h,j*2.39996)
            if axis[2]>.72 or h<-.72:
                continue
            east = unit(cross((0,1,0),axis))
            front = cross(east,axis)
            def thorn(i,a):
                r,length = [(.145,.392),(.14,.458),(.035,.68),(.001,.697)][i]
                return add(scale(axis,length),add(scale(east,r*sin(a)),scale(front,r*cos(a))))
            m.grid('Candy',10,4,thorn)
        depth = .48
    else:
        m.oval('ffddee',(0,.5,0),(.47,.44,.44),24)
        for i in range(22):
            h = .9-1.53*i/22
            x,y,z = ring(sqrt(1-h*h),h,i*2.39996)
            if z>.55 and abs(y)<.6:
                continue
            m.oval(['bfe6ff','ffc5e2','fff4fb'][i%3],(.4*x,.52+.36*y,.34*z),
                   (.18+.027*cos(i*12),)*3,14)
        m.pipe('ffd3ea',[(.091*sin(t*5),.2-.157*t,-.2-.34*t)
                         for t in (i/16 for i in range(17))],lambda t:.211-.209*t,14)
        depth = .44
    m.part('Face',(0,.456 if name=='Mochi' else .5,depth))
    for s,_ in sides:
        m.oval(cocoa,(.15*s,0,-.017),(.039,.067,.035),16,(0,0,-.38*s if name=='Konpeito' else 0))
        m.oval('ffffff',(.15*s-.009,.021,.014),(.011,.014,.007),10)
        m.oval('ff81a5',(.228*s,-.059,-.052),(.06,.032,.022),14,(0,.46*s,0))
    m.oval(cocoa,(0,-.069,.002),(.044,.052 if name=='Ghost' else .02,.018))
    return m
