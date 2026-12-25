-- Bank: Aenderungen nach Alex' Test von 0.3.94 (dist/feedback-0.3.94-alex.md), gebaut in 0.3.95:
--   F2 Antwort der Bank als Fenster an den Anfrager, F3 Mod-Fahrzeuge und Ablehnung immer mit Grund,
--   W2 Finanzierung von Gebrauchtangeboten, W3 Gesamtrisiko statt "nur eine Finanzierung".
local B, R, F, mgr, f1, st
local TRECKER = "data/vehicles/test/trecker.xml"
local GERAET = "data/vehicles/test/geraet.xml"
local KLEIN = "data/vehicles/test/klein.xml"
local MOD = "S:/server/mods/FS25_Geraet/geraet.xml"
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, F, mgr, f1 = HWBank, HWBankRegeln, HWBank.finanz, Bank.mgr(), Bank.farm(1)
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    g_storeManager.items = {}
    g_storeManager.items[TRECKER] = { xmlFilename = TRECKER, price = 173000, name = "Trecker", species = "vehicle" }
    g_storeManager.items[GERAET] = { xmlFilename = GERAET, price = 20000, name = "Geraet", species = "vehicle" }
    g_storeManager.items[KLEIN] = { xmlFilename = KLEIN, price = 50000, name = "kleiner Trecker", species = "vehicle" }
    g_storeManager.items[MOD] = { xmlFilename = MOD, price = 20000, name = "Mod-Geraet", species = "vehicle" }
    g_currentMission.vehicleSaleSystem.items = {}
    st = B.hof(1)
    -- 1.2.0: hier geht es um den Ablauf (Gegenangebot, zwei Vertraege); den Maschinen-Deckel prueft test_33_kurve.lua
    for i, x in ipairs({ 0, 0.3, 0.7, 1.4, 2.0 }) do HW.settings.set("B6", "bon_maschinenFaktor" .. i, x) end
    Bank.kunde(1, 16000, 2)             -- solider Hof mit kleinem Umsatz: der grosse Trecker ist eine Nummer zu gross
    Bank.ohneGebuehr()
    f1.money = 500000
end
loadFileFn(MOD_ROOT .. "tests/bank/kauf_attrappe.lua")
local function aktion(farmId, name, args, conn) return AktionMitKauf(farmId, name, args, conn) end
local function letzte(conn)
    for i = #conn.sent, 1, -1 do if conn.sent[i].className == "HWNoticeEvent" then return conn.sent[i].event end end
end
local function meldungen(conn)
    local n = 0
    for _, pk in ipairs(conn.sent) do if pk.className == "HWNoticeEvent" then n = n + 1 end end
    return n
end

-- ------------------------------------------------------------------ Antworten der Bank (ab 0.3.99: neue Pruefung)
setup()
local c, kollege = Stub.newConnection(1, false), Stub.newConnection(1, false)
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 30, monate = 48 }, c), "Trecker 173.000 mit 30 %: so nicht")
local key, args = Bank.letzte(c)
T.eq(key, "hw_bank_bon_eins", "die Bank antwortet in ihren Worten")
T.ok(type(args[1]) == "table" and args[1].key == "hw_bank_bon_a_anz" and args[1][1] == 40, "Gegenangebot: mit 40 % Anzahlung")
T.eq(letzte(c).stufe, "fenster", "F2: die Antwort kommt als Fenster")
T.eq(meldungen(kollege), 0, "F2: nur beim Anfrager, nicht bei den anderen im Hof")
T.ok(T.logHas("-> gegen"), "die Entscheidung steht im Server-Log"); T.ok(T.logHas("Verkaufswert 147050 (85 % vom Preis, Quelle Annahme)"), "samt Verkaufswert (Messwert)")
T.ok(aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 40, monate = 48 }, c), "mit dem Gegenangebot: angenommen")
T.eq(letzte(c).textKey, "hw_bankv_fz_vertrag", "Vertrag"); T.eq(letzte(c).stufe, "hinweis", "kein zweites Fenster nach der Zusage")
T.eq(f1.money, 500000 - 69200, "nur die Anzahlung ist weg")
T.ok(T.logHas("Messwert: Verkaufswert des gelieferten Fahrzeugs"), "nach der Lieferung steht der echte Verkaufswert im Log")
T.ok(aktion(1, "fz_antrag", { xml = GERAET, anzahlung = 30, monate = 48 }, c), "dazu ein Geraet fuer 20.000 mit 30 %: geht durch")
T.eq(#st.fz, 2, "zwei Finanzierungen laufen")
T.ok(not aktion(1, "fz_antrag", { xml = KLEIN, anzahlung = 30, monate = 48 }, c), "ein weiterer Trecker fuer 50.000: abgelehnt")
local g1, g2 = Bank.grund(c)
-- DARLEHEN 1.2.0: zuerst greift der Gesamtschulden-Deckel (zwei Vertraege, dazu 35.000 sind fuer 192.000 Umsatz zu viel)
T.eq(g1, "hw_bank_bon_g_schulden", "Grund: die Schulden sind fuer den Umsatz ausgereizt")      -- eigener Text fuer Maschinen, mit Betrag
T.ok(T.logHas("-> nein"), "steht im Server-Log")
T.eq(#st.fz, 2, "nichts angelegt"); T.eq(f1.money, 500000 - 69200 - 6000, "nichts abgebucht")
-- kein Text der Bank nennt eine Zahl ihrer Regeln
for _, g in ipairs({ "sperre", "min", "max", "hof", "raten", "gross", "einnahmen", "kritisch", "ausweg" }) do
    local text = g_i18n:getText("hw_bank_bon_g_" .. g, HW.modName)
    T.ok(string.find(text, "Missing", 1, true) == nil and #text > 40 and string.find(text, "%d") == nil, "Grund ohne Zahl: " .. g)
end
-- jeder mit Kaufrecht darf finanzieren; im Vertrag steht, wer abgeschlossen hat
g_currentMission.userManager = g_currentMission.userManager or {}
local userAlt = g_currentMission.userManager.getUserByConnection
g_currentMission.userManager.getUserByConnection = function(_, conn)
    if conn == kollege then return { getNickname = function() return "Kollege" end, getUniqueUserId = function() return "u-2" end, getIsMasterUser = function() return false end } end
    return userAlt ~= nil and userAlt(g_currentMission.userManager, conn) or nil
end
T.ok(aktion(1, "fz_antrag", { xml = MOD, anzahlung = 50, monate = 24 }, kollege), "ein Mitglied mit Kaufrecht finanziert")
T.eq(st.fz[3].wer, "Kollege", "der Vertrag nennt den Unterzeichner"); T.eq(st.fz[3].werId, "u-2", "mit fester Kennung")
T.ok(T.logHas("abgeschlossen von 'Kollege'"), "steht im Log")
local hatWer = false
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
for _, e in ipairs(HW.menu.entries(1, "bank", false)) do
    for _, row in ipairs(e.rows or {}) do if row.c1 == "Abgeschlossen von" and row.c2 == "Kollege" then hatWer = true end end
end
T.ok(hatWer, "und er steht in der Liste der Finanzierungen")
g_currentMission.userManager.getUserByConnection = userAlt

-- ------------------------------------------------------------------ F3: Mod-Fahrzeuge, Gruende
setup()
c = Stub.newConnection(1, false)
T.ok(aktion(1, "fz_antrag", { xml = "$moddir$FS25_Geraet/geraet.xml", anzahlung = 30, monate = 24 }, c), "F3: Mod-Fahrzeug in der Netz-Schreibweise: gefunden")
T.eq(st.fz[1].xml, MOD, "gespeichert wird der Pfad des Servers")
T.ok(aktion(1, "fz_antrag", { xml = "C:/Users/Alex/Documents/My Games/FarmingSimulator2025/mods/FS25_Geraet/geraet.xml", anzahlung = 50, monate = 24 }, c),
    "F3: Mod-Fahrzeug mit dem Ordner des Spieler-PCs: ueber Mod-Ordner und Datei gefunden")
T.eq(HW.vehicles.netFilename("C:/x/mods/FS25_Geraet/geraet.xml"), "$moddir$FS25_Geraet/geraet.xml", "der Spieler-PC schickt die Netz-Schreibweise")
T.ok(not aktion(1, "fz_antrag", { xml = "$moddir$FS25_Fehlt/x.xml", anzahlung = 30, monate = 24 }, c), "F3: Fahrzeug, das der Server nicht hat: abgelehnt")
T.eq(letzte(c).textKey, "hw_bank_fin_unbekannt", "F3: mit eigenem Grund statt 'konnte nicht bearbeitet werden'")
T.ok(T.logHas("im Laden des Servers nicht gefunden: $moddir$FS25_Fehlt/x.xml"), "F3: der Pfad steht im Log")
-- ein Fehler im Antrag selbst: Meldung statt Schweigen
local orig = F.antragIntern
F.antragIntern = function() error("kaputt") end
T.ok(not aktion(1, "fz_antrag", { xml = GERAET, anzahlung = 30, monate = 24 }, c), "Antrag wirft: abgelehnt")
T.eq(letzte(c).textKey, "hw_bank_fin_fehler", "der Spieler bekommt eine Antwort"); T.ok(T.logHas("Finanzierungsantrag wirft"), "WARNUNG im Log")
F.antragIntern = orig
-- jede Ablehnung hat einen Text, der sagt, was los ist
for _, key in ipairs({ "hw_bank_bon_z_kulanz", "hw_bank_bon_z_ausweg", "hw_bank_bon_a_ausweg",
    "hw_bank_fin_unbekannt", "hw_bank_fin_angebot_weg", "hw_bank_fin_geaendert", "hw_bank_fin_fehler" }) do
    local t = g_i18n:getText(key, HW.modName)
    T.ok(string.find(t, "Missing", 1, true) == nil and #t > 40, "Text vorhanden: " .. key)
end

-- ------------------------------------------------------------------ W2: Gebrauchtangebot finanzieren
setup()
c = Stub.newConnection(1, false)
-- wie im Spiel: configurations = Name -> Nummer, boughtConfigurations = Name -> { Nummer = gekauft }
local angebot = { id = 3, xmlFilename = TRECKER, price = 60000, configurations = { motor = 2 }, boughtConfigurations = { motor = { [2] = true } }, age = 24, damage = 0.3, wear = 0.4,
    operatingTime = 7200000, isGenerated = true }
local anderes = { id = 4, xmlFilename = TRECKER, price = 80000, boughtConfigurations = {}, age = 5, damage = 0, wear = 0, operatingTime = 100 }
g_currentMission.vehicleSaleSystem.items = { anderes, angebot }
-- Rate und Zins, wie die Bank sie fuer diesen Hof rechnet (Verkaufswert ohne Spiel: 80 % vom Preis)
local function rechne(preis, pct, monate, gebraucht)
    local Q, betrag = HWBankBonitaet, preis * (1 - pct / 100)
    local zins = Q.zins(B.basisZins(mgr), st.bon.stufe, Q.sicherheit(preis * 0.85, Q.P) / betrag, gebraucht, monate, Q.P)
    return { zins = zins, rate = Q.rate(betrag, zins, monate) }
end
local neu = rechne(60000, 30, 24, false)
local gebr = rechne(60000, 30, 24, true)
T.eq(gebr.zins, neu.zins + 1, "W2: Gebrauchte kosten etwas mehr Zins")
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 30, monate = 24, preis = 60000, rate = neu.rate, sale = { id = 3, preis = 60000, op = 7200000 } }, c),
    "W2: Rate mit dem Neuwagen-Zins gezeigt: abgelehnt (Angebot weicht ab)")
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 30, monate = 24, preis = 55000, rate = gebr.rate, sale = { id = 3, preis = 55000, op = 7200000 } }, c),
    "W2: der Spieler-PC nennt einen anderen Preis als das Angebot des Servers: abgelehnt")
T.eq(letzte(c).textKey, "hw_bank_fin_angebot_weg", "W2: Grund: Angebot gibt es so nicht (mehr)")
T.ok(not aktion(1, "fz_antrag", { xml = GERAET, anzahlung = 30, monate = 24, sale = { id = 3, preis = 60000 } }, c), "W2: Angebot gehoert zu einem anderen Fahrzeug: abgelehnt")
T.eq(#(st.fz or {}), 0, "bis hier nichts angelegt"); T.eq(f1.money, 500000, "und nichts gebucht")
T.ok(aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 30, monate = 24, preis = 60000, rate = gebr.rate, sale = { id = 3, preis = 60000, op = 7200000 } }, c),
    "W2: Gebrauchtangebot mit 30 %: angenommen")
local f = st.fz[1]
T.eq(f.preis, 60000, "W2: finanziert wird der Preis des Angebots, nicht der Neupreis (Durchsicht S1)")
T.eq(f.anzahlung, 18000, "Anzahlung vom Angebotspreis"); T.eq(f1.money, 500000 - 18000, "abgebucht: nur die Anzahlung (Kauf und Gutschrift der Bank)")
T.eq(f.zins100, math.floor(gebr.zins * 100 + 0.5), "mit dem Zins fuer Gebrauchte")
T.ok(HW.vehicles.find(1, f.uid) ~= nil, "Fahrzeug steht da")
T.eq(#g_currentMission.vehicleSaleSystem.items, 1, "W2: das Angebot ist aus der Liste des Haendlers"); T.eq(g_currentMission.vehicleSaleSystem.items[1], anderes, "das andere bleibt")
T.ok(T.logHas("(gebraucht)"), "steht im Log")
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 30, monate = 24, preis = 60000, rate = gebr.rate, sale = { id = 3, preis = 60000, op = 7200000 } }, c),
    "W2: dasselbe Angebot ein zweites Mal: gibt es nicht mehr")
T.eq(letzte(c).textKey, "hw_bank_fin_angebot_weg", "mit Grund")
-- Angebote ohne Nummer (andere Spielversion): ueber Preis und Betriebsstunden
anderes.id = nil
T.ok(HW.vehicles.findSale(g_storeManager.items[TRECKER], { preis = 80000, op = 100 }) == anderes, "ohne Nummer: Preis und Stunden reichen")
T.ok(HW.vehicles.findSale(g_storeManager.items[TRECKER], { preis = 80000, op = 999999 }) == nil, "andere Stunden: nicht dasselbe Angebot")
-- ServerRules sperrt den Kauf: auch gebraucht nicht
_G.FS25_ServerRules = { ServerRulesRoles = { getRoleOfFarm = function() return "x" end, canBuy = function() return false end, getMode = function() return "block" end } }
T.ok(not aktion(1, "fz_antrag", { xml = TRECKER, anzahlung = 50, monate = 24, sale = { preis = 80000, op = 100 } }, c), "W2: Kaufsperre der Serverregeln gilt auch gebraucht")
T.eq(letzte(c).textKey, "hw_bank_fin_regeln", "mit Grund")
_G.FS25_ServerRules = nil

-- ------------------------------------------------------------------ F2: Fenster auf dem Spieler-PC
setup({ server = false, dedicated = false })
Stub.info, Stub.infos = nil, 0
HW.net.receiveNotice(1, "fenster", "hw_bank_bon_eins", HW.codec.encode({ { key = "hw_bank_bon_zwei", { key = "hw_bank_bon_g_raten", "hw_bank_bon_knapp" }, { key = "hw_bank_bon_g_hof", "hw_bank_bon_knapp" } } }))
T.ok(Stub.info ~= nil and string.find(Stub.info, "laufenden Finanzierungen füllen den Spielraum", 1, true) ~= nil and string.find(Stub.info, "Hofdarlehen lastet", 1, true) ~= nil, "F2: die Antwort der Bank kommt als Fenster mit OK")
local zeile = HW.net.receiveNotice(1, "hinweis", "hw_bankv_fz_vertrag", HW.codec.encode({ "Trecker", { geld = 1211 }, 48 }))
T.ok(string.find(zeile, "Trecker", 1, true) ~= nil and string.find(zeile, "1211", 1, true) ~= nil and string.find(zeile, "48 Monate", 1, true) ~= nil,
    "Vertrag: Fahrzeug, Rate und Laufzeit: " .. tostring(zeile))
