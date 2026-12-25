-- Bank: Bonitaet ueber Jahre (Frage von Alex, 25.12.2026: veraendert sich die Einstufung mit den Betriebsergebnissen,
-- und kommen Maschinen ueber 200.000 auf Raten in Reichweite?) und die Abnahme der Stufe 1.2.0. Alles laeuft ueber den
-- echten Monatslauf (Stub.nextMonth -> onBankMonth) und den echten Antrag (fz_antrag), nichts wird an der Akte gesetzt.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local PREISE = { 30000, 60000, 100000, 150000, 200000, 250000, 300000, 400000, 500000, 750000 }
local B, F, f1, st, conn
local warnungen, sprossen = {}, {}
local monatNr = 0
local function xmlFuer(preis) return "data/vehicles/test/m" .. preis .. ".xml" end
local function setup(o)
    o = o or {}
    reloadMod({})
    if o.neueWelt then
        g_currentMission.missionInfo.isValid = false
        for _, farm in ipairs(g_farmManager.farms) do farm.players = { { uniqueUserId = farm.farmId == 1 and "spieler-a" or "spieler-b" } } end
    end
    VFS = {}
    Stub.start()
    B, F, f1 = HWBank, HWBank.finanz, Bank.farm(1)
    for _, p in ipairs(PREISE) do g_storeManager.items[xmlFuer(p)] = { xmlFilename = xmlFuer(p), price = p, name = "Maschine " .. p, species = "vehicle" } end
    f1.money = 100000
    conn = Stub.newConnection(1, false)
    st = B.hof(1)
    F.liste(1)
    HW.settings.on.B4 = true
    warnungen, sprossen, monatNr = {}, {}, 0
    B.post.vorwarnung = function(_, _, grund) warnungen[#warnungen + 1] = { m = monatNr, grund = grund } end
    B.post.sprosse = function(_, _, alt, neu) sprossen[#sprossen + 1] = { m = monatNr, alt = alt, neu = neu } end
end
-- Teuerste Maschine, die die Bank heute mit hoechstens "pct" Prozent Anzahlung zusagt (ohne das kleine Geschaeft)
local function reichweite(pct)
    local best = 0
    for _, preis in ipairs(PREISE) do
        for _, a in ipairs(F.ANZAHLUNGEN) do
            if a <= pct then
                for _, m in ipairs(F.LAUFZEITEN) do
                    local r = F.entscheide(1, st, { xml = xmlFuer(preis), preis = preis, wert = preis * 0.85, gebraucht = false }, a, m)
                    if r.art == "zusage" and not r.ausweg then best = math.max(best, preis) end
                end
            end
        end
    end
    return best
end
local function kaufe(preis, pcts, lz)
    for _, pct in ipairs(pcts) do
        for _, m in ipairs(lz) do
            local n = #st.fz
            if AktionMitKauf(1, "fz_antrag", { xml = xmlFuer(preis), anzahlung = pct, monate = m, cfg = {} }, conn) and #st.fz == n + 1 then return st.fz[#st.fz] end
        end
    end
    return nil
end
local function altern()
    for _, v in ipairs(g_currentMission.vehicleSystem.vehicles) do v.sellPrice = math.max(0.25 * v.price, v.sellPrice * 0.985) end
end
local function buche(betrag, statistik)
    g_currentMission:addMoney(betrag, 1, MoneyType.register(statistik, statistik), true, true)
end
-- o: verlauf(monat) -> Einnahmen; plan[monat] = function(); kosten = Anteil der Einnahmen, der wieder weg ist (nur Konto);
-- betrieb(monat) -> laufende Betriebsausgaben (echte Buchung); minus = Kontotief jedes Monats; reich = Reichweite rechnen
local function lauf(name, monate, o)
    local reihe = {}
    for m = 1, monate do
        monatNr = m
        local e = o.verlauf(m)
        if e > 0 then Bank.einnahme(1, e); f1.money = f1.money - e * (o.kosten or 0.5) end
        if o.betrieb ~= nil then buche(-o.betrieb(m), "purchaseSeeds") end
        if (o.plan or {})[m] ~= nil then o.plan[m]() end
        if o.minus ~= nil then
            local echt = f1.money
            f1.money = o.minus; B.akte.minute(); f1.money = echt
        end
        Stub.nextMonth(1)
        altern()
        local b = st.bon
        reihe[m] = { stufe = b.stufe, n = b.n, r30 = o.reich and reichweite(30) or 0, konto = f1.money, fz = #(st.fz or {}),
            mahn = st.mahn ~= nil and st.mahn.stufe or 0, tendenz = b.tendenz, zutrauen = b.zutrauen }
        if m % 12 == 0 or (o.jeder or 0) > 0 and m % o.jeder == 0 then
            print(string.format("TEST LZ %-11s M%03d Einnahme %6d  %-13s Punkte %5.1f %-6s Zutrauen %7s  bis %6d  Vertraege %d Mahn %d",
                name, m, e, HWBankBonitaet.NOTEN[b.stufe + 1], b.n, b.tendenz, tostring(b.zutrauen), reihe[m].r30, reihe[m].fz, reihe[m].mahn))
        end
    end
    return reihe
end
local function erste(r, stufe) for m = 1, #r do if r[m].stufe >= stufe then return m end end return 999 end
local function unter(r, stufe, ab) for m = ab, #r do if r[m].stufe <= stufe then return m end end return 999 end
local function hoechste(r, von, bis) local x = 0 for m = von, bis do x = math.max(x, r[m].stufe) end return x end
local function tiefste(r, von, bis) local x = 9 for m = von, bis do x = math.min(x, r[m].stufe) end return x end
-- Ernte im Sommer, sonst Auftraege und Tiere: gleiche Jahressumme, ungleich verteilt
local JAHR = { 0.5, 0.5, 0.6, 0.8, 1.6, 2.2, 1.6, 1.2, 1.0, 0.8, 0.6, 0.6 }
local function saison(m, schnitt) return math.floor(schnitt * JAHR[(m - 1) % 12 + 1]) end
local function jahr(m) return math.floor((m - 1) / 12) + 1 end

-- ------------------------------------------------------------------ 1 wachsender Hof 12.000 -> 60.000
setup()
local gross
local w = lauf("waechst", 60, { reich = true, verlauf = function(m) return saison(m, ({ 12000, 20000, 32000, 45000, 60000 })[jahr(m)]) end, plan = {
    [3] = function() T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 24, 36 }) ~= nil, "waechst: Jahr 1, Maschine fuer 30.000 auf Raten") end,
    [28] = function() T.ok(kaufe(60000, { 20, 30, 40, 50 }, { 24, 36, 48 }) ~= nil, "waechst: Jahr 3, Maschine fuer 60.000 auf Raten") end,
    [37] = function() gross = kaufe(250000, { 10, 20, 30 }, { 48, 60, 72, 84 }) T.ok(gross ~= nil, "waechst: Jahr 4, Maschine fuer 250.000 auf Raten") end,
    [52] = function()
        -- finanzierte Maschine in Zahlung geben: verkaufen, abloesen, naechste groessere finanzieren
        if gross == nil then return end
        local v = HW.vehicles.find(1, gross.uid)
        local erloes, vorher, rest = v:getSellPrice(), f1.money, gross.rest
        T.ok(F.verkaufErlaubt(1, v, erloes), "waechst: Verkauf der finanzierten Maschine erlaubt")
        f1.money = f1.money + erloes
        F.verkauft(1, v, erloes)
        v:delete()
        T.near(f1.money, vorher + erloes - rest, "waechst: vom Erloes geht genau die Restsumme an die Bank", 2)
        T.ok(kaufe(400000, { 10, 20, 30 }, { 60, 72, 84 }) ~= nil, "waechst: Jahr 5, Ersatz fuer 400.000 auf Raten")
    end,
} })
local gut, top = erste(w, 3), erste(w, 4)
print(string.format("TEST LZ waechst: gut ab M%d, ausgezeichnet ab M%d", gut, top))
T.ok(gut >= 13 and gut <= 24, "waechst: 'gut' zwischen Monat 13 und 24 (" .. gut .. ")")      -- 1.2.0 Nachbesserung: gut ab 150.000
T.ok(top >= 36 and top <= 48, "waechst: 'ausgezeichnet' zwischen Monat 36 und 48 (" .. top .. ")")
T.ok(w[36].r30 >= 200000 and w[6].r30 < 200000, "waechst: ueber 200.000 erst nach Jahren mit gutem Ergebnis, nicht am Anfang")
T.ok((w[36].zutrauen or 0) >= 200000 and (w[14].zutrauen or 0) < (w[36].zutrauen or 0), "waechst: das Zutrauen der Bank waechst mit")
T.ok(#sprossen >= 2, "waechst: Briefe zum Zutrauen (" .. #sprossen .. ")")
local doppelt = 0
for i = 2, #sprossen do
    for j = 1, i - 1 do
        if sprossen[i].neu == sprossen[j].neu and sprossen[i].m - sprossen[j].m < 6 then doppelt = doppelt + 1 end
    end
end
T.eq(doppelt, 0, "je Sprosse hoechstens ein Brief in sechs Monaten")

-- ------------------------------------------------------------------ 2 gleichbleibender kleiner Hof 9.000 (Ernte im Sommer)
setup()
local g = lauf("gleich", 72, { reich = true, verlauf = function(m) return saison(m, 9000) end, plan = {
    [3] = function() T.ok(kaufe(30000, { 30, 40, 50 }, { 24, 36 }) ~= nil, "gleich: Maschine fuer 30.000") end,
} })
local faellt, ueber = {}, 0
for m = 1, 72 do
    if g[m].tendenz == "faellt" then faellt[#faellt + 1] = m end
    ueber = math.max(ueber, g[m].zutrauen or 0)
end
T.eq(#faellt, 0, "gleich: nie Tendenz 'faellt' ohne Anlass (" .. table.concat(faellt, ",") .. ")")
T.ok(ueber <= 100000, "gleich: Zutrauen nie ueber 100.000 (" .. ueber .. ")")
T.eq(#warnungen, 0, "gleich: keine Vorwarnung")
T.eq(g[72].stufe, 2, "gleich: solide, nicht mehr (108.000 im Jahr)"); T.eq(tiefste(g, 24, 72), 2, "gleich: und durchgehend")

-- ------------------------------------------------------------------ 3 Einbruch 40.000 -> 5.000 im Monat 37
setup()
local s = lauf("einbruch", 120, { verlauf = function(m) return m < 37 and 40000 or 5000 end })
T.ok(s[36].stufe >= 3, "einbruch: ein starker Hof ohne Kredit ist vorher mindestens gut (" .. s[36].stufe .. ")")
local vor = s[36].stufe
local warn = warnungen[1] and warnungen[1].m or 999
local eine, zwei = unter(s, vor - 1, 37), unter(s, vor - 2, 37)
print(string.format("TEST LZ einbruch: Vorwarnung M%d (%s), eine Stufe tiefer M%d, zwei M%d", warn, warnungen[1] and warnungen[1].grund or "-", eine, zwei))
T.ok(warn <= 45, "einbruch: Vorwarnung bis Monat 45 (" .. warn .. ")")
T.ok(eine <= 50 and eine >= warn + 2, "einbruch: eine Stufe tiefer bis Monat 50, erst nach der Vorwarnung (" .. eine .. ")")
T.ok(zwei <= 66 and zwei >= eine + 6, "einbruch: zwei Stufen tiefer bis Monat 66, fruehestens sechs Monate spaeter (" .. zwei .. ")")
local zuletzt, hoch = s[37].stufe, 0
for m = 38, 120 do
    if s[m].stufe > zuletzt then hoch = m end
    zuletzt = s[m].stufe
end
T.eq(hoch, 0, "einbruch: nie wieder hoeher, solange die Einnahmen unten bleiben")
local zuDicht = 0
for i = 2, #warnungen do if warnungen[i].m - warnungen[i - 1].m < 6 then zuDicht = zuDicht + 1 end end
T.eq(zuDicht, 0, "hoechstens ein Vorwarnbrief je sechs Monate")

-- und wieder herauf: aufwaerts nie langsamer als abwaerts
setup()
local e = lauf("erholung", 96, { verlauf = function(m) if m < 37 then return 40000 elseif m < 73 then return 5000 end return 40000 end })
local runter = unter(e, e[36].stufe - 2, 37) - 36
local rauf = 999
for m = 73, 96 do if e[m].stufe >= e[36].stufe then rauf = m - 72; break end end
print(string.format("TEST LZ erholung: zwei Stufen runter in %d Monaten, wieder oben nach %d", runter, rauf))
T.ok(rauf <= runter, "Hochlaufen dauert nicht laenger als das Absinken (" .. rauf .. " <= " .. runter .. ")")

-- ------------------------------------------------------------------ 4 Rueckgang 20 % im Jahr
setup()
local r = lauf("rueckgang", 72, { verlauf = function(m) return math.floor(40000 * 0.8 ^ (math.max(0, m - 24) / 12)) end })
local rvor = r[24].stufe
T.ok(r[60].stufe <= rvor - 1, "rueckgang: nach 36 Monaten mindestens eine Stufe tiefer (" .. rvor .. " -> " .. r[60].stufe .. ")")
T.ok(#warnungen >= 1 and warnungen[1].m < unter(r, rvor - 1, 25), "rueckgang: vorher eine Vorwarnung")

-- ------------------------------------------------------------------ 5 Hof ohne Einnahmen
setup()
local n = lauf("ohne", 48, { verlauf = function() return 0 end })
T.eq(hoechste(n, 1, 48), 1, "ohne Einnahmen: immer vorsichtig"); T.eq(tiefste(n, 1, 48), 1, "ohne Einnahmen: nie kritisch")
local sprung = 0
for m = 2, 48 do if n[m].tendenz == "faellt" then sprung = m end end
T.eq(sprung, 0, "ohne Einnahmen: kein Sprung nach unten im zweiten Jahr")

-- ------------------------------------------------------------------ 6 dauerndes kleines Minus
setup()
local k = lauf("minus", 48, { verlauf = function() return 30000 end, minus = -2000 })
T.ok(hoechste(k, 13, 48) <= 2, "dauerndes Minus: nicht gut (" .. hoechste(k, 13, 48) .. ")")

-- ------------------------------------------------------------------ 7 Kosten ueber den Einnahmen
setup()
f1.money = 3000000
local kk = lauf("kosten", 60, { verlauf = function() return 30000 end, kosten = 0, betrieb = function() return 36000 end })
T.ok(hoechste(kk, 24, 60) <= 2, "Kosten ueber den Einnahmen: spaetestens nach 24 Monaten nicht mehr gut (" .. hoechste(kk, 24, 60) .. ")")
local satz = false
for _, x in ipairs(st.bon.saetze) do if x == "hw_bank_akte_kosten" then satz = true end end
T.ok(satz, "Akte: die laufenden Kosten fressen die Einnahmen auf")
T.ok(next(st.bon.kosten) ~= nil and st.bon.kostenSeit > 0, "laufende Kosten mitgeschrieben")
setup()
f1.money = 3000000
local kg = lauf("sparsam", 48, { verlauf = function() return 30000 end, kosten = 0, betrieb = function() return 9000 end })
T.ok(kg[48].stufe >= 3, "maessige Kosten: gut bleibt moeglich (" .. kg[48].stufe .. ")")

-- ------------------------------------------------------------------ 8 neuer Hof: genau eine Maschine auf Raten
setup({ neueWelt = true })
monatNr = 1
T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 36, 48 }) ~= nil, "neuer Hof: im ersten Monat eine Maschine auf Raten")
T.eq(kaufe(30000, { 20, 30, 40, 50 }, { 12, 24, 36, 48 }), nil, "die zweite wird abgelehnt")
T.eq(Bank.grund(conn), "hw_bank_bon_g_eins", "erst die laufende abbezahlen")

-- ------------------------------------------------------------------ 9 Startpaket mittel mit 25.000 im Monat
setup({ neueWelt = true })
local D = B.darlehen
local def = D.paket("mittel")
local liste = D.liste(def, "acker")
T.ok(D.waehlen(1, { paket = "mittel", schwerpunkt = "acker", v1 = D.kritName(liste[1]) }, conn), "Startpaket mittel gewaehlt")
monatNr = 1
T.eq(kaufe(100000, { 20, 30 }, { 60 }), nil, "direkt nach dem Paket keine grosse Maschine")
local normal = nil
local plan = {}
for m = 13, 23 do
    plan[m] = function()
        if normal ~= nil then return end
        local x = F.entscheide(1, st, { xml = xmlFuer(100000), preis = 100000, wert = 85000, gebraucht = false }, 30, 60)
        if x.art == "zusage" and not x.ausweg then normal = m end
    end
end
lauf("paket", 24, { verlauf = function() return 25000 end, plan = plan })
T.ok(normal ~= nil, "Startpaket mittel: ab dem 2. Jahr eine normale Finanzierung (100.000 mit 30 %), Monat " .. tostring(normal))

-- ------------------------------------------------------------------ 10 eine Ernte im Jahr gegen gleichmaessige Einnahmen
setup()
local eben = lauf("gleichm", 60, { verlauf = function() return 15000 end })
setup()
local ernte = lauf("eine Ernte", 60, { verlauf = function(m) return (m % 12 == 8) and 180000 or 0 end })
for _, m in ipairs({ 32, 36, 44, 48, 56, 60 }) do
    T.ok(ernte[m].n >= eben[m].n - 2, string.format("eine Ernte im Jahr steht nicht schlechter: M%d %.1f gegen %.1f", m, ernte[m].n, eben[m].n))
end
T.ok(ernte[60].stufe >= eben[60].stufe, "und dieselbe Stufe")

-- ------------------------------------------------------------------ 11 gut anfangen, Raten nicht zahlen, danach sauber
setup()
local z = lauf("zahlt nicht", 72, { verlauf = function(m) if m >= 20 and m <= 26 then return 0 end return saison(m, 25000) end, plan = {
    [3] = function() T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 36, 48 }) ~= nil, "zahlt nicht: Maschine fuer 30.000") end,
    [12] = function() kaufe(60000, { 20, 30, 40, 50 }, { 48 }) end,
    [20] = function() f1.money = -9000 end,
} })
T.ok(tiefste(z, 21, 34) == 0, "zahlt nicht: nach der Kuendigung kritisch")
T.ok(z[72].stufe > tiefste(z, 21, 34), "zahlt nicht: erholt sich mit den Jahren")

-- ------------------------------------------------------------------ 12 Lohnarbeit zaehlt
setup()
lauf("lohn", 24, { verlauf = function() buche(8000, "missionIncome"); return 20000 end })
local h = B.akte.herkunft(1, st)
T.ok(h.auftrag > 0.35 and h.auftrag < 0.45 and h.auftragMonate == 12, "Anteil Lohnarbeit: " .. tostring(h.auftrag))
T.eq(h.entwicklung, "gleich", "Entwicklung")
local lohn = false
for _, x in ipairs(st.bon.saetze) do if x == "hw_bank_akte_lohnarbeit" then lohn = true end end
T.ok(lohn, "Akte: verdient verlaesslich mit Lohnarbeit")
local vorher = B.akte.lage(1, st, Bank.mgr(), HW.month() + 1).umsatz
local konto = f1.money
T.ok(B.sachEinnahme(1, 50000), "Lohn als Fahrzeug vermerkt")
T.eq(f1.money, konto, "ohne Geldbuchung")
local nachher = B.akte.lage(1, st, Bank.mgr(), HW.month() + 1).umsatz
T.eq(nachher, 11 * 20000 + 50000, "zaehlt wie Einnahme aus Auftraegen (letzte zwoelf Monate)")
T.ok(nachher > vorher + 20000, "und hebt den Umsatz: " .. vorher .. " -> " .. nachher)
T.eq(B.sachEinnahme(99, 1000), false, "unbekannter Hof: nichts")
