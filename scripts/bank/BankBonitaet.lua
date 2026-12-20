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
    schwellen = { 0, 25, 45, 65, 82 },      -- ab so vielen Punkten
    alter = { 0, 0, 6, 12, 24 },            -- fruehestens ab so vielen aktiven Monaten
    topBraucht = 1,                         -- "ausgezeichnet" braucht so viele sauber beendete Finanzierungen
    seriePlus = 0.5, serieMax = 10,
    tilgMinRaten = 12, tilgJe = 8000, tilgVoll = 24, tilgMax = 8, tilgSummeMax = 16,
    gefangenPlus = 6,
    alterPlus = 0.25, alterMax = 6,
    umsatzBasis = 60000, umsatzMin = 72000, umsatzHub = 20, umsatzPlus = 6, umsatzMinus = 6,
    kontoMinus = 0.5, kontoUeber = 1, kontoDispoVoll = 2, kontoMax = 8,
    vertragMinus = 2, vertragMax = 8,
    ruecklageTeiler = 3, ruecklageBasis = 2000, ruecklageMax = 5,
    hkSchritt = 5, hkMax = 5,
    abschlussAmt = 2, abschlussKanzlei = 3, gewinnPlus = 3, gewinnMinus = 3, steuerOffen = 2,
    stetig9 = 2, stetig6 = 1,
    gespraech = 2, gespraechFrist = 12,
    abzug = 4, abzugFrist = 12,
    gewichtKuendigung = 45, fristKuendigung = 36,
    gewichtRueckgabe = 10, fristRueckgabe = 12,
    -- Ueberschuss und Auslastung
    kostenQuote = 50, quoteMin = 45, quoteMax = 70,
    sockel = 4000, sockelKreditMax = 30000,
    horizont = 24, sicherheitAnteil = 47, dispoBlanko = 50, festgeldBeleihung = 80,
    auslastung = { 0, 50, 60, 65, 70 },
    -- Hausbank
    kulanzBasis = 0, kulanzMax = 8, gegenBasis = 50,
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
    knapp = 10,
    -- Hofkredit (Huelle um BankCredit)
    hkZins = { 1.0, 0.5, 0, -0.5, -1.0 },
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

-- Gewinnquote: ohne Abschluss die feste Kostenquote, mit Abschluss die echte, begrenzt
function Q.gewinnquote(gewinn, umsatzAbschluss, p)
    if type(gewinn) ~= "number" or type(umsatzAbschluss) ~= "number" or umsatzAbschluss <= 0 then return p.kostenQuote / 100 end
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
        rest = rest + (v.rest or 0)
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

-- ------------------------------------------------------------------ Punkte und Note

-- akte = {
--   alter            aktive Monate als Kunde
--   serie            aktive Monate in Folge, in denen alle Raten liefen
--   beendet          Liste { betrag, raten } sauber beendeter eigener Finanzierungen
--   gutschrift       Punkte aus der Uebernahme eines alten Stands (zaehlen in den Deckel der beendeten Vertraege)
--   eintraege        Liste { gewicht, frist, t (aktive Monate seit erledigt, nil = offen), gefangen (bool) }
--   umsatz, umsatzAlt   letzte 12 Monate / die 12 davor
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
        if (b.raten or 0) >= p.tilgMinRaten then
            t = t + clamp((b.betrag or 0) / p.tilgJe * math.min(1, b.raten / p.tilgVoll), 0, p.tilgMax)      -- keine Untergrenze (Durchsicht M8)
        end
    end
    f.beendet = math.min(p.tilgSummeMax, t)
    -- 5 Kundenalter
    f.alter = math.min(p.alterMax, (akte.alter or 0) * p.alterPlus)
    -- 6 Entwicklung des Umsatzes: Verhaeltnis zum Vorjahr; ohne Vorjahr gilt eine feste Basis
    local umsatz = akte.umsatz or 0
    local rel = umsatz / math.max(akte.umsatzAlt or 0, p.umsatzBasis)
    local e = clamp((rel - 0.9) * p.umsatzHub, -p.umsatzMinus, p.umsatzPlus)
    if umsatz < p.umsatzMin and e > 0 then e = 0 end
    if (akte.alter or 0) < 6 and e < 0 then e = 0 end       -- das erste halbe Jahr: noch kein Urteil (erste Ernte)
    f.umsatz = e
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
        f.hofkredit = -p.hkMax      -- vor einem Jahr schuldenfrei, heute Hofkredit: voller Abzug (Durchsicht K4)
    elseif type(akte.hkRestAlt) == "number" and akte.hkRestAlt > 0 then
        local prozent = ((akte.hkRest or 0) - akte.hkRestAlt) / akte.hkRestAlt * 100
        f.hofkredit = clamp(-prozent / p.hkSchritt, -p.hkMax, p.hkMax)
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
        g = g + p.gespraech * math.max(0, 1 - (x.t or 0) / p.gespraechFrist)
    end
    f.gespraech = -g
    f.abzug = akte.abzug ~= nil and -p.abzug * math.max(0, 1 - akte.abzug / p.abzugFrist) or 0

    local n = 50
    for _, wert in pairs(f) do n = n + wert end
    return clamp(n, 0, 100), f
end

-- Stufe 0..4 aus Punkten, Kundenalter und beendeten Finanzierungen (ohne Traegheit)
function Q.noteRoh(n, alter, beendetZahl, p)
    local stufe = 0
    for s = 1, 4 do
        if n >= p.schwellen[s + 1] and (alter or 0) >= p.alter[s + 1] then stufe = s else break end
    end
    if stufe == 4 and (beendetZahl or 0) < p.topBraucht then stufe = 3 end
    return stufe
end

-- Traegheit: abwaerts sofort, aufwaerts erst, wenn die bessere Note an zwei Monatswechseln in Folge erreicht ist.
-- zaehler = Monatswechsel in Folge mit roh > alt. Liefert stufe, zaehler.
function Q.noteSchritt(alt, roh, zaehler)
    if alt == nil then return roh, 0 end
    if roh < alt then return roh, 0 end
    if roh == alt then return alt, 0 end
    zaehler = (zaehler or 0) + 1
    if zaehler >= 2 then return alt + 1, 0 end
    return alt, zaehler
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
--   z1, z2           feste Zufallszahlen [0, 1): Kulanz / Gegenangebot
--   anzahlungen, laufzeiten   waehlbare Werte im Kauffenster (aufsteigend)
-- }
-- Liefert r = { art = "zusage" | "gegen" | "nein", pct, monate, anzahlung, betrag, zins, rate, gebuehr,
--               ausweg (bool), kulanz (bool), gruende = { ... }, knapp (bool), A, grenze, stumm (bool) }
--   gruende: "sperre" | "min" | "max" | "kritisch" | "ausweg" | "hof" | "raten" | "gross" | "einnahmen"
--   stumm = es gaebe ein Gegenangebot, die Bank nennt es aber nicht
function Q.pruefe(a, p)
    local stufe = a.stufe or 1
    local uBest, fBest, restBest = Q.bestand(a.vertraege, p)
    local ue, sockelModus = Q.ueberschuss(a.umsatz, a.q or p.kostenQuote / 100, p)
    -- Kredit-Deckel fuer Hoefe mit wenig nachgewiesenen Einnahmen: am Sockel gilt sockelKreditMax, darueber waechst er
    -- gleichmaessig und entfaellt beim doppelten Sockel (Durchsicht M1: sonst verdreifachte ein Euro Umsatz den Kredit)
    local echt = (a.umsatz or 0) / 12 * (a.q or p.kostenQuote / 100)
    local deckelMax = nil
    if echt < 2 * p.sockel then deckelMax = p.sockelKreditMax * (1 + 4 * math.max(0, echt / p.sockel - 1)) end
    local grenze = p.auslastung[stufe + 1] / 100
    local zuschlag = 0
    if stufe >= 1 then zuschlag = (a.z1 or 0) * (p.kulanzBasis + p.kulanzMax * Q.vertrauen(a.n)) / 100 end
    local lzMax = Q.laufzeitMax(stufe, a.gebraucht, p)
    local anzMin = p.anzMin[stufe + 1]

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
            gebuehr = Q.gebuehr(betrag, p), A = A, grenze = grenze, uNeu = uNeu, deckel = deckel }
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
    if v.betrag < p.fzMin then return antwort("nein", v, { gruende = { "min" } }) end
    if v.betrag > p.fzMax then return antwort("nein", v, { gruende = { "max" } }) end

    -- normale Pruefung
    if stufe >= 1 and a.pct >= anzMin and a.monate <= lzMax and not v.deckel then
        if v.A <= grenze then return antwort("zusage", v) end
        if v.A <= grenze + zuschlag then return antwort("zusage", v, { kulanz = true }) end
    end

    -- passt die Wahl selbst als kleines Geschaeft, wird sie zugesagt - vor jedem Gegenangebot (Durchsicht M5: sonst
    -- bekam der staerkere Hof seine kurze Laufzeit nicht, die der schwaechere bekam)
    local function alsAusweg(w)
        return w.pct >= p.auswegAnzahlung and w.betrag >= p.fzMin and w.betrag <= p.auswegKreditMax and (a.mahnStufe or 0) <= 1
            and w.monate <= lzMax
    end
    if alsAusweg(v) and (a.auswegZahl or 0) < p.auswegJahr then return antwort("zusage", v, { ausweg = true }) end

    -- Gegenangebot suchen: erst mehr Anzahlung bei der gewaehlten Laufzeit, dann die laengste erlaubte Laufzeit
    local treffer = nil
    if stufe >= 1 then
        local function suche(monate, abPct)
            for _, pct in ipairs(a.anzahlungen or {}) do
                if treffer == nil and pct >= abPct and not (pct == a.pct and monate == a.monate) then
                    local w = vertrag(pct, monate)
                    if w.betrag >= p.fzMin and not w.deckel and w.A <= grenze + zuschlag then treffer = w end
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
    local auswegVerbraucht, auswegGross = false, false
    do
        local monate = nil
        for _, m in ipairs(a.laufzeiten or {}) do
            if m <= lzMax and m <= a.monate then monate = m end
        end
        if monate == nil then monate = (a.laufzeiten or {})[1] end
        local w = monate ~= nil and vertrag(math.max(a.pct, p.auswegAnzahlung), monate) or nil
        if w ~= nil and w.pct <= 100 and w.betrag >= p.fzMin and w.betrag <= p.auswegKreditMax and (a.mahnStufe or 0) <= 1 then
            if (a.auswegZahl or 0) < p.auswegJahr then
                if w.pct == a.pct and w.monate == a.monate then return antwort("zusage", w, { ausweg = true }) end
                return antwort("gegen", w, { ausweg = true })
            end
            auswegVerbraucht = true
        elseif w ~= nil and w.betrag > p.auswegKreditMax and (a.mahnStufe or 0) <= 1 and (a.auswegZahl or 0) < p.auswegJahr then
            auswegGross = true      -- das kleine Geschaeft gaebe es, aber das Geraet ist dafuer zu teuer
        end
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
        if v.deckel and v.A <= grenze + zuschlag then
            -- der Hof zeigt noch zu wenig Einnahmen: der Sockel traegt nur wenig Kredit
            gruende[#gruende + 1] = "einnahmen"
            if #gruende < 2 then gruende[#gruende + 1] = "gross" end
        else
            gruende[#gruende + 1] = posten[1][1]
        end
        if #gruende < 2 then
            if sockelModus then
                gruende[#gruende + 1] = "einnahmen"
            elseif posten[2][2] >= posten[1][2] / 3 then
                gruende[#gruende + 1] = posten[2][1]
            end
        end
    end
    -- Hof ohne ausreichende Einnahmen und das Geraet ist fuer das kleine Geschaeft zu teuer: genau das sagen
    -- (steht statt "zu wenig Einnahmen"; der Text nennt beides)
    if auswegGross and stufe >= 1 then
        local ersetzt = false
        for i, g in ipairs(gruende) do
            if g == "einnahmen" then gruende[i] = "ausweg_gross"; ersetzt = true end
        end
        if not ersetzt and #gruende < 2 then gruende[#gruende + 1] = "ausweg_gross" end
    end
    return antwort("nein", v, { gruende = gruende, knapp = stufe >= 1 and not v.deckel and v.A <= grenze + p.knapp / 100, stumm = stumm })
end

-- ------------------------------------------------------------------ Hofkredit (Huelle um BankCredit)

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
