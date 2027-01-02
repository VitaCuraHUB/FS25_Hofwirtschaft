-- FS25_Hofwirtschaft - Jahresprogramm: Besuch bei den Leuten.
-- Wer dem Hof etwas anbietet, mit ihm ein Vorhaben laufen oder abgeschlossen hat oder eine Kiste fuer ihn hat,
-- steht an seinem Standplatz (JPFiguren.lua): "Mit ... reden" oeffnet das Gespraech (JPGespraech.lua) mit den
-- Baeumen aus JPGespraechDaten.lua. Dafuer schickt der Server die offenen Angebote mit (JP.sicht, unten). Laesst sich die Figur nicht laden, steht dort ein Schild; laesst sich das Fenster nicht
-- laden, kommen die Fenster des Spiels. Nie noetig, nur der Weg draussen. Laeuft nach JPSpuren.lua. Nur ASCII.
-- Im Spiel gesehen (02.01.2027): Figur und Gespraech; offen sind das Schild und die Fenster des Spiels als Ersatz.

local JP = HW.jahr
local S = JP.spur

JP.besuch = {}
local B = JP.besuch

B.NAH = 4                -- "reden" ab so vielen Metern
B.SCHILD_SEITE = 1.4     -- das Schild steht neben der Person
B.SLOTS = { "reihe", "fest" }

local function standVon(s)
    if s.zustand == "wahl" then return "wahl" end
    if s.zustand == "warten" then return "warten" end
    if s.zustand == "uebergabe" then return "fertig" end
    if s.stand == "offen" or s.stand == "halb" or s.stand == "warten" or s.stand == "fertig" then return s.stand end
    if s.bezahlt and (s.betrag or 0) > 0 then return "halb" end
    for _, w in ipairs(s.wege or {}) do
        if w.ok then return "halb" end
    end
    return "offen"
end
B.stand = standVon

local function nachbarName(s)
    local w = s ~= nil and (s.werText or s.werName) or nil
    if type(w) == "string" and w ~= "" and string.sub(w, 1, 3) ~= "hw_" then return w end
    return nil
end

-- wer -> { wer, slot, s } (laufend), { wer, angebot } oder { wer, f, index } (zuletzt abgeschlossen);
-- dazu suche = { slot, ort, hier, ok }, wenn bei der Person ein gesuchtes Teil liegen koennte
function B.personen(data)
    local out = {}
    for i, f in ipairs(data.fertig or {}) do
        local d = JP.def(f.id, f.kapitel or 1)
        if d ~= nil and d.wer ~= nil then
            out[d.wer] = { wer = d.wer, f = f, index = i, name = d.wer == "nachbar" and nachbarName(f) or nil }
        end
    end
    -- das liegengebliebene Startangebot: die Person ist da und sagt "erst das andere"
    local w = data.wartet
    if type(w) == "table" and w.wer ~= nil and out[w.wer] == nil then out[w.wer] = { wer = w.wer, wartet = true } end
    for _, o in ipairs(data.angebote or {}) do
        out[o.wer] = { wer = o.wer, angebot = o, slot = o.slot, name = nachbarName(o) }
    end
    for _, slot in ipairs(B.SLOTS) do
        local s = data[slot]
        if s ~= nil and s.zustand ~= "angebot" then
            local d = JP.def(s.id, s.kapitel or 1)
            local alt = d ~= nil and d.wer ~= nil and out[d.wer] or nil
            local function rang(x) return (x.zustand == "wahl" or x.zustand == "uebergabe") and 3 or x.zustand == "etappe" and 2 or 1 end
            -- hat dieselbe Person zwei Vorhaben, geht das vor, bei dem etwas zu tun ist (Gleichstand: das erste)
            if d ~= nil and d.wer ~= nil and (alt == nil or alt.s == nil or rang(s) > rang(alt.s)) then
                out[d.wer] = { wer = d.wer, slot = slot, s = s, name = nachbarName(s) }
            end
        end
    end
    -- die Suche: Figuren an den Orten, an denen das Teil liegen koennte
    for _, slot in ipairs(B.SLOTS) do
        local s = data[slot]
        local g = s ~= nil and s.extra ~= nil and s.extra.gem or nil
        if type(g) == "table" and g.art == "suche" and s.zustand == "etappe" then
            for _, ort in ipairs(g.orte or {}) do
                local wer = B.SUCHE_BEI[ort]
                if wer ~= nil and (not g.ok or wer == "gemeinde") then
                    local p = out[wer] or { wer = wer }
                    p.suche = { slot = slot, ort = ort, hier = g.ort == ort, ok = g.ok == true }
                    out[wer] = p
                end
            end
        end
    end
    return out
end

-- an welchem Suchort jemand steht (die uebrigen Orte haben nur die Kiste)
B.SUCHE_BEI = { museum = "gemeinde", depot = "brandt" }

local function hatWer(art, wer) return S.hat("hw_jp_besuch_" .. art .. "_" .. wer) end

function B.kurz(p)
    if p.wer == "nachbar" and p.name ~= nil then return p.name end
    return S.text("hw_jp_besuch_kurz_" .. (hatWer("kurz", p.wer) and p.wer or "jemand"))
end

function B.knopf(p)
    if p.wer == "nachbar" and p.name == nil then return S.text("hw_jp_besuch_knopf_nachbar_ohne") end
    local wer = hatWer("knopf", p.wer) and p.wer or "jemand"
    return S.text("hw_jp_besuch_knopf_" .. wer, B.kurz(p))
end

-- einer der Saetze <basis>1..n, wechselnd mit dem Monat
local function reihum(basis, zahl)
    local n = 0
    while S.hat(basis .. (n + 1)) do n = n + 1 end
    if n == 0 then return nil end
    return basis .. ((zahl % n) + 1)
end

-- der Satz zum Stand
function B.satz(p)
    local monat = HW.month()
    local wer = hatWer("knopf", p.wer) and p.wer or "jemand"
    if p.s == nil and p.f == nil then
        if p.suche ~= nil then return JP.gespraech.satz(p.wer, "da") end
        if JP.gespraech.angebotSatz ~= nil then return JP.gespraech.angebotSatz(p.wer, p.angebot) end
        return JP.gespraech.satz(p.wer, "angebot")
    end
    if p.s == nil then
        local f = p.f
        local key = reihum("hw_jp_besuch_" .. wer .. "_danach", monat) or "hw_jp_besuch_jemand_danach1"
        return S.text(key, tostring(f.taufe or f.name or "?"))
    end
    local s, stand = p.s, standVon(p.s)
    local basis = "hw_jp_" .. s.id .. (s.kapitel or 1) .. "_b"
    local etappe = s.etappe or 1
    local keys = { basis .. etappe .. "_" .. stand }
    -- der eigene Begruessungssatz des Vorhabens gilt nur ganz am Anfang
    if etappe <= 1 or stand ~= "offen" then keys[#keys + 1] = basis .. "_" .. stand end
    for _, key in ipairs(keys) do
        if S.hat(key) then return S.text(key) end
    end
    local key = reihum("hw_jp_besuch_" .. wer .. "_" .. stand, etappe + monat) or ("hw_jp_besuch_jemand_" .. stand .. "1")
    return S.text(key)
end

local function geld(n)
    local t = nil
    pcall(function() t = g_i18n:formatMoney(n, 0, true, false) end)
    return t or tostring(n)
end

local function kontostand(farmId)
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    return farm ~= nil and tonumber(farm.money) or 0
end

local function offeneRechnung(p)
    local s = p.s
    return s ~= nil and s.zustand == "etappe" and (s.betrag or 0) > 0 and not s.bezahlt
end

local function zahle(slot)
    HW.net.sendAction("jahr", "besuchZahlen", { slot })
    S.uhr = S.TAKT_MS
end

-- das Gespraech (Baeume in JPGespraechDaten.lua). start und ctx: nur, wenn es nach einem Fenster weitergeht
function B.gespraech(p, start, ctx)
    local F, G = JP.figuren, JP.gespraech
    local baum = G ~= nil and G.BAUM ~= nil and (G.BAUM[p.wer] or G.BAUM.jemand) or nil
    if baum == nil then return false end
    local key = "figur:" .. p.wer
    if F == nil or F.zustand(key) ~= "da" then key = nil end
    if ctx == nil then
        ctx = { wer = p.wer, p = p, slot = p.slot, index = p.index, suche = p.suche }
        start = baum.start(ctx)
    end
    local name = p.wer == "kiste" and S.text("hw_jd_kiste_name") or B.kurz(p)
    return G.starte({ key = key, name = name, start = start, ctx = ctx, knoten = baum.knoten })
end

-- ohne eigenes Fenster: die Fenster des Spiels
function B.reden(p)
    if B.gespraech(p) then return end
    if p.wer == "kiste" then return end
    local text = B.kurz(p) .. ": " .. B.satz(p)
    local s = p.s
    local offen = offeneRechnung(p)
    if not offen or YesNoDialog == nil then
        if InfoDialog ~= nil and InfoDialog.show ~= nil then InfoDialog.show(text) end
        return
    end
    local betrag, slot = s.betrag, p.slot
    YesNoDialog.show(function(ja)
        if not ja then return end
        if kontostand(S.meinHof()) < betrag then
            InfoDialog.show(S.text("hw_jp_besuch_geld", geld(betrag)))
            return
        end
        zahle(slot)
    end, nil, text, B.kurz(p), S.text("hw_jp_besuch_zahlen", geld(betrag)), S.text("hw_jp_besuch_spaeter"))
end

-- liegt das Teil an einem Ort ohne Person und stellt niemand sonst die Kiste hin (Paket M4 fehlt),
-- steht dort ein Schild zum Mitnehmen
local function kisten(data, soll)
    if JP.requisit ~= nil and JP.requisit.stelle ~= nil then return end
    for _, slot in ipairs(B.SLOTS) do
        local s = data[slot]
        local g = s ~= nil and s.extra ~= nil and s.extra.gem or nil
        if type(g) == "table" and g.art == "suche" and not g.ok and s.zustand == "etappe" then
            for _, ort in ipairs(g.orte or {}) do
                if B.SUCHE_BEI[ort] == nil then
                    local x, y, z, ry = JP.punkt(ort, "stand")
                    if x ~= nil then
                        soll["kiste:" .. ort] = { key = "kiste:" .. ort, modell = "platz", x = x, y = y, z = z,
                            ry = ry or 0, radius = B.NAH, tastentext = S.text("hw_jd_kiste_knopf"),
                            run = function(o) B.reden(o.daten) end,
                            daten = { wer = "kiste", suche = { slot = slot, ort = ort, hier = g.ort == ort, ok = false } } }
                    end
                end
            end
        end
    end
end

local function reden(o) B.reden(o.daten) end

S.quellen[#S.quellen + 1] = function(data, soll)
    if JP.standplatz == nil then return end
    local F = JP.figuren
    for wer, p in pairs(B.personen(data)) do
        local x, y, z, ry = JP.standplatz(wer, p.name)
        if x ~= nil then
            local o = { key = "platz:" .. wer, ry = ry or 0, radius = B.NAH, tastentext = B.knopf(p), run = reden, daten = p }
            -- fuer das Kartensymbol zaehlt jede Person, auch die mit Schild oder weit weg
            B.leute[#B.leute + 1] = { wer = wer, name = B.kurz(p), x = x, y = y, z = z, ry = ry or 0 }
            if F ~= nil and F.kann(wer) then
                -- die Person selbst steht da, die Stelle hat kein Modell
                o.x, o.y, o.z = x, y, z
                B.figuren[#B.figuren + 1] = { key = "figur:" .. wer, wer = wer, x = x, y = y, z = z, ry = ry or 0 }
            else
                local sx, sz = S.versatz(x, z, ry or 0, 0, B.SCHILD_SEITE)
                o.modell, o.x, o.z = "platz", sx, sz
                o.y = JP.hoehe ~= nil and JP.hoehe(sx, sz, y) or y
            end
            soll[o.key] = o
        end
    end
    kisten(data, soll)
end

-- nach jedem Abgleich der Stellen: die Figuren nachziehen (auch leer, dann gehen sie wieder)
B.figuren, B.leute = {}, {}
local syncBasis = S.sync
S.sync = function()
    B.figuren, B.leute = {}, {}
    syncBasis()
    if JP.figuren ~= nil then JP.figuren.soll(B.figuren) end
    if JP.marke ~= nil and JP.marke.leute ~= nil then JP.marke.leute(B.leute) end
end

-- Server: was die Gespraeche zusaetzlich wissen muessen, geht mit der Sicht zum Spieler-PC:
-- angebote = { { wer, slot, id, kapitel, anteil, neu, werText } }, wartet = { wer }, je Platz extra (JP.sichtExtra aus
-- Paket M1), je fertigem Eintrag bewaehrt und ausfahrt. Alles nur, wenn es das gibt.
local function angebote(farmId, st)
    local out = {}
    local function dazu(slot, d, nr)
        if d == nil or d.wer == nil then return end
        local n, e = 0, 0
        local ok = pcall(function() n, e = JP.zahlen(farmId, d) end)
        out[#out + 1] = { wer = d.wer, slot = slot, id = d.id, kapitel = d.kapitel or 1, anteil = ok and e or 0,
            neu = ok and n or 0, werText = JP.werText(farmId, { nr = nr }, d) }
    end
    if st.angebot ~= nil and st.reihe == nil then
        for _, k in ipairs(st.angebot.paar or {}) do
            local id, kap = string.match(k, "^(.-):(%d+)$")
            if id ~= nil then dazu("reihe", JP.def(id, tonumber(kap)), (st.nr or 0) + 1) end
        end
    end
    if st.fest ~= nil and st.fest.zustand == "angebot" then dazu("fest", JP.defVon(st.fest), st.fest.nr) end
    return out
end

local sichtBasis = JP.sicht
function JP.sicht(farmId)
    local data = sichtBasis(farmId)
    local ok, err = pcall(function()
        local st = JP.hof(farmId)
        data.angebote = angebote(farmId, st)
        if type(st.wartet) == "table" then
            local d = JP.def(st.wartet.id, st.wartet.kapitel or 1)
            if d ~= nil then data.wartet = { wer = d.wer } end
        end
        for _, slot in ipairs(JP.SLOTS) do
            if data[slot] ~= nil and st[slot] ~= nil and JP.sichtExtra ~= nil then
                data[slot].extra = JP.sichtExtra(farmId, st[slot], slot)
            end
        end
        for i, f in ipairs(st.fertig or {}) do
            local e = data.fertig ~= nil and data.fertig[i] or nil
            if e ~= nil then e.bewaehrt, e.ausfahrt = f.bewaehrt, f.ausfahrt end
        end
    end)
    if not ok then HW.log("jahr", "Sicht fuers Gespraech: " .. tostring(err)) end
    return data
end

-- Server: die offene Rechnung aus dem Gespraech heraus bezahlen
local aktionBasis = JP.aktion
JP.aktion = function(farmId, name, args, connection)
    if name == "besuchZahlen" then
        local slot = args ~= nil and args[1] or nil
        if (slot ~= "reihe" and slot ~= "fest") or not JP.laeuft() or not HW.vehicles.isRealFarm(farmId) then return false end
        if connection ~= nil and HW.net.hasPermission ~= nil
            and not HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY") then return false end
        local ok = JP.bezahlen(farmId, slot)
        if ok and JP.post ~= nil then JP.post(farmId, "quittung", "hw_jp_besuch_quittung") end
        return ok == true
    end
    return aktionBasis(farmId, name, args, connection)
end
