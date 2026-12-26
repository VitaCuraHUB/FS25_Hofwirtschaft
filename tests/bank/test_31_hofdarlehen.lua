-- DARLEHEN 1.2.0 (AUFTRAG-DARLEHEN.md): ein Darlehen zur Zeit, Aufstocken, Gesamtschulden-Deckel, Zwecke, Eigenanteil,
-- Zweckbindung (6 Monate verbauen, Verkaeufe 12 Monate), feste Betraege, dazu ein Langzeitlauf ueber 8 Spieljahre.
local B, Q, K, mgr, f1, st, conn
local XML = "data/vehicles/test/traktor.xml"
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")

local function bcErgaenzen()
    -- BankCredits Vorfaelligkeitsgebuehr kommt aus den Bank-Einstellungen (wie im Spiel)
    local LS = Stub.BC.LoanService
    local alt = LS.earlyRepayment
    function LS:earlyRepayment(loan, amount)
        Stub.bcPenalty = g_currentMission.bankSettings.earlyRepaymentPenalty
        return alt(self, loan, amount)
    end
end

local function laden(o)
    reloadMod(o or {})
    bcErgaenzen()
    g_currentMission.bankSettings = { earlyRepaymentPenalty = 3.0 }
    g_storeManager.items[XML] = { xmlFilename = XML, price = 200000, name = "Testtraktor", species = "vehicle" }
end

local function sicherheitenBauen()
    g_farmlandManager = { getFarmlands = function() return { [1] = { id = 1, price = 400000 } } end,
        getFarmlandOwner = function() return 1 end }
    g_currentMission.placeableSystem = { placeables = { { ownerFarmId = 1, getSellPrice = function() return 300000 end } } }
end

local function setup(umsatzMonat, stufe, konto)
    laden()
    Stub.start()
    B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
    K = B.hk
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    Bank.kunde(1, umsatzMonat, stufe)
    Bank.ohneGebuehr()
    f1.money = konto or 500000
    sicherheitenBauen()
    conn = Stub.newConnection(1, false)
end

local function aktion(name, args) return AktionMitKauf(1, name, args or {}, conn) end
local function brief(key)
    for _, p in ipairs(st.post or {}) do if type(p.text) == "table" and p.text.key == key then return p end end
    return nil
end
local function offene()
    local liste = {}
    for _, loan in pairs(B.kredite(1, mgr.repository)) do
        if not loan.paidOff then liste[#liste + 1] = loan end
    end
    return liste
end
local function restAlle()
    local s = 0
    for _, loan in ipairs(offene()) do s = s + loan.restAmount end
    return s
end
local function pruefe(zweck, betrag, jahre) return (K.entscheide(1, st, zweck, betrag, jahre * 12)) end
local function hat(r, grund)
    for _, g in ipairs(r.gruende or {}) do if g == grund then return true end end
    return false
end
local function liste(r) return tostring(r.art) .. " " .. tostring(r.betrag) .. " [" .. table.concat(r.gruende or {}, ",") .. "]" end
local function nimm(zweck, betrag, jahre)
    conn.sent = {}
    if not aktion("hk_antrag", { zweck = zweck, betrag = betrag, jahre = jahre }) then return false end
    if st.hkAngebot == nil or st.hkAngebot.betrag ~= betrag then return false end
    return aktion("hk_annehmen")
end
-- Gebaeude oder Land kaufen / verkaufen, wie das Spiel es bucht
local function buche(betrag, statistik)
    f1:changeBalance(betrag, { statistic = statistik })
end
local function monate(n, einnahme)
    for _ = 1, n do
        if einnahme ~= nil and einnahme > 0 then Bank.einnahme(1, einnahme) end
        Stub.nextMonth(1)
    end
end

-- ------------------------------------------------------------------ Reine Regel: Gesamtschulden-Deckel
setup(25000, 2)
do
    local p = B.akte.p()
    T.eq(Q.schuldenDeckel(300000, 2, p), 210000, "solide: 0,7 mal Umsatz")
    T.eq(Q.schuldenDeckel(450000, 3, p), 630000, "gut: 1,4 mal Umsatz")
    T.eq(Q.schuldenDeckel(0, 2, p), p.sockelKreditMax, "ohne Umsatz: der Sockel")
    T.eq(Q.schuldenDeckel(0, 2, p, 50000), 50000, "Gruenderjahr: der Boden")
    T.eq(Q.schuldenDeckel(900000, 0, p), 0, "kritisch: nichts")
    T.eq(Q.schuldenPlatz(450000, 3, 600000, p), 30000, "noch Platz")
    T.eq(Q.schuldenPlatz(450000, 3, 700000, p), 0, "nie negativ")
    T.eq(Q.schuldenPlatz(450000, 3, 600000, p, nil, 80000), 110000, "Ruecklage bei der Bank zaehlt dagegen")
end

-- ------------------------------------------------------------------ Abnahme 1: 300.000 Umsatz, solide
setup(25000, 2)
local r = pruefe(1, 200000, 15)
T.eq(r.art, "zusage", "200.000 fuer Bauen und Land: ja (" .. liste(r) .. ")")
T.eq(r.eigen, 40000, "mit 20 % Eigenanteil")
r = pruefe(1, 500000, 15)
T.ok(r.art ~= "zusage", "500.000: nein (" .. liste(r) .. ")")
T.ok(r.art == "nein" or r.betrag <= 200000, "hoechstens ein kleineres Gegenangebot: " .. liste(r))
T.ok(nimm(1, 200000, 15), "200.000 ausgezahlt")
T.ok(f1.money > 697000 and f1.money <= 700000, "Geld da (abzueglich Gebuehr): " .. f1.money)
T.eq(#offene(), 1, "ein Darlehen")
r = pruefe(1, 300000, 15)
T.eq(r.art, "nein", "zweites Darlehen im selben Jahr: nein")
T.ok(hat(r, "frueh"), "Grund: noch kein Jahr alt (" .. liste(r) .. ")")
T.ok(not aktion("hk_antrag", { zweck = 3, betrag = 25000, jahre = 3 }), "auch Betriebsmittel nicht")
T.eq(#offene(), 1, "bleibt bei einem")

-- ------------------------------------------------------------------ Abnahme 2: 450.000, gut, keine Schulden
setup(37500, 3, 119000)
r = pruefe(1, 600000, 20)
T.ok(r.art ~= "zusage" or r.betrag < 600000, "119.000 selbst reichen nicht fuer 600.000 (" .. liste(r) .. ")")
f1.money = 120000
r = pruefe(1, 600000, 20)
T.eq(r.art, "zusage", "mit 120.000: 600.000 ja (" .. liste(r) .. ")")
T.ok(nimm(1, 600000, 20), "ausgezahlt")
T.ok(f1.money > 715000 and f1.money <= 720000, "Konto: " .. f1.money)
buche(-600000, "constructionCost")
T.eq(K.offen(st.kredite[offene()[1].id].bind), 0, "alles verbaut")
conn.sent = {}
T.ok(not aktion("fz_antrag", { xml = XML, anzahlung = 10, monate = 48 }), "danach keine 200.000er Maschine mehr auf Raten")
local g1 = Bank.grund(conn)
T.eq(g1, "hw_bank_bon_g_schulden", "Grund: Schulden tragen nicht mehr")
T.eq(#(st.fz or {}), 0, "kein Vertrag")
T.ok(not string.find(g_i18n:getText(g1, HW.modName), "Missing", 1, true), "Text vorhanden")
-- ohne das Darlehen ginge dieselbe Maschine
setup(37500, 3, 120000)
T.ok(aktion("fz_antrag", { xml = XML, anzahlung = 10, monate = 48 }), "ohne Darlehen: die Maschine geht")

-- ------------------------------------------------------------------ Abnahme 3: 60.000 Umsatz: hoechstens Gruenderdarlehen
for _, stufe in ipairs({ 2, 3 }) do
    setup(5000, stufe)
    local hoechster = 0
    for _, zweck in ipairs(K.ZWECKE) do
        for _, betrag in ipairs(K.BETRAEGE) do
            for _, jahre in ipairs(K.JAHRE) do
                local x = pruefe(zweck, betrag, jahre)
                if x.art ~= "nein" then hoechster = math.max(hoechster, x.betrag) end
            end
        end
    end
    T.ok(hoechster <= B.akte.p().grHofBoden, "60.000 Umsatz, Stufe " .. stufe .. ": hoechstens 50.000, ist " .. hoechster)
end

-- ------------------------------------------------------------------ Zwecke, Betraege, vorsichtig, Betriebsmittel
setup(37500, 3)
T.eq(table.concat(K.ZWECKE, ","), "1,3", "nur Bauen und Land, Betriebsmittel")
for _, b in ipairs({ 75000, 200000, 300000, 600000 }) do
    local da = false
    for _, x in ipairs(K.BETRAEGE) do if x == b then da = true end end
    T.ok(da, "Betrag in der Liste: " .. b)
end
T.ok(not aktion("hk_antrag", { zweck = 2, betrag = 100000, jahre = 10 }), "Zweck Maschinen ist weg")
r = pruefe(3, 100000, 3)
T.eq(r.art, "zusage", "Betriebsmittel bis ein Viertel des Umsatzes (" .. liste(r) .. ")")
r = pruefe(3, 150000, 3)
T.ok(r.art ~= "zusage", "150.000 Betriebsmittel bei 450.000 Umsatz: nein")
r = pruefe(3, 100000, 10)
T.ok(r.art ~= "zusage" and (r.art == "nein" or r.monate == 36), "Betriebsmittel nur 36 Monate (" .. liste(r) .. ")")
setup(25000, 1)
r = pruefe(1, 50000, 10)
T.ok(r.art ~= "zusage", "vorsichtig: 50.000 nein (" .. liste(r) .. ")")
T.ok(r.art ~= "gegen" or r.betrag < 50000, "und kein Gegenangebot ab 50.000")
r = pruefe(1, 25000, 10)
T.eq(r.art, "zusage", "vorsichtig: ein kleines Darlehen geht (" .. liste(r) .. ")")

-- hoechstens zwei Gruende mit Abhilfe
setup(5000, 2, 0)
for _, betrag in ipairs(K.BETRAEGE) do
    local x = pruefe(1, betrag, 20)
    T.ok(#x.gruende <= 2, "hoechstens zwei Gruende bei " .. betrag)
    for _, g in ipairs(x.gruende) do
        local key = Q.HK_GRUND[g]
        T.ok(key ~= nil and g_i18n.texts["FS25_Hofwirtschaft"][key] ~= nil, "Grund mit Text: " .. tostring(g))
    end
end

-- ------------------------------------------------------------------ Eigenanteil bei ausgezeichnet, Angebot zeigt alles
setup(50000, 4, 30000)
r = pruefe(1, 300000, 20)
T.eq(r.eigen, 30000, "ausgezeichnet: 10 % (" .. liste(r) .. ")")
T.eq(r.art, "zusage", "30.000 reichen")
conn.sent = {}
T.ok(aktion("hk_antrag", { zweck = 1, betrag = 300000, jahre = 20 }), "Antrag")
T.ok(st.hkAngebot.eigen == 30000 and st.hkAngebot.bind == 6 and st.hkAngebot.neu == 300000, "Angebot merkt Eigenanteil und Frist")
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local function menuText()
    local t = {}
    for _, e in ipairs(HW.menu.entries(1, "bank", false)) do
        for _, row in ipairs(e.rows or {}) do t[#t + 1] = tostring(row.c1) .. "|" .. tostring(row.c2) end
        for _, x in ipairs(e.actions or {}) do t[#t + 1] = tostring(x.titel) .. "|" .. tostring(x.folge) end
        t[#t + 1] = tostring(e.titel) .. "|" .. tostring(e.desc)
    end
    return table.concat(t, "\n")
end
local alle = menuText()
T.ok(string.find(alle, "Selbst mitbringen|30000", 1, true) ~= nil or string.find(alle, "Selbst mitbringen|", 1, true) ~= nil, "Zeile Eigenanteil")
T.ok(string.find(alle, "Zweckbindung|in 6 Monaten verbauen", 1, true) ~= nil, "Zeile Zweckbindung")
T.ok(string.find(alle, "Missing", 1, true) == nil and string.find(alle, "hw_", 1, true) == nil, "keine fehlenden Texte")
T.ok(string.find(alle, "%s", 1, true) == nil and string.find(alle, "%d", 1, true) == nil, "keine offenen Platzhalter")
do
    local key, args = Bank.letzte(conn)
    T.eq(key, "hw_bankv_hk_antwort_zusage", "Antwort")
    local text = HW.net.formatNotice(key, args)
    T.ok(string.find(text, "Selbst mitbringen", 1, true) ~= nil and string.find(text, "6 Monaten", 1, true) ~= nil,
        "der Brief nennt Eigenanteil und Zweckbindung vorher: " .. text)
    T.ok(string.find(text, "%s", 1, true) == nil and string.find(text, "%d", 1, true) == nil, "kein offener Platzhalter")
end

-- ------------------------------------------------------------------ Zweckbindung: nicht verbaut wird zurueckgeholt
setup(37500, 3, 100000)
T.ok(nimm(1, 200000, 10), "Darlehen")
local loan = offene()[1]
local kr = st.kredite[loan.id]
T.ok(kr.bind ~= nil and kr.bind.soll == 200000, "Bindung angelegt")
buche(-50000, "fieldPurchase")
buche(-7000, "vehicleRunningCost")
T.eq(K.offen(kr.bind), 150000, "Land zaehlt, anderes nicht")
monate(3, 37500)
T.ok(brief("hw_bankv_hk_bind_erinnerung") == nil, "noch keine Erinnerung")
monate(1, 37500)
T.ok(brief("hw_bankv_hk_bind_erinnerung") ~= nil, "nach 4 Monaten erinnert die Bank")
local vorher = loan.restAmount
monate(1, 37500)
T.ok(loan.restAmount > vorher - 20000, "vor Ablauf nichts zurueck")
vorher = loan.restAmount
local konto = f1.money
monate(1, 0)
T.ok(brief("hw_bankv_hk_bind_zurueck") ~= nil, "Brief: zurueckgeholt")
T.ok(kr.bind.zurueck == 150000, "150.000 zurueck: " .. tostring(kr.bind.zurueck))
T.ok(loan.restAmount <= vorher - 150000 + 1, "Restschuld sinkt")
T.ok(konto - f1.money >= 150000 - 1, "vom Konto")
T.eq(Stub.bcPenalty, 0, "ohne Vorfaelligkeitsgebuehr")
T.eq(g_currentMission.bankSettings.earlyRepaymentPenalty, 3.0, "Einstellung wieder wie vorher")
T.eq(#st.bon.eintraege, 0, "kein Eintrag, das Geld war da")
vorher = loan.restAmount
monate(2, 37500)
T.ok(vorher - loan.restAmount < 10000, "nicht ein zweites Mal")

-- Konto reicht nicht: Eintrag in der Akte; 1.2.0 Nachbesserung: die Bank holt Monat fuer Monat weiter, der Eintrag
-- bleibt offen, bis alles verbaut oder zurueck ist, und verblasst erst dann
setup(37500, 3, 100000)
T.ok(nimm(1, 200000, 10), "Darlehen")
loan = offene()[1]; kr = st.kredite[loan.id]
monate(5, 37500)
f1.money = 20000
monate(1, 0)
T.ok(brief("hw_bankv_hk_bind_anders") ~= nil, "Brief: anders verwendet")
local eintrag = st.bon.eintraege[1]
T.ok(eintrag ~= nil and eintrag.art == "z" and eintrag.gewicht == 15 and eintrag.frist == 12 and eintrag.t == nil, "offener Eintrag in der Akte")
T.ok(loan.restAmount > 0 and f1.money >= 0, "Rest bleibt Darlehen, Konto nicht ins Minus gezogen: " .. f1.money)
local akte = false
B.akte.auffrischen(1)
for _, key in ipairs(st.bon.saetze) do if key == "hw_bankv_akte_zweckbindung" then akte = true end end
T.ok(akte, "Satz in der Akte: Geld anders verwendet")
for _ = 1, 15 do
    f1.money = 0
    Stub.nextMonth(1)
end
T.eq(#st.bon.eintraege, 1, "nur ein Eintrag je Darlehen")
T.ok(st.bon.eintraege[1].t == nil, "auch nach ueber einem Jahr nicht verblasst")
T.ok(not kr.bind.ende and kr.bind.fremd, "die Bindung laeuft weiter")
local offenVorher = K.offen(kr.bind)
monate(1, 37500)
T.ok(K.offen(kr.bind) < offenVorher, "was aufs Konto kommt, holt die Bank")
monate(8, 37500)
T.ok(loan.paidOff, "alles zurueck, das Darlehen ist getilgt")
T.ok(brief("hw_bankv_hk_bind_erledigt") ~= nil, "Brief: erledigt")
T.ok(not kr.bind.fremd, "nicht mehr offen")
monate(13, 37500)
T.eq(#st.bon.eintraege, 0, "verblasst 12 Monate nach dem Ausgleich")

-- Verkauf im ersten Jahr zaehlt zurueck, danach nicht mehr
setup(37500, 3, 100000)
T.ok(nimm(1, 200000, 10), "Darlehen")
loan = offene()[1]; kr = st.kredite[loan.id]
buche(-200000, "constructionCost")
monate(7, 37500)
T.ok(brief("hw_bankv_hk_bind_zurueck") == nil, "verbaut: nichts zurueck")
buche(150000, "soldBuildings")
T.eq(K.offen(kr.bind), 150000, "Verkauf rechnet die Bank dagegen")
monate(1, 0)
T.ok(kr.bind.zurueck == 150000, "zurueckgeholt: " .. tostring(kr.bind.zurueck))
setup(37500, 3, 100000)
T.ok(nimm(1, 200000, 10), "Darlehen")
loan = offene()[1]; kr = st.kredite[loan.id]
buche(-200000, "constructionCost")
monate(12, 37500)
T.ok(kr.bind.ende == true, "nach einem Jahr ist die Bindung vorbei")
buche(150000, "soldBuildings")
monate(1, 0)
T.eq(kr.bind.zurueck, 0, "spaeter Verkauf zaehlt nicht")

-- Kaeufe vor der Auszahlung zaehlen nicht
setup(37500, 3, 600000)
buche(-300000, "constructionCost")
T.ok(nimm(1, 200000, 10), "Darlehen")
T.eq(K.offen(st.kredite[offene()[1].id].bind), 200000, "nur ab Auszahlung")

-- ------------------------------------------------------------------ Aufstocken: nur die Differenz
setup(37500, 3, 300000)
T.ok(nimm(1, 200000, 15), "erstes Darlehen")
loan = offene()[1]
local altId = loan.id
buche(-200000, "constructionCost")
monate(11, 37500)
r = pruefe(1, 400000, 15)
T.ok(r.art == "nein" and hat(r, "frueh"), "nach 11 Monaten noch nicht")
monate(1, 37500)
r = pruefe(1, 400000, 15)
T.eq(r.art, "zusage", "nach 12 Monaten: Aufstocken (" .. liste(r) .. ")")
local rest = math.floor(loan.restAmount + 0.5)
T.eq(r.alt, rest, "das alte wird abgeloest")
T.eq(r.neu, 400000 - rest, "neu nur der Unterschied")
T.eq(r.eigen, math.floor((400000 - rest) * 0.1 + 0.5), "Eigenanteil auf das neue Geld (ab 16 aktiven Monaten schon ausgezeichnet: halber Anteil)")
T.ok(pruefe(1, 200000, 15).art ~= "zusage", "kaum mehr als der Rest: keine Aufstockung")
conn.sent = {}
T.ok(aktion("hk_antrag", { zweck = 1, betrag = 400000, jahre = 15 }), "Antrag")
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
alle = menuText()
T.ok(string.find(alle, "euer altes Darlehen ab|", 1, true) ~= nil and string.find(alle, "Neu aufs Konto|", 1, true) ~= nil, "Angebot sagt, was abgeloest wird")
T.ok(string.find(alle, "Missing", 1, true) == nil and string.find(alle, "%s", 1, true) == nil, "Texte vollstaendig")
local geld, getilgt, gebuehr = f1.money, st.getilgt or 0, st.hkAngebot.gebuehr
T.ok(aktion("hk_annehmen"), "angenommen")
T.ok(math.abs((f1.money - geld) - (400000 - rest - gebuehr)) <= 1, "aufs Konto nur die Differenz: " .. (f1.money - geld))
T.eq(#offene(), 1, "wieder genau ein Darlehen")
T.ok(offene()[1].id ~= altId and offene()[1].amount == 400000, "das neue")
T.ok(st.kredite[altId].fertig and st.kredite[altId].abgeloest, "das alte ist abgeloest")
T.eq(st.getilgt or 0, getilgt, "zaehlt nicht als sauber beendete Finanzierung")
T.eq(st.kredite[offene()[1].id].bind.soll, 400000 - rest, "gebunden ist nur das neue Geld")
monate(1, 37500)
T.eq(st.getilgt or 0, getilgt, "auch am Monatswechsel nicht")

-- Sondertilgung zwischen Angebot und Annahme: Angebot gilt nicht mehr
setup(37500, 3, 300000)
T.ok(nimm(3, 100000, 3), "Betriebsmittel")
loan = offene()[1]
monate(12, 37500)
T.ok(aktion("hk_antrag", { zweck = 1, betrag = 300000, jahre = 15 }), "Aufstocken beantragt")
T.ok(aktion("hk_sonder", { id = loan.id, betrag = 10000 }), "Sondertilgung dazwischen")
T.ok(not aktion("hk_annehmen"), "Angebot gilt nicht mehr")
T.eq(#offene(), 1, "nichts ausgezahlt")

-- alter BankCredit-Kredit zaehlt mit, zwei alte: erst zurueckzahlen
setup(37500, 3)
Bank.kredit(1, 50000, 60, 4)
r = pruefe(1, 100000, 10)
T.ok(r.art ~= "zusage" or r.alt > 0, "ein alter Kredit: nur als Aufstockung (" .. liste(r) .. ")")
Bank.kredit(1, 50000, 60, 4)
r = pruefe(1, 200000, 10)
T.ok(r.art == "nein" and hat(r, "viele"), "zwei Kredite: erst zurueckzahlen (" .. liste(r) .. ")")
-- leere Kreditlinie von frueher zaehlt nicht
setup(37500, 3)
local linie = Bank.kredit(1, 100000, 0, 8.5, 3); linie.restAmount = 0
r = pruefe(1, 100000, 10)
T.eq(r.art, "zusage", "leere Kreditlinie blockiert nicht (" .. liste(r) .. ")")

-- ------------------------------------------------------------------ Speichern und Laden
setup(37500, 3, 100000)
T.ok(nimm(1, 200000, 10), "Darlehen")
buche(-60000, "constructionCost")
loan = offene()[1]
local id = loan.id
Stub.save()
local monatVorher, darlehen, ids = HW.month(), {}, mgr.repository.nextId
for _, l in pairs(mgr.repository:getActive()) do darlehen[#darlehen + 1] = l end
laden({ keepFiles = true })
g_currentMission.environment.currentPeriod = ((monatVorher - 3) % 12) + 1
g_currentMission.environment.currentYear = math.floor((monatVorher - 3) / 12) + 1
local fertig = Mission00.loadMission00Finished
Mission00.loadMission00Finished = function(...)
    fertig(...)
    for _, l in ipairs(darlehen) do g_currentMission.bankManager.repository:add(l) end
    g_currentMission.bankManager.repository.nextId = ids
end
Stub.start()
B, Q, mgr, f1 = HWBank, HWBankBonitaet, Bank.mgr(), Bank.farm(1)
K = B.hk
st = B.hof(1)
conn = Stub.newConnection(1, false)
local bind = st.kredite[id] ~= nil and st.kredite[id].bind or nil
T.ok(bind ~= nil and bind.soll == 200000 and bind.gebaut == 60000, "Bindung geladen")
buche(-40000, "constructionCost")
T.eq(bind ~= nil and K.offen(bind), 100000, "nach dem Laden wird weitergezaehlt")

-- ------------------------------------------------------------------ Langzeitlauf: 8 Spieljahre, der Hof will immer das Maximum
-- Jeden Monat: groesstes Darlehen und eine 200.000er Maschine beantragen. Bei jeder Zusage gilt der Deckel, es gibt nie
-- mehr als ein Darlehen, und kein Geld entsteht oder verschwindet. Umsatz waechst: 5.000 -> 25.000 -> 45.000 -> 70.000.
setup(5000, 2, 80000)
g_storeManager.items[XML].price = 200000
local start, extern = f1.money, 0
f1.booked = {}
local function setzeGeld(neu) extern = extern + (neu - f1.money); f1.money = neu end
local fehler = {}
local function nein(text) if #fehler < 6 then fehler[#fehler + 1] = text end end
local hoechstJahr = {}
for m = 1, 96 do
    local jahr = math.floor((m - 1) / 12) + 1
    local einnahme = ({ 5000, 25000, 25000, 45000, 45000, 70000, 70000, 70000 })[jahr]
    Bank.einnahme(1, einnahme)
    setzeGeld(math.min(f1.money, 250000))       -- der Hof gibt aus, was er ueber 250.000 hat (Ernte, Betrieb)
    local _, l = B.akte.rechne(1, st, mgr, HW.month(), false)
    local b = B.akte.von(1, st)
    -- Darlehen: den groessten zugesagten Betrag nehmen und verbauen
    for i = #K.BETRAEGE, 1, -1 do
        local x = pruefe(1, K.BETRAEGE[i], 15)
        if x.art == "zusage" then
            local deckel = Q.schuldenDeckel(l.umsatz, b.stufe, B.akte.p())
            local geldVorher = f1.money
            if nimm(1, K.BETRAEGE[i], 15) then
                local danach = restAlle()
                for _, f in ipairs(st.fz or {}) do danach = danach + f.rest end
                if danach > deckel + 1 then nein(string.format("Monat %d: Schulden %d ueber dem Deckel %d", m, danach, deckel)) end
                buche(-(f1.money - geldVorher), "constructionCost")
                hoechstJahr[jahr] = math.max(hoechstJahr[jahr] or 0, K.BETRAEGE[i])
            end
            break
        end
    end
    if m % 3 == 0 then
        local _, l2 = B.akte.rechne(1, st, mgr, HW.month(), false)
        local deckel = Q.schuldenDeckel(l2.umsatz, B.akte.von(1, st).stufe, B.akte.p())
        if aktion("fz_antrag", { xml = XML, anzahlung = 30, monate = 60 }) then
            local danach = restAlle()
            for _, f in ipairs(st.fz or {}) do danach = danach + f.rest end
            if danach > deckel + 1 then nein(string.format("Monat %d: Maschine, Schulden %d ueber dem Deckel %d", m, danach, deckel)) end
        end
    end
    if #offene() > 1 then nein("Monat " .. m .. ": mehr als ein Darlehen") end
    Stub.nextMonth(1)
    local gebucht = 0
    for _, x in ipairs(f1.booked) do gebucht = gebucht + x.amount end
    if math.abs(f1.money - (start + extern + gebucht)) > 1 then nein("Monat " .. m .. ": Geld stimmt nicht") end
end
T.eq(table.concat(fehler, " / "), "", "Langzeitlauf: Deckel, ein Darlehen, Geld")
T.ok((hoechstJahr[1] or 0) <= 50000, "Langzeitlauf: im ersten Jahr kein grosses Darlehen: " .. tostring(hoechstJahr[1]))
local spaet = 0
for j = 4, 8 do spaet = math.max(spaet, hoechstJahr[j] or 0) end
T.ok(spaet >= 500000, "Langzeitlauf: wer gut wirtschaftet, bekommt spaeter ein grosses Darlehen: " .. spaet)
T.ok(not T.logHas("wirft"), "Langzeitlauf: kein Haken hat geworfen")
local zeile = {}
for j = 1, 8 do zeile[#zeile + 1] = "J" .. j .. "=" .. tostring(hoechstJahr[j] or 0) end
io.write("Kurve (groesstes neues Darlehen je Jahr): " .. table.concat(zeile, " ") .. "\n")
