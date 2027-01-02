# schleife.py - die rote Schleife, die nach der Uebergabe auf der Haube liegt. Form und Oberflaeche sind gerechnet.
# Schreibt modelle/schleife.i3d und modelle/schleife_d.dds. Ursprung: Mitte des Knotens, y = 0 liegt auf dem Blech,
# x quer, z nach vorn. Breite rund 0,6 m.
# Aufruf: C:\GameServer\tools\venv-karten\Scripts\python.exe werkzeug\schleife.py [vorschau <bild.png>]
import io, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw

HIER = os.path.dirname(os.path.abspath(__file__))
MODELLE = os.path.join(HIER, '..', 'modelle')


def band(pfad, breite, n=40, quer=6, woelbung=0.012):
    """Flaches Band entlang pfad(t) (t 0..1), Breite breite(t) quer zur Laufrichtung (Achse z), beidseitig"""
    t = np.linspace(0, 1, n + 1)
    mitte = np.array([pfad(a) for a in t])
    lauf = np.gradient(mitte, axis=0)
    lauf /= np.linalg.norm(lauf, axis=1, keepdims=True)
    seite = np.cross(lauf, (0.0, 1.0, 0.0))
    schlecht = np.linalg.norm(seite, axis=1) < 0.3
    seite[schlecht] = (0.0, 0.0, 1.0)
    seite = np.where((seite[:, 2:3] < 0), -seite, seite)
    seite /= np.linalg.norm(seite, axis=1, keepdims=True)
    norm = np.cross(seite, lauf)
    norm /= np.linalg.norm(norm, axis=1, keepdims=True)
    V, UV, N = [], [], []
    for i in range(n + 1):
        b = breite(t[i])
        for j in range(quer + 1):
            q = j / quer - 0.5
            V.append(mitte[i] + seite[i] * q * b + norm[i] * woelbung * (0.25 - q * q) * 4)
            N.append(norm[i])
            UV.append((j / quer, t[i] * 2))
    F = []
    z = quer + 1
    for i in range(n):
        for j in range(quer):
            p = i * z + j
            F += [(p, p + z, p + z + 1), (p, p + z + 1, p + 1)]
    return beidseitig(np.array(V), np.array(N), np.array(UV), np.array(F))


def beidseitig(V, N, UV, F):
    # Richtung der Dreiecke an die Normalen angleichen, dann die Rueckseite dazu (1,5 mm darunter)
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    falsch = (n * N[F].sum(1)).sum(1) < 0
    F = np.where(falsch[:, None], F[:, ::-1], F)
    return (np.concatenate([V, V - N * 0.0015]), np.concatenate([N, -N]), np.concatenate([UV, UV]),
            np.concatenate([F, F[:, ::-1] + len(V)]))


def knoten():
    nu, nv = 20, 14
    u, v = np.meshgrid(np.linspace(0, 2 * np.pi, nu + 1), np.linspace(-np.pi / 2, np.pi / 2, nv + 1))
    u, v = u.ravel(), v.ravel()
    r = np.array((0.055, 0.038, 0.060))
    d = np.stack([np.cos(v) * np.sin(u), np.sin(v), np.cos(v) * np.cos(u)], 1)
    V = d * r + (0, 0.050, 0)
    N = d / r
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    UV = np.stack([0.3 + 0.4 * u / (2 * np.pi), v / np.pi + 0.5], 1)        # nur der rote Teil des Stoffs
    F = []
    z = nu + 1
    for j in range(nv):
        for i in range(nu):
            p = j * z + i
            F += [(p, p + 1, p + z + 1), (p, p + z + 1, p + z)]
    F = np.array(F)
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    F = np.where(((n * N[F].sum(1)).sum(1) < 0)[:, None], F[:, ::-1], F)
    return V, N, UV, F


def schlaufe(s):
    """Schlaufe nach links (s=-1) oder rechts (s=1): ein Tropfen, der sich aus dem Knoten hebt"""
    def pfad(t):
        w = 2 * np.pi * t
        aus = (1 - np.cos(w)) / 2                    # 0 am Knoten, 1 ganz aussen
        hoch = 0.045 + 0.095 * np.sin(w) * np.sqrt(aus) + 0.050 * aus
        return (s * 0.285 * aus, hoch, -0.015 * aus + 0.012 * np.sin(w))
    return band(pfad, lambda t: 0.055 + 0.105 * (1 - np.cos(2 * np.pi * t)) / 2, n=56, woelbung=0.014)


def ende(s):
    """ein Bandende: laeuft flach nach hinten aussen, mit Welle und Kerbe"""
    def pfad(t):
        return (s * (0.015 + 0.20 * t + 0.015 * np.sin(2.2 * np.pi * t)),
                0.040 * (1 - t) ** 2 + 0.010 + 0.014 * np.sin(2 * np.pi * t) ** 2,
                -0.02 - 0.31 * t)
    V, N, UV, F = band(pfad, lambda t: 0.060 + 0.045 * t, n=24, quer=8, woelbung=0.008)
    # Kerbe: die letzten Reihen in der Mitte zurueckziehen
    richtung = np.array(pfad(1.0)) - np.array(pfad(0.9))
    richtung /= np.linalg.norm(richtung)
    t = UV[:, 1] / 2
    q = np.abs(UV[:, 0] - 0.5) * 2
    zug = np.clip((t - 0.75) / 0.25, 0, 1) * (1 - q) * 0.075
    return V - richtung * zug[:, None], N, UV, F


def plus(*teile):
    V, N, UV, F, n = [], [], [], [], 0
    for v, nn, uv, f in teile:
        V.append(v)
        N.append(nn)
        UV.append(uv)
        F.append(f + n)
        n += len(v)
    return np.concatenate(V), np.concatenate(N), np.concatenate(UV), np.concatenate(F)


def stoff():
    """roter Stoff mit feinem Glanzstreifen an den Raendern"""
    n = 128
    y, x = np.mgrid[0:n, 0:n] / n
    rot = np.array((0.72, 0.045, 0.055))
    c = np.ones((n, n, 3)) * rot
    rand = np.clip((np.abs(x - 0.5) - 0.36) / 0.05, 0, 1) * np.clip((0.46 - np.abs(x - 0.5)) / 0.04, 0, 1)
    c = c * (1 - rand[..., None]) + np.array((0.92, 0.70, 0.30)) * rand[..., None]
    web = 0.94 + 0.06 * np.sin(x * n * np.pi / 2) * np.sin(y * n * np.pi / 2)
    licht = 0.88 + 0.20 * np.exp(-((x - 0.38) / 0.16) ** 2)
    return np.clip(c * (web * licht)[..., None], 0, 1)


def dds(pfad, bild):
    im = Image.fromarray((bild * 255 + 0.5).astype(np.uint8)).convert('RGBA')
    b, h = im.size
    teile = []
    stufen = 1 + int(np.log2(max(b, h)))
    for s in range(stufen):
        w = im if s == 0 else im.resize((max(b >> s, 4), max(h >> s, 4)), Image.BOX)
        o = io.BytesIO()
        w.save(o, 'DDS', pixel_format='DXT1')
        teile.append(o.getvalue()[128:])
    k = b'DDS ' + struct.pack('<7I', 124, 0x1 | 0x2 | 0x4 | 0x1000 | 0x80000 | 0x20000, h, b,
                              ((b + 3) // 4) * ((h + 3) // 4) * 8, 0, stufen) + b'\0' * 44
    k += struct.pack('<2I', 32, 0x4) + b'DXT1' + struct.pack('<5I', 0, 0, 0, 0, 0)
    k += struct.pack('<I', 0x1000 | 0x400008) + struct.pack('<4I', 0, 0, 0, 0)
    open(pfad, 'wb').write(k + b''.join(teile))


def form_xml(name, nr, V, N, UV, F):
    z = lambda a, n=5: ' '.join(('%.' + str(n) + 'f') % x for x in a)
    c = (V.min(0) + V.max(0)) / 2
    r = np.linalg.norm(V - c, axis=1).max()
    o = ['    <IndexedTriangleSet name="%s" shapeId="%d" isOptimized="false" bvCenter="%s" bvRadius="%.5f">'
         % (name, nr, z(c), r)]
    o.append('      <Vertices count="%d" normal="true" uv0="true">' % len(V))
    o += ['        <v p="%s" n="%s" t0="%s"/>' % (z(V[i]), z(N[i], 4), z((UV[i, 0], 1 - UV[i, 1]))) for i in range(len(V))]
    o += ['      </Vertices>', '      <Triangles count="%d">' % len(F)]
    o += ['        <t vi="%d %d %d"/>' % tuple(f) for f in F]
    o += ['      </Triangles>', '      <Subsets count="1">',
          '        <Subset firstVertex="0" numVertices="%d" firstIndex="0" numIndices="%d"/>' % (len(V), 3 * len(F)),
          '      </Subsets>', '    </IndexedTriangleSet>']
    return '\n'.join(o)


def formen():
    return dict(schlaufen=plus(schlaufe(-1), schlaufe(1)), enden=plus(ende(-1), ende(1)), knoten=knoten())


def schreibe():
    teile = formen()
    o = ['<?xml version="1.0" encoding="iso-8859-1"?>', '',
         '<i3D name="schleife.i3d" version="1.6" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
         'xsi:noNamespaceSchemaLocation="http://i3d.giants.ch/schema/i3d-1.6.xsd">',
         '  <Asset>', '    <Export program="FS25_Hofwirtschaft/werkzeug" version="1.0"/>', '  </Asset>', '',
         '  <Files>', '    <File fileId="1" filename="schleife_d.dds"/>', '  </Files>', '',
         '  <Materials>',
         '    <Material name="stoff" materialId="1" diffuseColor="1 1 1 1" specularColor="0.45 1 0">',
         '      <Texture fileId="1"/>', '    </Material>', '  </Materials>', '', '  <Shapes>']
    o += [form_xml(name, i + 1, *t) for i, (name, t) in enumerate(teile.items())]
    o += ['  </Shapes>', '', '  <Dynamics>', '  </Dynamics>', '', '  <Scene>',
          '    <TransformGroup name="schleife" clipDistance="150" nodeId="1">']
    o += ['      <Shape name="%s" shapeId="%d" nodeId="%d" castsShadows="true" receiveShadows="true" materialIds="1"/>'
          % (name, i + 1, 2 + i) for i, name in enumerate(teile)]
    o += ['    </TransformGroup>', '  </Scene>', '', '</i3D>', '']
    open(os.path.join(MODELLE, 'schleife.i3d'), 'w', encoding='iso-8859-1', newline='\n').write('\n'.join(o))
    dds(os.path.join(MODELLE, 'schleife_d.dds'), stoff())
    print(sum(len(t[3]) for t in teile.values()), 'Dreiecke')


def vorschau(ziel):
    """zwei Ansichten (schraeg von vorn, von oben) mit einfachem Maleralgorithmus"""
    tex = stoff()
    alle = plus(*formen().values())
    V, N, UV, F = alle
    gross = Image.new('RGB', (1200, 500), (70, 120, 80))
    for nr, von in enumerate(((0.55, 0.65, 0.85), (0.001, 1.25, -0.16))):
        von = np.array(von)
        auf = np.array((0, 0.03, -0.08))
        v = auf - von
        v /= np.linalg.norm(v)
        r = np.cross(v, (0, 1, 0))
        r /= np.linalg.norm(r)
        o = np.cross(r, v)
        K = (V - von) @ np.stack([r, o, v]).T
        f = 500 / 2 / np.tan(np.radians(32) / 2)
        xy = np.stack([300 + K[:, 0] * f / K[:, 2], 250 - K[:, 1] * f / K[:, 2]], 1) * 2
        im = Image.new('RGB', (1200, 1000), (70, 120, 80))
        d = ImageDraw.Draw(im)
        licht = np.array((0.4, 0.85, 0.35))
        licht /= np.linalg.norm(licht)
        for t in sorted(F, key=lambda t: -K[t, 2].mean()):
            n = np.cross(V[t[1]] - V[t[0]], V[t[2]] - V[t[0]])
            if n @ (von - V[t[0]]) <= 0:
                continue
            uv = UV[t].mean(0) % 1
            c = tex[int(uv[1] * 127), int(uv[0] * 127)]
            hell = 0.45 + 0.65 * max(0, N[t].mean(0) @ licht)
            d.polygon([tuple(xy[i]) for i in t], fill=tuple((np.clip(c * hell, 0, 1) * 255).astype(int)))
        gross.paste(im.resize((600, 500), Image.LANCZOS), (nr * 600, 0))
    gross.save(ziel)


if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == 'vorschau':
        vorschau(sys.argv[2])
    else:
        schreibe()
