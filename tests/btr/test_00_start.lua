-- Modul btr: Anmeldung, Einstellungen, Bausteine, Texte
reloadMod{}
T.ok(HW.modules.btr ~= nil, "btr ist angemeldet")
T.eq(HW.moduleStatus.btr, "an", "btr ist eingeschaltet")
for _, b in ipairs({ "V1", "V2", "V3", "V4", "V5" }) do T.ok(HW.settings.bausteine[b] == "btr", "Baustein " .. b .. " gehoert btr") end
T.eq(HW.settings.get("V2", "lohnFaktor"), 2.0, "Lohnfaktor Startwert 2,0")
T.eq(HW.settings.get("V4", "inflationProzent"), 2.0, "Inflation Startwert 2 %")
T.eq(HW.settings.get("V5", "skontoProzent"), 3, "Skonto 3 %")
Stub.start()
T.ok(HW.money.kinds.btr_auszahlung ~= nil, "Geld-Art Auszahlung")
T.ok(HW.plan.entries.btr_versicherung ~= nil, "Jahresplanung Versicherung")
T.eq(HW.plan.get(1, "btr_versicherung"), "keine", "Start: keine Versicherung")
T.eq(HW.plan.get(1, "btr_zahlweise"), "monatlich", "Start: monatliche Zahlung")
T.ok(HWBtr.Geld.installed, "Haken auf addMoney gesetzt")
T.ok(not T.logHas("wirft"), "kein Fehler im Log")
local ok, text = HW.call("btr", "selfTest", HW.ctx("btr"))
T.ok(ok, "selfTest laeuft")
local gut, grund = HW.modules.btr.selfTest(HW.ctx("btr"))
T.ok(gut, "selfTest gut: " .. tostring(grund))
