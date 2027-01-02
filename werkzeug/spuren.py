# spuren.py - die kleinen Spuren auf der Karte und das Schild am Standplatz. Form und Oberflaeche sind gerechnet.
# Schreibt modelle/spur_<name>.i3d und modelle/tex_spur_*.dds (Textform-i3d, keine Kollision, nichts zum Kaufen).
# Vorn ist +z, der Nullpunkt liegt auf dem Boden.
# Aufruf: venv-karten python spuren.py            alles schreiben
#         venv-karten python spuren.py vorschau <bild.png> [name ...]   nur Vorschaubogen
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from bau import *

MOD = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
ZIEL = os.path.join(MOD, 'modelle')
KOPF = ('<?xml version="1.0" encoding="iso-8859-1"?>\n\n<i3D name="%s" version="1.6" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://i3d.giants.ch/schema/i3d-1.6.xsd">\n'
        '  <Asset>\n    <Export program="FS25_Hofwirtschaft/werkzeug" version="1.0"/>\n  </Asset>\n')

# ------------------------------------------------------------------ Oberflaechen

def flach(farbe, streu, skala, saat):
    """ruhige Farbe mit etwas Wolkigkeit"""
    c = rgb(farbe)
    def f(X, Y):
        r = per(X, Y, skala, saat, 3)
        return c * (1 + streu * (r - 0.5) * 2)[..., None]
    return f

def t_holz(X, Y):
    r = per(X, Y, 5, 8); j = np.sin((Y * 9 + 2.0 * r + 0.4 * np.sin(X * 2 * np.pi)) * 2 * np.pi) * 0.5 + 0.5
    f = rauschen(np.stack([X.ravel() * 7, Y.ravel() * 120, X.ravel() * 0], 1), 1, 4).reshape(X.shape)
    return misch(rgb('6e4726'), rgb('b98a55'), 0.55 * j + 0.35 * f + 0.10 * r)

def t_altholz(X, Y):
    r = per(X, Y, 7, 12); f = rauschen(np.stack([X.ravel() * 6, Y.ravel() * 150, X.ravel() * 0], 1), 1, 7).reshape(X.shape)
    c = misch(rgb('4f4438'), rgb('a2917a'), 0.55 * f + 0.45 * r)
    return c * (1 - 0.35 * stufe(0.035 - np.abs((Y * 5) % 1 - 0.5), 0, 0.02))[..., None]

def t_stein(X, Y):
    a = per(X, Y, 6, 3, 3); b = per(X, Y, 40, 17, 2); c = misch(rgb('6d6a64'), rgb('aaa69c'), a)
    c = misch(c, rgb('4a4844'), stufe(b, 0.62, 0.78)); return misch(c, rgb('7d8a5a'), stufe(per(X, Y, 4, 23), 0.62, 0.75) * 0.6)

def t_messing(X, Y):
    s = rauschen(np.stack([X.ravel() * 3, Y.ravel() * 220, X.ravel() * 0], 1), 1, 6).reshape(X.shape)
    return misch(rgb('9c7424'), rgb('e8c468'), 0.5 * s + 0.5 * per(X, Y, 4, 2))

def t_seil(X, Y):
    b = (Y * 30 + X * 12); h = np.sin(np.pi * (b % 1)) ** 0.7
    return misch(rgb('6a5230'), rgb('d6bd8a'), h)

def t_wolle(X, Y):
    h = per(X, Y, 34, 5, 3); return misch(rgb('c9c0ae'), rgb('fbf7ec'), stufe(h, 0.3, 0.72))

def t_laub(X, Y):
    h = per(X, Y, 26, 31, 3); return misch(rgb('2f5a1f'), rgb('79a83c'), stufe(h, 0.35, 0.7))

TEX = dict(holz=t_holz, altholz=t_altholz, stein=t_stein, messing=t_messing, seil=t_seil, wolle=t_wolle, laub=t_laub,
           hell=flach('c9c2b2', .08, 14, 2), weiss=flach('f2eee2', .04, 10, 4), blau=flach('24497a', .07, 10, 5),
           rot=flach('b23327', .09, 12, 6), gelb=flach('e0b033', .08, 12, 7), gruen=flach('4d7d3a', .09, 12, 8),
           eisen=flach('33363b', .18, 30, 9), dunkel=flach('221b16', .1, 10, 10), creme=flach('ead9ae', .07, 18, 11))
# (Glanz, Relief)
ART = dict(holz=('0.12 1 0', True), altholz=('0.08 1 0', True), stein=('0.10 1 0', True), messing=('0.75 1 0.4', False),
           seil=('0.08 1 0', True), wolle=('0.05 1 0', True), laub=('0.08 1 0', True), hell=('0.15 1 0', False),
           weiss=('0.55 1 0', False), blau=('0.55 1 0', False), rot=('0.4 1 0', False), gelb=('0.3 1 0', False),
           gruen=('0.3 1 0', False), eisen=('0.5 1 0.3', False), dunkel=('0.2 1 0', False), creme=('0.2 1 0', False))

# ------------------------------------------------------------------ Formen

def box(bx, by, bz, x=0, y=0, z=0, r=0.008, dreh=None, k=1.0):
    return setz(kiste(bx, by, bz, min(r, min(bx, by, bz) * 0.3), k), x, y, z, dreh)

def walze(r, h, x=0, y=0, z=0, dreh=None, n=16, k=2.0):
    m = rohr(r, h, n, k)
    if ((m[0][:, [0, 2]] * m[1][:, [0, 2]]).sum() < 0): m = wende(m)
    d = setz(scheibe(r, n, k), 0, h, 0)
    u = scheibe(r, n, k); u = (u[0], -u[1], u[2], u[3][:, ::-1])
    return setz(plus(m, d, u), x, y, z, dreh)

def kugel(rx, ry, rz, x=0, y=0, z=0, ringe=10, seg=16, dreh=None, k=1.0):
    V, N, UV, F = kugelnetz(1.0, ringe, seg); R = np.array([rx, ry, rz])
    N2 = N / R; N2 /= np.linalg.norm(N2, axis=1, keepdims=True); t = (V * R, N2, UV * k, F)
    q = t[0]; f = t[3]; n = np.cross(q[f[:, 1]] - q[f[:, 0]], q[f[:, 2]] - q[f[:, 0]])
    if (n * q[f].mean(1)).sum() < 0: t = (t[0], t[1], t[2], t[3][:, ::-1])
    return setz(t, x, y, z, dreh)

def brocken(rx, ry, rz, saat, x=0, y=0, z=0):
    """ein Stein: verbeulte Kugel, unten flach"""
    V, N, UV, F = kugel(1, 1, 1, ringe=16, seg=26)
    d = 1 + 0.34 * (wolke(V, 1.5, saat, 3) - 0.5) * 2 + 0.07 * (rauschen(V, 7, saat + 3) - 0.5)
    V = V * d[:, None] * (rx, ry, rz); V[:, 1] = np.maximum(V[:, 1], -0.55 * ry) + 0.55 * ry
    fn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); M = np.zeros_like(V)
    for i in range(3): np.add.at(M, F[:, i], fn)
    pos = {}
    for i, p in enumerate(np.round(V, 4).tolist()): pos.setdefault(tuple(p), []).append(i)
    for g in pos.values(): M[g] = M[g].sum(0)
    M /= np.maximum(np.linalg.norm(M, axis=1, keepdims=True), 1e-9)
    return setz((V, M, UV * (3, 2), F), x, y, z)

def schlauch(punkte, r, n=10, k=6.0):
    """Rohr entlang eines Linienzugs"""
    P = np.asarray(punkte, float); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    lang = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
    V, N, UV, F = [], [], [], []; z = n + 1
    for i, p in enumerate(P):
        h = np.array((0, 1, 0)) if abs(T[i][1]) < 0.9 else np.array((1, 0, 0))
        a = np.cross(h, T[i]); a /= np.linalg.norm(a); b = np.cross(T[i], a)
        for j in range(z):
            w = 2 * np.pi * j / n; nn = np.cos(w) * a + np.sin(w) * b; V.append(p + r * nn); N.append(nn); UV.append((lang[i] * k * 0.5, j / n))
    for i in range(len(P) - 1):
        for j in range(n): q = i * z + j; F += [(q, q + 1, q + z + 1), (q, q + z + 1, q + z)]
    V, N, F = np.array(V), np.array(N), np.array(F)
    m = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if (m * N[F[:, 0]]).sum() < 0: F = F[:, ::-1]
    return V, N, np.array(UV), F

def ring(radius, dick, x=0, y=0, z=0, von=0.0, bis=1.0, n=36):
    """stehender Ring (oder Bogen) in der Ebene zur Vorderseite, Anteile 0..1 ab oben im Uhrzeigersinn"""
    w = 2 * np.pi * np.linspace(von, bis, n)
    return schlauch(np.stack([x + radius * np.sin(w), y + radius * np.cos(w), np.full(n, z)], 1), dick, 8)

def vieleck(punkte, z, dicke):
    """flaches Relief: Linienzug (x, y), konvex oder sternfoermig zum ersten Punkt, nach vorn dicke dick"""
    P = np.asarray(punkte, float); n = len(P); teile = []
    if (P[:, 0] * np.roll(P[:, 1], -1) - np.roll(P[:, 0], -1) * P[:, 1]).sum() < 0: P = P[::-1]      # immer gegen den Uhrzeigersinn
    V = np.array([(x, y, z + dicke) for x, y in P]); F = np.array([(0, i, i + 1) for i in range(1, n - 1)])
    teile.append((V, np.tile((0., 0., 1.), (n, 1)), V[:, [0, 1]] * 3, F))
    for i in range(n):
        a, b = P[i], P[(i + 1) % n]; e = b - a; nn = np.array((e[1], -e[0], 0.0)); nn /= max(np.linalg.norm(nn), 1e-9)
        Q = np.array([(a[0], a[1], z), (b[0], b[1], z), (b[0], b[1], z + dicke), (a[0], a[1], z + dicke)])
        teile.append((Q, np.tile(nn, (4, 1)), np.array([(0, 0), (1, 0), (1, .2), (0, .2)], float), np.array([(0, 1, 2), (0, 2, 3)])))
    return plus(*teile)

def scheibchen(r, x, y, z, dicke, n=14):
    return vieleck([(x + r * np.cos(2 * np.pi * i / n), y + r * np.sin(2 * np.pi * i / n)) for i in range(n)], z, dicke)

def beidseitig(t):
    return plus(t, (t[0].copy(), -t[1], t[2].copy(), t[3][:, ::-1].copy()))

def satz(*paare):
    """[(Oberflaeche, Form), ...] -> { Oberflaeche: Form }"""
    d = {}
    for tex, form in paare: d.setdefault(tex, []).append(form)
    return {t: plus(*f) for t, f in d.items()}

# ------------------------------------------------------------------ Teile, die mehrfach vorkommen

def pfosten(x, z, h, dick=0.11, tex='holz'):
    return [(tex, box(dick, h, dick, x, 0, z, 0.014, None, 1.4)),
            (tex, box(dick * 1.35, 0.035, dick * 1.35, x, h, z, 0.01)),
            ('stein', brocken(dick * 0.9, 0.05, dick * 0.9, 41, x, -0.01, z + 0.03))]

def schaf(x, y, z, s=1.0, dreh=0.0):
    """ein kleines rundes Schaf, schaut nach +z (dreh in Grad um die Hochachse)"""
    t = [('wolle', kugel(.15, .135, .20, 0, .25, 0))]
    for a, b, c, r in ((0, .34, .06, .085), (0, .345, -.08, .085), (.09, .29, .0, .08), (-.09, .29, .0, .08), (0, .27, -.17, .065), (.07, .24, .12, .07), (-.07, .24, .12, .07)):
        t.append(('wolle', kugel(r, r, r, a, b, c, 8, 12)))
    t += [('dunkel', kugel(.062, .075, .075, 0, .335, .235)), ('wolle', kugel(.052, .045, .05, 0, .405, .21, 8, 12))]
    for sx in (-1, 1):
        t += [('dunkel', kugel(.05, .018, .028, sx * .075, .35, .21, 6, 10, (0, 0, sx * -20))),
              ('weiss', kugel(.014, .016, .01, sx * .028, .36, .303, 6, 10)), ('dunkel', kugel(.007, .009, .006, sx * .028, .359, .312, 6, 8))]
        for hz in (-.10, .10): t.append(('dunkel', walze(.022, .15, sx * .07, 0, hz, None, 8)))
    return [(tex, setz(f, x, y, z, (0, dreh, 0), s)) for tex, f in t]

def bank(x, z, dreh=0.0, schief=0.0, laenge=1.2):
    t = []
    for i in range(3): t.append(('holz', box(laenge, .04, .12, 0, .43, -.13 + i * .135, k=1.2)))
    for i in range(2): t.append(('holz', box(laenge, .11, .032, 0, .57 + i * .15, -.235 - i * .032, dreh=(-11, 0, schief if i == 1 else schief * .4), k=1.2)))
    for s in (-1, 1):
        kurz = .012 if (s > 0 and schief) else 0
        t += [('holz', box(.07, .43, .07, s * (laenge / 2 - .1), 0, .11)), ('holz', box(.07, .83 - kurz, .07, s * (laenge / 2 - .1), 0, -.20, dreh=(-5, 0, 0))),
              ('holz', box(.055, .065, .34, s * (laenge / 2 - .1), .36, -.03)), ('holz', box(.08, .035, .40, s * (laenge / 2 - .05), .62, -.03)),
              ('holz', box(.05, .19, .05, s * (laenge / 2 - .05), .43, .13))]
    if schief: t = [(tex, setz(f, 0, 0, 0, (0, 0, schief * .35))) for tex, f in t]
    return [(tex, setz(f, x, 0, z, (0, dreh, 0))) for tex, f in t]

# ------------------------------------------------------------------ die Spuren

def scheune():
    """Messingschild an einem Eichenpfosten, darauf ein Maulschluessel"""
    t = pfosten(-.33, 0, 1.22) + pfosten(.33, 0, 1.22)
    t += [('holz', box(.80, .52, .05, 0, .62, .03, k=1.5)), ('messing', box(.68, .40, .022, 0, .68, .065, .006, k=1.6))]
    for sx in (-1, 1):
        for sy in (.715, 1.045): t.append(('eisen', scheibchen(.017, sx * .305, sy, .076, .012, 10)))
    # Maulschluessel schraeg ueber das Schild
    def d(px, py): c, s = np.cos(np.radians(32)), np.sin(np.radians(32)); return (c * px - s * py, .88 + s * px + c * py)
    t.append(('eisen', vieleck([d(-.15, -.022), d(.11, -.022), d(.11, .022), d(-.15, .022)], .076, .016)))
    kx, ky = d(.15, 0); t.append(('eisen', ring(.052, .021, kx, ky, .086, 32 / 360 + .25 + .13, 32 / 360 + .25 + .87, 24)))
    hx, hy = d(-.175, 0); t.append(('eisen', ring(.038, .017, hx, hy, .086)))
    t += [('holz', box(.92, .045, .17, 0, 1.17, .02, dreh=(0, 0, 0)))]
    return satz(*t)

def herdbuch():
    """Emailleschild mit Schaf und Preisschleife"""
    t = []
    for s in (-1, 1): t += [('eisen', walze(.022, 1.25, s * .34, 0, 0)), ('messing', kugel(.032, .032, .032, s * .34, 1.27, 0, 8, 12))]
    oval = lambda rx, ry: [(rx * np.cos(2 * np.pi * i / 40), .93 + ry * np.sin(2 * np.pi * i / 40)) for i in range(40)]
    t += [('eisen', box(.72, .03, .02, 0, .98, -.005)), ('blau', vieleck(oval(.40, .30), .005, .02)), ('weiss', vieleck(oval(.355, .255), .025, .012))]
    z = .037
    for cx, cy, r in ((-.02, .93, .105), (-.12, .935, .075), (.08, .935, .08), (-.07, .99, .07), (.035, .995, .07), (-.06, .88, .065), (.04, .88, .065)):
        t.append(('blau', scheibchen(r, cx, cy, z, .008 + r * .02)))
    t += [('dunkel', scheibchen(.062, .165, .995, z, .016)), ('dunkel', vieleck([(.135, 1.005), (.165, .93), (.215, .935), (.225, .99)], z, .016)),
          ('dunkel', vieleck([(.07, 1.015), (.125, 1.035), (.14, 1.02), (.10, .995)], z, .018)), ('weiss', scheibchen(.012, .185, 1.0, z + .016, .005))]
    for x in (-.13, -.055, .035, .095): t.append(('dunkel', vieleck([(x, .74), (x + .026, .74), (x + .026, .86), (x, .86)], z, .005)))
    # Preisschleife unten rechts
    t += [('rot', vieleck([(.22, .72), (.28, .72), (.255, .55), (.215, .585), (.19, .555)], .04, .008)),
          ('rot', vieleck([(.27, .72), (.33, .72), (.355, .555), (.33, .585), (.29, .55)], .036, .008)),
          ('rot', vieleck([(.275 + (.082 if i % 2 else .066) * np.cos(np.pi * i / 12), .745 + (.082 if i % 2 else .066) * np.sin(np.pi * i / 12)) for i in range(24)], .045, .014)),
          ('gelb', scheibchen(.04, .275, .745, .059, .012))]
    return satz(*t)

def sturm():
    """Gedenkstein, kleine Bank und ein junger Baum"""
    t = [('stein', brocken(.34, .50, .22, 7, -.55, -.03, 0))]
    t += [('hell', box(.34, .26, .06, -.55, .34, .215, dreh=(-7, 0, 0))), ('dunkel', box(.24, .018, .01, -.55, .52, .242, dreh=(-7, 0, 0))),
          ('dunkel', box(.20, .018, .01, -.55, .47, .248, dreh=(-7, 0, 0)))]
    t.append(('gruen', vieleck([(-.61, .37), (-.49, .37), (-.55, .45)], .250, .012)))
    t += bank(.42, -.05)
    t += [('altholz', walze(.032, .80, -1.10, 0, -.05)), ('altholz', walze(.018, .95, -.98, 0, -.12)), ('seil', ring(.055, .009, -1.05, .55, -.085))]
    for a, b, c, r in ((-1.10, .86, -.05, .19), (-.96, .76, .03, .12), (-1.25, .77, -.08, .12), (-1.06, 1.04, -.07, .13), (-.94, .96, -.12, .10)):
        t.append(('laub', brocken(r, r, r, int(r * 100) + int(a * -50), a, b - r, c)))
    t += [('stein', brocken(.09, .06, .08, 11, -.28, -.01, .18)), ('stein', brocken(.06, .04, .05, 13, -.82, -.01, .2))]
    return satz(*t)

def kiste_voll(x, y, z, dreh, etikett=True):
    t = []; b, h, d = .52, .30, .36
    for sx in (-1, 1):
        for sz in (-1, 1): t.append(('holz', box(.045, h, .045, sx * (b / 2 - .022), 0, sz * (d / 2 - .022))))
    for i in range(3):
        for sz in (-1, 1): t.append(('holz', box(b, .078, .018, 0, .012 + i * .099, sz * d / 2, .004, None, 1.6)))
        for sx in (-1, 1): t.append(('holz', box(.018, .078, d, sx * b / 2, .012 + i * .099, 0, .004, None, 1.6)))
    t += [('dunkel', box(b - .05, .26, d - .05, 0, .0, 0, .004))]
    if etikett:
        t += [('creme', box(.27, .15, .008, 0, .075, d / 2 + .012, .002)), ('rot', box(.22, .022, .004, 0, .185, d / 2 + .017, .001)),
              ('dunkel', box(.17, .012, .004, 0, .14, d / 2 + .017, .001)), ('dunkel', box(.13, .012, .004, 0, .11, d / 2 + .017, .001))]
    return [(tex, setz(f, x, y, z, (0, dreh, 0))) for tex, f in t]

def regal():
    """drei Kisten auf einer Palette, jede mit Etikett, obenauf Kaese und ein Wollknaeuel"""
    t = []
    for sx in (-1, 0, 1): t.append(('altholz', box(.09, .08, .70, sx * .54, 0, 0)))
    for i in range(5): t.append(('altholz', box(1.20, .022, .11, 0, .08, -.29 + i * .145, .004)))
    t += kiste_voll(-.29, .10, .02, 5) + kiste_voll(.30, .10, -.01, -7) + kiste_voll(.0, .40, .0, 3)
    t += [('gelb', walze(.105, .085, -.10, .70, .01, None, 20)), ('rot', walze(.108, .02, -.10, .73, .01, None, 20)),
          ('rot', kugel(.075, .075, .075, .13, .775, .02, 10, 14)), ('seil', ring(.072, .006, .13, .775, .02))]
    return satz(*t)

def hochwasser():
    """Pegellatte mit Strichen, ganz oben die rote Marke, unten Flusssteine und Sandsaecke"""
    t = [('altholz', box(.16, 2.0, .12, 0, 0, -.07, .015))]
    t += [('weiss', box(.22, 1.70, .03, 0, .18, .005, .004))]
    for i in range(17):
        y = .24 + i * .095; lang = .11 if i % 5 == 0 else .065
        t.append(('dunkel', box(lang, .018 if i % 5 == 0 else .012, .008, .11 - lang / 2 - .012, y, .023, .002)))
        if i % 5 == 0: t.append(('blau', box(.06, .06, .006, -.06, y - .021, .022, .002)))
    t += [('rot', box(.30, .06, .045, 0, 1.62, .008, .008)), ('messing', box(.20, .09, .012, 0, 1.70, .03, .003)),
          ('dunkel', box(.13, .012, .004, 0, 1.755, .037, .001)), ('dunkel', box(.10, .012, .004, 0, 1.728, .037, .001))]
    t += [('holz', box(.30, .045, .18, 0, 1.99, -.03))]
    for a, c, r, s in ((.24, .10, .13, 3), (-.27, .04, .15, 5), (.05, .22, .08, 9), (-.10, -.24, .12, 15)):
        t.append(('stein', brocken(r, r * .6, r * .85, s, a, -.01, c)))
    for a, b, c, w in ((.46, 0, -.08, 8), (.50, .11, -.08, -6)):
        t.append(('seil', kugel(.20, .065, .13, a, b + .055, c, 10, 16, (0, w, 0), 2)))
        t.append(('dunkel', box(.015, .012, .20, a + .15, b + .11, c, .002, (0, w, 0))))
    return satz(*t)

def lehrjahr():
    """das Gesellenstueck: eine Holzbank, ein bisschen schief, mit Messingplaettchen"""
    t = bank(0, 0, schief=3.2, laenge=1.35)
    t += [('messing', setz(setz(box(.22, .07, .008, 0, .59, -.214, .002), 0, 0, 0, (0, 0, 1.2)), 0, 0, 0, None))]
    t += [('holz', box(.16, .06, .09, .78, 0, .25, dreh=(0, 30, 0))), ('holz', box(.11, .05, .07, .74, .06, .24, dreh=(0, 55, 0))),
          ('eisen', walze(.012, .10, .90, .018, .08, (90, 40, 0))), ('holz', walze(.022, .12, .95, .022, .14, (90, 40, 0)))]
    return satz(*t)

def nachbar():
    """sein altes Hofschild: verwittertes Brett unter einem kleinen Dach, mit Hufeisen"""
    t = pfosten(-.62, 0, 1.75, .12, 'altholz') + pfosten(.62, 0, 1.75, .12, 'altholz')
    for i, (w, h) in enumerate(((1.16, .17), (1.12, .165), (1.17, .17))):
        t.append(('altholz', box(w, h, .05, (i - 1) * .012, .86 + i * .178, .035, .01, (0, 0, (i - 1) * .9), 1.2)))
    for s in (-1, 1): t.append(('altholz', box(.84, .045, .30, s * .36, 1.80, .02, .01, (0, 0, -s * 18), 1.4)))
    t.append(('eisen', ring(.105, .022, 0, 1.15, .078, .58, 1.42, 30)))
    for w in (.62, .74, .87, 1.13, 1.26, 1.38):
        a = 2 * np.pi * w; t.append(('messing', scheibchen(.008, .105 * np.sin(a), 1.15 + .105 * np.cos(a), .096, .008, 8)))
    def haus(x): return [('rot', vieleck([(x - .11, .91), (x + .11, .91), (x + .11, 1.07), (x, 1.17), (x - .11, 1.07)], .066, .006)),
                         ('creme', vieleck([(x - .035, .91), (x + .035, .91), (x + .035, 1.0), (x - .035, 1.0)], .072, .004))]
    t += haus(-.35) + [('gelb', scheibchen(.075, .36, 1.14, .066, .006)), ('gruen', vieleck([(.19, .91), (.54, .91), (.46, .98), (.33, 1.01), (.23, .96)], .068, .008))]
    for a, c, r, s in ((-.55, .14, .08, 31), (.70, .10, .06, 33)): t.append(('laub', brocken(r, r, r, s, a, -.03, c)))
    return satz(*t)

FLAGGEN = ('rot', 'gelb', 'blau', 'gruen', 'weiss')

def fest():
    """Wimpelkette zwischen zwei Stangen"""
    t = []
    for s in (-1, 1):
        t += [('holz', walze(.04, 2.55, s * 1.7, 0, 0)), ('gelb', kugel(.065, .065, .065, s * 1.7, 2.6, 0, 8, 12)),
              ('stein', brocken(.17, .09, .17, 51, s * 1.7, -.02, 0))]
        for i in range(3): t.append(('rot', walze(.042, .10, s * 1.7, .45 + i * .55, 0, None, 16)))
    for z, y0, durch, ver in ((0.0, 2.48, .42, 0), (-.01, 2.05, .30, 2)):
        X = np.linspace(-1.7, 1.7, 45); Y = y0 - durch * (1 - (X / 1.7) ** 2); t.append(('seil', schlauch(np.stack([X, Y, X * 0 + z], 1), .008, 6)))
        n = 13
        for i in range(n):
            a, b = -1.58 + i * 3.16 / n, -1.58 + i * 3.16 / n + .19
            ya, yb = y0 - durch * (1 - (a / 1.7) ** 2), y0 - durch * (1 - (b / 1.7) ** 2)
            V = np.array([(a, ya, z + .008), (b, yb, z + .008), ((a + b) / 2, (ya + yb) / 2 - .24, z + .03 * (-1) ** i)])
            nn = np.cross(V[2] - V[0], V[1] - V[0]); nn /= np.linalg.norm(nn)
            if nn[2] < 0: nn = -nn
            f = np.array([(0, 2, 1)])
            t.append((FLAGGEN[(i + ver) % 5], beidseitig((V, np.tile(nn, (3, 1)), np.array([(0, 0), (1, 0), (.5, 1)], float), f))))
    return satz(*t)

def fest_tafel():
    """nach einem Jahr: eine Tafel mit drei kleinen Wimpeln"""
    t = pfosten(-.40, 0, 1.15) + pfosten(.40, 0, 1.15)
    t += [('holz', box(.96, .58, .055, 0, .55, .035, k=1.4)), ('creme', box(.80, .42, .012, 0, .63, .068, .004))]
    X = np.linspace(-.34, .34, 15); Y = .99 - .05 * (1 - (X / .34) ** 2); t.append(('seil', schlauch(np.stack([X, Y, X * 0 + .080], 1), .006, 6)))
    for i, f in enumerate(('rot', 'gelb', 'blau', 'gruen', 'rot')):
        x = -.28 + i * .14; y = .99 - .05 * (1 - (x / .34) ** 2)
        t.append((f, vieleck([(x - .05, y), (x, y - .14), (x + .05, y)], .076, .008)))
    t += [('dunkel', box(.46, .022, .006, 0, .755, .075, .001)), ('dunkel', box(.34, .018, .006, 0, .705, .075, .001))]
    return satz(*t)

def spielschiff():
    """die Galionsfigur: ein Schaf vorn auf einem kleinen Schiffsbug"""
    t = [('stein', brocken(.30, .09, .30, 61, 0, -.02, -.18))]
    for s in (-1, 1):
        for i in range(5):
            lang = .58 + i * .035; w = s * -(22 + i * 2.5); a = np.radians(w)
            spitze = .10 + i * .045
            t.append(('altholz' if i % 2 == 0 else 'holz', box(.035, .125, lang, -np.sin(a) * lang / 2, .04 + i * .12, spitze - np.cos(a) * lang / 2, .008, (0, w, 0), 2.0)))
        t.append(('rot', box(.05, .045, .82, s * .185, .64, -.07, .008, (0, s * -30.5, 0))))
    t += [('altholz', box(.05, .74, .06, 0, .02, .09, .008, (20, 0, 0))),
          ('holz', beidseitig((np.array([(-.38, .64, -.36), (.38, .64, -.36), (0, .64, .29)]), np.tile((0., 1., 0.), (3, 1)), np.array([(0, 0), (1.5, 0), (.75, 1.3)]), np.array([(0, 2, 1)])))),
          ('holz', box(.72, .58, .03, 0, .05, -.36, .008, None, 1.5)), ('altholz', walze(.022, .40, 0, .56, .24, (62, 0, 0))),
          ('messing', box(.20, .09, .012, 0, .34, -.38, .002))]
    t += schaf(0, .60, -.04, 1.15)
    t += [('rot', box(.19, .035, .03, 0, .915, .16, .008)), ('messing', kugel(.03, .03, .03, 0, .89, .185, 8, 12))]
    return satz(*t)

def bagger():
    """Poller mit aufgeschossenem Tau und ein kleiner Anker"""
    t = [('altholz', box(.90, .07, .70, 0, 0, 0, .01, None, 1.3)), ('altholz', box(.90, .02, .05, 0, .07, -.30)),
         ('eisen', walze(.11, .42, -.16, .07, -.08, None, 20)), ('eisen', walze(.155, .07, -.16, .49, -.08, None, 20)),
         ('eisen', walze(.15, .04, -.16, .07, -.08, None, 20))]
    W = np.linspace(0, 2 * np.pi * 3.4, 150)
    t.append(('seil', schlauch(np.stack([-.16 + .135 * np.sin(W), .15 + W * .0085, -.08 + .135 * np.cos(W)], 1), .025, 8)))
    W = np.linspace(0, 2 * np.pi * 3, 120); R = .17 - W * .006
    t.append(('seil', schlauch(np.stack([.22 + R * np.sin(W), .095 + W * .0028, .12 + R * np.cos(W)], 1), .022, 8)))
    # Anker lehnt am Brett
    z = .37
    t += [('eisen', schlauch([(-.16, .10, z), (-.16, .60, z - .09)], .032, 10)), ('eisen', ring(.065, .018, -.16, .665, z - .10)),
          ('eisen', schlauch([(-.33, .50, z - .07), (.01, .50, z - .07)], .022, 10))]
    W = np.linspace(np.pi * .55, np.pi * 1.45, 24)
    t.append(('eisen', schlauch(np.stack([-.16 + .22 * np.sin(W), .32 + .22 * np.cos(W), np.full(24, z)], 1), .030, 10)))
    for s in (-1, 1):
        x = -.16 + s * .218
        t.append(('eisen', beidseitig(vieleck([(x - .055, .26), (x + .055, .26), (x, .38)], z - .01, .02))))
    return satz(*t)

def muehle():
    """ein alter Muehlstein am Pfosten, daneben ein Mehlsack"""
    t = [('stein', walze(.36, .17, 0, .37, -.085, (90, 0, 0), 30, 1.2))]
    t += [('dunkel', scheibchen(.075, 0, .37, .086, .006, 20)), ('eisen', ring(.085, .016, 0, .37, .092))]
    for i in range(8):
        a = 2 * np.pi * i / 8; c, s = np.cos(a), np.sin(a)
        t.append(('dunkel', vieleck([(.10 * c + .008 * s, .37 + .10 * s - .008 * c), (.32 * c + .008 * s, .37 + .32 * s - .008 * c),
                                     (.32 * c - .008 * s, .37 + .32 * s + .008 * c), (.10 * c - .008 * s, .37 + .10 * s + .008 * c)], .085, .004)))
    t += [('altholz', box(.14, .58, .12, 0, 0, -.17)), ('creme', kugel(.15, .21, .13, .50, .19, .03, 12, 16, None, 3)),
          ('creme', walze(.052, .09, .50, .37, .03, None, 12)), ('creme', brocken(.085, .035, .075, 75, .50, .43, .03)), ('seil', walze(.06, .022, .50, .395, .03, None, 12)),
          ('rot', scheibchen(.05, .50, .20, .155, .006))]
    for a, c, r, s in ((-.30, .12, .09, 71), (.20, .14, .07, 73)): t.append(('stein', brocken(r, r * .6, r, s, a, -.01, c)))
    return satz(*t)

def stein():
    """schlichter Gedenkstein mit Messingtafel, fuer alles, was keine eigene Spur hat"""
    t = [('stein', brocken(.38, .46, .24, 19, 0, -.03, 0)), ('messing', box(.34, .22, .06, 0, .30, .255, .004, (-8, 0, 0))),
         ('dunkel', box(.24, .016, .006, 0, .47, .277, .001, (-8, 0, 0))), ('dunkel', box(.24, .016, .006, 0, .42, .284, .001, (-8, 0, 0))),
         ('dunkel', box(.15, .016, .006, 0, .37, .291, .001, (-8, 0, 0)))]
    for a, c, r, s in ((-.36, .12, .10, 21), (.34, .18, .07, 23), (.42, -.02, .11, 27)): t.append(('stein', brocken(r, r * .7, r, s, a, -.01, c)))
    for a, c in ((-.20, .30), (.18, .33), (.30, .27)):
        t += [('gruen', walze(.006, .11, a, 0, c, None, 6)), ('gelb' if a < 0 else 'rot', kugel(.028, .022, .028, a, .12, c, 6, 10)), ('weiss', kugel(.01, .01, .01, a, .14, c, 5, 8))]
    return satz(*t)

def platz():
    """Schild am Standplatz: hier kann man reden"""
    t = [('holz', box(.09, 1.25, .09, 0, 0, -.035, .012)), ('stein', brocken(.13, .06, .13, 81, 0, -.015, 0))]
    t += [('holz', box(.56, .40, .04, 0, .92, .03, .012, None, 1.5))]
    blase = [(.21 * np.cos(2 * np.pi * i / 32), 1.14 + .125 * np.sin(2 * np.pi * i / 32)) for i in range(32)]
    t += [('weiss', vieleck(blase, .05, .012)), ('weiss', vieleck([(-.12, 1.06), (-.14, .955), (-.04, 1.03)], .05, .010))]
    for x in (-.09, 0, .09): t.append(('dunkel', scheibchen(.027, x, 1.14, .062, .008)))
    t.append(('rot', box(.64, .045, .09, 0, 1.32, .02, .01)))
    return satz(*t)

SPUREN = dict(scheune=scheune, herdbuch=herdbuch, sturm=sturm, regal=regal, hochwasser=hochwasser, lehrjahr=lehrjahr,
              nachbar=nachbar, fest=fest, fest_tafel=fest_tafel, spielschiff=spielschiff, bagger=bagger, muehle=muehle,
              stein=stein, platz=platz)

# ------------------------------------------------------------------ Ausgabe

def spur_i3d(name, teile, ziel):
    tex = sorted(teile); formen = [form_xml(t, i + 1, *teile[t], tangente=True) for i, t in enumerate(tex)]
    dat, mat, nr = [], [], 1
    for i, t in enumerate(tex):
        glanz, relief = ART[t]
        dat.append('    <File fileId="%d" filename="tex_spur_%s.dds"/>' % (nr, t)); a = nr; nr += 1; b = None
        if relief: dat.append('    <File fileId="%d" filename="tex_spur_%s_n.dds"/>' % (nr, t)); b = nr; nr += 1
        mat.append('    <Material name="%s" materialId="%d" diffuseColor="1 1 1 1" specularColor="%s">\n      <Texture fileId="%d"/>\n%s    </Material>'
                   % (t, i + 1, glanz, a, '      <Normalmap fileId="%d"/>\n' % b if b else ''))
    o = KOPF % ('spur_' + name) + '\n  <Files>\n' + '\n'.join(dat) + '\n  </Files>\n\n  <Materials>\n' + '\n'.join(mat) + '\n  </Materials>\n\n  <Shapes>\n'
    o += '\n'.join(formen) + '\n  </Shapes>\n\n  <Dynamics>\n  </Dynamics>\n\n  <Scene>\n    <TransformGroup name="spur_%s" clipDistance="150" nodeId="1">\n' % name
    o += ''.join('      <Shape name="%s" shapeId="%d" nodeId="%d" castsShadows="true" receiveShadows="true" clipDistance="150" materialIds="%d"/>\n' % (t, i + 1, i + 2, i + 1) for i, t in enumerate(tex))
    o += '    </TransformGroup>\n  </Scene>\n\n</i3D>\n'
    open(ziel, 'w', encoding='iso-8859-1', newline='\n').write(o)
    return len(o)

def male(b, teile, T):
    for t, (V, N, U, F) in teile.items():
        tex = T[t]; UF = U[F]; UF = UF - np.floor(UF.min(1))[:, None]; F2 = np.arange(len(F) * 3).reshape(-1, 3)
        gross = np.tile(tex, (4, 4, 1)) if UF.max() > 1 else tex; UF = np.clip(UF / (4 if UF.max() > 1 else 1), 0, .9999)
        b.male(V[F].reshape(-1, 3), N[F].reshape(-1, 3), F2, UF.reshape(-1, 2), gross, glanz=0.08 if t == 'messing' else 0.02)

def vorschau(pfad, namen, richtung=(0.55, 0.50, 1.0), groesse=(480, 400)):
    from PIL import Image, ImageDraw
    T = {n: kachel(f) for n, f in TEX.items()}; bl = []
    for n in namen:
        teile = SPUREN[n](); V = np.concatenate([t[0] for t in teile.values()]); lo, hi = V.min(0), V.max(0); m = (lo + hi) / 2; m[1] = hi[1] * 0.47
        g = max(hi[0] - lo[0], hi[1] * 1.15, 0.7); d = np.array(richtung); d /= np.linalg.norm(d)
        b = Bild(*groesse).kamera(m + d * g * 2.3, m, 30); male(b, teile, T)
        b.boden(schatten=(m[0], m[2], (hi[0] - lo[0]) * .55 + .05, (hi[2] - lo[2]) * .55 + .05)); b.speichern(pfad)
        bild = Image.open(pfad).copy(); ImageDraw.Draw(bild).text((8, groesse[1] - 16), n, fill=(20, 20, 20)); bl.append(bild)
    sp = min(3, len(bl)); B = Image.new('RGB', (groesse[0] * sp, groesse[1] * ((len(bl) + sp - 1) // sp)))
    for i, x in enumerate(bl): B.paste(x, (i % sp * groesse[0], i // sp * groesse[1]))
    B.save(pfad)

if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == 'vorschau':
        vorschau(sys.argv[2], sys.argv[3:] or list(SPUREN))
    else:
        os.makedirs(ZIEL, exist_ok=True); benutzt = set(); summe = 0
        for n, f in SPUREN.items():
            teile = f(); benutzt |= set(teile)
            summe += spur_i3d(n, teile, os.path.join(ZIEL, 'spur_%s.i3d' % n))
            print(n, sum(len(t[3]) for t in teile.values()), 'Dreiecke')
        for n in sorted(benutzt):
            bild = kachel(TEX[n], 128); dds(os.path.join(ZIEL, 'tex_spur_%s.dds' % n), bild)
            if ART[n][1]: dds(os.path.join(ZIEL, 'tex_spur_%s_n.dds' % n), normale(bild))
        print('i3d zusammen %.1f MB' % (summe / 1e6))
