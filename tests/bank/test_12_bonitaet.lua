-- Bank: neue Bonitaet (BankBonitaet.lua) - reine Rechenlogik: Zufall, Umsatz, Punkte, Note, Zins
reloadMod{}
local Q = HWBankBonitaet
local p = Q.P
T.ok(type(Q) == "table" and type(p) == "table", "HWBankBonitaet geladen")

local function nah(a, b, tol, text) T.ok(math.abs(a - b) <= (tol or 0.01), text .. " (ist " .. tostring(a) .. ", soll " .. tostring(b) .. ")") end

-- ------------------------------------------------------------------ fester Zufall
local z = Q.zufall(123, 1, "a.xml", 30, "k")
T.ok(z >= 0 and z < 1, "Zufall liegt in [0, 1)")
T.eq(Q.zufall(123, 1, "a.xml", 30, "k"), z, "gleiche Eingabe, gleiche Zahl (kein Neuwuerfeln)")
T.ok(Q.zufall(123, 1, "a.xml", 31, "k") ~= z, "anderer Monat, andere Zahl")
T.ok(Q.zufall(123, 2, "a.xml", 30, "k") ~= z, "anderer Hof, andere Zahl")
T.ok(Q.zufall(123, 1, "b.xml", 30, "k") ~= z, "anderes Fahrzeug, andere Zahl")
T.ok(Q.zufall(124, 1, "a.xml", 30, "k") ~= z, "anderer Spielstand, andere Zahl")
do
    local s, tief, hoch = 0, 0, 0
    for i = 1, 2000 do
        local x = Q.zufall(77, 1, "x" .. i .. ".xml", i % 40, "k")
        s = s + x
        if x < 0.25 then tief = tief + 1 end
        if x >= 0.75 then hoch = hoch + 1 end
    end
    T.ok(math.abs(s / 2000 - 0.5) < 0.03 and tief > 400 and tief < 600 and hoch > 400 and hoch < 600, "Zufall ist gleichmaessig verteilt")
end

-- ------------------------------------------------------------------ Umsatz und Ueberschuss
do
    local e = {}
    for m = 88, 99 do e[m] = 10000 end
    T.eq(Q.umsatz(e, 100), 120000, "Umsatz: zwoelf Monate je 10.000")
    T.eq(Q.umsatzAlt(e, 100), 0, "Vorjahr unbekannt = 0")
    T.eq(Q.einnahmeMonate(e, 100), 12, "zwoelf Monate mit Einnahmen")
    -- ein einziger grosser Ernteverkauf, der knapp aus dem Fenster gewandert ist: die Haelfte der 24 Monate zaehlt
    local ernte = { [87] = 200000 }
    T.eq(Q.umsatz(ernte, 100), 100000, "wandernder Ernteverkauf: halber Umsatz der letzten 24 Monate")
    local ue, sockel = Q.ueberschuss(120000, 0.5, p)
    T.eq(ue, 5000, "Ueberschuss = Umsatz / 12 x Quote"); T.eq(sockel, false, "Einnahmen tragen den Sockel")
    ue, sockel = Q.ueberschuss(0, 0.5, p)
    T.eq(ue, p.sockel, "ohne Einnahmen gilt der Sockel"); T.eq(sockel, true, "Sockel-Modus")
    T.eq(Q.gewinnquote(nil, nil, p), 0.5, "ohne Abschluss: feste Quote")
    T.eq(Q.gewinnquote(90000, 100000, p), 0.7, "Abschluss: Quote nach oben begrenzt")
    T.eq(Q.gewinnquote(-5000, 100000, p), 0.45, "Abschluss: Quote nach unten begrenzt")
    nah(Q.gewinnquote(60000, 100000, p), 0.6, 1e-9, "Abschluss: echte Quote")
end

-- ------------------------------------------------------------------ Auslastung
do
    T.eq(Q.sicherheit(80000, p), 37600, "Sicherheit = 47 % vom Verkaufswert (bei 85 % am Kauftag rund 40 % vom Preis)")
    local u, f, rest = Q.bestand({ { rest = 100000, wert = 120000, rate = 2000 }, { rest = 10000, wert = 0, rate = 300 } }, p)
    T.eq(u, 53600, "ungedeckt: Rest minus Sicherheit, ohne Fahrzeug voll"); T.eq(f, 2300, "Raten summiert"); T.eq(rest, 110000, "Restsumme")
    nah(Q.auslastung({ H = 5000, F = 2300, U = 48000, R = 0, ue = 20000 }, p), (5000 + 2300 + 2000) / 20000, 1e-9, "Auslastung ohne Ruecklage")
    -- Ruecklage deckt erst das Ungedeckte, der Rest staerkt den Nenner
    nah(Q.auslastung({ H = 0, F = 1000, U = 24000, R = 48000, ue = 4000 }, p), 1000 / (4000 + 1000), 1e-9, "Ruecklage deckt und staerkt")
    -- der Dispo-Rahmen zaehlt zu einem Viertel als ungedeckt (1.0: kleiner als vorher, damit der Dispo nutzbar ist)
    nah(Q.auslastung({ H = 0, F = 0, U = 0, R = 0, ue = 10000, dispo = 48000 }, p), 0.05, 1e-9, "Dispo-Rahmen zaehlt zu einem Viertel als ungedeckt")
    T.eq(Q.ruecklage(200000, 200000 / 6, p), 200000 / 6 * 0.8, "Festgeld zaehlt nur ueber die Zeit (Mittel)")
end

-- ------------------------------------------------------------------ Punkte
do
    local n, f = Q.punkte({}, p)
    T.eq(n, 50, "leere Akte: 50 Punkte")
    -- Mahnungen stehen nirgends: es gibt kein Feld dafuer. Nur Kuendigung und Rueckgabe zaehlen.
    n, f = Q.punkte({ eintraege = { { gewicht = p.gewichtKuendigung, frist = p.fristKuendigung } } }, p)
    T.eq(n, 5, "offene Kuendigung: volles Gewicht")
    n = Q.punkte({ eintraege = { { gewicht = 45, frist = 36, t = 18 } } }, p)
    nah(n, 27.5, 1e-9, "Kuendigung verblasst linear")
    n = Q.punkte({ eintraege = { { gewicht = 45, frist = 36, t = 36 } } }, p)
    T.eq(n, 50, "nach der Frist ist der Eintrag weg")
    n = Q.punkte({ eintraege = { { gewicht = 45, frist = 36 }, { gewicht = 45, frist = 36 } } }, p)
    T.eq(n, 0, "zwei Kuendigungen: Boden bei 0")
    -- "hat sich gefangen" bringt nie mehr, als der Eintrag noch kostet
    n, f = Q.punkte({ eintraege = { { gewicht = 45, frist = 36, t = 34, gefangen = true } } }, p)
    nah(f.gefangen, 2.5, 1e-9, "gefangen: hoechstens das Restgewicht"); nah(n, 50, 1e-9, "gefangen gleicht nur aus")
    -- Serie, Alter
    n, f = Q.punkte({ serie = 12, alter = 12 }, p)
    T.eq(f.serie, 6, "Serie: 0,5 je Monat"); T.eq(f.alter, 3, "Alter: 0,25 je Monat")
    n, f = Q.punkte({ serie = 99, alter = 99 }, p)
    T.eq(f.serie, p.serieMax, "Serie gedeckelt"); T.eq(f.alter, p.alterMax, "Alter gedeckelt")
    -- beendete Finanzierungen: nach Betrag und gezahlten Raten, gedeckelt
    n, f = Q.punkte({ beendet = { { betrag = 64000, raten = 24 } } }, p)
    T.eq(f.beendet, 8, "grosse Finanzierung voll: 8")
    n, f = Q.punkte({ beendet = { { betrag = 64000, raten = 12 } } }, p)
    T.eq(f.beendet, 4, "nach 12 Raten abgeloest: die Haelfte")
    n, f = Q.punkte({ beendet = { { betrag = 64000, raten = 11 } } }, p)
    T.eq(f.beendet, 0, "unter 12 Raten: nichts (finanzieren und sofort abloesen bringt nichts)")
    n, f = Q.punkte({ beendet = { { betrag = 2500, raten = 12 } } }, p)
    T.eq(f.beendet, 0.15625, "kleine Finanzierung: kleiner Anteil, keine Untergrenze (Durchsicht M8)")
    local viele = {}
    for i = 1, 10 do viele[i] = { betrag = 64000, raten = 24 } end
    n, f = Q.punkte({ beendet = viele }, p)
    T.eq(f.beendet, p.tilgSummeMax, "Summe gedeckelt")
    -- Entwicklung des Umsatzes
    n, f = Q.punkte({ alter = 12, umsatz = 300000, umsatzAlt = 300000 }, p)
    nah(f.umsatz, 2, 1e-9, "stabiler Umsatz: leicht positiv")
    n, f = Q.punkte({ alter = 12, umsatz = 360000, umsatzAlt = 300000 }, p)
    nah(f.umsatz, 6, 1e-9, "wachsender Umsatz: voll")
    n, f = Q.punkte({ alter = 12, umsatz = 150000, umsatzAlt = 300000 }, p)
    nah(f.umsatz, -6, 1e-9, "halbierter Umsatz: voller Abzug")
    n, f = Q.punkte({ alter = 12, umsatz = 60000, umsatzAlt = 0 }, p)
    T.eq(f.umsatz, 0, "kleiner Umsatz bringt kein Plus")
    n, f = Q.punkte({ alter = 3, umsatz = 0, umsatzAlt = 0 }, p)
    T.eq(f.umsatz, 0, "erstes halbes Jahr: noch kein Urteil")
    n, f = Q.punkte({ alter = 12, umsatz = 0, umsatzAlt = 0 }, p)
    T.eq(f.umsatz, -6, "ein Jahr ohne Umsatz: Abzug")
    -- Konto, Vertraege, Ruecklagen, Hofkredit, Unterlagen, Stetigkeit
    n, f = Q.punkte({ kontoMinus = 4, kontoUeber = 2 }, p)
    T.eq(f.konto, -3, "Konto: 4 Monate im Minus, 2 davon ueber dem Rahmen")
    n, f = Q.punkte({ kontoMinus = 12, kontoUeber = 12, dispoVoll = true }, p)
    T.eq(f.konto, -p.kontoMax, "Konto gedeckelt")
    n, f = Q.punkte({ neueVertraege = 1 }, p); T.eq(f.vertraege, 0, "der erste Vertrag im Jahr kostet nichts")
    n, f = Q.punkte({ neueVertraege = 3 }, p); T.eq(f.vertraege, -4, "jeder weitere Vertrag kostet 2")
    n, f = Q.punkte({ neueVertraege = 10 }, p); T.eq(f.vertraege, -p.vertragMax, "neue Vertraege gedeckelt")
    n, f = Q.punkte({ ruecklageRoh = 60000, raten = 5000 }, p); T.eq(f.ruecklage, 4, "Ruecklagen: Monate Raten durch 3")
    n, f = Q.punkte({ hkRest = 450000, hkRestAlt = 500000 }, p); nah(f.hofkredit, 2, 1e-9, "Hofkredit 10 % abgebaut: +2")
    n, f = Q.punkte({ hkRest = 600000, hkRestAlt = 500000 }, p); nah(f.hofkredit, -4, 1e-9, "Hofkredit 20 % aufgestockt: -4")
    -- Fehler bis 0.4.93: "hkMax" stand zweimal in Q.P, die Punkte wurden mit dem Euro-Hoechstbetrag gedeckelt
    n, f = Q.punkte({ hkRest = 50000, hkRestAlt = 0 }, p); T.eq(f.hofkredit, -5, "erster Hofkredit: hoechstens 5 Punkte Abzug")
    T.ok(n >= 40, "und die Einstufung stuerzt nicht ab: " .. n)
    n, f = Q.punkte({ hkRest = 0, hkRestAlt = 500000 }, p); T.eq(f.hofkredit, 5, "Hofkredit abgeloest: hoechstens 5 Punkte dazu")
    n, f = Q.punkte({ abschluss = "kanzlei", gewinn = 1000 }, p); T.eq(f.unterlagen, 6, "Kanzlei und Gewinn")
    n, f = Q.punkte({ abschluss = "amt", gewinn = -1000, steuerOffen = true }, p); T.eq(f.unterlagen, -3, "Amt, Verlust, offene Steuer")
    n, f = Q.punkte({ gewinn = 99999 }, p); T.eq(f.unterlagen, 0, "ohne Abschluss kennt die Bank den Gewinn nicht")
    n, f = Q.punkte({ einnahmeMonate = 9 }, p); T.eq(f.stetig, 2, "Stetigkeit ab 9 Monaten")
    n, f = Q.punkte({ einnahmeMonate = 6 }, p); T.eq(f.stetig, 1, "Stetigkeit ab 6 Monaten")
    n, f = Q.punkte({ gespraech = { { t = 6 } }, abzug = 3 }, p)
    T.eq(f.gespraech, -1, "Bankgespraech verblasst"); T.eq(f.abzug, -3, "abgezogene Ruecklage verblasst")
end

-- ------------------------------------------------------------------ Note
do
    T.eq(Q.noteRoh(50, 0, 0, p), 1, "neuer Hof: vorsichtig (Altersdeckel)")
    T.eq(Q.noteRoh(50, 6, 0, p), 2, "nach 6 aktiven Monaten: solide")
    T.eq(Q.noteRoh(70, 11, 0, p), 2, "gut erst ab 12 aktiven Monaten")
    T.eq(Q.noteRoh(70, 12, 0, p), 3, "gut")
    T.eq(Q.noteRoh(90, 23, 1, p), 3, "ausgezeichnet erst ab 24 aktiven Monaten")
    T.eq(Q.noteRoh(90, 24, 0, p), 3, "ausgezeichnet braucht eine sauber beendete Finanzierung")
    T.eq(Q.noteRoh(90, 24, 1, p), 4, "ausgezeichnet")
    T.eq(Q.noteRoh(20, 40, 3, p), 0, "unter 25 Punkten: kritisch")
    -- Traegheit
    local s, c = Q.noteSchritt(2, 0, 0); T.eq(s, 0, "abwaerts sofort")
    s, c = Q.noteSchritt(2, 3, 0); T.eq(s, 2, "aufwaerts: erster Monat zaehlt nur"); T.eq(c, 1, "Zaehler 1")
    s, c = Q.noteSchritt(2, 3, c); T.eq(s, 3, "aufwaerts nach zwei Monatswechseln"); T.eq(c, 0, "Zaehler zurueck")
    s, c = Q.noteSchritt(1, 4, 1); T.eq(s, 2, "aufwaerts immer nur eine Stufe")
    s, c = Q.noteSchritt(nil, 3, 0); T.eq(s, 3, "erster Lauf: sofort")
    T.eq(Q.tendenz(60, 57), "steigt", "Tendenz steigt"); T.eq(Q.tendenz(60, 63), "faellt", "Tendenz faellt")
    T.eq(Q.tendenz(60, 61), "haelt", "Tendenz haelt"); T.eq(Q.tendenz(60, nil), "haelt", "ohne Vergleich: haelt")
    T.eq(Q.vertrauen(50), 0, "Vertrauen: neuer Kunde 0"); T.eq(Q.vertrauen(90), 1, "Vertrauen: bester Kunde 1")
    T.eq(Q.vertrauen(70), 0.5, "Vertrauen dazwischen"); T.eq(Q.vertrauen(10), 0, "Vertrauen nie negativ")
end

-- ------------------------------------------------------------------ Tempo (Alex: Wunschkunde nach etwa 2 bis 3 Spieljahren)
do
    -- ordentlicher Hof: stabiler Umsatz ab Monat 6, Hofkredit wird planmaessig kleiner, sonst nichts Besonderes
    local function hof(m, extra)
        local a = { alter = m, serie = m, umsatz = m >= 6 and 300000 or 0, umsatzAlt = m >= 18 and 300000 or 0,
            einnahmeMonate = math.min(12, m), hkRest = 500000 * (1 - 0.08 * math.min(1, m / 12)), hkRestAlt = m >= 3 and 500000 or nil, neueVertraege = 1 }
        for k, v in pairs(extra or {}) do a[k] = v end
        local n = Q.punkte(a, p)
        return Q.noteRoh(n, m, #(a.beendet or {}), p), n
    end
    T.eq(hof(0), 1, "Tempo: Start vorsichtig")
    T.eq(hof(6), 2, "Tempo: nach einem halben Jahr solide")
    T.eq(hof(12), 3, "Tempo: nach einem Jahr gut")
    T.eq(hof(36), 3, "Tempo: ohne beendete Finanzierung nie ausgezeichnet")
    local wunsch = { beendet = { { betrag = 8000, raten = 24 }, { betrag = 20000, raten = 24 } }, abschluss = "amt", gewinn = 1, ruecklageRoh = 50000, raten = 6000 }
    T.eq(hof(18, wunsch), 3, "Tempo: nach anderthalb Jahren noch nicht Wunschkunde")
    T.eq(hof(24, wunsch), 4, "Tempo: Wunschkunde nach zwei Jahren - mit beendeten Finanzierungen, Abschluss, Gewinn und Ruecklagen")
    local _, n = hof(30, { beendet = { { betrag = 8000, raten = 24 } } })
    T.ok(n < p.schwellen[5], "Tempo: eine kleine beendete Finanzierung allein reicht nicht")
end

-- ------------------------------------------------------------------ Zins, Rate, Gebuehr
do
    -- solide, neu, 20 % Anzahlung, Verkaufswert 80 %: Deckung 0,5
    nah(Q.zins(4, 2, 0.5, false, 60, p), 7.75, 1e-9, "Zins solide, neu, 20 %")
    nah(Q.zins(4, 4, 0.4, false, 84, p), 6.75, 1e-9, "Zins ausgezeichnet, 0 %, 84 Monate")
    nah(Q.zins(4, 1, 0.57, true, 48, p), 9.58, 0.011, "Zins vorsichtig, gebraucht, 30 %")
    nah(Q.zins(4, 2, 1, false, 36, p), 6.5, 1e-9, "voll gedeckt: kein Deckungszuschlag")
    T.eq(Q.rate(120000, 0, 120), 1000, "Rate ohne Zins")
    T.eq(Q.rate(136000, 7.75, 60), 2742, "Rate 136.000 / 7,75 % / 60 Monate")
    T.eq(Q.gebuehr(136000, p), 1360, "Gebuehr 1 %"); T.eq(Q.gebuehr(4000, p), 100, "Gebuehr mindestens 100")
    T.eq(Q.laufzeitMax(4, false, p), 84, "Laufzeit ausgezeichnet"); T.eq(Q.laufzeitMax(4, true, p), 48, "Gebrauchte hoechstens 48")
    T.eq(Q.laufzeitMax(0, false, p), 36, "Laufzeit kritisch")
end

-- ------------------------------------------------------------------ Hofkredit-Huelle
do
    local l = { H = 4950, F = 0, U = 0, R = 0, ue = 20000 }
    T.eq(Q.hofkreditLuft(l, 2, p), 7050, "Hofkredit-Luft solide: 60 % von 20.000 minus 4.950")
    T.eq(Q.hofkreditLuft(l, 0, p), 0, "kritisch: kein neuer Hofkredit")
    T.eq(Q.hofkreditLuft({ H = 4950, F = 0, U = 0, R = 0, ue = 4000 }, 1, p), 0, "ohne Einnahmen: ausgeschoepft")
    T.eq(Q.hofkreditStatus(7050, 20000), "frei", "Status frei"); T.eq(Q.hofkreditStatus(1500, 20000), "eng", "Status eng")
    T.eq(Q.hofkreditStatus(0, 20000), "zu", "Status ausgeschoepft")
end
