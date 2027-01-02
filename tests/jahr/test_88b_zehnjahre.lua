-- Zwoelf Jahre am Stueck: welche Geschichten kommen, wiederholt sich eine zu frueh, aendern sich die Aufgaben?
-- (Wunsch vom 02.01.2027: nicht jedes Jahr der Mann mit der Maschine in der Scheune)
reloadMod{ dedicated = true }
local echteV, echteZ = HW.jahr.VORHABEN, HW.jahr.ZEILEN
local function echt()
    local JP = HW.jahr
    JP.VORHABEN = echteV
    for _, d in ipairs(echteV) do d.nurWenn = nil end          -- ein Hof, der alles kann
    local z = {}
    for kid, orig in pairs(echteZ) do
        z[kid] = { seite = orig.seite, notnagel = orig.notnagel, spaeter = orig.spaeter, teile = function(_, c)
            return { { art = "liefer", ware = "WHEAT", ziel = c.min * 10, station = 1, sname = kid, x = 10, z = 20 } }
        end }
    end
    JP.ZEILEN = z
end

local moeglich = {}
for _, d in ipairs(echteV) do if d.art ~= "fest" then moeglich[#moeglich + 1] = d.id .. ":" .. (d.kapitel or 1) end end
T.ok(#moeglich >= 14, "Geschichten: " .. #moeglich)

-- lauf: welche der beiden Karten der Hof nimmt (1, 2 oder abwechselnd)
local function jahre(wahl)
    local JP = JStub.setup({ vorStart = echt })
    local st = JP.hof(1)
    local folge, leute, aufgaben, doppelteAufgabe = {}, {}, {}, 0
    for monat = 1, 12 * 12 do
        st.anwesend = HW.month()
        if st.angebot ~= nil and st.reihe == nil then
            local p = st.angebot.paar
            local i = wahl == "wechsel" and (#folge % 2 + 1) or wahl
            local key = p[i] or p[1]
            local ok = JStub.knopf("angebot:" .. key, "ja")
            if ok then
                local v = st.reihe
                folge[#folge + 1] = key
                leute[#leute + 1] = JP.defVon(v).wer
                JStub.knopf("wahl:reihe:1", "wahl")
            end
        end
        local v = st.reihe
        if v ~= nil and v.zustand == "etappe" then
            local kids = {}
            for _, w in ipairs(v.wege) do kids[#kids + 1] = w.kid end
            local k = table.concat(kids, "+")
            if aufgaben[#aufgaben] == k then doppelteAufgabe = doppelteAufgabe + 1 end
            aufgaben[#aufgaben + 1] = k
            g_farmManager:getFarmById(1).money = 9000000
            JStub.knopf("etappe:reihe", "zahlen")
            for i, w in ipairs(v.wege) do
                for _, t in ipairs(w.z.teile) do t.stand = t.ziel end
                w.ok = true
                w.z.fertig = true
                if HW.brett.fremd.jahr.fertig ~= nil then pcall(HW.brett.fremd.jahr.fertig, 1, w.z) end
            end
            JStub.takt()
        elseif v ~= nil and v.zustand == "uebergabe" then
            for _, k in ipairs({ "uebergabe:reihe" }) do JStub.knopf(k, "abholen") end
            JStub.takt()
        end
        JStub.monat(1)
        JStub.takt()
    end
    return folge, leute, aufgaben, doppelteAufgabe
end

for _, wahl in ipairs({ 1, 2, "wechsel" }) do
    local folge, leute, aufgaben, doppelt = jahre(wahl)
    realPrintFn(string.format("  Wahl %s: %d Geschichten in 12 Jahren: %s", tostring(wahl), #folge, table.concat(folge, " ")))
    T.ok(#folge >= 8, tostring(wahl) .. ": fast jedes Jahr eine, waren " .. #folge)
    local zuletzt, schon, arten, zahl = {}, 0, {}, 0
    for i, k in ipairs(folge) do
        if zuletzt[k] ~= nil then schon = schon + 1 end
        zuletzt[k] = i
        if i > 1 then T.ok(leute[i] ~= leute[i - 1], tostring(wahl) .. ": nicht zweimal nacheinander " .. tostring(leute[i])) end
    end
    T.eq(schon, 0, tostring(wahl) .. ": in zwoelf Jahren keine Geschichte doppelt: " .. table.concat(folge, " "))
    for _, a in ipairs(aufgaben) do if not arten[a] then arten[a], zahl = true, zahl + 1 end end
    realPrintFn(string.format("    %d Etappen, %d verschiedene Aufgabenpaare, %d mal dasselbe Paar hintereinander", #aufgaben, zahl, doppelt))
    T.eq(doppelt, 0, tostring(wahl) .. ": nie dasselbe Aufgabenpaar zweimal nacheinander")
    T.ok(zahl >= 0.6 * #aufgaben, tostring(wahl) .. ": Aufgaben wechseln, " .. zahl .. " von " .. #aufgaben)
end
