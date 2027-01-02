-- 1.9 Buero: Reiter und Zuordnung, Geld mit Wirt, Woerterliste, Meldung zum Monatswechsel
local P
local function setup(o)
    g_currentMission.hofMenu, g_currentMission.hofPost = nil, nil
    o = o or { dedicated = false }
    local after = o.afterCore
    o.afterCore = function() P = Stub.probeModule(); HW.registerModule(P); if after then after() end end
    reloadMod(o)
    Stub.start()
    Stub.shown = {}
    HW.net.notices = {}
end
local function wirt() g_currentMission.hofMenu.wirt = 1 end
local function titel(list) local t = {} for _, e in ipairs(list) do t[#t + 1] = tostring(e.titel) end return table.concat(t, "|") end

-- ------------------------------------------------------------------ Reiter
setup()
T.eq(table.concat(HW.menu.TABS, ","), "uebersicht,geld,start,foerder,amt,jahr,admin", "Reihenfolge der Reiter")
HW.menu.registerSection("probe", { key = "p:a", reiter = "hof", titel = "hw_core_tab_amt", rows = function() return { { "x" } } end })
HW.menu.registerSection("probe", { key = "p:f", reiter = "foerder", titel = "hw_core_tab_foerder", rows = function() return { { "y" } } end })
T.eq(HW.menu.sections["p:a"].reiter, "amt", "alter Name hof = amt")
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
T.ok(not HW.menu.kartenDa(), "ohne eingebaute Karten")
T.ok(string.find(titel(HW.menu.entries(1, "amt", false)), "Förderung", 1, true), "ohne Karten steht die Foerderung unter Amt")
for _, t in ipairs(HW.menu.tabs(false, 1)) do T.ok(t ~= "foerder", "ohne Karten kein Reiter Foerderung") end

-- ------------------------------------------------------------------ Geld mit Wirt: ein Konto, keine zweite Post
setup()
HW.menu.registerSection("probe", { key = "bank:konto", reiter = "bank", titel = "hw_core_e_geld", rows = function() return { { "Saldo", "1" } } end })
HW.menu.registerSection("probe", { key = "p:lohn", reiter = "uebersicht", titel = "hw_core_tab_geld", rows = function() return { { "Lohnzeile", "2" } } end })
HW.menu.registerSection("probe", { key = "p:nur", reiter = "uebersicht", nurOhneWirt = true, titel = "hw_core_tab_amt", rows = function() return { { "Doppelt", "3" } } end })
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
wirt()
local geld = HW.menu.entries(1, "geld", false)
local konten, konto = 0, nil
for _, e in ipairs(geld) do if not e.kopf and (e.sec == "bank:konto" or e.titel == "Geldlage") then konten, konto = konten + 1, e end end
T.eq(konten, 1, "Konto nur einmal: " .. titel(geld))
local zellen = {}
for _, r in ipairs(konto.rows) do zellen[#zellen + 1] = tostring(r.c1) end
zellen = table.concat(zellen, "|")
T.ok(string.find(zellen, "Saldo", 1, true) and string.find(zellen, "Lohnzeile", 1, true), "Uebersichtszeilen im Konto: " .. zellen)
T.ok(not string.find(zellen, "Doppelt", 1, true), "nurOhneWirt fehlt mit Wirt")
T.ok(string.find(titel(geld), "Nächste Abbuchungen", 1, true), "naechste Abbuchungen darunter")
T.ok(not string.find(titel(geld), "Post", 1, true), "Post steht in Heute")

-- ------------------------------------------------------------------ Spruenge und Ortsangaben
local m = g_currentMission.hofMenu
for _, z in ipairs({ "hwBank", "hwGeld", "hwStart", "hwHof", "hwAmt", "hwJahr", "hwFoerderung" }) do
    T.ok(type(m.ziel[z]) == "function", "Sprung " .. z)
end
T.ok(type(m.monat.hw) == "function", "Sammelzeile angemeldet")

-- ------------------------------------------------------------------ Meldung zum Monatswechsel: nur EINE
local sammel = HW.codec.encode({ -500, 2, {}, 0 })
local function empfange() HW.net.receiveNotice(1, "sammel", "hw_core_sammelzeile", sammel) end
local function frisch(mitWirt)
    setup({ server = false, dedicated = false })
    if mitWirt then wirt() end
end
frisch(false); empfange()
T.eq(#Stub.shown, 1, "ohne Wirt sofort wie bisher")
frisch(true); empfange()
T.eq(#Stub.shown, 0, "mit Wirt erst warten")
local z = g_currentMission.hofMenu.monat.hw(1)
T.eq(#z, 1, "ein Satz fuer die Meldung des Wirts")
T.ok(string.find(z[1], "500", 1, true) and string.find(z[1], "abgebucht", 1, true), z[1])
HW.heute.update(20000)
T.eq(#Stub.shown, 0, "abgeholt: keine eigene Einblendung")
frisch(true); empfange()
HW.heute.update(HW.heute.MONAT_WARTEN_MS - 1); T.eq(#Stub.shown, 0, "noch warten")
HW.heute.update(1); T.eq(#Stub.shown, 1, "niemand fragt: eigene Einblendung")
HW.heute.update(20000); T.eq(#Stub.shown, 1, "nur einmal")
T.eq(#g_currentMission.hofMenu.monat.hw(1), 0, "danach nichts mehr fuer den Wirt")
frisch(true)
T.eq(#g_currentMission.hofMenu.monat.hw(1), 0, "Wirt fragt zuerst: noch nichts"); empfange()
HW.heute.update(1000)
T.eq(#g_currentMission.hofMenu.monat.hw(1), 1, "beim naechsten Fragen holt er den Satz")
HW.heute.update(20000)
T.eq(#Stub.shown, 0, "abgeholt: keine eigene Einblendung")
frisch(true); g_currentMission.hofMenu.monat.hw(1); empfange()
HW.heute.update(HW.heute.MONAT_WARTEN_MS)
T.eq(#Stub.shown, 1, "kommt die Zeile nach seiner Meldung, geht sie nicht verloren")
T.eq(#g_currentMission.hofMenu.monat.hw(2), 0, "anderer Hof bekommt nichts")

-- Spiel-Host: die Zeile eines fremden Hofs verdraengt die eigene nicht
frisch(true); empfange()
HW.net.receiveNotice(2, "sammel", "hw_core_sammelzeile", HW.codec.encode({ -900, 1, {}, 0 }))
local eigen = g_currentMission.hofMenu.monat.hw(1)
T.eq(#eigen, 1, "eigene Zeile bleibt")
T.ok(eigen[1] ~= nil and string.find(eigen[1], "500", 1, true), "es ist die des eigenen Hofs")
HW.heute.update(HW.heute.MONAT_WARTEN_MS)
T.eq(#Stub.shown, 1, "die fremde kommt wie bisher selbst, die eigene holt der Wirt")

-- ------------------------------------------------------------------ Woerterliste 2.4
local function texte(lang)
    local out = {}
    for _, teil in ipairs({ "amt", "amtf", "bank", "bankv", "brett", "btr", "core", "jahr", "jahrui", "pg", "pgl", "pgs", "rl" }) do
        local f = io.open(MOD_ROOT .. "l10n/parts/" .. teil .. "_" .. lang .. ".xml", "rb")
        if f ~= nil then
            for name, text in string.gmatch(f:read("*a"), '<text name="([^"]+)" text="([^"]*)"') do out[name] = text end
            f:close()
        end
    end
    return out
end
local VERBOTEN = {
    de = { "Compliance", "Papierkram", "Hofmanagement", "Mein Hof", "Bankpost", "Punktabzug", "Seite Förderung" },
    en = { "[Cc]ompliance", "Farm [Mm]anagement", "farm planning", "My farm", "[Bb]ank mail", "Funding page" },
}
for lang, liste in pairs(VERBOTEN) do
    local n = 0
    for key, text in pairs(texte(lang)) do
        n = n + 1
        for _, w in ipairs(liste) do T.ok(string.find(text, w) == nil, lang .. " " .. key .. " enthaelt " .. w) end
    end
    T.ok(n > 500, "Texte gelesen: " .. lang)
end
local de = texte("de")
T.eq(de.hw_core_buero_titel, "BÜRO – Geld und Amt", "Seitentitel")
T.eq(de.hw_bank_titel_post, "Post", "Bankpost heisst Post")

-- ------------------------------------------------------------------ Jahreswahlen beim jeweiligen Reiter
setup()
for _, mod in ipairs({ "bank", "btr", "amt", "pg", "probe" }) do
    HW.plan.register(mod, { key = "w_" .. mod, titel = "hw_core_tab_jahr", optionen = { "a", "b" } })
end
HW.menu.client[1] = HW.codec.decode(HW.menu.encode(1))
local function hat(tab, key)
    local n = 0
    for _, e in ipairs(HW.menu.entries(1, tab, false)) do
        if e.gruppeKey == HW.menu.GRUPPE_PLAN[key] and e.actions[1] ~= nil and e.actions[1].action.wahl ~= nil then n = n + 1 end
    end
    return n
end
T.eq(HW.menu.PLAN_REITER.bank, "geld", "Bank: Geld"); T.eq(HW.menu.PLAN_REITER.btr, "geld", "Versicherung und Pacht: Geld")
T.eq(HW.menu.PLAN_REITER.amt, "amt", "Steuerberater: Amt"); T.eq(HW.menu.PLAN_REITER.pg, "foerder", "Leihmaschine: Foerderung")
T.ok(HW.menu.planEintrag(1, "w_pg") ~= nil, "die Wahl der Foerderung ist einzeln abrufbar")
T.eq(HW.menu.planEintrag(1, "gibtsnicht"), nil, "unbekannt: nichts")
