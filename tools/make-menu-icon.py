# Erzeugt images/menuIcon.dds: weisse Form (Hof mit Muenze) auf durchsichtigem Grund, 256x256, DXT5 (BC3).
# Menue-Symbole des Spiels werden eingefaerbt (gewaehlt = dunkel); ein farbiges, deckendes Bild wird dabei zum
# schwarzen Block (Lauf 0.3.91). Unkomprimierte Texturen melden ausserdem "raw format" im Log.
# Aufruf: C:\GameServer\tools\venv-lua\Scripts\python.exe -I tools\make-menu-icon.py
import math, os, struct

W = H = 256
SS = 4   # Glaettung: 4x4 Abtastungen je Bildpunkt

def inside(x, y):
    # Hof: Rumpf, Dach, darin ein Tor; rechts unten eine Muenze mit Loch
    haus = 40 <= x <= 176 and 120 <= y <= 216
    dach = 104 >= y >= 44 + 0 and abs(x - 108) <= (y - 44) * 80 / 60 and y <= 120
    dach = 44 <= y <= 120 and abs(x - 108) <= (y - 44) * 84 / 76 + 4
    tor = 84 <= x <= 132 and 156 <= y <= 216
    d = math.hypot(x - 186, y - 178)
    muenze = d <= 44
    rand = 30 <= d <= 44
    kern = d <= 16
    if muenze:
        return rand or kern
    if d <= 52:
        return False            # Luft um die Muenze
    return (haus or dach) and not tor

alpha = [[0] * W for _ in range(H)]
for y in range(H):
    for x in range(W):
        n = 0
        for sy in range(SS):
            for sx in range(SS):
                if inside(x + (sx + 0.5) / SS, y + (sy + 0.5) / SS):
                    n += 1
        alpha[y][x] = round(255 * n / (SS * SS))

def block(bx, by):
    a = [alpha[by + j][bx + i] for j in range(4) for i in range(4)]
    a0, a1 = 255, 0              # acht Stufen von 255 nach 0
    levels = [a0, a1] + [((7 - k) * a0 + k * a1) // 7 for k in range(1, 7)]
    bits = 0
    for i, v in enumerate(a):
        idx = min(range(8), key=lambda k: abs(levels[k] - v))
        bits |= idx << (3 * i)
    out = bytes([a0, a1]) + bits.to_bytes(6, "little")
    out += struct.pack("<HHI", 0xFFFF, 0xFFFF, 0)     # Farbe: ueberall weiss
    return out

data = b"".join(block(bx, by) for by in range(0, H, 4) for bx in range(0, W, 4))
header = b"DDS " + struct.pack("<I", 124) + struct.pack("<I", 0x1 | 0x2 | 0x4 | 0x1000 | 0x80000)
header += struct.pack("<II", H, W) + struct.pack("<I", len(data)) + struct.pack("<II", 0, 0) + b"\0" * 44
header += struct.pack("<II", 32, 0x4) + b"DXT5" + struct.pack("<5I", 0, 0, 0, 0, 0)
header += struct.pack("<I", 0x1000) + struct.pack("<4I", 0, 0, 0, 0)
out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "images", "menuIcon.dds")
open(out, "wb").write(header + data)
print("geschrieben:", out, len(header) + len(data), "Bytes")
