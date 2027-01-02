-- FS25_Hofwirtschaft - Dorfbrett: bekannte Gesichter. Wer einmal ein Vorhaben mit dem Hof zu Ende gebracht hat,
-- haengt danach manchmal selbst einen Zettel auf: mit Namen und eigenem Satz. Lohn, Auswahl, Fristen und Deckel
-- bleiben, wie sie sind. Getauscht werden nur Absender und Satz. Nur ASCII. Im Spiel UNGETESTET.
--   BR.gesicht[person](farmId) -> Textschluessel oder Name, sonst nil

local BR = HW.brett

BR.REIHE_LEUTE = { "werkstatt", "zuchtwartin", "foerster", "brandt", "feuerwehr", "lehrerin", "gemeinde", "nachbar",
    "lueders", "zwillinge" }

-- eigen: die Dorfrolle, hinter der die Person steckt. Dort haengt sie immer selbst, sonst nur ab und zu.
-- kids: Zettelarten (nach dem Text, also auch F21b und Z11b), fuer die es hw_brett_p_<person>_<kid> gibt.
BR.LEUTE = {
    werkstatt   = { eigen = "werkstatt", kids = { "F03", "F04", "Z24", "BF3", "F01" } },
    zuchtwartin = { eigen = "tieraerztin", kids = { "T04", "T07", "BT4", "T03", "T12" } },
    foerster    = { eigen = "foerster", kids = { "F21", "F21b", "F21c", "BF4", "BZ4" } },
    brandt      = { kids = { "Z01", "T06", "Z03", "BZ1" } },
    feuerwehr   = { eigen = "feuerwehr", kids = { "Z12", "F01", "BF1", "BZ3" } },
    lehrerin    = { kids = { "Z20", "Z21", "Z26", "Z03", "BF4" } },
    gemeinde    = { eigen = "gemeinde", kids = { "Z11", "Z11b", "Z20", "Z26", "BZ1", "BZ3" } },
    nachbar     = { kids = { "F05", "F10", "F11", "F14", "F22", "T10", "T13", "Z22", "Z23" } },
    lueders     = { kids = { "F01", "BF1", "Z02", "BT3", "BZ2" } },
    zwillinge   = { kids = { "F01", "BF1", "Z20", "Z21", "Z26" } },
}

-- ------------------------------------------------------------------ Wer kennt den Hof?

-- der Eintrag "fertig" des Jahresprogramms, bei dem diese Person dabei war. Legt nichts an
local function erlebt(farmId, person)
    local jp = HW.jahr
    local st = jp ~= nil and jp.s ~= nil and jp.s.farms ~= nil and jp.s.farms[farmId] or nil
    for _, f in ipairs(st ~= nil and st.fertig or {}) do
        local wer = f.wer
        if wer == nil and jp.def ~= nil then
            local d = jp.def(f.id, f.kapitel)
            wer = d ~= nil and d.wer or nil
        end
        if wer == person then return f end
    end
    return nil
end

-- der Nachbar, mit dem es damals war (derselbe Name wie im Vorhaben)
local function nachbarName(farmId, f)
    local jp = HW.jahr
    if jp == nil or type(jp.werText) ~= "function" then return nil end
    local name = jp.werText(farmId, f, { wer = "nachbar" })
    if type(name) ~= "string" or name == "" or string.sub(name, 1, 3) == "hw_" then return nil end
    return name
end

BR.gesicht = {}
for _, person in ipairs(BR.REIHE_LEUTE) do
    BR.gesicht[person] = function(farmId)
        local f = erlebt(farmId, person)
        if f == nil then return nil end
        if person == "nachbar" then return nachbarName(farmId, f) end
        return "hw_brett_p_wer_" .. person
    end
end

local function gesicht(farmId, person)
    local fn = BR.gesicht[person]
    if type(fn) ~= "function" then return nil end
    local ok, name = pcall(fn, farmId)
    if not ok then
        HW.warnOnce("brett:gesicht:" .. person, "Gesicht " .. person .. ": " .. tostring(name))
        return nil
    end
    if type(name) ~= "string" or name == "" then return nil end
    return name
end

local function kann(person, kid)
    for _, k in ipairs(BR.LEUTE[person].kids) do
        if k == kid then return true end
    end
    return false
end

-- S: haengt eine bekannte Person diesen Zettel auf? schon = { person -> true } in diesem Monat
function BR.werHaengt(farmId, z, schon)
    local kid = BR.textKid(z)
    local gast = {}
    for _, person in ipairs(BR.REIHE_LEUTE) do
        if kann(person, kid) then
            local name = gesicht(farmId, person)
            if name ~= nil then
                if BR.LEUTE[person].eigen == z.wer then return person, name end
                if not schon[person] then gast[#gast + 1] = { person, name } end
            end
        end
    end
    -- nur ab und zu: jeder zweite passende Zettel bleibt beim Dorf
    if #gast == 0 or BR.streu("leute", farmId, z.monat, kid) % 2 == 0 then return nil end
    local w = gast[BR.streu("leute-wer", farmId, z.monat, kid) % #gast + 1]
    return w[1], w[2]
end

-- S: Person an einen neuen Zettel setzen. Beim ersten Mal sagt eine Zeile Bescheid
function BR.gesichtAn(farmId, z, schon)
    local person, name = BR.werHaengt(farmId, z, schon)
    if person == nil then return false end
    schon[person] = true
    z.person = person
    if person == "nachbar" then z.name = name end
    local st = BR.hof(farmId)
    st.bekannt = st.bekannt or {}
    if st.bekannt[person] == nil then
        st.bekannt[person] = z.monat
        if HW.heute ~= nil and HW.heute.post ~= nil then
            HW.heute.post(farmId, { text = "hw_brett_p_msg_neu", args = { BR.absender(z) }, art = "info" })
        end
    end
    return true
end

-- Satz unter dem Zettel
function BR.satzSchluessel(z)
    if z.person ~= nil and BR.LEUTE[z.person] ~= nil and kann(z.person, BR.textKid(z)) then
        return "hw_brett_p_" .. z.person .. "_" .. BR.textKid(z)
    end
    return "hw_brett_" .. BR.textKid(z) .. "_s"
end
