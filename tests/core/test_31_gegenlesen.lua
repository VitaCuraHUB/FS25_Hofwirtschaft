-- 1.7.1: Befunde aus dem Gegenlesen (Beitrittssatz, Post ohne Normalbetrieb, Ortsangaben)
local P
local function setup()
    g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil
    reloadMod{ dedicated = false, afterCore = function() P = Stub.probeModule(); HW.registerModule(P) end }
    Stub.start()
    Stub.shown = {}
    HW.net.notices = {}
end

-- ------------------------------------------------------------------ Beitrittssatz nennt die ausgeblendete Uebersicht
for _, key in ipairs({ "hw_core_seit_besuch", "hw_core_seit_besuch1" }) do
    setup(); g_currentMission.hofMenu.wirt = 1
    HW.net.sendNotice(1, "hinweis", key, { 2 })
    T.eq(#HW.net.notices, 0, "mit Wirt nicht in der Sitzungsliste: " .. key)
    for _, z in ipairs((HW.heute.postListe(1))) do
        T.ok(not string.find(z[2], "Übersicht", 1, true), "nicht in der Post: " .. z[2])
    end
end
setup()
HW.net.sendNotice(1, "hinweis", "hw_core_seit_besuch", { 2 })
T.eq(#HW.net.notices, 1, "ohne Wirt wie bisher")

-- ------------------------------------------------------------------ Post nur im Normalbetrieb
for _, zustand in ipairs({ "schutz", "abgebaut" }) do
    setup()
    local alt = g_currentMission.hofPost
    T.ok(type(alt) == "function", "Eingang da")
    HW.setState(zustand, "Test")
    T.eq(g_currentMission.hofPost, nil, zustand .. ": kein Eingang, andere Mods melden selbst")
    T.ok(not alt(1, { text = "Erntereif", art = "info" }), zustand .. ": gemerkter Eingang lehnt ab")
    HW.heute.installServer()
    T.eq(g_currentMission.hofPost, nil, zustand .. ": wird auch beim Start nicht angemeldet")
end

-- ------------------------------------------------------------------ Ortsangaben nennen nur vorhandene Reiter
for _, lang in ipairs({ "de", "en" }) do
    local texte = {}
    for _, teil in ipairs({ "core", "bank", "pg", "pgs" }) do
        local f = io.open(MOD_ROOT .. "l10n/parts/" .. teil .. "_" .. lang .. ".xml", "rb")
        for name, text in string.gmatch(f:read("*a"), '<text name="([^"]+)" text="([^"]*)"') do texte[name] = text end
        f:close()
    end
    local reiter = {}
    for _, k in ipairs({ "hw_core_tab_hof", "hw_core_tab_bank", "hw_core_tab_jahr", "hw_bank_gr_titel",
        "hw_pgs_tab_laeuft", "hw_pgs_tab_zuschuss" }) do
        T.ok(texte[k] ~= nil, lang .. " Reitertitel " .. k)
        reiter[texte[k] or k] = true
    end
    for _, k in ipairs({ "hw_core_heute_ort_jahr", "hw_core_heute_ort_bank", "hw_core_heute_ort_start",
        "hw_core_offen_ort_hof", "hw_pgs_ort_laeuft", "hw_pgs_ort_zuschuss" }) do
        local tab = string.match(texte[k] or "", "^[^,]+, (.+)$")
        T.ok(tab ~= nil and reiter[tab] == true, lang .. " " .. k .. " nennt einen Reiter: " .. tostring(texte[k]))
    end
end
g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil
