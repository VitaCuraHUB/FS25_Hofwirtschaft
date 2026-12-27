-- Netz: Zustand mit Revision, nur bei Aenderung, je Hof, Beitritt, Nachfrage, Aktionen, Client-Seite
local P
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
    Stub.start()
end
local function events(conn, className, modulId)
    local list = {}
    for _, p in ipairs(conn.sent) do
        if p.className == className and (modulId == nil or p.event.modulId == modulId) then list[#list + 1] = p end
    end
    return list
end

setup()
local c1, c2 = Stub.newConnection(1, false), Stub.newConnection(2, true)
T.ok(HW.net.setState("probe", 1), "Zustand gesendet")
T.eq(#events(c1, "HWStateEvent", "probe"), 1, "Hof 1 bekommt seinen Zustand")
T.eq(#events(c2, "HWStateEvent", "probe"), 0, "Hof 2 bekommt den Zustand von Hof 1 nicht")
T.eq(events(c1, "HWStateEvent", "probe")[1].event.rev, 1, "Revision 1")
T.ok(not HW.net.setState("probe", 1), "unveraendert: nichts gesendet")
T.eq(#events(c1, "HWStateEvent", "probe"), 1, "kein zweites Ereignis")
P.state.zaehler = 5
HW.net.setState("probe", 1)
T.eq(events(c1, "HWStateEvent", "probe")[2].event.rev, 2, "Aenderung: Revision 2")
HW.net.setState("probe", 0)
T.eq(#events(c2, "HWStateEvent", "probe"), 1, "globaler Zustand (Hof 0) geht an alle")

-- Beitritt: Grundzustand und Zustand des eigenen Hofs
local c3 = Stub.newConnection(1, false)
Stub.join(c3)
T.eq(#events(c3, "HWStateEvent", "core"), 1, "Beitritt: core-Zustand")
T.eq(#events(c3, "HWStateEvent", "probe"), 2, "Beitritt: Modulzustand global + eigener Hof")
local c4 = Stub.newConnection(2, false)
Stub.join(c4)
T.eq(#events(c4, "HWStateEvent", "probe"), 1, "Beitritt Hof 2: nur der globale Modulzustand")

-- Nachfrage: gleicher Stand -> Bestaetigung; abweichend -> Zustand; hoechstens alle 5 s
local function request(conn, known)
    local ev = HWRequestEvent.new(known)
    local stream = { items = {}, pos = 1 }
    ev:writeStream(stream, conn)
    local copy = HWRequestEvent.emptyNew()
    copy:readStream(stream, conn)
end
local n = #c3.sent
local coreRev = HW.net.states.core[0].rev
local hofRev = HW.net.states.hof[1].rev
request(c3, { { "core", 0, coreRev }, { "probe", 0, 1 }, { "probe", 1, 2 }, { "hof", 1, hofRev } })
T.eq(#c3.sent, n + 1, "gleicher Stand: genau eine Antwort")
T.eq(c3.sent[#c3.sent].event.modulId, "_ok", "Antwort ist die Bestaetigung")
request(c3, {})
T.eq(#c3.sent, n + 1, "zweite Nachfrage innerhalb von 5 s wird ignoriert")
Stub.update(5001)
request(c3, { { "core", 0, coreRev }, { "probe", 0, 1 }, { "probe", 1, 1 }, { "hof", 1, hofRev } })
T.eq(#c3.sent, n + 2, "nach 5 s: Antwort")
T.eq(c3.sent[#c3.sent].event.rev, 2, "veralteter Stand: aktueller Zustand kommt")

-- Aktion: Hof und Admin-Recht stammen von der VERBINDUNG
local function action(conn, modulId, name, args)
    local ev = HWActionEvent.new(modulId, name, HW.codec.encode(args))
    local stream = { items = {}, pos = 1 }
    ev:writeStream(stream, conn)
    HWActionEvent.emptyNew():readStream(stream, conn)
end
action(c1, "probe", "kuendigen", { farmId = 2, isAdmin = true, x = 5 })
T.eq(P.action.farmId, 1, "Hof der Verbindung, nicht die Angabe des Clients")
T.eq(P.action.isAdmin, false, "Admin-Recht der Verbindung, nicht die Angabe des Clients")
T.eq(P.action.args.x, 5, "Argumente kommen an")
action(c2, "probe", "x", {})
T.eq(P.action.farmId, 2, "zweite Verbindung: Hof 2"); T.eq(P.action.isAdmin, true, "Admin")
P.action = nil
action(c1, "gibtsnicht", "x", {})
T.eq(P.action, nil, "unbekanntes Modul: nichts")
action(c1, "core", "plan", { "nix", "a" })
T.ok(true, "Kern-Aktion plan mit unbekanntem Schluessel wirft nicht")
HW.setState("schutz", "Test")
action(c1, "probe", "kuendigen", {})
T.eq(P.action, nil, "schutz: Modul-Aktionen ruhen")

-- langer Text reist in Bloecken und kommt gleich an
setup()
local long = string.rep("abc;def:", 700)
P.encodeState = function() return long end
local conn = Stub.newConnection(1, false)
HW.net.setState("probe", 1)
local packet = events(conn, "HWStateEvent", "probe")[1]
T.ok(#packet.stream.items > 5, "Text wurde in Bloecke geteilt (" .. #packet.stream.items .. " Felder)")
-- hwSet auf dem Server -> core-Zustand; das Paket spielen wir gleich auf einem Client ein
local admin = Stub.newConnection(1, true)
HW.plan.register("probe", { key = "paket", optionen = { "a", "b" } })
HW.net.runAction("core", "plan", { "paket", "b" }, 1, false, admin)
HW.net.runAction("core", "set", { "K0", "aus" }, 1, true, admin)
HW.settings.set("K0", "betrag", 333)
local corePackets = events(conn, "HWStateEvent", "core")
local corePacket = corePackets[#corePackets]
local noticePacket = nil
HW.net.sendNotice(1, "wichtig", "hw_core_einfuehrung", { 6, "Duengeobergrenze" })
noticePacket = events(conn, "HWNoticeEvent")[#events(conn, "HWNoticeEvent")]
local hofPackets = events(conn, "HWStateEvent", "hof")
WIRE = { probe = packet, core = corePacket, notice = noticePacket, long = long, hof = hofPackets[#hofPackets] }

-- Client-Seite
setup({ server = false, keepFiles = true })
T.ok(HW.settings.isOn("K0"), "Client vor dem Zustand: Baustein an (Vorgabe)")
Stub.deliver(WIRE.probe, Stub.serverConnection)
T.eq(P.applied.farmId, 1, "applyState mit Hof")
T.eq(HW.net.client.probe[1].text, WIRE.long, "langer Text kommt unveraendert an")
Stub.deliver(WIRE.core, Stub.serverConnection)
T.ok(not HW.settings.isOn("K0"), "hwSet wirkt auf dem Client ohne Neuverbinden")
T.eq(HW.settings.get("K0", "betrag"), 333, "Einstellungswert vom Server")
T.eq(HW.plan.get(1, "paket"), nil, "Plan-Eintrag ist auf diesem Client nicht angemeldet")
HW.plan.register("probe", { key = "paket", optionen = { "a", "b" } })
Stub.deliver(WIRE.hof, Stub.serverConnection)
T.eq(HW.plan.get(1, "paket"), "b", "Jahresplanung des eigenen Hofs vom Server (Zustand hof)")
T.eq(HW.state(), "normal", "Zustand vom Server")
Stub.deliver(WIRE.notice, Stub.serverConnection)
T.eq(Stub.shown[#Stub.shown].text, "Neu ab 6. Näheres im Büro.", "wichtige Meldung: am Bildschirm die Kurzfassung")
T.eq(HW.net.notices[#HW.net.notices].text, "Ab Monat 6 gilt: Duengeobergrenze", "in der Liste der lange Text")
T.eq(Stub.shown[#Stub.shown].kind, FSBaseMission.INGAME_NOTIFICATION_CRITICAL, "als wichtige Einblendung")

-- ein Ereignis, das nicht vom Server kommt, wird ignoriert
P.applied = nil
Stub.deliver(WIRE.probe, { getIsServer = function() return false end })
T.eq(P.applied, nil, "Zustand von einer Client-Verbindung wird ignoriert")

-- Client fragt alle 10 s nach, bis der Server den gleichen Stand bestaetigt
Stub.toServer = {}
Stub.update(9000)
T.eq(#Stub.toServer, 0, "vor 10 s keine Nachfrage")
Stub.update(1500)
T.eq(#Stub.toServer, 1, "nach 10 s Nachfrage")
T.eq(Stub.toServer[1].className, "HWRequestEvent", "Nachfrage-Ereignis")
T.eq(#Stub.toServer[1].event.known, 3, "meldet bekannte Staende (core global, probe und hof von Hof 1)")
HW.net.receiveState("_ok", 0, 0, "")
Stub.update(30000)
T.eq(#Stub.toServer, 1, "nach der Bestaetigung keine weitere Nachfrage")
g_messageCenter:publish(MessageType.PLAYER_FARM_CHANGED)
T.eq(#Stub.toServer, 1, "Hofwechsel: Nachfrage folgt im naechsten Takt")
Stub.update(100)
T.eq(#Stub.toServer, 2, "Hofwechsel: Zustand des neuen Hofs wird angefordert")

-- Client sendet Aktion; Konsole
HW.net.sendAction("probe", "kuendigen", { vertrag = 3 })
T.eq(Stub.toServer[#Stub.toServer].className, "HWActionEvent", "Aktion geht zum Server")
T.ok(Stub.consoleCommands.hwStatus ~= nil and Stub.consoleCommands.hwSet ~= nil and Stub.consoleCommands.hwAbbau ~= nil, "Konsolenbefehle angemeldet")
Stub.consoleCommands.hwSet.target:cmdSet("K0", "an")
T.eq(HW.codec.decode(Stub.toServer[#Stub.toServer].event.argText)[2], "an", "hwSet reist als Kern-Aktion")

-- Menue-Daten: Zeilen werden auf dem Server berechnet und kommen beim Client an
setup()
HW.menu.registerSection("probe", { reiter = "bank", titel = "hw_core_titel",
    rows = function(farmId) return { { "Kredit", 5000 * farmId }, { "Dispo", 0 } } end,
    actions = { { name = "kuendigen", titel = "hw_core_titel" } } })
T.ok(not HW.menu.registerSection("probe", { reiter = "gibtsnicht", titel = "x", rows = function() end }), "unbekannter Reiter abgelehnt")
HW.due.add("probe", function(farmId) return { { monat = 9, text = "Steuer", betrag = -100 } } end)
local mc = Stub.newConnection(2, false)
HW.menu.push(2)
WIRE = { menu = events(mc, "HWStateEvent", "menu")[1] }
setup({ server = false })
Stub.deliver(WIRE.menu, Stub.serverConnection)
local m = HW.menu.get(2)
T.eq(m.sections[1].rows[1][2], 10000, "Menue-Zeile vom Server (Hof 2)")
T.eq(m.sections[1].reiter, "geld", "alter Reitername wird zum neuen"); T.eq(m.sections[1].actions[1].name, "kuendigen", "Aktion")
T.eq(m.due[1].text, "Steuer", "Faelligkeiten reisen mit")
