# bau.py: Hilfsfunktionen zum Bauen der Spur-Modelle (eigene Kopie aus dem Werkzeug der Hofkatzen):
# Formen, Rauschen, kleiner Vorschau-Zeichner, DDS und i3d-Text.
import numpy as np

def rauschen(p, skala, saat=0):
    """Wertrauschen 0..1"""
    q = np.asarray(p) * skala + 1000.0 + saat * 17.37
    i = np.floor(q).astype(np.int64); f = q - i; f = f * f * (3 - 2 * f)
    def h(a):
        n = (a[:, 0] * 374761393 + a[:, 1] * 668265263 + a[:, 2] * 2147483647 + saat * 1274126177) & 0xffffffff
        n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff
        return ((n ^ (n >> 16)) & 0xffff) / 65535.0
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                out = out + w * h(i + np.array([dx, dy, dz]))
    return out

def wolke(p, skala, saat=0, lagen=3):
    s, a, g = 0, 1.0, 0
    for l in range(lagen): s = s + a * rauschen(p, skala * 2 ** l, saat + l * 7); g += a; a *= 0.5
    return s / g

def stufe(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def misch(a, b, t): return a + (b - a) * np.asarray(t)[..., None]

def drehmatrix(rx, ry, rz):
    """Grad, Reihenfolge wie im Spiel (setRotation): erst z, dann y, dann x um feste Achsen = Rx*Ry*Rz"""
    x, y, z = np.radians([rx, ry, rz]); cx, sx, cy, sy, cz, sz = np.cos(x), np.sin(x), np.cos(y), np.sin(y), np.cos(z), np.sin(z)
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]]); Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]); Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return X @ Y @ Z

class Bild:
    def __init__(self, breite=640, hoehe=480, grund=(0.60, 0.72, 0.52)):
        self.b, self.h = breite, hoehe; self.farbe = np.ones((hoehe, breite, 3)) * np.array(grund); self.tiefe = np.full((hoehe, breite), np.inf)
        g = np.linspace(1.12, 0.86, hoehe)[:, None, None]; self.farbe = np.clip(self.farbe * g, 0, 1)
    def kamera(self, von, auf, winkel=28):
        v = np.asarray(auf, float) - np.asarray(von, float); v /= np.linalg.norm(v); r = np.cross(v, [0, 1, 0]); r /= np.linalg.norm(r); o = np.cross(r, v)
        self.von, self.achsen, self.f = np.asarray(von, float), np.stack([r, o, v]), self.h / 2 / np.tan(np.radians(winkel) / 2)
        return self
    def male(self, V, N, F, UV=None, tex=None, farbe=None, licht=(0.45, 0.85, 0.55), glanz=0.06, leuchten=0.0, relief=None, alpha=None):
        K = (V - self.von) @ self.achsen.T; z = np.maximum(K[:, 2], 1e-3); X = self.b / 2 + K[:, 0] * self.f / z; Y = self.h / 2 - K[:, 1] * self.f / z
        L = np.asarray(licht, float); L /= np.linalg.norm(L); blick = self.von - V; blick /= np.linalg.norm(blick, axis=1, keepdims=True)
        nl = N @ L; hell = 0.40 + 0.18 * np.clip(N[:, 1], -1, 1) + 0.62 * np.clip(nl, 0, 1) + 0.10 * np.clip(-nl, 0, 1)
        halb = L + blick; halb /= np.linalg.norm(halb, axis=1, keepdims=True); gl = glanz * np.clip((N * halb).sum(1), 0, 1) ** 24 * 4
        kante = 0.10 * (1 - np.clip((N * blick).sum(1), 0, 1)) ** 3
        for f in F:
            x, y = X[f], Y[f]; d = (x[1] - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (y[1] - y[0])
            if d >= 0: continue                                       # Rueckseite
            x0, x1, y0, y1 = max(int(x.min()), 0), min(int(x.max()) + 1, self.b - 1), max(int(y.min()), 0), min(int(y.max()) + 1, self.h - 1)
            if x1 < x0 or y1 < y0: continue
            GX, GY = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
            w1 = ((GX - x[0]) * (y[2] - y[0]) - (x[2] - x[0]) * (GY - y[0])) / d; w2 = ((x[1] - x[0]) * (GY - y[0]) - (GX - x[0]) * (y[1] - y[0])) / d; w0 = 1 - w1 - w2
            m = (w0 >= 0) & (w1 >= 0) & (w2 >= 0)
            if not m.any(): continue
            w = np.stack([w0[m], w1[m], w2[m]], 1); t = w @ z[f]; gy, gx = GY[m], GX[m]; n = t < self.tiefe[gy, gx]
            if not n.any(): continue
            w, gy, gx = w[n], gy[n], gx[n]; t = t[n]
            if alpha is not None:
                uv = w @ UV[f]; s = alpha.shape[0]; d2 = alpha[np.clip((uv[:, 1] * s).astype(int), 0, s - 1), np.clip((uv[:, 0] * s).astype(int), 0, s - 1)]
                if not d2.any(): continue
                w, gy, gx, t = w[d2], gy[d2], gx[d2], t[d2]
            self.tiefe[gy, gx] = t
            if tex is not None:
                uv = w @ UV[f]; s = tex.shape[0]; iy, ix = np.clip((uv[:, 1] * s).astype(int), 0, s - 1), np.clip((uv[:, 0] * s).astype(int), 0, s - 1); c = tex[iy, ix, :3]
                if relief is not None: c = c * relief[iy, ix][:, None]
            else: c = np.ones((len(w), 3)) * np.asarray(farbe if farbe is not None else (0.8, 0.8, 0.8))
            lf = (w @ hell[f])[:, None]; self.farbe[gy, gx] = np.clip(c * (lf * (1 - leuchten) + leuchten) + (w @ (gl[f] + kante[f]))[:, None], 0, 1)
    def boden(self, farbe=(0.42, 0.55, 0.33), y=0.0, schatten=None):
        """einfacher Boden mit weichem Schattenfleck um schatten=(x, z, rx, rz)"""
        GX, GY = np.meshgrid(np.arange(self.b), np.arange(self.h)); d = np.stack([(GX - self.b / 2) / self.f, (self.h / 2 - GY) / self.f, np.ones_like(GX, float)], -1) @ self.achsen
        t = np.where(d[..., 1] < -1e-4, (y - self.von[1]) / np.where(np.abs(d[..., 1]) < 1e-4, -1e-4, d[..., 1]), np.inf); P = self.von + d * np.where(np.isfinite(t), t, 0)[..., None]
        m = np.isfinite(t) & (t * 1.0 < self.tiefe) & (t > 0) & (t < 6); c = np.ones((self.h, self.b, 3)) * np.array(farbe)
        q = np.stack([P[..., 0], P[..., 1], P[..., 2]], -1).reshape(-1, 3); c *= (0.92 + 0.16 * wolke(q, 14, 3)).reshape(self.h, self.b)[..., None]
        if schatten is not None:
            x, z, rx, rz = schatten; e = ((P[..., 0] - x) / rx) ** 2 + ((P[..., 2] - z) / rz) ** 2; c *= (1 - 0.45 * np.exp(-e * 1.6))[..., None]
        nebel = np.clip((t - 1.2) / 4, 0, 1)[..., None]; c = c * (1 - nebel) + self.farbe * nebel
        self.farbe[m] = np.clip(c, 0, 1)[m]
    def speichern(self, pfad):
        from PIL import Image
        Image.fromarray((np.clip(self.farbe, 0, 1) ** (1 / 1.1) * 255).astype(np.uint8)).save(pfad)

def dds(pfad, bild, art='DXT1', mips=True):
    """bild: h x b x 3/4, 0..1. Schreibt DXT1 oder DXT5 mit allen Verkleinerungen"""
    import io, struct
    from PIL import Image
    im = Image.fromarray((np.clip(bild, 0, 1) * 255 + 0.5).astype(np.uint8)).convert('RGBA'); b, h = im.size; teile = []
    stufen = 1 + int(np.log2(max(b, h))) if mips else 1
    for s in range(stufen):
        w = im if s == 0 else im.resize((max(b >> s, 1), max(h >> s, 1)), Image.BOX)
        if w.size[0] < 4 or w.size[1] < 4: w = w.resize((max(w.size[0], 4), max(w.size[1], 4)))
        o = io.BytesIO(); w.save(o, 'DDS', pixel_format=art); teile.append(o.getvalue()[128:])
    block = 8 if art == 'DXT1' else 16
    k = b'DDS ' + struct.pack('<7I', 124, 0x1 | 0x2 | 0x4 | 0x1000 | 0x80000 | (0x20000 if stufen > 1 else 0), h, b, ((b + 3) // 4) * ((h + 3) // 4) * block, 0, stufen) + b'\0' * 44
    k += struct.pack('<2I', 32, 0x4) + art.encode() + struct.pack('<5I', 0, 0, 0, 0, 0) + struct.pack('<I', 0x1000 | (0x400008 if stufen > 1 else 0)) + struct.pack('<4I', 0, 0, 0, 0)
    open(pfad, 'wb').write(k + b''.join(teile))

def form_xml(name, nr, V, N, UV, F, W4=None, I4=None, tangente=False):
    """eine Form als <IndexedTriangleSet> (Textform, wie sie die Ausgabe-Erweiterungen der 3D-Programme schreiben)"""
    z = lambda a, n=5: ' '.join(('%.' + str(n) + 'f') % x for x in a); c = (V.min(0) + V.max(0)) / 2; r = np.linalg.norm(V - c, axis=1).max()
    o = ['    <IndexedTriangleSet name="%s" shapeId="%d" isOptimized="false" bvCenter="%s" bvRadius="%.5f">' % (name, nr, z(c), r)]
    o.append('      <Vertices count="%d" normal="true"%s uv0="true"%s>' % (len(V), ' tangent="true"' if tangente else '', ' blendweights="true"' if W4 is not None else ''))
    for i in range(len(V)):
        s = '        <v p="%s" n="%s" t0="%s"' % (z(V[i]), z(N[i], 4), z((UV[i, 0], 1 - UV[i, 1])))
        if W4 is not None: s += ' bw="%s" bi="%s"' % (z(W4[i], 4), ' '.join(str(int(x)) for x in I4[i]))
        o.append(s + '/>')
    o += ['      </Vertices>', '      <Triangles count="%d">' % len(F)] + ['        <t vi="%d %d %d"/>' % tuple(f) for f in F]
    o += ['      </Triangles>', '      <Subsets count="1">', '        <Subset firstVertex="0" numVertices="%d" firstIndex="0" numIndices="%d"/>' % (len(V), 3 * len(F)), '      </Subsets>', '    </IndexedTriangleSet>']
    return '\n'.join(o)
def rgb(s): return np.array([int(s[i:i + 2], 16) / 255 for i in (0, 2, 4)])

def kugelnetz(r=1.0, ringe=12, seg=18):
    V, F = [], []
    for i in range(ringe + 1):
        th = np.pi * i / ringe
        for j in range(seg + 1): ph = 2 * np.pi * j / seg; V.append((np.sin(th) * np.sin(ph), np.cos(th), np.sin(th) * np.cos(ph)))
    V = np.array(V)
    for i in range(ringe):
        for j in range(seg): a = i * (seg + 1) + j; b = a + seg + 1; F += [(a, b, b + 1), (a, b + 1, a + 1)]
    return V * r, V.copy(), np.stack([0.5 + V[:, 0] * 0.5, 0.5 - V[:, 1] * 0.5], 1), np.array(F)
def fl(nu, nv, fn, zu_u=False):
    """Flaeche fn(u, v) -> Punkt, u und v 0..1. Liefert V, N, UV, F (Vorderseite: du x dv)"""
    U, W = np.meshgrid(np.linspace(0, 1, nu + 1), np.linspace(0, 1, nv + 1)); u, v = U.ravel(), W.ravel(); V = np.stack(fn(u, v), 1); e = 1e-4
    a = np.stack(fn(u + e, v), 1) - np.stack(fn(u - e, v), 1); b = np.stack(fn(u, np.clip(v + e, 0, 1)), 1) - np.stack(fn(u, np.clip(v - e, 0, 1)), 1); N = np.cross(a, b); l = np.linalg.norm(N, axis=1, keepdims=True); N = np.where(l > 1e-12, N / np.maximum(l, 1e-12), (0, 1, 0)); z = nu + 1; F = []
    for j in range(nv):
        for i in range(nu): p = j * z + i; F += [(p, p + 1, p + z + 1), (p, p + z + 1, p + z)]
    return V, N, np.stack([u, v], 1), np.array(F)

def plus(*t):
    V, N, UV, F, n = [], [], [], [], 0
    for a in t: V.append(a[0]); N.append(a[1]); UV.append(a[2]); F.append(a[3] + n); n += len(a[0])
    return np.concatenate(V), np.concatenate(N), np.concatenate(UV), np.concatenate(F)

def uv(t, su, sv, ou=0, ov=0): return t[0], t[1], t[2] * (su, sv) + (ou, ov), t[3]

def setz(t, x=0, y=0, z=0, dreh_=None, s=1.0):
    R = np.eye(3) if dreh_ is None else drehmatrix(*dreh_); return t[0] * s @ R.T + (x, y, z), t[1] @ R.T, t[2], t[3]

def wende(t): return t[0], -t[1], t[2], t[3][:, ::-1]

def kiste(bx, by, bz, r=0.006, k=1.0):
    """Kiste mit kleinen Fasen, steht auf y = 0; UV in Metern * k"""
    o = []; hx, hz = bx / 2, bz / 2
    for d, s in ((0, 1), (0, -1), (1, 1), (1, -1), (2, 1), (2, -1)):
        n = np.zeros(3); n[d] = s; a, b = ((2, 1) if d == 0 else (0, 2) if d == 1 else (0, 1)); H = np.array([hx, by / 2, hz]); q = []
        for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)): p = np.zeros(3); p[d] = s * H[d]; p[a] = u * (H[a] - r); p[b] = v * (H[b] - r); q.append(p)
        q = np.array(q) + (0, by / 2, 0); f = np.array([(0, 1, 2), (0, 2, 3)]); nn = np.cross(q[1] - q[0], q[2] - q[0]); f = f if nn @ n > 0 else f[:, ::-1]; o.append((q, np.tile(n, (4, 1)), np.stack([q[:, a], q[:, b]], 1) * k, f))
    # Fasen an den zwoelf Kanten
    H = np.array([hx, by / 2, hz])
    for a in range(3):
        b, c = (a + 1) % 3, (a + 2) % 3
        for sb in (-1, 1):
            for sc in (-1, 1):
                q = []
                for t, w in ((-1, 0), (1, 0), (1, 1), (-1, 1)): p = np.zeros(3); p[a] = t * (H[a] - r); p[b] = sb * (H[b] - (0 if w == 0 else r)); p[c] = sc * (H[c] - (r if w == 0 else 0)); q.append(p)
                q = np.array(q) + (0, by / 2, 0); n = np.zeros(3); n[b], n[c] = sb, sc; n /= np.linalg.norm(n); f = np.array([(0, 1, 2), (0, 2, 3)]); nn = np.cross(q[1] - q[0], q[2] - q[0]); f = f if nn @ n > 0 else f[:, ::-1]; o.append((q, np.tile(n, (4, 1)), np.stack([q[:, a], np.zeros(4)], 1) * k, f))
    return plus(*o)

def rohr(r, h, n=20, k=1.0):
    w = lambda u: 2 * np.pi * u; m = fl(n, 1, lambda u, v: (r * np.sin(w(u)), h * v, r * np.cos(w(u)))); return uv(m, 2 * np.pi * r * k, h * k)

def scheibe(r, n=20, k=1.0, rz=None):
    t = fl(n, 1, lambda u, v: (r * np.sin(2 * np.pi * u) * v, u * 0, (rz or r) * np.cos(2 * np.pi * u) * v)); V = t[0]; return V, np.tile((0., 1., 0.), (len(V), 1)), V[:, [0, 2]] * k, t[3][:, ::-1] if np.cross(V[t[3][-1][1]] - V[t[3][-1][0]], V[t[3][-1][2]] - V[t[3][-1][0]])[1] < 0 else t[3]

def wulst(pfad, r, nu, nv=10, k=1.0):
    """Rohr entlang pfad(u) (geschlossen), u 0..1"""
    def f(u, v):
        e = 1e-3; p = np.stack(pfad(u), 1); t = np.stack(pfad(u + e), 1) - np.stack(pfad(u - e), 1); t /= np.linalg.norm(t, axis=1, keepdims=True); s = np.cross(t, (0, 1, 0)); s /= np.maximum(np.linalg.norm(s, axis=1, keepdims=True), 1e-9); o = np.cross(s, t); w = 2 * np.pi * v; q = p + r * (np.cos(w)[:, None] * s + np.sin(w)[:, None] * o); return q[:, 0], q[:, 1], q[:, 2]
    t = fl(nu, nv, f); aussen = np.stack(pfad(t[2][:, 0]), 1); t = t if ((t[0] - aussen) * t[1]).sum() > 0 else wende(t); return uv(t, k, 2 * np.pi * r * 6)

def kachel(fn, n=256):
    Y, X = np.meshgrid((np.arange(n) + .5) / n, (np.arange(n) + .5) / n, indexing='ij'); return np.clip(fn(X, Y), 0, 1)

def per(X, Y, f, saat, g=2):
    """kachelbares Rauschen"""
    w = np.stack([np.cos(2 * np.pi * X).ravel(), np.sin(2 * np.pi * X).ravel(), np.cos(2 * np.pi * Y).ravel()], 1) * f / 6.3; v = np.stack([np.sin(2 * np.pi * Y).ravel(), np.cos(2 * np.pi * X).ravel() * 0, np.cos(2 * np.pi * X).ravel()], 1) * f / 6.3; return ((wolke(w, 1, saat, g) + wolke(v + w[:, ::-1], 1, saat + 5, g)) / 2).reshape(X.shape)

def normale(b, kraft=2.0):
    h = b.mean(-1); gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * kraft; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * kraft; n = np.stack([-gx, gy, np.ones_like(h)], -1); return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5
