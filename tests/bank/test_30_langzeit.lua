-- Bank: Bonitaet ueber fuenf Spieljahre (Frage von Alex, 25.12.2026: veraendert sich die Einstufung mit den Betriebsergebnissen,
-- und kommen Maschinen ueber 200.000 auf Raten in Reichweite?). Alles laeuft ueber den echten Monatslauf (Stub.nextMonth ->
-- onBankMonth) und den echten Antrag (fz_antrag), nichts wird an der Akte gesetzt. Vier Hoefe mit verschiedenem Verlauf.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local PREISE = { 30000, 60000, 100000, 150000, 200000, 250000, 300000, 400000, 500000, 750000 }
local B, F, f1, st, conn
local function xmlFuer(preis) return "data/vehicles/test/m" .. preis .. ".xml" end
local function setup()
    reloadMod({})
    Stub.start()
    B, F, f1 = HWBank, HWBank.finanz, Bank.farm(1)
    for _, p in ipairs(PREISE) do g_storeManager.items[xmlFuer(p)] = { xmlFilename = xmlFuer(p), price = p, name = "Maschine " .. p, species = "vehicle" } end
    f1.money = 100000
    conn = Stub.newConnection(1, false)
    st = B.hof(1)
    F.liste(1)
    HW.settings.on.B4 = true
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
-- verlauf(monat) -> Einnahmen; plan[monat] = function() ... end; kosten = Anteil der Einnahmen, der wieder ausgegeben wird
local function lauf(name, monate, verlauf, plan, kosten)
    setup()
    local reihe = {}
    for m = 1, monate do
        local e = verlauf(m)
        if e > 0 then Bank.einnahme(1, e); f1.money = f1.money - e * (kosten or 0.5) end
        if plan[m] ~= nil then plan[m]() end
        Stub.nextMonth(1)
        altern()
        local b = st.bon
        reihe[m] = { stufe = b.stufe, n = b.n, r30 = reichweite(30), konto = f1.money, fz = #(st.fz or {}), mahn = st.mahn ~= nil and st.mahn.stufe or 0, tendenz = b.tendenz }
        if m % 12 == 0 then
            print(string.format("TEST LZ %-10s M%02d Einnahme %6d  %-13s Punkte %5.1f %-6s bis %6d mit <=30%%  Konto %8d  Vertraege %d Mahnstufe %d",
                name, m, e, HWBankBonitaet.NOTEN[b.stufe + 1], b.n, b.tendenz, reihe[m].r30, f1.money, reihe[m].fz, reihe[m].mahn))
        end
    end
    return reihe
end
-- Ernte im Sommer, sonst Auftraege und Tiere: gleiche Jahressumme, ungleich verteilt
local JAHR = { 0.5, 0.5, 0.6, 0.8, 1.6, 2.2, 1.6, 1.2, 1.0, 0.8, 0.6, 0.6 }
local function saison(m, schnitt) return math.floor(schnitt * JAHR[(m - 1) % 12 + 1]) end
local function jahr(m) return math.floor((m - 1) / 12) + 1 end

-- 1. wachsender Hof: kleine Maschine, dann mittlere, dann ueber 200.000
local gross, verkauft, danach
local w = lauf("waechst", 60, function(m) return saison(m, ({ 12000, 20000, 32000, 45000, 60000 })[jahr(m)]) end, {
    [3] = function() T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 24, 36, 48 }) ~= nil, "waechst: Jahr 1, Maschine fuer 30.000 auf Raten") end,
    [16] = function() T.ok(kaufe(60000, { 20, 30, 40, 50 }, { 24, 36, 48 }) ~= nil, "waechst: Jahr 2, Maschine fuer 60.000 auf Raten") end,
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
        verkauft = true
        danach = kaufe(400000, { 10, 20, 30 }, { 60, 72, 84 })
        T.ok(danach ~= nil, "waechst: Jahr 5, Ersatz fuer 400.000 auf Raten")
    end,
})
-- 2. gleichbleibender kleiner Hof
local g = lauf("gleich", 48, function(m) return saison(m, 12000) end, {
    [3] = function() T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 24, 36, 48 }) ~= nil, "gleich: Maschine fuer 30.000") end,
})
-- 3. Hof, dem die Einnahmen wegbrechen
local s = lauf("schrumpft", 60, function(m) return saison(m, ({ 30000, 40000, 40000, 15000, 5000 })[jahr(m)]) end, {
    [3] = function() T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 24, 36, 48 }) ~= nil, "schrumpft: Maschine fuer 30.000") end,
})
-- 4. Hof, der gut anfaengt und dann seine Raten nicht zahlt, danach wieder sauber wirtschaftet
local z = lauf("zahlt nicht", 72, function(m) if m >= 20 and m <= 26 then return 0 end return saison(m, 25000) end, {
    [3] = function() T.ok(kaufe(30000, { 20, 30, 40, 50 }, { 36, 48 }) ~= nil, "zahlt nicht: Maschine fuer 30.000") end,
    [12] = function() kaufe(60000, { 20, 30, 40, 50 }, { 48 }) end,
    [20] = function() f1.money = -9000 end,
}, 0.5)
local function tiefste(r, von, bis) local x = 9 for m = von, bis do x = math.min(x, r[m].stufe) end return x end
T.ok(w[60].stufe > w[3].stufe and w[60].stufe >= 3, "waechst: Einstufung steigt ueber die Jahre auf mindestens gut")
T.ok(w[36].r30 >= 200000 and w[6].r30 < 200000, "waechst: ueber 200.000 erst nach Jahren mit gutem Ergebnis, nicht am Anfang")
T.ok(g[48].r30 < 200000, "gleich: ohne Wachstum keine Maschine ueber 200.000")
-- Stand 1.1.2: sinkende Einnahmen druecken Punkte und Spielraum. Das Wort der Einstufung bleibt hier trotzdem "gut", weil es
-- vor allem am Zahlungsverhalten haengt (Idee I-53 im Hauptrepo: bei stark eingebrochenen Einnahmen eine Stufe tiefer).
T.ok(s[60].n < s[27].n - 5, "schrumpft: sinkende Einnahmen druecken die Punkte")
T.ok(s[60].r30 <= 0.3 * s[36].r30, "schrumpft: und den Spielraum auf hoechstens ein Drittel")
T.ok(tiefste(z, 21, 34) == 0, "zahlt nicht: nach der Kuendigung kritisch")
T.ok(z[72].stufe > tiefste(z, 21, 34), "zahlt nicht: erholt sich mit den Jahren")
