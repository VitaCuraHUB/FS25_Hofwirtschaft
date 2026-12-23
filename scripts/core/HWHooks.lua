-- FS25_Hofwirtschaft - Haken-Verwaltung (Bauplan 2.2). Gehoert dem Kern.
-- HW.hooks.wrap(klasse, "methode", besitzer, function(orig, self, ...) end [, opts])
--   * Haken werden NIE zurueckgebaut (RT und BC haengen sich spaeter an dieselben Funktionen).
--   * Die Kette liegt als Marke an der Zielklasse selbst (klasse.__hwHooks). Derselbe Besitzer
--     ersetzt seinen Eintrag, statt doppelt zu umhuellen (Neuverbinden ohne Spielneustart).
--   * Wirft ein Haken, laeuft das Original (genau einmal), der Fehler wird einmal gemeldet.
--   * Ist HW nicht aktiv (Zustand nicht "normal" oder Besitzer abgeschaltet), reicht die Huelle durch.
--     Besitzer "guard" (Schutzschicht) ist immer aktiv.
-- opts.ensureTable = true: Ergebnis ist immer eine Tabelle, auch wenn das Original wirft (evaluate-Huelle).
-- opts.lean = true: schlanke Huelle ohne pcall und ohne Zwischentabellen, fuer sehr haeufig gerufene Funktionen
--   (I18N.getText, addMoney). Nur fuer Haken-Funktionen, die selbst nicht werfen koennen. Haengt sich ein zweiter
--   Besitzer an, gilt wieder die normale Kette.

HW.hooks = { disabled = {}, installed = {} }

local unpack = unpack or table.unpack
local ALWAYS = { guard = true }

local function pack(...)
    return { n = select("#", ...), ... }
end

function HW.hooks.isActive(owner)
    if ALWAYS[owner] then return true end
    if HW.state() ~= "normal" then return false end
    if HW.hooks.disabled[owner] then return false end
    if HW.modules[owner] ~= nil and not HW.isModuleOn(owner) then return false end
    return true
end

-- fachliche Haken eines Besitzers an- oder abschalten (z. B. Fremd-Version nicht freigegeben)
function HW.hooks.setEnabled(owner, enabled)
    HW.hooks.disabled[owner] = (not enabled) or nil
end

local function runChain(reg, level, args)
    if level == 0 then
        return pack(reg.orig(unpack(args, 1, args.n)))
    end
    local entry = reg.chain[level]
    if not HW.hooks.isActive(entry.owner) then
        return runChain(reg, level - 1, args)
    end
    local called = false
    local inner = nil
    local origError = nil
    local function orig(...)
        called = true
        local ok, r = pcall(runChain, reg, level - 1, pack(...))
        if not ok then
            origError = { r }
            error(r, 0)
        end
        inner = r
        return unpack(inner, 1, inner.n)
    end
    local res = pack(pcall(entry.fn, orig, unpack(args, 1, args.n)))
    if res[1] then
        return { n = res.n - 1, unpack(res, 2, res.n) }
    end
    if origError ~= nil then
        -- nicht der Haken wirft, sondern das Original (oder ein innerer Teil der Kette):
        -- der Fehler bleibt der Fehler der fremden Mod und geht unveraendert weiter
        error(origError[1], 0)
    end
    HW.warnOnce("hook:" .. reg.label .. ":" .. tostring(entry.owner),
        string.format("Haken %s (%s) wirft, Original laeuft weiter: %s", reg.label, tostring(entry.owner), tostring(res[2])))
    HW.hooks.lastError = tostring(res[2])
    if called then
        -- das Original lief schon: sein Ergebnis gilt, kein zweiter Aufruf (keine Doppelbuchung)
        return inner or { n = 0 }
    end
    return runChain(reg, level - 1, args)
end

function HW.hooks.wrap(klasse, name, owner, fn, opts)
    if type(klasse) ~= "table" or type(name) ~= "string" or type(fn) ~= "function" or owner == nil then
        return false, "falsche Argumente"
    end
    local all = rawget(klasse, "__hwHooks")
    if all == nil then
        all = {}
        rawset(klasse, "__hwHooks", all)
    end
    local reg = all[name]
    if reg == nil then
        if type(klasse[name]) ~= "function" then
            HW.warnOnce("hookmissing:" .. tostring(opts and opts.label or name),
                "Haken nicht gesetzt, Zielfunktion fehlt: " .. tostring(opts and opts.label or name))
            return false, "Zielfunktion fehlt"
        end
        reg = { orig = klasse[name], chain = {}, label = tostring(opts and opts.label or name), lean = opts ~= nil and opts.lean == true }
        all[name] = reg
        klasse[name] = function(...)
            if reg.lean and #reg.chain == 1 then
                local e = reg.chain[1]
                if not HW.hooks.isActive(e.owner) then return reg.orig(...) end
                return e.fn(reg.orig, ...)
            end
            local args = pack(...)
            if reg.ensureTable then
                local ok, res = pcall(runChain, reg, #reg.chain, args)
                if ok and type(res[1]) == "table" then return res[1] end
                if not ok then
                    HW.warnOnce("hookorig:" .. reg.label, "Original von " .. reg.label .. " wirft: " .. tostring(res))
                end
                return {}
            end
            local res = runChain(reg, #reg.chain, args)
            return unpack(res, 1, res.n)
        end
    end
    if opts ~= nil and opts.ensureTable then reg.ensureTable = true end
    for _, entry in ipairs(reg.chain) do
        if entry.owner == owner then
            entry.fn = fn    -- gleicher Besitzer: ersetzen statt doppelt umhuellen
            return true, "ersetzt"
        end
    end
    reg.chain[#reg.chain + 1] = { owner = owner, fn = fn }
    HW.hooks.installed[#HW.hooks.installed + 1] = { label = reg.label, owner = owner }
    return true, "neu"
end

-- true, wenn an dieser Funktion schon eine HW-Huelle sitzt
function HW.hooks.isWrapped(klasse, name)
    if type(klasse) ~= "table" then return false end
    local all = rawget(klasse, "__hwHooks")
    return all ~= nil and all[name] ~= nil
end

function HW.hooks.list()
    local res = {}
    for _, e in ipairs(HW.hooks.installed) do
        res[#res + 1] = string.format("%s (%s%s)", e.label, tostring(e.owner),
            HW.hooks.isActive(e.owner) and "" or ", ruht")
    end
    return res
end
