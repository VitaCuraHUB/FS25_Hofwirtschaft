-- FS25_Hofwirtschaft - Modul 2 Programme (pg): REINE Rechenlogik, ohne Spielzugriff.
-- Alles hier laeuft auch offline (Lua 5.1) und ist dort getestet. Keine Abhaengigkeit von HW, RedTape, Spiel.
-- Euro-Werte sind Vorgaben vor dem Preisniveau; wer sie benutzt, multipliziert mit HW.index() (PGR.mal).
-- Nur ASCII (Umlaute stehen in l10n/parts/pg_*.xml).

PGR = {}

local floor, min, max = math.floor, math.min, math.max

function PGR.runden(x)
    x = tonumber(x) or 0
    if x >= 0 then return floor(x + 0.5) end
    return -floor(-x + 0.5)
end

-- Euro-Wert mit Preisniveau (Index) multiplizieren; bei Teuerung glatt gerundet (HW.preis)
function PGR.mal(wert, index)
    return HW.preis(tonumber(wert) or 0, tonumber(index) or 1)
end

-- ------------------------------------------------------------------ Stufen (RedTape: A beste ... D unterste)

-- Preisbaender der Leihliste (Bauplan 3, Entscheidung 8.4): D bis 150.000, C bis 300.000, B bis 500.000, A offen
PGR.STUFEN = { "A", "B", "C", "D" }
PGR.BAND = { D = 150000, C = 300000, B = 500000, A = math.huge }

-- Kaufrabatt je Stufe in Prozent (Bauplan: "15-25 %"); die Stufe steuert Dauer und Rabatt, nicht die Kategorie
PGR.RABATT = { D = 15, C = 18, B = 21, A = 25 }
-- erlaubte Testdauer in Monaten je Stufe
PGR.DAUER = { D = { 1, 2 }, C = { 1, 2, 2 }, B = { 2, 2, 3 }, A = { 2, 3, 3 } }

-- Stufe -> Buchstabe. tierTabelle = RTPolicySystem.TIER (A=1 ... D=4) oder nil (dann 1..4 wie RedTape)
function PGR.stufenBuchstabe(tier, tierTabelle)
    tierTabelle = tierTabelle or { A = 1, B = 2, C = 3, D = 4 }
    for buchstabe, wert in pairs(tierTabelle) do
        if wert == tier and PGR.BAND[buchstabe] ~= nil then return buchstabe end
    end
    return nil
end

-- Dauer in Monaten: Auswahl aus der Stufenliste, mindestens minMonate (Erntetechnik: 2). rnd(n) -> 1..n
function PGR.dauer(stufe, minMonate, rnd)
    local liste = PGR.DAUER[stufe] or PGR.DAUER.D
    local ok = {}
    for _, m in ipairs(liste) do
        if m >= (minMonate or 1) then ok[#ok + 1] = m end
    end
    if #ok == 0 then return minMonate or 1 end
    return ok[rnd(#ok)]
end

-- Ist diese Dauer fuer die Stufe erlaubt? (Server prueft, was der Client in den Props mitschickt)
function PGR.dauerErlaubt(stufe, minMonate, monate)
    for _, m in ipairs(PGR.DAUER[stufe] or PGR.DAUER.D) do
        if m == monate and m >= (minMonate or 1) then return true end
    end
    return false
end

-- ------------------------------------------------------------------ Leihliste: Auswahl

-- Fahrzeug darf in dieser Stufe angeboten werden? Eintrag hat stufen = "DCBA" (vom Skript geprueft, mit
-- gelockertem Band, falls eine Kategorie sonst leer waere)
function PGR.stufeErlaubt(eintrag, stufe)
    return type(eintrag) == "table" and type(eintrag.stufen) == "string" and string.find(eintrag.stufen, stufe, 1, true) ~= nil
end

-- Waehlt aus Eintraegen einen aus: gueltig, in der Stufe erlaubt, in einer der Kategorien,
-- bevorzugt nicht unter den zuletzt gezeigten (zuletzt = Liste von Eintrags-IDs). rnd(n) -> 1..n
function PGR.waehle(eintraege, kategorien, stufe, zuletzt, rnd, gueltig)
    local set = {}
    for _, k in ipairs(kategorien) do set[k] = true end
    local frisch, alle = {}, {}
    local recent = {}
    for _, id in ipairs(zuletzt or {}) do recent[id] = true end
    for _, e in ipairs(eintraege) do
        if set[e.kategorie] and PGR.stufeErlaubt(e, stufe) and (gueltig == nil or gueltig(e)) then
            alle[#alle + 1] = e
            if not recent[e.id] then frisch[#frisch + 1] = e end
        end
    end
    local pool = #frisch > 0 and frisch or alle
    if #pool == 0 then return nil end
    return pool[rnd(#pool)]
end

-- ------------------------------------------------------------------ P1/P2 Maschinentest

-- Kaufpreis nach Rabatt in Prozent
function PGR.kaufpreis(listenpreis, rabattProzent)
    return PGR.runden(listenpreis * (1 - (rabattProzent or 0) / 100))
end

-- P2: Pflichtstunden (Betriebsstunden je Leihmonat, Helferstunden zaehlen mit)
function PGR.p2Stunden(monate, stundenJeMonat)
    return (monate or 1) * (stundenJeMonat or 2)
end

-- P2: erfuellt? stunden = gemessene Betriebsstunden
function PGR.p2Erfuellt(stunden, monate, stundenJeMonat)
    return (tonumber(stunden) or 0) + 1e-9 >= PGR.p2Stunden(monate, stundenJeMonat)
end

-- P2: Kaufpreis. erfuellt -> Auflagenrabatt (35 %), sonst Stufenrabatt
function PGR.p2Kaufpreis(listenpreis, erfuellt, stufenRabatt, auflagenRabatt)
    return PGR.kaufpreis(listenpreis, erfuellt and (auflagenRabatt or 35) or (stufenRabatt or 15))
end

-- P2: Leihgebuehr bei nicht erfuellter Auflage: 1 % des Listenpreises je Monat, insgesamt hoechstens gebuehrMax.
-- Rueckgabe positiv (Betrag, der abgebucht wird). index = Preisniveau (Deckel wird mit angepasst).
function PGR.p2Gebuehr(listenpreis, monate, prozentJeMonat, gebuehrMax, index)
    local roh = listenpreis * (prozentJeMonat or 1) / 100 * (monate or 1)
    return PGR.runden(min(roh, PGR.mal(gebuehrMax or 5000, index)))
end

-- eine Nachkommastelle mit Dezimalkomma
function PGR.komma(x)
    return (string.format("%.1f", tonumber(x) or 0):gsub("%.", ","))
end

-- Einstellung im Text: ganze Zahl ohne, sonst mit Komma
function PGR.zahl(x)
    x = tonumber(x) or 0
    if x == floor(x) then return string.format("%d", x) end
    return PGR.komma(x)
end

-- Stunden in der Berichtszeile: "1,3 / 4"
function PGR.stundenText(ist, soll)
    return PGR.komma(ist) .. " / " .. PGR.zahl(soll or 0)
end

-- ------------------------------------------------------------------ Regeln "2" (Umbau der Foerderungen, nur neue Zusagen)

-- Alle Konditionen werden beim Angebot in die Props geschrieben; hier stehen die Startwerte.
PGR.NEU = { rabatt = 15, rabattGut = 30, praemieHa = 500, zielAnteil = 0.4, zielMin = 1, zielMax = 6,
    aufgabeMonate = 2, sperreMonate = 6, halteMonate = 24 }

-- Ziel der Aufgabe: 40 % der eigenen Ackerflaeche, 1 bis 6 ha, auf 0,5 ha gerundet
function PGR.zielHa(eigeneHa)
    local x = floor((tonumber(eigeneHa) or 0) * PGR.NEU.zielAnteil * 2 + 0.5) / 2
    return max(PGR.NEU.zielMin, min(PGR.NEU.zielMax, x))
end

-- Weiterverkauf innerhalb der Haltefrist: der Gewinn geht zurueck, hoechstens der Nachlass
function PGR.rueckVerkauf(nachlass, erloes, gezahlt)
    return PGR.runden(min(tonumber(nachlass) or 0, max(0, (tonumber(erloes) or 0) - (tonumber(gezahlt) or 0))))
end

-- Betrag auf mehrere Fahrzeuge nach ihrem Listenpreis verteilen; der Rest geht an das erste
function PGR.verteile(betrag, werte)
    local summe, teile, rest = 0, {}, betrag
    for _, w in ipairs(werte) do summe = summe + max(0, w) end
    for i = 2, #werte do
        teile[i] = summe > 0 and floor(betrag * max(0, werte[i]) / summe) or floor(betrag / #werte)
        rest = rest - teile[i]
    end
    if #werte > 0 then teile[1] = rest end
    return teile
end

-- ------------------------------------------------------------------ P3 Kulturpraemie

-- Zufallszahl-Funktion fuer Tests: fester Ablauf
function PGR.rndFolge(folge)
    local i = 0
    return function(n)
        i = i + 1
        local v = folge[((i - 1) % #folge) + 1]
        return ((v - 1) % n) + 1
    end
end

-- Ziehung OHNE Zuruecklegen. pool = Liste der Feldfruechte (Namen) der Karte, drawn = schon gezogene dieses
-- Durchgangs, letzte = zuletzt gezogene Kultur (damit nach dem Neumischen nicht dieselbe zweimal hintereinander kommt).
-- Rueckgabe: kultur, neueDrawn, neuerDurchgang (true, wenn alle dran waren und neu gemischt wurde)
function PGR.ziehung(pool, drawn, letzte, rnd, moeglich)
    local sortiert = {}
    local inPool = {}
    for _, name in ipairs(pool) do
        if not inPool[name] then inPool[name] = true; sortiert[#sortiert + 1] = name end
    end
    table.sort(sortiert)
    if #sortiert == 0 then return nil, drawn or {}, false end
    local gezogen = {}
    local neuGezogen = {}
    for _, name in ipairs(drawn or {}) do
        if inPool[name] and not gezogen[name] then gezogen[name] = true; neuGezogen[#neuGezogen + 1] = name end
    end
    local rest = {}
    for _, name in ipairs(sortiert) do
        if not gezogen[name] then rest[#rest + 1] = name end
    end
    local neuerDurchgang = false
    if #rest == 0 then
        neuerDurchgang = true
        neuGezogen = {}
        for _, name in ipairs(sortiert) do
            if not (name == letzte and #sortiert > 1) then rest[#rest + 1] = name end
        end
    end
    if moeglich ~= nil then       -- spaete Ziehung: wenn moeglich nur Fruechte, die jetzt noch gehen
        local geht = {}
        for _, name in ipairs(rest) do
            if moeglich(name) then geht[#geht + 1] = name end
        end
        if #geht > 0 then rest = geht end
    end
    local kultur = rest[rnd(#rest)]
    neuGezogen[#neuGezogen + 1] = kultur
    return kultur, neuGezogen, neuerDurchgang
end

-- Praemie: Wahl A ohne Maschine 1.000 EUR/ha (2,5 bis 30 ha); Wahl B mit Leih-Erntemaschine 60 %.
-- flaeche in ha (Summe der Farmlands, auf denen die Kultur im Jahr stand). Unter minHa: keine Praemie.
function PGR.p3Praemie(flaeche, mitMaschine, praemieHa, minHa, maxHa, maschinenProzent, index)
    flaeche = tonumber(flaeche) or 0
    if flaeche + 1e-9 < (minHa or 2.5) then return 0, false end
    local ha = min(flaeche, maxHa or 30)
    local satz = (praemieHa or 1000) * ((mitMaschine and (maschinenProzent or 60) or 100) / 100)
    return PGR.runden(ha * PGR.mal(satz, index)), true
end

-- Kaufpreis der Kultur-Maschine: 30 % des Listenpreises; unter der Schenkungsgrenze geschenkt (0).
function PGR.p3Kaufpreis(listenpreis, kaufProzent, schenkungUnter, index)
    if listenpreis < PGR.mal(schenkungUnter or 50000, index) then return 0, true end
    return PGR.runden(listenpreis * (kaufProzent or 30) / 100), false
end

-- Erntemonat (Kalendermonat), ab dem die Leihmaschine kommt, und Ende des Saatfensters je Frucht.
-- Startwerte fuer Mitteleuropa; unbekannte Frucht: Standardwerte.
PGR.KULTUR = {
    WHEAT      = { ernte = 7,  saatEnde = 10, maschine = "drescher", vorsatz = "getreide" },
    BARLEY     = { ernte = 7,  saatEnde = 10, maschine = "drescher", vorsatz = "getreide" },
    OAT        = { ernte = 8,  saatEnde = 5,  maschine = "drescher", vorsatz = "getreide" },
    CANOLA     = { ernte = 8,  saatEnde = 9,  maschine = "drescher", vorsatz = "getreide" },
    SOYBEAN    = { ernte = 10, saatEnde = 6,  maschine = "drescher", vorsatz = "getreide" },
    SUNFLOWER  = { ernte = 10, saatEnde = 6,  maschine = "drescher", vorsatz = "getreide" },
    SORGHUM    = { ernte = 10, saatEnde = 6,  maschine = "drescher", vorsatz = "getreide" },
    MAIZE      = { ernte = 10, saatEnde = 6,  maschine = "drescher", vorsatz = "mais" },
    SUGARBEET  = { ernte = 10, saatEnde = 5,  maschine = "ruebenroder" },
    POTATO     = { ernte = 9,  saatEnde = 6,  maschine = "kartoffelroder" },
}
PGR.KULTUR_STANDARD = { ernte = 9, saatEnde = 6, maschine = nil }

-- Frucht, die RedTape/Spiel kennen, aber keine Feldfrucht fuer P3 ist (Gras, Zwischenfrucht, Baeume, Reben) oder
-- die besondere Technik braucht (Reis, Zuckerrohr)
PGR.KEINE_KULTUR = { GRASS = true, MEADOW = true, OILSEEDRADISH = true, POPLAR = true, ALFALFA = true, CLOVER = true,
    TREE = true, WEED = true, GRAPE = true, OLIVE = true, RICE = true, RICELONGGRAIN = true, SUGARCANE = true }

-- Feldfruechte der Karte aus einer Liste von { name, allowsSeeding, useForFieldMissions, seedRequiredFieldType }
function PGR.kulturPool(fruechte)
    local pool = {}
    for _, f in ipairs(fruechte or {}) do
        local name = string.upper(tostring(f.name or ""))
        -- nur normale Ackerfruechte: man kann sie saeen, das Spiel vergibt dafuer Feldauftraege, kein Sonderfeld
        if name ~= "" and f.allowsSeeding ~= false and f.useForFieldMissions ~= false and f.seedRequiredFieldType == nil
            and not PGR.KEINE_KULTUR[name] then
            pool[#pool + 1] = name
        end
    end
    table.sort(pool)
    return pool
end

function PGR.kulturInfo(name)
    return PGR.KULTUR[string.upper(tostring(name or ""))] or PGR.KULTUR_STANDARD
end

-- Kalender der Karte: andere Karten haben andere Saat- und Erntezeiten (Wintergerste, Suedhalbkugel).
-- saat/ernte = Mengen { [Kalendermonat] = true }, wie das Spiel sie meldet. Keine Angabe oder ganzjaehrig: Tabelle.
function PGR.periodeZuMonat(periode)
    return ((periode + 1) % 12) + 1          -- Periode 1 = Maerz
end

function PGR.kalender(name, saat, ernte)
    local basis = PGR.kulturInfo(name)
    local r = { ernte = basis.ernte, saatEnde = basis.saatEnde, maschine = basis.maschine, vorsatz = basis.vorsatz }
    local function anzahl(menge)
        local n = 0
        for m = 1, 12 do
            if menge ~= nil and menge[m] then n = n + 1 end
        end
        return n
    end
    local n = anzahl(saat)
    if n > 0 and n < 12 then
        for m = 1, 12 do
            if saat[m] then r.saatEnde = m end
        end
    end
    n = anzahl(ernte)
    if n > 0 and n < 12 then
        -- Beginn des ersten Erntezeitraums; die Leihmaschine kommt nur bis November, deshalb Monate 1 bis 11
        local start, erster = nil, nil
        for m = 1, 11 do
            if ernte[m] then
                erster = erster or m
                if start == nil and not ernte[(m - 2) % 12 + 1] then start = m end
            end
        end
        r.ernte = start or erster or r.ernte
    end
    return r
end

-- Annahmeschluss als fortlaufender Monat: Januar-Zaehler "monatJetzt" (fortlaufend) und aktueller Kalendermonat.
-- liefert den fortlaufenden Monat, AB dem das Angebot nicht mehr gilt (RedTape: expiryMonth <= aktueller Monat).
function PGR.p3Annahmeschluss(monatFortlaufend, kalenderMonat, saatEnde)
    local bis = saatEnde or 6
    local abstand = bis - kalenderMonat
    if abstand < 0 then abstand = 0 end
    return monatFortlaufend + abstand + 1
end

-- ------------------------------------------------------------------ P4 Bluehstreifen

-- 800 EUR/ha, hoechstens 5 ha. flaechen = Liste der Farmland-Flaechen (ha) mit durchgehend Gras. Es zaehlen nur
-- GANZE Farmlands, die noch unter die Obergrenze passen (kleine zuerst).
function PGR.p4Praemie(flaechen, praemieHa, maxHa, index)
    local rest = maxHa or 5
    local gezahlt = 0
    local liste = {}
    for _, a in ipairs(flaechen or {}) do liste[#liste + 1] = a end
    table.sort(liste)       -- kleine zuerst: moeglichst viele ganze Farmlands unter der Grenze
    for _, a in ipairs(liste) do
        if a > 0 and a <= rest + 1e-9 then
            gezahlt = gezahlt + a
            rest = rest - a
        end
    end
    return PGR.runden(gezahlt * PGR.mal(praemieHa or 800, index)), gezahlt
end

-- ------------------------------------------------------------------ P8 Maschinen-Investitionszuschuss

-- 15 bis 25 %: Grund 15, 5 wenn das Geraet zum Betrieb passt, 0 bis 5 aus der festen Zufallszahl z in [0,1)
function PGR.p8Prozent(passt, z)
    return min(25, 15 + (passt and 5 or 0) + math.floor((z or 0) * 6))
end

-- prozent je Kauf (ohne Angabe 20 %), hoechstens 40.000 je Zuschuss (Deckel mit Preisniveau)
function PGR.p8Zuschuss(preis, prozent, maxBetrag, index)
    return min(PGR.runden((preis or 0) * (prozent or 20) / 100), PGR.mal(maxBetrag or 40000, index))
end

-- Rueckzahlung bei Verkauf vor Ende der Haltefrist: anteilig fuer die Restmonate
function PGR.p8Rueckzahlung(zuschuss, haltefristMonate, gehalteneMonate)
    haltefristMonate = max(1, haltefristMonate or 24)
    local rest = haltefristMonate - max(0, gehalteneMonate or 0)
    if rest <= 0 then return 0 end
    return PGR.runden(zuschuss * rest / haltefristMonate)
end

-- Antragsfrist: bis zum Ende des Monats, der nach dem Kauf folgt (antragMonate = 3 -> Kaufmonat und zwei Folgemonate)
function PGR.p8AntragOffen(kaufMonat, jetztMonat, antragMonate)
    return jetztMonat >= kaufMonat and jetztMonat < kaufMonat + (antragMonate or 2)
end

-- ein Zuschuss je Kalenderjahr
function PGR.p8JahrFrei(letztesJahr, jahr)
    return letztesJahr == nil or letztesJahr ~= jahr
end

-- ------------------------------------------------------------------ P9 Tierwohl, P11 Agrardiesel

-- Ein Monat zaehlt als Tierwohl-Monat, wenn Tiere da waren und hoechstens "mangelStunden" Stunden etwas gefehlt hat
-- (ein kurz leerer Trog ist kein Versaeumnis). m = { tierStunden, leerStroh, leerFutter, wenigLeistung, platzMangel }
function PGR.tierwohlMonat(m, mangelStunden)
    if type(m) ~= "table" or (m.tierStunden or 0) <= 0 then return false end
    local mangel = (m.leerStroh or 0) + (m.leerFutter or 0) + (m.wenigLeistung or 0) + (m.platzMangel or 0)
    return mangel <= (tonumber(mangelStunden) or 0)
end

-- Durchschnittliche Tierzahl eines Monats aus den Tierstunden
function PGR.tierSchnitt(tierStunden, stundenImMonat)
    if (stundenImMonat or 0) <= 0 then return 0 end
    return (tierStunden or 0) / stundenImMonat
end

-- Jahrespraemie: je Tierwohl-Monat tierSchnitt * proTierMonat, hoechstens max. monate = Liste von { gut = bool, schnitt = zahl }
function PGR.p9Praemie(monate, proTierMonat, maxBetrag, index)
    local summe = 0
    local gut = 0
    for _, m in ipairs(monate or {}) do
        if m.gut then
            gut = gut + 1
            summe = summe + (m.schnitt or 0) * (proTierMonat or 6)
        end
    end
    return min(PGR.mal(summe, index), PGR.mal(maxBetrag or 6000, index)), gut
end

-- P11: ein Anteil der Kraftstoffkosten der letzten 12 Monate. jeMonat = { [fortlaufenderMonat] = Betrag }
-- (selbst gezaehlt: jede Tankrechnung beim Bezahlen)
function PGR.dieselSumme(jeMonat, vonMonat, bisMonat)
    local summe = 0
    if type(jeMonat) ~= "table" then return 0 end
    for monat = vonMonat, bisMonat do summe = summe + (tonumber(jeMonat[monat]) or 0) end
    return PGR.runden(summe)
end

function PGR.p11Erstattung(kosten, prozent, maxBetrag, index)
    return min(PGR.runden((kosten or 0) * (prozent or 15) / 100), PGR.mal(maxBetrag or 5000, index))
end

-- Monats-Vorwarnung: genau ein Monat vor dem Ende
function PGR.vorwarnung(endMonat, jetzt)
    return endMonat - jetzt == 1
end

-- ------------------------------------------------------------------ Feld-Auswertung (reine Funktionen auf Daten)

-- farmlands = Liste von { id, areaHa, history = { [fortlaufenderMonat] = { name = "WHEAT" } }, lastGrassHarvest }
-- (RedTape: FarmlandGatherer:getFarmlandData; die Anbindung ans Spiel steht in PGSpiel.lua)

-- Flaeche (ha) aller Farmlands, auf denen die Frucht in [von, bis] stand (RedTape: wasFruitPresent)
function PGR.flaecheMitFrucht(farmlands, frucht, von, bis)
    local summe = 0
    local ids = {}
    local ziel = string.upper(tostring(frucht or ""))
    for _, fl in ipairs(farmlands or {}) do
        local da = false
        for monat = von, bis do
            local h = fl.history ~= nil and fl.history[monat] or nil
            if h ~= nil and string.upper(tostring(h.name or "")) == ziel then da = true; break end
        end
        if da then
            summe = summe + (fl.areaHa or 0)
            ids[#ids + 1] = fl.id
        end
    end
    return summe, ids
end

-- Farmlands mit durchgehend Gras in den Monaten [von, bis] und ohne Schnitt in diesen Monaten.
-- grasNamen = Menge { GRASS = true, MEADOW = true, ... }
function PGR.grasFlaechen(farmlands, grasNamen, von, bis)
    local liste, ids = {}, {}
    for _, fl in ipairs(farmlands or {}) do
        local ok = (fl.areaHa or 0) > 0
        for monat = von, bis do
            local h = fl.history ~= nil and fl.history[monat] or nil
            if h == nil or not grasNamen[string.upper(tostring(h.name or ""))] then ok = false; break end
        end
        local schnitt = fl.lastGrassHarvest
        if ok and type(schnitt) == "number" and schnitt >= von and schnitt <= bis then ok = false end
        if ok then
            liste[#liste + 1] = fl.areaHa
            ids[#ids + 1] = fl.id
        end
    end
    return liste, ids
end
