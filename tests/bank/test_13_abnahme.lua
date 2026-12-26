-- Bank: Abnahmetests der neuen Bonitaet - sechs Lebenslaeufe A bis F (Regelwerk Abschnitt 15).
-- Verbindlich ist die ENTSCHEIDUNG der Bank; die Prozentzahl (Auslastung) dient der Kontrolle.
-- Annahmen: Bankzins 4,0; Verkaufswert direkt nach dem Kauf 85 % des Preises (Recherche 20.12.2026: Formel belegt, 173.000 -> 146.784 gemessen);
-- Rate des 500.000-Hofkredits 4.950; kein Dispo; Kaeufe direkt nacheinander. Zufall z1 = z2 = 0, wo nichts anderes steht
-- (z1 = 0: keine Kulanz; z2 = 0: die Bank nennt ihr Gegenangebot).
reloadMod{}
local Q = HWBankBonitaet
local p = Q.P
local ANZ = { 0, 10, 20, 30, 40, 50 }
local LZ = { 12, 24, 36, 48, 60, 72, 84 }

local function pruefe(a)
    a.anzahlungen, a.laufzeiten = ANZ, LZ
    a.basisZins = a.basisZins or 4
    a.wertNeu = a.wertNeu or a.preis * 0.85
    a.z1, a.z2 = a.z1 or 0, a.z2 or 0
    return Q.pruefe(a, p)
end

-- laufender Vertrag direkt nach dem Kauf (Note = stufe beim Abschluss)
local function vertrag(preis, pct, monate, stufe, gebraucht)
    local betrag = preis * (1 - pct / 100)
    local zins = Q.zins(4, stufe, Q.sicherheit(preis * 0.85, p) / betrag, gebraucht, monate, p)
    return { rest = betrag, wert = preis * 0.85, rate = Q.rate(betrag, zins, monate) }
end

local function ist(r, art, pct, monate, text)
    T.ok(r.art == art and (pct == nil or r.pct == pct) and (monate == nil or r.monate == monate),
        string.format("%s (ist %s, %d %%, %d Monate, Auslastung %.1f %%)", text, r.art, r.pct, r.monate, r.A * 100))
end
local function gruende(r, g1, g2, text)
    T.ok(r.gruende[1] == g1 and r.gruende[2] == g2, text .. " (ist " .. table.concat(r.gruende, ", ") .. ")")
end
local function prozent(r, soll, text) T.ok(math.abs(r.A * 100 - soll) < 0.15, string.format("%s (ist %.1f %%, soll %.1f %%)", text, r.A * 100, soll)) end

-- ================================================================== A - neuer, schwacher Hof mit 500.000 Hofkredit
do
    local H = 4950
    -- A1 Monat 1, keine Einnahmen: nur das kleine Geschaeft (Alex: Start mit grossem Hofkredit nur ueber den Ausweg)
    local r = pruefe{ preis = 100000, pct = 30, monate = 48, stufe = 1, n = 50, H = H, umsatz = 0 }
    ist(r, "nein", nil, nil, "A1: Trecker 100.000 mit 30 % wird abgelehnt")
    gruende(r, "hof", "ausweg_gross", "A1: Gruende Hofkredit und kleines Geschaeft zu teuer")
    T.eq(r.knapp, false, "A1: deutlich, nicht knapp")
    r = pruefe{ preis = 30000, pct = 30, monate = 48, stufe = 1, n = 50, H = H, umsatz = 0 }
    ist(r, "gegen", 50, 48, "A1: Geraet 30.000 mit 30 % -> Gegenangebot 50 %"); T.eq(r.ausweg, true, "A1: als kleines Geschaeft")
    -- A2 gebrauchter Trecker 16.000, 50 %, 36 Monate
    r = pruefe{ preis = 16000, pct = 50, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0, gebraucht = true }
    ist(r, "zusage", 50, 36, "A2: gebrauchter Trecker 16.000 mit 50 %"); T.eq(r.ausweg, true, "A2: als kleines Geschaeft")
    T.eq(r.betrag, 8000, "A2: Kredit 8.000"); T.eq(r.zins, 9.0, "A2: Zins 9,00 %"); T.eq(r.rate, 255, "A2: Rate 255"); T.eq(r.gebuehr, 100, "A2: Gebuehr 100")
    local a2 = vertrag(16000, 50, 36, 1, true)
    -- A3 Geraet 8.000 mit 30 %: Gegenangebot 50 %
    r = pruefe{ preis = 8000, pct = 30, monate = 48, stufe = 1, n = 50, H = H, umsatz = 0, vertraege = { a2 }, auswegZahl = 1 }
    ist(r, "gegen", 50, 48, "A3: Geraet 8.000 mit 30 % -> Gegenangebot 50 %")
    T.eq(r.betrag, 4000, "A3: Kredit 4.000 (ueber dem Mindestkredit)"); T.eq(r.zins, 8.0, "A3: Zins 8,00 %"); T.eq(r.rate, 98, "A3: Rate 98")
    local a3 = vertrag(8000, 50, 48, 1)
    -- A4 drittes kleines Geschaeft im selben Jahr
    r = pruefe{ preis = 10000, pct = 50, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0, vertraege = { a2, a3 }, auswegZahl = 2 }
    ist(r, "nein", nil, nil, "A4: drittes kleines Geschaeft im Jahr wird abgelehnt"); T.eq(r.gruende[1], "ausweg", "A4: Grund 'schon entgegengekommen'")
    -- Halbzeit-Belohnung: mit laufender Maschine gilt "a.zweites" auch dann, wenn die Zahl im Jahr erreicht ist
    r = pruefe{ preis = 10000, pct = 50, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0, vertraege = { a2, a3 }, auswegZahl = 2,
        maschinen = 1, zweites = true }
    T.ok(r.art == "zusage" and r.zweites == true, "Belohnung trotz zwei kleiner Geschaefte (ist " .. r.art .. ")")
    r = pruefe{ preis = 10000, pct = 30, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0, vertraege = { a2, a3 }, auswegZahl = 2,
        maschinen = 1, zweites = true }
    T.ok(r.art == "gegen" and r.pct == 50, "Belohnung: zu wenig angezahlt -> Gegenangebot (ist " .. r.art .. ")")
    -- ohne laufende Maschine bleibt die Sperre auch mit der Belohnung
    r = pruefe{ preis = 10000, pct = 50, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0, vertraege = { a2, a3 }, auswegZahl = 2,
        maschinen = 0, zweites = true }
    ist(r, "nein", nil, nil, "ohne laufende Maschine: Zahl im Jahr gilt"); T.eq(r.gruende[1], "ausweg", "Grund")
    -- unter dem Mindestkredit
    r = pruefe{ preis = 4000, pct = 50, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0 }
    ist(r, "nein", nil, nil, "A: Kredit unter 2.500 lohnt nicht"); T.eq(r.gruende[1], "min", "A: Grund Mindestkredit")
    -- A5 ein Jahr spaeter, 6.000 Umsatz im Monat, Note solide: weiter nur das kleine Geschaeft
    r = pruefe{ preis = 15000, pct = 20, monate = 48, stufe = 2, n = 55, H = H, umsatz = 72000, vertraege = { a2, a3 } }
    ist(r, "gegen", 50, 48, "A5: wenig Umsatz - weiter nur das kleine Geschaeft"); T.eq(r.ausweg, true, "A5: Ausweg")
    -- A6 der Hof zeigt ordentlich Umsatz: die Tuer oeffnet sich
    r = pruefe{ preis = 15000, pct = 20, monate = 48, stufe = 2, n = 55, H = H, umsatz = 200000, vertraege = { a2, a3 } }
    T.ok(r.art == "gegen" and r.ausweg, "A6: 200.000 Jahresumsatz reichen noch nicht (nur Ausweg)")
    r = pruefe{ preis = 15000, pct = 20, monate = 48, stufe = 2, n = 55, H = H, umsatz = 264000, vertraege = { a2, a3 } }
    ist(r, "zusage", 20, 48, "A6: 22.000 Umsatz im Monat - Geraet 15.000 mit 20 % geht"); T.eq(r.ausweg, false, "A6: normales Geschaeft")
    prozent(r, 54.0, "A6: Auslastung")
    -- A7 doppelt so grosser Hofkredit: keine Sackgasse
    r = pruefe{ preis = 16000, pct = 50, monate = 36, stufe = 1, n = 50, H = 9000, umsatz = 0 }
    T.ok(r.art == "zusage" and r.ausweg, "A7: auch mit Hofkredit-Rate 9.000 geht das kleine Geschaeft")
    -- Rueckstand: gar nichts, auch kein Ausweg
    r = pruefe{ preis = 16000, pct = 50, monate = 36, stufe = 1, n = 50, H = H, umsatz = 0, sperre = true }
    ist(r, "nein", nil, nil, "A: bei offenem Rueckstand kein neues Geschaeft"); T.eq(r.gruende[1], "sperre", "A: Grund Rueckstand")
end

-- ================================================================== B - Verhaeltnis-Regel (Alex' Beispiel)
-- Hof mit 500.000 Hofkredit, Note solide: nacheinander Trecker 170.000, Geraet 15.000, Trecker 80.000
do
    local H = 4950
    local function lauf(umsatz, stufe, n)
        local r1 = pruefe{ preis = 170000, pct = 20, monate = 60, stufe = stufe, n = n, H = H, umsatz = umsatz }
        local v1 = vertrag(170000, r1.pct, r1.monate, stufe)
        local r2 = pruefe{ preis = 15000, pct = 20, monate = 48, stufe = stufe, n = n, H = H, umsatz = umsatz, vertraege = { v1 } }
        local v2 = vertrag(15000, r2.pct, r2.monate, stufe)
        local r3 = pruefe{ preis = 80000, pct = 20, monate = 60, stufe = stufe, n = n, H = H, umsatz = umsatz, vertraege = { v1, v2 } }
        return r1, r2, r3, v1, v2
    end
    -- B1 30.000 Umsatz im Monat
    local r1, r2, r3 = lauf(360000, 2, 55)
    ist(r1, "gegen", 40, 60, "B1: grosser Trecker nur mit 40 % Anzahlung"); prozent(r1, 70.2, "B1: Auslastung mit 20 %")
    ist(r2, "zusage", 20, 48, "B1: kleines Geraet dazu geht"); prozent(r2, 59.6, "B1: Auslastung")
    ist(r3, "nein", nil, nil, "B1: zweiter Trecker nein")
    -- B2 40.000 Umsatz im Monat - Alex' Beispiel
    local v1, v2
    r1, r2, r3, v1, v2 = lauf(480000, 2, 55)
    ist(r1, "zusage", 20, 60, "B2: grosser Trecker mit 20 %"); prozent(r1, 52.6, "B2: Auslastung")
    T.eq(r1.zins, 7.75, "B2: Zins 7,75 %"); T.eq(r1.rate, 2742, "B2: Rate 2.742"); T.eq(r1.gebuehr, 1360, "B2: Gebuehr 1.360")
    ist(r2, "zusage", 20, 48, "B2: kleines Geraet dazu geht"); prozent(r2, 55.3, "B2: Auslastung")
    ist(r3, "nein", nil, nil, "B2: zweiter Trecker nein"); prozent(r3, 68.5, "B2: Auslastung")
    gruende(r3, "raten", "hof", "B2: Gruende laufende Finanzierungen und Hofkredit"); T.eq(r3.knapp, true, "B2: knapp")
    local r = pruefe{ preis = 80000, pct = 50, monate = 60, stufe = 2, n = 55, H = H, umsatz = 480000, vertraege = { v1, v2 } }
    ist(r, "nein", nil, nil, "B2: zweiter Trecker auch mit 50 % nein"); prozent(r, 61.0, "B2: Auslastung mit 50 %")
    -- untere Kante: ein dritter Kauf fuer 50.000 geht mit 50 % Anzahlung
    r = pruefe{ preis = 50000, pct = 50, monate = 60, stufe = 2, n = 55, H = H, umsatz = 480000, vertraege = { v1, v2 } }
    ist(r, "zusage", 50, 60, "B2: dritter Kauf fuer 50.000 mit 50 % geht")
    r = pruefe{ preis = 50000, pct = 20, monate = 60, stufe = 2, n = 55, H = H, umsatz = 480000, vertraege = { v1, v2 } }
    ist(r, "gegen", 50, 60, "B2: 50.000 mit 20 % -> Gegenangebot 50 %")
    -- B3 Note gut: zweiter Trecker mit mehr Anzahlung
    r1, r2, r3, v1, v2 = lauf(480000, 3, 68)
    T.ok(r1.art == "zusage" and r2.art == "zusage", "B3: Trecker und Geraet gehen")
    ist(r3, "gegen", 40, 60, "B3: zweiter Trecker -> Gegenangebot 40 %"); prozent(r3, 67.9, "B3: Auslastung mit 20 %")
    -- B4 50.000 Umsatz im Monat: alle drei gehen
    r1, r2, r3 = lauf(600000, 2, 55)
    T.ok(r1.art == "zusage" and r2.art == "zusage" and r3.art == "zusage", "B4: mit 50.000 Umsatz im Monat gehen alle drei")
    prozent(r3, 54.8, "B4: Auslastung")
end

-- ================================================================== C - viel Geld, keine Einnahmen
do
    -- schuldenfreier Hof, Note solide, keine Einnahmen
    local r = pruefe{ preis = 170000, pct = 30, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0 }
    ist(r, "nein", nil, nil, "C1: Trecker 170.000 ohne Einnahmen nein"); gruende(r, "gross", "ausweg_gross", "C1: Gruende Groesse und kleines Geschaeft zu teuer")
    r = pruefe{ preis = 40000, pct = 30, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0 }
    ist(r, "zusage", 30, 48, "C2: Geraet 40.000 mit 30 % geht (kleiner Kredit)")
    -- Schwaeche aus der Gegenpruefung: KEIN grosser Trecker mit 50 % Anzahlung, auch nicht fuer den neuen Hof
    r = pruefe{ preis = 100000, pct = 50, monate = 48, stufe = 1, n = 50, H = 0, umsatz = 0 }
    ist(r, "nein", nil, nil, "C6: neuer schuldenfreier Hof ohne Einnahmen - Trecker 100.000 auch mit 50 % nein")
    gruende(r, "ausweg_gross", nil, "C6: nur die Einnahmen fehlen - die Rate passte, also nicht zusaetzlich 'zu gross'"); T.eq(r.knapp, false, "C6: nicht 'knapp'")
    r = pruefe{ preis = 235000, pct = 50, monate = 60, stufe = 2, n = 55, H = 0, umsatz = 0 }
    ist(r, "nein", nil, nil, "C7: Trecker 235.000 mit 50 % nein")
    r = pruefe{ preis = 60000, pct = 50, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0 }
    ist(r, "zusage", 50, 48, "C7: bis 30.000 Kredit geht es ohne Einnahmen")
    r = pruefe{ preis = 60000, pct = 50, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0, vertraege = { vertrag(60000, 50, 48, 2) } }
    ist(r, "nein", nil, nil, "C7: der zweite solche Kauf nicht mehr - die Summe zaehlt")
    -- C3 Festgeld als Sicherheit
    r = pruefe{ preis = 170000, pct = 30, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0, R = Q.ruecklage(200000, 200000, p) }
    ist(r, "zusage", 30, 48, "C3: mit 200.000 Festgeld (liegt lange) geht der Trecker"); prozent(r, 33.7, "C3: Auslastung")
    r = pruefe{ preis = 170000, pct = 30, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0, R = Q.ruecklage(100000, 100000, p) }
    ist(r, "gegen", 40, 48, "C3: mit 100.000 Festgeld nur mit 40 % Anzahlung")
    -- C4 Festgeld erst seit einem Monat: zaehlt nur zu einem Sechstel
    r = pruefe{ preis = 170000, pct = 30, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 0, R = Q.ruecklage(200000, 200000 / 6, p) }
    ist(r, "nein", nil, nil, "C4: frisch geparktes Festgeld hilft nicht")
end

-- ================================================================== D - Kuendigung und Rueckweg (Punkte und Note)
do
    -- Mahnungen aendern die Akte nicht: Der Hof mit drei Mahnungen hintereinander hat dieselben Punkte wie vorher
    -- (es gibt kein Feld dafuer). Erst die Kuendigung (Abholung) gibt einen Eintrag.
    local function nach(t, serie)
        local a = { alter = 12 + t, serie = serie or t, umsatz = 240000, umsatzAlt = 240000, einnahmeMonate = 12, neueVertraege = 1,
            eintraege = { { gewicht = p.gewichtKuendigung, frist = p.fristKuendigung, t = t } } }
        local n = Q.punkte(a, p)
        return Q.noteRoh(n, a.alter, 0, p), n
    end
    local stufe, n = nach(0)
    T.eq(stufe, 0, "D: nach der Kuendigung kritisch"); T.ok(n < 15, "D: Punkte tief im Keller")
    T.eq(nach(6), 0, "D: nach einem halben Jahr noch kritisch")
    T.eq(nach(9), 1, "D: nach neun aktiven Monaten vorsichtig")
    T.eq(nach(15), 1, "D: nach 15 Monaten noch vorsichtig")
    T.eq(nach(18), 2, "D: nach anderthalb Jahren solide")
    T.eq(nach(30), 2, "D: nach zweieinhalb Jahren noch solide")
    T.eq(nach(36), 3, "D: nach drei Jahren ist der Eintrag weg - gut")
    -- kritisch ist kein Sperrgrund: ohne Rueckstand bleibt das kleine Geschaeft
    local r = pruefe{ preis = 16000, pct = 50, monate = 36, stufe = 0, n = 12, H = 4950, umsatz = 240000 }
    T.ok(r.art == "zusage" and r.ausweg, "D: kritisch und ohne Rueckstand - das kleine Geschaeft geht")
    T.eq(r.zins, 8.5, "D: zum Zins der Note kritisch (4,0 Aufschlag, gut gedeckt)")
    r = pruefe{ preis = 60000, pct = 30, monate = 48, stufe = 0, n = 12, H = 4950, umsatz = 600000 }
    ist(r, "nein", nil, nil, "D: kritisch - nichts Groesseres, egal wie hoch der Umsatz"); T.eq(r.gruende[1], "kritisch", "D: Grund Vorfaelle")
    r = pruefe{ preis = 16000, pct = 50, monate = 60, stufe = 0, n = 12, H = 4950, umsatz = 240000 }
    ist(r, "gegen", 50, 36, "D: kritisch - Laufzeit hoechstens 36 Monate")
end

-- ================================================================== E - Ausnutzen und Hausbank
do
    local H = 4950
    local v1, v2 = vertrag(170000, 20, 60, 2), vertrag(15000, 20, 48, 2)
    local function trecker(pct, n, z1, z2)
        return pruefe{ preis = 80000, pct = pct, monate = 60, stufe = 2, n = n, H = H, umsatz = 480000, vertraege = { v1, v2 }, z1 = z1, z2 = z2 }
    end
    -- E7 gleiche Lage, gleiche Antwort: die Pruefung selbst wuerfelt nicht
    local a, b = trecker(40, 70, 0.5, 0.3), trecker(40, 70, 0.5, 0.3)
    T.ok(a.art == b.art and a.pct == b.pct and a.rate == b.rate, "E7: gleiche Zufallszahl, gleiche Antwort")
    -- Kulanz waechst mit der Geschichte: neuer Kunde bekommt fast nichts, der bewaehrte mehr
    ist(trecker(40, 50, 0, 0), "nein", nil, nil, "Hausbank: neuer Kunde, 63,5 % bei Grenze 60 % - nein")
    ist(trecker(40, 50, 0.99, 0), "nein", nil, nil, "Hausbank: neuer Kunde bekommt auch im besten Monat keine Kulanz (Durchsicht M4)")
    ist(trecker(40, 70, 0, 0), "nein", nil, nil, "Hausbank: ohne Glueck auch fuer den guten Kunden nein")
    local r = trecker(40, 70, 0.99, 0)
    ist(r, "zusage", 40, 60, "Hausbank: guter Kunde, guter Monat - Zusage aus Kulanz"); T.eq(r.kulanz, true, "Hausbank: als Kulanz vermerkt")
    r = trecker(40, 90, 0.5, 0)
    T.ok(r.art == "zusage" and r.kulanz, "Hausbank: bester Kunde bekommt es schon im mittleren Monat")
    -- das Gegenangebot kommt nicht immer: je besser die Geschichte, desto oefter
    r = trecker(40, 70, 0.5, 0.7)
    ist(r, "gegen", 50, 60, "Hausbank: guter Kunde bekommt das Gegenangebot (50 %)"); T.eq(r.kulanz, true, "Hausbank: das Angebot selbst ist Kulanz")
    r = pruefe{ preis = 170000, pct = 20, monate = 60, stufe = 2, n = 50, H = H, umsatz = 360000, z2 = 0.7 }
    -- 1.2.0 Nachbesserung: gibt es ein Gegenangebot, nennt die Bank es immer (der Zufall wirkt nur noch bei der Kulanz)
    ist(r, "gegen", 40, 60, "Hausbank: auch der neue Kunde bekommt an jedem Tag das Gegenangebot"); T.eq(r.stumm, false, "Hausbank: nie stumm")
    r = pruefe{ preis = 170000, pct = 40, monate = 60, stufe = 2, n = 50, H = H, umsatz = 360000, z2 = 0.7 }
    ist(r, "zusage", 40, 60, "Hausbank: wer es selbst herausfindet, bekommt die Zusage trotzdem")
    -- innerhalb der Grenze gibt es nie ein zufaelliges Nein
    r = pruefe{ preis = 170000, pct = 20, monate = 60, stufe = 2, n = 50, H = H, umsatz = 480000, z1 = 0, z2 = 0.99 }
    ist(r, "zusage", 20, 60, "Hausbank: was in die Regel passt, wird immer zugesagt")
    -- E5 zehn Kleingeraete: jedes kostet Gebuehr und Punkte, das kleine Geschaeft gibt es nur zweimal im Jahr
    local n, f = Q.punkte({ neueVertraege = 10 }, p)
    T.eq(f.vertraege, -8, "E5: viele neue Vertraege kosten Punkte")
    -- E3 / E9 finanzieren und sofort abloesen bringt nichts
    n, f = Q.punkte({ beendet = { { betrag = 100000, raten = 2 } } }, p)
    T.eq(f.beendet, 0, "E3: sofort abgeloest - kein Plus")
    -- Gebrauchte: Laufzeit hoechstens 48 Monate
    r = pruefe{ preis = 60000, pct = 30, monate = 60, stufe = 2, n = 55, H = 0, umsatz = 480000, gebraucht = true }
    ist(r, "gegen", 30, 48, "Gebraucht: 60 Monate gewaehlt -> Gegenangebot 48 Monate")
    -- Mindest-Anzahlung der Note
    r = pruefe{ preis = 60000, pct = 0, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 480000 }
    ist(r, "gegen", 20, 48, "Note solide: ohne Anzahlung -> Gegenangebot 20 %")
    r = pruefe{ preis = 60000, pct = 0, monate = 84, stufe = 4, n = 90, H = 0, umsatz = 480000 }
    ist(r, "zusage", 0, 84, "Note ausgezeichnet: ohne Anzahlung ueber 84 Monate")
end

-- ================================================================== F - Gemeinschaftshof
-- Wer finanzieren darf (jeder mit Kaufrecht), der Unterzeichner im Vertrag und die Post an alle Mitglieder
-- haengen am Spiel und am Zustand: Tests dazu kommen mit Stufe 1 (test_14_*). Hier nur, was rechnerisch gilt:
do
    -- die Note gehoert dem Hof: dieselbe Akte, dieselbe Antwort - egal, wer fragt (die Pruefung kennt keinen Spieler)
    local a = pruefe{ preis = 15000, pct = 20, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 300000 }
    local b = pruefe{ preis = 15000, pct = 20, monate = 48, stufe = 2, n = 55, H = 0, umsatz = 300000 }
    T.ok(a.art == "zusage" and b.art == "zusage" and a.rate == b.rate, "F: gleiche Antwort fuer jedes Mitglied des Hofs")
end
