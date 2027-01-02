-- Nachpruefung: Startreihenfolge der Wege, Suchpause beim Angebot, Lieferung scheitert sofort, Recht ueber die userId
reloadMod{ dedicated = true }
local J = JStub
local JP = J.setup()

-- BR.starten rechnet vorher alle angemeldeten, aktiven Zettel ab: kein Weg darf aktiv sein, bevor er gestartet ist
local zuFrueh, echtStarten = 0, HW.brett.starten
local gestartet = {}
HW.brett.starten = function(farmId, z)
    for _, y in ipairs(HW.brett.fremd.jahr.liste(farmId)) do
        if y.an and not gestartet[y] then zuFrueh = zuFrueh + 1 end
    end
    gestartet[z] = true
    return echtStarten(farmId, z)
end
T.ok(J.knopf("angebot:scheune:1", "ja"), "angenommen")
T.ok(J.knopf("wahl:reihe:1", "wahl"), "gewaehlt")
local v = JP.hof(1).reihe
T.eq(#v.wege, 2, "zwei Wege")
T.eq(zuFrueh, 0, "kein Weg wird vor seinen Startwerten mitgemessen")
T.ok(v.wege[1].z.an and v.wege[2].z.an, "beide laufen")

-- scheitert der Start, holt der Takt ihn nach
v.wege[2].z.an, gestartet[v.wege[2].z] = false, nil
J.takt()
T.ok(v.wege[2].z.an, "nachgeholt")

-- Lieferung meldet sofort "nicht angekommen": Absage statt Zusage
v.zustand, v.wege, v.uebergabeMonat = "uebergabe", nil, HW.month()
g_currentMission.hofMaschine.liefern = function(_, _, _, fertig) fertig(false) return true end
local ok, text = J.knopf("uebergabe:reihe", "abholen")
T.ok(not ok and text == "!hw_jp_ui_missing", "Absage")
T.eq(JP.hof(1).reihe.zustand, "uebergabe", "bleibt abholbar")

-- Recht: die Verbindung zur userId wird gefunden, ohne Recht keine Zahlung
local conn
for c in pairs(g_currentMission.connectionsToPlayer) do conn = c end
local um = g_currentMission.userManager
local alt, altRecht = um.getUserByConnection, HW.net.hasPermission
um.getUserByConnection = function(_, c) return { getId = function() return c == conn and 7 or 8 end,
    getIsMasterUser = function() return false end } end
HW.net.hasPermission = function(c) return c ~= conn end
ok, text = JP.karteAktion(1, "uebergabe:reihe", "nein", 7)
T.ok(not ok and text == "!hw_jp_ui_recht", "ohne Recht abgelehnt")
um.getUserByConnection, HW.net.hasPermission = alt, altRecht

-- passt nichts, wird der Hof nicht in jedem Takt neu angesehen
reloadMod{ dedicated = true }
local gezaehlt = 0
JP = J.setup{ vorStart = function()
    HW.brett.hofbild = function() gezaehlt = gezaehlt + 1 return J.hb end
    HW.jahr.VORHABEN = {}
end }
for _ = 1, 5 do J.takt() end
T.eq(gezaehlt, 1, "ein Blick, dann Pause")
for _ = 1, 10 do J.takt() end
T.eq(gezaehlt, 2, "nach einer Minute wieder")
J.monat(1)
T.eq(gezaehlt, 3, "neuer Monat sofort")
