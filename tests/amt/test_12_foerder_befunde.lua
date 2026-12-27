-- Amt: Befunde zum Gebaeudezuschuss: Karte nach Rueckforderung, Mod-Pfade je Rechner, Abschalten zur Laufzeit
local RTG, GS, conn

local CLIENT, SERVER = "C:/client/mods/", "S:/server/mods/"
local XML_C, XML_S = CLIENT .. "FS25_Stall/stall.xml", SERVER .. "FS25_Stall/stall.xml"

-- jeder Rechner hat seinen eigenen Mod-Ordner, im Netz gilt "$moddir$"
local function pfade()
    NetworkUtil.convertToNetworkFilename = function(f)
        return (string.gsub(string.gsub(f, "^" .. CLIENT, "$moddir$"), "^" .. SERVER, "$moddir$"))
    end
    NetworkUtil.convertFromNetworkFilename = function(f) return (string.gsub(f, "^%$moddir%$", SERVER)) end
end

local function setup()
    reloadMod{}
    pfade()
    -- wie GrantSystem.lua:126-154
    local cls = Stub.RT.RTGrantSystem
    function cls:writeInitialClientState(streamId)
        for _, g in pairs(self.grants) do streamWriteString(streamId, g.xmlFile) end
    end
    function cls:readInitialClientState(streamId)
        self.grants = { R = { id = "R", farmId = 1, status = 1, xmlFile = streamReadString(streamId) } }
    end
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)
    Stub.amt.setLand(1, 1)
    RTG = g_currentMission.RedTape.GrantSystem
    GS = Stub.RT.RTGrantSystem
    conn = Stub.newConnection(1, false)
    g_farmManager:getFarmById(1).money = 144000
    g_storeManager.items["stall.xml"] = { name = "Schafstall", categoryName = "ANIMALPENS" }
    g_storeManager.items[XML_S] = { name = "Modstall", categoryName = "ANIMALPENS", xmlFilename = XML_S }
end

local function geld() return g_farmManager:getFarmById(1).money end
local function bauen(uid, xml)
    local p = Stub.amt.gebaeude(uid, xml, 97000)
    BuyPlaceableEvent.onPlaceableBoughtCallback({}, p, PlaceableLoadingState.OK)
    return p
end

-- ------------------------------------------------------------------ Antrag vom Spieler-PC mit eigenem Pfad
setup()
local ev = Stub.RT.RTGrantApplicationEvent.new(1, XML_C, 97000)
local _, stream = Stub.transmit(ev, conn)
T.eq(stream.items[2][2], "$moddir$FS25_Stall/stall.xml", "auf der Leitung: Netz-Schreibweise")
T.eq(ev.xmlFile, XML_C, "das gesendete Ereignis bleibt unveraendert")
local g = RTG.grants[ev.grantId]
T.eq(g.xmlFile, XML_S, "Antrag am Server mit dem Pfad des Servers")
T.eq(conn.sent[1].stream.items[2][2], "$moddir$FS25_Stall/stall.xml", "Weitergabe an die Spieler-PCs: Netz-Schreibweise")
local k = AMT.bauKarten(1)
T.eq(k[2].bild, "/mods/FS25_Stall/stall.xml", "Karte: Bild ohne den Ordner des Servers")
T.ok(string.find(HW.menu.cell(k[2].titel), "Modstall", 1, true) ~= nil, "Karte: Name bekannt")
Stub.nextMonth(2)
local vor = geld()
bauen("M1", XML_S)
T.eq(geld() - vor, 33950, "Mod-Gebaeude: Zusage wird gezahlt")

-- Zusage von frueher mit dem Pfad des Antragsteller-PCs (anderer Paket-Ordner)
setup()
RTG.grants.ALT = { id = "ALT", farmId = 1, xmlFile = "D:/paket/FS25_Stall/stall.xml", price = 97000, status = 2, amount = 30000 }
vor = geld()
bauen("M2", SERVER .. "FS25_Anders/stall.xml")
T.eq(geld(), vor, "andere Mod: nichts")
bauen("M3", XML_S)
T.eq(geld() - vor, 30000, "alte Zusage zum selben Mod-Gebaeude wird gezahlt")

-- Beitritt: RedTapes Anfangszustand
setup()
RTG.grants.R = { id = "R", farmId = 1, status = 1, xmlFile = XML_S }
local s = { items = {}, pos = 1 }
RTG:writeInitialClientState(s, conn)
T.eq(s.items[1][2], "$moddir$FS25_Stall/stall.xml", "Beitritt: Netz-Schreibweise")
T.eq(RTG.grants.R.xmlFile, XML_S, "Server behaelt seinen Pfad")
NetworkUtil.convertFromNetworkFilename = function(f) return (string.gsub(f, "^%$moddir%$", CLIENT)) end
g_storeManager.items[XML_S] = nil      -- der Spieler-PC kennt nur seine eigenen Ordner
RTG:readInitialClientState(s, conn)
T.eq(RTG.grants.R.xmlFile, XML_C, "Spieler-PC bekommt seinen Pfad")

-- ------------------------------------------------------------------ Karte nach der Rueckforderung
setup()
ev = Stub.RT.RTGrantApplicationEvent.new(1, "stall.xml", 97000)
ev:run(conn)
Stub.nextMonth(2)
local p = bauen("P1", "stall.xml")
Stub.nextMonth(3)
T.eq(#AMT.bauKarten(1), 2, "vorher: gezahlt-Karte")
SellPlaceableEvent.run({ placeable = p }, conn)
for _, karte in ipairs(AMT.bauKarten(1)) do
    T.ok(karte.status ~= "gezahlt", "nach der Rueckforderung keine gezahlt-Karte: " .. karte.id)
end
vor = geld()
p.markedForDeletion = false
SellPlaceableEvent.run({ placeable = p }, conn)
T.eq(geld() - vor, 48500, "nicht zweimal zurueckgefordert")
local h = createXMLFile("x", "amt.xml", "amt")
HW.amt.onSave(h, "amt")
HW.amt.S.reset()
HW.amt.onLoad(h, "amt", 1)
T.eq(HW.amt.S.gebaut.P1.zurueck, true, "bleibt nach dem Laden gemerkt")

-- ------------------------------------------------------------------ Abschalten zur Laufzeit: RedTapes Werte zurueck
setup()
T.eq(GS.MIN_PRICE_FOR_GRANT, 50000, "an: eigene Werte")
HW.settings.setModule("amt", false)
T.eq(GS.MIN_PRICE_FOR_GRANT, 80000, "Modul aus: Mindestpreis"); T.eq(GS.APPLICATION_COST, 500, "Gebuehr")
T.eq(GS.COOLDOWN_PERIOD_MONTHS, 6, "Pause")
HW.settings.setModule("amt", true)
T.eq(GS.MIN_PRICE_FOR_GRANT, 50000, "wieder an")
HW.setState("schutz", "Test")
T.eq(GS.MIN_PRICE_FOR_GRANT, 80000, "Hofwirtschaft ruht: zurueck")

-- Spieler-PC: Stand kommt vom Server
reloadMod{ server = false, dedicated = false }
Stub.start()
GS = Stub.RT.RTGrantSystem
T.eq(GS.MIN_PRICE_FOR_GRANT, 50000, "Spieler-PC: an")
HW.settings.applyCore(HW.codec.encode({ status = { amt = "aus: abgeschaltet" }, on = { A3 = true }, state = "normal" }))
T.eq(GS.MIN_PRICE_FOR_GRANT, 80000, "Spieler-PC: Modul aus")
