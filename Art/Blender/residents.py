"""Course residents. Feet at Y=0, forward along +Z. Paired limbs use local hinges."""
from math import sin, cos, pi, tau
from mesh import Model, ring

ink, cream, blush = '341c40', 'fff5dd', 'ff808c'
gold, lemon = 'Honey', 'ffdf68'
sides = [(-1, 'L'), (1, 'R')]


def base(name):
    m = Model(name)
    m.paint(gold, 'ffb32c', .24, .38)
    return m


def eyes(m, x, y, z, r=.06, tilt=0):
    for s, _ in sides:
        m.oval(ink,(s*x,y,z),(r,1.32*r,.74*r),14,(0,0,s*tilt))
        m.oval('ffffff',(s*x-.24*r,y+.45*r,z+.66*r),(.3*r,)*3,8)


def crown(m, y, gem):
    # The five tips and the ruby are visible from a high gameplay camera.
    m.part('Root')
    m.lathe(gold,(0,y,0),[(.01,-.035),(.204,-.035),(.225,.068),(.216,.077),(.01,.073)],24)
    m.loop(lemon,(0,y,0),.205,.018,n=24)
    for i in range(5):
        a = i*tau/5
        m.lathe(gold,ring(.165,y+.06,a),[(.105,0),(.03,.118),(.001,.15)],8,(.26,a,0))
        m.oval(lemon,ring(.2,y+.20,a),(.033,)*3,8)
    m.box(gem,(0,y+.064,.226),(.082,.082,.033),.012,(0,0,pi/4))


def bee():
    m = base('HoneyBee')
    butter, stripe = 'ffb525', '5d2945'
    m.oval(stripe,(0,.527,-.247),(.5,.46,.54),24)
    for z,r in [(-.58,.413),(-.29,.508)]:
        m.oval(butter,(0,.53,z),(r,r*.94,.153),20,power=.52)
    m.oval(butter,(0,.565,.205),(.593,.525,.49),28,power=.89)
    m.oval(cream,(0,.493,.508),(.505,.373,.239),24)
    for s,side in sides:
        m.pipe(stripe,[(s*.26,.93,.21),(s*.345,1.165,.17),(s*.49,1.204,.18)],.033)
        m.oval(stripe,(s*.49,1.204,.18),(.077,)*3,12)
        m.oval(blush,(s*.314,.448,.69),(.085,.041,.029),12,(0,s*.4,0))
        m.oval(stripe,(s*.303,.143,.13),(.132,.143,.174))
        m.oval(stripe,(s*.526,.338,.35),(.12,.128,.16))
        m.oval(lemon,(s*.544,.34,.444),(.11,.096,.106))
    eyes(m,.186,.545,.721,.072,.22)
    m.pipe(ink,[(.09*t,.438+.037*t*t,.749-.012*t*t) for t in (-1,-.5,0,.5,1)],.012)
    for s,side in sides:
        m.part('Arm'+side,(s*.358,.59,-.18))
        for i in range(2):
            m.oval(['a0e6ff','efffff'][i],(.312*s,.03+.29*i,-.076),
                   (.37,.161,.084),18,(0,.2*s,(.06+.72*i)*s),taper=-.16)
            m.oval('ffffff',(.412*s,.064+.353*i,-.028),(.12,.04,.035),10,(0,.2*s,.69*i*s))
    crown(m,1.075,'ff518e')
    return m


def sprout():
    m = base('Sprout')
    m.oval('b6df45',(0,.426,0),(.454,.389,.428),22,taper=.09)
    m.oval(cream,(0,.375,.196),(.386,.292,.273),20)
    for s,_ in sides:
        m.oval('e07c40',(s*.212,.092,.087),(.139,.092,.182),12)
        m.oval('349754',(s*.186,.829,0),(.252,.087,.135),14,(0,0,.38*s))
        m.oval('8ce36b',(s*.196,.883,.052),(.192,.033,.056),12,(0,0,.38*s))
        m.oval(blush,(s*.227,.337,.414),(.059,.031,.029),10)
    eyes(m,.122,.41,.451,.047)
    m.oval(ink,(0,.342,.469),(.036,.04,.015),10)
    return m


def crab():
    m = base('SodaCrab')
    m.paint('Soda','22cde7',.17)
    for s,_ in sides:
        for i in range(3):
            m.oval('237ece',(.483*s,.149,.27-.27*i),(.256,.103,.097),14,
                   (0,(-.54+.54*i)*s,-.36*s))
    m.oval('Soda',(0,.47,0),(.687,.438,.526),28,power=.66)
    m.oval('a1fff8',(0,.354,.213),(.575,.264,.347),24)
    for s,_ in sides:
        m.oval(cream,(s*.304,.778,.237),(.151,.188,.136))
        m.oval(blush,(s*.328,.539,.476),(.079,.041,.03),12)
        for i in range(3):
            m.oval('a1fff8',(s*(.31+.093*i),.838-.046*i,-.139),(.068-.011*i,)*3,12)
    eyes(m,.292,.796,.356,.071)
    m.pipe(ink,[(.143*t,.466+.064*t*t,.539-.011*t*t) for t in (-1,-.5,0,.5,1)],.018)
    for s,side in sides:
        m.part('Arm'+side,(s*.556,.477,.206))
        m.oval('237ece',(.102*s,0,.012),(.177,.092,.112))
        m.oval('ff4f76',(.264*s,.131,.115),(.211,.19,.207),18)
        for d in (-1,1):
            m.oval('ff4f76',((.264+.103*d)*s,.315,.13),(.095,.189,.11),14,
                   (0,0,-.34*d*s),taper=.35)
        m.oval('ffafc4',(.27*s,.182,.299),(.082,.034,.027),12)
    crown(m,.90,'298ee8')
    return m


def fish():
    m = base('SodaFish')
    m.paint('Pop','ff699d',.2)
    m.oval('Pop',(0,.417,0),(.397,.383,.497),22,taper=-.1)
    m.oval('ffe9b0',(0,.32,.098),(.355,.269,.448),20)
    for s,_ in sides:
        m.oval('45dbed',(s*.122,.46,-.49),(.119,.083,.229),14,(0,-s*.62,0))
        m.oval('48ddee',(s*.371,.392,-.009),(.12,.069,.255),14,(-.47,-.44*s,0))
        for j in range(3):
            m.oval(cream,(s*(.338-.032*j),.597+.044*j,.036-.062*j),(.038,)*3,8)
    m.oval('45dbed',(0,.758,-.053),(.069,.143,.19),14,(-.47,0,0))
    eyes(m,.16,.481,.463,.055)
    m.loop('ff7967',(0,.379,.535),.061,.026,(pi/2,0,0),16)
    return m


def walrus():
    m = base('Walrus')
    m.oval('497ac2',(0,.553,-.107),(.632,.553,.647),26,power=.8)
    m.oval('aadfff',(0,.445,.129),(.494,.419,.439),22)
    m.oval('699eec',(0,.883,.143),(.601,.528,.517),28)
    for s,_ in sides:
        m.oval('3966ae',(s*.213,.108,-.61),(.195,.1,.332),14,(0,-s*.5,0))
        m.oval('9df8ff',(s*.454,1.19,-.116),(.149,.295,.158),10,(0,0,-s*.49),taper=.6)
        m.oval('ecfeff',(s*.213,1.148,.586),(.159,.044,.048),14,(0,s*.28,s*.32))
        m.oval('ebfcff',(s*.136,.797,.655),(.197,.139,.155),18)
        m.pipe(cream,[(s*.226,.803,.638),(s*.234,.607,.683),(s*.221,.443,.742),
                      (s*.211,.34,.811)],lambda t:.085-.078*t,12)
        for i in range(3):
            m.oval('5f7fa3',(s*(.106+i*.054),.752+.044*(i%2),.799),(.016,)*3,8)
    eyes(m,.223,1.026,.619,.069)
    m.oval(ink,(0,.908,.777),(.127,.08,.075),16,taper=-.32)
    for s,side in sides:
        m.part('Arm'+side,(s*.508,.465,.052))
        m.oval('3966ae',(s*.183,-.077,.096),(.186,.346,.167),18,(0,0,s*.764),taper=-.21)
        m.oval('7ebcff',(s*.248,-.126,.244),(.133,.044,.029),12,(0,0,-s*.74))
    crown(m,1.39,'417bdd')
    return m


def penguin():
    m = base('Penguin')
    m.oval('273365',(0,.502,0),(.431,.49,.403),22,power=.78)
    m.oval(cream,(0,.425,.139),(.354,.368,.316),20)
    for s,_ in sides:
        m.oval('ffa629',(s*.18,.077,.155),(.156,.076,.219),12)
        m.oval('273365',(s*.439,.461,.005),(.114,.28,.135),14,(-.49,0,.69*s))
        m.oval('ff4773',(s*.366,.697,0),(.123,.153,.153),14)
    m.pipe('ff4773',[(.353*sin(i*pi/12),.696+.298*cos(i*pi/12),0) for i in range(-6,7)],.043)
    eyes(m,.128,.553,.424,.052,.25)
    m.oval('ffa629',(0,.454,.478),(.108,.051,.076),12)
    return m


def flame(m, y, z, size):
    # Retract the whole plume into the chocolate to expose the gold weak spot.
    m.part('Flame',(0,y,z))
    for i in (-1,0,1):
        m.oval('ff481b',(i*.18*size,.22*size,0),(.16*size,(.42-.17*abs(i))*size,.157*size),
               14,(0,0,-.29*i+.13),taper=.53)
    m.oval('ffe351',(0,.158*size,.095*size),(.122*size,.246*size,.125*size),14,taper=.37)


def drake():
    m = base('LavaDrake')
    cocoa, glaze = '612637', 'a74732'
    m.pipe(cocoa,[(0,.29,-.22),(.13,.221,-.509),(.295,.253,-.777),(.376,.446,-.892)],
           lambda t:.253-.213*t,14)
    m.oval(cocoa,(0,.469,-.086),(.494,.461,.507),22)
    m.oval('ffa137',(0,.414,.163),(.331,.327,.319),18)
    m.oval(cocoa,(0,.768,.148),(.567,.471,.487),26,power=.76)
    m.oval(glaze,(0,.597,.493),(.452,.247,.289),20,power=.58)
    for s,_ in sides:
        m.oval(glaze,(s*.32,.139,.129),(.229,.137,.26),16)
        m.oval(cocoa,(s*.47,.424,.335),(.137,.207,.162),14,(0,0,s*.42))
        m.oval(cream,(s*.279,.431,.715),(.053,.115,.049),12,taper=-.46)
        m.oval(ink,(s*.145,.722,.734),(.042,.034,.032),12)
        m.pipe('ffba40',[(s*.367,1.029,.123),(s*.48,1.158,.052),(s*.528,1.354,-.05)],
               lambda t:.132-.126*t,12)
        m.oval('ff6833',(s*.248,1.046,.548),(.174,.041,.069),14,(0,.46*s,.39*s))
        m.oval('ffde84',(s*.242,.926,.585),(.105,.108,.06),14)
        m.oval(ink,(s*.232,.927,.643),(.028,.076,.026),12)
        for j in range(3):
            m.oval('ff613a',(s*(.569+.116*j),.62+.151*j,-.163),(.22,.113,.084),14,
                   (0,s*.19,.67*s))
        m.pipe(cocoa,[(s*.381,.571,-.24),(s*.617,.98,-.141),(s*.957,1.102,-.262)],
               lambda t:.077-.061*t)
    crown(m,1.216,'ff3034')
    flame(m,1.15,-.25,1.13)
    return m


def pudding():
    m = base('EmberPudding')
    m.paint('Custard','ffac36',.27)
    m.lathe('Custard',(0,0,0),[(.001,0),(.434,0),(.494,.073),(.352,.641),(.287,.69),(.001,.69)],24)
    m.oval('682635',(0,.639,0),(.387,.118,.385),20,power=.68)
    for i in range(8):
        m.oval('682635',ring(.348,.604,i*tau/8),(.067,.076+.062*(i%2),.042),12,
               (-.237,i*tau/8,0))
    eyes(m,.144,.362,.401,.051,.27)
    m.oval(ink,(0,.297,.445),(.056,.025,.018),10)
    m.disk(gold,(0,.742,0),.207,.061,n=20)
    flame(m,.743,0,.75)
    return m


def owl():
    m = base('MoonOwl')
    night, iris, lavender = '392059','643ec4','bc94ff'
    m.oval(night,(0,.528,0),(.5,.482,.434),24)
    m.oval('fff2ba',(0,.465,.111),(.397,.386,.381),20)
    for s,_ in sides:
        m.oval(gold,(s*.211,.101,.215),(.143,.101,.142),12)
        m.oval(iris,(s*.403,1.052,-.037),(.156,.291,.143),16,(0,0,-.535*s),taper=.42)
    m.oval(iris,(0,.832,.044),(.629,.474,.501),26,power=.71)
    for s,_ in sides:
        m.oval(cream,(s*.223,.822,.409),(.273,.279,.163),20)
        m.oval(night,(s*.217,.828,.525),(.157,.189,.082),16)
        m.oval(lemon,(s*.213,.834,.59),(.081,.121,.041),14)
        m.oval(ink,(s*.21,.833,.617),(.04,.096,.02),12)
        m.oval('ffffff',(s*.19,.899,.63),(.031,)*3,10)
        m.oval(lavender,(s*.287,1.035,.476),(.239,.057,.053),14,(0,.28*s,.36*s))
    m.oval(gold,(0,.713,.57),(.084,.118,.097),12,taper=-.46)
    m.pipe(lemon,[(.125*sin(i*.22),1.194-.119*cos(i*.22),.482-.049*abs(i)/9)
                  for i in range(-9,10)],lambda t:.004+.031*sin(t*pi))
    for j in range(3):
        m.box(iris,((j-1)*.123,.346+.054*abs(j-1),.479-.017*abs(j-1)),(.071,.071,.028),
              .012,(0,0,pi/4))
    for s,side in sides:
        m.part('Arm'+side,(s*.423,.586,0))
        for j,colour in enumerate([lavender,iris,night]):
            m.oval(colour,(s*(.217+.092*j),-.142+.157*j,-.065),
                   (.387,.102,.109),16,(0,.24*s,(-.52+.424*j)*s))
        for j in range(3):
            m.box(lemon,(s*(.19+.179*j),.125+.056*j,.057),(.061,.061,.036),.012,(0,0,pi/4))
    crown(m,1.281,'d354ff')
    return m


def comet():
    m = base('Comet')
    # Stack a bevel around a gently puffed five-point outline. The front is +Z.
    def star(j,a):
        r,z = [(.001,-.25),(.61,-.211),(.9,-.123),(1,0),(.9,.123),(.61,.211),(.001,.25)][j]
        d = r*(.474+.115*cos(a*5))
        return d*sin(a),.497+d*cos(a),z
    m.grid('ffcb39',40,7,star)
    for s,_ in sides:
        m.oval(blush,(s*.216,.466,.215),(.063,.038,.023),12)
        m.oval('ff78ac',(s*.113,.501,-.414),(.079,.075,.382),14,(0,-s*.28,0))
    m.oval('a088ff',(0,.534,-.61),(.112,.115,.535),16)
    eyes(m,.13,.549,.24,.047)
    m.oval(ink,(0,.457,.25),(.046,.047,.021),12)
    return m


recipes = {
    'HoneyBee': bee, 'Sprout': sprout,
    'SodaCrab': crab, 'SodaFish': fish,
    'Walrus': walrus, 'Penguin': penguin,
    'LavaDrake': drake, 'EmberPudding': pudding,
    'MoonOwl': owl, 'Comet': comet,
}
