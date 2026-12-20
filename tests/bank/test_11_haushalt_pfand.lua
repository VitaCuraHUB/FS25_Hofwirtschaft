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
    st.monate, st.schnitt = 0, 0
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

-- ------------------------------------------------------------------ W1: endlos Kleingeraete geht nicht
setup()
local c = Stub.newConnection(1, false)
local n = 0
for i = 1, 30 do
    if aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 12 }, c) then n = n + 1 else break end
end
T.ok(n >= 2 and n < 8, "W1: neuer Hof, Kleingeraete mit 50 % Anzahlung (voll gedeckt): nach einigen ist Schluss (" .. n .. ")")
T.eq(letzte(c).textKey, "hw_bank_fin_nein_neu_laufzeit", "W1: eigener Text; mit laengerer Laufzeit ginge noch eins")
T.ok(F.raten(1) <= B.euroCfg("B9", "fzRatenNeu"), "W1: die Summe der Raten bleibt unter dem, was die Bank einem neuen Hof zutraut")
local text = g_i18n:getText("hw_bank_fin_nein_neu_raten", HW.modName)
T.ok(string.find(text, "%d") == nil, "W1: der Text nennt keine Zahl: " .. text)
-- die Bank kennt die Einnahmen: Anteil der Einnahmen statt des festen Betrags
setup()
c = Stub.newConnection(1, false)
st.monate, st.schnitt = 6, 4000
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24 }, c), "W1: Einnahmen bekannt und klein: Rate zu hoch")
T.ok(letzte(c).textKey == "hw_bank_fin_nein_laufzeit" or letzte(c).textKey == "hw_bank_fin_nein_raten", "W1: Text nennt die Einnahmen als Grund: " .. letzte(c).textKey)
st.schnitt = 400000
T.ok(aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24 }, c), "W1: mit guten Einnahmen geht dieselbe Finanzierung")
-- Einfuehrungsphase: die Rechnung gilt auch dort (frueher sagte sie immer Ja)
setup()
HW.settings.introStart["B9"] = HW.month()
st.monate, st.schnitt = 6, 400000
T.ok(aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24 }), "Einfuehrung: erste Finanzierung geht")
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24 }), "W1: Einfuehrung: die zweite sprengt die Raten-Grenze fuer neue Kunden")
-- Grenze abgeschaltet
setup()
T.ok(HW.settings.set("B9", "fzRatenNeu", 0), "Einstellung gesetzt")
for i = 1, 6 do aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 12 }) end
T.eq(#st.fz, 6, "W1: fzRatenNeu = 0 schaltet die Grenze fuer neue Kunden ab")

-- ------------------------------------------------------------------ W3: Zwangsversteigerung
local function finanziere()
    setup()
    st.monate, st.schnitt = 6, 400000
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
local restVor, scoreVor = nil, st.score
F.monat(1, st, monat + 4)
restVor = f.rest
T.ok(v.deleted == true, "W3: vierte offene Rate: die Bank holt das Fahrzeug")
T.eq(f.pfand, 2, "W3: versteigert"); T.eq(f.uid, "", "W3: die Finanzierung haengt an keinem Fahrzeug mehr")
T.ok(T.logHas("Fahrzeug versteigert: Wert 80000, Erloes 40000"), "W3: Erloes = halber Verkaufswert (50 % Verlust), steht im Log")
local pf = hat(c, "hw_bank_fin_pfand")
T.ok(pf ~= nil and pf.stufe == "fenster", "W3: Meldung als Fenster mit Erloes und Restschuld")
T.ok(#st.fz == 1 and f.rest > 0, "W3: der Rest bleibt als Schuld")
T.eq(f1.money, 10, "W3: der Erloes geht an die Bank, nicht aufs Konto")
T.ok(st.score < scoreVor, "W3: die Zahlungshistorie leidet")
T.eq(F.ungedeckt(st, monat + 4), f.rest, "W3: die Restschuld ist fuer die Bank ungedeckt")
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
st2.monate, st2.schnitt = 6, 400000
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

-- ------------------------------------------------------------------ Lauf 0.3.97: Hofkredit sperrte jede Finanzierung
-- Alex' Hof: Hofkredit ueber 500.000 (Rate rund 5.000 im Monat) aus dem Startdarlehen, dazu eine kleine Finanzierung.
setup()
c = Stub.newConnection(1, false)
Bank.kredit(1, 500000, 120, 4)
T.ok(B.ratenBestand(1, mgr.repository) > B.euroCfg("B9", "fzRatenNeu"), "Ausgangslage: die Rate des Hofkredits allein liegt ueber der Grenze fuer neue Kunden")
T.ok(aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "0.3.98: neuer Kunde mit Hofkredit bekommt trotzdem eine kleine Finanzierung")
n = 1
for i = 1, 30 do
    if aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 50, monate = 12 }, c) then n = n + 1 else break end
end
T.ok(n >= 2 and n < 9, "endlos Kleingeraete geht weiter nicht (" .. n .. ")")
T.ok(T.logHas("neuer Kunde: nur Finanzierungen"), "das Log sagt, was mitgerechnet wurde")
text = g_i18n:getText("hw_bank_fin_nein_neu_raten", HW.modName)
T.ok(string.find(text, "Fahrzeugfinanzierungen", 1, true) ~= nil and string.find(text, "%d") == nil, "der Text sagt, was mitgerechnet wurde, ohne Zahl")
-- kennt die Bank die Einnahmen, zaehlt der Hofkredit mit - und der Text sagt das
setup()
c = Stub.newConnection(1, false)
Bank.kredit(1, 500000, 120, 4)
st.monate, st.schnitt = 6, 12000
T.ok(not aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "Einnahmen bekannt: Hofkredit-Rate und neue Rate zusammen sind zu viel")
T.ok(T.logHas("Einnahmen bekannt: Hofkredite und Finanzierungen"), "steht im Log")
text = g_i18n:getText(letzte(c).textKey, HW.modName)
T.ok(string.find(text, "Hofkredit", 1, true) ~= nil and string.find(text, "%d") == nil, "der Text nennt Hofkredit und Finanzierungen als mitgerechnet, ohne Zahl: " .. letzte(c).textKey)
st.schnitt = 40000
T.ok(aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "mit genug Einnahmen geht es")
