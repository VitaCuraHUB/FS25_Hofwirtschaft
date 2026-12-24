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
    -- erst der Satz in ganzen Hundertsteln, dann EINE Division: sonst fehlt bei manchen Saetzen 1 Euro
    local satz100 = math.floor(satz * 100 + 0.5)
    return math.floor(betrag * satz100 * monate / 120000)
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
