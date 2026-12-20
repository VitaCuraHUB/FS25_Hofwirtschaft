# Erzeugt images/menuIcon.dds: Umrisszeichnung (Scheune mit Tor und Giebelfenster, daneben ein Silo) in hellen
# Linien auf durchsichtigem Grund, 512x512, DXT5 (BC3) mit Verkleinerungsstufen.
# Gemessen am 20.12.2026 (nicht geschaetzt) am Symbol einer anderen Mod in derselben Leiste und an Alex' Bild der
# Leiste: Bild 512x512, Linienfarbe 235/239/227 (gebrochenes Weiss, voll deckend), Linienbreite 12 von 512 Punkten
# (2,3 %; in der Leiste 2 Punkte), Zeichnung fuellt rund 93 % der Flaeche, Kanten geglaettet.
# 0.3.95 hatte reines Weiss (255) und 3,9 % Linienbreite auf 81 % der Flaeche - deshalb stach es heraus.
# Stil wie die anderen Symbole der Menueleiste (Alex 20.12.2026): helle, duenne Linien, keine gefuellten Flaechen.
# Technik (nachgesehen bei den anderen Mods, nichts uebernommen): ein DDS-Bild 256 oder 512 Punkte, das Spiel
# faerbt es selbst ein (normal hell, gewaehlt dunkel) - deshalb reicht Weiss mit Durchsichtigkeit.
# Aufruf: C:\GameServer\tools\venv-lua\Scripts\python.exe -I tools\make-menu-icon.py [vorschau.png]
import math, os, struct, sys, zlib

W = H = 512
HALF = 6.0      # halbe Linienbreite
FARBE = (235, 239, 227)
MASS = 2.25     # die Zeichnung unten ist auf 256 Punkte entworfen und wird um ihre Mitte vergroessert

SEGMENTE = [
    ((24, 218), (232, 218)),                                  # Boden
    ((42, 218), (42, 132)), ((150, 218), (150, 132)),         # Scheune: Waende
    ((26, 140), (96, 70)), ((96, 70), (166, 140)),            # Dach mit Ueberstand
    ((74, 218), (74, 166)), ((74, 166), (118, 166)), ((118, 166), (118, 218)),   # Tor
    ((182, 218), (182, 106)), ((226, 218), (226, 106)),       # Silo: Waende
    ((182, 144), (226, 144)), ((182, 180), (226, 180)),       # Silo: Ringe
]
KREISE = [((96, 118), 11)]                                    # Giebelfenster
BOEGEN = [((204, 106), 22)]                                   # Silo: Kuppel (obere Haelfte)

def d_seg(px, py, a, b):
    ax, ay = a; bx, by = b
    dx, dy = bx - ax, by - ay
    t = ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)
    t = max(0.0, min(1.0, t))
    return math.hypot(px - ax - t * dx, py - ay - t * dy)

def gross(p): return (256 + (p[0] - 128) * MASS, 256 + (p[1] - 144) * MASS)
SEGMENTE = [(gross(a), gross(b)) for a, b in SEGMENTE]
KREISE = [(gross(c), r * MASS) for c, r in KREISE]
BOEGEN = [(gross(c), r * MASS) for c, r in BOEGEN]

def dist(px, py):
    d = min(d_seg(px, py, a, b) for a, b in SEGMENTE)
    for (cx, cy), r in KREISE:
        d = min(d, abs(math.hypot(px - cx, py - cy) - r))
    for (cx, cy), r in BOEGEN:
        if py <= cy:
            d = min(d, abs(math.hypot(px - cx, py - cy) - r))
    return d

alpha = [[0] * W for _ in range(H)]
for y in range(H):
    for x in range(W):
        a = HALF + 0.5 - dist(x + 0.5, y + 0.5)        # weicher Rand, ein Punkt breit
        alpha[y][x] = int(round(255 * max(0.0, min(1.0, a))))

def halbiert(src):
    n = len(src) // 2
    return [[(src[2 * y][2 * x] + src[2 * y][2 * x + 1] + src[2 * y + 1][2 * x] + src[2 * y + 1][2 * x + 1] + 2) // 4 for x in range(n)] for y in range(n)]

def block(img, bx, by):
    a = [img[by + j][bx + i] for j in range(4) for i in range(4)]
    a0, a1 = 255, 0              # acht Stufen von 255 nach 0
    levels = [a0, a1] + [((7 - k) * a0 + k * a1) // 7 for k in range(1, 7)]
    bits = 0
    for i, v in enumerate(a):
        idx = min(range(8), key=lambda k: abs(levels[k] - v))
        bits |= idx << (3 * i)
    return bytes([a0, a1]) + bits.to_bytes(6, "little") + struct.pack("<HHI", F565, F565, 0)     # Farbe: ueberall dieselbe

F565 = ((FARBE[0] * 31 + 127) // 255) << 11 | ((FARBE[1] * 63 + 127) // 255) << 5 | ((FARBE[2] * 31 + 127) // 255)
stufen = [alpha]
while len(stufen[-1]) > 4:
    stufen.append(halbiert(stufen[-1]))
data = b""
for img in stufen:
    n = len(img)
    data += b"".join(block(img, bx, by) for by in range(0, n, 4) for bx in range(0, n, 4))
erste = (W // 4) * (H // 4) * 16
# Kopf: CAPS | HEIGHT | WIDTH | PIXELFORMAT | MIPMAPCOUNT | LINEARSIZE
header = b"DDS " + struct.pack("<I", 124) + struct.pack("<I", 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000)
header += struct.pack("<II", H, W) + struct.pack("<I", erste) + struct.pack("<II", 0, len(stufen)) + b"\0" * 44
header += struct.pack("<II", 32, 0x4) + b"DXT5" + struct.pack("<5I", 0, 0, 0, 0, 0)
header += struct.pack("<I", 0x1000 | 0x8 | 0x400000) + struct.pack("<4I", 0, 0, 0, 0)
out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "images", "menuIcon.dds")
open(out, "wb").write(header + data)
print("geschrieben:", out, len(header) + len(data), "Bytes,", len(stufen), "Stufen")

if len(sys.argv) > 1:
    # Vorschau als PNG: links normal (hell auf dunkel), rechts gewaehlt (dunkel auf gruen), je in Leistengroesse 64
    def png(path, w, h, rows):
        raw = b"".join(b"\0" + bytes(r) for r in rows)
        def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
        open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
    klein = stufen[3]      # 64 Punkte, etwa die Groesse in der Leiste
    rows = []
    for y in range(256):
        row = []
        for x in range(256 + 96 + 96):
            if x < 256: a, bg, fg = stufen[1][y][x], (13, 13, 13), FARBE
            elif x < 352: a, bg, fg = (klein[y - 16][x - 272] if 16 <= y < 80 and 272 <= x < 336 else 0), (13, 13, 13), FARBE
            else: a, bg, fg = (klein[y - 16][x - 368] if 16 <= y < 80 and 368 <= x < 432 else 0), (160, 200, 20), (10, 10, 10)
            row += [(bg[i] * (255 - a) + fg[i] * a) // 255 for i in range(3)]
        rows.append(row)
    png(sys.argv[1], 448, 256, rows)
    print("Vorschau:", sys.argv[1])
