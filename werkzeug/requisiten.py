# requisiten.py - das Beiwerk um die Maschine im Werkstatthof (JPRequisiten.lua). Form und Oberflaeche sind gerechnet.
# Schreibt modelle/req_<name>.i3d und modelle/tex_req_*.dds (Textform-i3d, keine Kollision, nichts zum Kaufen).
# Vorn ist +z, der Nullpunkt liegt auf dem Boden.
# Aufruf: venv-karten python requisiten.py                       alles schreiben
#         venv-karten python requisiten.py vorschau <bild.png>   Teile und alle Stufen mit einem Platzhalter-Schlepper
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from spuren import *

# ------------------------------------------------------------------ Oberflaechen: ruhig, mit Gebrauchsspuren

def korn(X, Y, fx, fy, saat):
    return rauschen(np.stack([X.ravel() * fx, Y.ravel() * fy, X.ravel() * 0], 1), 1, saat).reshape(X.shape)

def lack(farbe, saat, schmutz=0.35, kratz=1.0, rost=0.0):
    """Lack mit Wolken, Schmutz von unten, feinen Kratzern und abgestossenen Stellen"""
    c0 = rgb(farbe)
    def f(X, Y):
        c = c0 * (0.94 + 0.12 * per(X, Y, 6, saat, 3))[..., None]
        c = misch(c, rgb('4a4034'), schmutz * stufe(per(X, Y, 9, saat + 3, 3), 0.48, 0.80))
        k = stufe(korn(X, Y, 90, 5, saat + 7), 0.80, 0.92) * stufe(per(X, Y, 5, saat + 9), 0.45, 0.65)
        c = misch(c, np.minimum(c0 * 1.5 + 0.12, 1), 0.55 * kratz * k)
        ab = stufe(per(X, Y, 22, saat + 11, 3), 0.69, 0.74)
        c = misch(c, rgb('6a4a32') if rost else rgb('6d7074'), ab * (0.75 if kratz else 0.0))
        if rost: c = misch(c, rgb('7a4322'), rost * stufe(per(X, Y, 7, saat + 13, 3), 0.55, 0.75))
        return c
    return f

def r_holz(X, Y):
    j = np.sin((Y * 11 + 2.2 * per(X, Y, 5, 61)) * 2 * np.pi) * 0.5 + 0.5; f = korn(X, Y, 8, 130, 62)
    c = misch(rgb('8a6a44'), rgb('c4a171'), 0.45 * j + 0.40 * f + 0.15 * per(X, Y, 3, 63))
    return misch(c, rgb('6a6258'), 0.45 * stufe(per(X, Y, 6, 64, 3), 0.52, 0.78))

def r_blech(X, Y):
    b = per(X, Y, 11, 71, 3); c = misch(rgb('8b9298'), rgb('b9c0c6'), stufe(b, 0.35, 0.68))
    c = misch(c, rgb('6a5c4c'), 0.5 * stufe(per(X, Y, 5, 73, 3), 0.55, 0.78))
    return c * (0.95 + 0.1 * korn(X, Y, 4, 160, 74))[..., None]

def r_stahl(X, Y):
    c = misch(rgb('4b4e53'), rgb('888d93'), 0.6 * per(X, Y, 8, 81, 3) + 0.4 * korn(X, Y, 3, 180, 82))
    return misch(c, rgb('5a4232'), 0.6 * stufe(per(X, Y, 10, 83, 3), 0.62, 0.78))

def r_plane(X, Y):
    c = rgb('4f6470') * (0.9 + 0.2 * per(X, Y, 5, 91, 3))[..., None]
    gewebe = (np.sin(X * 2 * np.pi * 64) * np.sin(Y * 2 * np.pi * 64)) * 0.035
    c = c * (1 + gewebe)[..., None]
    c = misch(c, rgb('a8a294'), 0.55 * stufe(per(X, Y, 7, 93, 3), 0.55, 0.80))       # Staub
    return misch(c, rgb('3a3630'), 0.35 * stufe(per(X, Y, 14, 95, 3), 0.64, 0.80))

def r_oel(X, Y):
    return misch(rgb('15100a'), rgb('4a3112'), stufe(per(X, Y, 4, 97, 3), 0.40, 0.75))

def r_wasser(X, Y):
    return misch(rgb('46606a'), rgb('8aa4a8'), stufe(per(X, Y, 5, 98, 3), 0.40, 0.70))

def r_lappen(X, Y):
    c = rgb('d8cfc0') * np.ones(X.shape + (1,))
    rot = (((X * 8) % 1 < 0.22) | ((Y * 8) % 1 < 0.22)); c = misch(c, rgb('a8382c'), rot * 0.85)
    return misch(c, rgb('4a4034'), 0.6 * stufe(per(X, Y, 6, 99, 3), 0.50, 0.75))

def r_papier(X, Y):
    c = rgb('e6dcc2') * (0.96 + 0.08 * per(X, Y, 10, 101))[..., None]
    return misch(c, rgb('8a7a60'), 0.5 * stufe(per(X, Y, 5, 103, 3), 0.58, 0.80))

RTEX = dict(rot=lack('9e2b22', 11), gelb=lack('d09a24', 21, 0.40, 1.0, 0.25), gruen=lack('46583a', 31, 0.45),
            blau=lack('2e5c86', 41, 0.20, 0.6), holz=r_holz, blech=r_blech, stahl=r_stahl, plane=r_plane, oel=r_oel,
            wasser=r_wasser, lappen=r_lappen, papier=r_papier, dunkel=flach('1c1a18', .12, 12, 105))
# (Glanz, Relief)
RART = dict(rot=('0.45 1 0', True), gelb=('0.35 1 0', True), gruen=('0.35 1 0', True), blau=('0.5 1 0', True),
            holz=('0.08 1 0', True), blech=('0.65 1 0.35', False), stahl=('0.55 1 0.3', False), plane=('0.22 1 0', True),
            oel=('0.9 1 0.2', False), wasser=('0.9 1 0.2', False), lappen=('0.05 1 0', True), papier=('0.1 1 0', False),
            dunkel=('0.25 1 0', False))

# ------------------------------------------------------------------ Formen

def kegel(r0, r1, h, x=0, y=0, z=0, n=24, innen=False, k=2.0):
    """Mantel von Radius r0 (unten) nach r1 (oben), ohne Deckel"""
    m = fl(n, 2, lambda u, v: ((r0 + (r1 - r0) * v) * np.sin(2 * np.pi * u), h * v, (r0 + (r1 - r0) * v) * np.cos(2 * np.pi * u)))
    m = (m[0], m[1], m[2] * (2 * np.pi * max(r0, r1) * k, h * k), m[3])
    if (m[0][:, [0, 2]] * m[1][:, [0, 2]]).sum() < 0: m = wende(m)
    if innen: m = wende(m)
    return setz(m, x, y, z)

def flaeche(r, x, y, z, n=24, k=2.0, rz=None):
    t = scheibe(r, n, k, rz); V, N, UV, F = t
    nn = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    if nn[:, 1].sum() < 0: F = F[:, ::-1]
    return setz((V, N, UV, F), x, y, z)

def kreis(r, y, x=0, z=0, n=33):
    w = np.linspace(0, 2 * np.pi, n); return np.stack([x + r * np.sin(w), np.full(n, y), z + r * np.cos(w)], 1)

def von_nach(a, b, dick):
    """Vierkantstab von a nach b"""
    a, b = np.array(a, float), np.array(b, float); d = b - a; l = np.linalg.norm(d); d /= l
    m = box(dick, l, dick, 0, 0, 0, dick * 0.18, None, 2.0)
    h = np.array((1.0, 0, 0)) if abs(d[0]) < 0.9 else np.array((0, 0, 1.0))
    s = np.cross(h, d); s /= np.linalg.norm(s); t = np.cross(s, d); R = np.stack([s, d, t], 1)
    if np.linalg.det(R) < 0: R[:, 2] = -R[:, 2]
    return m[0] @ R.T + a, m[1] @ R.T, m[2], m[3]

def maul(x, y, z, dreh, laenge=0.24, liegt=True):
    """ein Maulschluessel, flach liegend"""
    t = [('stahl', box(laenge, 0.008, 0.022, 0, 0, 0, 0.003, None, 3.0))]
    for s, r in ((1, 0.030), (-1, 0.023)):
        cx = s * (laenge / 2 + r * 0.5)
        bogen = [(cx + r * np.cos(a), 0.005, r * np.sin(a)) for a in np.linspace(0.65, 2 * np.pi - 0.65, 16)]
        if s < 0: bogen = [(2 * cx - p[0], p[1], p[2]) for p in bogen]
        t.append(('stahl', schlauch(bogen, 0.0075, 8)))
    return [(tex, setz(f, x, y, z, (0, dreh, 0))) for tex, f in t]

# ------------------------------------------------------------------ die Teile

def bock():
    """Unterstellbock, 0,75 m hoch: Kreuzfuss, vier Streben, Rohr mit Zahnstange, Bolzen, Gabelsattel"""
    t = []
    for sx, sz in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        fuss = (sx * 0.165, 0.018, sz * 0.165)
        t.append(('gelb', von_nach(fuss, (sx * 0.030, 0.40, sz * 0.030), 0.032)))
        t.append(('dunkel', box(0.075, 0.014, 0.075, fuss[0], 0, fuss[2], 0.004)))
    for a, b in (((1, 1), (1, -1)), ((1, -1), (-1, -1)), ((-1, -1), (-1, 1)), ((-1, 1), (1, 1))):
        t.append(('gelb', von_nach((a[0] * 0.125, 0.135, a[1] * 0.125), (b[0] * 0.125, 0.135, b[1] * 0.125), 0.018)))
    t += [('gelb', box(0.088, 0.34, 0.088, 0, 0.26, 0, 0.012, None, 2.5)), ('stahl', box(0.056, 0.17, 0.056, 0, 0.56, 0, 0.006, None, 3.0))]
    for i in range(4): t.append(('stahl', box(0.014, 0.020, 0.020, 0.032, 0.605 + i * 0.030, 0, 0.003)))
    t += [('dunkel', walze(0.012, 0.15, 0.075, 0.50, 0, (0, 0, 90), 10)), ('stahl', ring(0.022, 0.005, -0.098, 0.50, 0, 0, 1, 18)),
          ('stahl', box(0.130, 0.022, 0.082, 0, 0.72, 0, 0.005, None, 3.0))]
    for s in (-1, 1): t.append(('stahl', box(0.024, 0.030, 0.082, s * 0.055, 0.735, 0, 0.005, None, 3.0)))
    return satz(*t)

def werkzeug():
    """offene rote Werkzeugkiste mit Einsatz, davor zwei Schluessel und ein Hammer"""
    b, h, d, w = 0.56, 0.20, 0.26, 0.012
    t = [('dunkel', box(b - 0.02, 0.022, d - 0.02, 0, 0.0, 0, 0.004))]
    t += [('rot', box(b, h, w, 0, 0.012, s * (d / 2 - w / 2), 0.004, None, 2.0)) for s in (-1, 1)]
    t += [('rot', box(w, h, d - w, s * (b / 2 - w / 2), 0.012, 0, 0.004, None, 2.0)) for s in (-1, 1)]
    t += [('stahl', box(b + 0.008, 0.012, 0.018, 0, h + 0.004, s * (d / 2 - w / 2), 0.004, None, 2.0)) for s in (-1, 1)]
    t.append(('dunkel', box(b - 0.04, 0.012, d - 0.04, 0, 0.12, 0, 0.003)))
    # Deckel nach hinten offen
    def deckel(f): return setz(setz(f, 0, 0, d / 2), 0, h + 0.014, -d / 2, (-105, 0, 0))
    t += [('rot', deckel(box(b, 0.045, d, 0, 0, 0, 0.012, None, 2.0))), ('stahl', deckel(box(b * 0.9, 0.006, d * 0.82, 0, -0.005, 0, 0.002, None, 2.0)))]
    for s in (-1, 1):
        t += [('stahl', box(0.05, 0.055, 0.012, s * 0.17, h - 0.06, d / 2 + 0.006, 0.003, None, 3.0)),
              ('dunkel', walze(0.010, 0.06, s * 0.17 + 0.03, h - 0.005, d / 2 + 0.008, (0, 0, 90), 8))]
        t.append(('stahl', schlauch([(s * (b / 2 + 0.004), 0.15, -0.055), (s * (b / 2 + 0.034), 0.15, -0.045), (s * (b / 2 + 0.034), 0.15, 0.045), (s * (b / 2 + 0.004), 0.15, 0.055)], 0.009, 8)))
    # im Einsatz
    for i, (x, l) in enumerate(((-0.17, 0.15), (-0.11, 0.17), (-0.05, 0.19))): t += maul(x, 0.133, 0.0, 88 + i * 3, l)
    for i in range(4):
        t += [('gelb' if i % 2 else 'blau', walze(0.017, 0.085, 0.05 + i * 0.048, 0.150, 0.075, (-90, 0, 0), 12)),
              ('stahl', walze(0.005, 0.105, 0.05 + i * 0.048, 0.150, -0.010, (-90, 0, 0), 8))]
    # daneben auf dem Boden
    t += maul(-0.15, 0.002, d / 2 + 0.11, 14, 0.24) + maul(0.04, 0.002, d / 2 + 0.16, -22, 0.19)
    t += [('holz', walze(0.017, 0.30, 0.36, 0.019, d / 2 + 0.10, (90, -62, 0), 12)), ('stahl', box(0.052, 0.050, 0.13, 0.365, 0.002, d / 2 + 0.10, 0.012, (0, -62, 0), 3.0))]
    return satz(*t)

def zahnrad(x, y, z, r, dicke, zaehne, dreh=(0, 0, 0)):
    t = [('stahl', walze(r, dicke, 0, 0, 0, None, 28)), ('dunkel', walze(r * 0.32, dicke + 0.012, 0, -0.003, 0, None, 16)),
         ('stahl', walze(r * 0.20, dicke + 0.022, 0, -0.005, 0, None, 12))]
    for i in range(zaehne):
        a = 360.0 * i / zaehne
        t.append(('stahl', setz(box(r * 0.20, dicke * 0.9, r * 0.26, 0, dicke * 0.05, r * 1.07, 0.003), 0, 0, 0, (0, a, 0))))
    return [(tex, setz(f, x, y, z, dreh)) for tex, f in t]

def kiste():
    """offene Holzkiste mit Teilen: Zahnraeder, ein Rohr, Schlauch, Deckel lehnt daran"""
    b, h, d = 0.62, 0.34, 0.44; t = []
    for sx in (-1, 1):
        for sz in (-1, 1): t.append(('holz', box(0.050, h, 0.050, sx * (b / 2 - 0.027), 0, sz * (d / 2 - 0.027), 0.006, None, 2.0)))
    for i in range(3):
        y = 0.018 + i * 0.108
        for s in (-1, 1):
            t.append(('holz', box(b, 0.092, 0.018, 0, y, s * d / 2, 0.005, None, 1.8)))
            t.append(('holz', box(0.018, 0.092, d - 0.02, s * b / 2, y, 0, 0.005, None, 1.8)))
            for sx in (-1, 1): t.append(('stahl', scheibchen(0.007, sx * (b / 2 - 0.028), y + 0.046, d / 2 + 0.009, 0.004, 8)))
    t.append(('holz', box(b - 0.03, 0.020, d - 0.03, 0, 0.02, 0, 0.004, None, 1.5)))
    for i in range(46):                                   # Holzwolle
        a, c = np.cos(i * 2.39) * 0.24, np.sin(i * 1.73) * 0.15
        t.append(('papier', box(0.13, 0.006, 0.012, a, 0.145 + (i % 5) * 0.010, c, 0.002, (0, i * 47 % 180, (i % 7 - 3) * 5))))
    t.append(('dunkel', box(b - 0.06, 0.12, d - 0.06, 0, 0.04, 0, 0.004)))
    t += zahnrad(-0.14, 0.215, 0.02, 0.105, 0.045, 14, (0, 0, 22)) + zahnrad(0.07, 0.185, -0.08, 0.075, 0.035, 11, (-16, 0, -8))
    t += [('stahl', walze(0.030, 0.36, 0.16, 0.17, 0.05, (0, 0, 24), 14)), ('dunkel', walze(0.040, 0.05, 0.05, 0.40, 0.05, (0, 0, 24), 14)),
          ('dunkel', schlauch([(-0.20, 0.20, -0.12), (-0.06, 0.34, -0.14), (0.10, 0.33, -0.02), (0.20, 0.24, 0.10), (0.26, 0.26, 0.14)], 0.019, 10)),
          ('rot', box(0.12, 0.075, 0.095, 0.17, 0.19, -0.09, 0.012, (6, 28, 4), 3.0))]
    t += [('papier', box(0.20, 0.11, 0.004, -0.06, 0.13, d / 2 + 0.012, 0.001))]
    for i, l in enumerate((0.15, 0.12, 0.09)): t.append(('dunkel', box(l, 0.010, 0.003, -0.06, 0.20 - i * 0.026, d / 2 + 0.015, 0.001)))
    # Deckel lehnt aussen an der Seite
    for i in range(3): t.append(('holz', setz(box(0.018, 0.52, 0.125, 0, 0, -0.135 + i * 0.135, 0.005, None, 1.8), b / 2 + 0.135, 0, 0, (0, 0, 13))))
    for y in (0.08, 0.40): t.append(('holz', setz(box(0.018, 0.055, 0.40, 0.018, y, 0, 0.004, None, 1.8), b / 2 + 0.135, 0, 0, (0, 0, 13))))
    return satz(*t)

def kanister():
    """gruener Oelkanister mit Griff, daneben eine kleine Kanne"""
    t = [('gruen', box(0.17, 0.40, 0.34, 0, 0, 0, 0.035, None, 1.6))]
    for s in (-1, 1):                                     # gepraegtes Kreuz auf beiden Seiten
        for a in (-1, 1): t.append(('gruen', setz(setz(box(0.007, 0.36, 0.024, 0, -0.18, 0, 0.002, None, 2.0), 0, 0, 0, (a * 38, 0, 0)), s * 0.087, 0.20, 0)))
    for z in (-0.06, 0.0, 0.06): t.append(('gruen', box(0.035, 0.055, 0.024, 0, 0.395, z, 0.006)))
    t += [('gruen', box(0.040, 0.026, 0.19, 0, 0.445, 0.0, 0.010, None, 2.0)), ('stahl', walze(0.030, 0.045, 0, 0.40, 0.125, None, 16)),
          ('dunkel', walze(0.036, 0.030, 0, 0.440, 0.125, None, 16))]
    # Kanne
    x = 0.24
    t += [('blech', kegel(0.085, 0.085, 0.17, x, 0, 0.06)), ('blech', kegel(0.085, 0.030, 0.06, x, 0.17, 0.06)), ('dunkel', flaeche(0.030, x, 0.23, 0.06)),
          ('blech', flaeche(0.085, x, 0.002, 0.06)), ('blech', schlauch([(x + 0.04, 0.20, 0.06), (x + 0.12, 0.28, 0.06), (x + 0.19, 0.31, 0.06)], 0.009, 8)),
          ('stahl', schlauch(kreis(0.087, 0.15, x, 0.06), 0.005, 6)), ('dunkel', ring(0.055, 0.008, x - 0.085, 0.11, 0.06, 0.5, 1.0, 16))]
    return satz(*t)

def wanne():
    """flache Oelwanne mit dunklem Spiegel und einem Lappen am Rand"""
    t = [('dunkel', kegel(0.30, 0.355, 0.085)), ('dunkel', kegel(0.285, 0.340, 0.078, 0, 0.007, 0, 24, True)), ('dunkel', flaeche(0.30, 0, 0.004, 0)),
         ('stahl', schlauch(kreis(0.352, 0.086, n=49), 0.009, 8)), ('oel', flaeche(0.305, 0, 0.030, 0, 32, 1.4))]
    f = fl(12, 8, lambda u, v: (0.24 + 0.20 * v + 0.012 * np.sin(u * 9), 0.097 - 0.085 * np.clip(v * 2 - 1, 0, 1) + 0.010 * np.sin(u * 14 + v * 5), (u - 0.5) * 0.20))
    t.append(('lappen', beidseitig(f)))
    return satz(*t)

def plane_haufen():
    """die abgerutschte Plane: ein faltiger Haufen"""
    def f(u, v):
        x, z = 2 * u - 1, 2 * v - 1
        rand = np.clip(1 - np.maximum(np.abs(x), np.abs(z)) ** 3, 0, 1) ** 0.7
        falten = 0.55 + 0.30 * np.sin(x * 9 + 2.4 * np.sin(z * 4)) * np.cos(z * 7 + x * 3) + 0.18 * np.sin((x + z) * 17)
        mitte = np.exp(-((x + 0.15) ** 2 * 2.4 + (z - 0.1) ** 2 * 3.0))
        y = rand * (0.07 + 0.30 * mitte) * falten + 0.006
        r = 1 + 0.07 * np.sin(x * 5 + z * 3) + 0.04 * np.sin(z * 11)
        return x * 0.80 * r, y, z * 0.62 * r
    t = fl(44, 36, f)
    if t[1][:, 1].mean() < 0: t = wende(t)
    return satz(('plane', (t[0], t[1], t[2] * (2.0, 1.6), t[3])),
                ('stahl', ring(0.018, 0.005, 0.71, 0.018, 0.47, 0, 1, 14)), ('stahl', ring(0.018, 0.005, -0.74, 0.018, 0.40, 0, 1, 14)))

def plane_gefaltet():
    """zusammengelegt: vier weiche Lagen mit Spanngurt"""
    t = []
    for i in range(4):
        def f(u, v, s=1, i=i):
            x, z = 2 * u - 1, 2 * v - 1
            w = np.clip(1 - np.abs(x) ** 8, 0, 1) ** 0.4 * np.clip(1 - np.abs(z) ** 8, 0, 1) ** 0.4
            welle = 0.006 * np.sin(x * 11 + i) * np.cos(z * 8 + i * 2)
            return x * (0.34 - i * 0.008), 0.028 + s * 0.028 * w + welle * w, z * (0.25 - i * 0.006)
        o = fl(20, 16, lambda u, v: f(u, v, 1)); u_ = fl(20, 16, lambda u, v: f(u, v, -1))
        if o[1][:, 1].mean() < 0: o = wende(o)
        if u_[1][:, 1].mean() > 0: u_ = wende(u_)
        for teil in (o, u_):
            t.append(('plane', setz((teil[0], teil[1], teil[2] * (1.4, 1.1), teil[3]), (i % 2) * 0.018 - 0.009, i * 0.048, 0, (0, (i - 1.5) * 2.5, 0))))
    t += [('dunkel', box(0.055, 0.006, 0.52, 0.10, 0.225, 0, 0.002))]
    for s in (-1, 1): t.append(('dunkel', box(0.055, 0.22, 0.006, 0.10, 0.008, s * 0.255, 0.002)))
    t.append(('stahl', box(0.075, 0.016, 0.055, 0.10, 0.228, 0.06, 0.004, None, 3.0)))
    return satz(*t)

def eimer():
    """Zinkeimer mit Wasser, Henkel und Lappen ueber dem Rand, daneben ein Schwamm"""
    r0, r1, h = 0.115, 0.155, 0.28
    t = [('blech', kegel(r0, r1, h)), ('blech', kegel(r0 - 0.007, r1 - 0.007, h - 0.012, 0, 0.012, 0, 24, True)), ('blech', flaeche(r0, 0, 0.004, 0)),
         ('blech', flaeche(r0 - 0.007, 0, 0.013, 0)), ('stahl', schlauch(kreis(r1 - 0.002, h, n=41), 0.007, 8)),
         ('stahl', schlauch(kreis(r0 + 0.012, 0.085), 0.004, 6)), ('wasser', flaeche(0.138, 0, 0.215, 0, 28))]
    w = np.linspace(-np.pi / 2, np.pi / 2, 20)
    bogen = np.stack([r1 * np.sin(w), h + 0.13 * np.cos(w), 0.075 * np.cos(w)], 1)
    t += [('stahl', schlauch(bogen, 0.006, 8)), ('holz', walze(0.014, 0.085, 0.042, h + 0.13, 0.075, (0, 0, 90), 10))]
    for s in (-1, 1): t.append(('stahl', scheibchen(0.016, s * (r1 - 0.004), h - 0.014, 0.004, 0.006, 10)))
    def tuch(u, v):
        a = (u - 0.5) * 1.1 + 2.5
        aussen = np.clip((v - 0.45) / 0.55, 0, 1); innen = np.clip((0.45 - v) / 0.45, 0, 1)
        r = r1 - 0.012 * np.clip((0.45 - v) * 20, -1.6, 1) + 0.006 * np.sin(u * 13) * aussen
        y = h + 0.012 - 0.13 * aussen - 0.06 * innen
        return r * np.sin(a), y, r * np.cos(a)
    t.append(('lappen', beidseitig(fl(16, 12, tuch))))
    t += [('gelb', box(0.13, 0.060, 0.085, 0.27, 0.0, 0.05, 0.022, (0, 24, 0), 2.0))]
    return satz(*t)

def lack_dose():
    """offene Lackdose, Deckel daneben, Pinsel quer darauf"""
    r, h = 0.095, 0.19
    t = [('blech', kegel(r, r, h)), ('blech', flaeche(r, 0, 0.003, 0)), ('blau', flaeche(r - 0.006, 0, h - 0.028, 0, 28)),
         ('blech', kegel(r - 0.006, r - 0.006, 0.030, 0, h - 0.028, 0, 24, True)), ('stahl', schlauch(kreis(r, h, n=41), 0.006, 8)),
         ('stahl', schlauch(kreis(r + 0.002, 0.020), 0.004, 6)), ('papier', kegel(r + 0.0015, r + 0.0015, 0.095, 0, 0.045, 0)),
         ('blau', kegel(r + 0.0025, r + 0.0025, 0.024, 0, 0.082, 0))]
    # ein Lacklaeufer am Rand
    t.append(('blau', schlauch([(0.03, h + 0.004, r - 0.008), (0.032, h - 0.01, r + 0.006), (0.034, h - 0.065, r + 0.004)], 0.008, 8)))
    # Deckel
    t += [('blech', walze(r + 0.004, 0.012, 0.23, 0.0, 0.07, None, 24)), ('blau', flaeche(r - 0.02, 0.23, 0.0135, 0.07, 24))]
    # Pinsel quer ueber der Dose
    t += [('holz', box(0.20, 0.016, 0.028, 0.095, h + 0.008, -0.01, 0.006, (0, 12, 0), 3.0)), ('stahl', box(0.045, 0.022, 0.052, -0.022, h + 0.005, 0.015, 0.004, (0, 12, 0), 3.0)),
          ('dunkel', box(0.040, 0.014, 0.050, -0.062, h + 0.009, 0.023, 0.004, (0, 12, 0))), ('blau', box(0.028, 0.015, 0.052, -0.092, h + 0.008, 0.029, 0.006, (0, 12, 0)))]
    return satz(*t)

TEILE = dict(bock=bock, werkzeug=werkzeug, kiste=kiste, kanister=kanister, wanne=wanne, plane_haufen=plane_haufen,
             plane_gefaltet=plane_gefaltet, eimer=eimer, lack=lack_dose)

# ------------------------------------------------------------------ Ausgabe

def req_i3d(name, teile, ziel):
    tex = sorted(teile); formen = [form_xml(t, i + 1, *teile[t], tangente=True) for i, t in enumerate(tex)]
    dat, mat, nr = [], [], 1
    for i, t in enumerate(tex):
        glanz, relief = RART[t]
        dat.append('    <File fileId="%d" filename="tex_req_%s.dds"/>' % (nr, t)); a = nr; nr += 1; b = None
        if relief: dat.append('    <File fileId="%d" filename="tex_req_%s_n.dds"/>' % (nr, t)); b = nr; nr += 1
        mat.append('    <Material name="%s" materialId="%d" diffuseColor="1 1 1 1" specularColor="%s">\n      <Texture fileId="%d"/>\n%s    </Material>'
                   % (t, i + 1, glanz, a, '      <Normalmap fileId="%d"/>\n' % b if b else ''))
    o = KOPF % ('req_' + name) + '\n  <Files>\n' + '\n'.join(dat) + '\n  </Files>\n\n  <Materials>\n' + '\n'.join(mat) + '\n  </Materials>\n\n  <Shapes>\n'
    o += '\n'.join(formen) + '\n  </Shapes>\n\n  <Dynamics>\n  </Dynamics>\n\n  <Scene>\n    <TransformGroup name="req_%s" clipDistance="120" nodeId="1">\n' % name
    o += ''.join('      <Shape name="%s" shapeId="%d" nodeId="%d" castsShadows="true" receiveShadows="true" clipDistance="120" materialIds="%d"/>\n' % (t, i + 1, i + 2, i + 1) for i, t in enumerate(tex))
    o += '    </TransformGroup>\n  </Scene>\n\n</i3D>\n'
    open(ziel, 'w', encoding='iso-8859-1', newline='\n').write(o)
    return len(o)

# ------------------------------------------------------------------ Vorschau

# wie R.STUFEN, R.PLANE in JPRequisiten.lua (nur fuers Bild; halbe Breite 1,2, halbe Laenge 2,5, Person auf -x)
B_, L_ = 1.2, 2.5
PLATZ = [('werkzeug', 0, 5, (0.15, 0), (1, 0.60), 270), ('kiste', 1, 4, (-0.45, 0), (1, 0.75), 18),
         ('kanister', 2, 4, (-0.45, -0.75), (1, 0.45), 325), ('wanne', 2, 3, (0.35, 0), (0, 0), 4),
         ('eimer', 5, 5, (0.65, 0), (1, 0.45), 30), ('lack', 5, 5, (-0.15, 0), (1, 0.40), 345)]

def stufen_szene(s):
    """Liste (name, x, z, dreh) einer Stufe"""
    out = []
    def leg(n, vorn, seite, dreh): out.append((n, seite[0] * B_ + seite[1], vorn[0] * L_ + vorn[1], dreh))
    for n, a, b, vorn, seite, dreh in PLATZ:
        if a <= s <= b: leg(n, vorn, seite, dreh)
    if s == 0: leg('plane_haufen', (1, 0.75), (0, 0.35), 12)
    elif s <= 2: leg('plane_gefaltet', (0.75, 0.25), (1, 0.80), 285)
    if s <= 3:
        for sx in (-1, 1): out.append(('bock', sx * 0.52, 1.45, 0))
    return out

def platzhalter(s):
    """grauer Schlepper-Umriss und eine Figur, nur damit man die Plaetze sieht"""
    t = [box(1.0, 0.55, 3.2, 0, 0.75, 0.2, 0.06), box(0.85, 0.5, 1.2, 0, 1.3, 1.1, 0.08), box(1.5, 1.25, 1.35, 0, 1.3, -0.75, 0.1)]
    for sx in (-1, 1):
        t.append(walze(0.85, 0.42, sx * 0.95 - (0.21 if sx < 0 else -0.21), 0.85, -1.2, (0, 0, 90 if sx > 0 else -90), 24))
        if s >= 4: t.append(walze(0.52, 0.32, sx * 0.85 - (0.16 if sx < 0 else -0.16), 0.52, 1.45, (0, 0, 90 if sx > 0 else -90), 24))
    figur = [walze(0.18, 0.85, -3.4, 0.0, 1.6), walze(0.24, 0.65, -3.4, 0.85, 1.6), kugel(0.16, 0.18, 0.16, -3.4, 1.68, 1.6)]
    return plus(*t), plus(*figur)

def zeichne(b, teile, T, m=0.25, dx=0.0, dz=0.0, dreh=0.0):
    for t, form in teile.items():
        V, N, U, F = setz(form, dx, 0, dz, (0, dreh, 0)) if dreh or dx or dz else form
        UF = U[F]; UF = UF - np.floor(UF.min(1))[:, None]; F2 = np.arange(len(F) * 3).reshape(-1, 3)
        gross = np.tile(T[t], (4, 4, 1)); UF = np.clip(UF / 4, 0, .9999)
        b.male(V[F].reshape(-1, 3) * m, N[F].reshape(-1, 3), F2, UF.reshape(-1, 2), gross, glanz=0.08 if t in ('blech', 'stahl', 'oel') else 0.02)

def boden(b, schatten=()):
    GX, GY = np.meshgrid(np.arange(b.b), np.arange(b.h))
    d = np.stack([(GX - b.b / 2) / b.f, (b.h / 2 - GY) / b.f, np.ones_like(GX, float)], -1) @ b.achsen
    dy = np.where(d[..., 1] < -1e-4, d[..., 1], -1e-4); t = -b.von[1] / dy; P = b.von + d * t[..., None]
    m = (d[..., 1] < -1e-4) & (t < b.tiefe) & (t > 0)
    c = np.ones((b.h, b.b, 3)) * np.array((0.50, 0.47, 0.42))
    c *= (0.90 + 0.20 * wolke(P.reshape(-1, 3), 22, 3)).reshape(b.h, b.b)[..., None]
    for x, z, rx, rz in schatten:
        e = ((P[..., 0] - x) / rx) ** 2 + ((P[..., 2] - z) / rz) ** 2; c *= (1 - 0.40 * np.exp(-e * 1.5))[..., None]
    b.farbe[m] = np.clip(c, 0, 1)[m]

def vorschau(pfad):
    from PIL import Image, ImageDraw, ImageFont
    T = {n: kachel(f) for n, f in RTEX.items()}
    grau = {'g': np.ones((8, 8, 3)) * (0.46, 0.50, 0.52), 'p': np.ones((8, 8, 3)) * (0.20, 0.28, 0.42)}
    try: schrift = ImageFont.truetype('arial.ttf', 18)
    except Exception: schrift = ImageFont.load_default()
    tmp = pfad + '.tmp.png'
    def fertig(b, titel):
        b.speichern(tmp); bild = Image.open(tmp).copy(); z = ImageDraw.Draw(bild)
        z.rectangle((0, bild.height - 28, bild.width, bild.height), fill=(28, 28, 30)); z.text((10, bild.height - 25), titel, fill=(240, 240, 240), font=schrift)
        return bild
    namen = dict(bock='Unterstellbock', werkzeug='Werkzeugkiste', kiste='Kiste mit Teilen', kanister='Oelkanister', wanne='Oelwanne',
                 plane_haufen='Plane (vor dem Anpacken)', plane_gefaltet='Plane (zusammengelegt)', eimer='Putzeimer', lack='Lackdose')
    einzeln = []
    for n, f in TEILE.items():
        teile = f(); V = np.concatenate([t[0] for t in teile.values()]); lo, hi = V.min(0), V.max(0); mi = (lo + hi) / 2; mi[1] = hi[1] * 0.40
        g = max(hi[0] - lo[0], hi[2] - lo[2], hi[1] * 1.15, 0.45); d = np.array((0.55, 0.62, 1.0)); d /= np.linalg.norm(d)
        b = Bild(400, 340).kamera(mi + d * g * 2.2, mi, 30); zeichne(b, teile, T, 1.0)
        boden(b, [(mi[0], mi[2], (hi[0] - lo[0]) * .55 + .03, (hi[2] - lo[2]) * .55 + .03)])
        einzeln.append(fertig(b, namen[n]))
    szenen = []
    titel = ['Stufe 0: raus aus der Scheune', 'Stufe 1', 'Stufe 2: Motor (Wanne nach dem Anpacken)', 'Stufe 3: Getriebe', 'Stufe 4: Raeder dran', 'Stufe 5: fertig']
    for s in range(6):
        b = Bild(800, 520).kamera(np.array((4.4, 5.4, 8.0)) * 0.25, np.array((-0.4, 0.3, 0.4)) * 0.25, 36)
        schlepper, figur = platzhalter(s)
        zeichne(b, {'g': schlepper}, grau); zeichne(b, {'p': figur}, grau)
        flecken = [(0, 0, 0.30, 0.65)]
        for n, x, z, dreh in stufen_szene(s):
            teile = TEILE[n]()
            if n == 'bock': teile = {t: (f[0] * (1, 0.62 / 0.75, 1), f[1], f[2], f[3]) for t, f in teile.items()}
            zeichne(b, teile, T, 0.25, x, z, dreh)
        boden(b, flecken)
        szenen.append(fertig(b, titel[s] + '   (grau: Platzhalter fuer die Maschine, blau: Henning)'))
    os.remove(tmp)
    B = Image.new('RGB', (1600, 520 * 3 + 340 * 2), (28, 28, 30))
    for i, x in enumerate(szenen): B.paste(x, (i % 2 * 800, i // 2 * 520))
    for i, x in enumerate(einzeln): B.paste(x.resize((320, 272)) , (i % 5 * 320, 1560 + i // 5 * 340))
    B.save(pfad)

if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == 'vorschau':
        vorschau(sys.argv[2])
    else:
        os.makedirs(ZIEL, exist_ok=True); benutzt = set(); summe = 0
        for n, f in TEILE.items():
            teile = f(); benutzt |= set(teile)
            summe += req_i3d(n, teile, os.path.join(ZIEL, 'req_%s.i3d' % n))
            print(n, sum(len(t[3]) for t in teile.values()), 'Dreiecke')
        for n in sorted(benutzt):
            bild = kachel(RTEX[n], 256); dds(os.path.join(ZIEL, 'tex_req_%s.dds' % n), bild)
            if RART[n][1]: dds(os.path.join(ZIEL, 'tex_req_%s_n.dds' % n), normale(bild))
        print('i3d zusammen %.1f MB' % (summe / 1e6))
