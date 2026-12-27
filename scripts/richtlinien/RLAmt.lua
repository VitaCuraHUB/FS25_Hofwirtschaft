-- FS25_Hofwirtschaft - Modul 1 Richtlinien (rl): was bisher nur auf RedTapes Seite stand.
--  * Post: Verwarnung, Bussgeld und Auszahlung von RedTape (statt Ereignisprotokoll)
--  * Bruecke hofMenu.feld.hw: je Feld die letzten Ernten und der Fruchtwechsel
--  * RedTapes Seite ausblenden (pageEnablingPredicates, nie updatePages), Schalter in der Verwaltung
-- Im Spiel UNGETESTET. Nur ASCII.

local RL = HW.rl
local C = RL.calc
local D = RL.daten

-- ------------------------------------------------------------------ Post

-- Name als Textschluessel, damit der Spieler-PC ihn in seiner Sprache zeigt
local function textSchluessel(name)
    return type(name) == "string" and (string.sub(name, 1, 3) == "rt_" or string.sub(name, 1, 3) == "hw_")
end

local function post(farmId, key, args, art)
    if not (HW.isServer() and HW.state() == "normal" and HW.vehicles.isRealFarm(farmId)) then return end
    HW.heute.merk(farmId, key, args, art)
end

local function regelName(policyIndex)
    local policies = HW.access.env(HW.access.RT, "RTPolicies")
    local info = type(policies) == "table" and policies[policyIndex] or nil
    local name = info ~= nil and info.name or nil
    if textSchluessel(name) then return name end
    return "?"
end

local function programmName(scheme)
    local schemes = HW.access.env(HW.access.RT, "RTSchemes")
    local info = type(schemes) == "table" and scheme ~= nil and schemes[scheme.schemeIndex] or nil
    if info ~= nil and textSchluessel(info.name) then return info.name end
    local ok, n = pcall(function() return scheme:getName() end)
    return ok and tostring(n) or "?"
end

-- nur RedTapes eigene Regeln: unsere melden Verwarnung und Bussgeld schon selbst in die Post
local function rtRegel(idx) return type(idx) == "number" and idx >= 1 and idx <= 10 end

function RL.postHaken()
    if RL.postFertig then return true end
    local ps = HW.access.env(HW.access.RT, "RTPolicySystem")
    if type(ps) ~= "table" then return false end
    local function nach(klasse, name, label, fn)
        if type(klasse) ~= "table" or type(klasse[name]) ~= "function" then return false end
        return HW.hooks.wrap(klasse, name, "rl", function(orig, self, ...)
            local res = orig(self, ...)
            local ok, err = pcall(fn, self, ...)
            if not ok then HW.warnOnce("rl:post:" .. name, "Post aus " .. label .. ": " .. tostring(err)) end
            return res
        end, { label = label }) == true
    end
    local a = nach(ps, "recordWarning", "RTPolicySystem.recordWarning", function(_, farmId, idx)
        if rtRegel(idx) then post(farmId, "hw_rl_post_verwarnung", { regelName(idx) }, "achtung") end
    end)
    local b = nach(ps, "recordFine", "RTPolicySystem.recordFine", function(_, farmId, idx, amount)
        if rtRegel(idx) then post(farmId, "hw_rl_post_bussgeld", { regelName(idx), { geld = math.abs(amount or 0) } }, "achtung") end
    end)
    local ev = HW.access.env(HW.access.RT, "RTSchemePayoutEvent")
    nach(ev, "run", "RTSchemePayoutEvent.run", function(self)
        if (self.amount or 0) > 0 then
            post(self.farmId, "hw_rl_post_geld", { programmName(self.scheme), { geld = self.amount } }, "quittung")
        end
    end)
    RL.postFertig = a and b
    return RL.postFertig
end

-- ------------------------------------------------------------------ Felder-Bruecke

local function schluesselDesFelds(f) return { f.name or tostring(f.nr), tostring(f.nr), tostring(f.id) } end

-- S: je Feld die letzten Ernten und der Regelstand Fruchtwechsel (m = Messung)
function RL.felderStand(m)
    local out = {}
    if m == nil then return out end
    for _, f in ipairs(m.felder or {}) do
        local ernten = {}
        for i = 1, 3 do if f.ernten[i] ~= nil then ernten[#ernten + 1] = f.ernten[i] end end
        local regel = nil
        if HW.settings.isOn("R1") then
            local gesamt, schlecht = C.rtFruchtwechsel({ f }, m.rtSkip)
            if gesamt > 0 then regel = schlecht > 0 and "pruefen" or "passt" end
        end
        local e = { e = ernten, r = regel }
        for _, k in ipairs(schluesselDesFelds(f)) do
            if k ~= nil and out[k] == nil then out[k] = e end
        end
    end
    return out
end

local function fruchtName(name)
    local titel = name
    pcall(function()
        local ft = g_fillTypeManager:getFillTypeByName(name)
        if ft ~= nil and ft.title ~= nil then titel = ft.title end
    end)
    return tostring(titel)
end

local function T(key, ...) return HW.menu.text(key, ...) end

-- C: Zeilen { Bezeichnung, Wert } fuer das Feld (von ServerRules gerufen)
function RL.feldZeilen(farmId, feldNr)
    if HW.state() ~= "normal" or not HW.isModuleOn("rl") then return {} end
    local felder
    if HW.isServer() then
        local m = D.messung(farmId, { fahrzeuge = false })
        felder = RL.felderStand(m)
    else
        felder = (RL.client[farmId] or {}).felder or {}
    end
    local f = felder[tostring(feldNr)]
    if f == nil then return {} end
    local out = {}
    if #(f.e or {}) > 0 then
        local namen = {}
        for i, n in ipairs(f.e) do namen[i] = fruchtName(n) end
        out[#out + 1] = { T("hw_rl_feld_ernten"), table.concat(namen, ", ") }
    end
    if f.r ~= nil then
        out[#out + 1] = { T("hw_rl_g_wechsel"), T(f.r == "pruefen" and "hw_rl_u_pruefen" or "hw_rl_u_passt") }
    end
    return out
end

function RL.bruecke()
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    local m = g_currentMission.hofMenu or { api = 1 }
    g_currentMission.hofMenu = m
    m.heute, m.ziel, m.feld, m.hoerer = m.heute or {}, m.ziel or {}, m.feld or {}, m.hoerer or {}
    m.feld.hw = RL.feldZeilen
    return true
end

-- ------------------------------------------------------------------ RedTapes Seite

-- nur ausblenden, wenn alles von ihr bei uns steht (Regeln, Steuer, Foerderungen)
function RL.seiteVersteckt()
    return HW.state() == "normal" and HW.isModuleOn("rl") and HW.isModuleOn("amt") and HW.isModuleOn("pg")
        and HW.settings.isOn("R1")
        and HW.settings.get("R1", "rtSeiteZeigen") ~= 1
end

-- C, mehrfach aufrufbar. NIE menu:updatePages() (bei geschlossenem Menue blockiert das den Beitritt).
function RL.seiteAusblenden()
    if g_dedicatedServer ~= nil then return false end
    local menu = g_inGameMenu
    local rt = HW.access.rt()
    local frame = (rt ~= nil and rt.RedTapeMenu) or (menu ~= nil and menu.menuRedTape) or nil
    if frame == nil or menu == nil then return false end
    if RL.seiteFertig == frame then return true end
    local fragen = menu.pageEnablingPredicates
    if type(fragen) ~= "table" or type(fragen[frame]) ~= "function" then
        HW.warnOnce("rl:rtseite", "Menueseite von RedTape nicht gefunden, sie bleibt sichtbar")
        return false
    end
    local orig = fragen[frame]
    fragen[frame] = function(...)
        local ok, weg = pcall(RL.seiteVersteckt)
        if ok and weg then return false end
        return orig(...)
    end
    RL.seiteFertig = frame
    HW.log("rl", "Menueseite von RedTape ausgeblendet")
    return true
end

-- Eintrag im Reiter Verwaltung (addAction und entry gehoeren dem Menue)
function RL.seiteEintrag(addAction, entry)
    local zeigen = HW.settings.get("R1", "rtSeiteZeigen") == 1
    local e = entry(T("hw_rl_seite_titel"), T(zeigen and "hw_rl_seite_an" or "hw_rl_seite_aus"), "hw_core_g_server")
    e.reihenfolge = 50
    e.text = T("hw_rl_seite_text")
    addAction(e, T(zeigen and "hw_rl_seite_verstecken" or "hw_rl_seite_zeigen"), "core",
        { name = "wert", args = { "R1", "rtSeiteZeigen", zeigen and 0 or 1 } })
    return e
end
