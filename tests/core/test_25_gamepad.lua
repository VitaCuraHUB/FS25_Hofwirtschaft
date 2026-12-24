-- Bedienung ohne Maus: Fokus beim Oeffnen, Liste nach oben verlassen, Tastenbild am Knopf im Kauffenster
local fokus, links = nil, {}
FocusManager = { TOP = "top", BOTTOM = "bottom", LEFT = "left", RIGHT = "right",
    setFocus = function(_, el) fokus = el end,
    linkElements = function(_, von, richtung, nach) links[#links + 1] = { von, richtung, nach } end }

-- Finanzierungsfenster: beim Oeffnen liegt der Fokus auf dem ersten Auswahlfeld
local P
reloadMod({ server = false, dedicated = false, afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end })
do
    local orig = g_gui.loadGui
    g_gui.loadGui = function(self, path, name, frame)
        orig(self, path, name, frame)
        if name ~= "HWFinanzDialog" then return end
        local function el() return { setText = function(e, t) e.text = t end, setDisabled = function(e, d) e.disabled = d end } end
        for i = 1, 9 do frame["hwfL" .. i], frame["hwfW" .. i] = el(), el() end
        frame.hwfHint, frame.hwfAnswer = el(), el()
    end
end
Stub.start()
local XML = "data/vehicles/test/traktor.xml"
local item = { xmlFilename = XML, price = 100000, name = "Testtraktor", species = "vehicle" }
g_storeManager.items[XML] = item
HW.shop.setProvider("probe", { aktion = "fz_antrag",
    stufen = function() return { anzahlungen = { 0, 20 }, laufzeiten = { 24, 48 } } end,
    rechne = function(_, preis, pct, monate) return { anzahlung = 0, betrag = preis, zins = 5, rate = 1, gesamt = preis } end })
local screen = ShopConfigScreen.new()
screen.buyButton.inputActionName = "MENU_ACCEPT"
function screen.buyButton:setInputAction(name) self.inputActionName = name; self.tastenbild = name end
screen:setStoreItem(item)
local knopf = screen.hwFinanceButton
T.eq(knopf.inputActionName, "MENU_EXTRA_2", "Knopf hat seine eigene Taste")
T.eq(knopf.tastenbild, "MENU_EXTRA_2", "das Tastenbild wird neu geladen (nicht das vom Kaufen-Knopf)")
fokus = nil
knopf.onClickCallback()
T.eq(g_gui.shown, "HWFinanzDialog", "Fenster offen")
T.ok(fokus ~= nil and fokus == HW.shop.dialog.hwfAnz, "Fokus liegt beim Oeffnen auf der Anzahlung")
local f = io.open(MOD_ROOT .. "gui/HWFinanzDialog.xml", "r"); local xml = f:read("*a"); f:close()
T.ok(string.find(xml, 'id="hwfAnz"[^>]*focusInit="onOpen"') ~= nil, "Fenster-XML: Anfangsfokus auf der Anzahlung")

-- Menueseite: auf dem ersten Eintrag fuehrt "hoch" aus der Liste zu den Reitern
reloadMod({ server = false, dedicated = false, afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end })
Stub.start()
local frame = HWMenuFrame.frame
local alt = 0
frame.hwList.shouldFocusChange = function() alt = alt + 1; return false end
frame:onFrameOpen()
frame.hwEntries = { { kopf = true, titel = "A" }, { titel = "eins" }, { titel = "zwei" }, { kopf = true, titel = "B" }, { titel = "drei" } }
frame.hwSelected = 2
T.eq(frame.hwList:shouldFocusChange("top"), true, "erster Eintrag + hoch: Liste verlassen")
T.eq(frame.hwList:shouldFocusChange("bottom"), false, "runter: die Liste rollt selbst")
frame.hwSelected = 3
T.eq(frame.hwList:shouldFocusChange("top"), false, "weiter unten + hoch: die Liste rollt selbst")
frame.hwSelected = 5
T.eq(frame.hwList:shouldFocusChange("top"), false, "erster Eintrag der zweiten Gruppe: innerhalb der Liste hoch")
T.eq(alt, 3, "sonst entscheidet die Liste des Spiels")
local verbunden = false
for _, l in ipairs(links) do if l[1] == frame.hwList and l[2] == "top" and l[3] == frame.subCategoryPaging then verbunden = true end end
T.ok(verbunden, "hoch fuehrt zu den Reitern")
frame:onFrameOpen()
frame.hwSelected = 3
alt = 0
frame.hwList:shouldFocusChange("top")
T.eq(alt, 1, "zweites Oeffnen verschachtelt nicht")
frame:onFrameClose()
FocusManager = nil

-- Finanzierungsfenster: lange Fahrzeugnamen und hohe Betraege werden verkleinert statt abgeschnitten oder ueberlappt
f = io.open(MOD_ROOT .. "gui/HWFinanzDialog.xml", "r"); local x = f:read("*a"); f:close()
for _, name in ipairs({ "hwfTitle", "hwfRowLabel", "hwfRowValue" }) do
    local profil = string.match(x, '<Profile name="' .. name .. '".-</Profile>') or ""
    T.ok(string.find(profil, 'textLayoutMode value="resize"', 1, true) ~= nil and string.find(profil, 'textMaxNumLines value="1"', 1, true) ~= nil,
        name .. ": eine Zeile, bei Bedarf kleiner")
end
