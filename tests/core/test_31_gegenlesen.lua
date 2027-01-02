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

-- ------------------------------------------------------------------ alte Meldung, deren Text es nicht mehr gibt
setup()
HW.postNote(1, "hw_amt_fenster_zu", { 3 }, "achtung", nil, nil, "post")
HW.postNote(1, "hw_core_seit_besuch1", { 1 }, "info", nil, nil, "post")
do
    local liste, neu = HW.heute.postListe(1)
    local roh, da = 0, 0
    for _, z in ipairs(liste) do
        if string.find(z[2], "hw_", 1, true) then roh = roh + 1 else da = da + 1 end
    end
    T.eq(roh, 0, "kein roher Schluessel in der Post")
    T.ok(da >= 1 and neu == 1, "die andere Meldung bleibt, und nur sie zaehlt als neu: " .. da .. "/" .. neu)
end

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
    for _, k in ipairs({ "hw_core_tab_geld", "hw_core_tab_foerder", "hw_core_tab_amt", "hw_core_tab_jahr", "hw_bank_gr_titel" }) do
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

-- ------------------------------------------------------------------ alte Meldungen mit zu wenigen Werten, doppelte Bank-Meldungen
do
    local V = HW.menu.vollstaendig
    T.ok(V({ key = "hw_core_seit_besuch1", 1 }), "alle Werte da")
    T.ok(not V({ key = "hw_core_seit_besuch1" }), "Wert fehlt")
    T.ok(not V("hw_amt_fenster_zu"), "Text gibt es nicht mehr")
end
setup()
HW.postNote(1, "hw_core_seit_besuch1", {}, "info", nil, nil, "post")
do
    local liste, neu = HW.heute.postListe(1)
    for _, z in ipairs(liste) do T.ok(not string.find(z[2], "%d", 1, true), "kein offener Platzhalter: " .. z[2]) end
    T.eq(neu, 0, "unvollstaendige Meldung zaehlt nicht als neu")
end
setup()
HW.postNote(1, "hw_bank_post_sprosse_auf", { { geld = 51000 } }, "info", nil, nil, "brief")
HW.notify(1, "hinweis", "hw_bank_msg_sprosse_auf", { geld = 51000 })
do
    local liste, neu = HW.heute.postListe(1)
    T.eq(#liste, 1, "nur der Brief, nicht zweimal dasselbe")
    T.eq(neu, 1, "und er zaehlt einmal")
end
setup()
HW.notify(1, "hinweis", "hw_bank_msg_sprosse_auf", { geld = 51000 })
T.eq(#(HW.heute.postListe(1)), 1, "ohne Brief bleibt die Meldung")
-- Dispo-Kuerzung: Brief und Sammelzeile sagen wortgleich dasselbe, also eine Zeile und "1 neue"
setup()
HW.postNote(1, "hw_bank_msg_dispo_weniger", { { geld = 5000 } }, "info", nil, nil, "brief")
HW.notify(1, "sammel", "hw_bank_msg_dispo_weniger", { geld = 5000 })
do
    local liste, neu = HW.heute.postListe(1)
    T.eq(#liste, 1, "Dispo: eine Zeile"); T.eq(neu, 1, "Dispo: eine neue")
    T.eq(HW.net.joinSummary({ id = "x" }, 1, 999999), 1, "auch beim Beitritt eine")
end
setup()
HW.notify(1, "sammel", "hw_bank_msg_dispo_weniger", { geld = 5000 })
T.eq(#(HW.heute.postListe(1)), 1, "ohne Brief bleibt die Sammelzeile")

-- Meilenstein der Bank im Monatslauf: der Brief zaehlt sich nicht selbst, die stille Meldung zaehlt genau einmal fuer beide
setup()
do
    local zelle = { key = "hw_bank_post_ende", "Haus" }
    HW.monthRun.running = 1
    HW.postNote(1, zelle.key, { "Haus" }, "info", nil, nil, "brief")
    HW.notify(1, "still", "hw_bank_bon_eins", zelle)
    HW.monthRun.running = 0
    T.eq(HW.noteStore.monatNeu[1], 1, "ein neuer Brief, einmal gezaehlt")
    T.eq(#(HW.heute.postListe(1)), 1, "und eine Zeile")
end
