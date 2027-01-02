# Erzeugt gui/HWVorhabenDialog.xml und gui/vorhabenProfiles.xml (Fenster "Vorhaben", Logik: scripts/jahr/JPFenster.lua).
# Alle Masse in Pixel auf 1920 x 1080, hier von OBEN links gedacht; im XML steht von unten links (Bauart wie
# tools/make-gespraech-gui.py, im Spiel bewiesen). Nichts wird zur Laufzeit verschoben: je Anzahl Karten und
# je Anzahl Etappen gibt es eine eigene Gruppe.
import os

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Stand: STAND_H hoch. Maschinenwahl: HOCH, mit Zeilen fuer Groesse und Art und einer Fusszeile darunter.
BREIT, HOCH, STAND_H = 1280, 896, 848
KARTE_B, KARTE_H, KARTE_Y, LUECKE = 384, 544, 224, 32
ARTEN = 9
MAX_PUNKTE = 7

BG = "0.012 0.012 0.013 0.97"
FLAECHE = "0.030 0.030 0.032 1"
HOVER = "0.065 0.065 0.070 1"
BUEHNE = "0.052 0.052 0.056 1"
TEXT1 = "0.86 0.86 0.84 1"
TEXT2 = "0.40 0.40 0.41 1"
AUS = "0.17 0.17 0.18 1"
GRUEN = "0.22323 0.40724 0.00368 1"
DUNKEL = "0.005 0.005 0.005 1"
ROT = "0.85 0.16 0.12 1"

# Schriftarten: Groesse, fett, Farbe, Ausrichtung, Zeilen, senkrecht, Grossbuchstaben
STILE = {
    "titel": (32, True, TEXT1, "left", 1, "middle", False),
    "sub": (20, False, TEXT2, "left", 1, "middle", False),
    "art": (17, True, TEXT2, "left", 1, "middle", True),
    "name": (24, True, TEXT1, "left", 2, "top", False),
    "label": (18, False, TEXT2, "left", 1, "middle", False),
    "wert": (18, False, TEXT1, "right", 1, "middle", False),
    "knopfHell": (21, True, TEXT1, "center", 1, "middle", False),
    "knopfDunkel": (21, True, DUNKEL, "center", 1, "middle", False),
    "knopfAus": (21, True, AUS, "center", 1, "middle", False),
    "knopfRot": (21, True, ROT, "center", 1, "middle", False),
    "still": (18, False, TEXT2, "right", 1, "middle", False),
    "grund": (17, False, TEXT2, "center", 1, "middle", False),
    "fuss": (18, False, TEXT2, "left", 2, "top", False),
    "satz": (21, False, TEXT1, "left", 3, "top", False),
    "was": (21, True, TEXT1, "left", 1, "middle", False),
    "anleitung": (17, False, TEXT2, "left", 3, "top", False),
    "stand": (18, False, TEXT1, "left", 3, "top", False),
    "zeile": (21, False, TEXT1, "left", 1, "middle", False),
    "wie": (20, False, TEXT1, "left", 20, "top", False),
    "lang": (21, False, TEXT1, "left", 8, "top", False),
    "punkt": (17, False, TEXT2, "center", 2, "top", False),
    "punktJetzt": (17, True, TEXT1, "center", 2, "top", False),
    "mitte": (17, False, TEXT2, "center", 1, "middle", False),
    "chip": (18, True, TEXT1, "center", 1, "middle", False),
    "chipWahl": (18, True, DUNKEL, "center", 1, "middle", False),
    "chipAus": (18, True, AUS, "center", 1, "middle", False),
}

profile = {}


def prof(name, extends, werte):
    profile.setdefault(name, (extends, werte))
    return name


def flaeche(farbe, ecke):
    name = "hwv_f_%s_%s" % (farbe, str(ecke).replace(".", "_"))
    werte = {"bg": BG, "flaeche": FLAECHE, "hover": HOVER, "buehne": BUEHNE, "gruen": GRUEN, "hell": TEXT1,
             "grau": HOVER, "linie": HOVER}
    return prof(name, "hwvUnten", [("size", "8px 8px"), ("color", werte[farbe]), ("cornerSize", str(ecke))])


def schrift(stil, w, h):
    gross, fett, farbe, quer, zeilen, hoch, upper = STILE[stil]
    werte = [("size", "%dpx %dpx" % (w, h)), ("textMaxWidth", "%dpx" % w), ("textSize", "%dpx" % gross),
             ("textBold", "true" if fett else "false"), ("textColor", farbe), ("textAlignment", quer),
             ("textVerticalAlignment", hoch), ("textMaxNumLines", str(zeilen))]
    if zeilen == 1:
        werte += [("textLayoutMode", "resize"), ("textMinSize", "17px")]
    if upper:
        werte.append(("textUpperCase", "true"))
    return prof("hwv_t_%s_%dx%d" % (stil, w, h), "hwvUnten", werte)


class Gruppe:
    def __init__(self, zeilen, ident, x, y, w, h, einzug):
        self.z, self.id, self.h, self.einzug = zeilen, ident, h, einzug

    def pos(self, x, y, h):
        return "%dpx %dpx" % (x, self.h - y - h)

    def zeile(self, s):
        self.z.append("    " * self.einzug + s)

    def box(self, x, y, w, h, farbe, ecke=0.5, ident=""):
        i = ' id="%s"' % ident if ident else ""
        self.zeile('<RoundCorner profile="%s"%s position="%s" size="%dpx %dpx"/>'
                   % (flaeche(farbe, ecke), i, self.pos(x, y, h), w, h))

    def text(self, ident, stil, x, y, w, h):
        self.zeile('<Text profile="%s" id="%s" position="%s" text=""/>' % (schrift(stil, w, h), ident, self.pos(x, y, h)))

    def bild(self, ident, x, y, w, h):
        name = prof("hwv_b_%dx%d" % (w, h), "hwvUnten", [("size", "%dpx %dpx" % (w, h)), ("imageColor", "1 1 1 1")])
        self.zeile('<Bitmap profile="%s" id="%s" position="%s"/>' % (name, ident, self.pos(x, y, h)))

    def knopf(self, ident, x, y, w, h, ruf):
        name = prof("hwv_k_%dx%d" % (w, h), "hwvKnopf", [("size", "%dpx %dpx" % (w, h))])
        self.zeile('<Button profile="%s" id="%s" position="%s" text="" onClick="%s"/>' % (name, ident, self.pos(x, y, h), ruf))

    def auf(self, ident, x, y, w, h):
        name = prof("hwv_g_%dx%d" % (w, h), "hwvUnten", [("size", "%dpx %dpx" % (w, h))])
        self.zeile('<GuiElement profile="%s" id="%s" position="%s">' % (name, ident, self.pos(x, y, h)))
        return Gruppe(self.z, ident, x, y, w, h, self.einzug + 1)

    def zu(self):
        self.z.append("    " * (self.einzug - 1) + "</GuiElement>")


def karten(g):
    for anzahl in (1, 2, 3):
        links = (BREIT - anzahl * KARTE_B - (anzahl - 1) * LUECKE) // 2
        for i in range(1, anzahl + 1):
            x = links + (i - 1) * (KARTE_B + LUECKE)
            p = "k%d_%d" % (anzahl, i)
            # 3 px Rand fuer den hellen Rahmen rundum
            k = g.auf(p, x - 3, KARTE_Y - 3, KARTE_B + 6, KARTE_H + 6)
            k.box(0, 0, KARTE_B + 6, KARTE_H + 6, "hell", 0.65, p + "Rahmen")
            k.box(3, 3, KARTE_B, KARTE_H, "flaeche", 0.5)
            k.box(19, 19, 352, 232, "buehne", 0.5)
            k.bild(p + "Bild", 27, -73, 336, 336)        # Shop-Bilder haben viel leeren Rand und die Maschine steht tief (im Spiel eingestellt)
            # Gespann: das zweite Geraet klein unten rechts, ruhig gerahmt
            z = k.auf(p + "Zwei", 219, 147, 148, 100)
            z.box(0, 0, 148, 100, "linie", 0.5)
            z.box(2, 2, 144, 96, "flaeche", 0.5)
            z.bild(p + "Bild2", 2, -39, 144, 144)
            z.zu()
            k.text(p + "Art", "art", 19, 267, 352, 24)
            k.text(p + "Name", "name", 19, 291, 352, 64)
            for z in range(1, 5):
                y = 363 + (z - 1) * 24
                k.text("%sL%d" % (p, z), "label", 19, y, 168, 24)
                k.text("%sW%d" % (p, z), "wert", 171, y, 200, 24)
            k.box(19, 472, 352, 56, "grau", 0.5, p + "Grau")
            k.box(19, 472, 352, 56, "gruen", 0.5, p + "Gruen")
            k.text(p + "Hell", "knopfHell", 19, 472, 352, 56)
            k.text(p + "Dunkel", "knopfDunkel", 19, 472, 352, 56)
            k.text(p + "Aus", "knopfAus", 19, 472, 352, 56)
            k.knopf(p + "Knopf", 19, 472, 352, 56, "onClickHwvK%d" % i)
            k.zu()


# ein Feld zum Umschalten: Flaeche, hell beim Zeigen, hervorgehoben wenn gewaehlt
def umschalter(g, p, x, y, w, h, ruf):
    k = g.auf(p, x, y, w, h)
    k.box(0, 0, w, h, "flaeche", 0.5, p + "Flaeche")
    k.box(0, 0, w, h, "hover", 0.5, p + "Hell")
    k.box(0, 0, w, h, "hell", 0.5, p + "Wahl")
    k.text(p + "Text", "chip", 4, 0, w - 8, h)
    k.text(p + "TextWahl", "chipWahl", 4, 0, w - 8, h)
    k.knopf(p + "Knopf", 0, 0, w, h, ruf)
    k.zu()


def taste(g, p, x, y, w, h, ruf):
    g.box(x, y, w, h, "flaeche", 0.5, p + "Flaeche")
    g.box(x, y, w, h, "hover", 0.5, p + "Hell")
    g.text(p + "Text", "chip", x, y, w, h)
    g.knopf(p + "Knopf", x, y, w, h, ruf)


def wie(g):
    k = g.auf("wie", 32, 128, 1216, 688)
    k.box(0, 0, 1216, 688, "flaeche", 0.5)
    k.text("wieTitel", "was", 24, 16, 1168, 32)
    k.text("wieInhalt", "wie", 24, 64, 1168, 536)
    taste(k, "wieZ", 24, 624, 160, 40, "onClickHwvWieZurueck")
    k.zu()


def auswahl(g):
    for i in range(1, 4):
        umschalter(g, "g%d" % i, 32 + (i - 1) * 136, 120, 128, 40, "onClickHwvG%d" % i)
    g.text("gInfo", "still", 456, 120, 792, 40)
    for i in range(1, ARTEN + 1):
        umschalter(g, "a%d" % i, 32 + (i - 1) * 136, 168, 128, 48, "onClickHwvA%d" % i)
    g.text("wFuss", "fuss", 32, 784, 1216, 48)
    u = g.auf("unten", 0, 840, BREIT, 40)
    taste(u, "wZurueck", 32, 0, 160, 40, "onClickHwvZurueck")
    u.text("wZurueckAus", "chipAus", 32, 0, 160, 40)
    u.text("wSeite", "mitte", 200, 8, 192, 24)
    taste(u, "wWeiter", 400, 0, 160, 40, "onClickHwvWeiter")
    u.text("wWeiterAus", "chipAus", 400, 0, 160, 40)
    taste(u, "wZu", 1088, 0, 160, 40, "onClickHwvZu")
    u.zu()


def leiste(g):
    for n in range(2, MAX_PUNKTE + 1):
        s = g.auf("l%d" % n, 32, 128, 1216, 88)
        spalte = 1216 // n
        for i in range(1, n + 1):
            mitte = (i - 1) * spalte + spalte // 2
            p = "l%d_%d" % (n, i)
            if i < n:
                s.box(mitte + 20, 14, spalte - 40, 4, "linie", 0, p + "Strich")
                s.box(mitte + 20, 14, spalte - 40, 4, "gruen", 0, p + "StrichG")
            s.box(mitte - 16, 0, 32, 32, "grau", 0.8, p + "Spaeter")
            s.box(mitte - 16, 0, 32, 32, "gruen", 0.8, p + "Fertig")
            s.box(mitte - 12, 4, 24, 24, "bg", 0.6, p + "Loch")
            s.box(mitte - 4, 12, 8, 8, "gruen", 0.2, p + "Kern")
            s.text(p + "Name", "punkt", mitte - spalte // 2 + 4, 40, spalte - 8, 48)
            s.text(p + "NameJetzt", "punktJetzt", mitte - spalte // 2 + 4, 40, spalte - 8, 48)
        s.zu()


def stand(g):
    s = g.auf("stand", 0, 0, BREIT, STAND_H)
    leiste(s)
    s.text("sKopf", "art", 32, 232, 880, 24)
    s.text("sZitat", "satz", 32, 264, 880, 80)
    s.box(952, 232, 296, 272, "buehne", 0.5, "sBuehne")
    s.bild("sBild", 980, 240, 240, 240)
    s.text("sBildName", "mitte", 960, 476, 280, 24)
    for i, x in ((1, 32), (2, 480)):
        p = "t%d" % i
        k = s.auf(p, x, 344, 432, 240)
        k.box(0, 0, 432, 240, "flaeche", 0.5)
        k.text(p + "Art", "art", 16, 8, 400, 24)            # fuer wen, dahinter die Geschichte
        k.text(p + "Was", "was", 16, 32, 400, 32)            # was zu tun ist
        k.text(p + "Anleitung", "anleitung", 16, 64, 400, 64)
        k.text(p + "Stand", "stand", 16, 128, 400, 64)       # je Ziel eine Zeile
        k.box(16, 232, 400, 4, "grau", 0.1, p + "Spur")
        k.box(16, 232, 400, 4, "gruen", 0.1, p + "Balken")
        k.box(16, 192, 104, 32, "grau", 0.5, p + "SoFlaeche")
        k.box(16, 192, 104, 32, "linie", 0.5, p + "SoHell")
        k.text(p + "SoText", "mitte", 16, 192, 104, 32)
        k.knopf(p + "SoKnopf", 16, 192, 104, 32, "onClickHwvS%d" % i)
        k.box(128, 192, 152, 32, "grau", 0.5, p + "TauschFlaeche")
        k.box(128, 192, 152, 32, "linie", 0.5, p + "TauschHell")
        k.text(p + "TauschText", "mitte", 128, 192, 152, 32)
        k.knopf(p + "TauschKnopf", 128, 192, 152, 32, "onClickHwvT%d" % i)
        k.zu()
    k = s.auf("gem", 32, 592, 1216, 48)
    k.box(0, 0, 1216, 48, "flaeche", 0.5)
    k.text("gemArt", "art", 16, 12, 160, 24)
    k.text("gemText", "zeile", 184, 8, 824, 32)
    k.text("gemStand", "wert", 1024, 12, 176, 24)
    k.zu()
    k = s.auf("warte", 32, 344, 880, 240)
    k.box(0, 0, 880, 240, "flaeche", 0.5)
    k.text("warteText", "lang", 24, 24, 832, 176)
    k.zu()

    r = s.auf("rechnung", 32, 656, 1216, 56)
    r.text("rText", "zeile", 0, 0, 600, 32)
    r.text("rGrund", "label", 0, 32, 600, 24)
    r.box(773, -3, 302, 62, "hell", 0.65, "hRand")
    r.box(776, 0, 296, 56, "gruen", 0.5, "hGruen")
    r.box(776, 0, 296, 56, "grau", 0.5, "hGrau")
    r.text("hDunkel", "knopfDunkel", 776, 0, 296, 56)
    r.text("hAus", "knopfAus", 776, 0, 296, 56)
    r.knopf("hKnopf", 776, 0, 296, 56, "onClickHwvHaupt")
    r.box(1088, 0, 128, 56, "flaeche", 0.5, "mFlaeche")
    r.box(1088, 0, 128, 56, "hover", 0.5, "mHell")
    r.text("mText", "knopfHell", 1088, 0, 128, 56)
    r.knopf("mKnopf", 1088, 0, 128, 56, "onClickHwvMehr")
    r.zu()

    for i, x in ((1, 32), (2, 448), (3, 864)):
        p = "m%d" % i
        k = s.auf(p, x, 728, 384, 56)
        k.box(0, 0, 384, 56, "flaeche", 0.5)
        k.box(0, 0, 384, 56, "hover", 0.5, p + "Hell")
        k.text(p + "Text", "knopfHell", 8, 4, 368, 32)
        k.text(p + "TextMitte", "knopfHell", 8, 0, 368, 56)
        k.text(p + "TextRot", "knopfRot", 8, 0, 368, 56)
        k.text(p + "Aus", "knopfAus", 8, 4, 368, 32)
        k.text(p + "Grund", "grund", 8, 32, 368, 24)
        k.knopf(p + "Knopf", 0, 0, 384, 56, "onClickHwvM%d" % i)
        k.zu()
    s.zu()


zeilen = []
g = Gruppe(zeilen, "fenster", 0, 0, BREIT, HOCH, 2)
g.box(0, 0, BREIT, STAND_H, "bg", 0.8, "fBgStand")
g.box(0, 0, BREIT, HOCH, "bg", 0.8, "fBgWahl")
g.text("fTitel", "titel", 32, 32, 1024, 40)
g.text("fSub", "sub", 32, 80, 1024, 24)
g.box(1104, 32, 160, 40, "flaeche", 0.5, "fZuHell")
g.text("fZuText", "still", 1104, 32, 144, 40)
g.knopf("fZuKnopf", 1104, 32, 160, 40, "onClickHwvZu")
auswahl(g)
karten(g)
stand(g)
wie(g)
g.text("fFuss", "fuss", 32, 792, 1216, 48)

x = ['<?xml version="1.0" encoding="utf-8" standalone="no" ?>',
     '<!-- ERZEUGT von tools/make-vorhaben-gui.py - nicht von Hand aendern. Inhalt: scripts/jahr/JPFenster.lua. -->',
     '<GUI onOpen="hwvOnOpen" onClose="hwvOnClose">',
     '    <GuiElement profile="newLayer"/>',
     '    <Bitmap profile="dialogFullscreenBg"/>',
     '',
     '    <GuiElement profile="hwvFenster" id="dialogElement">'] + zeilen + ['    </GuiElement>', '</GUI>']

basis = [
    ("hwvFenster", "baseReference", [("size", "%dpx %dpx" % (BREIT, HOCH)), ("anchors", "0.5 0.5 0.5 0.5"), ("pivot", "0.5 0.5")]),
    ("hwvUnten", "baseReference", [("anchors", "0 0 0 0"), ("pivot", "0 0")]),
    # das Knopfbild bleibt in allen Zustaenden unsichtbar (sonst wird es weiss); die Flaeche liegt dahinter
    ("hwvKnopf", "hwvUnten", [(n, "0 0 0 0") for n in ("imageColor", "imageFocusedColor", "imageHighlightedColor",
                                                          "imageSelectedColor", "imagePressedColor", "imageDisabledColor")]),
]
p = ['<?xml version="1.0" encoding="utf-8" standalone="no" ?>', '<GUIProfiles>',
     '    <!-- ERZEUGT von tools/make-vorhaben-gui.py. Masse fuer 1920 x 1080, Vorsilbe hwv. -->']
for name, extends, werte in basis + [(n, e, w) for n, (e, w) in sorted(profile.items())]:
    p.append('    <Profile name="%s" extends="%s">' % (name, extends))
    p += ['        <%s value="%s" />' % (k, v) for k, v in werte]
    p.append('    </Profile>')
p.append('</GUIProfiles>')

for datei, inhalt in (("HWVorhabenDialog.xml", x), ("vorhabenProfiles.xml", p)):
    with open(os.path.join(root, "gui", datei), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(inhalt) + "\n")
print("ok", len(x), len(p))
