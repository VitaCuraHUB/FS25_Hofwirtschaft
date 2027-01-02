-- FS25_Hofwirtschaft - Bank (Modul 4): Bonitaet und Kreditpruefung als REINE Funktionen (ab 0.3.99).
-- Regelwerk: HOFWIRTSCHAFT-BONITAET-REGELWERK.md (Stand 20.12.2026, mit Alex' Entscheidungen aus Abschnitt 22).
-- Kein Zugriff auf das Spiel, auf BankCredit oder auf HW. Alles kommt als Parameter herein.
-- Gueltig fuer Luau (Spiel) und Lua 5.1 (Offline-Tests). Nur ASCII.
-- Offline getestet in tests/bank/test_12_bonitaet.lua und test_13_abnahme.lua.
--
-- Zwei getrennte Dinge:
--   Die NOTE (Stufe 0..4) entsteht aus Verhalten und Verlauf (Q.punkte, Q.noteRoh).
--   Der SPIELRAUM entsteht aus Zahlen (Q.auslastung). Die Auslastung steckt nicht in der Note.
-- Dazu etwas Hausbank: Kulanz ueber die Grenze hinaus, die mit guter Geschichte waechst, und ein Gegenangebot,
-- das nicht immer kommt. Beides haengt an festen Zufallszahlen je Hof, Fahrzeug und Monat (Q.zufall) -
-- wiederholtes Anfragen oder Neuladen wuerfelt nicht neu.

HWBankBonitaet = {}

local Q = HWBankBonitaet

Q.NOTEN = { "kritisch", "vorsichtig", "solide", "gut", "ausgezeichnet" }     -- Stufe 0..4 -> NOTEN[stufe + 1]

-- Startzahlen (Regelwerk Abschnitt 14). Felder mit fuenf Werten gelten fuer die Stufen 0..4.
Q.P = {
    -- Note
    schwellen = { 0, 25, 45, 65, 77 },      -- ab so vielen Punkten
    alter = { 0, 0, 4, 8, 16 },             -- fruehestens ab so vielen aktiven Monaten (gerechnet fuer 2 Monate je Abend)
    topBraucht = 1,                         -- "ausgezeichnet" braucht so viele sauber beendete Finanzierungen
    seriePlus = 0.5, serieMax = 10,
    tilgMinRaten = 12, tilgJe = 8000, tilgVoll = 24, tilgMax = 8, tilgSummeMax = 16,
    tilgFrueh = 3,          -- vorzeitig abbezahlt zaehlt wie durchgelaufen, sobald so viele Raten gezahlt sind
    gefangenPlus = 6,
    alterPlus = 0.25, alterMax = 6,
    umsatzBasis = 60000, umsatzMin = 72000, umsatzHub = 20, umsatzPlus = 6, umsatzMinus = 26,
    -- Entwicklung gegen die eigene Staerke: verglichen wird mit dem Vorjahr, mindestens mit hochAnteil Prozent des besten
    -- geglaetteten Jahres der letzten drei Jahre; erst unter 90 % davon gibt es Abzug (umsatzAbHub je 100 %)
    umsatzAbHub = 60, hochAnteil = 80,
    -- Ertragskraft aus dem anerkannten Ueberschuss: ertragFach * log2(Ueberschuss / Sockel)
    ertragFach = 3.5, ertragMin = 4, ertragMax = 8,
    -- so viel Jahresumsatz braucht "solide", "gut", "ausgezeichnet"; wer die Stufe schon hat, darf minNachsicht Prozent darunter
    minSolide = 60000, minGut = 150000, minTop = 400000, minNachsicht = 10,
    kostenLang = 24,        -- so viele Monate Kosten ueber den Einnahmen: hoechstens "vorsichtig"
    kontoMinus = 1, kontoUeber = 1.5, kontoDispoVoll = 2, kontoMax = 18,
    kontoSperre = 6,        -- ab so vielen Minusmonaten (der letzten 12 aktiven) hoechstens "solide"
    -- laufende Kosten: erst ab so vielen bekannten Monaten; Quote nie unter kostenQuoteMin; Kosten ueber den Einnahmen
    kostenAbMonaten = 6, kostenQuoteMin = 25, kostenAbBasis = 4, kostenAbFach = 8, kostenAbMax = 8,
    -- Tempo: aufwaerts nach hochMonate Monatswechseln, abwaerts aus wirtschaftlichen Gruenden erst nach runterMonate und
    -- dann eine Stufe, die naechste fruehestens runterAbstand Monate spaeter
    hochMonate = 2, runterMonate = 3, runterAbstand = 6, vorwarnAbstand = 6,
    -- aufsteigen nur mit laufenden Einnahmen (Q.laufend): in den letzten laufFenster zaehlenden Monaten mindestens
    -- laufAnteil Prozent des Mindestumsatzes der Zielstufe, nie unter laufMin; Wintermonate ohne Einnahme zaehlen nicht
    laufAn = 1, laufFenster = 2, laufAnteil = 10, laufMin = 3000,
    laufWinter = { [12] = true, [1] = true, [2] = true },
    talErholung = 120,      -- nach einem Abstieg wegen zu wenig Einnahmen: aufwaerts erst, wenn sie auf so viel Prozent des Tiefs sind
    vertragMinus = 2, vertragMax = 8,
    ruecklageTeiler = 3, ruecklageBasis = 2000, ruecklageMax = 5,
    hkSchritt = 5, hkVerlaufMax = 5,        -- Punkte, nicht mit hkMax (Kreditbetrag in Euro) verwechseln
    -- Jahresziel (BankZiel.lua): so viele Zinspunkte weniger, ein Jahr lang; bei "ausgezeichnet" etwas mehr
    zielZins = 0.25, zielZinsTop = 0.4,
    abschlussAmt = 2, abschlussKanzlei = 3, gewinnPlus = 3, gewinnMinus = 3, steuerOffen = 2,
    stetig9 = 2, stetig6 = 1,
    gespraech = 2, gespraechFrist = 12, gespraechOhneRueck = 50,     -- frueh reden (ohne Rueckstand) kostet halb so viel
    abzug = 4, abzugFrist = 12,
    gewichtKuendigung = 45, fristKuendigung = 36, fristKuendigungKurz = 24, kurzMonate = 3,
    gewichtRueckgabe = 10, fristRueckgabe = 12,
    -- Ueberschuss und Auslastung
    kostenQuote = 50, quoteMin = 45, quoteMax = 70,
    sockel = 4000, sockelKreditMax = 30000, deckelSteigung = 6,
    horizont = 24, sicherheitAnteil = 47, dispoBlanko = 25, festgeldBeleihung = 80,
    auslastung = { 0, 50, 60, 65, 70 },
    -- Hausbank
    -- gibt es ein Gegenangebot, nennt die Bank es immer (gegenBasis 100): der Zufall wirkt nur noch bei der Kulanz
    kulanzBasis = 0, kulanzMax = 8, gegenBasis = 100,
    -- Zutrauen: bis zu welchem Neugeraet (Euro, Preisniveau) die Bank zurzeit mitgeht; Brief je Sprosse hoechstens alle
    zutrauen = { 15000, 30000, 50000, 75000, 100000, 150000, 200000, 250000, 300000, 400000, 500000, 750000, 1000000 },
    sprosseAbstand = 6,
    -- Vertrag
    anzMin = { 50, 30, 20, 10, 0 },
    laufzeit = { 36, 48, 60, 72, 84 },
    zins = { 4.0, 3.5, 2.5, 1.5, 0.75 },
    zinsDeckungMax = 1.5, zinsDeckungSpanne = 0.6,
    gebrauchtAufschlag = 1.0, gebrauchtLaufzeit = 48,
    langAb = 60, langAufschlag = 0.5,
    fzMin = 2500, fzMax = 1000000,
    gebuehr = 1, gebuehrMin = 100,
    auswegAnzahlung = 50, auswegKreditMax = 20000, auswegJahr = 2,
    auswegWertAnteil = 25,      -- Verkaufswert des Geraets: mindestens so viel Prozent des Kredits beim kleinen Geschaeft
    knapp = 10,
    -- Hofkredit (Huelle um BankCredit)
    hkZins = { 1.0, 0.5, 0, -0.5, -1.0 },
    -- Hofkredit direkt bei unserer Bank (Q.pruefeHof). Zweck 1 Land/Gebaeude, 2 Maschinen, 3 Betriebsmittel.
    hkAufschlag = { 3.0, 2.5, 1.75, 1.0, 0.5 }, hkDeckungMax = 1.5, hkZinsMin = 0.5,
    hkZweckZins = { 0, 0.5, 1.5 }, hkZweckLaufzeit = { 240, 120, 36 },
    hkLaufzeit = { 0, 120, 180, 240, 240 }, hkLangAb = 120, hkLangAufschlag = 0.25, hkNorm = 120,
    hkMin = 10000, hkMax = 1500000, hkAnzahlMax = 1,
    -- DARLEHEN 1.2.0: ein Darlehen zur Zeit, Aufstocken, Eigenanteil, Zweckbindung, Gesamtschulden-Deckel
    schuldenFaktor = { 0, 0.3, 0.7, 1.4, 2.0 },     -- alle Schulden zusammen hoechstens Faktor * Jahresumsatz
    maschinenAnlauf = 12,
    maschinenFaktor = { 0, 0.3, 0.4, 0.8, 1.4 },    -- davon Maschinen auf Raten (Alex: nicht nach zwei Abenden alles finanziert)
    hkStockNach = 12,       -- Aufstocken fruehestens so viele Monate nach der letzten Auszahlung
    hkBetriebTeil = 25,     -- Betriebsmittel: hoechstens so viel Prozent des Jahresumsatzes
    hkVorsichtigAb = 50000, -- "vorsichtig" bekommt ab diesem Betrag nichts (ausser dem Gruenderdarlehen)
    hkEigen = { 20, 20, 20, 20, 10 },               -- Bauen und Land: so viel Prozent selbst auf Konto oder Festgeld
    hkBauDeckung = 80,      -- mit Eigenanteil zaehlt das Gebaute/Gekaufte zu so viel Prozent als Sicherheit
    hkBindMonate = 6, hkBindWarn = 4, hkBindToleranz = 10, hkBindVerkauf = 12, hkBindAbzug = 15, hkBindFrist = 12,
    hkGebuehr = 0.5, hkGebuehrMin = 250, hkSonderGebuehr = 0,
    hkLand = 60, hkGebaeude = 50, hkMaschinen = 40,
    -- Gruenderjahr (BankGruender.lua). gruender = 1 gibt dort zusaetzlich mildere Werte fuer die Fahrzeugfinanzierung
    -- (Vorgabe aus). Q.pruefe kennt diese Werte nicht, es bekommt eine angepasste Kopie.
    gruender = 0, gruenderMonate = 12, gruenderSpaetestens = 24,
    gruenderKreditMax = 120000, gruenderGrenze = 85, gruenderHorizont = 60, gruenderAnz = 20, gruenderPause = 12,
    -- Hofdarlehen im Gruenderjahr: so viel geht auch ohne Einnahmen (Deckel und Grenze nach Umsatz)
    grHofBoden = 50000,
    grHofGrenze = 80,      -- und bis zu dieser Auslastung in Prozent (sonst bliebe es bei 25.000)
    grAn = 1,             -- Startpakete anbieten (BankPakete.lua)
    grAlle = 0,           -- 1: auch noch nicht freigegebene Pakete waehlbar (nur zum Testen)
}

local function round(x) return math.floor(x + 0.5) end

local function clamp(x, lo, hi)
    if x < lo then return lo end
    if x > hi then return hi end
    return x
end

Q.round = round
Q.clamp = clamp

-- ------------------------------------------------------------------ fester Zufall

-- Zahl in [0, 1) aus Kennung des Spielstands, Hof, Fahrzeug, Monat und einem Salz. Gleiche Eingabe, gleiche Zahl.
function Q.zufall(saat, farmId, fahrzeug, monat, salz)
    local text = tostring(saat) .. "|" .. tostring(farmId) .. "|" .. tostring(fahrzeug) .. "|" .. tostring(monat) .. "|" .. tostring(salz)
    local h = 7
    for i = 1, #text do
        h = (h * 31 + string.byte(text, i)) % 2147483647
    end
    -- nichtlinear nachmischen (Durchsicht M3: die einfache Mischung wechselte im Zweimonatstakt zwischen zwei Werten).
    -- Nur Zahlen unter 2^53: laeuft in Lua 5.1 und Luau gleich.
    for _ = 1, 3 do
        local lo, hi = h % 65536, math.floor(h / 65536)
        h = (lo * hi + lo * 40503 + hi * 25173 + 12345) % 2147483647
        h = (h * 48271) % 2147483647
    end
    return h / 2147483647
end

-- ------------------------------------------------------------------ Einnahmen und Ueberschuss

local function summe(reihe, von, bis)
    local s = 0
    for m = von, bis do s = s + (reihe[m] or 0) end
    return s
end

-- Umsatz eines Jahres aus Sicht der Bank: die letzten 12 abgeschlossenen Monate, mindestens aber die Haelfte der
-- letzten 24 (glaettet, wenn der Ernteverkauf von Jahr zu Jahr um ein, zwei Monate wandert). Fehlende Monate = 0.
function Q.umsatz(einnahmen, monat)
    return math.max(summe(einnahmen, monat - 12, monat - 1), 0.5 * summe(einnahmen, monat - 24, monat - 1))
end

-- Umsatz der 12 Monate davor (fuer die Entwicklung)
function Q.umsatzAlt(einnahmen, monat)
    return summe(einnahmen, monat - 24, monat - 13)
end

-- Monate mit Einnahmen in den letzten 12
function Q.einnahmeMonate(einnahmen, monat)
    local n = 0
    for m = monat - 12, monat - 1 do
        if (einnahmen[m] or 0) >= 1000 then n = n + 1 end      -- ein Kleinverkauf macht noch keinen Monat mit Einnahmen (Durchsicht K5)
    end
    return n
end

-- Gewinnquote: ohne Abschluss die feste Kostenquote, mit Abschluss die echte, begrenzt. Ohne Abschluss, aber mit
-- bekannten laufenden Kosten (kostenJahr, Jahresumsatz) sieht die Bank das Konto: 1 - Kosten/Umsatz, nie ueber die
-- feste Quote und nie unter kostenQuoteMin. Der Steuerberater (Abschluss) kann die Quote bis quoteMax heben.
function Q.gewinnquote(gewinn, umsatzAbschluss, p, kostenJahr, umsatz)
    if type(gewinn) ~= "number" or type(umsatzAbschluss) ~= "number" or umsatzAbschluss <= 0 then
        local fest = p.kostenQuote / 100
        if type(kostenJahr) == "number" and type(umsatz) == "number" and umsatz > 0 then
            return clamp(1 - kostenJahr / umsatz, math.min(fest, p.kostenQuoteMin / 100), fest)
        end
        return fest
    end
    return clamp(gewinn / umsatzAbschluss, p.quoteMin / 100, p.quoteMax / 100)
end

-- Anerkannter Monatsueberschuss. Liefert ue, sockelModus (true = die Einnahmen tragen den Sockel noch nicht).
function Q.ueberschuss(umsatz, q, p)
    local echt = (umsatz or 0) / 12 * q
    if echt >= p.sockel then return echt, false end
    return p.sockel, true
end

-- ------------------------------------------------------------------ Sicherheiten und Auslastung

function Q.sicherheit(verkaufswert, p)
    return math.max(0, verkaufswert or 0) * p.sicherheitAnteil / 100
end

-- vertraege = Liste { rest, wert (Verkaufswert des Fahrzeugs, 0 ohne Fahrzeug), rate }. Liefert ungedeckt, raten, restSumme.
function Q.bestand(vertraege, p)
    local u, f, rest = 0, 0, 0
    for _, v in ipairs(vertraege or {}) do
        u = u + math.max(0, (v.rest or 0) - Q.sicherheit(v.wert, p))
        f = f + (v.rate or 0)
        if not v.paket then rest = rest + (v.rest or 0) end      -- Startpaket: nur die Rate zaehlt, nicht im Deckel
    end
    return u, f, rest
end

-- Ruecklage aus Festgeld: der kleinere Wert aus heutigem Stand und dem Mittel der letzten Monatswechsel, beliehen
function Q.ruecklage(festgeldHeute, festgeldMittel, p)
    return math.min(festgeldHeute or 0, festgeldMittel or 0) * p.festgeldBeleihung / 100
end

-- l = { H, F, U, R, ue, dispo }. Liefert die Auslastung als Zahl (0,6 = 60 %).
function Q.auslastung(l, p)
    local u = (l.U or 0) + (l.dispo or 0) * p.dispoBlanko / 100
    local r = l.R or 0
    local un, rf = math.max(0, u - r), math.max(0, r - u)
    local nenner = (l.ue or 0) + rf / p.horizont
    if nenner <= 0 then return math.huge end
    return ((l.H or 0) + (l.F or 0) + un / p.horizont) / nenner
end

-- Kredit-Deckel fuer Hoefe mit wenig nachgewiesenen Einnahmen: am Sockel gilt sockelKreditMax, darueber waechst er
-- gleichmaessig und entfaellt beim doppelten Sockel (Durchsicht M1). nil = kein Deckel.
function Q.deckelMax(umsatz, q, p)
    local echt = (umsatz or 0) / 12 * q
    if echt >= 2 * p.sockel then return nil end
    return p.sockelKreditMax * (1 + p.deckelSteigung * math.max(0, echt / p.sockel - 1))
end

-- ------------------------------------------------------------------ Gesamtschulden-Deckel (DARLEHEN 1.2.0)

-- So viele Schulden traegt der Hof insgesamt (Finanzierungen, Hofdarlehen, Startpaket, Restschuldplaene zusammen):
-- Faktor der Einstufung mal Jahresumsatz. Untergrenzen: der Sockel (ab "vorsichtig") und boden (Gruenderjahr).
function Q.schuldenDeckel(umsatz, stufe, p, boden)
    stufe = stufe or 1
    local d = (p.schuldenFaktor[stufe + 1] or 0) * math.max(0, umsatz or 0)
    if stufe >= 1 then d = math.max(d, p.sockelKreditMax) end
    return math.floor(math.max(d, boden or 0) + 0.5)
end

-- Dasselbe nur fuer Maschinen auf Raten (und Restschuldplaene)
-- n (Punkte, nil = voller Wert): nach einem Aufstieg waechst der Faktor ueber die ersten maschinenAnlauf Punkte der neuen Stufe hinein,
-- statt sich in einem Monat zu verdoppeln (im Spiel gemessen: 82.000 -> 312.000)
function Q.maschinenDeckel(umsatz, stufe, p, n)
    stufe = stufe or 1
    local faktor = p.maschinenFaktor[stufe + 1] or 0
    if n ~= nil and stufe >= 2 and (p.maschinenAnlauf or 0) > 0 then
        local vorher = p.maschinenFaktor[stufe] or 0
        faktor = vorher + (faktor - vorher) * clamp((n - p.schwellen[stufe + 1]) / p.maschinenAnlauf, 0, 1)
    end
    local d = faktor * math.max(0, umsatz or 0)
    if stufe >= 1 then d = math.max(d, p.sockelKreditMax) end
    return math.floor(d + 0.5)
end

-- So viel neue Schuld passt noch darunter. ruecklage (beliehenes Festgeld) liegt bei der Bank und zaehlt dagegen.
function Q.schuldenPlatz(umsatz, stufe, schulden, p, boden, ruecklage)
    return math.max(0, Q.schuldenDeckel(umsatz, stufe, p, boden) - (schulden or 0) + (ruecklage or 0))
end

-- Gruende mit eigenem Textschluessel (sonst "hw_bank_bon_g_" .. Grund)
Q.GRUND_KEY = { schulden = "hw_bank_bon_g_schulden", zweckfremd = "hw_bankv_hk_g_zweckfremd" }

-- so viel geht noch, auf volle Tausend abgerundet (fuer den Ablehnungstext)
local function tausender(x) return math.floor(math.max(0, x) / 1000) * 1000 end

-- ------------------------------------------------------------------ Punkte und Note

-- So viele Raten zaehlt ein sauber beendeter Vertrag { raten = gezahlt, monate = vereinbart }. Wer vorzeitig abbezahlt, steht
-- nicht schlechter da als jemand, der alle Raten laufen laesst. Nur sofort wieder abloesen (unter p.tilgFrueh Raten) bringt
-- weiter nichts. Alte Eintraege kennen ihre Laufzeit nicht: dann gilt die kuerzeste, die es gibt (tilgMinRaten).
function Q.tilgRaten(e, p)
    local raten = e.raten or 0
    if raten < p.tilgFrueh then return raten end
    return math.max(raten, e.monate or p.tilgMinRaten)
end

-- akte = {
--   alter            aktive Monate als Kunde
--   alterPunkte      davon die, die Punkte bringen (nil = alle): ein Hof ohne jede Einnahme waechst nicht weiter
--   serie            aktive Monate in Folge, in denen alle Raten liefen
--   beendet          Liste { betrag, raten } sauber beendeter eigener Finanzierungen
--   gutschrift       Punkte aus der Uebernahme eines alten Stands (zaehlen in den Deckel der beendeten Vertraege)
--   eintraege        Liste { gewicht, frist, t (aktive Monate seit erledigt, nil = offen), gefangen (bool) }
--   umsatz, umsatzAlt   letzte 12 Monate / die 12 davor (auf ein volles Jahr gerechnet)
--   vorjahrOffen     die Bank kennt noch kein Vorjahr: Zuwachs hoechstens wie "gleichbleibend"
--   hoch             bestes geglaettetes Jahr der letzten drei Jahre
--   q                Gewinnquote (ohne: kein Ertrags-Faktor)
--   kosten, kostenEin, kostenMonate   laufende Kosten und Einnahmen der bekannten Monate (hoechstens 12)
--   kontoMinus, kontoUeber   Monate (der letzten 12 aktiven) mit Kontotief unter 0 / unter dem Rahmen
--   dispoVoll        Dispo an 3 Monatswechseln in Folge fast ausgeschoepft
--   neueVertraege    neue Vertraege in den letzten 12 Spielmonaten
--   ruecklageRoh     Festgeld (kleinerer Wert aus heute und Mittel), raten = H + F
--   hkRest, hkRestAlt   Hofkredit-Restschuld heute / vor 12 Monaten (nil = unbekannt)
--   abschluss        nil | "amt" | "kanzlei";  gewinn = Gewinn laut Abschluss (nil = unbekannt)
--   steuerOffen      offener Steuerbescheid
--   einnahmeMonate   Monate mit Einnahmen in den letzten 12
--   gespraech        Liste { t } Bankgespraeche (aktive Monate her)
--   abzug            aktive Monate seit "Ruecklage abgezogen" (nil = nie)
-- }
-- Liefert N (0..100), f (Tabelle der Faktoren nach Namen).
function Q.punkte(akte, p)
    local f = {}
    -- 1 Eintraege (nur Kuendigung / Rueckgabe - Mahnungen hinterlassen nichts)
    local minus, gefangen = 0, 0
    for _, e in ipairs(akte.eintraege or {}) do
        local rest = e.gewicht
        if e.t ~= nil then rest = e.gewicht * math.max(0, 1 - e.t / math.max(1, e.frist)) end
        minus = minus + rest
        if e.gefangen and rest > 0 then gefangen = gefangen + math.min(p.gefangenPlus, rest) end
    end
    f.eintraege = -minus
    f.gefangen = gefangen
    -- 2 puenktliche Serie
    f.serie = math.min(p.serieMax, (akte.serie or 0) * p.seriePlus)
    -- 3 sauber beendete Finanzierungen
    local t = akte.gutschrift or 0
    for _, b in ipairs(akte.beendet or {}) do
        local raten = Q.tilgRaten(b, p)
        if raten >= p.tilgMinRaten then
            t = t + clamp((b.betrag or 0) / p.tilgJe * math.min(1, raten / p.tilgVoll), 0, p.tilgMax)        -- keine Untergrenze (Durchsicht M8)
        end
    end
    f.beendet = math.min(p.tilgSummeMax, t)
    -- 5 Kundenalter
    f.alter = math.min(p.alterMax, (akte.alterPunkte or akte.alter or 0) * p.alterPlus)
    -- 6 Entwicklung des Umsatzes: Verhaeltnis zum Vorjahr; ohne Vorjahr gilt eine feste Basis
    local umsatz = akte.umsatz or 0
    local alt = akte.umsatzAlt or 0
    local rel = umsatz / math.max(alt, p.umsatzBasis)
    local e = clamp((rel - 0.9) * p.umsatzHub, 0, p.umsatzPlus)
    if umsatz < p.umsatzMin then e = 0 end
    if akte.vorjahrOffen then e = math.min(e, 2) end
    -- Abzug nur gegen die eigene Staerke (Vorjahr und bestes Jahr), nie gegen die feste Basis - und erst nach einem Jahr
    local ref = math.max(alt, (akte.hoch or 0) * p.hochAnteil / 100)
    if ref > 0 and (akte.alter or 0) >= 12 and umsatz < 0.9 * ref then
        e = -math.min(p.umsatzMinus, (0.9 - umsatz / ref) * p.umsatzAbHub)
    end
    f.umsatz = e
    -- 6b Ertragskraft: was vom Umsatz uebrig bleiben kann
    f.ertrag = 0
    if type(akte.q) == "number" then
        local x = math.max(1, umsatz / 12 * akte.q)
        f.ertrag = clamp(p.ertragFach * math.log(x / p.sockel) / math.log(2), -p.ertragMin, p.ertragMax)
        -- ein junger Hof bekommt dafuer keinen Abzug; im zweiten Jahr waechst er langsam hinein (kein Sprung im Monat 12)
        if f.ertrag < 0 then f.ertrag = f.ertrag * clamp(((akte.alter or 0) - 12) / 12, 0, 1) end
    end
    -- 6c laufende Kosten ueber den Einnahmen (nur mit einem vollen Jahr bekannter Kosten)
    f.kosten = 0
    if Q.kostenUeber(akte) then
        local r = (akte.kosten or 0) / math.max(1, akte.kostenEin or 0)
        f.kosten = -math.min(p.kostenAbMax, p.kostenAbBasis + (r - 1) * p.kostenAbFach)
    end
    -- 7 Kontofuehrung
    local konto = (akte.kontoMinus or 0) * p.kontoMinus + (akte.kontoUeber or 0) * (p.kontoUeber - p.kontoMinus)
    if akte.dispoVoll then konto = konto + p.kontoDispoVoll end
    f.konto = -math.min(p.kontoMax, konto)
    -- 8 neue Vertraege
    f.vertraege = -math.min(p.vertragMax, math.max(0, (akte.neueVertraege or 0) - 1) * p.vertragMinus)
    -- 9 Ruecklagen
    f.ruecklage = math.min(p.ruecklageMax, (akte.ruecklageRoh or 0) / math.max(akte.raten or 0, p.ruecklageBasis) / p.ruecklageTeiler)
    -- 10 Hofkredit-Verlauf
    f.hofkredit = 0
    if type(akte.hkRestAlt) == "number" and akte.hkRestAlt <= 0 and (akte.hkRest or 0) > 0 then
        f.hofkredit = -p.hkVerlaufMax      -- vor einem Jahr schuldenfrei, heute Hofkredit: voller Abzug (Durchsicht K4)
    elseif type(akte.hkRestAlt) == "number" and akte.hkRestAlt > 0 then
        local prozent = ((akte.hkRest or 0) - akte.hkRestAlt) / akte.hkRestAlt * 100
        f.hofkredit = clamp(-prozent / p.hkSchritt, -p.hkVerlaufMax, p.hkVerlaufMax)
    end
    -- 11 Unterlagen und Gewinn
    local u = 0
    if akte.abschluss == "kanzlei" then u = p.abschlussKanzlei elseif akte.abschluss == "amt" then u = p.abschlussAmt end
    if akte.abschluss ~= nil and type(akte.gewinn) == "number" then
        if akte.gewinn > 0 then u = u + p.gewinnPlus elseif akte.gewinn < 0 then u = u - p.gewinnMinus end
    end
    if akte.steuerOffen then u = u - p.steuerOffen end
    f.unterlagen = u
    -- 12 Stetigkeit
    local em = akte.einnahmeMonate or 0
    f.stetig = em >= 9 and p.stetig9 or (em >= 6 and p.stetig6 or 0)
    -- 13 Bankgespraech, 14 Ruecklage abgezogen
    local g = 0
    for _, x in ipairs(akte.gespraech or {}) do
        g = g + p.gespraech * (x.frueh and p.gespraechOhneRueck / 100 or 1) * math.max(0, 1 - (x.t or 0) / p.gespraechFrist)
    end
    f.gespraech = -g
    f.abzug = akte.abzug ~= nil and -p.abzug * math.max(0, 1 - akte.abzug / p.abzugFrist) or 0

    local n = 50
    for _, wert in pairs(f) do n = n + wert end
    return clamp(n, 0, 100), f
end

-- Kosten ueber den Einnahmen? Erst mit zwoelf bekannten Monaten: eine einzelne Ernte im Jahr zaehlt voll mit
function Q.kostenUeber(akte)
    return (akte.kostenMonate or 0) >= 12 and (akte.kosten or 0) > (akte.kostenEin or 0)
end

-- Stufe 0..4 aus Punkten, Kundenalter und beendeten Finanzierungen (ohne Traegheit).
-- lage (optional) = { umsatz, stufe (bisher), kontoMinus (Monate), kostenUeber, kostenLang }: Deckel nach oben. Zweiter Wert:
-- welcher Deckel greift ("einnahmen" | "konto" | "kosten") oder nil.
function Q.noteRoh(n, alter, beendetZahl, p, lage)
    local stufe = 0
    for s = 1, 4 do
        if n >= p.schwellen[s + 1] and (alter or 0) >= p.alter[s + 1] then stufe = s else break end
    end
    if stufe == 4 and (beendetZahl or 0) < p.topBraucht then stufe = 3 end
    if lage == nil then return stufe end
    local grund = nil
    local function deckel(x, g)
        if stufe > x then stufe, grund = x, g end
    end
    if type(lage.umsatz) == "number" then
        local min = { [2] = p.minSolide, [3] = p.minGut, [4] = p.minTop }
        for s = 2, 4 do
            local braucht = min[s]
            if (lage.stufe or 0) >= s then braucht = braucht * (1 - p.minNachsicht / 100) end
            if lage.umsatz < braucht then
                deckel(s - 1, "einnahmen")
                break
            end
        end
    end
    if (lage.kontoMinus or 0) >= p.kontoSperre then deckel(2, "konto") end
    if lage.kostenUeber then deckel(2, "kosten") end
    if lage.kostenLang then deckel(1, "kosten") end
    return stufe, grund
end

-- Traegheit. z = { auf, ab, abMonat }: Monatswechsel in Folge mit besserer bzw. schlechterer Note in Aussicht und
-- Monat des letzten wirtschaftlichen Abstiegs. Aufwaerts eine Stufe nach p.hochMonate; abwaerts aus wirtschaftlichen
-- Gruenden erst nach p.runterMonate, dann EINE Stufe und die naechste fruehestens p.runterAbstand Monate spaeter.
-- sofort = Vorfall (Kuendigung, Rueckgabe, Startpaket-Strafe, Insolvenz, Mahnstufe ab 4). Liefert stufe, z.
function Q.noteSchritt(alt, roh, z, monat, p, sofort)
    z = z or {}
    local auf, ab, abMonat = z.auf or 0, z.ab or 0, z.abMonat
    local function stand(a, b, m) return { auf = a, ab = b, abMonat = m } end
    if alt == nil then return roh, stand(0, 0, abMonat) end
    if roh == alt then return alt, stand(0, 0, abMonat) end
    if roh < alt then
        if sofort then return roh, stand(0, 0, abMonat) end
        ab = ab + 1
        if ab >= p.runterMonate and (abMonat == nil or (monat or 0) - abMonat >= p.runterAbstand) then
            return alt - 1, stand(0, 0, monat or 0)
        end
        return alt, stand(0, ab, abMonat)
    end
    auf = auf + 1
    if auf >= p.hochMonate then return alt + 1, stand(0, 0, abMonat) end
    return alt, stand(auf, 0, abMonat)
end

-- Kommt laufend Geld aus dem Betrieb? Nur fuer den AUFSTIEG auf die Stufe ziel (1..4), Halten und Fallen fragen nicht.
-- reihe = monat -> Einnahmen (dieselbe Reihe wie beim Umsatz), gespielt = monat -> true, moyFn = Kalendermonat.
-- Zurueck bis laufFenster gespielte Monate ausserhalb des Winters (hoechstens 12). Winter- und spielerlose Monate
-- mit mindestens 1.000 aus diesem Abschnitt stehen mit zur Wahl; es zaehlen die laufFenster besten. So kann Geld
-- aus Winter oder Abwesenheit nur helfen, nie einen guten Monat verdraengen.
function Q.laufend(reihe, gespielt, monat, ziel, p, moyFn)
    local min = ({ 0, p.minSolide, p.minGut, p.minTop })[ziel] or 0
    local schwelle = math.max(p.laufMin, p.laufAnteil * min / 100)
    local werte, n = {}, 0
    for m = monat - 1, monat - 12, -1 do
        local wert = reihe[m] or 0
        if gespielt[m] == true and not p.laufWinter[moyFn(m)] then
            werte[#werte + 1], n = wert, n + 1
            if n >= p.laufFenster then break end
        elseif wert >= 1000 then
            werte[#werte + 1] = wert
        end
    end
    table.sort(werte, function(x, y) return x > y end)
    local s = 0
    for i = 1, math.min(#werte, p.laufFenster) do s = s + werte[i] end
    return #werte > 0 and s >= schwelle
end

-- Tendenz aus den Punkten heute und vor drei Monatswechseln
function Q.tendenz(n, nAlt)
    if type(nAlt) ~= "number" then return "haelt" end
    if n - nAlt >= 2 then return "steigt" end
    if n - nAlt <= -2 then return "faellt" end
    return "haelt"
end

-- Vertrauen 0..1: daran haengt die Kulanz
function Q.vertrauen(n)
    return clamp(((n or 50) - 50) / 40, 0, 1)
end

-- ------------------------------------------------------------------ Vertrag: Zins, Rate, Gebuehr

function Q.zins(basis, stufe, deckung, gebraucht, monate, p)
    local z = (basis or 0) + p.zins[stufe + 1]
    z = z + p.zinsDeckungMax * clamp((1 - (deckung or 0)) / p.zinsDeckungSpanne, 0, 1)
    if gebraucht then z = z + p.gebrauchtAufschlag end
    if (monate or 0) > p.langAb then z = z + p.langAufschlag end
    return math.floor(z * 100 + 0.5) / 100
end

-- gleichbleibende Monatsrate, ganze Euro, aufgerundet (wie BankFinanz.rate)
function Q.rate(betrag, zins, monate)
    if betrag <= 0 or monate <= 0 then return 0 end
    local i = zins / 100 / 12
    if i <= 0 then return math.ceil(betrag / monate) end
    return math.ceil(betrag * i / (1 - (1 + i) ^ (-monate)))
end

function Q.gebuehr(betrag, p)
    if betrag <= 0 then return 0 end
    return math.max(p.gebuehrMin, round(betrag * p.gebuehr / 100))
end

-- hoechste Laufzeit fuer Note und Fahrzeugart
function Q.laufzeitMax(stufe, gebraucht, p)
    local m = p.laufzeit[stufe + 1]
    if gebraucht then m = math.min(m, p.gebrauchtLaufzeit) end
    return m
end

-- ------------------------------------------------------------------ Pruefung eines Antrags

-- a = {
--   preis, pct (Anzahlung in Prozent), monate, gebraucht (bool),
--   wertNeu          Verkaufswert des Fahrzeugs direkt nach dem Kauf
--   stufe, n         Note (0..4) und Punkte
--   sperre           Rueckstand offen oder Mahnstufe ab 2: kein neues Geschaeft
--   mahnStufe, auswegZahl (Ausweg-Vertraege der letzten 12 Spielmonate)
--   basisZins
--   H                Monatsraten der Hofkredite
--   vertraege        laufende Finanzierungen und Restschuldplaene { rest, wert, rate }
--   R                Ruecklage (Q.ruecklage), dispo (Rahmen)
--   umsatz, q        Jahresumsatz und Gewinnquote
--   maschinen        laufende Maschinenfinanzierungen und Restschuldplaene (ohne Startpaket und Strafen)
--   zweites          Startpaket-Belohnung: EINMAL ein zweites kleines Geschaeft, auch wenn das erste noch laeuft
--   schulden         alle Schulden des Hofs heute (nil = Gesamtschulden-Deckel nicht pruefen)
--   maschSchulden    davon Maschinen auf Raten und Restschuldplaene;  deckelStufe = Stufe fuer die Deckel (nil = stufe)
--   zweckfremd       nicht verbautes Bau-Darlehen nach Ablauf der Frist (Euro): solange keine neue Maschine
--   z1, z2           feste Zufallszahlen [0, 1): Kulanz / Gegenangebot
--   anzahlungen, laufzeiten   waehlbare Werte im Kauffenster (aufsteigend)
-- }
-- Liefert r = { art = "zusage" | "gegen" | "nein", pct, monate, anzahlung, betrag, zins, rate, gebuehr,
--               ausweg (bool), kulanz (bool), gruende = { ... }, knapp (bool), A, grenze, stumm (bool) }
--   gruende: "sperre" | "zweckfremd" | "min" | "max" | "eins" | "kritisch" | "ausweg" | "hof" | "raten" | "gross" |
--            "einnahmen" | "schulden";  frei = so viel geht beim Grund "schulden" noch;  zweckfremd = offener Betrag
--   stumm = es gaebe ein Gegenangebot, die Bank nennt es aber nicht
function Q.pruefe(a, p)
    local stufe = a.stufe or 1
    local uBest, fBest, restBest = Q.bestand(a.vertraege, p)
    local ue, sockelModus = Q.ueberschuss(a.umsatz, a.q or p.kostenQuote / 100, p)
    local deckelMax = Q.deckelMax(a.umsatz, a.q or p.kostenQuote / 100, p)
    local grenze = p.auslastung[stufe + 1] / 100
    local zuschlag = 0
    if stufe >= 1 then zuschlag = (a.z1 or 0) * (p.kulanzBasis + p.kulanzMax * Q.vertrauen(a.n)) / 100 end
    local lzMax = Q.laufzeitMax(stufe, a.gebraucht, p)
    local anzMin = p.anzMin[stufe + 1]
    -- DARLEHEN 1.2.0. deckelStufe: dauerndes Minus oder zu hohe Kosten zaehlen hier wie eine Stufe tiefer
    local ds = a.deckelStufe or stufe
    local platz = a.schulden ~= nil and Q.schuldenPlatz(a.umsatz, ds, a.schulden, p, nil, a.R) or nil
    if platz ~= nil and a.maschSchulden ~= nil then
        platz = math.min(platz, math.max(0, Q.maschinenDeckel(a.umsatz, ds, p, ds == stufe and a.n or nil) - a.maschSchulden + (a.R or 0)))
    end

    local function vertrag(pct, monate)
        local anzahlung = round(a.preis * pct / 100)
        local betrag = a.preis - anzahlung
        local s = Q.sicherheit(a.wertNeu, p)
        local zins = Q.zins(a.basisZins, stufe, betrag > 0 and s / betrag or 1, a.gebraucht, monate, p)
        local rate = Q.rate(betrag, zins, monate)
        local uNeu = math.max(0, betrag - s)
        local A = Q.auslastung({ H = a.H, F = fBest + rate, U = uBest + uNeu, R = a.R, ue = ue, dispo = a.dispo }, p)
        -- solange die Einnahmen den Sockel nicht tragen, stuetzt er nur wenig Kredit
        local deckel = deckelMax ~= nil and (restBest + betrag - (a.R or 0)) > deckelMax
        return { pct = pct, monate = monate, anzahlung = anzahlung, betrag = betrag, zins = zins, rate = rate,
            gebuehr = Q.gebuehr(betrag, p), A = A, grenze = grenze, uNeu = uNeu, deckel = deckel,
            schulden = platz ~= nil and betrag > platz }
    end

    local v = vertrag(a.pct, a.monate)
    local function antwort(art, w, extra)
        local r = { art = art, pct = w.pct, monate = w.monate, anzahlung = w.anzahlung, betrag = w.betrag, zins = w.zins,
            rate = w.rate, gebuehr = w.gebuehr, A = v.A, grenze = grenze, gruende = {}, ausweg = false, kulanz = false,
            knapp = false, stumm = false,
            -- die gewaehlte Kombination, auch wenn die Antwort ein Gegenangebot ist (fuer die Anzeige im Kauffenster)
            wahl = { pct = v.pct, monate = v.monate, anzahlung = v.anzahlung, betrag = v.betrag, zins = v.zins, rate = v.rate, gebuehr = v.gebuehr } }
        for k, x in pairs(extra or {}) do r[k] = x end
        return r
    end

    if a.sperre then return antwort("nein", v, { gruende = { "sperre" } }) end
    if (a.zweckfremd or 0) > 0 then return antwort("nein", v, { gruende = { "zweckfremd" }, zweckfremd = a.zweckfremd }) end
    if v.betrag < p.fzMin then return antwort("nein", v, { gruende = { "min" } }) end
    if v.betrag > p.fzMax then return antwort("nein", v, { gruende = { "max" } }) end
    -- Fruehphase: solange die Einnahmen den Deckel nicht aufheben, laeuft nur EINE Maschine zur Zeit (auch beim
    -- kleinen Geschaeft)
    local nurKlein = false
    if stufe >= 1 and deckelMax ~= nil and (a.maschinen or 0) >= 1 and not p.mehrereMaschinen then
        if not (a.zweites and a.maschinen == 1) then return antwort("nein", v, { gruende = { "eins" } }) end
        nurKlein = true     -- nur als kleines Geschaeft, mit dessen Regeln und Deckeln
    end

    -- normale Pruefung
    if not nurKlein and stufe >= 1 and a.pct >= anzMin and a.monate <= lzMax and not v.deckel and not v.schulden then
        if v.A <= grenze then return antwort("zusage", v) end
        if v.A <= grenze + zuschlag then return antwort("zusage", v, { kulanz = true }) end
    end

    -- passt die Wahl selbst als kleines Geschaeft, wird sie zugesagt - vor jedem Gegenangebot (Durchsicht M5: sonst
    -- bekam der staerkere Hof seine kurze Laufzeit nicht, die der schwaechere bekam)
    -- das Geraet muss als Sicherheit etwas taugen: ein Kredit fuer etwas fast Wertloses ist kein kleines Geschaeft
    local function wertReicht(w)
        return a.wertNeu == nil or a.wertNeu >= w.betrag * p.auswegWertAnteil / 100
    end
    local function alsAusweg(w)
        return w.pct >= p.auswegAnzahlung and w.betrag >= p.fzMin and w.betrag <= p.auswegKreditMax and (a.mahnStufe or 0) <= 1
            and w.monate <= lzMax and wertReicht(w)
    end
    -- nurKlein gibt es nur mit der Halbzeit-Belohnung: ihr Brief verspricht das zweite Geraet, deshalb gilt dafuer die
    -- Zahl der kleinen Geschaefte im Jahr nicht
    local auswegFrei = nurKlein or (a.auswegZahl or 0) < p.auswegJahr
    if alsAusweg(v) and auswegFrei then return antwort("zusage", v, { ausweg = true, zweites = nurKlein }) end

    -- Gegenangebot suchen: erst mehr Anzahlung bei der gewaehlten Laufzeit, dann die laengste erlaubte Laufzeit
    local treffer = nil
    if stufe >= 1 and not nurKlein then
        local function suche(monate, abPct)
            for _, pct in ipairs(a.anzahlungen or {}) do
                if treffer == nil and pct >= abPct and not (pct == a.pct and monate == a.monate) then
                    local w = vertrag(pct, monate)
                    if w.betrag >= p.fzMin and not w.deckel and not w.schulden and w.A <= grenze + zuschlag then treffer = w end
                end
            end
        end
        local lzWahl = nil      -- die gewaehlte Laufzeit, hoechstens die erlaubte (auf einen waehlbaren Wert)
        local lzLang = nil
        for _, m in ipairs(a.laufzeiten or {}) do
            if m <= lzMax then
                lzLang = m
                if m <= a.monate then lzWahl = m end
            end
        end
        if lzWahl ~= nil then suche(lzWahl, math.max(a.pct, anzMin)) end
        if treffer == nil and lzLang ~= nil and lzLang ~= lzWahl then suche(lzLang, anzMin) end
    end
    local stumm = false
    if treffer ~= nil then
        local pGegen = (p.gegenBasis + (100 - p.gegenBasis) * Q.vertrauen(a.n)) / 100
        -- verstoesst die Wahl nur gegen die Form (Anzahlung zu klein, Laufzeit zu lang), nennt die Bank das Angebot immer
        -- (Durchsicht M6: sonst kam ein falscher Grund ohne Abhilfe)
        local form = stufe >= 1 and (a.pct < anzMin or a.monate > lzMax)
        if form or (a.z2 or 0) < pGegen then return antwort("gegen", treffer, { kulanz = treffer.A > grenze }) end
        stumm = true
    end

    -- Ausweg-Geschaeft: klein, hoch angezahlt, unabhaengig von Auslastung und Note
    local auswegVerbraucht, auswegGross, auswegWert = false, false, false
    do
        local monate = nil
        for _, m in ipairs(a.laufzeiten or {}) do
            if m <= lzMax and m <= a.monate then monate = m end
        end
        if monate == nil then monate = (a.laufzeiten or {})[1] end
        local basis = math.max(a.pct, p.auswegAnzahlung)
        local w = monate ~= nil and basis <= 100 and vertrag(basis, monate) or nil
        if w ~= nil and w.betrag >= p.fzMin and (a.mahnStufe or 0) <= 1 then
            local frei = auswegFrei
            if w.betrag <= p.auswegKreditMax and not wertReicht(w) then
                -- zu wenig Verkaufswert: zuerst mit mehr Anzahlung versuchen, sonst deutlich ablehnen
                local mehr = nil
                for _, pct in ipairs(a.anzahlungen or {}) do
                    if mehr == nil and pct > basis then
                        local x = vertrag(pct, monate)
                        if x.betrag >= p.fzMin and wertReicht(x) then mehr = x end
                    end
                end
                if mehr == nil then auswegWert = true end
                w = mehr
            end
            if w ~= nil and w.betrag <= p.auswegKreditMax then
                if frei then
                    if w.pct == a.pct and w.monate == a.monate then return antwort("zusage", w, { ausweg = true, zweites = nurKlein }) end
                    return antwort("gegen", w, { ausweg = true })
                end
                auswegVerbraucht = true
            elseif w ~= nil and frei then
                auswegGross = true      -- das kleine Geschaeft gaebe es, aber das Geraet ist dafuer zu teuer
            end
        end
    end

    if nurKlein then
        return antwort("nein", v, { gruende = { auswegVerbraucht and "ausweg" or "eins" } })
    end

    -- Ablehnung mit hoechstens zwei Gruenden
    local gruende = {}
    if stufe == 0 then
        gruende[1] = "kritisch"
        if auswegVerbraucht then gruende[2] = "ausweg" end
    else
        if auswegVerbraucht then gruende[#gruende + 1] = "ausweg" end
        local posten = {
            { "hof", a.H or 0 },
            { "raten", fBest + math.max(0, uBest - (a.R or 0)) / p.horizont },
            { "gross", v.rate + v.uNeu / p.horizont },
        }
        table.sort(posten, function(x, y) return x[2] > y[2] end)
        local nurDeckel = v.deckel and v.A <= grenze + zuschlag
        if v.schulden and not v.deckel then
            -- Gesamtschulden-Deckel: ein klarer Grund; die Rate nur, wenn auch sie nicht passt
            gruende[#gruende + 1] = "schulden"
            if v.A > grenze + zuschlag and #gruende < 2 then gruende[#gruende + 1] = posten[1][1] end
            nurDeckel = true        -- kein weiterer Grund darunter
        elseif nurDeckel then
            -- der Hof zeigt noch zu wenig Einnahmen: der Sockel traegt nur wenig Kredit. Kein zweiter Grund -
            -- "das Geraet ist zu gross" waere hier falsch, die Rate passte.
            gruende[#gruende + 1] = "einnahmen"
        else
            gruende[#gruende + 1] = posten[1][1]
        end
        if not nurDeckel and #gruende < 2 then
            if sockelModus then
                gruende[#gruende + 1] = "einnahmen"
            elseif posten[2][2] >= posten[1][2] / 3 then
                gruende[#gruende + 1] = posten[2][1]
            end
        end
    end
    -- Hof ohne ausreichende Einnahmen und das Geraet ist fuer das kleine Geschaeft zu teuer (oder zu wenig wert):
    -- genau das sagen (steht statt "zu wenig Einnahmen"; der Text nennt beides)
    local hinweis = (auswegWert and "wert") or (auswegGross and "ausweg_gross") or nil
    if hinweis ~= nil and stufe >= 1 then
        local ersetzt = false
        for i, g in ipairs(gruende) do
            if g == "einnahmen" then gruende[i] = hinweis; ersetzt = true end
        end
        if not ersetzt and #gruende < 2 then gruende[#gruende + 1] = hinweis end
    end
    -- "schulden": so viel passt noch unter die Deckel (in der Fruehphase auch unter den Sockel-Deckel)
    local frei = platz
    if frei ~= nil and deckelMax ~= nil then frei = math.min(frei, deckelMax - restBest + (a.R or 0)) end
    return antwort("nein", v, { gruende = gruende, knapp = stufe >= 1 and not v.deckel and not v.schulden and v.A <= grenze + p.knapp / 100,
        stumm = stumm, frei = frei ~= nil and tausender(frei) or nil })
end

-- ------------------------------------------------------------------ Hofkredit direkt bei unserer Bank

-- Annuitaet ungerundet (BankCredit bucht auf den Cent; angezeigt wird die gerundete Rate)
function Q.annuitaet(betrag, zins, monate)
    if betrag <= 0 or monate <= 0 then return 0 end
    local i = zins / 100 / 12
    if i <= 0 then return betrag / monate end
    return betrag * i / (1 - (1 + i) ^ (-monate))
end

-- Zins eines Hofkredits in Prozent: Basiszins + Note + Sicherheiten + Zweck + lange Laufzeit.
-- deckung = gedeckter Anteil des Betrags (0..1)
function Q.hkZins(basis, stufe, deckung, zweck, monate, p)
    local z = (basis or 0) + p.hkAufschlag[(stufe or 1) + 1]
    z = z + p.hkDeckungMax * clamp((1 - (deckung or 0)) / p.zinsDeckungSpanne, 0, 1)
    z = z + (p.hkZweckZins[zweck or 1] or 0)
    if (monate or 0) > p.hkLangAb then z = z + p.hkLangAufschlag end
    return math.floor(math.max(p.hkZinsMin, z) * 100 + 0.5) / 100
end

-- hoechste Laufzeit (Monate) fuer Note und Zweck
function Q.hkLaufzeitMax(stufe, zweck, p)
    return math.min(p.hkLaufzeit[(stufe or 1) + 1] or 0, p.hkZweckLaufzeit[zweck or 1] or 0)
end

function Q.hkGebuehr(betrag, p)
    if betrag <= 0 then return 0 end
    return math.max(p.hkGebuehrMin, round(betrag * p.hkGebuehr / 100))
end

-- Textschluessel eines Ablehnungsgrundes von Q.pruefeHof
Q.HK_GRUND = { sperre = "hw_bank_bon_g_sperre", min = "hw_bank_bon_g_hk_min", max = "hw_bank_bon_g_hk_max",
    viele = "hw_bankv_hk_g_viele", kritisch = "hw_bank_bon_g_hk_kritisch", hof = "hw_bank_bon_g_hof",
    raten = "hw_bank_bon_g_hk_raten", gross = "hw_bank_bon_g_hk_gross", sicherheit = "hw_bank_bon_g_sicherheit",
    einnahmen = "hw_bank_bon_g_einnahmen", umsatz = "hw_bankv_hk_g_umsatz",
    frueh = "hw_bankv_hk_g_frueh", aufstocken = "hw_bankv_hk_g_aufstocken", schulden = "hw_bankv_hk_g_schulden",
    vorsichtig = "hw_bankv_hk_g_vorsichtig", betrieb = "hw_bankv_hk_g_betrieb", eigenanteil = "hw_bankv_hk_g_eigenanteil",
    zweckfremd = "hw_bankv_hk_g_zweckfremd" }

-- a = {
--   zweck (1..3), betrag, monate
--   stufe, n, sperre, mahnStufe, basisZins
--   anzahl           laufende Hofkredite (auch alte von BankCredit)
--   stock            nil oder { rest, monate }: das EINE laufende Darlehen, das ein neues abloesen kann
--                    (rest = Restschuld, monate = seit der Auszahlung). betrag ist dann die neue Gesamtsumme.
--   schulden         alle Schulden des Hofs heute (nil = Gesamtschulden-Deckel nicht pruefen)
--   eigen            Konto plus Festgeld (nil = Eigenanteil nicht pruefen)
--   H                Norm-Raten aller bisherigen Hofkredite (BankAkte.lage)
--   vertraege, R, dispo, umsatz, q    wie bei Q.pruefe
--   sicherFrei       freie Sicherheiten (Land, Gebaeude, Maschinen; Wert nach Abschlag)
--   z1, z2           feste Zufallszahlen: Kulanz / Gegenangebot
--   betraege, jahre  waehlbare Betraege und Laufzeiten in Jahren (aufsteigend)
--   boden            Gruenderjahr: so viel geht auch ohne Einnahmen (nil = keiner)
--   zweckfremd       nicht verbautes Bau-Darlehen nach Ablauf der Frist (Euro): solange nichts Neues, kein Aufstocken
-- }
-- Liefert r = { art = "zusage" | "gegen" | "nein", zweck, betrag, monate, zins, rate, gebuehr, gedeckt, uNeu,
--               neu (Auszahlung), alt (abgeloeste Restschuld), eigen (noetiger Eigenanteil),
--               A, grenze, kulanz, stumm, knapp, gruende, wahl = { die gewaehlte Kombination } }
--   gruende: "sperre" | "min" | "max" | "viele" | "frueh" | "aufstocken" | "kritisch" | "hof" | "raten" | "gross" |
--            "sicherheit" | "einnahmen" | "umsatz" | "schulden" | "vorsichtig" | "betrieb" | "eigenanteil" | "zweckfremd"
--            (Text: Q.HK_GRUND)
function Q.pruefeHof(a, p)
    local stufe = a.stufe or 1
    local zweck = a.zweck or 1
    local betrag, monate = a.betrag or 0, a.monate or 0
    local stock = a.stock
    local alt = stock ~= nil and math.max(0, stock.rest or 0) or 0
    -- beim Aufstocken faellt das alte Darlehen weg: seine Rate und sein ungedeckter Teil zaehlen nicht doppelt
    local H, vertraege = a.H or 0, a.vertraege
    if stock ~= nil then
        H, vertraege = 0, {}
        for _, v in ipairs(a.vertraege or {}) do
            if not v.hk then vertraege[#vertraege + 1] = v end
        end
    end
    local uBest, fBest, restBest = Q.bestand(vertraege, p)
    local q = a.q or p.kostenQuote / 100
    local ue, sockelModus = Q.ueberschuss(a.umsatz, q, p)
    local deckelMax = Q.deckelMax(a.umsatz, q, p)
    local grenze = p.auslastung[stufe + 1] / 100
    local zuschlag = 0
    if stufe >= 1 then zuschlag = (a.z1 or 0) * (p.kulanzBasis + p.kulanzMax * Q.vertrauen(a.n)) / 100 end
    local lzMax = Q.hkLaufzeitMax(stufe, zweck, p)
    local frei = math.max(0, a.sicherFrei or 0)
    local boden = a.boden or 0
    if deckelMax ~= nil then deckelMax = math.max(deckelMax, boden) end
    local platz = a.schulden ~= nil and Q.schuldenPlatz(a.umsatz, a.deckelStufe or stufe, math.max(0, a.schulden - alt), p, a.boden, a.R) or nil

    local function vertrag(b, m)
        local gedeckt = math.min(b, frei)
        -- Bauen und Land mit Eigenanteil: das Gebaute traegt selbst (verliert nicht wie Maschinen an Wert, und die
        -- Zweckbindung sorgt dafuer, dass es entsteht). Der Zins richtet sich weiter nach den vorhandenen Sicherheiten.
        local bau = (zweck == 1 and a.eigen ~= nil) and math.max(0, b - alt) * p.hkBauDeckung / 100 or 0
        local uNeu = math.max(0, b - gedeckt - bau)
        local zins = Q.hkZins(a.basisZins, stufe, b > 0 and gedeckt / b or 1, zweck, m, p)
        local echt = Q.annuitaet(b, zins, m)
        -- kurze Laufzeit zaehlt mit der echten Rate, lange mit der Norm-Rate: niemand rechnet sich "klein"
        local hRate = math.max(echt, Q.annuitaet(b, zins, p.hkNorm))
        local A = Q.auslastung({ H = H + hRate, F = fBest, U = uBest + uNeu, R = a.R, ue = ue, dispo = a.dispo }, p)
        local neu = b - alt
        local eigen = zweck == 1 and round(math.max(0, neu) * p.hkEigen[stufe + 1] / 100) or 0
        return { zweck = zweck, betrag = b, monate = m, zins = zins, rate = round(echt), gebuehr = Q.hkGebuehr(b, p),
            gedeckt = gedeckt, uNeu = uNeu, A = A, hRate = hRate, neu = neu, alt = alt, eigen = eigen,
            deckel = deckelMax ~= nil and uNeu > 0 and (restBest + uNeu - (a.R or 0)) > deckelMax,
            -- Gesamtschulden-Deckel; kleine Hoefe bekommen hoechstens so viel wie das Gruenderdarlehen
            schulden = platz ~= nil and b > platz,
            klein = (a.umsatz or 0) < p.umsatzMin and b > p.grHofBoden,
            vorsicht = stufe == 1 and b >= p.hkVorsichtigAb and b > boden,
            betrieb = zweck == 3 and b > math.max((a.umsatz or 0) * p.hkBetriebTeil / 100, boden),
            fehlt = a.eigen ~= nil and a.eigen + 0.5 < eigen }
    end

    -- Gruenderjahr: bis zum Boden gilt die hoehere Grenze
    if a.boden ~= nil and betrag <= a.boden then grenze = math.max(grenze, p.grHofGrenze / 100) end

    local v = vertrag(betrag, monate)
    local function antwort(art, w, extra)
        local r = { art = art, zweck = zweck, betrag = w.betrag, monate = w.monate, zins = w.zins, rate = w.rate,
            gebuehr = w.gebuehr, gedeckt = w.gedeckt, uNeu = w.uNeu, neu = w.neu, alt = w.alt, eigen = w.eigen,
            A = v.A, grenze = grenze, gruende = {}, kulanz = false, stumm = false, knapp = false,
            wahl = { betrag = v.betrag, monate = v.monate, zins = v.zins, rate = v.rate, gebuehr = v.gebuehr,
                neu = v.neu, alt = v.alt, eigen = v.eigen } }
        for k, x in pairs(extra or {}) do r[k] = x end
        return r
    end
    local function nein(grund) return antwort("nein", v, { gruende = { grund } }) end

    if a.sperre then return nein("sperre") end
    if (a.zweckfremd or 0) > 0 then return antwort("nein", v, { gruende = { "zweckfremd" }, zweckfremd = a.zweckfremd }) end
    if betrag < p.hkMin then return nein("min") end
    if betrag > p.hkMax then return nein("max") end
    if (a.anzahl or 0) >= p.hkAnzahlMax then
        -- nur ein Darlehen zur Zeit: ein neues geht hoechstens als Aufstockung des einen laufenden
        if stock == nil then return nein("viele") end
        if (stock.monate or 0) < p.hkStockNach then return nein("frueh") end
        if betrag - alt < p.hkMin then return nein("aufstocken") end
    end
    if stufe <= 0 then return nein("kritisch") end

    local function passt(w, extra)
        return w.betrag >= p.hkMin and w.neu >= p.hkMin and not w.deckel and not w.schulden and not w.klein
            and not w.vorsicht and not w.betrieb and not w.fehlt and w.A <= grenze + extra
    end
    if monate <= lzMax then
        if passt(v, 0) then return antwort("zusage", v) end
        if passt(v, zuschlag) then return antwort("zusage", v, { kulanz = true }) end
    end

    -- Gegenangebot: gleiche Summe ueber die laengste erlaubte Laufzeit, sonst weniger Geld ueber diese Laufzeit
    local lang = nil
    for _, j in ipairs(a.jahre or {}) do
        if j * 12 <= lzMax then lang = j * 12 end
    end
    local treffer = nil
    if lang ~= nil then
        if lang ~= monate then
            local w = vertrag(betrag, lang)
            if passt(w, zuschlag) then treffer = w end
        end
        local liste = a.betraege or {}
        for i = #liste, 1, -1 do
            if treffer == nil and liste[i] < betrag then
                local w = vertrag(liste[i], lang)
                if passt(w, zuschlag) then treffer = w end
            end
        end
    end
    local stumm = false
    if treffer ~= nil then
        local pGegen = (p.gegenBasis + (100 - p.gegenBasis) * Q.vertrauen(a.n)) / 100
        -- nur die Form stimmt nicht (Laufzeit zu lang): dann nennt die Bank das Angebot immer
        if monate > lzMax or (a.z2 or 0) < pGegen then return antwort("gegen", treffer, { kulanz = treffer.A > grenze }) end
        stumm = true
    end

    -- hoechstens zwei Gruende, die wichtigsten zuerst
    local gruende = {}
    local function grund(g)
        if #gruende >= 2 then return end
        for _, x in ipairs(gruende) do
            if x == g then return end
        end
        gruende[#gruende + 1] = g
    end
    local posten = {
        { "hof", H },
        { "raten", fBest + math.max(0, uBest - (a.R or 0)) / p.horizont },
        { v.uNeu / p.horizont >= v.hRate and "sicherheit" or "gross", v.hRate + v.uNeu / p.horizont },
    }
    table.sort(posten, function(x, y) return x[2] > y[2] end)
    local tragbar = v.A <= grenze + zuschlag
    if v.vorsicht then grund("vorsichtig") end
    if v.betrieb then grund("betrieb") end
    if v.klein then grund("umsatz") elseif v.schulden then grund("schulden") end
    if not tragbar then
        grund(posten[1][1])
        if sockelModus then
            grund("einnahmen")
        elseif posten[2][2] >= posten[1][2] / 3 then
            grund(posten[2][1])
        end
    elseif v.deckel then
        grund("einnahmen")
    end
    if v.fehlt then grund("eigenanteil") end
    if #gruende == 0 then grund(posten[1][1]) end
    local knapp = not v.deckel and not v.schulden and not v.klein and not v.vorsicht and not v.betrieb and v.A <= grenze + p.knapp / 100
    return antwort("nein", v, { gruende = gruende, knapp = knapp, stumm = stumm,
        frei = platz ~= nil and tausender(platz - alt) or nil })
end

-- ------------------------------------------------------------------ Hofkredit: Spielraum fuer die Anzeige

-- So viel zusaetzliche Monatsrate eines Hofkredits traegt der Hof noch. l wie bei Q.auslastung, dazu stufe.
function Q.hofkreditLuft(l, stufe, p)
    if (stufe or 0) <= 0 then return 0 end
    local u = (l.U or 0) + (l.dispo or 0) * p.dispoBlanko / 100
    local r = l.R or 0
    local un, rf = math.max(0, u - r), math.max(0, r - u)
    local luft = p.auslastung[stufe + 1] / 100 * ((l.ue or 0) + rf / p.horizont) - ((l.H or 0) + (l.F or 0) + un / p.horizont)
    return math.max(0, math.floor(luft))
end

-- "frei" | "eng" | "zu" fuer die Anzeige (ohne Zahl)
function Q.hofkreditStatus(luft, ue)
    if luft <= 0 then return "zu" end
    if luft < (ue or 0) * 0.1 then return "eng" end
    return "frei"
end
