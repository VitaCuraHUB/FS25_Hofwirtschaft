-- kleine Test-Hilfen. T bleibt ueber reloadMod hinweg bestehen.
T = { okCount = 0, failCount = 0, current = "" }

function T.file(name)
    T.current = name
    realPrintFn("TEST " .. name)
end

local function fail(text)
    T.failCount = T.failCount + 1
    realPrintFn("  FEHLER: " .. text .. "   (" .. T.current .. ")")
end

function T.ok(cond, text)
    if cond then T.okCount = T.okCount + 1 else fail(text) end
    return cond
end

function T.eq(a, b, text)
    if a == b then
        T.okCount = T.okCount + 1
        return true
    end
    fail(string.format("%s: erwartet %s, ist %s", text, tostring(b), tostring(a)))
    return false
end

function T.near(a, b, text)
    return T.ok(type(a) == "number" and math.abs(a - b) < 0.0001, string.format("%s: erwartet %s, ist %s", text, tostring(b), tostring(a)))
end

function T.crash(text) fail("Testdatei bricht ab: " .. text) end

-- true, wenn die Mod eine Logzeile mit diesem Text geschrieben hat
function T.logHas(text) return string.find(modLog(), text, 1, true) ~= nil end

function T.count(list, value)
    local n = 0
    for _, v in ipairs(list) do if v == value then n = n + 1 end end
    return n
end

function T.summary() return T.okCount, T.failCount end
