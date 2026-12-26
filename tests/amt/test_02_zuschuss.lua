-- Amt A1/A3: Antragsfenster, Nachweise, Nachfrist, Ablehnung mit Grund, Verfall der Zusage
local RTG, conn
local NOTES

local function setup(o)
    reloadMod(o or {})
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)                  -- Maerz Jahr 3: Antragsfenster offen
    Stub.amt.setLand(1, 8)
    Stub.amt.tier = 4
    HW.facts = { get = function(name, farmId) if name == "mahnstufe" then return Stub.amt.mahn[farmId] or 0 end end }
    RTG = g_currentMission.RedTape.GrantSystem
    NOTES = {}
    local origNotify = HW.notify
    HW.notify = function(farmId, stufe, key, ...)
        NOTES[#NOTES + 1] = { farmId = farmId, stufe = stufe, key = key, args = { ... } }
        return origNotify(farmId, stufe, key, ...)
    end
    local origSammel = HW.sammel
    HW.sammel = function(farmId, key, ...)              -- Zeilen der einen Sammelmeldung mitschreiben
        NOTES[#NOTES + 1] = { farmId = farmId, stufe = "sammel", key = key, args = { ... } }
        return origSammel(farmId, key, ...)
    end
    conn = Stub.newConnection(1, false)
    g_farmManager:getFarmById(1).money = 100000
end

-- Meldungen vom Server an die Verbindung: Liste { stufe, args }
local function notices(c, key)
    local list = {}
    for _, p in ipairs(c.sent) do
        if p.className == "HWNoticeEvent" and p.event.textKey == key then
            list[#list + 1] = { stufe = p.event.stufe, args = HW.codec.decode(p.event.argText) or {} }
        end
    end
    return list
end

-- ein Argument so, wie es der Spieler-PC liest
local function txt(a) return HW.menu.cell(a) end

local function apply(farmId, price, fromConn)
    local ev = Stub.RT.RTGrantApplicationEvent.new(farmId, "buildings/halle.xml", price or 120000)
    ev:run(fromConn or conn)
    return ev.grantId
end

local function grantOf(id) return RTG.grants[id] end

-- ------------------------------------------------------------------ A1: Fenster
setup()
T.ok(HW.isModuleOn("amt"), "Modul laeuft (RT 1.0.3.0 freigegeben)")
T.ok(Stub.RT.RTGrantSystem.canFarmApplyForGrant ~= nil, "Stub: canFarmApplyForGrant da")
T.ok(RTG:canFarmApplyForGrant(1), "Maerz: Hof darf beantragen")
local id = apply(1)
T.ok(grantOf(id) ~= nil, "Antrag im Fenster wird angenommen")
T.eq(g_farmManager:getFarmById(1).money, 99500, "Antragsgebuehr 500 gebucht")
T.eq(grantOf(id).status, RTG.STATUS.PENDING, "Antrag offen")

setup()
Stub.amt.setMonth(41)                      -- Mai: Fenster zu
T.ok(not RTG:canFarmApplyForGrant(1), "Mai: Knopf gesperrt (Server-Seite der Huelle)")
local before = #conn.sent
local id2 = apply(1)
T.eq(grantOf(id2), nil, "Antrag ausserhalb des Fensters: nicht angelegt")
T.eq(g_farmManager:getFarmById(1).money, 100000, "keine Gebuehr gebucht")
local n = notices(conn, "hw_amt_antrag_zu")
T.eq(#n, 1, "Antwort mit Grund an den Antragsteller"); T.eq(n[1].stufe, "hinweis", "ruhige Antwort, kein Fenster")
T.eq(txt(n[1].args[1]), "August", "nennt das naechste Fenster (August)")
T.eq(#HW.notices(1), 0, "persoenliche Antwort wird nicht gespeichert")
local broadcast = 0
for _, p in ipairs(conn.sent) do if p.className == "RTGrantApplicationEvent" then broadcast = broadcast + 1 end end
T.eq(broadcast, 0, "Antrag wurde NICHT an die Clients weitergegeben (sonst buchen sie die Gebuehr lokal)")
T.ok(T.logHas("Antragsfenster geschlossen"), "im Log")

-- Fremder Hof in der Anfrage: verworfen
setup()
local c2 = Stub.newConnection(2, false)
local id3 = apply(1, 120000, c2)        -- Verbindung von Hof 2 meldet Hof 1
T.eq(grantOf(id3), nil, "Antrag mit fremder Hof-Nummer verworfen")
T.ok(T.logHas("Verbindung gehoert zu Hof 2"), "im Log")

-- ------------------------------------------------------------------ A3: Zusage, wenn alle Nachweise erfuellt sind
setup()
id = apply(1, 120000)
Stub.rtLog = {}
Stub.nextMonth(2)                   -- Monat 41: noch nicht faellig
T.eq(grantOf(id).status, RTG.STATUS.PENDING, "vor dem Pruefmonat nichts")
Stub.nextMonth(1)                   -- Monat 42: faellig
T.eq(grantOf(id).status, RTG.STATUS.APPROVED, "Zusage")
T.eq(grantOf(id).amount, 39000, "32,5 % von 120.000 (Stufe D, Mitte der Spanne)")
T.eq(T.count(Stub.rtLog, "rt-wuerfel:" .. id), 0, "RTs Wuerfel wurde NICHT benutzt")
T.eq(HW.amt.S.grants[id].zusage, 42, "Zusagemonat gemerkt"); T.eq(HW.amt.S.grants[id].verfall, 48, "Verfall nach 6 Monaten")
local zn = {}
for _, n0 in ipairs(NOTES) do if n0.key == "hw_amt_zusage" then zn[#zn + 1] = n0 end end
T.eq(#zn, 1, "Meldung zur Zusage"); T.eq(zn[1].args[1], "Maschinenhalle", "mit Gebaeudename"); T.eq(txt(zn[1].args[3]), "November", "gueltig bis Ende November (Monat 47)")
T.eq(zn[1].stufe, "sammel", "in der Sammelmeldung")

-- Verfall: Warnung einen Monat vorher, dann Ablehnung/Verfall
Stub.nextMonth(4)                   -- 46
T.eq(#notices(conn, "hw_amt_zusage_warnung"), 0, "Monat 46: noch keine Warnung")
Stub.nextMonth(1)                   -- 47
local w = notices(conn, "hw_amt_zusage_warnung")
T.eq(#w, 1, "Monat 47: Warnung"); T.ok(HW.isRot("hw_amt_zusage_warnung"), "Warnung ist rot"); T.eq(w[1].args[1], "Maschinenhalle", "mit Gebaeudename")
T.eq(grantOf(id).status, RTG.STATUS.APPROVED, "noch gueltig")
Stub.nextMonth(1)                   -- 48
T.eq(grantOf(id).status, RTG.STATUS.REJECTED, "Zusage verfallen")
T.eq(#notices(conn, "hw_amt_zusage_verfallen"), 1, "Verfall gemeldet")
T.eq(HW.amt.S.grants[id], nil, "Zustand aufgeraeumt")
T.eq(#notices(conn, "hw_amt_zusage_warnung"), 1, "Warnung nur einmal")
T.eq(#HW.due.collect(1), 0, "keine Faelligkeit mehr")

-- gebaut vor Verfall: Zustand wird weggeraeumt
setup()
id = apply(1, 120000)
Stub.nextMonth(3)
T.eq(grantOf(id).status, RTG.STATUS.APPROVED, "Zusage")
local due = HW.due.collect(1)
T.eq(#due, 1, "Faelligkeit 'Zusage verfaellt' steht in der Uebersicht"); T.eq(due[1].monat, 47, "im letzten Gueltigkeitsmonat")
T.eq(due[1].text.key, "hw_amt_due_verfall", "als Textschluessel")
T.eq(due[1].offen.bis, 47, "offen bis zum letzten Gueltigkeitsmonat"); T.eq(due[1].offen.text.key, "hw_amt_offen_verfall", "Zeile vor dem Schlafen")
RTG:updateGrantStatus(id, RTG.STATUS.COMPLETE, 36000)
Stub.nextMonth(1)
T.eq(HW.amt.S.grants[id], nil, "gebaut: nichts mehr zu fuehren")

-- ------------------------------------------------------------------ A3: Nachfrist und Ablehnung mit Grund
setup()
g_farmManager:getFarmById(1).money = 10000        -- Eigenanteil (60.000) nicht gedeckt
id = apply(1, 120000)
Stub.nextMonth(3)                   -- Monat 42
T.eq(grantOf(id).status, RTG.STATUS.PENDING, "fehlender Nachweis: noch keine Entscheidung")
T.eq(HW.amt.S.grants[id].nachfristBis, 43, "eine Nachfrist von einem Monat")
local nf = notices(conn, "hw_amt_nachfrist_warnung")
T.eq(#nf, 1, "Nachfrist gemeldet"); T.ok(HW.isRot("hw_amt_nachfrist_warnung"), "rot")
T.eq(nf[1].args[1], "Maschinenhalle", "Gebaeude"); T.eq(txt(nf[1].args[2]), "Eigenanteil gedeckt", "Name des fehlenden Nachweises")
T.eq(txt(nf[1].args[3]), "Juni", "bis Ende Juni (Monat 42)")
T.ok(string.find(txt(nf[1].args[4]), "Eigenanteil nicht gedeckt", 1, true) ~= nil, "echter Grund mit Zahlen: " .. txt(nf[1].args[4]))
T.ok(string.find(txt(nf[1].args[4]), "30000 EUR", 1, true) ~= nil, "Grund nennt den Pflichtanteil (25 %)")
T.ok(string.find(txt(nf[1].args[4]), "verkaufe Ware", 1, true) ~= nil, "Grund nennt die Loesung")
T.ok(string.find(txt(nf[1].args[4]), "9500", 1, true) == nil, "keine Zahl der Bank im Grund (A9)")
local satz = HW.net.formatNotice("hw_amt_nachfrist_warnung", nf[1].args)
T.ok(string.find(satz, "%s", 1, true) == nil, "ganzer Satz ohne offenen Platzhalter: " .. satz)
local due2 = HW.due.collect(1)
T.eq(#due2, 1, "Nachfrist steht in der Uebersicht"); T.eq(due2[1].monat, 42, "Frist endet im Monat 42")

-- nachgereicht: Zusage
g_farmManager:getFarmById(1).money = 100000
Stub.nextMonth(1)                   -- 43
T.eq(grantOf(id).status, RTG.STATUS.APPROVED, "Nachweis nachgereicht: Zusage")
T.eq(HW.amt.S.grants[id].nachfristBis, 0, "Nachfrist beendet")

-- nicht nachgereicht: Ablehnung mit konkretem Text, kein zweiter Aufschub
setup()
g_farmManager:getFarmById(1).money = 10000
Stub.amt.setLand(1, 2)
Stub.amt.mahn[1] = 2
id = apply(1, 120000)
Stub.nextMonth(3)
nf = notices(conn, "hw_amt_nachfrist_warnung")
T.eq(txt(nf[1].args[2]), "keine offenen Verwarnungen oder Mahnungen, Eigenanteil gedeckt", "neuer Antrag: nur die Pflichtpunkte")
Stub.nextMonth(1)
T.eq(grantOf(id).status, RTG.STATUS.REJECTED, "nach der Nachfrist abgelehnt")
local ab = notices(conn, "hw_amt_abgelehnt")
T.eq(#ab, 1, "Ablehnung gemeldet"); T.ok(HW.isRot("hw_amt_abgelehnt"), "rot")
T.ok(string.find(txt(ab[1].args[2]), "Bank mahnt dich (Stufe 2)", 1, true) ~= nil, "Grund: Mahnstufe der Bank")
T.ok(string.find(txt(ab[1].args[2]), "Feldfläche", 1, true) == nil, "neuer Antrag: Land ist keine Pflicht mehr")
T.ok(string.find(txt(ab[1].args[2]), "Eigenanteil nicht gedeckt", 1, true) ~= nil, "Grund: Eigenanteil")
T.eq(HW.amt.S.grants[id], nil, "Zustand weg")
T.ok(RTG:canFarmApplyForGrant(1) == (HW.monthOfYear() == 3 or HW.monthOfYear() == 2 or HW.monthOfYear() == 8 or HW.monthOfYear() == 9),
    "danach darf im naechsten Fenster neu beantragt werden")

-- offene Verwarnungen aus RedTape zaehlen
setup()
local ps = g_currentMission.RedTape.PolicySystem
table.insert(ps.warnings, { farmId = 1, policyIndex = 1, warningCount = 2 })
table.insert(ps.warnings, { farmId = 2, policyIndex = 1, warningCount = 5 })
T.eq(HW.amt.grants.verwarnungen(1), 1, "eine Richtlinie mit offener Verwarnung (Hof 1)")
ps.warnings[1].warningCount = 0
T.eq(HW.amt.grants.verwarnungen(1), 0, "nach dem Beheben: keine")

-- Kreditrahmen aus BankCredit zaehlt zum Eigenanteil
setup()
g_farmManager:getFarmById(1).money = 10000
Stub.amt.limit[1] = 80000
id = apply(1, 120000)
local wurf = HW.amt.grants.zufall
HW.amt.grants.zufall = function() return 0.3 end      -- hier geht es um den Eigenanteil, nicht um den Wurf
Stub.nextMonth(3)
HW.amt.grants.zufall = wurf
T.eq(grantOf(id).status, RTG.STATUS.APPROVED, "Konto 9.500 + Kreditrahmen 80.000 decken 60.000")

-- ------------------------------------------------------------------ Einfuehrungsphase: nur Hinweise
setup()
Stub.amt.setMonth(41)                      -- Mai: ohne Einfuehrung gesperrt
Stub.amt.startIntro()
Stub.amt.assessmentDelay = 1
T.ok(RTG:canFarmApplyForGrant(1), "Einfuehrung: Knopf bleibt frei")
id = apply(1)
T.ok(grantOf(id) ~= nil, "Einfuehrung: Antrag ausserhalb des Fensters wird (noch) angenommen")
g_farmManager:getFarmById(1).money = 1000
Stub.rtLog = {}
Stub.nextMonth(1)
T.ok(T.count(Stub.rtLog, "rt-wuerfel:" .. id) >= 1, "Einfuehrung: RTs Entscheidung gilt noch (keine neue Ablehnung)")
T.eq(#notices(conn, "hw_amt_abgelehnt"), 0, "keine Ablehnung in der Einfuehrung")

-- Baustein aus: RT wie vorher
setup()
HW.settings.on["A1"], HW.settings.on["A3"] = false, false
Stub.amt.setMonth(41)
T.ok(RTG:canFarmApplyForGrant(1), "A1 aus: Fenster gilt nicht")
id = apply(1)
T.ok(grantOf(id) ~= nil, "A1 aus: Antrag angenommen")
Stub.rtLog = {}
Stub.nextMonth(3)
T.ok(T.count(Stub.rtLog, "rt-wuerfel:" .. id) >= 1, "A3 aus: RTs Wuerfel entscheidet")

-- ------------------------------------------------------------------ Fenster-Hinweise und Menue
setup()
Stub.amt.setMonth(37)                      -- Januar
Stub.nextMonth(1)                   -- Februar: Fenster oeffnet
n = notices(conn, "hw_amt_fenster_offen")
for _, m in ipairs(n) do T.eq(m.stufe, "info", "Februar: keine Einblendung, nur die Liste") end
local offen = {}
for _, m in ipairs(HW.notices(1)) do if m.key == "hw_amt_fenster_offen" then offen[#offen + 1] = m end end
T.eq(#offen, 1, "Februar: Fenster geoeffnet in der Meldungsliste"); T.eq(txt(offen[1].args[1]), "März", "bis Ende Maerz")
Stub.nextMonth(1)                   -- Maerz: ein Monat vor Schluss
local zu, offenZahl = 0, 0
for _, m in ipairs(HW.notices(1)) do
    if m.key == "hw_amt_fenster_zu" then zu = zu + 1; T.ok(not m.wichtig, "nicht als wichtig") end
    if m.key == "hw_amt_fenster_offen" then offenZahl = offenZahl + 1 end
end
T.eq(zu, 1, "Maerz: Fenster schliesst in der Meldungsliste")
T.eq(offenZahl, 1, "Oeffnung nicht doppelt")

-- Menue-Zeilen im v2-Zellformat
setup()
id = apply(1, 120000)
local sections = HW.menu.collect(1)
local mine = {}
for _, s in ipairs(sections) do if s.modul == "amt" then mine[s.key] = s end end
T.ok(mine["amt:antraege"] ~= nil and mine["amt:steuer"] ~= nil and mine["amt:abschluss"] ~= nil and mine["amt:prognose"] ~= nil, "vier Menue-Abschnitte")
T.eq(mine["amt:antraege"].reiter, "hof", "Antraege im Reiter Mein Hof"); T.eq(mine["amt:abschluss"].reiter, "jahr", "Abschluss im Reiter Jahr")
local rows = mine["amt:antraege"].rows
T.ok(#rows >= 5, "Zeilen vorhanden")
for i, r in ipairs(rows) do
    T.ok(type(r[1]) == "table" and r[1].key ~= nil and string.sub(r[1].key, 1, 7) == "hw_amt_", "Zeile " .. i .. ": Zelle 1 ist ein Textschluessel")
end
T.eq(rows[2].key, nil, "Zeilen sind Listen, keine benannten Felder")
local text = {}
for _, r in ipairs(rows) do text[#text + 1] = HW.menu.cell(r[1]) .. ": " .. HW.menu.cell(r[2]) end
local all = table.concat(text, "|")
T.ok(string.find(all, "Antragsfenster: offen bis Ende März", 1, true) ~= nil, "Fensterzeile uebersetzt")
T.ok(string.find(all, "Maschinenhalle: wird im", 1, true) ~= nil, "laufender Antrag mit Pruefmonat")
local enc = HW.codec.decode(HW.codec.encode(sections))
T.ok(enc ~= nil, "Zeilen reisen ueber den Codec")

-- ------------------------------------------------------------------ Stand der Nachweise beim Antrag und auf der Seite
setup()
Stub.amt.setLand(1, 1)
local sid = apply(1, 120000)
local ns = notices(conn, "hw_amt_antrag_aussicht")
T.eq(#ns, 1, "beim Antrag eine persoenliche Antwort mit der Aussicht")
T.eq(ns[1].stufe, "hinweis", "ruhige Zeile, kein Fenster")
T.eq(ns[1].args[3].geld, 30000, "Pflichtanteil 25 %")
local s = HW.amt.grants.stand(1, 120000)
T.ok(not s.flaeche.ok and s.eigenanteil.ok and s.verwarnung.ok, "wie die Pruefung")
T.eq(#HW.notices(1), 0, "nichts davon gespeichert")
local text = HW.net.formatNotice("hw_amt_antrag_aussicht", ns[1].args)
T.ok(string.find(text, "%s", 1, true) == nil and string.find(text, "Aussicht heute", 1, true) ~= nil, "Text: " .. text)
local kurz = HW.net.formatNotice(HW.net.kurzKey("hw_amt_antrag_aussicht"), ns[1].args)
T.ok(HW.net.zeichen(kurz) <= HW.net.MAX_ZEICHEN, "passt in eine Zeile: " .. kurz)
local gefunden = {}
for _, r in ipairs(HW.amt.grants.rows(1)) do
    local key = type(r[1]) == "table" and r[1].key or r[1]
    if string.find(tostring(key), "^hw_amt_r_stand_") then gefunden[key] = r end
end
T.ok(gefunden.hw_amt_r_stand_verwarnung ~= nil and gefunden.hw_amt_r_stand_eigenanteil ~= nil, "Seite: Stand zum laufenden Antrag")
T.eq(gefunden.hw_amt_r_stand_sicherha, nil, "neuer Antrag: Feldflaeche zaehlt nicht mehr")
HW.amt.S.grants[sid].neu = nil
local function sucheHa()
    for _, r in ipairs(HW.amt.grants.rows(1)) do
        if type(r[1]) == "table" and r[1].key == "hw_amt_r_stand_sicherha" then return r end
    end
end
local ab = HW.amt.rules.AUSSICHT.bestandAb
HW.amt.rules.AUSSICHT.bestandAb = 10
T.eq(sucheHa(), nil, "Bestandsantrag, schon sicher: keine Zeile zur Feldflaeche")
HW.amt.rules.AUSSICHT.bestandAb = 200
T.eq(sucheHa()[1][1], 1, "Bestandsantrag, noch offen: Zeile zur Feldflaeche")
HW.amt.rules.AUSSICHT.bestandAb = ab
