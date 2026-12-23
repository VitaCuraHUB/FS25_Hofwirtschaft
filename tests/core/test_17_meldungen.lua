-- Meldungen (pk-01, pk-07, MP-04/07/08/13, pk-08): Sammelmeldung, gespeicherte Liste je Hof, Beitritt,
-- Fenster-Warteschlange, Hofwechsel, geloeschter Hof
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end
local function notices(conn, stufe)
    local list = {}
    for _, p in ipairs(conn.sent) do
        if p.className == "HWNoticeEvent" and (stufe == nil or p.event.stufe == stufe) then list[#list + 1] = p end
    end
    return list
end
local function states(conn, modulId, farmId)
    local list = {}
    for _, p in ipairs(conn.sent) do
        if p.className == "HWStateEvent" and p.event.modulId == modulId and (farmId == nil or p.event.farmId == farmId) then list[#list + 1] = p end
    end
    return list
end
local function args(p) return HW.codec.decode(p.event.argText) end

-- ------------------------------------------------------------------ Sammelmeldung
setup({ extra = {
    onMonth = function(ctx, monat)
        HW.money.book(1, -300, "probe_kosten"); HW.money.book(1, -200, "probe_kosten")
        HW.notify(1, "sammel", "hw_core_einfuehrung", { monat = 27 }, "hw_core_tab_bank")
        HW.sammel(1, "hw_x_leih_zurueck")
        HW.notify(1, "still", "hw_x_still", 1)
    end,
    onBankMonth = function(ctx, monat) HW.sammel(1, "hw_x_mahnung") end,
} })
HW.money.registerKind("probe_kosten", { stat = "vehicleRunningCost" })
local conn, other = Stub.newConnection(1, false), Stub.newConnection(2, false)
T.ok(HW.money.book(1, -7, "probe_kosten") == -7, "Buchung ausserhalb des Monatswechsels")
Stub.nextMonth()
T.eq(#notices(conn, "sammel"), 1, "genau EINE Sammelmeldung je Hof und Monat")
T.eq(#notices(other), 0, "Hof 2: nichts")
local a = args(notices(conn, "sammel")[1])
T.eq(a[1], -500, "Summe nur aus dem Monatswechsel (nicht die Buchung davor)"); T.eq(a[2], 2, "Posten")
T.eq(#a[3], 2, "hoechstens zwei Zeilen"); T.eq(a[3][1].key, "hw_x_mahnung", "Wichtiges steht vorn"); T.ok(a[3][1].rot, "als rot markiert")
T.eq(a[4], 1, "eine weitere Zeile"); T.eq(a[5], 1, "ein stiller neuer Hinweis")
T.eq(#notices(conn, "info"), 4, "alle Zeilen reisen zusaetzlich still in die Liste (3 Sammelzeilen + 1 still)")
local liste = HW.notices(1)
T.eq(#liste, 4, "vier Eintraege gespeichert")
T.eq(liste[1].key, "hw_core_einfuehrung", "aelteste zuerst"); T.eq(liste[1].args[1].monat, 27, "Argumente bleiben Zellen")
T.ok(not liste[1].gelesen, "noch ungelesen")
local paket = notices(conn, "sammel")[1]
Stub.nextMonth()
T.eq(#notices(conn, "sammel"), 2, "naechster Monat: wieder genau eine")

-- Monat ohne irgendetwas: keine Meldung
setup()
local leer = Stub.newConnection(1, false)
Stub.nextMonth()
T.eq(#notices(leer), 0, "nichts passiert: keine Sammelmeldung")

-- Client: Text der Sammelmeldung
setup({ server = false, dedicated = false })
local texte = g_i18n.texts["FS25_Hofwirtschaft"]
texte.hw_x_mahnung, texte.hw_x_leih_zurueck = "Die Bank hat gemahnt", "Die Leihmaschine geht zurück."
Stub.deliver(paket, Stub.serverConnection)
T.eq(Stub.shown[#Stub.shown].text, "Achtung zum Monatswechsel: 500 EUR wurden abgebucht. Die Bank hat gemahnt. Ab Monat Maerz, Jahr 3 gilt: Bank und Verträge. Dazu 1 weiterer Punkt. 1 neuer Hinweis. Mehr unter Hofwirtschaft.", "Text der Sammelmeldung")
T.eq(Stub.shown[#Stub.shown].kind, FSBaseMission.INGAME_NOTIFICATION_CRITICAL, "Achtung: auffaellig")
T.eq((HW.net.formatSammel({ 250, 1, {}, 0, 0 })), "Monatswechsel: 250 EUR wurden gutgeschrieben. Mehr unter Hofwirtschaft.", "nur Geld")

-- ------------------------------------------------------------------ gespeicherte Liste
setup()
T.ok(HW.wichtig(1, "hw_core_abgebaut", "x"), "HW.wichtig")
T.eq(#HW.notices(1), 1, "gespeichert")
HW.notify(1, "fenster", "hw_core_abgebaut", "x")
HW.notify(1, "hinweis", "hw_core_einfuehrung", 3, "a")
HW.wichtig(1, "hw_core_einfuehrung", 3, "a")
T.eq(#HW.notices(1), 2, "notify und wichtig mit gleichem Inhalt: ein Eintrag")
T.ok(HW.notices(1)[1].wichtig and HW.notices(1)[2].wichtig, "als wichtig gemerkt")
HW.notify(1, "hinweis", "hw_core_einfuehrung", 3, "a")
T.eq(#HW.notices(1), 3, "zwei echte Meldungen bleiben zwei")
HW.notifyTo(nil, 1, "fenster", "hw_core_abgebaut", "privat")
T.eq(#HW.notices(1), 3, "persoenliche Antwort wird nicht gespeichert")
HW.notify(0, "hinweis", "hw_core_abgebaut", "alle")
HW.notify(14, "sammel", "hw_core_abgebaut", "zuschauer")
T.eq(#HW.notices(0) + #HW.notices(14), 0, "kein Hof, keine Liste")
for i = 1, 40 do HW.notify(1, "still", "hw_core_probe_wichtig", i) end
local l = HW.notices(1)
T.eq(#l, 30, "hoechstens 30 je Hof")
T.eq(l[1].key, "hw_core_abgebaut", "Routine verdraengt das Wichtige nicht"); T.eq(l[30].args[1], 40, "das Neueste ist da")
HW.noticesGelesen(1)
T.ok(HW.notices(1)[30].gelesen, "gelesen")
Stub.save()
setup({ keepFiles = true })
T.eq(#HW.notices(1), 30, "Liste steht im Spielstand")
T.eq(HW.notices(1)[30].args[1], 40, "mit Argumenten"); T.ok(HW.notices(1)[30].gelesen, "und Lese-Stand")

-- ------------------------------------------------------------------ Beitritt: EINE kurze Meldung
setup()
local c1 = Stub.newConnection(2, false); c1.uid = "anna"
Stub.join(c1)
Stub.update(9000)
T.eq(#notices(c1, "hinweis"), 0, "beim ersten Besuch ohne Meldungen: nichts")
g_currentMission.connectionsToPlayer[c1] = nil                 -- weg
for i = 1, 4 do HW.notify(2, "wichtig", "hw_core_probe_wichtig", i) end
local c2 = Stub.newConnection(2, false); c2.uid = "anna"
Stub.join(c2)
Stub.update(5000)
T.eq(#notices(c2, "hinweis"), 0, "erst wenn das HUD da ist")
Stub.update(4000)
T.eq(#notices(c2, "hinweis"), 1, "genau eine Meldung")
T.eq(notices(c2, "hinweis")[1].event.textKey, "hw_core_seit_besuch", "Seit deinem letzten Besuch")
T.eq(args(notices(c2, "hinweis")[1])[1], 4, "vier Hinweise")
Stub.update(9000)
T.eq(#notices(c2, "hinweis"), 1, "nur einmal")
HW.notify(2, "hinweis", "hw_core_probe_wichtig", 9)            -- live gesehen
g_currentMission.connectionsToPlayer[c2] = nil
local c3 = Stub.newConnection(2, false); c3.uid = "anna"
Stub.join(c3)
Stub.update(9000)
T.eq(#notices(c3, "hinweis"), 0, "live Gesehenes zaehlt nicht noch einmal")
g_currentMission.connectionsToPlayer[c3] = nil
HW.wichtig(2, "hw_core_abgebaut", "y")
Stub.save()
setup({ keepFiles = true })
local c4 = Stub.newConnection(2, false); c4.uid = "anna"
Stub.join(c4)
Stub.update(9000)
T.eq(notices(c4, "hinweis")[1] and notices(c4, "hinweis")[1].event.textKey, "hw_core_seit_besuch1", "Stand je Spieler steht im Spielstand (Einzahl)")

-- ------------------------------------------------------------------ Fenster nacheinander (pk-01)
setup({ server = false, dedicated = false })
InfoDialog.INSTANCE = { isOpen = false }
local gezeigt = {}
InfoDialog.show = function(text) gezeigt[#gezeigt + 1] = text; InfoDialog.INSTANCE.isOpen = true end
local function fenster(i, farmId)
    HW.net.receiveNotice(farmId or 1, "fenster", "hw_core_probe_wichtig", HW.codec.encode({ i }))
end
fenster(1); fenster(2)
T.eq(#gezeigt, 1, "zwei Fenster im selben Moment: nur das erste")
Stub.update(16)
T.eq(#gezeigt, 1, "solange es offen ist, wartet das zweite")
InfoDialog.INSTANCE.isOpen = false
Stub.update(16)
T.eq(#gezeigt, 2, "dann das zweite"); T.ok(string.find(gezeigt[2], "Monat 2", 1, true) ~= nil, "Text unveraendert")
for i = 3, 8 do fenster(i) end
InfoDialog.INSTANCE.isOpen = false
Stub.update(16)
T.eq(#gezeigt, 3, "Stau: ein Sammelfenster")
T.ok(string.find(gezeigt[3], "Monat 3", 1, true) ~= nil and string.find(gezeigt[3], "Monat 5", 1, true) ~= nil, "die ersten drei")
T.ok(string.find(gezeigt[3], "3 weitere Nachrichten", 1, true) ~= nil, "und wie viele in der Liste stehen")
T.eq(#HW.net.windows, 0, "Warteschlange leer")
-- Hofwechsel: Meldungen und wartende Fenster des alten Hofs verschwinden (K11)
Stub.update(16)
fenster(9, 1)
T.eq(#HW.net.windows, 1, "Fenster wartet (das vorige ist offen)")
g_currentMission.ownFarmId = 2
Stub.update(16)
T.eq(#HW.net.windows, 0, "Fenster des alten Hofs verworfen")
T.eq(#HW.net.notices, 0, "Meldungen des alten Hofs weg")

-- ------------------------------------------------------------------ Hofwechsel auf dem Server, Trennung der Hoefe
setup()
HW.plan.register("probe", { key = "paket", optionen = { "a", "b" } })
local w = Stub.newConnection(1, false)
local zwei = Stub.newConnection(2, false)
HW.plan.set(2, "paket", "b")
T.eq(#states(w, "hof", 2), 0, "Plan von Hof 2 geht nicht an Hof 1")
T.eq(#states(zwei, "hof", 2), 1, "sondern an Hof 2")
HW.net.setState("core", 0)
local core = HW.codec.decode(HW.net.states.core[0].text)
T.eq(core.plan, nil, "der gemeinsame Zustand traegt keine Jahresplanung mehr (MP-04)")
local player = g_currentMission.connectionsToPlayer[w]
player.farmId = 2
g_messageCenter:publish(MessageType.PLAYER_FARM_CHANGED, player)
T.eq(#states(w, "hof", 2), 1, "Wechsler bekommt sofort den neuen Hof")
T.ok(#states(w, "menu", 2) >= 1, "und sein Menue")
T.eq(HW.codec.decode(states(w, "hof", 2)[1].event.text).plan.paket, "b", "mit dessen Jahresplanung")

-- ------------------------------------------------------------------ geloeschter Hof (pk-08)
setup()
HW.plan.register("probe", { key = "paket", optionen = { "a", "b" } })
HW.money.registerKind("probe_strafe", { stat = "vehicleRunningCost", leitplanke = "bussgeld" })
local geloescht = {}
P.onFarmDeleted = function(farmId) geloescht[#geloescht + 1] = farmId end
HW.plan.set(2, "paket", "b")
HW.money.book(2, -500, "probe_strafe")
HW.notify(2, "wichtig", "hw_core_abgebaut", "z")
local farm2 = g_farmManager.farmIdToFarm[2]
g_farmManager.farmIdToFarm[2] = nil
T.eq(HW.money.book(2, -100, "probe_strafe"), 0, "fehlender Hof: nicht als gebucht gemeldet")
g_messageCenter:publish(MessageType.FARM_DELETED, 2)
g_farmManager.farmIdToFarm[2] = farm2
T.eq(HW.plan.get(2, "paket"), "a", "Jahresplanung weg")
T.eq(#HW.notices(2), 0, "Meldungen weg")
T.eq(HW.money.fineRest(2), HW.settings.get("core", "bussgeldJahrMax"), "Bussgeld-Deckel beginnt neu")
T.eq(HW.net.states.hof[2], nil, "Netz-Zustand weg")
T.eq(geloescht[1], 2, "Module werden benachrichtigt")
