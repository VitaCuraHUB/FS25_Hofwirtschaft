-- FS25_Hofwirtschaft - Jahresprogramm: was die Leute sagen und was man ihnen antwortet.
-- Die Gespraechsbaeume zu JPGespraech.lua. Texte: l10n/parts/jahrdialog_*.xml (hw_jd_<wer>_<name>, sonst
-- hw_jd_alle_<name>; "_ohne" ist die Fassung ohne Namen oder Zahl). Alles laeuft auf dem eigenen PC; was etwas
-- bewirkt, geht als Aktion an den Server, und das Gespraech wartet kurz auf die neue Sicht.
--
--   JP.gespraech.BAUM[wer] = { start = function(ctx) return knotenId end, knoten = function(id, ctx) return Knoten end }
--   JP.gespraech.TAT[name] = function(ctx, weiter)  -> naechster Knoten (oder "wart")
--   ctx: { wer, slot, p (Person aus JPBesuch), index (fertiger Eintrag), suche = { slot, ort, hier, ok } }
--
-- Aktionen aus JPTaten.lua (Paket M1) werden nur angeboten, wenn JP.restAbgeben vorhanden ist.
-- Nur ASCII. Im Spiel gesehen (02.01.2027): Gespraeche mit Henning sowie Angebot und Herdbuch bei Dr. Sommer; die uebrigen sind offen.

local JP = HW.jahr
local G = JP.gespraech

G.BAUM, G.TAT = {}, {}
G.WARTE_MS, G.LIEFER_MS, G.PRUEF_MS = 6000, 25000, 3000
G.NEBEN_M = 15           -- so nah gilt der andere als "auch da"
G.SCHLEPPER_M = 15       -- so nah muss der Schlepper zum Abhoeren stehen
G.MASCHINE_M = 30        -- so nah muss die Maschine bei der ersten Ausfahrt stehen
G.gehoert = {}           -- Stand, den die Person in dieser Sitzung schon erzaehlt hat
G.angelassen = {}        -- slot -> true: der erste Anlasser ist in dieser Sitzung gelaufen

local function S() return JP.spur end
local function hat(k) return S().hat(k) end
local function tx(k) return S().text(k) end

local function geld(n)
    local t = nil
    pcall(function() t = g_i18n:formatMoney(n, 0, true, false) end)
    return t or tostring(n)
end

-- ------------------------------------------------------------------ Texte

local function schluessel(wer, name)
    for _, k in ipairs({ "hw_jd_" .. wer .. "_" .. name, "hw_jd_alle_" .. name }) do
        if hat(k) then return k end
    end
    return "hw_jd_" .. name
end

-- der Satz einer Person; fehlt ein Wert fuer einen Platzhalter, kommt die Fassung "_ohne"
function G.satz(wer, name, v)
    local k = schluessel(wer, name)
    local t = tx(k)
    for n in string.gmatch(t, "{(%a+)}") do
        if v == nil or v[n] == nil or v[n] == "" then
            if hat(k .. "_ohne") then t = tx(k .. "_ohne") end
            break
        end
    end
    return (string.gsub(t, "{(%a+)}", function(n) return v ~= nil and v[n] ~= nil and tostring(v[n]) or "" end))
end

-- lange Geschichten (die Angebotstexte im Bestand) in Happen von hoechstens zwei Saetzen
function G.happen(text, max)
    max = max or 150
    -- der Punkt in "Dr. Sommer" beendet keinen Satz
    local saetze, rest = {}, string.gsub(tostring(text), "Dr%. ", "Dr.\1") .. " "
    for satz in string.gmatch(rest, "(.-[%.%!%?][\"]?) ") do saetze[#saetze + 1] = (string.gsub(string.gsub(satz, "^%s+", ""), "\1", " ")) end
    if #saetze == 0 then return { tostring(text) } end
    local out, jetzt, n = {}, "", 0
    for _, s in ipairs(saetze) do
        if n > 0 and (n >= 2 or #jetzt + #s + 1 > max) then
            out[#out + 1] = jetzt
            jetzt, n = "", 0
        end
        jetzt = n == 0 and s or (jetzt .. " " .. s)
        n = n + 1
    end
    out[#out + 1] = jetzt
    return out
end

-- ------------------------------------------------------------------ Wer ist wer

local function nickname(userId)
    local n = nil
    pcall(function() n = g_currentMission.userManager:getUserByUserId(userId):getNickname() end)
    if n == "" then return nil end
    return n
end

function G.ich()
    local id = nil
    pcall(function() id = g_currentMission.playerUserId end)
    return id ~= nil and nickname(id) or nil
end

-- die anderen Spieler des eigenen Hofs, die gerade da sind: { name, x, z }
function G.andere()
    local out = {}
    pcall(function()
        local hof = S().meinHof()
        for _, pl in pairs(g_currentMission.playerSystem.players) do
            if pl ~= g_localPlayer and pl.farmId == hof then
                local x, z
                pcall(function() local px, _, pz = pl:getPosition() x, z = px, pz end)
                out[#out + 1] = { name = nickname(pl.userId), x = x, z = z }
            end
        end
    end)
    return out
end

-- {er}: der Name nur, wenn genau ein anderer da ist; zweiter Wert: steht jemand vom Hof daneben?
local function er()
    local l = G.andere()
    local nah = false
    local px, _, pz = JP.figuren.spielerPos()
    for _, o in ipairs(l) do
        if px ~= nil and o.x ~= nil and (px - o.x) ^ 2 + (pz - o.z) ^ 2 <= G.NEBEN_M ^ 2 then nah = true end
    end
    return #l == 1 and l[1].name or nil, nah
end

local function werName(wer)
    if type(wer) ~= "string" or wer == "" then return nil end
    if wer == G.ich() then return tx("hw_jd_alle_du") end
    return wer
end

-- ------------------------------------------------------------------ Sicht

local function daten()
    local hof = S().meinHof()
    local d = hof ~= nil and JP.daten(hof) or nil
    return d or {}
end
G.daten = daten

local function sicht(ctx) return ctx.slot ~= nil and daten()[ctx.slot] or nil end
local function extra(s) return s ~= nil and s.extra or {} end
local function def(s) return s ~= nil and JP.def(s.id, s.kapitel or 1) or nil end
local function etappeDef(s)
    local d = def(s)
    return d ~= nil and s.etappe ~= nil and d.etappen[s.etappe] or nil
end
-- sind die neuen Aktionen (Paket M1) da?
local function taten() return JP.restAbgeben ~= nil end

local function angebot(ctx)
    for _, a in ipairs(daten().angebote or {}) do
        if a.wer == ctx.wer then return a end
    end
    return nil
end

local function fertigEintrag(ctx) return ctx.index ~= nil and (daten().fertig or {})[ctx.index] or nil end

local function offen(s) return s ~= nil and s.zustand == "etappe" and (s.betrag or 0) > 0 and not s.bezahlt end

local function weg(s, seite)
    for _, w in ipairs(s ~= nil and s.wege or {}) do
        if w.seite == seite then return w end
    end
    return nil
end

local function kannRest(s)
    if not taten() or s == nil or s.zustand ~= "etappe" or extra(s).rest then return false end
    if extra(s).kannRest ~= nil then return extra(s).kannRest == true end
    local l = s.wege or {}
    return s.bezahlt == true and #l == 2 and (l[1].ok == true) ~= (l[2].ok == true)
end

-- der Gemeinsam-Teil (Suche), solange er offen ist
local function suche(s)
    local g = extra(s).gem
    if type(g) == "table" and g.art == "suche" and not g.ok and s.zustand == "etappe" then return g end
    return nil
end
G.suche = suche

local function darfZahlen()
    local darf = nil
    pcall(function() darf = g_currentMission:getHasPlayerPermission("transferMoney") end)
    return darf ~= false
end

local function kontostand()
    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(S().meinHof()) or nil
    return farm ~= nil and tonumber(farm.money) or 0
end

-- ------------------------------------------------------------------ Taten (Aktionen an den Server)

local function sende(name, args)
    HW.net.sendAction("jahr", name, args)
    if S() ~= nil and S().TAKT_MS ~= nil then S().uhr = S().TAKT_MS end
end

-- auf die neue Sicht warten: dann ist ein Knoten oder eine Funktion, sonst der Knoten, wenn nichts kommt
function G.warte(ctx, pruef, dann, sonst, ms, satz)
    local ok, fertig = pcall(pruef)
    if ok and fertig and type(dann) ~= "function" then return dann end
    ctx.wart = { pruef = pruef, dann = dann, sonst = sonst or "fehler", rest = ms or G.WARTE_MS, satz = satz }
    return "wart"
end

-- gezeigt = { etappe, betrag } aus dem Knopf: hat inzwischen jemand anderes bezahlt oder ist das Vorhaben weiter,
-- geht nichts raus (sonst zahlt der Druck auf den alten Knopf die naechste Rechnung)
function G.TAT.bezahlen(ctx, weiter, gezeigt)
    local s = sicht(ctx)
    if s == nil then return "fehler" end
    if s.bezahlt == true and (gezeigt == nil or s.etappe == gezeigt.etappe) then return "schon_bezahlt" end
    if s.zustand ~= "etappe" or (gezeigt ~= nil and (s.etappe ~= gezeigt.etappe or s.betrag ~= gezeigt.betrag)) then
        return "ueberholt"
    end
    local etappe = s.etappe
    ctx.etappeVorher = etappe
    sende("besuchZahlen", { ctx.slot })
    return G.warte(ctx, function()
        local n = sicht(ctx)
        return n == nil or n.bezahlt == true or n.zustand ~= "etappe" or n.etappe ~= etappe
    end, weiter)
end

function G.TAT.annehmen(ctx, weiter)
    local a = angebot(ctx)
    if a == nil then
        -- der andere am Hof hat inzwischen zugesagt: einfach dort weitermachen
        local n = sicht(ctx)
        if n ~= nil and n.id == ctx.angebotId and n.zustand ~= "angebot" then
            return G.warte(ctx, function() return true end, weiter)
        end
        return "ueberholt"
    end
    ctx.slot = a.slot
    sende("gAnnehmen", { a.slot, a.id, a.kapitel })
    return G.warte(ctx, function()
        local n = sicht(ctx)
        return n ~= nil and n.id == a.id and n.zustand ~= "angebot"
    end, weiter)
end

function G.TAT.rest(ctx, weiter)
    local s = sicht(ctx)
    if s == nil then return "fehler" end
    if not kannRest(s) then return "ueberholt" end
    local etappe = s.etappe
    sende("gRest", { ctx.slot })
    return G.warte(ctx, function()
        local n = sicht(ctx)
        return n == nil or extra(n).rest ~= nil or n.zustand ~= "etappe" or n.etappe ~= etappe
    end, weiter)
end

function G.TAT.fund(ctx, weiter)
    local q = ctx.suche
    if q == nil then return "fehler" end
    sende("gFund", { q.slot, q.ort })
    return G.warte(ctx, function()
        local n = daten()[q.slot]
        return n == nil or suche(n) == nil
    end, weiter)
end

function G.TAT.moment(ctx, weiter)
    if taten() then sende("gMoment", { ctx.slot, "anlasser", select(2, er()) }) end
    G.angelassen[ctx.slot] = true
    return weiter
end

-- was Dr. Sommer zuletzt gesehen hat: { n, g, leer, ok, marke } oder nil. Server: extra.stall = { tiere, gesund,
-- trog, ok, monat } (JPTaten.lua)
local function stallStand(s)
    local x = extra(s)
    local p = type(x.pruefung) == "table" and x.pruefung or nil
    if p == nil and type(x.stall) == "table" then
        local t = x.stall
        p = { n = t.tiere, g = t.gesund, leer = t.trog == false, ok = t.ok, nr = t.monat }
    end
    if p == nil then return nil end
    p.marke = table.concat({ tostring(p.nr), tostring(p.n), tostring(p.g), tostring(p.leer), tostring(p.ok) }, ":")
    return p
end

local function gesundGenug(p) return (tonumber(p.g) or 0) >= ((JP.WERTE or {}).gesundZiel or 80) end

function G.TAT.pruefung(ctx, weiter)
    local s = sicht(ctx)
    if s == nil then return "fehler" end
    local etappe, alt = s.etappe, stallStand(s)
    local vorher = alt ~= nil and alt.marke or nil
    local function neu()
        local p = stallStand(sicht(ctx))
        if p ~= nil and p.marke ~= vorher then return p end
        return nil
    end
    local function bestanden()
        local n = sicht(ctx)
        local w = weg(n, "tiere")
        return n == nil or n.zustand ~= "etappe" or n.etappe ~= etappe or (w ~= nil and w.ok == true)
    end
    sende("gPruefung", { ctx.slot })
    return G.warte(ctx, function() return bestanden() or neu() ~= nil end, function()
        local p = neu()
        if bestanden() then
            ctx.zahlen = p ~= nil and p.ok ~= false and p or nil
            G.springe("pruef_ok")
            return
        end
        ctx.zahlen = p
        G.springe(p == nil and "pruef_nicht" or p.leer and "pruef_leer" or gesundGenug(p) and "pruef_nicht" or "pruef_krank")
    end, "pruef_nicht", G.PRUEF_MS)
end

function G.TAT.lack(ctx, weiter, wahl)
    local s = sicht(ctx)
    if s == nil or s.zustand ~= "etappe" or extra(s).lack ~= nil then return "ueberholt" end
    if wahl == "alt" and s.bezahlt == true then return "lack_zu_spaet" end
    sende("gLack", { ctx.slot, wahl })
    return G.warte(ctx, function()
        local n = sicht(ctx)
        return n == nil or extra(n).lack ~= nil or n.zustand ~= "etappe"
    end, weiter)
end

function G.TAT.abholen(ctx, weiter)
    sende("gAbholen", { ctx.slot })
    return G.warte(ctx, function()
        local n = sicht(ctx)
        return n == nil or n.zustand ~= "uebergabe"
    end, weiter, "fehler", G.LIEFER_MS, "lieferwart")
end

function G.TAT.ausfahrt(ctx, weiter)
    if ctx.index ~= nil then sende("gAusfahrt", { ctx.index }) end
    return weiter
end

-- ------------------------------------------------------------------ Maschinenwahl (Fenster aus Paket M3)

local function fensterDa() return JP.fenster ~= nil and JP.fenster.wahl ~= nil end

-- nach dem Schliessen des Fensters wieder mit der Person reden (gWaehlen hat das Fenster schon geschickt)
local function nachWahl(ctx, gewaehlt)
    G.spaeter = { ms = 200, fn = function()
        if JP.besuch == nil or ctx.p == nil then return end
        local start = "keine"
        local n = sicht(ctx)
        if not gewaehlt and n ~= nil and n.zustand ~= "wahl" then
            start = "gewaehlt"      -- der andere war schneller, dann ist das Fenster von selbst zugegangen
        elseif gewaehlt ~= nil and gewaehlt ~= false then
            ctx.wart = { rest = G.WARTE_MS, sonst = "fehler", dann = "gewaehlt", pruef = function()
                local n = sicht(ctx)
                return n ~= nil and n.zustand ~= "wahl"
            end }
            local ok, fertig = pcall(ctx.wart.pruef)
            start = (ok and fertig) and "gewaehlt" or "wart"
        end
        JP.besuch.gespraech(ctx.p, start, ctx)
    end }
end

function G.TAT.wahlFenster(ctx)
    if not fensterDa() then return "buch" end
    local ok, auf = pcall(JP.fenster.wahl, ctx.slot, function(gewaehlt) nachWahl(ctx, gewaehlt) end)
    if not ok then HW.log("jahr", "Maschinenwahl: " .. tostring(auf)) end
    -- geht das Fenster hier nicht, steht die Person nicht stumm da
    if not ok or auf == false then
        G.spaeter = { ms = 200, fn = function()
            if JP.besuch ~= nil and ctx.p ~= nil then JP.besuch.gespraech(ctx.p, "buch", ctx) end
        end }
    end
end

-- ------------------------------------------------------------------ Maschinen in der Welt

-- der eigene Schlepper (oder was sonst einen Motor hat) in der Naehe
function G.schlepper()
    local bester, weit = nil, G.SCHLEPPER_M ^ 2
    pcall(function()
        local hof = S().meinHof()
        local px, _, pz = JP.figuren.spielerPos()
        for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
            if v.ownerFarmId == hof and v.spec_motorized ~= nil and v.getDamageAmount ~= nil and v.rootNode ~= nil then
                local x, _, z = getWorldTranslation(v.rootNode)
                local d = (x - px) ^ 2 + (z - pz) ^ 2
                if d < weit then bester, weit = v, d end
            end
        end
    end)
    return bester
end

-- steht die gelieferte Maschine in der Naehe? Nicht auffindbar: nicht aufhalten
local function maschineNah(f)
    if f == nil or type(f.uids) ~= "table" or #f.uids == 0 then return true end
    local gefunden, nah = false, false
    pcall(function()
        local px, _, pz = JP.figuren.spielerPos()
        local uids = {}
        for _, u in ipairs(f.uids) do uids[u] = true end
        for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
            local u = v.getUniqueId ~= nil and v:getUniqueId() or v.uniqueId
            if u ~= nil and uids[u] and v.rootNode ~= nil then
                gefunden = true
                local x, _, z = getWorldTranslation(v.rootNode)
                if (x - px) ^ 2 + (z - pz) ^ 2 <= G.MASCHINE_M ^ 2 then nah = true end
            end
        end
    end)
    return nah or not gefunden
end

local function regnet()
    local r = 0
    pcall(function() r = g_currentMission.environment.weather:getRainFallScale() end)
    return (tonumber(r) or 0) > 0.1
end

-- der Anlasser an der ausgestellten Maschine (JPSchau.lua), mit Blick darauf
local function orgeln(ctx, gut)
    if JP.schau == nil then return end
    local key = "schau:" .. tostring(ctx.slot)
    pcall(function()
        local r = JP.schau.da[key]
        if r ~= nil and r.v ~= nil and G.kamera.blickAuf ~= nil then G.kamera.blickAuf(r.v.rootNode) end
        JP.schau.anlasser(key, gut)
    end)
end

-- der erste Anlasser steht an: nach der Etappe mit moment = "anlasser" (sonst Scheune nach drei Etappen)
local function anlasserDran(ctx, s)
    if ctx.wer ~= "werkstatt" or s == nil or s.datei == nil or G.angelassen[ctx.slot] or JP.schau == nil
        or (s.zustand ~= "etappe" and s.zustand ~= "warten") then return false end
    local m = extra(s).moment
    if type(m) == "table" and m.anlasser ~= nil then return false end
    local d, geschafft = def(s), s.geschafft or 0
    if d == nil then return false end
    local nach = nil
    for i, et in ipairs(d.etappen) do
        if et.moment == "anlasser" then nach = i end
    end
    if nach == nil and s.id == "scheune" and (s.kapitel or 1) == 1 then nach = 3 end
    -- nur in der Etappe direkt danach, sonst ist der Moment vorbei
    return nach ~= nil and geschafft >= nach and geschafft <= nach + 1
end

-- ------------------------------------------------------------------ Bausteine

local function a(wer, name, zu, tu) return { text = G.satz(wer, name), zu = zu, tu = tu } end
local function ende(wer, name) return a(wer, name or "spaeter") end
local function bisbald() return { text = tx("hw_jd_bisbald") } end
-- ohne Freigabe zum Ueberweisen lehnt der Server ab: dann gleich ausgegraut mit Grund
local function mitRecht(antwort)
    if not darfZahlen() then antwort.aus, antwort.grund = true, tx("hw_jd_recht") end
    return antwort
end
local function knopfAbholen(wer, ctx)
    return mitRecht(a(wer, "abholen", "geliefert", function() return G.TAT.abholen(ctx, "geliefert") end))
end

-- "Teile bezahlen" mit Preis; ausgegraut mit Grund, wenn Geld oder Freigabe fehlen
local function bezahlen(ctx, s)
    local grund = nil
    if not darfZahlen() then grund = tx("hw_jd_recht")
    elseif kontostand() < (s.betrag or 0) then grund = tx("hw_jd_geld") end
    local dank = (s.etappe or 1) <= 1 and "dank" or "quittung"
    local gezeigt = { etappe = s.etappe, betrag = s.betrag }
    return { text = G.satz(ctx.wer, "bezahlen"), preis = s.betrag, aus = grund ~= nil, grund = grund,
        zu = dank, tu = function() return G.TAT.bezahlen(ctx, dank, gezeigt) end }
end

local function hoerAntwort(ctx)
    if ctx.wer ~= "werkstatt" or G.schlepper() == nil then return nil end
    return a(ctx.wer, "hoer", "hoer")
end

-- was bei dieser Person gerade Besonderes ansteht: eine Antwort oder nil
local function besonderes(ctx, s)
    if anlasserDran(ctx, s) then return a(ctx.wer, "anlasser_frage", "anlasser") end
    local et = etappeDef(s)
    if et ~= nil and s.zustand == "etappe" and taten() then
        if et.lack and extra(s).lack == nil and offen(s) then
            return a(ctx.wer, "lack_frage", regnet() and "regen" or "lack")
        end
        local w = weg(s, "tiere")
        if et.pruefung == "stall" and ctx.wer == "zuchtwartin" and w ~= nil and not w.ok then
            return a(ctx.wer, "pruef_frage", "pruef")
        end
    end
    if suche(s) ~= nil and hat("hw_jd_" .. ctx.wer .. "_suche") then return a(ctx.wer, "suche_frage", "suche") end
    return nil
end

-- eine Zeile zu einem offenen oder fertigen Teil
local function teilZeile(ctx, s, w)
    local name = w.seite == "tiere" and "vieh" or "draussen"
    local x
    if w.ok then
        local wer = (extra(s).wer or {})[w.seite]
        if wer ~= nil and wer == G.ich() then x = G.satz(ctx.wer, "fertig_du")
        else x = G.satz(ctx.wer, "fertig_wer", { wer = werName(wer) }) end
    else
        local l = {}
        for _, c in ipairs(w.teile or {}) do l[#l + 1] = HW.menu.cell(c) end
        x = table.concat(l, ", ")
        if x == "" or #x > 64 then x = G.satz(ctx.wer, "offen") end
    end
    return G.satz(ctx.wer, name, { x = x })
end

local function standZeilen(ctx, s)
    local l = {}
    if s.regel == "anzahl" then
        l[1] = G.satz(ctx.wer, "anzahl", { n = tostring(s.ok or 0), g = tostring(s.soll or 0) })
    else
        for _, w in ipairs(s.wege or {}) do l[#l + 1] = teilZeile(ctx, s, w) end
    end
    if suche(s) ~= nil then l[#l + 1] = G.satz(ctx.wer, "gemeinsam", { x = G.satz(ctx.wer, "teil") }) end
    if #l == 0 then l[1] = G.satz(ctx.wer, "rechnung") end
    return table.concat(l, "\n")
end

local function reihum(zahl) return (HW.month() % zahl) + 1 end

local function besuchSatz(ctx) return JP.besuch.satz(ctx.p) end

-- ------------------------------------------------------------------ Knoten

local N = {}

-- Angebot ----------------------------------------------------------

-- wer mehrere Vorhaben hat (oder ein zweites Kapitel), faengt nicht mit dem Satz des ersten an
local function vorhabenVon(o) return o ~= nil and o.id ~= nil and o.id .. tostring(o.kapitel or 1) or nil end

function G.angebotSatz(wer, o, kurz)
    local v = vorhabenVon(o)
    local eigen = v ~= nil and "hw_jd_" .. wer .. "_angebot_" .. v or nil
    if eigen ~= nil and hat(eigen) then
        if not kurz then return tx(eigen) end
        return hat(eigen .. "_kurz") and tx(eigen .. "_kurz") or tx("hw_jd_alle_angebot_kurz")
    end
    return G.satz(wer, kurz and "angebot_kurz" or "angebot")
end

function N.angebot(ctx)
    local wer = ctx.wer
    local o = angebot(ctx)
    local text = G.angebotSatz(wer, o, ctx.kurz)
    -- die eigenen Baeume von Henning und Dr. Sommer erzaehlen nur das erste Kapitel
    if o ~= nil and (o.kapitel or 1) > 1 then
        return { text = text, antworten = { a(wer, "worum", "geschichte1"), a(wer, "dabei", "zusage"), a(wer, "andermal", "andermal") } }
    end
    if wer == "werkstatt" then
        return { text = text, antworten = { a(wer, "brauchst", "plan"), a(wer, "zeigen", "zusage"), a(wer, "andermal", "andermal") } }
    elseif wer == "zuchtwartin" then
        return { text = text, antworten = { a(wer, "was", "herdbuch"), a(wer, "bekommen", "siegel"), a(wer, "andermal", "andermal") } }
    end
    return { text = text, antworten = { a(wer, "worum", "geschichte1"), a(wer, "dabei", "zusage"), a(wer, "andermal", "andermal") } }
end

local function anteil(ctx)
    local o = angebot(ctx)
    return o ~= nil and (o.anteil or 0) > 0 and geld(o.anteil) or nil
end

-- nach der Geschichte: zusagen, oder (nur zum Kennenlernen) verabschieden
local function nachInfo(ctx, antworten)
    local wer = ctx.wer
    if ctx.nurSchauen then return { a(wer, "bisdann") } end
    antworten[#antworten + 1] = a(wer, "zeigen", "zusage")
    antworten[#antworten + 1] = a(wer, "andermal", "andermal")
    return antworten
end

function N.plan(ctx)
    local l = ctx.nurSchauen and { a(ctx.wer, "bisdann") } or nachInfo(ctx, { a(ctx.wer, "unsre", "papiere") })
    return { text = G.satz(ctx.wer, "plan", { a = anteil(ctx) }), antworten = l }
end

function N.papiere(ctx) return { text = G.satz(ctx.wer, "papiere"), antworten = nachInfo(ctx, {}) } end

function N.herdbuch(ctx)
    local l = { a(ctx.wer, "bekommen", "siegel") }
    l[2] = ctx.nurSchauen and a(ctx.wer, "bisdann") or a(ctx.wer, "andermal", "andermal")
    return { text = G.satz(ctx.wer, "herdbuch", { a = anteil(ctx) }), antworten = l }
end

function N.siegel(ctx) return { text = G.satz(ctx.wer, "siegel"), antworten = nachInfo(ctx, {}) } end

-- die Geschichte der uebrigen Vorhaben, Happen fuer Happen
local function geschichte(ctx, i)
    local o = angebot(ctx)
    if o == nil then return nil end
    -- in eigenen Worten (hw_jd_<wer>_geschichte_<vorhaben>_1, _2), sonst der erzaehlende Text aus dem Bestand
    local eigen, happen = "hw_jd_" .. ctx.wer .. "_geschichte_" .. vorhabenVon(o) .. "_", {}
    while hat(eigen .. (#happen + 1)) do happen[#happen + 1] = tx(eigen .. (#happen + 1)) end
    if #happen == 0 then
        local key = "hw_jp_" .. o.id .. (o.kapitel or 1) .. "_a"
        happen = G.happen(hat(key) and tx(key) or G.satz(ctx.wer, "angebot"))
    end
    if happen[i] == nil then return nil end
    if happen[i + 1] ~= nil then return { text = happen[i], weiter = "geschichte" .. (i + 1) } end
    return { text = happen[i], antworten = { a(ctx.wer, "dabei", "zusage"), a(ctx.wer, "andermal", "andermal") } }
end

function N.andermal(ctx) return { text = G.satz(ctx.wer, "abschied") } end

function N.zusage(ctx)
    local wer = ctx.wer
    if not taten() then return N.buch(ctx) end
    local function ja()
        return G.TAT.annehmen(ctx, function()
            local s = sicht(ctx)
            if fensterDa() and s ~= nil and s.zustand == "wahl" then
                G.beende()
                -- erst im naechsten Moment: das Gespraech ist dann sicher zu
                G.spaeter = { ms = 150, fn = function() G.TAT.wahlFenster(ctx) end }
            else
                G.springe(s ~= nil and s.zustand == "wahl" and "buch" or "los")
            end
        end)
    end
    -- bei der Einweihung wird vorher nichts ausgesucht
    local o = angebot(ctx)
    local d = o ~= nil and JP.def(o.id, o.kapitel or 1) or nil
    return { text = G.satz(wer, d ~= nil and d.art == "fest" and "zusage_fest" or "zusage"), antworten = {
        mitRecht(a(wer, "zusage_ja", "wart", ja)), a(wer, wer == "werkstatt" and "zusage_nein" or "ueberlegen", "ueberlegt") } }
end

function N.ueberlegt(ctx)
    local key = "hw_jd_" .. ctx.wer .. "_ueberlegt"
    return { text = hat(key) and tx(key) or G.satz(ctx.wer, "abschied") }
end

-- Wahl -------------------------------------------------------------

local function zeigAntwort(ctx, name)
    local wer = ctx.wer
    if name == nil then name = (wer == "werkstatt" or wer == "zuchtwartin") and "zeigen" or "ansehen" end
    return { text = G.satz(wer, name), tu = function() G.TAT.wahlFenster(ctx) end }
end

function N.buch(ctx) return { text = G.satz(ctx.wer, "buch") } end

function N.auswahl(ctx)
    if not fensterDa() then return N.buch(ctx) end
    return { text = G.satz(ctx.wer, "auswahl"), antworten = { zeigAntwort(ctx), ende(ctx.wer) } }
end

function N.keine(ctx)
    return { text = G.satz(ctx.wer, "keine"), antworten = { zeigAntwort(ctx, "nochmal"), ende(ctx.wer) } }
end

function N.gewaehlt(ctx)
    local s = sicht(ctx)
    return { text = G.satz(ctx.wer, "gewaehlt", { m = s ~= nil and s.maschine or nil }),
        antworten = { a(ctx.wer, "und", "los") } }
end

function N.los(ctx)
    local s = sicht(ctx)
    if offen(s) then
        return { text = G.satz(ctx.wer, "los"), antworten = { bezahlen(ctx, s), ende(ctx.wer) } }
    end
    return { text = G.satz(ctx.wer, "los_frei") }
end

function N.dank(ctx) return { text = G.satz(ctx.wer, "dank") } end
function N.quittung(ctx)
    local key = "hw_jd_" .. ctx.wer .. "_quittung"
    return { text = hat(key) and tx(key) or G.satz(ctx.wer, "dank") }
end

-- Etappe laeuft -----------------------------------------------------

function N.etappe(ctx)
    local s = sicht(ctx)
    if s == nil then return N.fehler(ctx) end
    local wer = ctx.wer
    local satz = "hw_jp_" .. s.id .. (s.kapitel or 1) .. "_e" .. tostring(s.etappe) .. "_s"
    local text
    if extra(s).rest ~= nil then text = G.satz(wer, "rest_laeuft")
    elseif not ctx.kurz then text = hat(satz) and tx(satz) or besuchSatz(ctx)
    elseif s.stand == "halb" then text = besuchSatz(ctx)
    else text = G.satz(wer, "kurz") end
    local l = {}
    local b = besonderes(ctx, s)
    if b ~= nil then l[#l + 1] = b
    elseif offen(s) then l[#l + 1] = bezahlen(ctx, s) end
    l[#l + 1] = a(wer, "fehlt", "fehlt")
    l[#l + 1] = bisbald()
    return { text = text, antworten = l }
end

function N.fehlt(ctx)
    local s = sicht(ctx)
    if s == nil then return N.fehler(ctx) end
    local l = {}
    -- steht die Lackwahl noch aus, kommt sie vor der Rechnung (danach aendert sich der Betrag nicht mehr)
    local et = etappeDef(s)
    if offen(s) and taten() and et ~= nil and et.lack and extra(s).lack == nil then l[#l + 1] = besonderes(ctx, s)
    elseif offen(s) then l[#l + 1] = bezahlen(ctx, s)
    elseif kannRest(s) then l[#l + 1] = a(ctx.wer, "rest", "rest") end
    local h = hoerAntwort(ctx)
    if h ~= nil then l[#l + 1] = h end
    l[#l + 1] = a(ctx.wer, "klar")
    return { text = standZeilen(ctx, s), antworten = l }
end

function N.rest(ctx)
    return { text = G.satz(ctx.wer, "rest_frage"), antworten = {
        mitRecht(a(ctx.wer, "rest_ja", "rest_ok", function() return G.TAT.rest(ctx, "rest_ok") end)),
        a(ctx.wer, "rest_nein", "rest_doch") } }
end
function N.rest_ok(ctx) return { text = G.satz(ctx.wer, "rest_ok") } end
function N.rest_doch(ctx) return { text = G.satz(ctx.wer, "rest_doch") } end

function N.hoer(ctx)
    local v = G.schlepper()
    local schaden = 0
    if v ~= nil then pcall(function() schaden = v:getDamageAmount() or 0 end) end
    local name = schaden < 0.05 and "hoer_gut" or (schaden <= 0.30 and "hoer_mittel" or "hoer_schlecht")
    return { text = G.satz(ctx.wer, name) }
end

-- Warten bis zum naechsten Monat ------------------------------------

function N.warten(ctx)
    local s = sicht(ctx)
    if s == nil then return N.fehler(ctx) end
    local wer, x = ctx.wer, extra(s)
    local text
    if ctx.kurz then
        text = hat("hw_jd_" .. wer .. "_schrauben") and G.satz(wer, "schrauben") or besuchSatz(ctx)
    elseif x.rest ~= nil then
        text = G.satz(wer, "rest_laeuft")
    elseif type(x.wer) == "table" and x.wer.feld ~= nil and x.wer.tiere ~= nil and hat("hw_jd_" .. wer .. "_fertig1") then
        text = G.satz(wer, "fertig" .. reihum(3), { wf = x.wer.feld == G.ich() and tx("hw_jd_alle_du_gross") or werName(x.wer.feld),
            wt = werName(x.wer.tiere) })
    else
        local name = "hw_jd_" .. wer .. "_warten" .. tostring(s.geschafft or s.etappe or 0)
        text = hat(name) and tx(name) or besuchSatz(ctx)
    end
    local l = {}
    local b = besonderes(ctx, s)
    if b ~= nil then l[#l + 1] = b end
    local h = hoerAntwort(ctx)
    if h ~= nil then l[#l + 1] = h end
    l[#l + 1] = bisbald()
    return { text = text, antworten = l }
end

-- Der erste Anlasser ------------------------------------------------

function N.anlasser(ctx)
    local wer = ctx.wer
    local l = { a(wer, "anlassen", "husten", function() orgeln(ctx, false) end) }
    local name, nah = er()
    if name ~= nil and not nah then l[#l + 1] = { text = G.satz(wer, "holen", { er = name }) } end
    l[#l + 1] = ende(wer)
    return { text = G.satz(wer, "anlasser"), antworten = l }
end

function N.husten(ctx)
    return { text = G.satz(ctx.wer, "husten"), antworten = { a(ctx.wer, "startnochmal", "laeuft", function()
        orgeln(ctx, true)
        return G.TAT.moment(ctx, "laeuft")
    end) } }
end

function N.laeuft(ctx)
    local wer = ctx.wer
    local name, nah = er()
    local text
    if nah then text = G.satz(wer, "laeuft_beide", { du = G.ich(), er = name })
    else text = G.satz(wer, "laeuft_allein", { er = name }) end
    return { text = text, antworten = { a(wer, "wielange", "schoene"), a(wer, "danke") } }
end

function N.schoene(ctx) return { text = G.satz(ctx.wer, "schoene") } end

-- Lack --------------------------------------------------------------

function N.regen(ctx) return { text = G.satz(ctx.wer, "regen"), weiter = "lack" } end

function N.lack(ctx)
    local wer = ctx.wer
    return { text = G.satz(wer, "lack"), antworten = { a(wer, "lack_alt_wahl", "lack_alt"), a(wer, "lack_neu_wahl", "lack_neu"),
        a(wer, "lack_rat_wahl", "lack_rat") } }
end

local function lackNehmen(ctx, wahl)
    return mitRecht(a(ctx.wer, "lack_so", "lack_ok", function() return G.TAT.lack(ctx, "lack_ok", wahl) end))
end

function N.lack_zu_spaet(ctx)
    return { text = G.satz(ctx.wer, "lack_zu_spaet"), antworten = { lackNehmen(ctx, "neu"), ende(ctx.wer) } }
end

function N.lack_alt(ctx)
    local s = sicht(ctx)
    if s ~= nil and s.bezahlt == true then return N.lack_zu_spaet(ctx) end
    local e = extra(sicht(ctx)).ersparnis
    return { text = G.satz(ctx.wer, "lack_alt", { s = (e or 0) > 0 and geld(e) or nil }),
        antworten = { lackNehmen(ctx, "alt"), a(ctx.wer, "lack_doch_neu", "lack_neu") } }
end

function N.lack_neu(ctx)
    return { text = G.satz(ctx.wer, "lack_neu"), antworten = { lackNehmen(ctx, "neu"), a(ctx.wer, "lack_doch_alt", "lack_alt") } }
end

function N.lack_rat(ctx) return { text = G.satz(ctx.wer, "lack_rat"), antworten = { a(ctx.wer, "lack_na", "lack") } } end

function N.lack_ok(ctx)
    local s = sicht(ctx)
    local l = {}
    if offen(s) then l = { bezahlen(ctx, s), ende(ctx.wer) } end
    return { text = G.satz(ctx.wer, "lack_ok"), antworten = l }
end

-- Stallpruefung -----------------------------------------------------

function N.pruef(ctx)
    local wer = ctx.wer
    return { text = G.satz(wer, "pruef"), antworten = {
        a(wer, "pruef_ja", "pruef_ok", function() return G.TAT.pruefung(ctx, "pruef_ok") end),
        a(wer, "pruef_nein", "pruef_morgen") } }
end
function N.pruef_morgen(ctx) return { text = G.satz(ctx.wer, "pruef_morgen") } end

local function pruefZahlen(ctx)
    local p = ctx.zahlen or {}
    return { n = p.n ~= nil and tostring(p.n) or nil, g = p.g ~= nil and tostring(math.floor(p.g + 0.5)) or nil }
end
function N.pruef_ok(ctx) return { text = G.satz(ctx.wer, "pruef_ok", pruefZahlen(ctx)) } end
function N.pruef_krank(ctx) return { text = G.satz(ctx.wer, "pruef_krank", pruefZahlen(ctx)) } end
function N.pruef_leer(ctx) return { text = G.satz(ctx.wer, "pruef_leer") } end
-- auch wenn sich seit dem letzten Mal nichts geaendert hat: dann nennt sie dieselben Zahlen noch einmal
function N.pruef_nicht(ctx)
    local p = stallStand(sicht(ctx))
    if p ~= nil and p.ok == false then
        ctx.zahlen = p
        if p.leer then return N.pruef_leer(ctx) end
        if not gesundGenug(p) then return N.pruef_krank(ctx) end
    end
    return { text = G.satz(ctx.wer, "pruef_nicht") }
end

-- Suche: beim Auftraggeber ------------------------------------------

local function karte(ctx, ort)
    local name = hat("hw_jp_ort_" .. ort) and tx("hw_jp_ort_" .. ort) or ort
    return { text = G.satz(ctx.wer, "zeig_karte", { x = name }), tu = function()
        pcall(JP.marke.zeige, ort)
    end }
end

function N.suche(ctx)
    local g = suche(sicht(ctx))
    local l = {}
    if g ~= nil and JP.marke ~= nil and JP.marke.zeige ~= nil then
        for i, ort in ipairs(g.orte or {}) do
            if i <= 2 then l[#l + 1] = karte(ctx, ort) end
        end
    end
    l[#l + 1] = a(ctx.wer, "klar")
    return { text = G.satz(ctx.wer, "suche"), antworten = l }
end

-- Suche: am Ort -----------------------------------------------------

local function mitnehmen(ctx)
    return a(ctx.wer, "mitnehmen", "gruss", function() return G.TAT.fund(ctx, "gruss") end)
end

function N.ziel(ctx)
    local wer, q = ctx.wer, ctx.suche
    if wer == "gemeinde" then
        return { text = G.satz(wer, "da"), antworten = { a(wer, "habt", q.hier and "hier" or "bahnhof"), a(wer, "kennt", "pagel") } }
    end
    if wer == "kiste" then
        if not q.hier then return { text = G.satz(wer, "nichts") } end
        return { text = G.satz(wer, "hier"), antworten = { { text = tx("hw_jd_kiste_knopf"), zu = "genommen",
            tu = function() return G.TAT.fund(ctx, "genommen") end }, bisbald() } }
    end
    if not q.hier then return { text = G.satz(wer, "nicht") } end
    return { text = G.satz(wer, "da"), antworten = { mitnehmen(ctx), bisbald() } }
end

function N.hier(ctx)
    return { text = G.satz(ctx.wer, "hier"), antworten = { mitnehmen(ctx), a(ctx.wer, "kennt", "pagel") } }
end
function N.bahnhof(ctx) return { text = G.satz(ctx.wer, "bahnhof") } end
function N.pagel(ctx)
    local l = {}
    if ctx.suche ~= nil and ctx.suche.hier then l[1] = a(ctx.wer, "habt", "hier") end
    l[#l + 1] = a(ctx.wer, "danke")
    return { text = G.satz(ctx.wer, "pagel"), antworten = l }
end
function N.gruss(ctx) return { text = G.satz(ctx.wer, "gruss") } end
function N.genommen(ctx) return { text = G.satz(ctx.wer, "genommen") } end
function N.weg(ctx) return { text = G.satz(ctx.wer, "weg") } end

-- Das andere Vorhaben wartet ----------------------------------------

function N.erst(ctx)
    local wer = ctx.wer
    local name = wer == "werkstatt" and "erst_herde" or "erst_blech"
    return { text = G.satz(wer, name), antworten = {
        a(wer, "trotzdem", wer == "werkstatt" and "plan" or "herdbuch", function() ctx.nurSchauen = true end),
        a(wer, "bisdann") } }
end

-- Uebergabe ---------------------------------------------------------

function N.uebergabe(ctx)
    local s = sicht(ctx)
    local d = def(s)
    if d ~= nil and d.art == "kauf" then return { text = G.satz(ctx.wer, "kauf") } end
    if not taten() then return { text = G.satz(ctx.wer, "kauf") } end
    return { text = G.satz(ctx.wer, "uebergabe"), antworten = { knopfAbholen(ctx.wer, ctx), ende(ctx.wer, "gleich") } }
end
function N.geliefert(ctx) return { text = G.satz(ctx.wer, "geliefert"), weiter = "name" } end
function N.name(ctx) return { text = G.satz(ctx.wer, "name"), antworten = { a(ctx.wer, "hinfahren") } } end

-- Danach ------------------------------------------------------------

function N.danach(ctx)
    local f = fertigEintrag(ctx)
    local wer = ctx.wer
    -- Taufe, Einfahren und Ausfahrt gibt es nur bei Henning und Dr. Sommer
    if f ~= nil and f.bewaehrt ~= nil and taten() and hat("hw_jd_" .. wer .. "_ausfahrt") and not f.ausfahrt then
        if f.bewaehrt then
            if not maschineNah(f) then return { text = G.satz(wer, "holt") } end
            local function gefahren(ziel)
                return function() return G.TAT.ausfahrt(ctx, ziel) end
            end
            return { text = G.satz(wer, "ausfahrt"), antworten = { a(wer, "laeuft", "wand", gefahren("wand")),
                a(wer, "qualmt", "charakter", gefahren("charakter")) } }
        end
        if f.taufe ~= nil then return { text = G.satz(wer, "taufe", { t = f.taufe }) } end
        return { text = G.satz(wer, "taufe_ohne") }
    end
    return { text = besuchSatz(ctx) }
end
function N.wand(ctx) return { text = G.satz(ctx.wer, "wand") } end
function N.charakter(ctx) return { text = G.satz(ctx.wer, "charakter") } end

-- Warten auf den Server ---------------------------------------------

function N.wart(ctx)
    local name = ctx.wart ~= nil and ctx.wart.satz or "wart"
    return { text = G.satz(ctx.wer, name), antworten = { ende(ctx.wer) } }
end
function N.fehler(ctx) return { text = G.satz(ctx.wer, "fehler") } end
function N.schon_bezahlt(ctx) return { text = G.satz(ctx.wer, "schon_bezahlt") } end
function N.ueberholt(ctx) return { text = G.satz(ctx.wer, "ueberholt") } end

G.KNOTEN = N

-- ------------------------------------------------------------------ Einstieg

local function stand(ctx, art, s)
    return table.concat({ ctx.wer, art, tostring(s.id), tostring(s.kapitel), tostring(s.etappe or 0), tostring(s.zustand or "") }, ":")
end

-- welcher Knoten zuerst kommt; merkt sich, was schon erzaehlt wurde
function G.start(ctx)
    ctx.kurz, ctx.nurSchauen, ctx.wart = false, false, nil
    local function gehoert(k)
        ctx.kurz = G.gehoert[k] == true
        G.gehoert[k] = true
    end
    local s = sicht(ctx)
    -- liegt das Teil hier, geht es vor; sonst nur, wenn die Person nichts Eigenes zu besprechen hat
    if ctx.suche ~= nil and not ctx.suche.ok and (ctx.suche.hier or (s == nil and angebot(ctx) == nil)) then return "ziel" end
    -- wartet das Vorhaben nur oder ist nichts zu bezahlen, geht ein neues Angebot derselben Person vor
    local neu = angebot(ctx)
    local ruhig = s ~= nil and (s.zustand == "warten" or (s.zustand == "etappe" and not offen(s) and not kannRest(s)))
    if s ~= nil and s.zustand ~= "angebot" and not (neu ~= nil and ruhig) then
        local d = def(s)
        if d ~= nil and d.wer == ctx.wer then
            if s.zustand == "wahl" then return "auswahl" end
            if s.zustand == "uebergabe" then return "uebergabe" end
            local art = s.zustand == "warten" and "warten" or "etappe"
            gehoert(stand(ctx, art, s))
            return art
        end
    end
    local o = angebot(ctx)
    if o ~= nil then
        ctx.slot, ctx.angebotId = o.slot, o.id
        gehoert(stand(ctx, "angebot", o))
        return "angebot"
    end
    local w = daten().wartet
    if w ~= nil and w.wer == ctx.wer then return "erst" end
    if ctx.suche ~= nil and ctx.suche.ok and ctx.wer == "gemeinde" and ctx.index == nil then return "weg" end
    return "danach"
end

local function knoten(id, ctx)
    local nr = string.match(id or "", "^geschichte(%d+)$")
    if nr ~= nil then return geschichte(ctx, tonumber(nr)) end
    local fn = N[id]
    return fn ~= nil and fn(ctx) or nil
end

local baum = { start = G.start, knoten = knoten }
for wer in pairs(JP.LEUTE) do G.BAUM[wer] = baum end
G.BAUM.jemand, G.BAUM.kiste = baum, baum

-- ------------------------------------------------------------------ je Bild

local updateBasis = G.update
function G.update(dt)
    updateBasis(dt)
    local sp = G.spaeter
    if sp ~= nil then
        sp.ms = sp.ms - (dt or 0)
        if sp.ms <= 0 then
            G.spaeter = nil
            local ok, err = pcall(sp.fn)
            if not ok then HW.log("jahr", "Gespraech danach: " .. tostring(err)) end
        end
    end
    local st = G.st
    if st == nil or st.id ~= "wart" or st.ctx.wart == nil then return end
    local w = st.ctx.wart
    w.rest = w.rest - (dt or 0)
    local ok, fertig = pcall(w.pruef)
    if ok and fertig then
        st.ctx.wart = nil
        if type(w.dann) == "function" then
            local gut, err = pcall(w.dann)
            if not gut then HW.log("jahr", "Gespraech weiter: " .. tostring(err)) end
        else
            G.springe(w.dann)
        end
    elseif w.rest <= 0 then
        st.ctx.wart = nil
        G.springe(w.sonst)
    end
end

local abbauBasis = G.abbau
function G.abbau()
    G.spaeter, G.gehoert, G.angelassen = nil, {}, {}
    abbauBasis()
end
