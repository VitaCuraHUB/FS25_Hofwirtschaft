# Erzeugt images/foerderIcon.dds (Menuesymbol der Seite Foerderung: Plakette mit Band) und images/haken.dds (Haken der
# Karten "geschafft"), helle Linien auf durchsichtigem Grund, DXT5 mit Verkleinerungsstufen - wie make-menu-icon.py.
# Aufruf: C:\GameServer\tools\venv-lua\Scripts\python.exe -I tools\make-foerder-icons.py
import math, os, struct

FARBE = (235, 239, 227)
F565 = ((FARBE[0] * 31 + 127) // 255) << 11 | ((FARBE[1] * 63 + 127) // 255) << 5 | ((FARBE[2] * 31 + 127) // 255)

def d_seg(px, py, a, b):
    ax, ay = a; bx, by = b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)

def zeichne(size, segmente, kreise, halb):
    out = []
    for y in range(size):
        row = []
        for x in range(size):
            d = min([d_seg(x + 0.5, y + 0.5, a, b) for a, b in segmente] +
                    [abs(math.hypot(x + 0.5 - cx, y + 0.5 - cy) - r) for (cx, cy), r in kreise])
            row.append(int(round(255 * max(0.0, min(1.0, halb + 0.5 - d)))))
        out.append(row)
    return out

def halbiert(src):
    n = len(src) // 2
    return [[(src[2 * y][2 * x] + src[2 * y][2 * x + 1] + src[2 * y + 1][2 * x] + src[2 * y + 1][2 * x + 1] + 2) // 4
             for x in range(n)] for y in range(n)]

def block(img, bx, by):
    a = [img[by + j][bx + i] for j in range(4) for i in range(4)]
    levels = [255, 0] + [((7 - k) * 255) // 7 for k in range(1, 7)]
    bits = 0
    for i, v in enumerate(a):
        bits |= min(range(8), key=lambda k: abs(levels[k] - v)) << (3 * i)
    return bytes([255, 0]) + bits.to_bytes(6, "little") + struct.pack("<HHI", F565, F565, 0)

def schreibe(name, alpha):
    w = len(alpha)
    stufen = [alpha]
    while len(stufen[-1]) > 4:
        stufen.append(halbiert(stufen[-1]))
    data = b"".join(b"".join(block(img, bx, by) for by in range(0, len(img), 4) for bx in range(0, len(img), 4)) for img in stufen)
    header = b"DDS " + struct.pack("<I", 124) + struct.pack("<I", 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000)
    header += struct.pack("<II", w, w) + struct.pack("<I", (w // 4) ** 2 * 16) + struct.pack("<II", 0, len(stufen)) + b"\0" * 44
    header += struct.pack("<II", 32, 0x4) + b"DXT5" + struct.pack("<5I", 0, 0, 0, 0, 0)
    header += struct.pack("<I", 0x1000 | 0x8 | 0x400000) + struct.pack("<4I", 0, 0, 0, 0)
    out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "images", name)
    open(out, "wb").write(header + data)
    print("geschrieben:", out, len(header) + len(data), "Bytes")

# Plakette: Scheibe mit Haken, darunter zwei Bandenden (Masse fuer 512 Punkte)
schreibe("foerderIcon.dds", zeichne(512,
    [((170, 330), (120, 478)), ((120, 478), (194, 448)), ((194, 448), (236, 490)), ((236, 490), (262, 368)),
     ((342, 330), (392, 478)), ((392, 478), (318, 448)), ((318, 448), (276, 490)), ((276, 490), (250, 368)),
     ((188, 196), (236, 246)), ((236, 246), (330, 142))],
    [((256, 200), 172)], 6.0))
schreibe("haken.dds", zeichne(128, [((20, 68), (50, 98)), ((50, 98), (108, 32))], [((64, 64), 58)], 6.0))

# Ersatzzeichen der Karten ohne Bild (256 Punkte, Zeichen in der Mitte, viel Rand)
def linien(*punkte):
    return [(punkte[i], punkte[i + 1]) for i in range(len(punkte) - 1)]

# Feld: Raute mit Furchen
schreibe("zeichenFeld.dds", zeichne(256, linien((40, 168), (128, 84), (216, 168), (128, 214), (40, 168))
    + linien((70, 186), (158, 112)) + linien((100, 200), (188, 140)), [((192, 62), 18)], 4.0))
# Tier: Pfote
schreibe("zeichenTier.dds", zeichne(256, [], [((128, 166), 40), ((64, 112), 18), ((104, 70), 20), ((152, 70), 20), ((192, 112), 18)], 5.0))
# Geld: Muenze mit Euro
schreibe("zeichenGeld.dds", zeichne(256, linien((160, 96), (136, 86), (112, 94), (100, 128), (112, 162), (136, 170), (160, 160))
    + linien((80, 116), (138, 116)) + linien((80, 140), (132, 140)), [((128, 128), 84)], 4.0))
# neutral: Kiste
schreibe("zeichenNeutral.dds", zeichne(256, linien((56, 94), (128, 60), (200, 94), (200, 168), (128, 204), (56, 168), (56, 94), (128, 128), (200, 94))
    + linien((128, 128), (128, 204)), [], 4.0))
