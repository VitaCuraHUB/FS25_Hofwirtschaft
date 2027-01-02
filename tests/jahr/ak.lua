-- Hilfe fuer den Durchlauf: laedt Auftragsketten (Nachbarordner) wie im Spiel in einer eigenen Lua-Umgebung, samt
-- dessen Attrappen und dem grossen Test-Shop. Kein test_*. Liefert nil, wenn der Nachbarordner fehlt.
local function lies(pfad)
    local f = io.open(pfad, "rb")
    if f == nil then return nil end
    local s = f:read("*a")
    f:close()
    return s
end

local function ladeAk()
    local root
    for _, name in ipairs({ "../ak/", "../FS25_Auftragsketten/" }) do
        if lies(MOD_ROOT .. name .. "scripts/ABGoal.lua") ~= nil then root = MOD_ROOT .. name break end
    end
    if root == nil then return nil end

    local env = {}
    for _, n in ipairs({ "assert", "error", "ipairs", "pairs", "next", "pcall", "xpcall", "select", "type", "tostring",
        "tonumber", "unpack", "setmetatable", "getmetatable", "rawget", "rawset", "rawequal", "setfenv", "getfenv",
        "loadstring", "load", "math", "os", "string", "table" }) do env[n] = _G[n] end
    local tabelle = {}
    for k, v in pairs(table) do tabelle[k] = v end
    env.table, env._G, env.realPrintFn = tabelle, env, function() end
    env.print = function() end

    local function lade(pfad, text)
        local f = assert(loadstring(text or assert(lies(pfad), pfad), "@ak:" .. pfad:match("[^/]+$")))
        setfenv(f, env)
        return f()
    end
    lade(root .. "tests/stubs.lua")
    for _, n in ipairs({ "stubs_b", "stubs_e", "stubs_net", "stubs_test" }) do
        env.dofileFn = function(datei) return lade(root .. "tests/" .. datei) end
        lade(root .. "tests/" .. n .. ".lua")
    end
    for key, text in string.gmatch(lies(root .. "l10n/translation_de.xml"), '<text name="([^"]+)" text="([^"]*)"') do
        env.g_i18n.texts[key] = (text:gsub("&quot;", '"'))
    end
    local desc = lies(root .. "modDesc.xml")
    for datei in string.gmatch(desc, '<sourceFile filename="([^"]+)"') do lade(root .. datei) end
    env.MOD_VERSION = desc:match("<version>([0-9.]+)</version>")
    -- Welt und Shop aus dem Auswahl-Test der Auftragsketten (alles vor dem ersten Pruefblock)
    local test = lies(root .. "tests/test_e_ziel.lua")
    local kopf = test:sub(1, assert(test:find("-- Schnittstellen sind da", 1, true)) - 1)
    local welt = lade(root .. "tests/test_e_ziel.lua", kopf .. "\nreturn { world = world, shop = fullShop }")
    welt.world()
    env.g_currentMission.getFarmId = function() return 1 end
    return { env = env, welt = welt, root = root }
end

return ladeAk
