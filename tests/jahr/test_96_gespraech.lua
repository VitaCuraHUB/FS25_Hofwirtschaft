-- Die Gespraechsbaeume: jeder Baum von jedem Startstand aus, mit echten Vorhaben und Texten. Kein Knoten ohne Text,
-- kein Ziel ins Leere, hoechstens 3 Antworten, keine offenen Platzhalter, nur bekannte Aktionen, Namen mit 1, 2 und 3
-- Spielern, Warten auf den Server.

reloadMod{}
local JP = HW.jahr
local G = JP.gespraech

local gesendet, DATEN = {}, {}
HW.net.sendAction = function(_, name, args) gesendet[#gesendet + 1] = { name, args } end
HW.net.ownFarmId = function() return 1 end
JP.daten = function() return DATEN end
JP.figuren.spielerPos = function() return 0, 0, 0 end

local ERLAUBT = { besuchZahlen = true, gAnnehmen = true, gWaehlen = true, gAbholen = true, gRest = true, gFund = true,
    gMoment = true, gPruefung = true, gLack = true, gAusfahrt = true }
local TATEN = { "wahlFenster", "bezahlen", "annehmen", "rest", "fund", "moment", "pruefung", "lack", "abholen", "ausfahrt" }
for _, n in ipairs(TATEN) do T.ok(type(G.TAT[n]) == "function", "Tat " .. n) end
for wer in pairs(JP.LEUTE) do T.ok(G.BAUM[wer] ~= nil and G.BAUM[wer].start ~= nil, "Baum fuer " .. wer) end

-- jeder Schluessel in de und en
local function schluessel(datei)
    local f = assert(io.open(MOD_ROOT .. "l10n/parts/" .. datei, "r"))
    local t = f:read("*a")
    f:close()
    local out, n = {}, 0
    for k, v in string.gmatch(t, '<text name="([%w_]+)" text="([^"]*)"') do out[k], n = v, n + 1 end
    return out, n
end
local de, nde = schluessel("jahrdialog_de.xml")
local en, nen = schluessel("jahrdialog_en.xml")
T.eq(nde, nen, "gleich viele Texte")
for k, v in pairs(de) do
    T.ok(en[k] ~= nil, "englisch fehlt: " .. k)
    T.ok(string.sub(k, 1, 6) == "hw_jd_", "Vorsilbe " .. k)
    for _, text in ipairs({ v, en[k] or "" }) do
        T.ok(not string.find(text, "€") and not string.find(text, "%d%.%d%d%d"), "keine feste Eurozahl: " .. k)
        local _, laenge = string.gsub(text, "[^\128-\191]", "")
        T.ok(laenge <= 150, "hoechstens 150 Zeichen: " .. k)
    end
    -- jeder Satz mit Namen hat eine Fassung ohne
    for _, name in ipairs({ "{er}", "{wer}", "{du}", "{wf}" }) do
        if string.find(v, name, 1, true) and not string.find(k, "_holen", 1, true) then
            T.ok(de[k .. "_ohne"] ~= nil, "Fassung ohne Namen: " .. k)
        end
    end
end

-- ------------------------------------------------------------------ Baum ablaufen

local laengster, knotenZahl = 0, 0

local function lauf(wer, ctx, was)
    local baum = G.BAUM[wer]
    local start = baum.start(ctx)
    local offen, gesehen = { start }, { [start] = true }
    local texte = {}
    local function merke(id, woher)
        if id ~= nil and not gesehen[id] then
            gesehen[id] = woher or true
            offen[#offen + 1] = id
        end
    end
    while #offen > 0 do
        local id = table.remove(offen)
        local k = baum.knoten(id, ctx)
        knotenZahl = knotenZahl + 1
        if not T.ok(type(k) == "table", was .. ": Knoten " .. tostring(id)) then return texte, start end
        texte[id] = k.text
        T.ok(type(k.text) == "string" and k.text ~= "", was .. ": Text in " .. id)
        T.ok(not string.find(k.text or "", "[{}]") and not string.find(k.text or "", "hw_j"), was .. ": Platzhalter in " .. id .. ": " .. tostring(k.text))
        local _, laenge = string.gsub(k.text or "", "[^\128-\191]", "")
        laengster = math.max(laengster, laenge)
        T.ok(laenge <= 220, was .. ": zu lang " .. id .. ": " .. tostring(k.text))
        T.ok(#(k.antworten or {}) <= 3, was .. ": hoechstens 3 Antworten in " .. id)
        merke(k.weiter, id)
        for _, a in ipairs(k.antworten or {}) do
            T.ok(type(a.text) == "string" and a.text ~= "" and not string.find(a.text, "hw_j") and not string.find(a.text, "[{}]"),
                was .. ": Antwort in " .. id .. ": " .. tostring(a.text))
            local _, al = string.gsub(a.text or "", "[^\128-\191]", "")
            T.ok(al <= 48, was .. ": Antwort zu lang: " .. tostring(a.text))
            merke(a.zu, id)
            if a.tu ~= nil and a.zu ~= nil then
                local slot, spaeter = ctx.slot, G.spaeter
                local ok, erg = pcall(a.tu, ctx)
                T.ok(ok, was .. ": Tat in " .. id .. ": " .. tostring(erg))
                if type(erg) == "string" then merke(erg, id) end
                if ctx.wart ~= nil then
                    merke(ctx.wart.sonst, id)
                    if type(ctx.wart.dann) == "string" then merke(ctx.wart.dann, id) end
                    T.ok(pcall(ctx.wart.pruef), was .. ": Pruefung wirft nicht")
                end
                ctx.slot, ctx.wart, G.spaeter = slot, nil, spaeter
            end
        end
    end
    return texte, start
end


-- ------------------------------------------------------------------ Staende

local function wege(a, b)
    return { { seite = "feld", kid = "JF_acker", ok = a, teile = {} }, { seite = "tiere", kid = "JT_trog", ok = b, teile = {} } }
end

local function stand(d, o)
    local s = { id = d.id, kapitel = d.kapitel or 1, zustand = o.zustand or "etappe", etappe = o.etappe or 1,
        etappen = #d.etappen, slot = o.slot or "reihe", stand = o.stand or "offen", datei = o.datei, maschine = o.maschine,
        geschafft = o.geschafft or 0, betrag = o.betrag, bezahlt = o.bezahlt, regel = o.regel or "eine", ok = 1, soll = 4,
        wege = o.wege or wege(false, false), extra = o.extra }
    return s
end

local PERSON = function(wer, extra)
    local p = { wer = wer }
    for k, v in pairs(extra or {}) do p[k] = v end
    return p
end

local function ctxFuer(wer, o)
    local c = { wer = wer, p = PERSON(wer, o and o.p), slot = o and o.slot, index = o and o.index, suche = o and o.suche }
    c.p.slot = c.slot
    return c
end

-- B.satz braucht den Stand an der Person
local function mitStand(ctx, s) ctx.p.s = s return ctx end

local function alle(spieler, mitTaten)
    G.gehoert = {}
    JP.restAbgeben = mitTaten and function() end or nil
    JP.marke = { zeige = function() end }
    JP.schau = { da = {}, anlasser = function() end }
    JP.fenster = { wahl = function() end }
    G.ich = function() return "Anna" end
    local andere = {}
    if spieler >= 2 then andere[1] = { name = "Bert", x = 3, z = 0 } end
    if spieler >= 3 then andere[2] = { name = "Cleo", x = 500, z = 0 } end
    G.andere = function() return andere end
    local art = " (" .. spieler .. " Spieler, Taten " .. tostring(mitTaten) .. ")"

    for _, d in ipairs(JP.VORHABEN) do
        local wer = d.wer
        local was = d.id .. (d.kapitel or 1) .. art
        -- Angebot
        DATEN = { fertig = {}, angebote = { { wer = wer, slot = "reihe", id = d.id, kapitel = d.kapitel or 1, anteil = 36000 } } }
        local c = ctxFuer(wer, { slot = "reihe" })
        c.p.angebot = DATEN.angebote[1]
        local _, start = lauf(wer, c, was .. " Angebot")
        T.eq(start, "angebot", was .. ": faengt mit dem Angebot an")
        T.eq(select(2, lauf(wer, c, was .. " zweites Mal")), "angebot", was)
        -- Wahl, Warten, Uebergabe
        for _, zustand in ipairs({ "wahl", "warten", "uebergabe" }) do
            local s = stand(d, { zustand = zustand, datei = "x.xml", maschine = "Fendt 716", geschafft = 3,
                extra = zustand == "warten" and { wer = { feld = "Anna", tiere = "Bert" } } or nil })
            DATEN = { fertig = {}, reihe = s }
            lauf(wer, mitStand(ctxFuer(wer, { slot = "reihe" }), s), was .. " " .. zustand)
            lauf(wer, mitStand(ctxFuer(wer, { slot = "reihe" }), s), was .. " " .. zustand .. " nochmal")
        end
        -- Etappen in allen Lagen
        for i, et in ipairs(d.etappen) do
            local lagen = {
                { betrag = 2500 }, { betrag = 2500, bezahlt = true }, { betrag = 2500, bezahlt = true, wege = wege(true, false), stand = "halb",
                    extra = { wer = { feld = "Anna" }, kannRest = true } },
                { extra = { rest = 5 }, bezahlt = true }, { regel = "anzahl" },
                { betrag = 2500, extra = { gem = { art = "suche", ort = "museum", orte = { "museum", "bahnhof" } } } },
            }
            for j, l in ipairs(lagen) do
                l.etappe = i
                local s = stand(d, l)
                DATEN = { fertig = {}, reihe = s }
                lauf(wer, mitStand(ctxFuer(wer, { slot = "reihe" }), s), was .. " Etappe " .. i .. "/" .. j)
                lauf(wer, mitStand(ctxFuer(wer, { slot = "reihe" }), s), was .. " Etappe " .. i .. "/" .. j .. " nochmal")
            end
        end
        -- danach
        for _, f in ipairs({ {}, { taufe = "Lotte" }, { taufe = "Lotte", bewaehrt = true }, { bewaehrt = true, ausfahrt = 3 } }) do
            f.id, f.kapitel, f.name = d.id, d.kapitel or 1, "Fendt 716"
            DATEN = { fertig = { f } }
            local c2 = ctxFuer(wer, { index = 1 })
            c2.p.f = f
            lauf(wer, c2, was .. " danach")
        end
    end
end

for _, n in ipairs({ 1, 2, 3 }) do
    alle(n, true)
end
alle(2, false)

-- ------------------------------------------------------------------ Besondere Szenen

JP.restAbgeben = function() end
G.gehoert = {}
G.ich = function() return "Anna" end
local andere = { { name = "Bert", x = 3, z = 0 } }
G.andere = function() return andere end
local scheune = JP.def("scheune", 1)
local herd = JP.def("herdbuch", 1)

-- der erste Anlasser, Lack, Stallpruefung, Suche
for i, et in ipairs(scheune.etappen) do
    et.moment, et.lack = i == 3 and "anlasser" or nil, i == 5 or nil
end
herd.etappen[4].pruefung = "stall"
local s = stand(scheune, { etappe = 4, datei = "x.xml", maschine = "Fendt", geschafft = 3, betrag = 2500 })
DATEN = { fertig = {}, reihe = s }
G.angelassen = {}
local c = mitStand(ctxFuer("werkstatt", { slot = "reihe" }), s)
local texte = lauf("werkstatt", c, "Anlasser zu zweit")
T.ok(texte.anlasser ~= nil and texte.husten ~= nil and texte.laeuft ~= nil and texte.schoene ~= nil, "Anlasser-Szene erreichbar")
T.ok(string.find(texte.laeuft, "Anna und Bert", 1, true) ~= nil, "beide Namen: " .. tostring(texte.laeuft))
andere = { { name = "Bert", x = 900, z = 0 } }
G.angelassen = {}
texte = lauf("werkstatt", c, "Anlasser, der andere ist weit")
T.ok(string.find(texte.laeuft, "Erz", 1, true) ~= nil and string.find(texte.laeuft, "Bert", 1, true) ~= nil, "allein mit Namen: " .. texte.laeuft)
andere = {}
G.angelassen = {}
texte = lauf("werkstatt", c, "Anlasser allein")
T.ok(not string.find(texte.laeuft, "Bert", 1, true), "ohne Namen: " .. texte.laeuft)
andere = { { name = "Bert", x = 3, z = 0 } }

s = stand(scheune, { etappe = 5, datei = "x.xml", geschafft = 4, betrag = 6100, extra = { ersparnis = 1800 } })
DATEN = { fertig = {}, reihe = s }
G.angelassen = { reihe = true }
texte = lauf("werkstatt", mitStand(ctxFuer("werkstatt", { slot = "reihe" }), s), "Lack")
T.ok(texte.lack ~= nil and texte.lack_alt ~= nil and texte.lack_neu ~= nil and texte.lack_ok ~= nil, "Lackwahl erreichbar")
T.ok(string.find(texte.lack_alt, "1.800", 1, true) ~= nil or string.find(texte.lack_alt, "1800", 1, true) ~= nil, "Ersparnis: " .. texte.lack_alt)

s = stand(herd, { etappe = 4, betrag = 7200, bezahlt = true })
DATEN = { fertig = {}, reihe = s }
texte = lauf("zuchtwartin", mitStand(ctxFuer("zuchtwartin", { slot = "reihe" }), s), "Stallpruefung")
T.ok(texte.pruef ~= nil and texte.pruef_ok ~= nil and texte.pruef_nicht ~= nil, "Pruefung erreichbar")

local gem = { art = "suche", ort = "museum", orte = { "museum", "bahnhof" } }
s = stand(scheune, { etappe = 2, betrag = 100, extra = { gem = gem } })
DATEN = { fertig = {}, reihe = s }
texte = lauf("werkstatt", mitStand(ctxFuer("werkstatt", { slot = "reihe" }), s), "Vergaser bei Henning")
T.ok(texte.suche ~= nil and string.find(texte.suche, "Getreidespeicher-Museum", 1, true) ~= nil, "Suche erreichbar")
local personen = JP.besuch.personen(DATEN)
T.ok(personen.werkstatt ~= nil and personen.gemeinde ~= nil and personen.gemeinde.suche.hier, "Opa Hinrichs steht da")
local h = lauf("gemeinde", ctxFuer("gemeinde", { suche = personen.gemeinde.suche }), "Vergaser im Museum")
T.ok(h.ziel ~= nil and h.hier ~= nil and h.pagel ~= nil and h.gruss ~= nil, "Museum: da")
h = lauf("gemeinde", ctxFuer("gemeinde", { suche = { slot = "reihe", ort = "museum", hier = false } }), "Vergaser am Bahnhof")
T.ok(h.bahnhof ~= nil and h.gruss == nil, "Museum: nicht da")
h = lauf("gemeinde", ctxFuer("gemeinde", { suche = { slot = "reihe", ort = "museum", hier = true, ok = true } }), "schon geholt")
T.ok(h.weg ~= nil, "Museum danach")
h = lauf("brandt", ctxFuer("brandt", { suche = { slot = "reihe", ort = "depot", hier = true } }), "Wollprobe")
T.ok(h.gruss ~= nil, "Frau Brandt gibt sie mit")
lauf("brandt", ctxFuer("brandt", { suche = { slot = "reihe", ort = "depot", hier = false } }), "Wollprobe woanders")
lauf("kiste", ctxFuer("kiste", { suche = { slot = "reihe", ort = "bahnhof", hier = true } }), "Kiste")
lauf("kiste", ctxFuer("kiste", { suche = { slot = "reihe", ort = "bahnhof", hier = false } }), "leere Kiste")

-- das andere Startangebot wartet: die Person sagt "erst das andere", nimmt aber nichts an
DATEN = { fertig = {}, wartet = { wer = "zuchtwartin" }, reihe = stand(scheune, { betrag = 100 }) }
T.ok(JP.besuch.personen(DATEN).zuchtwartin ~= nil, "wartende Person steht da")
h = lauf("zuchtwartin", ctxFuer("zuchtwartin"), "erst Blech")
T.ok(h.erst ~= nil and h.herdbuch ~= nil and h.siegel ~= nil and h.zusage == nil, "kennenlernen ohne Annehmen")
DATEN = { fertig = {}, wartet = { wer = "werkstatt" } }
h = lauf("werkstatt", ctxFuer("werkstatt"), "erst das Vieh")
T.ok(h.erst ~= nil and h.plan ~= nil and h.zusage == nil, "Henning wartet")

for _, name in ipairs({ "besuchZahlen", "gAnnehmen", "gAbholen", "gRest", "gFund", "gMoment", "gPruefung", "gLack", "gAusfahrt" }) do
    local da = false
    for _, x in ipairs(gesendet) do da = da or x[1] == name end
    T.ok(da, "wurde gesendet: " .. name)
end
realPrintFn("TEST Gespraeche: " .. knotenZahl .. " Knoten geprueft, laengster Satz " .. laengster)

-- lange Geschichten in Happen
local happen = G.happen("Eins ist kurz. Zwei auch! Drei ist es? Vier.")
T.ok(#happen == 2 and happen[1] == "Eins ist kurz. Zwei auch!", "hoechstens zwei Saetze")

-- ------------------------------------------------------------------ Warten auf den Server (Fensterablauf nachgestellt)

local gesprungen = {}
local springeBasis = G.springe
G.springe = function(id) gesprungen[#gesprungen + 1] = id end
local fertig = false
local ctx = {}
T.eq(G.warte(ctx, function() return fertig end, "dank"), "wart", "noch keine Antwort")
G.st = { id = "wart", ctx = ctx }
local gUpdate = G.update
G.dialog = { jpgOffen = true }
g_gui = g_gui or {}
g_gui.getIsDialogVisible = function() return true end
gUpdate(100)
T.eq(#gesprungen, 0, "wartet")
fertig = true
gUpdate(100)
T.eq(gesprungen[1], "dank", "neue Sicht: weiter")
fertig = false
G.warte(ctx, function() return fertig end, "dank", nil, 500)
for _ = 1, 6 do gUpdate(100) end
T.eq(gesprungen[2], "fehler", "keine Antwort: Fehlersatz")
G.st, G.springe, G.dialog = nil, springeBasis, nil
T.eq(G.warte({}, function() return true end, "dank"), "dank", "Einzelspieler: sofort")
happen = G.happen("Dr. Sommer kommt. Sie bringt Kuchen. Dann geht sie.")
T.ok(happen[1] == "Dr. Sommer kommt. Sie bringt Kuchen." and happen[2] == "Dann geht sie.", "Dr. beendet keinen Satz: " .. tostring(happen[1]))
