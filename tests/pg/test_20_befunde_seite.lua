-- Befunde zur Seite "Foerderung": Rueckfrage mit RedTape-Namen, alle Bilder mit Namen, Ersatzzeichen, Name einer
-- Vorfuehrung, Dezember als Auszahlungsmonat, Umbruch statt Abschneiden.
local P1 = 1101
local function neu(opts)
    opts = opts or {}
    opts.pg = true
    opts.afterCore = Stub.pgAfterCore
    reloadMod(opts)
    Stub.start()
    PG.angebote, PG.leihen, PG.waisen, PG.p8Karten, PG.geraete, AMT = nil, nil, nil, nil, nil, nil
end
local function scheme(id, index, props) return { id = id, schemeIndex = index, farmId = 1, tier = 3, props = props or {}, vehicles = {} } end
local function nach(karten, id) for _, k in ipairs(karten) do if k.id == id then return k end end end
local function element()
    local e = { visible = true, text = "", absSize = { 0.2, 0.01 } }
    function e:setText(t) self.text = t end
    function e:setVisible(v) self.visible = v end
    function e:setTextColor() end
    function e:setImageFilename(f) self.image = f end
    function e:setSize(w) self.width = w end
    return e
end
local function zelle()
    local c = { els = {} }
    function c:getAttribute(name) self.els[name] = self.els[name] or element() return self.els[name] end
    return c
end
local function laden(path, name)
    g_storeManager.items[path] = { name = name, xmlFilename = path, imageFilename = path .. ".dds", brandIndex = 2, categoryNames = {} }
end

-- ------------------------------------------------------------------ 1: RedTape-Name in Rueckfrage (Annehmen, Beenden)
neu()
g_i18n.texts.FS25_RedTape.rt_scheme_a = "Natuerlicher Duenger"
PG.angebote = function() return { { scheme = scheme("A", 1, {}) } } end
g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[1] = { scheme("L", 1, {}) }
local k = PG.karten(1)
local a, l = nach(k, "A"), nach(k, "L")
T.eq(HW.menu.cell(a.titel), "Natuerlicher Duenger", "Titel")
local frage = HW.menu.cell(a.knoepfe[1].frage)
T.ok(string.find(frage, "Natuerlicher Duenger", 1, true) ~= nil and not string.find(frage, "rt_scheme", 1, true), "Annehmen: " .. frage)
frage = HW.menu.cell(l.knoepfe[1].frage)
T.ok(string.find(frage, "Natuerlicher Duenger", 1, true) ~= nil and not string.find(frage, "rt_scheme", 1, true), "Beenden: " .. frage)

-- ------------------------------------------------------------------ 2: alle Geraete mit Bild und Namen
neu()
laden("data/d.xml", "Drescher Gross"); laden("data/s.xml", "Schneidwerk Breit")
PG.geraete = function() return { { pfad = "data/d.xml", name = "Fendt Drescher Gross" }, { pfad = "data/s.xml", name = "Fendt Schneidwerk Breit" } } end
PG.angebote = function() return { { scheme = scheme("A1", P1, { titel = "D", namen = "D", monate = "1", listenpreis = "1000" }), prog = PG.progFuerIndex(P1) } } end
local karte = PG.karten(1)[1]
T.eq(karte.bilder and #karte.bilder, 2, "zwei Bilder"); T.eq(karte.bild, "data/d.xml", "bild ist das erste")
HW.modules.pg.applyState(1, HW.modules.pg.encodeState(1))
local f = HWFoerder.createFrame()
f.hwfKarten = HWFoerder.karten(1, "angebot")
T.eq(f:getCellTypeForItemInSection(nil, 1, 1), "karteMehr", "hohe Karte mit Bildleiste")
local c = zelle()
f:populateCellForItemInSection(nil, 1, 1, c)
T.eq(c.els.gbild1 and c.els.gbild1.image, "data/d.xml.dds", "Bild 1"); T.eq(c.els.gbild2 and c.els.gbild2.image, "data/s.xml.dds", "Bild 2")
T.eq(c.els.gname2 and c.els.gname2.text, "Fendt Schneidwerk Breit", "voller Name darunter")
T.ok(c.els.gbild2 and c.els.gbild2.visible and c.els.gbild3 and not c.els.gbild3.visible, "nur belegte Plaetze")
local viele = {}
for i = 1, 10 do viele[i] = { pfad = "x", name = "G" .. i } end
T.ok(HWFoerder.plaetze ~= nil, "Plaetze vorhanden")
if HWFoerder.plaetze then T.eq(#HWFoerder.plaetze(viele), 8, "acht Plaetze"); T.eq(HWFoerder.plaetze(viele)[8].name, "G8 + G9 + G10", "kein Name geht verloren") end

-- ------------------------------------------------------------------ 3: ohne Bild ein Zeichen, nie leer
neu()
local f3 = HWFoerder.createFrame()
for _, fall in ipairs({ { { sorte = "geld", revier = "feld" }, "Feld" }, { { sorte = "geld", revier = "tiere" }, "Tier" },
    { { sorte = "geld" }, "Geld" }, { { sorte = "testen", revier = "feld" }, "Neutral" } }) do
    local x = fall[1]
    x.id, x.status, x.titel = "z", "neu", "t"
    f3.hwfKarten = { x }
    local z = zelle()
    f3:populateCellForItemInSection(nil, 1, 1, z)
    T.ok(z.els.bild.visible and string.find(z.els.bild.image or "", "zeichen" .. fall[2] .. ".dds", 1, true) ~= nil,
        "Zeichen " .. fall[2] .. ": " .. tostring(z.els.bild.image))
    local h = io.open(MOD_ROOT .. "images/zeichen" .. fall[2] .. ".dds", "rb")
    T.ok(h ~= nil, "Datei da: " .. fall[2])
    if h then h:close() end
end

-- ------------------------------------------------------------------ 4: Vorfuehrung ohne titel/namen
neu()
laden("data/t.xml", "Vario 1050"); laden("data/u.xml", "Maehwerk")
local demo = scheme("D", 6, { vehicleToSpawn1 = "data/t.xml", vehicleToSpawn2 = "data/u.xml", endMonth = tostring(HW.month() + 3) })
g_currentMission.RedTape.SchemeSystem.activeSchemesByFarm[1] = { demo }
PG.leihen = function() return { { scheme = demo, ende = HW.month() + 3, preis = 30000 } } end
local d = nach(PG.karten(1), "D")
local name = "Fendt Vario 1050 + Fendt Maehwerk"
T.ok(string.find(HW.menu.cell(d.bekommst), name, 1, true) ~= nil, "Zeile: " .. HW.menu.cell(d.bekommst))
for _, kn in ipairs(d.knoepfe) do
    T.ok(string.find(HW.menu.cell(kn.frage), name, 1, true) ~= nil, "Rueckfrage nennt die Geraete: " .. HW.menu.cell(kn.frage))
end
T.eq(#(d.bilder or {}), 2, "beide Bilder auch ohne PG.geraete")
-- auch ohne Shopeintrag steht etwas da
g_storeManager.items["data/t.xml"], g_storeManager.items["data/u.xml"] = nil, nil
g_i18n.texts.FS25_RedTape.rt_scheme_a = "Programm A"
demo.schemeIndex = 6
d = nach(PG.karten(1), "D")
T.ok(string.find(HW.menu.cell(d.knoepfe[1].frage), "^ ") == nil, "Rueckfrage nie ohne Namen: " .. HW.menu.cell(d.knoepfe[1].frage))

-- ------------------------------------------------------------------ 5: ausgezahlt wird im Dezember
neu()
for _, key in ipairs({ "hw_pgs_ende_kultur", "hw_pgs_ende_kultur_masch", "hw_pgs_rt10_ende" }) do
    local t = HW.menu.text(key)
    T.ok(string.find(t, "Dezember", 1, true) ~= nil and not string.find(t, "Januar", 1, true), key .. ": " .. t)
end

-- ------------------------------------------------------------------ 6: umbrechen statt abschneiden
neu()
local kurz = { id = "k", sorte = "geld", status = "neu", titel = "Kurz", bekommst = "a", tust = "b", bis = "c", ende = "d" }
local lang = { id = "l", sorte = "geld", status = "neu", titel = "Kurz", bekommst = string.rep("Geraetename ", 14), tust = "b", bis = "c", ende = "d" }
local f6 = HWFoerder.createFrame()
f6.hwfKarten = { kurz, lang }
T.eq(f6:getCellTypeForItemInSection(nil, 1, 1), "karte", "kurz: drei je Bildschirm")
T.eq(f6:getCellTypeForItemInSection(nil, 1, 2), "karteLang", "lang: hoehere Karte")
local function datei(rel) local h = assert(io.open(MOD_ROOT .. rel, "rb")) local s = h:read("*a") h:close() return s end
local prof = datei("gui/foerderProfiles.xml")
local text = string.match(prof, '<Profile name="hwfText".-</Profile>')
T.ok(string.find(text, '<textMaxNumLines value="2"', 1, true) ~= nil, "Texte duerfen zweizeilig sein")
local xml = datei("gui/HWFoerderFrame.xml")
for _, art in ipairs({ "karte", "karteLang", "karteMehr" }) do
    T.ok(string.find(xml, 'name="' .. art .. '">', 1, true) ~= nil, "Kartenart im XML: " .. art)
end
