-- Menue-Zeilen (Server), Zustand zum Client, Marken in RedTapes Liste (Client), Faelligkeiten
local function setup(o)
    o = o or {}
    o.rl = true
    reloadMod(o)
end

-- ---- Server: Abschnitt im Reiter "Mein Hof", Zeilen je Hof
setup()
Stub.rl.addStall(1, 6)
Stub.rl.addAcker(1, 3, 40, { [5] = "WHEAT" }, { "WHEAT", "WHEAT" })
Stub.start()
Stub.rl.keineEinfuehrung()
local sections = HW.menu.collect(1)
local mine
for _, s in ipairs(sections) do if s.modul == "rl" then mine = s end end
T.ok(mine ~= nil, "Menue-Abschnitt von rl ist da")
T.eq(mine.reiter, "hof", "Reiter Mein Hof")
T.eq(#mine.rows, 14, "14 Zeilen im Abschnitt")
local first = mine.rows[1]
for _, f in ipairs({ "nr", "name", "status", "warum", "ausloeser", "naechste", "droht", "drohtPunkte", "schonBis" }) do
    T.ok(first[f] ~= nil, "Zeile hat das Feld " .. f)
end
-- die Zeilen muessen ueber den Codec reisen (nur Zahlen, Texte, Wahrheitswerte, Listen)
local rt = HW.codec.decode(HW.codec.encode(mine.rows))
T.eq(#rt, 14, "Zeilen kommen nach Encode/Decode vollstaendig an")
T.eq(rt[3].status, mine.rows[3].status, "Status bleibt")
T.eq(rt[3].warum[1], mine.rows[3].warum[1], "Warum-Text-Liste bleibt")
T.eq(rt[3].warum[2], 6, "Warum-Argumente bleiben")

-- Zustand "rl" zum Client
local conn = Stub.newConnection(1, false)
Stub.join(conn)
local packet
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "rl" then packet = p end
end
T.ok(packet ~= nil, "Beitritt: Zustand rl wird gesendet")
local menuPacket
for _, p in ipairs(conn.sent) do
    if p.className == "HWStateEvent" and p.event.modulId == "menu" then menuPacket = p end
end
T.ok(menuPacket ~= nil, "Beitritt: Menue-Zustand wird gesendet")
WIRE = { rl = packet, menu = menuPacket }

-- ---- Client
setup({ server = false, keepFiles = true })
Stub.rl.keineEinfuehrung = Stub.rl.keineEinfuehrung
Stub.start()
Stub.deliver(WIRE.rl, Stub.serverConnection)
local daten = HW.rl.client[1]
T.ok(daten ~= nil and daten.rows ~= nil, "Client: Zustand rl angekommen")
T.eq(daten.rows[3].nr, 3, "Client: Zeile fuer Richtlinie 3")
T.eq(daten.rows[1002].nr, 11, "Client: Zeile fuer eigene Richtlinie R2 (ID 1002)")
T.eq(daten.rows[3].status, "aktiv", "Client: Status aktiv")
local t = HW.rl.zeileText(daten.rows[3], daten.monat)
T.ok(string.find(t.warum, "Tiere: 6,", 1, true) ~= nil, "Client: Warum nennt die Tiere: " .. t.warum)
T.ok(t.naechste ~= "" and t.droht ~= "" and t.stand ~= "" and t.status ~= "", "Client: alle Spalten haben Text")
Stub.deliver(WIRE.menu, Stub.serverConnection)
T.ok(HW.menu.get(1) ~= nil, "Client: Menue-Daten da")

-- Marken in RedTapes Liste: Haken sind gesetzt, Name bekommt den Status
T.ok(HW.rl.clientHaken == true, "Client: Haken auf RedTapes Liste und Detailfeld gesetzt")
local renderer = Stub.RT.RTActivePoliciesRenderer
local setTo
local cell = { getAttribute = function(_, name) return { setText = function(_, text) setTo = text end } end }
local policy = Stub.RT.RTPolicy.new(3)
local inst = setmetatable({ data = { policy } }, { __index = renderer })
renderer.populateCellForItemInSection(inst, nil, 1, 1, cell)
T.eq(setTo, "(+) RT-Name 3", "Liste: kurze Marke VOR dem Namen (der lange Status wurde im Spiel abgeschnitten)")
local pol1002 = Stub.RT.RTPolicy.new(1002)
inst = setmetatable({ data = { pol1002 } }, { __index = renderer })
setTo = nil
renderer.populateCellForItemInSection(inst, nil, 1, 1, cell)
T.ok(setTo ~= nil and string.find(setTo, "D\195\188ngeobergrenze", 1, true) ~= nil, "Liste: eigene Richtlinie mit Namen: " .. tostring(setTo))
-- Detailfeld
local desc
local menu = { activePoliciesTable = { selectedIndex = 1 }, activePoliciesRenderer = { data = { policy } },
    selectedPolicyDescription = { setText = function(_, text) desc = text end } }
Stub.RT.MenuRedTape.displaySelectedPolicy(menu)
T.ok(desc ~= nil and string.find(desc, "Warum:", 1, true) ~= nil and string.find(desc, "Droht:", 1, true) ~= nil, "Detailfeld nennt Warum und Droht")
T.ok(string.find(desc, "N\195\164chste Pr\195\188fung:", 1, true) ~= nil, "Detailfeld nennt die naechste Pruefung")
T.ok(string.find(desc, "Stand:", 1, true) ~= nil, "Detailfeld nennt den Stand")
T.ok(string.find(desc, "Status:", 1, true) ~= nil and string.find(desc, "Ausl", 1, true) ~= nil, "Detailfeld nennt Status und Ausloeser")
-- Fehler im Haken: Original-Text bleibt, kein Absturz
local ok = pcall(Stub.RT.MenuRedTape.displaySelectedPolicy, { activePoliciesTable = { selectedIndex = 1 }, activePoliciesRenderer = { data = { policy } },
    selectedPolicyDescription = { setText = function() end } })
T.ok(ok, "Detailfeld: kein Absturz ohne Zustand")
HW.rl.client[1] = nil
setTo = nil
ok = pcall(renderer.populateCellForItemInSection, setmetatable({ data = { policy } }, { __index = renderer }), nil, 1, 1, cell)
T.ok(ok, "Liste: kein Absturz ohne Zustand vom Server")
T.eq(setTo, policy:getName(), "Liste: ohne Zustand bleibt der Name von RedTape")

-- ---- Faelligkeiten (B12)
setup()
Stub.rl.addAcker(1, 3, 40, {}, {})
Stub.rl.addFahrzeug(1, "uid-a", "Traktor", 100000, 0.1)
Stub.start()
Stub.rl.keineEinfuehrung()
local due = HW.due.collect(1)
local keys = {}
for _, d in ipairs(due) do keys[#keys + 1] = d.monat .. ":" .. d.text end
T.eq(#due, 4, "Faelligkeiten: R2, R3, R4, R6 (" .. table.concat(keys, "; ") .. ")")
T.eq(due[1].monat, 7, "Faelligkeiten sortiert: Juli zuerst")
T.eq(HW.due.collect(2)[1], nil, "Hof ohne Acker und Fahrzeuge hat keine Faelligkeit")
local echt = HW.rl.zeilenFuer
local n = HW.month() + 1
local zeile = { name = "hw_rl_r4_name", status = "achtung", drohtPunkte = -20, droht = 0 }
HW.rl.zeilenFuer = function() return { zeile } end
local function markiert()
    local rows = { { monat = n, text = HW.rl.t("hw_rl_due_r4") }, { monat = n + 1, text = HW.rl.t("hw_rl_due_r4") } }
    HW.rl.offenMarkieren(1, rows, n - 1)
    T.eq(rows[2].offen, nil, "spaetere Pruefung: nichts")
    return rows[1].offen
end
T.ok(markiert() ~= nil, "Pruefung beim naechsten Wechsel und Verstoss: offen")
zeile.drohtPunkte = 0
T.eq(markiert(), nil, "nur nahe an der Grenze: nichts")
zeile.drohtPunkte, zeile.hinweis = -20, true
T.eq(markiert(), nil, "Schonfrist: nichts")
HW.rl.zeilenFuer = echt

-- ---- Baustein aus: Leerlauf, IDs bleiben
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.start()
Stub.rl.keineEinfuehrung()
HW.settings.setOn("R2", false)
T.eq(Stub.RT.RTPolicies[1002].probability, 0, "R2 aus: Wahrscheinlichkeit 0")
T.eq(Stub.RT.RTPolicies[1003].probability, 0.5, "R3 weiter an")
T.eq(Stub.RT.RTPolicySystem.DESIRED_POLICY_COUNT, 13, "R2 aus: Sollzahl 13")
local rows = HW.rl.zeilenFuer(1)
local z2
for _, r in ipairs(rows) do if r.nr == 11 then z2 = r end end
T.eq(z2.status, "aus", "R2 aus: Zeile zeigt abgeschaltet")
T.eq(HW.rl.text(z2.warum), "Diese Richtlinie ist abgeschaltet.", "R2 aus: Text")
Stub.rl.farm(1).sprayHistory[5] = { FERTILIZER = 30000 }
Stub.nextMonth(7)
local punkte = 0
for _, e in ipairs(Stub.rl.events) do if e.kind == "points" and string.find(tostring(e.a[3]), "ngeobergrenze", 1, true) then punkte = punkte + 1 end end
T.eq(punkte, 0, "R2 aus: keine Punkte")
HW.settings.setOn("R2", true)
T.eq(Stub.RT.RTPolicies[1002].probability, 0.5, "R2 wieder an: Wahrscheinlichkeit zurueck")
T.eq(Stub.RT.RTPolicies[1002].id, 1002, "R2 wieder an: ID unveraendert")
T.eq(HWIds.get("RL_R2_DUENGEOBERGRENZE"), 1002, "ID bleibt 1002")

-- ---- Schutzzustand: Modul bucht nichts, Tabelle bleibt lesbar
setup()
Stub.rl.addAcker(1, 3, 10, {}, {})
Stub.start()
Stub.rl.keineEinfuehrung()
HW.setState("schutz", "Test")
Stub.rl.farm(1).sprayHistory[5] = { FERTILIZER = 30000 }
Stub.rl.events = {}
Stub.nextMonth(7)
T.eq(#Stub.rl.events, 0, "Schutzzustand: keine Ereignisse an RedTape")

-- Vorgabe seit Alex' Entscheidung "Duengegrenze weglassen": R2 ist aus, ID 1002 bleibt registriert, keine Zeile im Menue
reloadMod{ rl = true, r2Aus = true }
Stub.start()
T.ok(not HW.settings.isOn("R2"), "R2 startet ausgeschaltet")
local e1002 = rawget(Stub.RT.RTPolicies, 1002)
T.ok(e1002 ~= nil and not e1002.hwPlaceholder, "ID 1002 bleibt registriert")
T.eq(e1002.probability, 0, "Wahrscheinlichkeit 0: RedTape zieht die Richtlinie nie")
local hatR2, anzahl = false, 0
for _, sec in ipairs(HW.menu.collect(1)) do
    if sec.modul == "rl" then
        for _, z in ipairs(sec.rows) do
            anzahl = anzahl + 1
            if z.id == 1002 or z.status == "aus" then hatR2 = true end
        end
    end
end
T.ok(not hatR2, "abgeschaltete Richtlinie steht nicht in der Tabelle 'Mein Hof'")
T.eq(anzahl, 13, "13 Zeilen: 10 von RedTape und 3 eigene")
Stub.nextMonth(13)
local aktiv1002 = false
for _, p in ipairs(g_currentMission.RedTape.PolicySystem.policies) do if p.policyIndex == 1002 then aktiv1002 = true end end
T.ok(not aktiv1002, "nach 13 Monaten ist 1002 nie aktiv geworden")
for _, d in ipairs(HW.due.collect(1)) do T.ok(not (type(d.text) == "string" and string.find(d.text, "r2", 1, true)), "keine Faelligkeit zu R2") end
