-- btr V1: Unwetter aus dem Spielwetter (Entscheidung 3): Haeufigkeit, Lage, Hagel, Sturm, Rueckfall, Schalter, Speichern, Texte.
-- Das Wetter ist nachgebaut nach MK Weather.lua / WeatherObject.lua / WeatherInstance.lua (tests/btr/stubs.lua, Wetter-Attrappe).
local K = BtrWetterCalc
local W
-- Naeherung mit Toleranz (T.near hat eine feste, sehr enge Toleranz)
local function nahe(ist, soll, text, tol)
    return T.ok(type(ist) == "number" and math.abs(ist - soll) <= (tol or 0.0001), string.format("%s: erwartet %s +- %s, ist %s", text, tostring(soll), tostring(tol or 0.0001), tostring(ist)))
end
local farm, farm2

local function neu(o)
    o = o or {}
    reloadMod(o)
    Stub.start()
    Stub.einfuehrungAus()
    HW.settings.setOn("V4", false)
    HW.settings.set("V1", "ereignisChance", 0)         -- der Wuerfel (Maschine, Tier) soll nicht stoeren
    HW.settings.introStart["V1"] = -100                 -- Sperrfrist vorbei
    W = HWBtr.Wetter
    farm = g_farmManager:getFarmById(1)
    farm2 = g_farmManager:getFarmById(2)
    farm.booked, farm2.booked = {}, {}
end
local function summe(f, stat)
    local s = 0
    for _, b in ipairs(f.booked) do if b.stat == stat then s = s + b.amount end end
    return s
end
-- Hof 1: Weizen im Wachstum (10 ha), Weizen erntereif (20 ha), Weizen abgeerntet (8 ha), Kartoffeln (5 ha), Gras (6 ha)
local WERT_F11, WERT_F12, WERT_F14 = 29993, 59986, 45843           -- ha * L/qm * 10.000 * Preis
local function felderHof1()
    for i = 1, 5 do Stub.addFarmland(i, 1, 100000) end
    Stub.addFeld(1, 10, 3, 6, 100, 100, 11)      -- greenBig: empfindlich
    Stub.addFeld(2, 20, 3, 8, 600, 100, 12)      -- harvestReady: empfindlich
    Stub.addFeld(3, 8, 3, 10, 1100, 100, 13)     -- harvested: nicht
    Stub.addFeld(4, 5, 5, 5, 1600, 100, 14)      -- Kartoffeln greenBig: empfindlich
    Stub.addFeld(5, 6, 9, 3, 2100, 100, 15)      -- Gras: wachsendes Gras ist nicht gemeint
end
local function stundeVor(h) Stub.wetterVor(10, h) end

-- ------------------------------------------------------------------ Rechenlogik rein (BtrWetterCalc)
neu()
T.eq(K.hash01(1, 2, 3, 4), K.hash01(1, 2, 3, 4), "Zufall: gleiche Eingabe, gleiches Ergebnis")
T.ok(K.hash01(1, 2, 3, 4) ~= K.hash01(1, 2, 3, 5), "Zufall: andere Eingabe, anderes Ergebnis")
local u = K.hash01(2400000000, 1, 12, 1)
T.ok(u > 0 and u < 1, "Zufall liegt zwischen 0 und 1")
do   -- Gleichverteilung und keine Kopplung der drei Zahlen eines Feldes (ein reines MINSTD hatte u2 = u1 + Konstante)
    local n, kl, sum2, kopp = 4000, 0, 0, 0
    for i = 1, n do
        local k = 2400000000 + i * 7200000
        local u1, u2 = K.hash01(k, 1, 12, 1), K.hash01(k, 1, 12, 2)
        if u1 < 0.25 then kl = kl + 1; sum2 = sum2 + u2 end
        kopp = kopp + (u1 - 0.5) * (u2 - 0.5)
    end
    nahe(kl / n, 0.25, "Zufall: 25 % liegen unter 0,25", 0.03)
    nahe(sum2 / math.max(kl, 1), 0.5, "Zufall: unter u1 < 0,25 ist u2 trotzdem gleichverteilt (Mittel 0,5)", 0.05)
    nahe(kopp / n, 0, "Zufall: u1 und u2 hangen nicht zusammen", 0.01)
end
T.eq(K.kennung(10, 3600000), 10 * 86400000 + 3600000, "Kennung = Tag * 86.400.000 + Tageszeit")
-- naechstes Unbehandeltes
local items = { { key = 100, typ = "SUN" }, { key = 200, typ = "HAIL" }, { key = 300, typ = "HAIL" }, { key = 400, typ = "TWISTER" } }
local gesucht = { HAIL = true, TWISTER = true }
T.eq(K.naechstesUnbehandeltes(items, 250, nil, gesucht).key, 200, "erstes begonnenes Unwetter")
T.eq(K.naechstesUnbehandeltes(items, 250, 200, gesucht), nil, "schon behandelt: nichts")
T.eq(K.naechstesUnbehandeltes(items, 350, 200, gesucht).key, 300, "danach das naechste")
T.eq(K.naechstesUnbehandeltes(items, 150, nil, gesucht), nil, "noch nicht begonnen: nichts")
T.eq(K.naechstesUnbehandeltes({}, 500, nil, gesucht), nil, "leere Vorhersage")
-- Haeufigkeit je Jahr: gleiche Rechnung wie wetter.py aus data/maps/mapEU/config/environment.xml (2,08 / 0,42 bei einem Tag je Monat)
local saisons = BtrGame.saisons()
T.eq(#saisons, 4, "vier Jahreszeiten gelesen")
nahe(K.jahresEreignisse(saisons, "HAIL", 1), 2.08, "Hagel: 2,08 Ereignisse im Jahr bei 1 Tag je Monat", 0.01)
nahe(K.jahresEreignisse(saisons, "HAIL", 3), 6.23, "Hagel: 6,23 bei 3 Tagen je Monat", 0.01)
nahe(K.jahresEreignisse(saisons, "TWISTER", 1), 0.42, "Twister: 0,42 im Jahr", 0.01)
nahe(K.jahresEreignisse(saisons, "THUNDER", 1), 0, "Gewitter gibt es in den Grundkarten nicht", 0.0001)
T.eq(K.jahresEreignisse({}, "HAIL", 1), 0, "keine Wettertabelle: 0")
-- ein Ereignis darf das Jahresmittel nie veraendern
nahe(K.jeEreignis(2.0, 2.08) * 2.08, 0.02, "Jahresmittel 2 % = Ereignisse * Rate", 0.00001)
nahe(K.jeEreignis(2.0, 6.23) * 6.23, 0.02, "Jahresmittel gilt auch bei 3 Tagen je Monat", 0.00001)
T.eq(K.jeEreignis(2.0, 0), 0, "ohne Ereignisse keine Rate")
-- Modus
local function modus(katastrophen, nH, nS, rueck, an) local h, s = K.modus({ katastrophen = katastrophen, nHagel = nH, nSturm = nS, rueckfall = rueck, wetterAn = an }) return h .. "/" .. s end
T.eq(modus("an", 2, 0.4, 0, 1), "wetter/wetter", "Katastrophen an, Karte mit Hagel und Twister")
T.eq(modus("aus", 0, 0, 0, 1), "keiner/keiner", "Katastrophen aus: kein Hagel, kein Sturm")
T.eq(modus("aus", 2, 0.4, 1, 1), "keiner/keiner", "Katastrophen aus gilt auch mit Rueckfall-Schalter")
T.eq(modus("sichtbar", 2, 0.4, 0, 1), "keiner/keiner", "nur sichtbar (keine Zerstoerung): kein Geldschaden")
T.eq(modus("an", 0, 0, 0, 1), "keiner/keiner", "Karte ohne Hagelwetter, kein Rueckfall")
T.eq(modus("an", 0, 0, 1, 1), "rueckfall/keiner", "Karte ohne Hagelwetter, Rueckfall an")
T.eq(modus("unbekannt", 2, 0, 0, 1), "wetter/keiner", "Zustand unbekannt: nach den Wettertabellen")
T.eq(modus("aus", 0, 0, 0, 0), "wuerfel/keiner", "wetterAn = 0: alter Wuerfel, unabhaengig vom Wetter")
-- Schwere
local fv, fd = K.schwere(57, 51.75, 3 * 3600000, 2 * 3600000)
nahe(fv, 57 / 51.75, "Wind 57 von Mittel 51,75"); nahe(fd, 1.5, "3 Stunden = 1,5 fache Dauer")
fv, fd = K.schwere(nil, nil, nil, nil)
T.eq(fv, 1, "ohne Wind: durchschnittlich"); T.eq(fd, 1, "ohne Dauer: durchschnittlich")
fv, fd = K.schwere(200, 50, 99 * 3600000, 3600000)
T.eq(fv, 1.6, "Wind nach oben begrenzt"); T.eq(fd, 1.6, "Dauer nach oben begrenzt")
-- Hagel eines Hofs
local felder = { { id = 11, ha = 10, wert = 30000 }, { id = 12, ha = 20, wert = 60000 }, { id = 14, ha = 5, wert = 45000 } }
local opt = { treffer = 25, feldMax = 50, ereignisMax = 15 }
local e1 = { key = 864000000, farmId = 1, fv = 1, fd = 1, rate = 0.0096 }
local r1, r2 = K.hagel(felder, e1, opt), K.hagel(felder, e1, opt)
T.eq(r1.schaden, r2.schaden, "Hagel: gleiches Ereignis, gleicher Schaden (nachrechenbar)")
T.eq(r1.haGesamt, 35, "Hagel: gefaehrdete Flaeche"); T.eq(r1.wert, 135000, "Hagel: gefaehrdeter Wert")
local summeListe = 0
for _, l in ipairs(r1.liste) do summeListe = summeListe + l.schaden end
T.ok(math.abs(summeListe - r1.schaden) <= #r1.liste or r1.schaden == math.floor(135000 * 0.15 + 0.5), "Hagel: Schaden = Summe der Felder (oder Ereignisdeckel)")
T.eq(K.hagel({}, e1, opt).schaden, 0, "Hagel ohne Felder: kein Schaden")
T.eq(K.hagel(felder, { key = 1, farmId = 1, rate = 0 }, opt).schaden, 0, "Rate 0: kein Schaden")
-- Mittelwert ueber viele Ereignisse = rate * Wert (Jahresmittel haengt nicht vom Zufall der Verteilung ab)
do
    local n, s, maxFeld, maxEv = 3000, 0, 0, 0
    for i = 1, n do
        local r = K.hagel(felder, { key = 864000000 + i * 7919, farmId = 1, fv = 1, fd = 1, rate = 0.0096 }, opt)
        s = s + r.schaden
        if r.schaden > maxEv then maxEv = r.schaden end
        for _, l in ipairs(r.liste) do if l.grad > maxFeld then maxFeld = l.grad end end
    end
    nahe(s / n, 0.0096 * 135000, "Hagel: Mittel je Ereignis = Rate x Wert (1.296)", 0.06 * 1296 + 1)
    T.ok(maxFeld <= 0.5 + 1e-9, "Hagel: nie mehr als 50 % eines Feldes")
    T.ok(maxEv <= 135000 * 0.15 + 1, "Hagel: nie mehr als 15 % des Wertes je Ereignis")
end
-- Erstattung: Eigenanteil und Bagatellgrenze
T.eq(K.erstattung(true, 5000, 10, 200), 4500, "Erstattung 90 %")
T.eq(K.erstattung(true, 150, 10, 200), 0, "unter der Bagatellgrenze zahlt niemand"); T.eq(K.erstattung(true, 150, 10, 0), 135, "ohne Bagatellgrenze (Vorgabe) zahlt die Versicherung jeden Schaden")
T.eq(K.erstattung(false, 5000, 10, 200), 0, "nicht gedeckt: nichts")
T.eq(K.erstattung(true, 0, 10, 200), 0, "kein Schaden: nichts")
-- Sturm
nahe(K.abstandStrecke(0, 10, -5, 0, 5, 0), 10, "Abstand zur Strecke (Mitte)")
nahe(K.abstandStrecke(20, 0, -5, 0, 5, 0), 15, "Abstand zum Endpunkt")
nahe(K.abstandStrecke(3, 4, 0, 0, 0, 0), 5, "Strecke aus einem Punkt")
local feldKreis = { ha = 10, x = 0, z = 100 }                -- 10 ha = Kreis mit 178,4 m Radius
T.ok(K.sturmTrifft(feldKreis, -50, 0, 50, 0, 60), "Twister 100 m vom Mittelpunkt: trifft (Radius 178 + Schneise)")
T.ok(not K.sturmTrifft(feldKreis, -50, -300, 50, -300, 60), "Twister 400 m entfernt: trifft nicht")
local sr = K.sturm({ { ha = 10, wert = 30000 }, { ha = 5, wert = 0 } }, 0.35)
T.eq(sr.schaden, 10500, "Sturm: 35 % von 30.000 (Rechenfunktion mit eigenem Grad)"); T.eq(sr.felder, 1, "Sturm: nur Felder mit Wert")
-- Wert und Empfindlichkeit
T.eq(K.feldWert(10, 0.89, 0.337, 3000), WERT_F11, "Ertragswert Weizen 10 ha")
T.eq(K.feldWert(10, nil, nil, 3000), 30000, "ohne Spieldaten: Ersatzwert je ha")
T.eq(K.feldWert(0, 0.89, 0.337, 3000), 0, "ohne Flaeche: 0")
T.ok(K.anfaellig(4, 4, 8) and K.anfaellig(8, 4, 8), "greenMiddle bis harvestReady sind empfindlich")
T.ok(not K.anfaellig(3, 4, 8) and not K.anfaellig(9, 4, 8) and not K.anfaellig(0, 4, 8), "junge, verdorrte und leere Felder nicht")
T.ok(not K.anfaellig(5, nil, 8), "Frucht ohne Zerstoerungszustand ist nicht empfindlich")
-- Rueckfall
nahe(K.rueckfallChance(2, 6), 1 / 3, "Rueckfall: 2 Ereignisse auf 6 Monate = 1/3 je Monat")
T.eq(K.rueckfallChance(0, 6), 0, "Rueckfall ohne Ereignisse")
T.ok(K.rueckfallMonat(3) and K.rueckfallMonat(8) and not K.rueckfallMonat(9) and not K.rueckfallMonat(2), "Rueckfall: Maerz bis August")
-- Tierursache
do
    local s = 0
    for m = 1, 600 do if K.tierUrsache(m, 1, 40) == "seuche" then s = s + 1 end end
    nahe(s / 600, 0.7, "Tierursache: etwa 70 % Seuche, 30 % Brand", 0.06)
    T.eq(K.tierUrsache(5, 1, 40), K.tierUrsache(5, 1, 40), "Tierursache ist nachrechenbar")
end

-- ------------------------------------------------------------------ Lage aus dem Spiel
neu()
local l = W.lage()
T.eq(l.katastrophen, "an", "Katastrophen an"); T.eq(l.hagel, "wetter", "Hagel nach Wetter"); T.eq(l.sturm, "wetter", "Sturm nach Wetter")
nahe(l.nHagel, 2.08, "Lage: 2,08 Hagel im Jahr", 0.01); nahe(l.nSturm, 0.42, "Lage: 0,42 Twister im Jahr", 0.01)
nahe(l.windMittel, 51.75, "Lage: mittlerer Wind der Hagelvarianten 51,75", 0.01)
nahe(l.dauerMittelMs, 2 * 3600000, "Lage: mittlere Hageldauer 2 Stunden", 1)
neu({ tageProMonat = 3 })
nahe(W.lage().nHagel, 6.23, "3 Tage je Monat: dreimal so viele Ereignisse", 0.01)
neu({ katastrophen = "DISABLED" })
l = W.lage()
T.eq(l.katastrophen, "aus", "Katastrophen aus erkannt"); nahe(l.nHagel, 0, "Katastrophen aus: Hagelobjekte nicht verfuegbar, 0 im Jahr", 0.0001)
T.eq(l.hagel, "keiner", "Katastrophen aus: kein Hagel"); T.eq(l.sturm, "keiner", "Katastrophen aus: kein Sturm")
neu({ katastrophen = "VISUAL" })
T.eq(W.lage().katastrophen, "sichtbar", "dritter Zustand: sichtbar"); T.eq(W.lage().hagel, "keiner", "sichtbar: kein Geldschaden")
neu({ ohneHagel = true })
T.eq(W.lage().hagel, "keiner", "Karte ohne Hagelwetter: kein Hagel"); T.eq(W.lage().sturm, "wetter", "Twister bleibt")
HW.settings.set("V1", "hagelRueckfall", 1)
l = W.lage()
T.eq(l.hagel, "rueckfall", "Rueckfall-Schalter: Wuerfel-Hagel"); T.eq(l.nHagelWirk, 2, "Rueckfall: 2 Ereignisse im Jahr")
neu({ ohneWetter = true })
l = W.lage()
T.eq(l.hagel, "keiner", "ganz ohne Wettersystem: kein Hagel"); T.ok(not T.logHas("wirft"), "ganz ohne Wettersystem kein Fehler")
neu({ ohneWetter = true })
T.ok(pcall(W.pruefe), "Pruefung ohne Wettersystem wirft nicht")
-- Feld-Lesen: Spiel liefert Zustand erst nach update; Frucht ohne Beschreibung; Fruchtmanager fehlt
neu()
felderHof1()
local st = BtrGame.feldStand(1, 3000)
T.eq(#st, 5, "fuenf Felder des Hofs")
local nAnf = 0
for _, f in ipairs(st) do if f.anfaellig then nAnf = nAnf + 1 end end
T.eq(nAnf, 3, "drei empfindliche Felder (abgeerntet und Gras nicht)")
T.eq(st[1].wert, WERT_F11, "Wert Feld 11"); T.eq(st[4].wert, WERT_F14, "Wert Kartoffeln")
nahe(BtrGame.bestellteHa(1), 49, "bestellteHa zaehlt jetzt (Befund ab-04): 10+20+8+5+6 = 49 ha mit Frucht")
neu({ ohneFruchtManager = true })
felderHof1()
st = BtrGame.feldStand(1, 3000)
T.eq(st[1].wert, 30000, "ohne Fruchtbeschreibung: Ersatzwert 3.000 je ha"); T.ok(st[1].anfaellig, "ohne Fruchtbeschreibung: Frucht gilt als empfindlich")

-- ------------------------------------------------------------------ Hagel von Anfang bis Ende
neu()
felderHof1()
HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1)
HW.settings.introStart["V1"] = -100
farm.booked, farm2.booked = {}, {}
Stub.wetterStandard(); Stub.wetterZeit(10, 8)
W.start()
T.ok(HWBtr.Z.global.wetterLetzte >= 0, "Beobachtung gestartet")
stundeVor(12)
T.eq(summe(farm, "hwBtrDamage"), 0, "vor dem Hagel kein Schaden")
local gesendet = {}
local origNotice = HW.net.sendNotice
HW.net.sendNotice = function(farmId, stufe, key, args) gesendet[#gesendet + 1] = { farmId = farmId, stufe = stufe, key = key, args = args } end
stundeVor(14.5)
local schaden = -summe(farm, "hwBtrDamage")
local leist = summe(farm, "hwBtrPayout")
T.ok(schaden > 0, "Hagel bucht Schaden: " .. tostring(schaden))
T.ok(schaden <= (WERT_F11 + WERT_F12 + WERT_F14) * 0.15 + 1, "Hagel: hoechstens 15 % des empfindlichen Wertes")
T.eq(leist, math.floor(schaden * 0.9 + 0.5), "Voll erstattet 90 % (Eigenanteil 10 %)")
T.eq(summe(farm2, "hwBtrDamage"), 0, "Hof ohne Felder: kein Schaden")
local f1 = HWBtr.Z.farms[1]
T.ok(f1.letztesWetter ~= nil and f1.letztesWetter.art == "hagel" and f1.letztesWetter.schaden == schaden, "letztes Unwetter fuers Menue gemerkt")
T.ok(not f1.schadenImJahr, "Wetterschaden kostet keine Schadenfreiheit")
T.ok(T.logHas("Hagel (Kennung"), "Log erklaert den Hagel")
T.ok(T.logHas("von 3 empfindlichen Feldern") or T.logHas("keines getroffen"), "Log nennt die empfindlichen Felder (3, ohne abgeerntet und Gras)")
-- doppelt melden darf nichts doppelt buchen
g_messageCenter:publish(MessageType.WEATHER_CHANGED)
W.pruefe(); W.onHour(); Stub.update(61000)
T.eq(-summe(farm, "hwBtrDamage"), schaden, "dasselbe Unwetter wird nicht zweimal gebucht")
-- Meldung: eine ruhige Einblendung an den Hof
local n1 = 0
for _, g in ipairs(gesendet) do if g.farmId == 1 and string.find(g.key, "hw_btr_wetter_hagel", 1, true) then n1 = n1 + 1; T.eq(g.stufe, "wichtig", "Hagelmeldung ist eine wichtige Einblendung") end end
T.ok(n1 <= 1, "hoechstens eine Hagelmeldung")
for _, g in ipairs(gesendet) do
    local text = HW.menu.cell({ key = g.key, unpack(g.args) })
    T.ok(string.find(text, "%s", 1, true) == nil, "Meldung ohne offenen Platzhalter: " .. g.key .. " -> " .. text)
end
HW.net.sendNotice = origNotice
-- danach ein zweiter Hagel am naechsten Tag zaehlt wieder
Stub.wetterInstanz("HAIL", 11, 9, 1, 1)
Stub.wetterInstanz("SUN", 11, 10, 12, 1)
stundeVor(16.5); stundeVor(24)
Stub.wetterVor(11, 9.5)
local nachher = -summe(farm, "hwBtrDamage")
T.ok(nachher >= schaden, "zweites Unwetter wird gezaehlt")
T.ok(HWBtr.Z.global.wetterLetzte == K.kennung(11, 9 * 3600000), "letzte Kennung ist das zweite Unwetter")

-- gleiche Welt, gleiches Ereignis = gleicher Schaden (Zufall steckt nur in der Kennung)
local erster = schaden
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
farm.booked = {}
Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start(); stundeVor(14.5)
T.eq(-summe(farm, "hwBtrDamage"), erster, "gleiche Spielwelt, gleicher Schaden (nachrechenbar)")

-- ------------------------------------------------------------------ Pakete: Basis, ohne, ereignisOhne
local function hagelMit(paket, opts)
    neu(opts)
    felderHof1()
    if paket ~= "keine" then HW.plan.set(1, "btr_versicherung", paket) end
    Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
    farm.booked, farm2.booked = {}, {}
    Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start(); stundeVor(14.5)
end
hagelMit("basis")
T.eq(-summe(farm, "hwBtrDamage"), erster, "Basis: derselbe Schaden"); T.eq(summe(farm, "hwBtrPayout"), 0, "Basis erstattet keinen Hagel")
hagelMit("keine")
T.eq(-summe(farm, "hwBtrDamage"), erster, "ohne Versicherung: derselbe Schaden (Entscheidung 19.12.: trifft alle Hoefe)"); T.eq(summe(farm, "hwBtrPayout"), 0, "ohne Versicherung keine Leistung")
hagelMit("keine"); HW.settings.set("V1", "ereignisOhne", 0)
farm.booked = {}; Stub.wetterInstanz("HAIL", 11, 9, 1, 1); Stub.wetterInstanz("SUN", 11, 10, 12, 1); stundeVor(24); Stub.wetterVor(11, 9.5)
T.eq(summe(farm, "hwBtrDamage"), 0, "ereignisOhne = 0: Hof ohne Versicherung bleibt verschont")

-- ------------------------------------------------------------------ Schutz: Einfuehrung, Sperrfrist, Katastrophen aus, kein Hagel, Schalter
neu()
felderHof1()
HW.settings.introStart["V1"] = HW.month()          -- gerade erst angefangen: Sperrfrist laeuft
Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start(); stundeVor(14.5)
T.eq(summe(farm, "hwBtrDamage"), 0, "Sperrfrist: kein Hagelschaden"); T.ok(T.logHas("Schonzeit"), "Sperrfrist steht im Log")
-- Katastrophen aus: selbst wenn ein Hagel in der Vorhersage stuende (z. B. Schalter nach der Planung gedreht), nichts passiert
neu({ katastrophen = "DISABLED" })
felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1)
farm.booked = {}
local w = g_currentMission.environment.weather
Stub.wetterStandard(); Stub.wetterZeit(10, 8)
-- (die Attrappe laesst Hagel in DISABLED nicht zu; wir erzwingen den Fall mit einem eigenen Eintrag)
w.weatherObjects[Season.SUMMER][#w.weatherObjects[Season.SUMMER] + 1] = { weatherType = WeatherType.HAIL, weight = 1, index = #w.weatherObjects[Season.SUMMER] + 1,
    variations = { { weight = 1, minHours = 1, maxHours = 3, index = 1, wind = { windVelocity = 40 } } },
    getIsAvailable = function() return true end, getVariationByIndex = function(self, k) return self.variations[k] end }
W.start(); HW.settings.introStart["V1"] = -100
w.forecastItems = {}; Stub.wetterInstanz("SUN", 10, 0, 14, 1)
table.insert(w.forecastItems, { season = Season.SUMMER, objectIndex = #w.weatherObjects[Season.SUMMER], variationIndex = 1, startDay = 10, startDayTime = 14 * 3600000, duration = 7200000 })
Stub.wetterInstanz("SUN", 10, 16, 8, 1)
stundeVor(14.5)
T.eq(summe(farm, "hwBtrDamage"), 0, "Katastrophen aus: kein Schaden"); T.ok(T.logHas("ohne Wirkung"), "Katastrophen aus: Log sagt es")
-- Praemie: Hagel nur, wo es Hagel gibt
local function praemieVoll(opts)
    neu(opts)
    HW.settings.set("V1", "praemieHagelHa", 55)
    for i = 1, 5 do Stub.addFarmland(i, 1, 100000) end
    Stub.addFeld(1, 40, 3, 6, 100, 100, 11)
    HW.plan.set(1, "btr_versicherung", "voll")
    g_currentMission.environment.currentPeriod = 10
    Stub.nextMonth(1)
    return HWBtr.Z.farms[1].jahrespraemie
end
local mitHagel = praemieVoll()
T.eq(mitHagel, 600 + 40 * 55, "Vorgabe: 600 Mindestpraemie Maschinen + 40 ha x 55 Hagel und Sturm")
T.eq(praemieVoll({ katastrophen = "DISABLED" }), 600, "Katastrophen aus: keine Hagelpraemie")
T.eq(praemieVoll({ ohneHagel = true }), 600, "Karte ohne Hagelwetter: keine Hagelpraemie")
T.eq(HW.settings.get("V1", "praemieHagelHa"), 55, "Vorgabe der Hagelpraemie"); T.eq(HW.settings.get("V1", "hagelJahr"), 1.5, "Vorgabe Jahresmittel Hagel 1,5 %")
-- Rueckfall-Wuerfel nur mit Schalter, nur Maerz bis August, gleiche Schadenslogik
neu({ ohneHagel = true }); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll")
HW.settings.set("V1", "hagelRueckfall", 1); HW.settings.set("V1", "hagelRueckfallN", 6)    -- 6 Ereignisse je Jahr auf 6 Monate: jeder Hagelmonat
HW.settings.introStart["V1"] = -100
W.rng = function() return 0.0 end
farm.booked = {}
local monateMitHagel = {}
for _ = 1, 12 do
    Stub.nextMonth(1)
    local m = HW.monthOfYear(HW.month())
    if T.logHas(string.format("Rueckfall-Hagel (kein Hagelwetter auf der Karte), Monat %d", HW.month())) then monateMitHagel[#monateMitHagel + 1] = m end
end
table.sort(monateMitHagel)
T.eq(table.concat(monateMitHagel, ","), "3,4,5,6,7,8", "Rueckfall: genau in den Monaten Maerz bis August")
T.ok(summe(farm, "hwBtrDamage") < 0, "Rueckfall bucht Schaden mit derselben Logik wie der Spielhagel")
neu({ ohneHagel = true }); felderHof1()
W.rng = function() return 0.0 end
for _ = 1, 12 do Stub.nextMonth(1) end
T.ok(not T.logHas("Rueckfall-Hagel"), "ohne Schalter kein Rueckfall-Wuerfel")
W.rng = function() return math.random() end
-- Schalter wetterAn = 0: kein Hagel aus dem Wetter
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); HW.settings.set("V1", "wetterAn", 0)
Stub.nextMonth(1); HW.settings.introStart["V1"] = -100; farm.booked = {}
Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start(); stundeVor(14.5)
T.eq(summe(farm, "hwBtrDamage"), 0, "wetterAn = 0: der Spielhagel kostet nichts")

-- ------------------------------------------------------------------ Einfluss: Tage je Monat aendern nur die Haeufigkeit, nicht das Jahresmittel
do
    local r1x = K.jeEreignis(2.0, W.lage().nHagel)
    neu({ tageProMonat = 3 })
    local r3x = K.jeEreignis(2.0, W.lage().nHagel)
    nahe(r1x / r3x, 3, "bei drei Tagen je Monat ist jedes Ereignis ein Drittel so schwer", 0.02)
end

-- ------------------------------------------------------------------ Neustart mitten im Hagel zaehlt nicht doppelt
neu()
felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
farm.booked = {}
Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start(); stundeVor(14.5)
local vorNeustart = -summe(farm, "hwBtrDamage")
T.ok(vorNeustart > 0, "Hagel vor dem Neustart")
Stub.save()
T.ok(VFS["save/savegame9/hofwirtschaft.xml"]["hofwirtschaft.btr.wetter#letzte"] ~= nil, "letzte Kennung gespeichert")
local kennung = HWBtr.Z.global.wetterLetzte
neu({ keepFiles = true })
T.eq(HWBtr.Z.global.wetterLetzte, kennung, "letzte Kennung nach dem Laden")
felderHof1(); farm.booked = {}
Stub.wetterStandard(); Stub.wetterZeit(10, 14.5); table.remove(g_currentMission.environment.weather.forecastItems, 1)   -- Spielstand mitten im Hagel
Stub.wetterInit()
W.pruefe()
T.eq(summe(farm, "hwBtrDamage"), 0, "Neustart im laufenden Hagel: nicht noch einmal gebucht")
-- neue Mod in altem Spielstand mitten im Hagel: erste Beobachtung zaehlt nur, was danach beginnt
neu()
felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
farm.booked = {}
HWBtr.Z.global.wetterLetzte = -1
Stub.wetterStandard(); Stub.wetterZeit(10, 14.5); table.remove(g_currentMission.environment.weather.forecastItems, 1)
Stub.wetterInit(); W.pruefe()
T.eq(summe(farm, "hwBtrDamage"), 0, "Mod neu im laufenden Hagel: zaehlt erst, was danach beginnt"); T.ok(T.logHas("Beobachtung beginnt"), "erste Beobachtung im Log")

-- ------------------------------------------------------------------ Sturm: nur wo er vorbeizieht, keine zweite Abbuchung
local function sturmLauf(farmId1Trifft)
    neu()
    felderHof1()
    HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
    farm.booked, farm2.booked = {}, {}
    local w2 = g_currentMission.environment.weather
    w2.forecastItems = {}
    Stub.wetterZeit(10, 8)
    Stub.wetterInstanz("SUN", 10, 0, 14, 1)
    Stub.wetterInstanz("TWISTER", 10, 14, 4, 1)
    Stub.wetterInstanz("SUN", 10, 18, 8, 1)
    W.start()
    Stub.twister.x, Stub.twister.z = -400, 100
    stundeVor(14.5)
    T.ok(HWBtr.Z.global.sturm ~= nil, "Twister beginnt: laufender Sturm gemerkt")
    if farmId1Trifft then
        -- zieht in Schritten ueber Feld 11 (Mitte 100/100, Radius 178 m) und Feld 12 (Mitte 600/100, Radius 252 m)
        for _, x in ipairs({ -200, -50, 100, 300, 600 }) do Stub.twister.x, Stub.twister.z = x, 100; stundeVor(15); Stub.update(61000) end
    else
        for _, x in ipairs({ -900, -950, -1000 }) do Stub.twister.x, Stub.twister.z = x, 3000; Stub.update(61000) end
    end
    stundeVor(18.5)
end
sturmLauf(true)
T.ok(HWBtr.Z.global.sturm == nil, "Sturm vorbei: Zustand aufgeraeumt")
T.eq(summe(farm, "hwBtrDamage"), 0, "Sturm: KEINE Abbuchung (das Spiel zerstoert die Frucht selbst)")
local sturmErst = summe(farm, "hwBtrPayout")
-- getroffen: Feld 11 (empfindlich, 29.993) und 12 (59.986), Feld 14/15 weit weg; 10 % von 89.979 = 8.998, davon 90 %
T.eq(sturmErst, math.floor(math.floor((WERT_F11 + WERT_F12) * 0.10 + 0.5) * 0.9 + 0.5), "Sturm: Leistung = 90 % von 10 % des Fruchtwerts der getroffenen Felder")
T.eq(summe(farm2, "hwBtrPayout"), 0, "Hof 2 nicht getroffen")
T.eq(HWBtr.Z.farms[1].letztesWetter.art, "sturm", "Sturm als letztes Unwetter gemerkt")
sturmLauf(false)
T.eq(summe(farm, "hwBtrPayout"), 0, "Twister weit weg: keine Leistung"); T.ok(T.logHas("kein Feld getroffen"), "Log: kein Feld getroffen")
-- Sturm ueber mehrere Minuten ueber Neustart hinweg
neu()
felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
local w3 = g_currentMission.environment.weather
w3.forecastItems = {}; Stub.wetterZeit(10, 8)
Stub.wetterInstanz("SUN", 10, 0, 14, 1); Stub.wetterInstanz("TWISTER", 10, 14, 4, 1); Stub.wetterInstanz("SUN", 10, 18, 8, 1)
W.start(); Stub.twister.x, Stub.twister.z = 100, 100
stundeVor(14.5)
T.ok(next(HWBtr.Z.global.sturm.treffer) ~= nil, "Twister ueber Feld 11: Treffer gemerkt")
Stub.save()
local text = VFS["save/savegame9/hofwirtschaft.xml"]["hofwirtschaft.btr.wetter#sturm"]
T.ok(text ~= nil and string.find(text, "1:11", 1, true) ~= nil, "laufender Sturm gespeichert: " .. tostring(text))
neu({ keepFiles = true })
T.ok(HWBtr.Z.global.sturm ~= nil and HWBtr.Z.global.sturm.treffer["1:11"], "laufender Sturm nach dem Laden")
-- ohne Versicherung: Sturm bucht nichts, Meldung sagt es
neu()
felderHof1()
local w4 = g_currentMission.environment.weather
w4.forecastItems = {}; Stub.wetterZeit(10, 8)
Stub.wetterInstanz("SUN", 10, 0, 14, 1); Stub.wetterInstanz("TWISTER", 10, 14, 4, 1); Stub.wetterInstanz("SUN", 10, 18, 8, 1)
HW.settings.introStart["V1"] = -100
W.start(); Stub.twister.x, Stub.twister.z = 100, 100
local ohne = {}
HW.net.sendNotice = function(farmId, stufe, key, args) ohne[#ohne + 1] = key end
stundeVor(14.5); stundeVor(18.5)
HW.net.sendNotice = origNotice
T.eq(summe(farm, "hwBtrPayout"), 0, "Sturm ohne Versicherung: keine Leistung")
T.ok(ohne[1] == "hw_btr_wetter_sturm_ohne", "Sturm ohne Versicherung: Meldung _ohne (" .. tostring(ohne[1]) .. ")")
-- kein Twister-Objekt: nichts passiert
neu({ ohneTwister = true })
T.eq(W.lage().sturm, "keiner", "Karte ohne Twister: kein Sturm")

-- ------------------------------------------------------------------ Menue und Texte
local function wetter(text)
    for _, r in ipairs(HWBtr.Menu.bankRows(1)) do
        if r[1] == "hw_btr_l_unwetter" then
            if r[2] == text or (type(r[2]) == "table" and r[2].key == text) then return r end
        end
    end
    return nil
end
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1)
local function hatZeile(key)
    for _, r in ipairs(HWBtr.Menu.bankRows(1)) do if r.textKey == key then return r end end
    return nil
end
T.ok(wetter("hw_btr_w_hagel") ~= nil, "Menue: Wetterzeile mit Haeufigkeit")
neu({ katastrophen = "DISABLED" }); T.ok(wetter("hw_btr_w_aus") ~= nil, "Menue: Naturkatastrophen aus")
neu({ ohneHagel = true }); T.ok(wetter("hw_btr_w_keinhagel") ~= nil, "Menue: Karte ohne Hagel")
neu({ ohneHagel = true }); HW.settings.set("V1", "hagelRueckfall", 1); T.ok(wetter("hw_btr_w_hagel") ~= nil, "Menue: Rueckfall")
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start(); stundeVor(14.5)
local z = hatZeile("hw_btr_row_wetter_letztes_hagel")
T.ok(z ~= nil or HWBtr.Z.farms[1].letztesWetter == nil, "Menue: letztes Unwetter (wenn getroffen)")
-- Plan-Text je nach Lage
neu(); T.eq(HWBtr.versicherungText().key, "hw_btr_plan_versicherung_text_wetter", "Plan-Text: Wetter")
neu({ katastrophen = "DISABLED" }); T.eq(HWBtr.versicherungText().key, "hw_btr_plan_versicherung_text_ohnehagel", "Plan-Text: ohne Hagel")
neu(); HW.settings.set("V1", "wetterAn", 0); T.eq(HWBtr.versicherungText().key, "hw_btr_plan_versicherung_text", "Plan-Text: alter Wuerfel")
for _, opts in ipairs({ {}, { katastrophen = "DISABLED" } }) do
    neu(opts)
    local text2 = HW.menu.cell(HWBtr.versicherungText())
    T.ok(string.find(text2, "%s", 1, true) == nil, "Plan-Text ohne offenen Platzhalter: " .. text2)
end
-- alle neuen Textschluessel gibt es, in Deutsch und mit passender Platzhalterzahl
local texte = g_i18n.texts["FS25_Hofwirtschaft"]
local erwartet = {
    hw_btr_wetter_hagel = 5, hw_btr_wetter_hagel_klein = 3, hw_btr_wetter_hagel_ohne = 3, hw_btr_wetter_hagel_verschont = 0, hw_btr_wetter_schonzeit = 0,
    hw_btr_wetter_sturm = 4, hw_btr_wetter_sturm_klein = 2, hw_btr_wetter_sturm_ohne = 2,
    hw_btr_w_hagel = 1, hw_btr_w_aus = 0, hw_btr_w_keinhagel = 0,
    hw_btr_row_wetter_letztes_hagel = 3, hw_btr_row_wetter_letztes_sturm = 3, hw_btr_ursache_seuche = 0, hw_btr_ursache_brand = 0,
    hw_btr_plan_versicherung_text_wetter = 5, hw_btr_plan_versicherung_text_ohnehagel = 4,
}
for key, n in pairs(erwartet) do
    T.ok(texte[key] ~= nil, "Text vorhanden: " .. key)
    if texte[key] ~= nil then
        local _, anz = string.gsub(string.gsub(texte[key], "%%%%", ""), "%%s", "")
        T.eq(anz, n, "Platzhalter in " .. key)
    end
end

-- ------------------------------------------------------------------ Tierfall mit Ursache (nachvollziehbar)
neu()
Stub.addHusbandry(1, 40); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1)
g_currentMission.vehicleSystem.vehicles = {}
HW.settings.introStart["V1"] = -100
local resT = HWBtr.Vers.ausfuehren(1, "tier", HW.month(), {})
local tierMsg = {}
for _, n in ipairs(HW.notices(1)) do
    if string.find(n.key, "hw_btr_schaden_tier", 1, true) == 1 then tierMsg[#tierMsg + 1] = n end
end
T.ok(resT ~= nil and (resT.ursache == "hw_btr_ursache_seuche" or resT.ursache == "hw_btr_ursache_brand"), "Tierfall hat eine Ursache")
T.ok(tierMsg[1] ~= nil and tierMsg[1].args[1] == resT.ursache, "Ursache steht als erstes Argument der Meldung")
T.ok(T.logHas("Wurf"), "Ursache und Wurf stehen im Log")
T.ok(string.find(HW.menu.cell({ key = tierMsg[1].key, unpack(tierMsg[1].args) }), "Seuchenfall", 1, true) ~= nil
    or string.find(HW.menu.cell({ key = tierMsg[1].key, unpack(tierMsg[1].args) }), "Stallbrand", 1, true) ~= nil, "Meldung nennt die Ursache im Klartext")

-- ------------------------------------------------------------------ Pruefstand-Befehl (kein Menue)
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1)
Stub.wetterStandard(); Stub.wetterZeit(10, 8)
local zeilen = W.simuliere("HAIL", { erzwingen = true, wind = 68, dauerMin = 180 })
T.ok(#zeilen >= 1 and string.find(zeilen[1], "Hof 1", 1, true) ~= nil, "Pruefstand: simuliere liefert Zeilen")
T.ok(not T.logHas("wirft"), "Pruefstand: kein Fehler")

-- ------------------------------------------------------------------ Robustheit
-- zwei Unwetter hintereinander, die beide schon faellig sind (Zeitsprung): jedes genau einmal
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
farm.booked = {}
do
    local w5 = g_currentMission.environment.weather
    w5.forecastItems = {}; Stub.wetterZeit(10, 8)
    Stub.wetterInstanz("SUN", 10, 0, 10, 1)
    Stub.wetterInstanz("HAIL", 10, 10, 1, 1)
    Stub.wetterInstanz("CLOUDY", 10, 11, 1, 1)
    Stub.wetterInstanz("HAIL", 10, 12, 2, 4)
    Stub.wetterInstanz("SUN", 10, 14, 8, 1)
    W.start()
    Stub.wetterVor(10, 15)
    local n = 0
    local text = modLog()
    for _ in string.gmatch(text, "Hof 1: Hagel %(Kennung") do n = n + 1 end
    T.eq(n, 2, "zwei faellige Unwetter: jedes genau einmal (Log)")
    T.eq(HWBtr.Z.global.wetterLetzte, K.kennung(10, 12 * 3600000), "letzte Kennung ist das zweite Unwetter")
end
-- Schutzschicht: nichts wird gebucht
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
farm.booked = {}
Stub.wetterStandard(); Stub.wetterZeit(10, 8); W.start()
HW.setState("schutz", "Test")
stundeVor(14.5)
T.eq(summe(farm, "hwBtrDamage"), 0, "Schutzschicht: kein Unwetterschaden")
-- kaputte Wetterdaten werfen nicht
neu(); felderHof1(); HW.plan.set(1, "btr_versicherung", "voll"); Stub.nextMonth(1); HW.settings.introStart["V1"] = -100
do
    local w6 = g_currentMission.environment.weather
    w6.forecastItems = { { season = 99, objectIndex = 99, variationIndex = 1, startDay = 10, startDayTime = 0, duration = 1 }, {}, "x" }
    T.ok(pcall(W.pruefe), "kaputte Vorhersage: pruefe wirft nicht")
    T.ok(pcall(W.lage), "kaputte Vorhersage: lage wirft nicht")
    w6.weatherObjects = { [1] = { { weatherType = 6 }, "x", { variations = "y" } } }
    T.ok(pcall(W.lage), "kaputte Wettertabellen: lage wirft nicht")
    g_currentMission.environment.weather = { forecastItems = nil }
    T.ok(pcall(W.pruefe) and pcall(W.lage), "Wetter ohne Tabellen: wirft nicht")
    T.ok(not T.logHas("wirft:"), "kein Fehler im Log")
end

-- Im Spiel 1.26 sind nur die Werte der Wetterarten belegt, keine Funktion getName: die Erkennung haengt nicht daran
neu(); felderHof1()
do
    local getName = WeatherType.getName
    WeatherType.getName = nil
    local hagel = 0
    for _, s in ipairs(BtrGame.saisons()) do
        for _, o in ipairs(s.objekte) do if o.typ == "HAIL" then hagel = hagel + 1 end end
    end
    T.ok(hagel > 0, "Hagel wird auch ohne WeatherType.getName erkannt: " .. hagel)
    WeatherType.getName = getName
end
