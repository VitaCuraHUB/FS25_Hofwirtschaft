-- Amt: Rueckfrage im Baumenue ersetzt RedTapes Text (Attrappe fuer RTConstructionScreenExtension)
local RTG, RTKLICK, FRAGE, INFO, GESENDET

local function setup()
    FRAGE, INFO, GESENDET, RTKLICK = nil, {}, {}, 0
    reloadMod{}
    HWBank = nil                     -- Akte der Bank aus frueheren Testdateien
    Stub.start()
    Stub.amt.useLoop()
    Stub.amt.endIntro()
    Stub.amt.setMonth(39)
    Stub.amt.setLand(1, 1)
    -- wie das Grundspiel; setBrush traegt schon RedTapes vorangestellte Funktion
    ConstructionScreen = { setBrush = function(self, brush)
        self.dealsButton = self.dealsButton or {}
        self.onClickGrantButton = function() RTKLICK = RTKLICK + 1 end
        self.dealsButton.onClickCallback = self.onClickGrantButton
    end }
    g_constructionScreen = setmetatable({}, { __index = ConstructionScreen })
    YesNoDialog = { show = function(cb, target, text) FRAGE = { cb = cb, target = target, text = text } end }
    InfoDialog = { show = function(text) INFO[#INFO + 1] = text end }
    RTG = g_currentMission.RedTape.GrantSystem
    function RTG:getGrantsForFarm(farmId)
        local r = { pending = {}, approved = {}, completed = {} }
        for _, g in pairs(self.grants) do
            if g.farmId == farmId and g.status == 1 then r.pending[#r.pending + 1] = g end
        end
        return r
    end
    Stub.RT.RTGrantSystem.APPLICATION_COST = 500
    g_currentMission.getFarmId = function() return 1 end
    g_farmManager:getFarmById(1).money = 144000
    g_storeManager.items["stall.xml"] = { name = "Grosser Schafstall" }
    g_currentMission.husbandrySystem = { placeables = { {
        getOwnerFarmId = function() return 1 end, getNumOfAnimals = function() return 42 end } } }
    g_client = { getServerConnection = function() return { sendEvent = function(_, ev) GESENDET[#GESENDET + 1] = ev end } end }
    HW.amt.grants.installBaumenue()
end

local item = { name = "Grosser Schafstall", price = 97000, categoryName = "ANIMALPENS", xmlFilename = "stall.xml" }
local function klick()
    g_constructionScreen:setBrush({ storeItem = item })
    g_constructionScreen.dealsButton.onClickCallback()
end
local function hat(text) return string.find(FRAGE.text, text, 1, true) ~= nil end

setup()
klick()
T.eq(RTKLICK, 0, "RedTapes Klick ist ersetzt")
T.ok(FRAGE ~= nil and hat("Zuschuss für Grosser Schafstall beantragen?") and hat("500"), "Frage mit Gebaeude und Kosten: " .. tostring(FRAGE and FRAGE.text))
T.ok(hat("Eure Aussicht heute: sehr gut, etwa 80 %."), "Wert der Seite: " .. FRAGE.text)
T.ok(hat("steht danach auf der Seite"), "kein geratener Pruefmonat")
T.ok(not hat("Achtung") and not hat("%s") and not hat("50-60"), "ohne Warnung, ohne alte Zahlen")
FRAGE.cb(FRAGE.target, false)
T.eq(#GESENDET, 0, "Nein: nichts gesendet")
FRAGE.cb(FRAGE.target, true)
T.eq(#GESENDET, 1, "Ja: Antrag gesendet")
T.eq(GESENDET[1].price, 97000, "mit dem Preis")
T.eq(INFO[1], "Antrag gestellt. Den Stand seht ihr unter Hofwirtschaft, Mein Hof, Bau-Zuschüsse.", "Bestaetigung")

-- Stand vom Server (Spieler-PC): genau diese Werte, nichts neu gerechnet
setup()
HW.menu.client[1] = { sections = { { key = "amt:antraege", rows = {
    { { key = "hw_amt_r_thema_tier" }, { key = "hw_amt_r_etwa", { key = "hw_amt_wort_offen" }, 45 }, "" } } } } }
g_farmManager:getFarmById(1).money = 10000
klick()
T.ok(hat("wenn ihr die Bausumme selbst habt: offen, etwa 45 %."), "Seitenwert: " .. FRAGE.text)
T.ok(hat("Achtung") and hat("24250"), "Pflichtanteil fehlt")

-- kein Stand: auf die Seite verweisen
setup()
HW.menu.client[1] = { sections = {} }
klick()
T.ok(hat("Eure Aussicht seht ihr unter Hofwirtschaft") and not hat("Aussicht heute"), "ohne Stand: " .. FRAGE.text)

-- Antrag laeuft schon
setup()
RTG.grants.X = { id = "X", farmId = 1, status = 1, xmlFile = "stall.xml" }
klick()
T.eq(FRAGE, nil, "keine Rueckfrage")
T.eq(INFO[1], "Es läuft schon ein Antrag (Grosser Schafstall). Ein neuer geht erst, wenn dieser abgelehnt, verfallen oder gebaut ist.", "Hinweis")

-- A3 aus: RedTapes Klick bleibt
setup()
HW.settings.on["A3"] = false
klick()
T.eq(RTKLICK, 1, "A3 aus: RedTape wie vorher")

-- Warum ist der Knopf gesperrt? Antrag, Zusage, Pause nach dem Bau (Pruefer-Fund 26.12.)
do
    local G = HW.amt.grants
    local gs = G.system()
    local st = G.statusIds()
    local alt = gs.grants
    local function grund(status, fertig)
        gs.grants = { x = { id = "x", farmId = 1, status = status, completionMonth = fertig, price = 90000, xmlFile = "x.xml", assessmentMonth = 99 } }
        return G.sperrGrund(1)
    end
    T.eq(grund(st.PENDING), "antrag", "offener Antrag sperrt")
    T.eq(grund(st.APPROVED), "zusage", "Zusage sperrt")
    T.eq(grund(st.COMPLETE, HW.month() - 2), "pause", "Pause nach dem Bau")
    T.eq(grund(st.COMPLETE, HW.month() - 6), nil, "nach sechs Monaten frei")
    T.eq(grund(st.REJECTED), nil, "abgelehnt: frei")
    gs.grants = { x = { id = "x", farmId = 2, status = st.PENDING, price = 90000, xmlFile = "x.xml" } }
    T.eq(G.sperrGrund(1), nil, "Antrag eines anderen Hofs sperrt nicht")
    gs.grants = alt
end
