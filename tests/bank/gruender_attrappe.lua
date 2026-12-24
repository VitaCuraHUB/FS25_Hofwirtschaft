-- Gemeinsames fuer die Tests der Startpakete: TESTDATEN (nicht die Zahlen aus BankPakete.lua), Attrappen fuer
-- Maschinen, Land, Staelle, Fabriken, Spieler. Setzt die globalen Namen B, D, V, A, st, f1, conn, briefe.

Gr = {}

local function strafen(plus)
    local l = { { art = "strafe", betrag = 10000, raten = 4 }, { art = "zins", plus = 2 }, { art = "eintragBankakte" } }
    for _, x in ipairs(plus or {}) do l[#l + 1] = x end
    return l
end

local function ziel(nach, k)
    return { id = "stichtag", nach = nach, auszahlung = 0, nachfrist = { monate = 3, ab = 80 }, k = k,
        geschafft = { { art = "schuldErlass", betrag = 5000 } }, verfehlt = strafen(),
        unter50 = strafen({ { art = "rueckzahlplan", anteilRestschuld = 25, monate = 6 } }) }
end

local function paket(id, betrag, extra)
    local p = { id = id, betrag = betrag, zins = 2.0, pause = 3, laufzeit = 60, frist = 6,
        geschenk = 5000, gebuehrHalb = 4000, gebuehrSpaet = 8000, frei = true, waehle = 1 }
    for k, v in pairs(extra) do p[k] = v end
    return p
end

function Gr.pakete()
    return {
        paket("klein", 100000, { liste = { { id = "maschinenNetto", wert = 50000, allein = 40000 } },
            etappen = { alle = { ziel(6, {}) } } }),
        paket("mittel", 200000, { schwerpunkte = { "acker", "milch" },
            liste = {
                { id = "hektarEigen", wert = 4, allein = 3, sp = { "acker" } },
                { id = "tiere", wert = 10, tier = { "COW" }, sp = { "milch" } },
                { id = "tiere", wert = 30, tier = { "PIG", "SHEEP" } },
                { id = "auftraege", wert = 3 },
            },
            etappen = {
                acker = { ziel(6, { { id = "einnahmen", wert = 20000, allein = 10000 } }) },
                milch = {
                    { id = "jahrespruefung", nach = 3, k = { { id = "einnahmen", wert = 6000 } },
                        verfehlt = { { art = "zins", plus = 2 } } },
                    ziel(6, { { id = "einnahmen", wert = 5000, quelle = "produkte" } }),
                },
            } }),
        paket("gross", 300000, { frei = false, waehle = 2,
            liste = { { id = "tiere", wert = 20, tier = { "PIG", "SHEEP" } }, { id = "fabrikenBesitz", wert = 2 } },
            etappen = { alle = { ziel(6, {}) } } }),
    }
end

function Gr.setup(o)
    o = o or {}
    reloadMod{ keepFiles = o.keepFiles }
    g_currentMission.missionInfo.isValid = o.welt == "alt"
    for _, farm in ipairs(g_farmManager.farms) do
        farm.players = { { uniqueUserId = farm.farmId == 1 and "spieler-a" or "spieler-b" } }
    end
    if not o.keepFiles then VFS = {} end
    Gr.ueberwiesen = 0
    TransferMoneyEvent = { run = function() Gr.ueberwiesen = Gr.ueberwiesen + 1 end }
    g_farmManager.getFarmByUserId = function() return Bank.farm(1) end
    g_currentMission.placeableSystem = { placeables = {} }
    g_currentMission.vehicleSystem.vehicles = {}
    g_currentMission.animalSystem = { getTypeByIndex = function(_, i) return { name = ({ "COW", "PIG", "SHEEP", "CHICKEN" })[i] } end }
    local felder, besitz = {}, {}
    for i = 1, 40 do felder[i] = { id = i, areaInHa = 0.5, price = 30000 } end
    g_farmlandManager = { besitz = besitz, getFarmlands = function() return felder end,
        getFarmlandOwner = function(_, id) return besitz[id] or 0 end,
        getFarmlandById = function(_, id) return felder[id] end,
        setLandOwnership = function(_, id, farmId) besitz[id] = farmId ~= 0 and farmId or nil end,
        getFarmlandIdAtWorldPosition = function(_, x) return x end }
    Stub.start()
    B, D, V, A, f1 = HWBank, HWBank.darlehen, HWBank.verzug, HWBank.akte, Bank.farm(1)
    if not o.echt then
        B.PAKETE, B.GESICHTER = Gr.pakete(), { "alle", "acker", "milch" }
    end
    g_currentMission.vehicleSystem.vehicles = {}
    HWBankBonitaet.zufall = function() return 0 end
    HW.settings.setOn("B4", false)
    Bank.ohneEinfuehrung()
    st = B.hof(1)
    if not o.keepFiles then f1.money = 100000 end
    conn = Stub.newConnection(1, false)
    briefe = {}
    local orig = B.post.brief
    B.post.brief = function(farmId, s, zelle) briefe[#briefe + 1] = zelle; return orig(farmId, s, zelle) end
end

function Gr.meldung(key, c)
    c = c or conn
    for i = #c.sent, 1, -1 do
        local pk = c.sent[i]
        if pk.className == "HWNoticeEvent" and pk.event.textKey == key then return HW.codec.decode(pk.event.argText) or {} end
    end
    return nil
end
function Gr.brief(key)
    for _, z in ipairs(briefe) do
        if z.key == key then return z end
    end
    return nil
end
-- ohne Angabe die ersten Versprechen der Liste
function Gr.args(paket_, sp, v)
    local args = { paket = paket_, schwerpunkt = sp }
    local def = D.paket(paket_)
    if def ~= nil then
        local liste = D.liste(def, sp or "alle")
        for i = 1, def.waehle or 0 do args["v" .. i] = v ~= nil and v[i] or (liste[i] ~= nil and D.kritName(liste[i]) or nil) end
    end
    return args
end
function Gr.waehle(paket_, sp, c, v) return D.waehlen(1, Gr.args(paket_, sp, v), c or conn) end
function Gr.darl() return st.gruend.d end
function Gr.vertrag(art)
    for _, f in ipairs(st.fz) do
        if f.gr == (art or 1) then return f end
    end
end
function Gr.land(ha)
    for i = 1, 40 do g_farmlandManager.besitz[i] = i <= ha * 2 and 1 or nil end
end
function Gr.gebaeude(o, farmId)
    o.ownerFarmId = farmId or 1
    o.getSellPrice = o.getSellPrice or function() return 0 end
    table.insert(g_currentMission.placeableSystem.placeables, o)
    return o
end
function Gr.stall(art, zahl, farmId)
    local o = Gr.gebaeude({ spec_husbandryAnimals = {} }, farmId)
    function o:getAnimalTypeIndex() return art end
    function o:getNumOfAnimals() return zahl end
    return o
end
function Gr.fabrik()
    return Gr.gebaeude({ spec_productionPoint = { productionPoint = { activeProductions = {} } } })
end
function Gr.maschine(wert, id, farmId, extra)
    local v = { configFileName = "data/vehicles/test/m.xml", ownerFarmId = farmId or 1, uniqueId = id, price = wert }
    function v:getSellPrice() return wert end
    function v:getOwnerFarmId() return self.ownerFarmId end
    function v:getName() return id end
    for k, x in pairs(extra or {}) do v[k] = x end
    table.insert(g_currentMission.vehicleSystem.vehicles, v)
    return v
end
function Gr.buche(betrag, statistik, farmId)
    g_currentMission:addMoney(betrag, farmId or 1, MoneyType.register(statistik, statistik), true, true)
end
-- n aktive Monate, je Monat "umsatz" Ernteerloes
function Gr.monate(n, umsatz)
    for _ = 1, n do
        if umsatz ~= nil and umsatz > 0 then Bank.einnahme(1, umsatz) end
        Stub.nextMonth(1)
    end
end

-- alles, was der Abschnitt und die Bankpost zeigen, als Text - ueber denselben Weg wie die Menueseite (rowTexts):
-- der ging frueher am Test vorbei, und Ueberschriften mit eingesetzten Zahlen blieben im Spiel leer
function Gr.alleTexte()
    local out = {}
    local function zeile(r)
        for _, x in ipairs(HW.menu.rowTexts(r, HW.month())) do
            T.ok(x.c1 ~= nil and x.c1 ~= "", "Zeile hat links einen Text: " .. tostring(type(r.text) == "table" and r.text.key or r.text or r[1]))
            if r.w ~= nil then T.ok(x.c2 ~= nil and x.c2 ~= "", "Zeile hat rechts einen Wert: " .. tostring(x.c1)) end
            T.ok((tostring(x.c1) .. tostring(x.c2)):find("[%.,]%d%d%d%d") == nil, "keine Zahl mit langem Rest: " .. tostring(x.c2))
            out[#out + 1] = tostring(x.c1) .. " : " .. tostring(x.c2) .. " : " .. tostring(x.c3)
        end
    end
    for _, z in ipairs(D.zeilen(1)) do
        zeile(z)
        for _, r in ipairs(z.zeilen or {}) do zeile(r) end
        for _, k in ipairs(z.aktionen or {}) do out[#out + 1] = HW.menu.cell(k.titel) .. " " .. HW.menu.cell(k.folge) end
    end
    for _, zelle in ipairs(briefe) do
        if tostring(zelle.key):find("hw_bank_gr_", 1, true) then out[#out + 1] = HW.menu.cell(zelle) end
    end
    return table.concat(out, "\n")
end
function Gr.sauber(was)
    local t = Gr.alleTexte()
    T.ok(t ~= "" and t:find("%%[sd]") == nil and t:find("hw_bank_", 1, true) == nil, was .. ": " .. t)
end
