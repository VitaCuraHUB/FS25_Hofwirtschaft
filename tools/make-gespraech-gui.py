# Erzeugt gui/JPGespraech.xml und gui/JPGespraechProfile.xml (Fenster des Gespraechs, Logik: scripts/jahr/JPGespraech.lua).
# Aufbau von unten nach oben, damit nichts zur Laufzeit verschoben werden muss: Fach 1 ist die unterste Antwort;
# Flaeche, Name und Satz gibt es je Antwortzahl (1-4) und je Satzlaenge (k = zwei Zeilen, l = vier Zeilen).
import os

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BREIT, RAND, ZEILE, LUECKE = 900, 28, 54, 8
SATZ = {"k": 62, "l": 122}

x = []
a = x.append
a('<?xml version="1.0" encoding="utf-8" standalone="no" ?>')
a('<!-- ERZEUGT von tools/make-gespraech-gui.py - nicht von Hand aendern. Inhalt: scripts/jahr/JPGespraech.lua. -->')
a('<GUI onOpen="jpgOnOpen" onClose="jpgOnClose">')
a('    <GuiElement profile="newLayer"/>')
a('')
a('    <GuiElement profile="jpgFenster" id="dialogElement" position="0px 48px">')
antworten_unten = 20
for n in range(1, 5):
    satz_unten = antworten_unten + n * (ZEILE + LUECKE) - LUECKE + 16
    for art, hoch in SATZ.items():
        name_unten = satz_unten + hoch + 6
        gesamt = name_unten + 26 + 20
        a('        <RoundCorner profile="jpgFlaeche" id="jpgFlaeche_%d%s" position="0px 0px" size="%dpx %dpx"/>' % (n, art, BREIT, gesamt))
        a('        <Text profile="jpgName" id="jpgName_%d%s" position="%dpx %dpx" text=""/>' % (n, art, RAND, name_unten))
        a('        <Text profile="%s" id="jpgText_%d%s" position="%dpx %dpx" text=""/>'
          % ("jpgSatz" if art == "l" else "jpgSatzKurz", n, art, RAND, satz_unten))
for f in range(1, 5):
    y = antworten_unten + (f - 1) * (ZEILE + LUECKE)
    a('')
    a('        <RoundCorner profile="jpgTafel" id="jpgTafel%d" position="16px %dpx"/>' % (f, y))
    a('        <RoundCorner profile="jpgHell" id="jpgHell%d" position="16px %dpx"/>' % (f, y))
    a('        <Text profile="jpgLabel" id="jpgLabel%d" position="34px %dpx" text=""/>' % (f, y))
    a('        <Text profile="jpgLabelAus" id="jpgLabelAus%d" position="34px %dpx" text=""/>' % (f, y))
    a('        <Text profile="jpgLabelHoch" id="jpgLabelHoch%d" position="34px %dpx" text=""/>' % (f, y + 23))
    a('        <Text profile="jpgGrund" id="jpgGrund%d" position="34px %dpx" text=""/>' % (f, y + 5))
    a('        <Text profile="jpgPreis" id="jpgPreis%d" position="%dpx %dpx" text=""/>' % (f, BREIT - 34 - 200, y))
    a('        <Button profile="jpgKnopf" id="jpgKnopf%d" position="16px %dpx" text="" onClick="onClickJpg%d"/>' % (f, y, f))
a('    </GuiElement>')
a('</GUI>')

def profil(name, werte, extends="baseReference"):
    out = ['    <Profile name="%s" extends="%s">' % (name, extends)]
    out += ['        <%s value="%s" />' % (k, v) for k, v in werte]
    out.append('    </Profile>')
    return out

def flaeche(breit, hoch, farbe, ecke="1"):
    return [("size", "%dpx %dpx" % (breit, hoch)), ("color", farbe), ("cornerSize", ecke)]

def schrift(breit, hoch, gr, farbe, ausricht="left", mitte="middle", fett="false", zeilen="1"):
    w = [("size", "%dpx %dpx" % (breit, hoch)), ("textMaxWidth", "%dpx" % breit), ("textSize", "%dpx" % gr),
         ("textBold", fett), ("textColor", farbe), ("textAlignment", ausricht), ("textVerticalAlignment", mitte),
         ("textMaxNumLines", zeilen)]
    if zeilen == "1":
        w += [("textLayoutMode", "resize"), ("textMinSize", "15px")]
    return w

UNTEN = [("anchors", "0 0 0 0"), ("pivot", "0 0")]
p = ['<?xml version="1.0" encoding="utf-8" standalone="no" ?>',
     '<GUIProfiles>',
     '    <!-- ERZEUGT von tools/make-gespraech-gui.py. Masse fuer 1920 x 1080, Vorsilbe jpg. -->']
p += profil("jpgFenster", [("size", "%dpx 470px" % BREIT), ("anchors", "0.5 0.5 0 0"), ("pivot", "0.5 0")])
p += profil("jpgUnten", UNTEN)
p += profil("jpgFlaeche", flaeche(BREIT, 300, "0.012 0.012 0.015 0.90"), "jpgUnten")
p += profil("jpgTafel", flaeche(BREIT - 32, ZEILE, "0.055 0.055 0.062 0.80", "0.6"), "jpgUnten")
p += profil("jpgHell", flaeche(BREIT - 32, ZEILE, "0.17 0.17 0.19 0.95", "0.6"), "jpgUnten")
p += profil("jpgName", schrift(BREIT - 2 * RAND, 26, 18, "0.66 0.82 0.28 1", fett="true"), "jpgUnten")
p += profil("jpgSatz", schrift(BREIT - 2 * RAND, SATZ["l"], 24, "0.93 0.93 0.94 1", mitte="top", zeilen="4"), "jpgUnten")
p += profil("jpgSatzKurz", schrift(BREIT - 2 * RAND, SATZ["k"], 24, "0.93 0.93 0.94 1", mitte="top", zeilen="2"), "jpgUnten")
p += profil("jpgLabel", schrift(600, ZEILE, 21, "0.88 0.88 0.90 1"), "jpgUnten")
p += profil("jpgLabelAus", schrift(600, ZEILE, 21, "0.22 0.22 0.24 1"), "jpgUnten")
p += profil("jpgLabelHoch", schrift(600, 27, 21, "0.22 0.22 0.24 1"), "jpgUnten")
p += profil("jpgGrund", schrift(600, 19, 15, "0.33 0.30 0.26 1"), "jpgUnten")
p += profil("jpgPreis", schrift(200, ZEILE, 21, "0.88 0.88 0.90 1", ausricht="right"), "jpgUnten")
# ohne eigene Bildfarbe malt das Spiel den Knopf weiss; er liegt unsichtbar ueber der Zeile
p += profil("jpgKnopf", [("imageColor", "0 0 0 0"), ("imageFocusedColor", "0 0 0 0"), ("imageHighlightedColor", "0 0 0 0"),
                         ("imageSelectedColor", "0 0 0 0"), ("imagePressedColor", "0 0 0 0"),
                         ("imageDisabledColor", "0 0 0 0"), ("size", "%dpx %dpx" % (BREIT - 32, ZEILE))], "jpgUnten")
p.append('</GUIProfiles>')

for name, zeilen in (("JPGespraech.xml", x), ("JPGespraechProfile.xml", p)):
    with open(os.path.join(root, "gui", name), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(zeilen) + "\n")
print("gui/JPGespraech.xml, gui/JPGespraechProfile.xml geschrieben")
