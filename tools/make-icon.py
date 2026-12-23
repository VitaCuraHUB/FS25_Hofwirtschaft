# Erzeugt icon_hofwirtschaft.dds (256x256, unkomprimiert A8R8G8B8, Symbol in der Mod-Liste): Scheune und Silo aus dem
# Menuesymbol in hellen Linien auf Gruen, davor eine Muenze.
# Aufruf: C:\GameServer\tools\venv-karten\Scripts\python.exe -I tools\make-icon.py [vorschau.png]   (braucht Pillow)
import os, struct, sys
from PIL import Image, ImageDraw, ImageFont

HIER = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = 1024
bild = Image.new('RGBA', (G, G))
z = ImageDraw.Draw(bild)
for y in range(G):
    t = y / (G - 1)
    z.line([(0, y), (G, y)], fill=(int(58 - 30 * t), int(112 - 52 * t), int(38 - 14 * t), 255))
haus = Image.open(os.path.join(HIER, 'images', 'menuIcon.dds')).convert('RGBA').resize((840, 840), Image.LANCZOS)
bild.alpha_composite(haus, (92, 40))
mx, my, r = 760, 748, 196
z = ImageDraw.Draw(bild)
z.ellipse((mx - r - 26, my - r - 26, mx + r + 26, my + r + 26), fill=(32, 66, 25, 255))
z.ellipse((mx - r, my - r, mx + r, my + r), fill=(214, 158, 46, 255))
z.ellipse((mx - r + 22, my - r + 22, mx + r - 22, my + r - 22), fill=(245, 200, 84, 255))
schrift = ImageFont.truetype(r'C:\Windows\Fonts\arialbd.ttf', 290)
z.text((mx, my), '\u20ac', font=schrift, fill=(120, 80, 14, 255), anchor='mm')
bild = bild.resize((256, 256), Image.LANCZOS)
if len(sys.argv) > 1:
    bild.convert('RGB').save(sys.argv[1])
kopf = b'DDS ' + struct.pack('<7I', 124, 0x100F, 256, 256, 1024, 0, 0) + b'\0' * 44
kopf += struct.pack('<8I', 32, 0x41, 0, 32, 0x00FF0000, 0x0000FF00, 0x000000FF, 0xFF000000) + struct.pack('<5I', 0x1000, 0, 0, 0, 0)
r_, g_, b_, a_ = bild.split()
with open(os.path.join(HIER, 'icon_hofwirtschaft.dds'), 'wb') as f:
    f.write(kopf + Image.merge('RGBA', (b_, g_, r_, a_)).tobytes())
