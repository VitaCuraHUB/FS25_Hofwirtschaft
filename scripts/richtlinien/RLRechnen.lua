-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): REINE Rechenfunktionen, kein Spielzugriff.
-- Alles hier bekommt Zahlen und Tabellen und liefert Zahlen und Tabellen. Die Anbindung an Spiel und RedTape
-- steht in RLDaten.lua (Messung) und RLRichtlinien.lua (Wirkung). Gueltig fuer Luau und Lua 5.1, nur ASCII.
--
-- Begriffe:
--   Monat   = fortlaufender Monat wie RedTape.getCumulativeMonth() (HW.month())
--   Kal     = Kalendermonat 1..12
--   Messung = was der Hof gerade ist (Tiere, Aecker, Dueng-Historie ...), von RLDaten geliefert
--   p       = Einstellungen des Bausteins (aus HW.settings), als Tabelle

HW.rl = HW.rl or {}
HW.rl.calc = {}

local C = HW.rl.calc

-- ------------------------------------------------------------------ kleine Helfer

function C.round(x) return math.floor(x + 0.5) end

function C.kal(monat) return ((monat - 1) % 12) + 1 end

function C.clamp(x, lo, hi)
    if lo ~= nil and x < lo then x = lo end
    if hi ~= nil and x > hi then x = hi end
    return x
end

function C.enthalten(liste, wert)
    for _, v in ipairs(liste or {}) do
        if v == wert then return true end
    end
    return false
end

-- kleinster Monat > monat, dessen Kalendermonat in kalListe steht (nil bei leerer Liste)
function C.naechsterPruefMonat(monat, kalListe)
    if kalListe == nil or #kalListe == 0 then return nil end
    for d = 1, 12 do
        if C.enthalten(kalListe, C.kal(monat + d)) then return monat + d end
    end
    return nil
end

-- Prozent einer Grenze (0 bei Grenze 0)
function C.prozent(wert, grenze)
    if grenze == nil or grenze <= 0 then return 0 end
    return wert / grenze * 100
end

-- Euro-Betrag mit Preisniveau, bei Teuerung glatt gerundet
function C.euro(basis, index)
    return HW.preis(basis or 0, index or 1)
end

-- ------------------------------------------------------------------ Betriebszweige, Einstieg, Schonfrist (R1)
-- Zweige: tiere, mist, acker, wald, maschinen. Ein Zweig "gilt" fuer einen Hof, solange die Bedingung stimmt.
-- Eintrag je Hof und Zweig: { seit = Monat, bestand = true|false, verbraucht = { [Nr] = true }, leerSeit = Monat|nil }
--   verbraucht = Richtlinien (Nr.), deren erste Pruefung nach dem Einstieg schon als Hinweis gezaehlt hat
--   bestand = der Hof hatte den Zweig schon, als die Mod ihn zum ersten Mal sah -> keine Schonfrist

C.ZWEIGE = { "tiere", "mist", "acker", "wald", "maschinen" }
C.WARTEZEIT_LEER = 6      -- Monate ohne den Zweig, ab denen ein neuer Einstieg wieder Schonfrist bekommt

-- eintrag: bisheriger Eintrag oder nil; aktiv: gilt der Zweig jetzt; erstmals: Hof zum ersten Mal gesehen
-- liefert neuerEintrag, ereignis ("einstieg" oder nil)
function C.zweigAktualisieren(eintrag, aktiv, monat, erstmals)
    if eintrag == nil then
        if not aktiv then return nil, nil end
        if erstmals then
            return { seit = monat, bestand = true, verbraucht = {} }, nil
        end
        return { seit = monat, bestand = false, verbraucht = {} }, "einstieg"
    end
    local verbraucht = {}
    for nr, v in pairs(eintrag.verbraucht or {}) do verbraucht[nr] = v end
    local neu = { seit = eintrag.seit, bestand = eintrag.bestand, verbraucht = verbraucht, leerSeit = eintrag.leerSeit }
    if aktiv then
        if neu.leerSeit ~= nil then
            if monat - neu.leerSeit > C.WARTEZEIT_LEER then
                return { seit = monat, bestand = false, verbraucht = {} }, "einstieg"
            end
            neu.leerSeit = nil
        end
    else
        if neu.leerSeit == nil then neu.leerSeit = monat end
    end
    return neu, nil
end

-- Ist der Hof in diesem Zweig in der Schonfrist? takt: "monatlich" | "halbjaehrlich" | "jaehrlich"
-- grace: Monate Schonfrist (nur monatlich); naechstePruefung: Monat der naechsten Pruefung (fuer die Anzeige)
-- nr: Nummer der Richtlinie (jede Richtlinie hat ihren eigenen Hinweis)
-- liefert aktiv (bool), bis (Monat, bis zu dem die Schonfrist gilt, oder nil)
function C.schonfrist(eintrag, takt, monat, grace, naechstePruefung, nr)
    if eintrag == nil or eintrag.bestand then return false, nil end
    if takt == "monatlich" then
        local bis = eintrag.seit + (grace or 3)
        if monat < bis then return true, bis end
        return false, nil
    end
    if not (eintrag.verbraucht or {})[nr or 0] then return true, naechstePruefung end
    return false, nil
end

-- Wird die Pruefung dieses Monats zur reinen Hinweis-Pruefung? (nicht monatlich, erste Pruefung nach dem Einstieg)
-- Verbraucht den Hinweis dieser Richtlinie (verbraucht[nr] = true) und liefert true.
function C.hinweisVerbrauchen(eintrag, takt, istPruefmonat, monat, grace, nr)
    if eintrag == nil or eintrag.bestand then return false end
    if takt == "monatlich" then
        return monat < eintrag.seit + (grace or 3)
    end
    eintrag.verbraucht = eintrag.verbraucht or {}
    if istPruefmonat and not eintrag.verbraucht[nr or 0] then
        eintrag.verbraucht[nr or 0] = true
        return true
    end
    return false
end

-- ------------------------------------------------------------------ Strafen deckeln

-- betrag: Euro nach Preisniveau; einzelMax: einzelnes Bussgeld; jahrRest: was im Jahr noch uebrig ist (nil = unbegrenzt)
-- liefert gebuchter Betrag
function C.bussgeldKappen(betrag, einzelMax, jahrRest)
    betrag = math.max(0, math.floor(betrag or 0))
    if einzelMax ~= nil and einzelMax > 0 then betrag = math.min(betrag, einzelMax) end
    if jahrRest ~= nil then betrag = math.min(betrag, math.max(0, jahrRest)) end
    return betrag
end

-- Summe in Stuecke bis einzelMax teilen (ein Bussgeld-Ereignis je Stueck)
function C.bussgeldStuecke(summe, einzelMax)
    local teile = {}
    summe = math.floor(summe or 0)
    if summe <= 0 then return teile end
    if einzelMax == nil or einzelMax <= 0 then return { summe } end
    while summe > 0 do
        local t = math.min(summe, einzelMax)
        teile[#teile + 1] = t
        summe = summe - t
    end
    return teile
end

-- ------------------------------------------------------------------ gemeinsames Urteil R2 / R3 / R4
-- p = { intro, vorher, belohnung, abzug, bussgeld (Basis, Euro), bussgeldAb }
--   vorher     = Zahl der Verstossjahre davor (in Folge)
--   bussgeldAb = ab dem wievielten Verstossjahr es ein Bussgeld gibt (davor nur Punktabzug)
-- liefert { punkte, bussgeld, verstoesse, hinweis }
function C.urteil(verstoss, p)
    local vorher = p.vorher or 0
    if p.intro then
        return { punkte = 0, bussgeld = 0, verstoesse = vorher, hinweis = true }
    end
    if verstoss then
        local n = vorher + 1
        local geld = 0
        if n >= (p.bussgeldAb or 2) then geld = p.bussgeld or 0 end
        return { punkte = -(p.abzug or 0), bussgeld = geld, verstoesse = n, hinweis = false }
    end
    return { punkte = p.belohnung or 0, bussgeld = 0, verstoesse = 0, hinweis = false }
end

-- ------------------------------------------------------------------ R2 Dueng-Obergrenze

-- Mineraldueng zaehlt, Naturdueng (Mist, Guelle, Gaerrest), Kalk und Herbizid nicht.
function C.istMineralDuenger(fillName)
    if type(fillName) ~= "string" then return false end
    return string.find(string.upper(fillName), "FERTILIZER", 1, true) ~= nil
end

-- sprayHistory[monat][fillTypeName] = Liter. Summe Mineraldueng der `monate` Monate bis einschliesslich bisMonat.
function C.r2Verbrauch(sprayHistory, bisMonat, monate)
    local summe = 0
    for m = bisMonat - (monate or 12) + 1, bisMonat do
        for name, liter in pairs((sprayHistory or {})[m] or {}) do
            if C.istMineralDuenger(name) and type(liter) == "number" then summe = summe + liter end
        end
    end
    return math.floor(summe + 0.5)
end

-- p = { gabenProHa, literProGabe, achtungProzent }
-- liefert { grenze, verbrauch, prozent, stufe = "ok"|"achtung"|"ueber" }
function C.r2Messen(ackerHa, verbrauch, p)
    local grenze = math.floor((ackerHa or 0) * (p.gabenProHa or 1.5) * (p.literProGabe or 160) + 0.5)
    local prozent = C.prozent(verbrauch, grenze)
    local stufe = "ok"
    if verbrauch > grenze and (ackerHa or 0) > 0 then
        stufe = "ueber"
    elseif prozent >= (p.achtungProzent or 80) and grenze > 0 then
        stufe = "achtung"
    end
    return { grenze = grenze, verbrauch = verbrauch, prozent = prozent, stufe = stufe }
end

-- ------------------------------------------------------------------ R3 Fruchtvielfalt

-- Dauergruenland und Dauerkulturen sind kein Acker: sie zaehlen weder zur Flaeche noch als Fruchtart.
C.GRUENLAND = { GRASS = true, MEADOW = true, ALFALFA = true, CLOVER = true }
C.DAUERKULTUR = { GRAPE = true, OLIVE = true }
C.GRUENLAND_FREI = 0.75      -- ueber diesem Gruenland-Anteil gilt die Fruchtvielfalt gar nicht

-- felder[i] = { ha = , fruit = { [monat] = { name = "WHEAT" } } }; Fenster = die `fensterMonate` Monate bis monat
-- liefert { ackerHa, gruenHa, gesamtHa, arten, artenListe, groesste, groessteHa, anteil (0..1) }
function C.r3Messen(felder, monat, fensterMonate)
    local ackerHa, gruenHa, gesamtHa = 0, 0, 0
    local gesehen = {}
    local haJeFrucht = {}
    for _, f in ipairs(felder or {}) do
        local ha = f.ha or 0
        local zaehler, letzter = {}, {}
        for m = monat - (fensterMonate or 12) + 1, monat do
            local e = (f.fruit or {})[m]
            if e ~= nil and e.name ~= nil and e.name ~= "" then
                zaehler[e.name] = (zaehler[e.name] or 0) + 1
                letzter[e.name] = m
            end
        end
        -- Hauptfrucht: die meisten Monate, bei Gleichstand die juengste
        local haupt, bestN, bestM = nil, 0, -1
        for name, n in pairs(zaehler) do
            if n > bestN or (n == bestN and letzter[name] > bestM) or (n == bestN and letzter[name] == bestM and name < (haupt or "")) then
                haupt, bestN, bestM = name, n, letzter[name]
            end
        end
        gesamtHa = gesamtHa + ha
        local art = haupt ~= nil and string.upper(haupt) or ""
        if C.GRUENLAND[art] then
            gruenHa = gruenHa + ha
        elseif not C.DAUERKULTUR[art] then
            ackerHa = ackerHa + ha
            if haupt ~= nil then haJeFrucht[haupt] = (haJeFrucht[haupt] or 0) + ha end
            for name in pairs(zaehler) do
                local u = string.upper(name)
                if not C.GRUENLAND[u] and not C.DAUERKULTUR[u] then gesehen[name] = true end
            end
        end
    end
    local liste = {}
    for name in pairs(gesehen) do liste[#liste + 1] = name end
    table.sort(liste)
    local groesste, groessteHa = nil, 0
    for _, name in ipairs(liste) do
        local ha = haJeFrucht[name] or 0
        if ha > groessteHa then groesste, groessteHa = name, ha end
    end
    local anteil = 0
    if ackerHa > 0 then anteil = groessteHa / ackerHa end
    return { ackerHa = ackerHa, gruenHa = gruenHa, gesamtHa = gesamtHa, arten = #liste, artenListe = liste, groesste = groesste,
        groessteHa = groessteHa, anteil = anteil }
end

-- p = { minHa, minArten, maxAnteilProzent }; liefert gilt (bool), verstoss (bool), grund ("arten"|"anteil"|"gruenland"|nil)
function C.r3Verstoss(m, p)
    if (m.gesamtHa or 0) > 0 and (m.gruenHa or 0) > m.gesamtHa * C.GRUENLAND_FREI then return false, false, "gruenland" end
    if m.ackerHa < (p.minHa or 30) then return false, false, nil end
    if m.arten < (p.minArten or 3) then return true, true, "arten" end
    if m.anteil * 100 > (p.maxAnteilProzent or 75) then return true, true, "anteil" end
    return true, false, nil
end

-- ------------------------------------------------------------------ R4 Winterbedeckung

C.WINTERBEDECKUNG = { GRASS = true, MEADOW = true, ALFALFA = true, CLOVER = true, WHEAT = true, BARLEY = true,
    CANOLA = true, OILSEEDRADISH = true, RYE = true, TRITICALE = true, SPELT = true }

-- name: Frucht auf dem Feld (nil = nichts), state/maxErnte: Wachstumsstufe und letzte erntbare Stufe (nil = unbekannt).
-- Verdorrte Frucht (state > maxErnte) bedeckt nicht. Ungepfluegte Stoppel zaehlt nicht (nicht erkennbar).
-- Gruenland behaelt auch gemaeht seine Narbe und bedeckt immer (ausser verdorrt).
function C.istWinterbedeckung(name, state, maxErnte, verdorrt)
    if type(name) ~= "string" or name == "" then return false end
    if not C.WINTERBEDECKUNG[string.upper(name)] then return false end
    if C.GRUENLAND[string.upper(name)] then return verdorrt == nil or state ~= verdorrt end
    if state ~= nil and maxErnte ~= nil and state > maxErnte then return false end
    return true
end

-- felder[i] = { nr, ha, bedeckt }; liefert { ackerHa, nacktHa, nacktProzent, nackt = { {nr, ha} } }
function C.r4Messen(felder)
    local ackerHa, nacktHa = 0, 0
    local nackt = {}
    for _, f in ipairs(felder or {}) do
        local ha = f.ha or 0
        ackerHa = ackerHa + ha
        if not f.bedeckt then
            nacktHa = nacktHa + ha
            nackt[#nackt + 1] = { nr = f.nr, ha = ha }
        end
    end
    table.sort(nackt, function(a, b)
        if a.ha ~= b.ha then return a.ha > b.ha end
        return tostring(a.nr) < tostring(b.nr)
    end)
    return { ackerHa = ackerHa, nacktHa = nacktHa, nacktProzent = C.prozent(nacktHa, ackerHa), nackt = nackt }
end

-- ------------------------------------------------------------------ R6 Maschinen-Hauptuntersuchung (TUeV)

-- Bussgeld je Fahrzeug (Basis, ohne Preisniveau): Prozent vom Neupreis, zwischen min und max
function C.r6Bussgeld(preis, p)
    local b = (preis or 0) * (p.bussgeldProzent or 1) / 100
    return C.clamp(math.floor(b + 0.5), p.bussgeldMin or 250, p.bussgeldMax or 2500)
end

local function r6Frei(st, uid, monat)
    local bis = (st.huFrei or {})[uid]
    return bis ~= nil and bis > monat
end

-- Fahrzeuge, die zur HU gehoeren: ab Mindestpreis, nicht HU-frei
function C.r6Kandidaten(fahrzeuge, st, monat, p)
    local liste = {}
    for _, v in ipairs(fahrzeuge or {}) do
        if (v.preis or 0) >= (p.minPreis or 20000) and not r6Frei(st, v.uid, monat) then
            liste[#liste + 1] = v
        end
    end
    return liste
end

-- Fahrzeuge ueber der Schadensschwelle (schaden 0..1)
function C.r6Schlecht(kandidaten, p)
    local thr = (p.schadenProzent or 50) / 100
    local liste = {}
    for _, v in ipairs(kandidaten) do
        if (v.schaden or 0) >= thr then liste[#liste + 1] = v end
    end
    table.sort(liste, function(a, b)
        if (a.preis or 0) ~= (b.preis or 0) then return (a.preis or 0) > (b.preis or 0) end
        return tostring(a.uid) < tostring(b.uid)
    end)
    return liste
end

-- Monatslauf der HU fuer einen Hof. st (wird veraendert) = { warn = {uid=monat}, huFrei = {uid=bisMonat},
-- bestanden = {uid=monat}, zyklus = { kandidaten, verwarnt, gebuesst } }
-- p = { schadenProzent, minPreis, pruefmonat, bussgeldProzent, bussgeldMin, bussgeldMax, belohnung,
--       index, deckelRest (Euro, nil = unbegrenzt), einzelMax }
-- liefert { vorwarnung = {Fahrzeuge}, verwarnt = {Fahrzeuge}, gebuesst = { {uid, name, betrag} }, summe, punkte }
function C.r6Lauf(fahrzeuge, st, monat, p)
    st.warn = st.warn or {}
    st.huFrei = st.huFrei or {}
    st.bestanden = st.bestanden or {}
    local res = { vorwarnung = {}, verwarnt = {}, gebuesst = {}, summe = 0, punkte = 0 }
    local kal = C.kal(monat)
    local pruef = p.pruefmonat or 2
    local vorKal = ((pruef - 2) % 12) + 1
    local folgeKal = (pruef % 12) + 1
    local kandidaten = C.r6Kandidaten(fahrzeuge, st, monat, p)
    local schlecht = C.r6Schlecht(kandidaten, p)

    if kal == vorKal then
        res.vorwarnung = schlecht
    end

    if kal == pruef then
        st.zyklus = { kandidaten = #kandidaten, verwarnt = 0, gebuesst = 0 }
        local istSchlecht = {}
        for _, v in ipairs(schlecht) do istSchlecht[v.uid] = true end
        for _, v in ipairs(kandidaten) do
            if istSchlecht[v.uid] then
                st.warn[v.uid] = monat
                res.verwarnt[#res.verwarnt + 1] = v
                st.zyklus.verwarnt = st.zyklus.verwarnt + 1
            else
                st.bestanden[v.uid] = monat
            end
        end
    end

    if kal == folgeKal then
        local zyklus = st.zyklus or { kandidaten = 0, verwarnt = 0, gebuesst = 0 }
        local istSchlecht = {}
        for _, v in ipairs(schlecht) do istSchlecht[v.uid] = v end
        local rest = p.deckelRest
        local uids = {}
        for uid in pairs(st.warn) do uids[#uids + 1] = uid end
        table.sort(uids, function(a, b) return tostring(a) < tostring(b) end)
        -- niemand vom Hof war da: kein Bussgeld, die Verwarnung verfaellt, naechste HU prueft neu
        -- teuerste zuerst, damit der Jahresdeckel die teuren nicht verschont
        local offen = {}
        for _, uid in ipairs(uids) do
            if st.warn[uid] == monat - 1 and istSchlecht[uid] ~= nil then offen[#offen + 1] = istSchlecht[uid] end
        end
        table.sort(offen, function(a, b)
            if (a.preis or 0) ~= (b.preis or 0) then return (a.preis or 0) > (b.preis or 0) end
            return tostring(a.uid) < tostring(b.uid)
        end)
        res.geschont = 0
        if p.schonen then
            res.geschont = #offen
            offen = {}
        end
        for _, v in ipairs(offen) do
            local betrag = C.euro(C.r6Bussgeld(v.preis, p), p.index)
            betrag = C.bussgeldKappen(betrag, p.einzelMax, rest)
            if rest ~= nil then rest = rest - betrag end
            res.gebuesst[#res.gebuesst + 1] = { uid = v.uid, name = v.name, betrag = betrag }
            res.summe = res.summe + betrag
            zyklus.gebuesst = zyklus.gebuesst + 1
        end
        -- repariert, verkauft oder zu billig geworden: Verwarnung erledigt
        for _, uid in ipairs(uids) do
            if st.warn[uid] == monat - 1 and istSchlecht[uid] == nil then st.bestanden[uid] = monat end
            st.warn[uid] = nil
        end
        if zyklus.kandidaten > 0 and zyklus.gebuesst == 0 and res.geschont == 0 then res.punkte = p.belohnung or 0 end
        st.zyklus = zyklus
    end
    return res
end

-- HU bestanden und noch gueltig (12 Monate)? Fuer Modul btr (Rabatt auf die Maschinenbruch-Praemie)
function C.huGueltig(st, uid, monat)
    local m = ((st or {}).bestanden or {})[uid]
    return m ~= nil and monat - m < 12
end

-- ------------------------------------------------------------------ Status-Zeilen (R1)
-- Ergebnis je Richtlinie: { status = "aktiv"|"nicht"|"achtung"|"aus", warum = {key, ...}, stand = {key, ...} | nil,
-- droht = Euro, drohtPunkte = Punkte (negativ), naechste = Monat | nil, zweig = ..., zahl = ... }
-- Texte sind Listen { schluessel, arg1, arg2, ... } und werden erst auf dem Client in Text verwandelt.

local function liste(...) return { ... } end
C.liste = liste

-- Hektar auf eine Stelle gerundet, als Zahl: die Textfunktion setzt Dezimalkomma bzw. -punkt je Sprache
local function fmtHa(x) return math.floor((x or 0) * 10 + 0.5) / 10 end
C.fmtHa = fmtHa

-- RT-Richtlinien mit Monatszaehler: Verstoesse, Verwarnung, Bussgeld wie RedTape sie rechnet.
-- info = RTPolicies[index] (finePerViolation, warningThreshold, maxWarnings); norm = nach Tagen je Monat teilen
function C.rtMonatlich(zaehler, info, norm, tage, warnungen)
    local n = zaehler or 0
    if norm and (tage or 0) > 0 then n = n / tage end
    local schwelle = info.warningThreshold or 0
    local fein = n * (info.finePerViolation or 0)
    local sofort = n > schwelle
    local maxW = info.maxWarnings or 1
    local nurWarnung = (not sofort) and (warnungen or 0) + 1 <= maxW
    local droht = 0
    if n > 0 and not nurWarnung then droht = math.floor(fein) end
    return { n = n, schwelle = schwelle, sofort = sofort, nurWarnung = nurWarnung, droht = droht, maxW = maxW,
        nahe = schwelle > 0 and (n / schwelle * 100) or 0 }
end

-- Fruchtwechsel (RT Nr. 1): wie RedTape.evaluate, aber nur lesend
-- felder[i] = { ha, ernten = { name1, name2 }, ausnahmen, brachMonate }, skip = Menge Namen ohne Fruchtwechselpflicht
function C.rtFruchtwechsel(felder, skip)
    local gesamt, schlecht = 0, 0
    for _, f in ipairs(felder or {}) do
        local e = f.ernten or {}
        local ok = true
        if (f.ausnahmen or 0) > 0 then ok = false end
        if (f.brachMonate or 0) > 10 then ok = false end
        if e[1] == nil then ok = false end
        if ok and skip ~= nil and skip[e[1]] then ok = false end
        if ok and e[2] == nil then ok = false end
        if ok then
            gesamt = gesamt + (f.ha or 0)
            if e[1] == e[2] then schlecht = schlecht + (f.ha or 0) end
        end
    end
    return gesamt, schlecht
end

-- Mist (RT Nr. 8): erlaubte Menge = Maximum aus der halben Erzeugung der letzten 6 Monate und der Lagergrenze
function C.rtMistGrenze(produziert6, lagerGrenze)
    return math.max((produziert6 or 0) * 0.5, lagerGrenze or 5000)
end
