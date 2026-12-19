-- FS25_Hofwirtschaft - Bank (Modul 4): Rechenlogik als REINE Funktionen.
-- Kein Zugriff auf das Spiel, auf BankCredit oder auf HW. Alles kommt als Parameter herein.
-- Gueltig fuer Luau (Spiel) und Lua 5.1 (Offline-Tests). Nur ASCII.
-- Offline getestet in tests/bank/test_01_regeln.lua.
--
-- Monate sind fortlaufende Monate wie HW.month(). "Monatsreihen" sind Tabellen monat -> Zahl
-- (einnahmen[m] = Einnahmen des abgeschlossenen Monats m, netto[m] = Nettostand am Ende von Monat m).

HWBankRegeln = {}

local R = HWBankRegeln

R.SCORE_START = 50
R.SCORE_MIN = 0
R.SCORE_MAX = 100
-- B1: Betraege reisen bei BankCredit als Float32 (Loan.lua:116-117). Ganze Euro sind bis 16.777.216 genau.
R.FLOAT32_SICHER = 16000000

local function round(x)
    return math.floor(x + 0.5)
end

local function clamp(x, lo, hi)
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

R.round = round
R.clamp = clamp

-- ------------------------------------------------------------------ Kredit-Grundrechnung

-- Monatsrate eines Annuitaetenkredits, gleiche Formel wie BankCredit (LoanService.lua:46-52).
function R.annuitaet(betrag, zinsJahr, monate)
    if monate == nil or monate <= 0 then return betrag end
    local r = zinsJahr / 100 / 12
    if r == 0 then return betrag / monate end
    local q = (1 + r) ^ monate
    return betrag * r * q / (q - 1)
end

-- ------------------------------------------------------------------ B1 Obergrenze je Hof

-- kapazitaet: Gesamtkapazitaet der Bank; anteil: Prozent davon fuer EINEN Hof (BankCredit: 25);
-- hofMax: harte Obergrenze je Hof wegen Float32 (0 = keine).
function R.hofGrenze(kapazitaet, anteil, hofMax)
    local grenze = (kapazitaet or 0) * clamp(anteil or 100, 0, 100) / 100
    if hofMax ~= nil and hofMax > 0 and grenze > hofMax then grenze = hofMax end
    return grenze
end

-- ------------------------------------------------------------------ B6 Zahlungshistorie (Score)

-- p = { gut, sehrGut, schwach, rahmenGut, rahmenSehrGut, rahmenSchwach (Prozent),
--       zinsGut, zinsSehrGut, zinsSchwach (Punkte), stufenlos (bool) }

function R.scoreKlasse(score, p)
    if score >= p.sehrGut then return "sehrgut" end
    if score >= p.gut then return "gut" end
    if score < p.schwach then return "schwach" end
    return "mittel"
end

-- Aufschlag auf den Zins in Punkten (negativ = guenstiger). Immer in Klassen.
function R.scoreZinsDelta(score, p)
    local klasse = R.scoreKlasse(score, p)
    if klasse == "sehrgut" then return -p.zinsSehrGut end
    if klasse == "gut" then return -p.zinsGut end
    if klasse == "schwach" then return p.zinsSchwach end
    return 0
end

-- Faktor auf den Kreditrahmen des Hofs.
-- In Klassen: ab "gut" +rahmenGut %, ab "sehr gut" +rahmenSehrGut %, unter "schwach" -rahmenSchwach %.
-- Stufenlos: gerade Linien durch dieselben Stuetzpunkte (Start 50 -> 0 %), damit jede saubere Tilgung
-- den Rahmen sichtbar hebt.
function R.scoreRahmenFaktor(score, p)
    score = clamp(score, R.SCORE_MIN, R.SCORE_MAX)
    local prozent = 0
    if not p.stufenlos then
        local klasse = R.scoreKlasse(score, p)
        if klasse == "sehrgut" then prozent = p.rahmenSehrGut
        elseif klasse == "gut" then prozent = p.rahmenGut
        elseif klasse == "schwach" then prozent = -p.rahmenSchwach end
    elseif score >= p.sehrGut then
        prozent = p.rahmenSehrGut
    elseif score >= p.gut then
        prozent = p.rahmenGut + (p.rahmenSehrGut - p.rahmenGut) * (score - p.gut) / math.max(1, p.sehrGut - p.gut)
    elseif score >= R.SCORE_START then
        prozent = p.rahmenGut * (score - R.SCORE_START) / math.max(1, p.gut - R.SCORE_START)
    elseif score > p.schwach then
        prozent = -p.rahmenSchwach * (R.SCORE_START - score) / math.max(1, R.SCORE_START - p.schwach)
    else
        prozent = -p.rahmenSchwach
    end
    -- auf Zehntelprozent runden: Server und Client rechnen aus derselben Ganzzahl dasselbe
    return 1 + round(prozent * 10) / 1000
end

-- Punkte fuer eine eingezogene Rate. jahrPlus: schon vergebene Raten-Punkte in diesem Jahr.
function R.scoreRate(puenktlich, jahrPlus, maxJahr)
    if not puenktlich then return 0 end
    if (jahrPlus or 0) >= maxJahr then return 0 end
    return 1
end

-- Punkte fuer einen vollstaendig getilgten Kredit. Schutz gegen "aufnehmen und sofort tilgen": minRaten.
-- p = { klein, gross (Betraege), plusKlein, plusGross, minRaten }
function R.scoreTilgung(betrag, raten, p)
    if (raten or 0) < p.minRaten then return 0 end
    if betrag >= p.gross then return p.plusGross end
    if betrag >= p.klein then return p.plusKlein end
    return 0
end

function R.scoreAendern(score, delta)
    return clamp(round((score or R.SCORE_START) + delta), R.SCORE_MIN, R.SCORE_MAX)
end

-- Naechste bessere Klasse und fehlende Punkte ("noch 3 Punkte bis Gut"). nil, wenn schon ganz oben.
function R.scoreNaechsterSchritt(score, p)
    if score >= p.sehrGut then return nil, 0 end
    if score >= p.gut then return "sehrgut", p.sehrGut - score end
    if score >= p.schwach then return "gut", p.gut - score end
    return "mittel", p.schwach - score
end

-- ------------------------------------------------------------------ Einkommen der abgeschlossenen Monate

-- Schnitt der letzten "fenster" abgeschlossenen Monate VOR "monat". Monate ohne Eintrag zaehlen nicht mit
-- (unbekannt ist nicht null). Gezaehlt wird erst ab dem ersten Monat mit Einnahmen: ein neuer Hof, der noch
-- nichts verkauft hat (die erste Ernte kommt nach Monaten), hat keine Historie - nicht "Einkommen null".
-- Liefert schnitt (Ganzzahl), anzahlMonate.
function R.einkommenSchnitt(einnahmen, monat, fenster)
    local erster = nil
    for m, v in pairs(einnahmen) do
        if v > 0 and (erster == nil or m < erster) then erster = m end
    end
    if erster == nil then return 0, 0 end
    local summe, anzahl = 0, 0
    for m = math.max(monat - fenster, erster), monat - 1 do
        local v = einnahmen[m]
        if v ~= nil then
            summe = summe + v
            anzahl = anzahl + 1
        end
    end
    if anzahl == 0 then return 0, 0 end
    return round(summe / anzahl), anzahl
end

local function summe(reihe, von, bis)
    local s, n = 0, 0
    for m = von, bis do
        if reihe[m] ~= nil then
            s = s + reihe[m]
            n = n + 1
        end
    end
    return s, n
end

-- ------------------------------------------------------------------ B9 Haushaltspruefung

-- a = { schnitt, monate, minMonate, raten (laufende Monatsraten des ganzen Hofs), rateNeu, quote (Prozent) }
-- Liefert ok, grund: "ohne_historie" (nur die Sicherheiten-Grenze gilt), "ok", "raten".
function R.haushalt(a)
    if (a.monate or 0) < (a.minMonate or 1) then return true, "ohne_historie" end
    local grenze = (a.schnitt or 0) * (a.quote or 0) / 100
    if (a.raten or 0) + (a.rateNeu or 0) <= grenze then return true, "ok" end
    return false, "raten"
end

-- ------------------------------------------------------------------ B3 Dispo auf Antrag

-- a = { monat, einnahmen, netto, fenster, minUmsatzMonate, mahnStufe, sperre, score, minScore,
--       sperrBis (Monat, bis zu dem nach einer Ablehnung kein neuer Antrag geht), bewilligt (bool) }
-- Liefert bewilligt, grund:
--   "schon"       es gibt schon einen bewilligten Dispo
--   "sperrfrist"  nach einer Ablehnung noch gesperrt
--   "mahnung"     offene Mahnung, Kreditsperre oder schwache Zahlungshistorie
--   "historie"    die Bank kennt den Hof noch nicht lange genug
--   "umsatz"      Umsaetze zu unregelmaessig
--   "entwicklung" die Entwicklung zeigt nach unten
--   "ok"
function R.dispoAntrag(a)
    if a.bewilligt then return false, "schon" end
    if a.sperrBis ~= nil and a.monat < a.sperrBis then return false, "sperrfrist" end
    if (a.mahnStufe or 0) > 0 or a.sperre or (a.score or R.SCORE_START) < (a.minScore or 0) then
        return false, "mahnung"
    end
    local f = a.fenster
    local _, bekannt = summe(a.einnahmen, a.monat - f, a.monat - 1)
    if bekannt < f or a.netto[a.monat] == nil or a.netto[a.monat - f] == nil then
        return false, "historie"
    end
    local mitUmsatz = 0
    for m = a.monat - f, a.monat - 1 do
        if (a.einnahmen[m] or 0) > 0 then mitUmsatz = mitUmsatz + 1 end
    end
    if mitUmsatz < a.minUmsatzMonate then return false, "umsatz" end
    -- positive Entwicklung: der Hof steht nicht schlechter da als vor "fenster" Monaten
    -- ODER er nimmt mehr ein als im gleich langen Zeitraum davor (nur wenn der bekannt ist).
    local besserGestellt = a.netto[a.monat] >= a.netto[a.monat - f]
    local jetzt = summe(a.einnahmen, a.monat - f, a.monat - 1)
    local davor, davorBekannt = summe(a.einnahmen, a.monat - 2 * f, a.monat - f - 1)
    local mehrUmsatz = davorBekannt == f and jetzt >= davor and jetzt > 0
    if not (besserGestellt or mehrUmsatz) then return false, "entwicklung" end
    return true, "ok"
end

-- Rahmen eines bewilligten Dispos: Monatseinnahmen (Schnitt) mal Faktor, auf volle 1.000 gerundet,
-- zwischen minimum und maximum.
function R.dispoRahmen(schnitt, faktor, minimum, maximum)
    local rahmen = math.floor(((schnitt or 0) * faktor) / 1000 + 0.5) * 1000
    return clamp(rahmen, minimum, math.max(minimum, maximum))
end

-- Monatliche Neubemessung: waechst sofort, schrumpft hoechstens um schrumpfMax Prozent je Monat.
function R.dispoNeuBemessen(alt, ziel, schrumpfMax, minimum)
    if ziel >= alt then return ziel end
    local untergrenze = math.floor(alt * (100 - schrumpfMax) / 100 / 1000 + 0.5) * 1000
    return math.max(ziel, untergrenze, minimum)
end

-- ------------------------------------------------------------------ B3 Sollzins

-- minus: Betrag des negativen Kontostands (positiv). Zins in Prozent p. a., gebucht wird ein Zwoelftel.
-- Liefert zinsGesamt (Ganzzahl), ueberzug (Teil ueber der Grenze).
function R.sollzins(minus, grenze, zinsRahmen, zinsUeber)
    if minus == nil or minus <= 0 then return 0, 0 end
    local imRahmen = math.min(minus, grenze)
    local ueber = math.max(0, minus - grenze)
    local zins = imRahmen * zinsRahmen / 100 / 12 + ueber * zinsUeber / 100 / 12
    return math.max(1, round(zins)), ueber
end

-- ------------------------------------------------------------------ B7 Mahnleiter

-- alt  = { stufe (0..3), minusMonate }
-- lage = { stand (Kontostand), grenze (geduldeter Ueberzug bzw. bewilligter Dispo), lagerwert (Vorraete,
--          wie die Bank sie als Sicherheit bewertet), einfuehrung (bool), warnAb (Prozent, z. B. 80) }
-- Liefert neu = { stufe, minusMonate }, ereignis:
--   "ruhe"       Konto nicht im Minus, nichts war offen
--   "frei"       Konto ausgeglichen: Stufe und Sperre fallen weg
--   "im_rahmen"  Minus innerhalb der Grenze
--   "warn"       Minus innerhalb der Grenze, aber ab warnAb Prozent davon
--   "hinweis"    ueber der Grenze, aber Einfuehrungsphase: nur Hinweis
--   "stufe1"     Erinnerung
--   "stufe2"     Mahngebuehr und Verzugszins (auch in jedem weiteren Monat ueber der Grenze)
--   "stufe2_lager" waere Stufe 3, aber die Vorraete decken den Ueberzug: bleibt bei Stufe 2
--   "stufe3"     Kreditsperre (neu erreicht)
--   "stufe3_weiter" Kreditsperre besteht weiter
-- Stufe 3 gibt es nur, wenn das Konto laenger als 3 Monate im Minus ist UND ueber der Grenze liegt.
function R.mahnSchritt(alt, lage)
    local stufe = alt.stufe or 0
    local minusMonate = alt.minusMonate or 0
    if lage.stand >= 0 then
        if stufe > 0 or minusMonate > 0 then return { stufe = 0, minusMonate = 0 }, "frei" end
        return { stufe = 0, minusMonate = 0 }, "ruhe"
    end
    minusMonate = minusMonate + 1
    local minus = -lage.stand
    if minus <= lage.grenze then
        local ereignis = "im_rahmen"
        if lage.grenze > 0 and minus >= lage.grenze * (lage.warnAb or 80) / 100 then ereignis = "warn" end
        return { stufe = stufe, minusMonate = minusMonate }, ereignis
    end
    if lage.einfuehrung then
        return { stufe = stufe, minusMonate = minusMonate }, "hinweis"
    end
    local ueber = minus - lage.grenze
    if stufe == 0 then return { stufe = 1, minusMonate = minusMonate }, "stufe1" end
    if stufe == 1 then return { stufe = 2, minusMonate = minusMonate }, "stufe2" end
    if stufe >= 3 then return { stufe = 3, minusMonate = minusMonate }, "stufe3_weiter" end
    -- Stufe 2 -> 3?
    if minusMonate <= 3 then return { stufe = 2, minusMonate = minusMonate }, "stufe2" end
    if (lage.lagerwert or 0) >= ueber then return { stufe = 2, minusMonate = minusMonate }, "stufe2_lager" end
    return { stufe = 3, minusMonate = minusMonate }, "stufe3"
end

-- ------------------------------------------------------------------ B4 Guthabenzins und Festgeld

-- Zinssatz fuer Guthaben: Basiszins der Bank minus Abschlag, nie negativ.
function R.guthabenSatz(basisZins, abschlag)
    return math.max(0, (basisZins or 0) - (abschlag or 0))
end

-- Monatlicher Guthabenzins auf (Guthaben - Restschuld). Liefert zins (Ganzzahl), basis.
function R.guthabenzins(stand, schulden, satz)
    local basis = math.max(0, (stand or 0) - (schulden or 0))
    if basis <= 0 or satz <= 0 then return 0, basis end
    return math.floor(basis * satz / 100 / 12), basis
end

-- bonus = { [3] = 0.5, [6] = 1.0, [12] = 1.5 }. Liefert den festen Satz oder nil bei falscher Laufzeit.
function R.festgeldSatz(basisZins, abschlag, laufzeit, bonus)
    local b = bonus[laufzeit]
    if b == nil then return nil end
    return R.guthabenSatz(basisZins, abschlag) + b
end

-- Zins eines Festgelds ueber "monate" (einfach, ohne Zinseszins), Ganzzahl.
function R.festgeldZins(betrag, satz, monate)
    return math.floor(betrag * satz / 100 * monate / 12)
end

-- ------------------------------------------------------------------ B12 Liquiditaets-Ampel

-- stand: Kontostand heute; zeilen: Faelligkeiten { monat, betrag } (negativ = Abfluss);
-- von..bis: betrachtete Monate. puffer: Prozent der Abfluesse, die uebrig bleiben sollen.
-- Liefert farbe ("gruen" | "gelb" | "rot"), rest, abfluss, zufluss.
function R.ampel(stand, zeilen, von, bis, puffer)
    local abfluss, zufluss = 0, 0
    for _, z in ipairs(zeilen) do
        if z.monat ~= nil and z.monat >= von and z.monat <= bis and type(z.betrag) == "number" then
            if z.betrag < 0 then abfluss = abfluss - z.betrag else zufluss = zufluss + z.betrag end
        end
    end
    local rest = (stand or 0) + zufluss - abfluss
    local farbe = "gruen"
    if rest < 0 then
        farbe = "rot"
    elseif rest < abfluss * (puffer or 0) / 100 then
        farbe = "gelb"
    end
    return farbe, rest, abfluss, zufluss
end

-- Summe der Faelligkeiten eines Zeitraums (negativ = es fliesst mehr ab als zu).
function R.faelligSumme(zeilen, von, bis)
    local s = 0
    for _, z in ipairs(zeilen) do
        if z.monat ~= nil and z.monat >= von and z.monat <= bis and type(z.betrag) == "number" then
            s = s + z.betrag
        end
    end
    return s
end
