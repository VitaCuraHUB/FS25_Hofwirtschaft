-- Pruefer: Auswahl nach "Mehr", eigene Gruende, Untertitel, Vorschau bei offenem Fenster.

reloadMod{ dedicated = true }
local JP = JStub.setup({ dedicated = false })
local C = JP.fenster
local function lies(datei)
    local f = assert(io.open(MOD_ROOT .. datei, "rb"))
    local s = f:read("*a")
    f:close()
    return s
end
T.ok(not string.find(lies("scripts/jahr/JPFenster.lua"), "hw_jp_gespraech_", 1, true), "keine fremden Gespraechstexte")

-- nur der Schrauber macht etwas "wieder flott"
local function wahl(wer)
    return { reihe = { id = "scheune", kapitel = 1, zustand = "wahl", art = "geschenk", wer = wer, werText = "hw_jp_wer_werkstatt",
        etappen = 5, kandidaten = { { name = "A", datei = "a.xml" }, { name = "B", datei = "b.xml" } } } }
end
local env = { darf = true, konto = 0 }
local b = C.bild(wahl("werkstatt"), { art = "wahl", slot = "reihe" }, env)
T.ok(string.find(b.text.fSub, "je Art drei", 1, true) ~= nil, "Henning: " .. b.text.fSub)
b = C.bild(wahl("zuchtwartin"), { art = "wahl", slot = "reihe" }, env)
T.ok(not string.find(b.text.fSub, "flott", 1, true), "Herdbuch: " .. b.text.fSub)

-- nach "Mehr" bleibt die Auswahl auf "Mehr", nicht auf "Bezahlen"
local fokus
local alterFM = FocusManager
FocusManager = { LEFT = 1, RIGHT = 2, TOP = 3, BOTTOM = 4, linkElements = function() end,
    setFocus = function(_, el) fokus = el.id end }
MessageDialog.onClose = MessageDialog.onClose or function() end
g_gui.loadGui = function(self, _, _, dlg)
    for id in string.gmatch(lies("gui/HWVorhabenDialog.xml"), ' id="([%w_]+)"') do
        dlg[id] = { id = id, setVisible = function() end, setText = function() end, setImageFilename = function() end,
            setSize = function() end, size = { 1, 1 } }
    end
    dlg.close = function(d) self.offen = nil d:hwvOnClose() end
    self.vorhaben = dlg
end
g_gui.showDialog = function(self) self.offen = self.vorhaben self.vorhaben:hwvOnOpen() return self.vorhaben end
g_gui.getIsDialogVisible = function(self) return self.offen ~= nil end
g_dedicatedServer = nil
g_client = g_client or {}
g_storeManager = g_storeManager or {}
local alt = g_storeManager.getItemByXMLFilename
g_storeManager.getItemByXMLFilename = function() return { name = "X", price = 1, imageFilename = "x.dds", specs = {} } end
T.ok(C.probe("stand", 1, { "a.xml" }), "Vorschau")
C.update(16)
T.eq(fokus, "hKnopf", "zu Beginn der Hauptknopf")
g_gui.offen.onClickHwvMehr(g_gui.offen)
T.eq(fokus, "mKnopf", "nach Mehr bleibt die Auswahl dort")
-- zweite Vorschau bei offenem Fenster zeigt wieder die Probe
T.ok(C.probe("wahl", 1, { "a.xml" }), "zweite Vorschau")
T.ok(C.probeDaten ~= nil, "Probedaten bleiben")
C.update(16)
T.ok(C.offen(), "offen")
C.abbau()
FocusManager, g_storeManager.getItemByXMLFilename = alterFM, alt
