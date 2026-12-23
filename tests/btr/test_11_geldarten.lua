-- Abgeschaltetes Modul Betrieb: dieselben Finanz-Statistiken wie auf dem Spieler-PC, der die Einstellung nicht kennt
reloadMod{}
Stub.start()
HW.settings.setModule("btr", false)
reloadMod{ keepFiles = true }
Stub.start()
T.eq(HW.isModuleOn("btr"), false, "Server: Modul aus")
T.ok(HW.money.ownStats.hwBtrPayout ~= nil and HW.money.ownStats.hwBtrDamage ~= nil, "Statistiken trotzdem angemeldet")
T.ok(FinanceStats.statNameToIndex.hwBtrPayout ~= nil, "in FinanceStats eingetragen")
