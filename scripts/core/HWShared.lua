-- FS25_Hofwirtschaft - gemeinsame Dienste ZWISCHEN Modulen (Vertrag v3). Gehoert dem Kern.
-- Module rufen sich nie direkt. Was ein Modul von einem anderen wissen muss, laeuft ueber diese Dienste.
-- Fehlt das liefernde Modul (aus, nicht geladen), gilt der genannte Vorgabewert - nichts wirft.
--
--   HW.facts.register("<id>", "mahnstufe", function(farmId) return 0 end)    S  Tatsache liefern
--   HW.facts.get("mahnstufe", farmId [, vorgabe])                             S  Tatsache lesen
--   HW.dunning.level(farmId) -> 0..3                                          S  Mahnstufe der Bank (Vorgabe 0)
--   HW.tuev.freistellen(farmId, uniqueId, bisMonat)                           S  Fahrzeug bis Monat HU-frei (btr -> rl)
--   HW.tuev.bestanden(farmId) -> boolean                                      S  Hof hat eine gueltige HU, keine offene Verwarnung
--   HW.tuev.freiBis(farmId, uniqueId) -> Monat | nil                          S  Freistellung eines Fahrzeugs lesen
-- Bekannte Tatsachen: "mahnstufe" (bank), "kreditsperre" (bank).

HW.facts = { providers = {} }

function HW.facts.register(modulId, name, fn)
    if type(name) ~= "string" or type(fn) ~= "function" then return false end
    HW.facts.providers[name] = { modul = modulId, fn = fn }
    return true
end

function HW.facts.get(name, farmId, vorgabe)
    local p = HW.facts.providers[name]
    if p == nil or HW.state() ~= "normal" then return vorgabe end
    if HW.modules[p.modul] ~= nil and not HW.isModuleOn(p.modul) then return vorgabe end
    local ok, v = pcall(p.fn, farmId)
    if not ok then
        HW.warnOnce("fact:" .. name, "Tatsache " .. name .. " von " .. tostring(p.modul) .. " wirft: " .. tostring(v))
        return vorgabe
    end
    if v == nil then return vorgabe end
    return v
end

HW.dunning = {}
function HW.dunning.level(farmId)
    local v = tonumber(HW.facts.get("mahnstufe", farmId, 0)) or 0
    if v < 0 then v = 0 end
    if v > 3 then v = 3 end
    return math.floor(v)
end

HW.tuev = {}

local function rlOn()
    return HW.rl ~= nil and HW.modules.rl ~= nil and HW.isModuleOn("rl") and HW.state() == "normal"
end

function HW.tuev.freistellen(farmId, uniqueId, bisMonat)
    if not HW.isServer() or not rlOn() or type(HW.rl.huFrei) ~= "function" or uniqueId == nil then return false end
    local monate = (tonumber(bisMonat) or HW.month()) - HW.month()
    if monate <= 0 then return false end
    local ok, res = pcall(HW.rl.huFrei, farmId, uniqueId, monate)
    return ok and res == true
end

function HW.tuev.freiBis(farmId, uniqueId)
    if not rlOn() or type(HW.rl.huZustand) ~= "function" then return nil end
    local ok, st = pcall(HW.rl.huZustand, farmId)
    if not ok or type(st) ~= "table" or type(st.huFrei) ~= "table" then return nil end
    local m = st.huFrei[tostring(uniqueId)]
    if m ~= nil and m > HW.month() then return m end
    return nil
end

function HW.tuev.bestanden(farmId)
    if not rlOn() or type(HW.rl.huZustand) ~= "function" then return false end
    local ok, st = pcall(HW.rl.huZustand, farmId)
    if not ok or type(st) ~= "table" then return false end
    for _ in pairs(st.warn or {}) do return false end       -- offene HU-Verwarnung: kein Rabatt
    local now = HW.month()
    for _, m in pairs(st.bestanden or {}) do
        if type(m) == "number" and now - m < 12 then return true end
    end
    return false
end
