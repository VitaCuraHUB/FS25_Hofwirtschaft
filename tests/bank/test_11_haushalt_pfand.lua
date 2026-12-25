-- Bank: Wuensche aus Alex' Test von 0.3.95 (dist/feedback-0.3.95-alex.md), gebaut in 0.3.97:
--   W1 Haushaltsrechnung auch fuer neue Kunden, W3 Zwangsversteigerung bei nicht bezahlten Raten.
local B, R, F, mgr, f1, st
local TRECKER = "data/vehicles/test/trecker.xml"
local KLEIN = "data/vehicles/test/klein.xml"
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, F, mgr, f1 = HWBank, HWBankRegeln, HWBank.finanz, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items = {}
    g_storeManager.items[TRECKER] = { xmlFilename = TRECKER, price = 100000, name = "Trecker", species = "vehicle" }
    g_storeManager.items[KLEIN] = { xmlFilename = KLEIN, price = 12000, name = "Kleingeraet", species = "vehicle" }
    st = B.hof(1)
    Bank.kunde(1, 0, 1)          -- neuer Hof ohne Einnahmen
    Bank.ohneGebuehr()
    f1.money = 1000000
end
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local function aktion(farmId, name, args, conn) return AktionMitKauf(farmId, name, args, conn) end
local function letzte(conn)
    for i = #conn.sent, 1, -1 do if conn.sent[i].className == "HWNoticeEvent" then return conn.sent[i].event end end
end
local function hat(conn, key)
    for _, pk in ipairs(conn.sent) do if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return pk.event end end
    return nil
end

-- ------------------------------------------------------------------ W1: endlos Kleingeraete geht nicht (ab 0.3.99: neue Pruefung)
setup()
local c = Stub.newConnection(1, false)
local n = 0
for i = 1, 30 do
    if aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 12 }, c) then n = n + 1 else break end
end
T.ok(n >= 2 and n < 8, "W1: neuer Hof, Kleingeraete mit 50 % Anzahlung: nach einigen ist Schluss (" .. n .. ")")
T.eq(Bank.grund(c), "hw_bank_bon_g_ausweg", "W1: am Ende sagt die Bank, dass sie schon mehrfach entgegengekommen ist")
-- wer immer das Gegenangebot nimmt, stoesst an die Grenze fuer Hoefe ohne Einnahmen; dann bleibt zweimal das kleine Geschaeft
setup()
c = Stub.newConnection(1, false)
local zugesagt, kleines = 0, 0
for i = 1, 30 do
    local ok = aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 12 }, c)
    if not ok then
        local _, a = Bank.letzte(c)
        if type(a[1]) == "table" and a[1].key == "hw_bank_bon_a_lz" then ok = aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = a[1][1] }, c) end
    end
    if not ok then break end
    zugesagt = zugesagt + 1
    if st.fz[#st.fz].ausweg == 1 then kleines = kleines + 1 end
end
T.ok(zugesagt >= 4 and zugesagt <= 8, "W1: auch mit jedem Gegenangebot ist bald Schluss (" .. zugesagt .. ")")
T.eq(kleines, 2, "W1: am Ende gehen noch genau zwei kleine Geschaefte im Jahr")
T.eq(Bank.grund(c), "hw_bank_bon_g_ausweg", "W1: Grund: die Bank ist schon mehrfach entgegengekommen")
-- der Hof zeigt ordentlich Umsatz: dieselbe Finanzierung geht
setup()
c = Stub.newConnection(1, false)
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24 }, c), "W1: ohne Einnahmen kein Trecker, auch nicht mit 50 %")
Bank.kunde(1, 400000, 2)
T.ok(aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24 }, c), "W1: mit guten Einnahmen geht dieselbe Finanzierung")

-- ------------------------------------------------------------------ Alex' Hof auf der Probe-Kopie nach der Umstellung
-- Hofkredit ueber 500.000 (Rate rund 5.000 im Monat), kaum Einnahmen: nur das kleine Geschaeft (Entscheidung Alex 20.12.2026)
setup()
c = Stub.newConnection(1, false)
Bank.kredit(1, 500000, 120, 4)
Bank.kunde(1, 0, 1)
T.ok(not aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "Hofkredit und keine Einnahmen: mit 30 % Anzahlung nicht")
local key2, args2 = Bank.letzte(c)
T.ok(key2 == "hw_bank_bon_eins" and args2[1].key == "hw_bank_bon_a_ausweg" and args2[1][1] == 50, "die Bank bietet das kleine Geschaeft mit 50 % an")
T.ok(aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 48 }, c), "mit 50 % Anzahlung geht es")
T.eq(st.fz[1].ausweg, 1, "als kleines Geschaeft vermerkt")
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 48 }, c), "ein Trecker fuer 100.000 nicht, auch nicht mit 50 %")
local h1, h2 = Bank.grund(c)
T.ok(h1 == "hw_bank_bon_g_hof" and h2 == "hw_bank_bon_g_ausweg_gross", "Gruende: Hofkredit und kleines Geschaeft zu teuer: " .. tostring(h1) .. ", " .. tostring(h2))
-- der Hof zeigt ordentlich Umsatz: die Tuer geht auf
-- DARLEHEN 1.2.0: mit 500.000 Hofkredit braucht es wegen des Gesamtschulden-Deckels mehr Umsatz (vorher 30.000 im Monat)
Bank.kunde(1, 70000, 2)
T.ok(aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "mit 70.000 Umsatz im Monat geht das Kleingeraet mit 30 %")
T.eq(st.fz[2].ausweg, 0, "als normales Geschaeft")
