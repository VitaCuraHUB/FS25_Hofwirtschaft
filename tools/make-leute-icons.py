# Portraets der Dorfleute (im Spiel fotografiert) -> images/leute_<wer>.dds, 256 x 256, BC1 mit Verkleinerungsstufen.
# Aufruf: python tools/make-leute-icons.py <Ordner mit pr_<wer>.png in 1920 x 1080>  (braucht numpy und pillow)
import os, struct, sys
import numpy as np
from PIL import Image, ImageEnhance

AUS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'images')
LEUTE = ('werkstatt', 'zuchtwartin', 'foerster', 'brandt', 'feuerwehr', 'lehrerin', 'gemeinde', 'nachbar', 'lueders', 'zwillinge')


def bc1(b):
    """b: h x w x 3, 0..255 -> Bytes; Endpunkte aus der Hauptachse jedes 4x4-Blocks"""
    h, w, _ = b.shape
    k = b.astype(np.float32).reshape(h // 4, 4, w // 4, 4, 3).transpose(0, 2, 1, 3, 4).reshape(-1, 16, 3)
    m = k.mean(1, keepdims=True); d = k - m
    c = np.einsum('nij,nik->njk', d, d); v = np.ones((len(k), 3), np.float32)
    for _ in range(6):
        v = np.einsum('nij,nj->ni', c, v); v /= np.maximum(np.linalg.norm(v, axis=1, keepdims=True), 1e-6)
    t = np.einsum('nij,nj->ni', d, v)
    a, e = m[:, 0] + v * t.max(1)[:, None], m[:, 0] + v * t.min(1)[:, None]

    def auf565(x):
        x = np.clip(x, 0, 255)
        return (np.round(x[:, 0] * 31 / 255).astype(np.uint32) << 11) | (np.round(x[:, 1] * 63 / 255).astype(np.uint32) << 5) | np.round(x[:, 2] * 31 / 255).astype(np.uint32)

    def von565(q):
        return np.stack([((q >> 11) & 31) * 255 / 31, ((q >> 5) & 63) * 255 / 63, (q & 31) * 255 / 31], 1)
    q0, q1 = auf565(a), auf565(e)
    tausch = q0 < q1
    q0, q1 = np.where(tausch, q1, q0), np.where(tausch, q0, q1)
    p0, p1 = von565(q0), von565(q1)
    pal = np.stack([p0, p1, (2 * p0 + p1) / 3, (p0 + 2 * p1) / 3], 1)
    i = ((k[:, :, None, :] - pal[:, None]) ** 2).sum(3).argmin(2).astype(np.uint32)
    i[q0 == q1] = 0
    bits = (i << (2 * np.arange(16, dtype=np.uint32))).sum(1).astype(np.uint32)
    return b''.join(struct.pack('<HHI', int(x), int(y), int(z)) for x, y, z in zip(q0, q1, bits))


def dds(bild, pfad):
    w = bild.width; stufen = []
    while bild.width >= 4:
        stufen.append(bc1(np.asarray(bild.convert('RGB')))); bild = bild.resize((bild.width // 2, bild.height // 2), Image.LANCZOS) if bild.width > 4 else bild
        if len(stufen) > 1 and len(stufen[-1]) == 8: break
    kopf = b'DDS ' + struct.pack('<I', 124) + struct.pack('<I', 0x1 | 0x2 | 0x4 | 0x1000 | 0x20000 | 0x80000)
    kopf += struct.pack('<II', w, w) + struct.pack('<I', w * w // 2) + struct.pack('<II', 0, len(stufen)) + b'\0' * 44
    kopf += struct.pack('<II', 32, 0x4) + b'DXT1' + struct.pack('<5I', 0, 0, 0, 0, 0)
    kopf += struct.pack('<I', 0x1000 | 0x8 | 0x400000) + struct.pack('<4I', 0, 0, 0, 0)
    open(pfad, 'wb').write(kopf + b''.join(stufen))


if __name__ == '__main__':
    for wer in LEUTE:
        b = Image.open(os.path.join(sys.argv[1], 'pr_' + wer + '.png')).convert('RGB')
        s = b.width / 1920
        b = b.crop(tuple(int(v * s) for v in (580, 70, 1340, 830))).resize((256, 256), Image.LANCZOS)
        b = ImageEnhance.Brightness(b).enhance(1.14); b = ImageEnhance.Contrast(b).enhance(1.04)
        dds(b, os.path.join(AUS, 'leute_' + wer + '.dds'))
        b.save(os.path.join(sys.argv[1], 'leute_' + wer + '.png'))
    print('ok', len(LEUTE))
