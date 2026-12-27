-- 1.9: die Foerderkarten im Reiter Foerderung der Seite Buero - Einbau, Rueckfall, Liste, Knoepfe, XML
local function lies(name)
    local f = assert(io.open(MOD_ROOT .. name, "rb"))
    local s = f:read("*a")
    f:close()
    return (string.gsub(s, "\r\n", "\n"))
end
local function neu()
    reloadMod({ server = false, dedicated = false, pg = true })
    PG.client = nil
end
local function karte(id, reiter, extra)
    local k = { id = id, reiter = reiter, sorte = "testen", titel = "Geraet " .. id, von = "hw_pgs_von_haendler", bekommst = "hw_pgs_bek_waise",
        tust = "hw_pgs_tust_nichts", bis = "hw_pgs_bis_dauer", ende = "hw_pgs_ende_testen_ohne", status = "neu",
        knoepfe = { { aktion = "annehmen", titel = "hw_pgs_btn_annehmen" } } }
    for key, v in pairs(extra or {}) do k[key] = v end
    return k
end
local function liefere(karten) HW.modules.pg.applyState(1, HW.codec.encode({ karten = karten })) end

-- ------------------------------------------------------------------ Liste: Gruppen in fester Folge
neu()
T.eq(HWFoerder.liste(1), nil, "ohne Daten keine Liste")
liefere({ karte("z", "zuschuss"), karte("a", "angebot"), karte("l", "laeuft"), karte("a2", "angebot") })
local folge = {}
for _, k in ipairs(HWFoerder.liste(1)) do if k.id ~= "hw:kulturwahl" and k.id ~= "hw:bauregeln" then folge[#folge + 1] = k.kopf and k.titel or k.id end end
T.eq(table.concat(folge, ","), "LÄUFT,l,ANGEBOTE,a,a2,ZUSCHÜSSE,z", "LAEUFT, ANGEBOTE, ZUSCHUESSE")

-- ------------------------------------------------------------------ Leihmaschine waehlen und Regeln an ihren Karten
local echtPlan, echtRegeln, echtInfo = HW.menu.planEintrag, HWFoerder.zuschussRegeln, InfoDialog
local wahl = { status = "keine", actions = { { titel = "Auswahl", action = {} } } }
HW.menu.planEintrag = function(_, key) if key == "p3_maschine" then return wahl end end
HWFoerder.zuschussRegeln = function() return "Regeltext" end
local alle = {}
for _, k in ipairs(HWFoerder.alleKarten(1)) do alle[k.id] = k end
T.ok(alle["hw:kulturwahl"] ~= nil and alle["hw:kulturwahl"].reiter == "angebot", "ohne Kulturkarte eine eigene fuer die Wahl")
T.ok(alle["hw:bauregeln"] ~= nil and alle["hw:bauregeln"].reiter == "zuschuss", "ohne Baukarte eine eigene fuer die Regeln")
liefere({ karte("k", "laeuft", { kultur = true }), karte("bau:info", "zuschuss") })
alle = {}
for _, k in ipairs(HWFoerder.alleKarten(1)) do alle[k.id] = k end
T.ok(alle["hw:kulturwahl"] == nil and alle["hw:bauregeln"] == nil, "vorhandene Karten tragen die Knoepfe selbst")
local kn = alle.k.knoepfe[#alle.k.knoepfe]
T.eq(kn.titel, "Leihmaschine wählen", "Knopf an der Kulturkarte")
local gefragt
kn.lokal(function(a) gefragt = a end)
T.eq(gefragt, wahl.actions[1], "der Knopf oeffnet die Jahreswahl")
local text
InfoDialog = { show = function(t) text = t end }
alle["bau:info"].knoepfe[#alle["bau:info"].knoepfe].lokal()
T.eq(text, "Regeltext", "Regeltext in der Karte")
HW.menu.planEintrag, HWFoerder.zuschussRegeln, InfoDialog = echtPlan, echtRegeln, echtInfo

-- ------------------------------------------------------------------ Einbau in die Seite Buero
local altXml = loadXMLFile
local function attrappe(kaputt)
    local liste = { setDataSource = function(self, f) self.source = f end, setDelegate = function(self, f) self.delegate = f end }
    local box = { elements = {}, visible = true, onGuiSetupFinished = function(self) self.fertig = true end,
        setVisible = function(self, v) self.visible = v end }
    local frame = { hwKartenBox = box, exposeControlsAsFields = function(self) self.hwfList, self.hwfLeer = liste, {} end }
    loadXMLFile = function(_, pfad) assert(string.find(pfad, "gui/HWKarten.xml", 1, true), pfad) return 7 end
    g_gui.loadGuiRec = function(_, xml, root, parent)
        parent.elements[1] = { delete = function() parent.elements[1] = nil end }
        if kaputt then error("Element unbekannt") end
    end
    return frame, liste, box
end
FocusManager = FocusManager or {}
FocusManager.setGui = FocusManager.setGui or function() end
delete = delete or function() end

neu()
HWFoerder.installed = false
local frame, liste, box = attrappe(false)
T.ok(HWFoerder.einbauen(frame), "Einbau gelingt")
T.ok(HWFoerder.integriert and HWFoerder.installed, "keine eigene Seite daneben")
T.ok(box.fertig and liste.source == frame and liste.delegate == frame and not box.visible, "Liste verdrahtet, Behaelter bis zum Reiter verborgen")
T.ok(HW.menu.kartenDa(), "Karten sind da")
local hat = false
for _, t in ipairs(HW.menu.tabs(false, 1)) do hat = hat or t == "foerder" end
T.ok(hat, "Reiter Foerderung")
T.ok(not HWFoerder.install(), "die alte Seite wird nicht zusaetzlich eingehaengt")

neu()
HWFoerder.installed = false
frame, liste, box = attrappe(true)
local ok, ergebnis = pcall(HWFoerder.einbauen, frame)
T.ok(ok and ergebnis == false, "ein Fehler beim Aufbau reisst nichts mit")
T.ok(not HWFoerder.integriert and not HWFoerder.installed, "dann bleibt die eigene Seite moeglich")
T.ok(box.elements[1] == nil and frame.hwfList == nil, "halbe Elemente weg")
T.ok(T.logHas("die eigene Seite Foerderung bleibt"), "Logzeile")
for _, t in ipairs(HW.menu.tabs(false, 1)) do T.ok(t ~= "foerder", "kein leerer Reiter") end

loadXMLFile = altXml

-- ------------------------------------------------------------------ XML: dieselben Karten wie auf der alten Seite
local function karten(xml)
    local out = {}
    for block in string.gmatch(xml, "<ListItem.-</ListItem>") do
        local name = string.match(block, 'name="([%w]+)"')
        if name ~= "kopf" then out[name] = (string.gsub(block, "\n%s+", "\n")) end
    end
    return out
end
local alt, neuX = karten(lies("gui/HWFoerderFrame.xml")), karten(lies("gui/HWKarten.xml"))
local n = 0
for name, block in pairs(alt) do n = n + 1; T.eq(neuX[name], block, "Karte " .. name .. " gleich") end
T.eq(n, 3, "drei Kartenarten")
local x = lies("gui/HWKarten.xml")
for _, teil in ipairs({ 'id="hwfList"', 'id="hwfLeer"', 'onDoubleClick="onDoppelklick"', 'name="kopf"' }) do
    T.ok(string.find(x, teil, 1, true) ~= nil, "HWKarten.xml: " .. teil)
end
local m = lies("gui/HWMenuFrame.xml")
for i = 1, 7 do T.ok(string.find(m, "onClickTab" .. i .. '"', 1, true) ~= nil and type(HWMenuFrame) == "table", "Reiterknopf " .. i) end
T.ok(string.find(m, 'id="hwKartenBox"', 1, true) ~= nil, "Behaelter in der Seite")
