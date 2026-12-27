-- Seite "Foerderung", Spieler-PC: ohne Daten, mit Karten, nach dem Hofwechsel, XML gegen die IDs im Lua, Red Tapes
-- Unterseiten. Die Fenster-Elemente sind Attrappen; das Aussehen prueft nur das Spiel.
local function element()
    local e = { visible = true, text = "", absSize = { 0.2, 0.01 } }
    function e:setText(t) self.text = t end
    function e:setVisible(v) self.visible = v end
    function e:setTextColor(r, g, b, a) self.textColor = { r, g, b, a } end
    function e:setImageFilename(f) self.image = f end
    function e:setSize(w) self.width = w end
    return e
end
local function zelle()
    local c = { els = {} }
    function c:getAttribute(name) self.els[name] = self.els[name] or element() return self.els[name] end
    return c
end
local gesendet
local function neu(opts)
    opts = opts or { server = false, dedicated = false }
    opts.pg = true
    reloadMod(opts)
    gesendet = {}
    HW.net.sendAction = function(modul, name, args) gesendet[#gesendet + 1] = { modul = modul, name = name, args = args } return true end
    PG.client = nil
end
local function seite()
    local f = HWFoerder.createFrame()
    f.hwfList = { reloadData = function(self) self.neu = (self.neu or 0) + 1 end, setSelectedIndex = function(self, i) self.sel = i end }
    f.hwfHeaderText, f.hwfLeer = element(), element()
    HWFoerder.frame = f
    return f
end
local function karte(id, reiter, extra)
    local k = { id = id, reiter = reiter, sorte = "testen", titel = "Geraet " .. id, von = "hw_pgs_von_haendler", bekommst = "hw_pgs_bek_waise",
        tust = "hw_pgs_tust_nichts", bis = "hw_pgs_bis_dauer", ende = "hw_pgs_ende_testen_ohne", status = "neu",
        knoepfe = { { aktion = "annehmen", titel = "hw_pgs_btn_annehmen", frage = { key = "hw_pgs_frage_geld", "X" }, recht = "BUY_VEHICLE" } } }
    for key, v in pairs(extra or {}) do k[key] = v end
    return k
end
local function liefere(farmId, karten) HW.modules.pg.applyState(farmId, HW.codec.encode({ karten = karten })) end

-- ------------------------------------------------------------------ ohne Daten
neu()
local f = seite()
f:onFrameOpen()
T.eq(gesendet[1].name, "oeffnen", "beim Oeffnen angefordert")
T.eq(f:getNumberOfItemsInSection(), 0, "keine Karte"); T.ok(f.hwfLeer.visible, "Satz sichtbar")
T.ok(string.find(f.hwfLeer.text, "geladen", 1, true) ~= nil, f.hwfLeer.text)
T.eq(#f:getMenuButtonInfo(), 1, "nur Zurueck")
T.eq(f:getCellTypeForItemInSection(f.hwfList, 1, 0), "karte", "Index 0 liefert eine Zellenart")
f:populateCellForItemInSection(f.hwfList, 1, 0, zelle())
f:onListSelectionChanged(f.hwfList, 1, 0)
T.ok(true, "Index 0 wirft nicht")
liefere(1, {})
T.ok(string.find(f.hwfLeer.text, "kein Angebot", 1, true) ~= nil, "leerer Reiter Angebote: " .. f.hwfLeer.text)
f:onClickTab2(); T.ok(string.find(f.hwfLeer.text, "nichts", 1, true) ~= nil, f.hwfLeer.text)
f:onClickTab3(); T.ok(string.find(f.hwfLeer.text, "Zuschuss", 1, true) ~= nil, f.hwfLeer.text)

-- ------------------------------------------------------------------ Karten, Auswahl, Knoepfe
f:onClickTab1()
liefere(1, { karte("A", "angebot"), karte("B", "angebot"), karte("C", "laeuft") })
T.eq(f:getNumberOfItemsInSection(), 2, "nur dieser Reiter"); T.ok(not f.hwfLeer.visible, "kein Satz")
f:onListSelectionChanged(f.hwfList, 1, 2)
liefere(1, { karte("N", "angebot"), karte("A", "angebot"), karte("B", "angebot") })
T.eq(f:hwfKarte().id, "B", "neue Daten: Auswahl bleibt bei derselben Karte"); T.eq(f.hwfList.sel, 3, "Liste folgt")
local b = f:getMenuButtonInfo()
T.eq(#b, 2, "Zurueck und Annehmen"); T.eq(b[2].text, "Annehmen", "Knopftext"); T.ok(not b[2].disabled, "mit Recht")
Stub.dialog = nil
b[2].callback()
T.eq(Stub.dialog.text, "Förderung „X“ annehmen?", "Rueckfrage vor dem Senden")
local n = #gesendet
Stub.dialog.cb(false); T.eq(#gesendet, n, "Nein sendet nichts")
Stub.dialog.cb(true)
T.eq(gesendet[#gesendet].name, "annehmen", "Ja sendet"); T.eq(gesendet[#gesendet].args.id, "B", "mit der Kennung")
n = #gesendet
Stub.dialog = nil; f:onDoppelklick(); T.ok(Stub.dialog ~= nil, "Doppelklick fragt auch")
g_currentMission.ownFarmId = 2
Stub.dialog.cb(true); T.eq(#gesendet, n, "Hof gewechselt, waehrend der Dialog offen war: nichts")
g_currentMission.ownFarmId = 1

-- ohne Recht: grau, kein Dialog
HW.menu.darf = function(r) return r == nil end
f:hwfUpdateButtons()
T.ok(f:getMenuButtonInfo()[2].disabled, "ohne Recht grau")
Stub.dialog, Stub.info = nil, nil
f:getMenuButtonInfo()[2].callback()
T.eq(Stub.dialog, nil, "keine Rueckfrage"); T.ok(Stub.info ~= nil, "nennt den Grund")

-- ------------------------------------------------------------------ Karte fuellen: Balken, grau, Haken
liefere(1, { karte("A", "angebot", { status = "gesperrt", grund = "hw_pg_passt_tiere", balken = { ist = 1, soll = 2, text = "t" } }),
    karte("B", "angebot", { status = "geschafft", sorte = "aufgabe", revier = "feld", balken = { ist = 1.5, soll = 3, text = "1,5 von 3 ha" } }) })
local c = zelle()
f:populateCellForItemInSection(f.hwfList, 1, 1, c)
T.ok(c.els.schleier.visible and c.els.grund.visible, "gesperrt: grau mit Grund"); T.ok(not c.els.balkenBg.visible, "gesperrt: kein Balken")
T.ok(c.els.grund.text ~= "", c.els.grund.text); T.ok(not c.els.haken.visible, "kein Haken")
f:populateCellForItemInSection(f.hwfList, 1, 2, c)          -- dieselbe Zelle wiederverwendet
T.ok(not c.els.schleier.visible and not c.els.grund.visible, "Schleier wieder weg")
T.eq(c.els.wort.text, "Geschafft", "Wort"); T.ok(c.els.haken.visible, "Haken")
T.near(c.els.balken.width, 0.1, "halber Balken"); T.eq(c.els.balkenText.text, "1,5 von 3 ha", "Klartext")
T.ok(string.find(c.els.von.text, "Feld", 1, true) ~= nil, c.els.von.text)
T.eq(c.els.w2.text, "Nichts, einfach ausprobieren", "Zeile Du tust")
T.eq(HWFoerder.wort({ id = "x", sorte = "testen", status = "neu" }), "hw_pgs_wort_testen", "Testen")
T.eq(select(2, HWFoerder.wort({ id = "x", sorte = "aufgabe", status = "endet" })), "endet", "endet bald ist gelb")

-- ------------------------------------------------------------------ nach dem Hofwechsel
liefere(1, { karte("A1", "angebot"), karte("B1", "angebot") })
f:onListSelectionChanged(f.hwfList, 1, 2)
liefere(2, { karte("Z2", "angebot") })
T.eq(f:hwfKarte().id, "B1", "Daten eines anderen Hofs aendern nichts")
n = #gesendet
g_currentMission.ownFarmId = 2
HW.menu.changed()                      -- so meldet der Kern den Hofwechsel
T.eq(f:getNumberOfItemsInSection(), 1, "Karten des neuen Hofs"); T.eq(f:hwfKarte().id, "Z2", "Auswahl oben")
T.eq(#gesendet, n + 1, "neuer Stand angefordert"); T.eq(gesendet[#gesendet].name, "oeffnen", "oeffnen")
g_currentMission.ownFarmId = 0
HW.menu.changed()
T.eq(f:getNumberOfItemsInSection(), 0, "ohne Hof keine Karte"); T.ok(string.find(f.hwfLeer.text, "Ohne Hof", 1, true) ~= nil, f.hwfLeer.text)
T.eq(#gesendet, n + 1, "ohne Hof wird nichts angefordert")
g_currentMission.ownFarmId = 1
f:onFrameClose()
T.eq(HW.menu.onChanged, nil, "geschlossen: keine Rueckrufe")
local vorher = f.hwfList.neu
liefere(1, { karte("A1", "angebot") })
T.eq(f.hwfList.neu, vorher, "geschlossene Seite wird nicht neu gezeichnet")

-- ------------------------------------------------------------------ XML gegen Lua
local function datei(rel)
    local h = assert(io.open(MOD_ROOT .. rel, "rb"))
    local s = h:read("*a")
    h:close()
    return s
end
local ids, namen, profile, rueckrufe, listen = {}, {}, {}, {}, {}
for key, v in pairs(readXmlFlat(MOD_ROOT .. "gui/HWFoerderFrame.xml")) do
    if string.sub(key, -3) == "#id" then ids[v] = true
    elseif string.sub(key, -5) == "#name" then namen[v] = true
    elseif string.sub(key, -8) == "#profile" then profile[v] = true
    elseif string.sub(key, -8) == "#onClick" or string.sub(key, -14) == "#onDoubleClick" then rueckrufe[v] = true
    elseif string.sub(key, -14) == "#dataElementId" then listen[v] = true end
end
local lua = datei("scripts/programme/PGSeite.lua")
local zahl = 0
for name in string.gmatch(lua, '[^%w_]e%("([%a]+[%d]*)"%)') do zahl = zahl + 1 T.ok(namen[name], "XML hat das Feld " .. name) end
T.ok(zahl >= 12, "Felder gefunden: " .. zahl)
for i = 1, 4 do T.ok(namen["w" .. i] and namen["l" .. i], "vier Zeilen " .. i) end
for name in pairs(namen) do
    -- Kartenarten und die nummerierten Bildplaetze (im Lua zusammengesetzt, geprueft in test_20)
    if not string.match(name, "^karte") and name ~= "background" and name ~= "hwFoerderFrame" and not string.match(name, "^[wl]%d$")
        and not string.match(name, "^gbild%d$") and not string.match(name, "^gname%d$") then
        T.ok(string.find(lua, 'e("' .. name .. '")', 1, true) ~= nil, "Lua fuellt " .. name)
    end
end
for _, id in ipairs({ "hwfHeaderText", "hwfList", "hwfLeer", "currentBalanceText", "shopMoneyBox", "shopMoneyBoxBg", "subCategoryBox",
    "subCategoryPaging" }) do
    T.ok(ids[id] and string.find(lua, "self." .. id, 1, true) ~= nil, "ID in XML und Lua: " .. id)
end
for i = 1, #HWFoerder.TABS do T.ok(ids["subCategoryTabs[" .. i .. "]"], "Reiter " .. i) end
for id in pairs(listen) do T.ok(ids[id], "Rollbalken zeigt auf " .. id) end
local frame = HWFoerder.createFrame()
for name in pairs(rueckrufe) do T.ok(type(frame[name]) == "function", "Rueckruf vorhanden: " .. name) end
local eigene = {}
for name in string.gmatch(datei("gui/foerderProfiles.xml"), '<Profile name="([%w_]+)"') do eigene[name] = true end
for name in pairs(profile) do
    T.ok(eigene[name] or string.sub(name, 1, 5) == "fs25_" or name == "baseReference" or name == "emptyPanel", "Profil bekannt: " .. name)
end
for name in pairs(eigene) do
    T.ok(profile[name] or string.find(datei("gui/foerderProfiles.xml"), 'extends="' .. name .. '"', 1, true) ~= nil, "Profil benutzt: " .. name)
end

-- Texte: jeder Schluessel da, deutsch und englisch gleich, gleiche Platzhalter, passt in die Zeile
local function texte(lang)
    local out = {}
    for name, t in string.gmatch(datei("l10n/parts/pgs_" .. lang .. ".xml"), '<text name="([^"]+)" text="([^"]*)"') do out[name] = t end
    return out
end
local de, en = texte("de"), texte("en")
local function platzhalter(s) local p = {} for x in string.gmatch((string.gsub(s, "%%%%", "")), "%%[%.%d]*[sdf]") do p[#p + 1] = x end return table.concat(p) end
for name, t in pairs(de) do
    T.ok(en[name] ~= nil and platzhalter(en[name]) == platzhalter(t), "englisch passt: " .. name)
    T.eq(string.sub(name, 1, 7), "hw_pgs_", "Vorsatz")
    if string.match(name, "_tust") or string.match(name, "_bek") or string.match(name, "_ende") or string.match(name, "_bis") then
        for _, s in ipairs({ t, en[name] or "" }) do
            T.ok(HW.menu.textWidth(s, 18) <= 1025, "passt in die Zeile: " .. name .. " (" .. math.floor(HW.menu.textWidth(s, 18)) .. ")")
        end
    end
end
for name in pairs(en) do T.ok(de[name] ~= nil, "nur englisch: " .. name) end
for _, rel in ipairs({ "scripts/programme/PGKarten.lua", "scripts/programme/PGSeite.lua", "gui/HWFoerderFrame.xml" }) do
    for key in string.gmatch(datei(rel), "hw_pgs_[%w_]+") do
        if string.sub(key, -1) ~= "_" and key ~= "hw_pgs_rt" then T.ok(de[key] ~= nil, "Text vorhanden: " .. key) end
    end
end

-- ------------------------------------------------------------------ Red Tapes Unterseiten 2 und 6
neu()
T.eq(PGRT.ziel(2, 1), 3, "vorwaerts ueber 2"); T.eq(PGRT.ziel(2, 3), 1, "rueckwaerts ueber 2")
T.eq(PGRT.ziel(6, 5), 1, "vorwaerts ueber 6"); T.eq(PGRT.ziel(6, 1), 5, "rueckwaerts ueber 6"); T.eq(PGRT.ziel(4, 2), 4, "sichtbar bleibt")
local menu = {}
FS25_RedTape.MenuRedTape = menu
T.ok(not PGRT.install(), "ohne die Funktionen: Seiten bleiben"); T.ok(not PGRT.aus(), "aus")
local gezeigt
function menu:updateContent() gezeigt = self.subCategoryPaging.state end
function menu:onFrameOpen() for _, tab in pairs(self.subCategoryTabs) do tab:setVisible(true) end self:updateContent() end
local m = setmetatable({ subCategoryTabs = {}, subCategoryBox = { maxFlowSize = 1, invalidateLayout = function() end },
    subCategoryPaging = { state = 2, getState = function(s) return s.state end, setState = function(s, i) s.state = i end,
        setSize = function() end } }, { __index = menu })
for i = 1, 6 do m.subCategoryTabs[i] = element() end
g_pixelSizeScaledX = g_pixelSizeScaledX or 0.001
T.ok(PGRT.install(), "Haken gesetzt")
HWFoerder.installed = false
m:onFrameOpen()
T.eq(gezeigt, 2, "ohne unsere Seite bleibt Red Tape, wie es ist"); T.ok(m.subCategoryTabs[2].visible, "Reiter sichtbar")
HWFoerder.installed = true
m:onFrameOpen()
T.ok(gezeigt ~= 2 and gezeigt ~= 6, "nie auf einer ausgeblendeten Seite: " .. tostring(gezeigt))
T.ok(not m.subCategoryTabs[2].visible and not m.subCategoryTabs[6].visible, "Reiter 2 und 6 weg")
T.ok(m.subCategoryTabs[1].visible and m.subCategoryTabs[5].visible, "die anderen bleiben")
m.subCategoryPaging.state = 1; m:updateContent(); m.subCategoryPaging.state = 2; m:updateContent()
T.eq(gezeigt, 3, "Blaettern springt weiter")
HW.settings.values["P1|rtSeitenAus"] = 0
T.eq(HW.settings.get("P1", "rtSeitenAus"), 0, "Schalter gelesen")
m.subCategoryPaging.state = 2; m:onFrameOpen()
T.eq(gezeigt, 2, "abgeschaltet: Seite wie gewohnt"); T.ok(m.subCategoryTabs[2].visible, "Reiter wieder da")
