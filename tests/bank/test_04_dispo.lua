-- Bank: geduldeter Ueberzug, Sollzins, Mahnleiter (B3/B7), Dispo auf Antrag - nach Alex' Vorgabe:
-- kein automatischer Dispo; Minus bis ca. 10.000 zu 25 % geduldet; echter Dispo nur auf Antrag.
local B, R, mgr, f1, st, c1
local function setup(o)
    reloadMod(o or {})
    Stub.start()
    B, R, mgr, f1 = HWBank, HWBankRegeln, Bank.mgr(), Bank.farm(1)
    c1 = Stub.newConnection(1, false)
    HW.settings.setOn("B4", false)      -- ohne Guthabenzins, damit die Zahlen ueberschaubar bleiben
    Bank.ohneEinfuehrung()
    Stub.nextMonth(1)
    st = B.farms[1]
end
local function aktion(farmId, name, args) return HW.net.runAction("bank", name, args or {}, farmId, false, nil) end
local function letzte(conn) local w = Bank.wichtig(conn); return w[#w] end

-- ------------------------------------------------------------------ Aktionen: Rechte und G10-Test
setup()
T.ok(not HW.net.runAction("bank", "dispo_antrag", {}, 0, false, nil), "Hof 0 (Zuschauer): abgelehnt")
T.ok(not HW.net.runAction("bank", "gibtsnicht", {}, 1, false, nil), "unbekannte Aktion: abgelehnt")
T.ok(not HW.net.runAction("bank", "test", { "g10" }, 1, false, nil), "Test-Aktion ohne Admin-Recht: abgelehnt")
local geld = f1.money
local ok, text = HW.call("bank", "onAction", 1, "test", { "g10" }, true)
T.ok(ok and string.find(text, "Konto KANN negativ werden", 1, true) ~= nil, "G10-Test: Ergebnis in Worten")
T.eq(f1.money, geld, "G10-Test bucht alles zurueck"); T.ok(T.logHas("G10: vorher"), "G10-Test steht im Log")
ok, text = HW.call("bank", "onAction", 1, "test", { "status" }, true)
T.ok(ok and string.find(text, "Einstufung ", 1, true) ~= nil, "Status-Zeile fuer den Admin")
