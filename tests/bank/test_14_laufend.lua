-- Bank: aufsteigen nur mit laufenden Einnahmen (Q.laufend). Nur der Aufstieg wird gebremst, Winter und Monate ohne
-- Spieler ohne Einnahme zaehlen nicht gegen den Hof. Dazu zwei Vergleichslaeufe mit und ohne Regel.
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local B, F, f1, st, conn, p
local function xmlFuer(preis) return "data/vehicles/test/l" .. preis .. ".xml" end
local function setup(an)
    reloadMod({})
    VFS = {}
    Stub.start()
    B, F, f1 = HWBank, HWBank.finanz, Bank.farm(1)
    g_storeManager.items[xmlFuer(30000)] = { xmlFilename = xmlFuer(30000), price = 30000, name = "Maschine", species = "vehicle" }
    f1.money = 100000
    conn = Stub.newConnection(1, false)
    st = B.hof(1)
    F.liste(1)
    HW.settings.on.B4 = true
    B.post.vorwarnung = function() end
    B.post.sprosse = function() end
    HW.settings.set("B6", "bon_laufAn", an)
    p = B.akte.p()
end
-- verlauf(m, kalendermonat) -> Einnahmen des laufenden Monats; liefert je Monatswechsel Stufe, Kalendermonat, Bremse
local function lauf(an, monate, verlauf, raten)
    setup(an)
    local reihe = {}
    for m = 1, monate do
        local kal = HW.monthOfYear()
        local e = verlauf(m, kal)
        if e > 0 then Bank.einnahme(1, e); f1.money = f1.money - e * 0.5 end
        if m == 2 and raten then
            T.ok(AktionMitKauf(1, "fz_antrag", { xml = xmlFuer(30000), anzahlung = 40, monate = 36, cfg = {} }, conn) and #st.fz == 1,
                "Vergleich: Maschine auf Raten")
        end
        Stub.nextMonth(1)
        local b = st.bon
        reihe[m] = { stufe = b.stufe, kal = kal, e = e, bremse = b.bremse, mahn = st.mahn.stufe or 0 }
    end
    return reihe
end
local function tabelle(name, ohne, mit)
    for m = 1, #mit do
        print(string.format("TEST TAB %-10s M%02d Kal %2d Einnahme %6d  ohne %-13s mit %-13s %s", name, m, mit[m].kal, mit[m].e,
            HWBankBonitaet.NOTEN[ohne[m].stufe + 1], HWBankBonitaet.NOTEN[mit[m].stufe + 1], mit[m].bremse or ""))
    end
end
local function erste(r, stufe) for m = 1, #r do if r[m].stufe >= stufe then return m end end return nil end

-- ------------------------------------------------------------------ Werte und reine Funktion
setup(1)
local Q = HWBankBonitaet
local moy = HW.monthOfYear
T.eq(p.laufAn, 1, "Regel ist eingeschaltet"); T.ok(p.laufWinter[12] and p.laufWinter[1] and p.laufWinter[2], "Winter: Dezember bis Februar"); T.eq(moy(8), 8, "Monat 8 = August"); T.eq(moy(24), 12, "Monat 24 = Dezember")
local alle = {}
for m = 1, 60 do alle[m] = true end
T.ok(Q.laufend({ [20] = 3000 }, alle, 21, 1, p, moy), "vorsichtig: ab 3.000")
T.ok(not Q.laufend({ [20] = 2999 }, alle, 21, 1, p, moy), "vorsichtig: darunter nicht")
T.ok(Q.laufend({ [20] = 3000, [19] = 3000 }, alle, 21, 2, p, moy) and not Q.laufend({ [20] = 5999 }, alle, 21, 2, p, moy), "solide: 6.000")
T.ok(Q.laufend({ [20] = 15000 }, alle, 21, 3, p, moy) and not Q.laufend({ [20] = 14999 }, alle, 21, 3, p, moy), "gut: 15.000")
T.ok(Q.laufend({ [20] = 40000 }, alle, 21, 4, p, moy) and not Q.laufend({ [20] = 39999 }, alle, 21, 4, p, moy), "ausgezeichnet: 40.000")
T.ok(not Q.laufend({}, {}, 21, 1, p, moy), "kein zaehlender Monat: nein")
-- Winter mit Einnahme zaehlt (Kalendermonat 1 = Monat 25)
T.ok(Q.laufend({ [25] = 20000 }, alle, 26, 3, p, moy), "Einnahme im Januar zaehlt")

-- ------------------------------------------------------------------ Winter und Abwesenheit helfen nur
-- gute Herbstmonate (Oktober, November), dann Januar und Februar je 5.000: "gut" bleibt am Wechsel erreichbar
local herbst = { [22] = 25000, [23] = 55000, [25] = 5000, [26] = 5000 }
T.ok(Q.laufend(herbst, alle, 27, 3, p, moy), "kleine Wintereinnahmen verzoegern 'gut' nicht")
-- und ein kleiner spaeterer Wintermonat verdraengt keinen grossen frueheren
T.ok(Q.laufend({ [24] = 20000, [25] = 1000, [26] = 1000 }, alle, 27, 3, p, moy), "Dezember bleibt trotz Januar und Februar")
-- Zufall (fest): Wintereinnahme dazugeben macht aus wahr nie falsch
local zahl = 12345
local function wurf(n) zahl = (zahl * 1103 + 12345) % 2147483647; return zahl % n end
local schlechter, wahr = 0, 0
for _ = 1, 4000 do
    local r, g = {}, {}
    local faktor = ({ 1, 3, 8 })[wurf(3) + 1]
    for m = 20, 40 do
        if wurf(2) == 0 then r[m] = wurf(12000) * faktor end
        g[m] = wurf(5) > 0
    end
    local neu, ziel = 33 + wurf(8), 1 + wurf(4)
    local vorher = Q.laufend(r, g, neu, ziel, p, moy)
    local winter = {}
    for m = neu - 12, neu - 1 do
        local k = moy(m)
        if k == 12 or k <= 2 then winter[#winter + 1] = m end
    end
    local m = winter[wurf(#winter) + 1]
    r[m] = (r[m] or 0) + wurf(30000)
    if vorher then
        wahr = wahr + 1
        if not Q.laufend(r, g, neu, ziel, p, moy) then schlechter = schlechter + 1 end
    end
end
T.ok(wahr > 500, "Zufall: genug Faelle mit 'ja' (" .. wahr .. ")")
T.eq(schlechter, 0, "Zufall: Wintereinnahme macht aus ja nie nein")

-- ------------------------------------------------------------------ 1 ein guter Monat im Juni, danach nichts
local juni = function(m, kal) return m == 1 and 80000 or 0 end     -- Start Maerz; der gute Monat liegt vor dem Mindestalter fuer "solide" (4)
local ohne1, mit1 = lauf(0, 12, juni), lauf(1, 12, juni)
T.eq(mit1[1].kal, 3, "Fall 1: der gute Monat ist der Maerz")
T.ok(mit1[12].stufe <= mit1[3].stufe + 1, "Fall 1: hoechstens eine Stufe")
T.eq(mit1[12].stufe, mit1[5].stufe, "Fall 1: ab dem dritten Wechsel keine weitere")
T.ok(ohne1[12].stufe > mit1[12].stufe, "Fall 1: ohne Regel steigt er weiter")
for m = 2, 12 do T.ok(mit1[m].stufe >= mit1[m - 1].stufe or ohne1[m].stufe < ohne1[m - 1].stufe, "Fall 1: die Regel stuft nie zurueck, M" .. m) end

-- ------------------------------------------------------------------ 2 eine Ernte im Jahr (Oktober)
setup(1)
local ernte = { [10] = 90000 }      -- Monat 10 = Oktober
local gespielt = {}
for m = 1, 24 do gespielt[m] = true end
for neu = 11, 15 do
    T.ok(Q.laufend(ernte, gespielt, neu, 4, p, moy), "Fall 2: Aufstieg am Wechsel in Monat " .. neu .. " moeglich")
end
T.ok(not Q.laufend(ernte, gespielt, 16, 1, p, moy), "Fall 2: im April nicht mehr")

-- ------------------------------------------------------------------ 3 laufender Hof, Stufe gut
local function stetig(an)
    setup(an)
    Bank.kunde(1, 20000, 3)
    local r = {}
    for m = 1, 12 do
        Bank.einnahme(1, 20000)
        Stub.nextMonth(1)
        r[m] = { stufe = st.bon.stufe, bremse = st.bon.bremse }
    end
    return r
end
local ohne3, mit3 = stetig(0), stetig(1)
T.eq(mit3[1].stufe, 3, "Fall 3: vor und nach dem Wechsel gleich")
for m = 1, 12 do T.eq(mit3[m].stufe, ohne3[m].stufe, "Fall 3: die Regel aendert nichts, M" .. m) end

-- ------------------------------------------------------------------ 4 drei Monate ohne Spieler
setup(1)
Bank.einnahme(1, 20000)
Stub.nextMonth(1)
g_currentMission.connectionsToPlayer[conn] = nil
st.bon.aktiv = false
Stub.nextMonth(3)
g_currentMission.connectionsToPlayer[conn] = { farmId = 1 }
Stub.nextMonth(1)
local jetzt = HW.month()
T.ok(st.bon.gespielt[jetzt - 2] ~= true and st.bon.gespielt[jetzt - 1] == true, "Fall 4: Monate ohne Spieler sind nicht vermerkt")
T.ok(B.akte.laufend(st, st.bon, jetzt, 3, p), "Fall 4: der naechste gespielte Wechsel sieht den Einnahmemonat noch")

-- ------------------------------------------------------------------ 5 alter Stand ohne die neuen Felder
setup(1)
local alt = B.akte.neu()
alt.gespielt = nil
alt.saat, alt.stufe, alt.alter, alt.zaehler = 33383845, 1, 1, 1
local xml = createXMLFile("t", "alt.xml", "x")
setXMLString(xml, "x#bon", HW.codec.encode(alt))
local geladen = {}
B.akte.load(xml, "x", geladen)
T.ok(geladen.bon.stufe == 1 and geladen.bon.zaehler == 1 and geladen.bon.alter == 1, "Fall 5: beim Laden aendert sich nichts am Stand")
T.ok(geladen.bon.laufAb == nil and next(geladen.bon.gespielt) == nil, "Fall 5: neue Felder leer")
st.bon = geladen.bon
st.einnahmen[HW.month() - 1] = 66750
T.ok(B.akte.laufend(st, st.bon, HW.month(), 2, p), "Fall 5: rechnet ohne Fehler, alte Monate gelten als gespielt")
Stub.nextMonth(1)
T.ok(st.bon.stufe >= 1 and st.bon.laufAb == HW.month(), "Fall 5: Monatslauf laeuft, nicht zurueckgestuft")
setXMLString(xml, "x#bon", HW.codec.encode(st.bon))
local nochmal = {}
B.akte.load(xml, "x", nochmal)
T.eq(nochmal.bon.laufAb, st.bon.laufAb, "Fall 5: laufAb bleibt nach Speichern und Laden")
T.eq(nochmal.bon.gespielt[HW.month() - 1], true, "Fall 5: gespielte Monate auch")

-- ------------------------------------------------------------------ 6 abgeschaltet und Anzeige
setup(0)
Bank.kunde(1, 20000, 2)
Stub.nextMonth(1)
T.eq(Bank.zeile(B.akte.zeilenWeg(st), "hw_bank_weg_laufend"), nil, "Fall 6: ohne Regel keine Zeile")
T.eq(st.bon.bremse, nil, "Fall 6: und keine Bremse")
setup(1)
Bank.kunde(1, 20000, 2)
Stub.nextMonth(3)
local z = Bank.zeile(B.akte.zeilenWeg(st), "hw_bank_weg_laufend")
T.ok(z ~= nil and z.w == "hw_bank_weg_laufend_nein", "Anzeige: zuletzt zu wenig")
T.ok(Bank.zeile(B.akte.zeilenWeg(st), "hw_bank_weg_laufend_hilfe") ~= nil, "Anzeige: mit Hilfesatz")
Bank.einnahme(1, 40000)
Stub.nextMonth(1)
z = Bank.zeile(B.akte.zeilenWeg(st), "hw_bank_weg_laufend")
T.ok(z ~= nil and z.w == "hw_bank_weg_laufend_ja", "Anzeige: ja")
for _, k in ipairs({ "laufend", "laufend_ja", "laufend_nein", "laufend_hilfe" }) do
    T.ok(string.find(g_i18n:getText("hw_bank_weg_" .. k, HW.modName), "Missing", 1, true) == nil, "Text vorhanden: " .. k)
end

-- ------------------------------------------------------------------ Vergleich A: Stillstand nach einem guten Monat
local still = function(m) return m == 1 and 66750 or 0 end
local ohneA, mitA = lauf(0, 15, still, true), lauf(1, 15, still, true)
tabelle("stillstand", ohneA, mitA)
for m = 1, 15 do T.eq(mitA[m].mahn, 0, "Vergleich A: puenktliche Raten, M" .. m) end

-- ------------------------------------------------------------------ Vergleich B: normaler Hof, Winter 5.000
local SOMMER = { 30000, 40000, 20000, 50000, 60000, 35000, 45000, 25000, 55000 }     -- Maerz..November
for _, versatz in ipairs({ 0, 2, 4, 6 }) do
    local hof = function(m, kal)
        if kal == 12 or kal <= 2 then return 5000 end
        return SOMMER[(kal - 3 + versatz) % #SOMMER + 1]
    end
    local ohneB, mitB = lauf(0, 36, hof, true), lauf(1, 36, hof, true)
    if versatz == 0 then tabelle("normal", ohneB, mitB) end
    T.eq(erste(mitB, 3), 10, "Vergleich B: 'gut' ab Monat 10 wie ohne Regel")
    for s = 2, 4 do
        local a, b = erste(ohneB, s), erste(mitB, s)
        print(string.format("TEST TAB normal%d Stufe %d: ohne ab M%s, mit ab M%s", versatz, s, tostring(a), tostring(b)))
        T.ok((a == nil and b == nil) or (a ~= nil and b ~= nil and b <= a + 1), "Vergleich B: Aufstieg auf " .. s .. " hoechstens einen Monat spaeter")
    end
end

-- ------------------------------------------------------------------ Hof, der von Tieren lebt (Pruefer-Fund 26.12.)
do
    local A, Q = HWBank.akte, HWBankBonitaet
    local alt = HWBank.tierHaken
    HWBank.tierHaken = true
    local function hof(vk, kauf)
        local ein = {}
        for m, v in pairs(vk) do ein[m] = v end                 -- BankCredit zaehlt Tierverkaeufe als Einnahme mit
        return { einnahmen = ein, bon = { tierVk = vk, tier = kauf or {} } }
    end
    local st = hof({ [19] = 20000, [20] = 20000 })
    T.eq(A.laufend(st, st.bon, 21, 2, Q.P), true, "Tierverkaeufe zaehlen als laufendes Geld")
    st = hof({ [19] = 20000, [20] = 20000 }, { [18] = 60000 })
    T.eq(A.laufend(st, st.bon, 21, 2, Q.P), false, "erst muss der Tierkauf wieder drin sein")
    st = hof({ [19] = 20000, [20] = 20000 }, { [18] = 25000 })
    T.eq(A.laufend(st, st.bon, 21, 2, Q.P), true, "was ueber den Einkauf hinausgeht, zaehlt")
    st = hof({}, {})
    T.eq(A.laufend(st, st.bon, 21, 2, Q.P), false, "ohne Verkauf nichts")
    HWBank.tierHaken = alt
end
