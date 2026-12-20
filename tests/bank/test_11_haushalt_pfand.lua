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
local function aktion(farmId, name, args, conn) return HW.net.runAction("bank", name, args or {}, farmId, false, conn) end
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
local key, args = Bank.letzte(c)
T.ok(key == "hw_bank_bon_eins" and args[1].key == "hw_bank_bon_a_lz", "W1: die Bank bietet eine laengere Laufzeit an: " .. tostring(args[1] and args[1].key))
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

-- ------------------------------------------------------------------ W3: Zwangsversteigerung
local function finanziere()
    setup()
    Bank.kunde(1, 400000, 4)
    c = Stub.newConnection(1, false)
    T.ok(aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 0, monate = 48 }, c), "Finanzierung laeuft")
    local f = st.fz[1]
    local v = HW.vehicles.find(1, f.uid)
    v.sellPrice = 80000
    f1.money = 10
    return f, v
end
local f, v = finanziere()
local monat = HW.month()
F.monat(1, st, monat + 1)
T.ok(f.offen == 1 and not v.deleted, "W3: eine offene Rate: nichts weiter")
F.monat(1, st, monat + 2)
T.ok(hat(c, "hw_bank_fin_mahnung") ~= nil, "W3: zwei offene Raten: Mahnung")
T.ok(string.find(g_i18n:getText("hw_bank_fin_mahnung", HW.modName), "versteigert", 1, true) ~= nil, "W3: die Mahnung kuendigt die Versteigerung an")
F.monat(1, st, monat + 3)
local warn = hat(c, "hw_bank_fin_sperre")
T.ok(warn ~= nil and warn.stufe == "fenster", "W3: drei offene Raten: letzte Warnung als Fenster")
T.ok(st.sperre == true, "W3: und Kreditsperre"); T.ok(not v.deleted and f.pfand ~= 2, "W3: das Fahrzeug ist noch da")
local restVor = nil
F.monat(1, st, monat + 4)
restVor = f.rest
T.ok(v.deleted == true, "W3: vierte offene Rate: die Bank holt das Fahrzeug")
T.eq(f.pfand, 2, "W3: versteigert"); T.eq(f.uid, "", "W3: die Finanzierung haengt an keinem Fahrzeug mehr")
T.ok(T.logHas("Fahrzeug versteigert: Wert 80000, Erloes 40000"), "W3: Erloes = halber Verkaufswert (50 % Verlust), steht im Log")
local pf = hat(c, "hw_bank_fin_pfand")
T.ok(pf ~= nil and pf.stufe == "fenster", "W3: Meldung als Fenster mit Erloes und Restschuld")
T.ok(#st.fz == 1 and f.rest > 0, "W3: der Rest bleibt als Schuld")
T.eq(f1.money, 10, "W3: der Erloes geht an die Bank, nicht aufs Konto")
T.ok(#st.bon.eintraege == 1 and st.bon.eintraege[1].art == "k" and st.bon.serie == 0, "W3: die Kuendigung steht als Eintrag in der Akte")
B.akte.auffrischen(1)
T.ok(st.bon.stufe <= 1, "W3: aus dem besten Kunden wird sofort ein Fall fuer Vorsicht (Einstufung " .. st.bon.stufe .. ")")
T.eq((HWBankBonitaet.bestand(B.akte.lage(1, st, mgr, HW.month()).vertraege, HWBankBonitaet.P)), f.rest, "W3: die Restschuld ist fuer die Bank ungedeckt")
-- der Rest wird weiter abgezahlt
f1.money = 500000
local rest4 = f.rest
F.monat(1, st, monat + 5)
T.ok(f.rest < rest4 and f.offen == 0, "W3: mit Geld auf dem Konto laufen die Raten auf die Restschuld weiter")
local rows = F.zeilen(1)
local gefunden = false
for _, z in ipairs(rows[1].zeilen) do if z[1] == "hw_bank_fin_z_pfand" then gefunden = true end end
T.ok(gefunden, "W3: die Liste sagt, dass das Fahrzeug versteigert ist")
-- rechtzeitig bezahlt: keine Versteigerung
f, v = finanziere()
monat = HW.month()
F.monat(1, st, monat + 1); F.monat(1, st, monat + 2); F.monat(1, st, monat + 3)
f1.money = 500000
F.monat(1, st, monat + 4)
T.ok(not v.deleted and f.offen == 0 and (f.pfand or 0) == 0, "W3: nach der letzten Warnung bezahlt: das Fahrzeug bleibt")
-- Fahrzeug besetzt: die Bank wartet und holt es, sobald es frei ist
f, v = finanziere()
monat = HW.month()
v.getIsControlled = function() return true end
for i = 1, 4 do F.monat(1, st, monat + i) end
T.ok(not v.deleted and f.pfand == 1, "W3: besetztes Fahrzeug wird nicht weggenommen - die Bank wartet")
T.ok(hat(c, "hw_bank_fin_pfand_wartet") ~= nil, "W3: der Hof bekommt gesagt, was zu tun ist")
local zahl = #c.sent
F.minute()
T.eq(#c.sent, zahl, "W3: die Aufforderung kommt nur einmal")
v.getIsControlled = function() return false end
v.getAttachedImplements = function() return { {} } end
F.minute()
T.ok(not v.deleted, "W3: auch mit angehaengtem Geraet wartet die Bank")
v.getAttachedImplements = function() return {} end
v.getAttacherVehicle = function() return {} end
F.minute()
T.ok(not v.deleted, "W3: und wenn es selbst angehaengt ist")
v.getAttacherVehicle = function() return nil end
F.minute()
T.ok(v.deleted and f.pfand == 2, "W3: frei: jetzt holt die Bank es (jede Minute geprueft)")
-- wartet die Bank und der Hof zahlt doch noch: abgeblasen
f, v = finanziere()
monat = HW.month()
v.getIsControlled = function() return true end
for i = 1, 4 do F.monat(1, st, monat + i) end
f1.money = 500000
F.monat(1, st, monat + 5)
v.getIsControlled = function() return false end
F.minute()
T.ok(not v.deleted and (f.pfand or 0) == 0, "W3: Rate bezahlt, waehrend die Bank wartete: das Fahrzeug bleibt")
-- Fahrzeug nicht mehr vorhanden
f, v = finanziere()
monat = HW.month()
for i = 1, 3 do F.monat(1, st, monat + i) end
for i, x in ipairs(g_currentMission.vehicleSystem.vehicles) do if x == v then table.remove(g_currentMission.vehicleSystem.vehicles, i) break end end
local restWeg = f.rest
F.monat(1, st, monat + 4)
T.ok(hat(c, "hw_bank_fin_pfand_weg") ~= nil and f.pfand == 2, "W3: Fahrzeug nicht mehr da: Meldung, nichts versteigert")
T.ok(f.rest >= restWeg and #st.fz == 1, "W3: die Schuld bleibt voll bestehen")
-- Erloes deckt die Schuld: Finanzierung beendet, Ueberschuss ausgezahlt
f, v = finanziere()
monat = HW.month()
f.rest = 30000
v.sellPrice = 80000
for i = 1, 4 do F.monat(1, st, monat + i) end
T.ok(v.deleted and #st.fz == 0, "W3: Erloes deckt die Restschuld: Finanzierung beendet")
T.ok(f1.money > 10 and hat(c, "hw_bank_fin_pfand_fertig") ~= nil, "W3: der Ueberschuss wird ausgezahlt und gemeldet")
-- zwei Hoefe: nur der saeumige verliert sein Fahrzeug
f, v = finanziere()
local f2, st2 = Bank.farm(2), B.hof(2)
Bank.kunde(2, 400000, 4)
f2.money = 1000000
T.ok(aktion(2, "fz_antrag", { xml = TRECKER, anzahlung = 0, monate = 48 }), "Hof 2 finanziert auch")
local v2 = HW.vehicles.find(2, st2.fz[1].uid)
monat = HW.month()
for i = 1, 4 do F.monat(1, st, monat + i); F.monat(2, st2, monat + i) end
T.ok(v.deleted and not v2.deleted, "W3: mehrere Hoefe: nur das Fahrzeug des saeumigen Hofs wird geholt")
T.ok(st2.fz[1].offen == 0 and not st2.sperre, "W3: der andere Hof bleibt unberuehrt")
-- abgeschaltet
f, v = finanziere()
T.ok(HW.settings.set("B9", "fzPfandRaten", 0), "Einstellung gesetzt")
monat = HW.month()
for i = 1, 6 do F.monat(1, st, monat + i) end
T.ok(not v.deleted and (f.pfand or 0) == 0, "W3: fzPfandRaten = 0: die Bank holt nie ein Fahrzeug")
T.ok(hat(c, "hw_bank_fin_sperre_ohne") ~= nil, "W3: dann droht die Warnung auch keine Versteigerung an")
-- Entfernen scheitert: nichts verrechnet, spaeter noch einmal
f, v = finanziere()
monat = HW.month()
v.delete = function() error("geht nicht") end
for i = 1, 4 do F.monat(1, st, monat + i) end
T.ok(f.pfand == 1 and f.uid ~= "", "W3: laesst sich das Fahrzeug nicht entfernen, bleibt alles, wie es war")
T.ok(T.logHas("liess sich nicht entfernen"), "W3: WARNUNG im Log")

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
T.ok(h1 == "hw_bank_bon_g_hof" and h2 == "hw_bank_bon_g_einnahmen", "Gruende: Hofkredit und Einnahmen: " .. tostring(h1) .. ", " .. tostring(h2))
-- der Hof zeigt ordentlich Umsatz: die Tuer geht auf
Bank.kunde(1, 30000, 2)
T.ok(aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "mit 30.000 Umsatz im Monat geht das Kleingeraet mit 30 %")
T.eq(st.fz[2].ausweg, 0, "als normales Geschaeft")
