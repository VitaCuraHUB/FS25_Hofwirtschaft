-- FS25_Hofwirtschaft - Jahresprogramm: die Wege der Etappen (reine Daten und Rechnung, nur Server).
-- Eine Zeile baut Teile im Format des Dorfbretts ueber die Bausteine BR.bau.* oder nil, wenn der Hof das nicht kann.
--   teile = function(hb, c)   c = { farmId, monat, kid, min, euro, g, f, bes, merk, nr }
-- Mengen wachsen mit c.g, die angesetzten Minuten (c.min) bleiben. Nur ASCII. Die Wege sind im Spiel nicht durchgespielt.

local JP = HW.jahr or {}
HW.jahr = JP

-- Saetze fuer Mengen bei g = 1 (Minuten je Einheit; liefer = Euro Warenwert je Minute)
JP.SATZ = JP.SATZ or {}
for name, wert in pairs({
    liefer = 270, flaeche = 8, ballen = 2.5, wickel = 2.5, faellen = 4, pflanz = 1.5, rep = 10, lack = 20, jung = 5,
    herstellenLiter = 500, herstellenMin = 30,
    ortMin = 10, ortBallen = 6, ortFuhre = 3000,          -- eine Fuhre: 3000 l oder 6 Ballen
    ortWert = 2000,                                       -- verschenkte Ware je Etappe hoechstens (mal g)
    stammWert = 500, ballenLiter = 4000,                  -- Schaetzwerte fuer verschenkte Ware
    feldLiter = 5000,                                     -- vorsichtiger Ertrag je ha
}) do
    if JP.SATZ[name] == nil then JP.SATZ[name] = wert end
end
local S = JP.SATZ

JP.ZEILEN = {}

local BALLENPREIS = { DRYGRASS_WINDROW = 0.12, STRAW = 0.08 }

local function bau() return HW.brett.bau end
local function g(c) return c.g or 1 end
-- Anteil der Etappe, den diese Seite macht (bei "beide Teile" ist jeder halb so gross)
local function teilVon(c) return c.teil or 1 end
local function runden(x) return math.floor(x + 0.5) end

-- eine Zeile anmelden; die Seite steht im Namen (JF_ = Feld, JT_ = Tiere)
local function zeile(kid, notnagel, teile)
    JP.ZEILEN[kid] = { seite = string.sub(kid, 1, 3) == "JF_" and "feld" or "tiere", notnagel = notnagel, teile = teile }
end

-- genug fuer diesen Weg? Sonst ist die naechste Zeile dran
local function reicht(c, teile, minuten)
    if #teile == 0 or minuten < 0.8 * c.min then return nil end
    return teile
end

local function dazu(teile, t, minuten, bisher)
    if t == nil then return bisher end
    teile[#teile + 1] = t
    return bisher + minuten
end

-- wie beim Dorfbrett: nur Felder, auf denen die Arbeit jetzt etwas tut (gilt beim Auswaehlen, nie beim Zaehlen)
local function freierAcker(f) return f.frei and not f.gras end
local PRUEF = {
    saat = freierAcker, pflug = freierAcker, grubber = freierAcker,
    walze = function(f) return f.gesaet or f.gras end,
    striegel = function(f) return f.unkraut and f.bewuchs and not f.gras end,
    mulch = function(f) return f.bewuchs and not f.gras end,
    steine = function(f) return f.steine end,
    kalk = function(f) return f.kalk and not f.gras end,
    duengen = function(f) return f.duengen end,
    mahd = function(f) return f.gras end,
}

-- Flaeche, von der es Ballen geben kann: Wiese oder Stoppeln
function JP.ballenHa(hb)
    return (bau().felderHa(hb, function(f) return f.gras or f.stoppel end))
end

-- dasselbe nur fuer Heu und Stroh: Gras wird erst mit dem Wender zu Heu, und nicht jede Frucht gibt Stroh
function JP.heuStrohHa(hb)
    local wender = bau().hat(hb, "wender")
    return (bau().felderHa(hb, function(f) return f.gras and wender or f.stroh end))
end

-- ------------------------------------------------------------------ einzelne Teile: (Teil, Minuten) oder nil

local function flaeche(hb, c, arbeit, geraet, pruef, minuten)
    if not bau().hat(hb, geraet) then return nil end
    local ha, liste = bau().felderHa(hb, pruef)
    if ha <= 0 then return nil end
    local ziel = math.floor(math.min(minuten * g(c) / S.flaeche, 0.6 * ha) * 10) / 10
    if ziel < 0.2 then return nil end
    local f = liste[1]
    return { art = "flaeche", arbeit = arbeit, ziel = ziel, x = f.x, z = f.z }, ziel * S.flaeche / g(c)
end

-- jede Feldarbeit ausser Pressen: je Feld und Arbeit einmal die Feldgroesse
local function alleArbeit(hb, c, minuten)
    local acker, wiese = hb.acker or 0, hb.wiese or 0
    local na, nw = 0, 0
    -- Steine, Kalk und Unkraut gibt es nicht immer: diese Geraete zaehlen nur mit, wenn gerade ein Feld sie braucht.
    -- Alles andere geht spaetestens nach der naechsten Ernte
    local function geht(a)
        if not bau().hat(hb, a) then return false end
        return not (a == "steine" or a == "kalk" or a == "striegel") or (bau().felderHa(hb, PRUEF[a])) > 0
    end
    for _, a in ipairs({ "saat", "pflug", "grubber", "walze", "striegel", "mulch", "steine", "duengen", "kalk" }) do
        if geht(a) then na = na + 1 end
    end
    for _, a in ipairs({ "mahd", "walze", "striegel", "mulch", "duengen", "kalk" }) do
        if geht(a) then nw = nw + 1 end
    end
    local cap = 0.6 * (acker * math.min(3, na) + wiese * math.min(2, nw))
    local ziel = math.floor(math.min(minuten * g(c) / S.flaeche, cap) * 10) / 10
    if ziel < 0.2 then return nil end
    local f = (hb.felderInfo or {})[1]
    return { art = "flaeche", arbeit = "*", ziel = ziel, x = f ~= nil and f.x or nil, z = f ~= nil and f.z or nil },
        ziel * S.flaeche / g(c)
end

local function ballen(hb, c, minuten)
    if not bau().hat(hb, "presse") then return nil end
    local n = math.min(runden(minuten * g(c) / S.ballen), math.floor(JP.ballenHa(hb) * 12))
    if n < 2 then return nil end
    return { art = "ballen", ziel = n }, n * S.ballen / g(c)
end

local function wickel(hb, c, minuten)
    if not bau().hat(hb, "wickler") then return nil end
    local n = math.min(runden(minuten * g(c) / S.wickel), math.floor((hb.wiese or 0) * 12))
    if n < 2 then return nil end
    return { art = "wickel", ziel = n }, n * S.wickel / g(c)
end

local function faellen(hb, c, minuten)
    if not hb.land then return nil end
    local n = math.min(runden(minuten * g(c) / S.faellen), bau().baeume(hb))
    if n < 3 then return nil end
    return { art = "faellen", ziel = n }, n * S.faellen / g(c)
end

local function pflanz(hb, c, minuten)
    if not hb.land then return nil end
    local n = math.min(runden(minuten * g(c) / S.pflanz), 80)
    if n < 4 then return nil end
    return { art = "pflanz", ziel = n }, n * S.pflanz / g(c)
end

-- reparieren und lackieren: nur so viele Fahrzeuge, wie es jetzt brauchen
local function werkstatt(hb, c, minuten, teile)
    local kaputt, lackiert = bau().fahrzeuge(hb)
    local got = 0
    local n = math.min(runden(minuten * g(c) / S.rep), kaputt)
    if n >= 1 then got = dazu(teile, { art = "rep", ziel = n }, n * S.rep / g(c), got) end
    local m = math.min(runden((minuten - got) * g(c) / S.lack), lackiert)
    if m >= 1 then got = dazu(teile, { art = "lack", ziel = m }, m * S.lack / g(c), got) end
    return got
end

local function jung(hb, c, minuten)
    local zucht, frei, tiere = false, 0, 0
    for _, s in ipairs(bau().tierStaelle(hb)) do
        if s.zucht ~= false then      -- z. B. Pferde: kein Nachwuchs
            if s.tiere >= 2 and s.frei >= 1 then zucht, frei = true, frei + s.frei end
            tiere = tiere + s.tiere
        end
    end
    if not zucht then return nil end
    local n = math.min(runden(minuten * g(c) / S.jung), frei, math.ceil(tiere * 0.25))
    if n < 1 then return nil end
    return { art = "jung", ziel = n }, n * S.jung / g(c)
end

local function tierZahl(hb)
    local n = 0
    for _, s in ipairs(bau().tierStaelle(hb)) do n = n + s.tiere end
    return n
end

local function futter(hb) return bau().futterTeil(hb) end

local function monat(pruef, ziel) return { art = "monat", pruef = pruef, ziel = ziel, stand = 0 } end

local function preis(hb, ware)
    local p = BALLENPREIS[ware] or 0
    for _, s in ipairs(hb.stationen or {}) do p = math.max(p, s.preise[ware] or 0) end
    return p
end

-- eine Fuhre Ballen an eine Stelle im Dorf (sie wird weggenommen und nicht bezahlt). anteil: Teil des Werts je Etappe
local function ballenOrt(hb, c, minuten, anteil)
    if not bau().hat(hb, "presse") or #hb.fahrzeuge == 0 then return nil end
    local s = bau().platz(hb, c, false)
    if s == nil then return nil end
    local wert = math.max(preis(hb, "DRYGRASS_WINDROW"), preis(hb, "STRAW")) * S.ballenLiter
    local n = math.min(math.floor(S.ortWert * g(c) * (anteil or 1) * teilVon(c) / wert),
        runden(minuten * g(c) * S.ortBallen / S.ortMin), math.floor(JP.heuStrohHa(hb) * 12))
    if n < 1 then return nil end
    return bau().ortTeil(s, "ballen", { "DRYGRASS_WINDROW", "STRAW" }, n), n * S.ortMin / S.ortBallen / g(c)
end

local function stammOrt(hb, c, anteil)
    if #hb.fahrzeuge == 0 then return nil end
    local s = bau().platz(hb, c, true)
    if s == nil then return nil end
    local n = math.floor(S.ortWert * g(c) * (anteil or 1) * teilVon(c) / S.stammWert)
    if n < 1 then return nil end
    return bau().ortTeil(s, "stamm", nil, n), n * S.ortMin / g(c)
end

-- eine Fuhre aus eigenem Lager, wertmaessig gedeckelt
local function fuhreOrt(hb, c, liste, minuten, anteil)
    if #hb.fahrzeuge == 0 then return nil end
    local s = bau().platz(hb, c, false)
    local waren = bau().vorraetig(hb, liste, 500)
    if s == nil or waren == nil then return nil end
    -- nur die billigste Ware mit genug Vorrat: so bleibt viel Ladung im Wert-Rahmen
    local ware, wert = nil, nil
    for _, w in ipairs(waren) do
        local p = preis(hb, w)
        if p <= 0 then p = 0.3 end
        if (hb.bestand[w] or 0) >= 500 and (wert == nil or p < wert) and bau().ladbar(hb, w) then ware, wert = w, p end
    end
    if ware == nil then return nil end
    local l = math.min(minuten * g(c) * S.ortFuhre / S.ortMin, S.ortWert * g(c) * (anteil or 1) * teilVon(c) / wert,
        hb.bestand[ware])
    l = math.floor(l / 100) * 100
    if l < 300 then return nil end
    return bau().ortTeil(s, "ladung", { ware }, l), math.ceil(l / S.ortFuhre) * S.ortMin / g(c)
end

local function minutenWert(hb, c, t)
    for _, s in ipairs(hb.stationen) do
        if s.id == t.station then return t.ziel * (s.preise[t.ware] or 0) / S.liefer / g(c) end
    end
    return 0
end

-- Feldware schaetzt das Brett nicht: Lager plus eine Ernte auf 60 % vom Acker muss reichen
local function feldGeht(hb, t)
    for _, w in ipairs(HW.brett.FELDWARE) do
        if w == t.ware then return (hb.bestand[w] or 0) + 0.6 * (hb.acker or 0) * S.feldLiter >= t.ziel end
    end
    return true
end

-- eine Lieferung mit rund so viel Warenwert
local function liefer(hb, c, waren, minuten, pruef)
    local zuViel = {}
    repeat
        local t = bau().einLiefern(hb, c, waren, S.liefer * minuten * g(c),
            function(w) return not zuViel[w] and pruef(w) end)
        if t == nil then return nil end
        if feldGeht(hb, t[1]) then return t[1], minutenWert(hb, c, t[1]) end
        zuViel[t[1].ware] = true
    until false
end

-- mehrere kleine Posten, moeglichst an einer Stelle
local function gaben(hb, c, waren, anzahl, minuten, teile)
    for n = math.min(anzahl, #waren), 2, -1 do
        local korb = bau().korb(hb, c, waren, n, S.liefer * minuten * g(c) / n)
        for _, t in ipairs(korb or {}) do
            if not feldGeht(hb, t) then korb = nil break end
        end
        if korb ~= nil then
            local got = 0
            for _, t in ipairs(korb) do got = dazu(teile, t, minutenWert(hb, c, t), got) end
            return got
        end
    end
    local got, weg, zahl = 0, {}, 0
    for _ = 1, anzahl do
        local t, m = liefer(hb, c, waren, minuten / anzahl, function(w) return not weg[w] and bau().erzeugt(hb, w) end)
        if t ~= nil then
            weg[t.ware], zahl = true, zahl + 1
            got = dazu(teile, t, m, got)
        end
    end
    if zahl < 2 then return 0 end
    return got
end

-- ------------------------------------------------------------------ Verarbeitetes aus dem eigenen Betrieb

-- Waren der eigenen Betriebe, die der Hof wirklich herstellen kann: tier = aus Tierware, sonst aus Feld oder Holz
local function verarbeitet(hb, tier)
    local ausTier, neu = {}, true
    while neu do
        neu = false
        for _, b in ipairs(hb.betriebe) do
            for _, line in ipairs(b.linien) do
                local stall = false
                for _, i in ipairs(line.inputs) do
                    if HW.brett.istStallware[i] or ausTier[i] then stall = true end
                end
                for _, o in ipairs(line.outputs) do
                    if stall and not ausTier[o] then ausTier[o], neu = true, true end
                end
            end
        end
    end
    local roh, kann, da, out = {}, HW.brett.erreichbar(hb), {}, {}
    for _, l in ipairs({ HW.brett.FELDWARE, HW.brett.STALLWARE }) do for _, w in ipairs(l) do roh[w] = true end end
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do
            for _, o in ipairs(line.outputs) do
                if not roh[o] and not da[o] and kann[o] and (ausTier[o] == true) == tier then
                    out[#out + 1], da[o] = o, true
                end
            end
        end
    end
    table.sort(out)
    return out
end

-- in diesem Vorhaben noch nicht gezeigt
local function neueWare(hb, c, tier)
    local out, weg = {}, (c.merk or {}).waren or {}
    for _, w in ipairs(verarbeitet(hb, tier)) do
        if not weg[w] then out[#out + 1] = w end
    end
    return out
end

local function herstellen(hb, c, waren, minuten)
    for _, ware in ipairs(HW.brett.mischen(waren, c.farmId, c.monat, c.kid)) do
        local l = runden(minuten / S.herstellenMin * S.herstellenLiter * g(c) / 100) * 100
        local zu = (hb.zuwachs or {})[ware] or 0
        if zu > 0 then l = math.min(l, math.floor(zu * 3 / 100) * 100) end
        if l >= 100 then
            local teil = { art = "herstellen", ware = ware, ziel = l }
            for _, b in ipairs(hb.betriebe) do
                for _, line in ipairs(b.linien) do
                    for _, o in ipairs(line.outputs) do if o == ware then teil.sname = teil.sname or b.name end end
                end
            end
            return teil, l / S.herstellenLiter * S.herstellenMin / g(c)
        end
    end
    return nil
end

-- ------------------------------------------------------------------ allgemeine Wege (immer moeglich)

-- kleiner Hof: einmal das ganze Feld, sobald ein eigenes Geraet dort gerade etwas tun kann
local function ganzesFeld(hb, c)
    local ha, liste = bau().felderHa(hb, function(f)
        for arbeit, pruef in pairs(PRUEF) do
            if bau().hat(hb, arbeit) and pruef(f) then return true end
        end
        return false
    end)
    -- vier Fuenftel reichen: am Rand und in den Ecken bleibt immer etwas liegen
    local ziel = math.floor(math.min(c.min * g(c) / S.flaeche, 0.8 * ha) * 10) / 10
    if ziel < 0.2 then return nil end
    return { { art = "flaeche", arbeit = "*", ziel = ziel, x = liste[1].x, z = liste[1].z } }
end

zeile("JF_acker", true, function(hb, c)
    local t, m = alleArbeit(hb, c, c.min)
    return t ~= nil and reicht(c, { t }, m) or ganzesFeld(hb, c)
end)

zeile("JF_pflanz", true, function(hb, c)
    local t, m = pflanz(hb, c, c.min)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

-- allein waere Nachfuellen zu leicht: mindestens anderthalb Monatsverbraeuche
zeile("JT_trog", true, function(hb, c)
    local t = futter(hb)
    if t == nil then return nil end
    t.ziel = math.max(t.ziel, math.ceil((hb.verbrauchFutter or 0) * 1.5 * teilVon(c or {}) / 100) * 100)
    return { t }
end)

zeile("JT_trogmonat", true, function(hb)
    if tierZahl(hb) < 5 then return nil end
    return { monat("trog", 2) }
end)

-- nur fuer Hoefe ohne Tiere: Schatten fuer die Weide im Dorf
zeile("JT_weide", true, function(hb, c)
    if tierZahl(hb) > 0 then return nil end
    local t, m = pflanz(hb, c, c.min)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

-- ------------------------------------------------------------------ Feld

-- faellen, dazu ein paar Staemme an die Stelle im Dorf
local function holzUndStamm(anteil)
    return function(hb, c)
        local s, sm = stammOrt(hb, c, anteil)
        if s == nil then return nil end
        local f, fm = faellen(hb, c, c.min - sm)
        if f == nil then return nil end
        return reicht(c, { f, s }, fm + sm)
    end
end
zeile("JF_holzofen", false, holzUndStamm(0.5))
zeile("JF_sturmweg", false, holzUndStamm(0.5))

zeile("JF_mahdpresse", false, function(hb, c)
    local teile = {}
    local a, am = flaeche(hb, c, "mahd", "mahd", function(f) return f.gras end, c.min / 2)
    if a == nil then return nil end
    local got = dazu(teile, a, am, 0)
    local b, bm = ballen(hb, c, c.min - got)
    if b == nil then return nil end
    return reicht(c, teile, dazu(teile, b, bm, got))
end)

zeile("JF_bretter", false, function(hb, c)
    local t, m = liefer(hb, c, HW.brett.HOLZWARE, c.min, function(w) return bau().erzeugt(hb, w) end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

zeile("JF_rep", false, function(hb, c)
    local teile = {}
    return reicht(c, teile, werkstatt(hb, c, c.min, teile))
end)

zeile("JF_wald", false, function(hb, c)
    local f, fm = faellen(hb, c, c.min)
    if f == nil then return nil end
    local teile = { f }
    local got = fm
    if got < 0.9 * c.min then
        local p, pm = pflanz(hb, c, c.min - got)
        got = dazu(teile, p, pm, got)
    end
    return reicht(c, teile, got)
end)

zeile("JF_presse", false, function(hb, c)
    local t, m = ballen(hb, c, c.min)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

zeile("JF_vorrat", false, function(hb)
    if tierZahl(hb) < 5 or (hb.verbrauchFutter or 0) <= 0 or (hb.wiese or 0) + (hb.acker or 0) <= 0 then return nil end
    return { monat("vorrat", 2) }
end)

zeile("JF_probe", false, function(hb, c)
    local waren = neueWare(hb, c, false)
    local h, hm = herstellen(hb, c, waren, c.min * 0.6)
    if h == nil then return nil end
    local l, lm = liefer(hb, c, { h.ware }, c.min - hm, function(w) return w == h.ware end)
    if l == nil then return nil end
    return reicht(c, { h, l }, hm + lm)
end)

zeile("JF_regal", false, function(hb, c)
    local waren = neueWare(hb, c, false)
    local t, m = liefer(hb, c, waren, c.min, function() return true end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

-- die Listung: alles, was im Regal stand (sonst was der Hof verarbeitet), in einem Korb
local function regalKorb(tier)
    return function(hb, c)
        local weg, waren = (c.merk or {}).waren or {}, {}
        local alle = verarbeitet(hb, tier)
        for _, w in ipairs(alle) do if weg[w] then waren[#waren + 1] = w end end
        if #waren < 2 then waren = alle end
        local teile = {}
        return reicht(c, teile, gaben(hb, c, waren, 4, c.min, teile))
    end
end
zeile("JF_regalkorb", false, regalKorb(false))

-- Ballen pressen und ein paar davon ins Dorf bringen
local function ballenUndOrt(anteil)
    return function(hb, c)
        local o, om = ballenOrt(hb, c, c.min / 2, anteil)
        if o == nil then return nil end
        local b, bm = ballen(hb, c, c.min - om)
        if b == nil then return nil end
        return reicht(c, { b, o }, bm + om)
    end
end
zeile("JF_damm", false, ballenUndOrt(0.5))

zeile("JF_saat", false, function(hb, c)
    local frei = PRUEF.saat
    local a, am = flaeche(hb, c, "saat", "saat", frei, c.min / 2)
    if a == nil then return nil end
    local teile = { a }
    local got = am
    local w, wm = flaeche(hb, c, "walze", "walze", frei, c.min - got)
    got = dazu(teile, w, wm, got)
    return reicht(c, teile, got)
end)

zeile("JF_ernte", false, function(hb, c)
    local t, m = liefer(hb, c, HW.brett.FELDWARE, c.min,
        function(w) return bau().erzeugt(hb, w) and (hb.bestand[w] or 0) > 0 end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

zeile("JF_setzlinge", false, function(hb, c)
    local t, m = pflanz(hb, c, c.min)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

zeile("JF_stehen", false, function(_, c)
    if #((c.merk or {}).baeume or {}) == 0 then return nil end
    return { monat("stehen", 2) }
end)

zeile("JF_festwagen", false, function(hb, c)
    local o, om = ballenOrt(hb, c, c.min / 4, 0.5)
    if o == nil then return nil end
    local teile = { o }
    local got = om
    local s, sm = stammOrt(hb, c, 0.5)
    if s ~= nil then
        local f, fm = faellen(hb, c, c.min / 4)
        if f ~= nil then got = dazu(teile, f, fm, got); got = dazu(teile, s, sm, got) end
    end
    local b, bm = ballen(hb, c, c.min - got)
    got = dazu(teile, b, bm, got)
    return reicht(c, teile, got)
end)

-- ------------------------------------------------------------------ Tiere

zeile("JT_ballen", false, ballenUndOrt(0.5))

-- Wolle und alles, was die eigenen Betriebe daraus machen (nicht der Kaese)
local function ausWolle(hb)
    local da, out, neu = { WOOL = true }, { "WOOL" }, true
    local kann = {}
    for _, w in ipairs(verarbeitet(hb, true)) do kann[w] = true end
    while neu do
        neu = false
        for _, b in ipairs(hb.betriebe) do
            for _, line in ipairs(b.linien) do
                local wolle = false
                for _, i in ipairs(line.inputs) do if da[i] then wolle = true end end
                for _, o in ipairs(line.outputs) do
                    if wolle and kann[o] and not da[o] then
                        out[#out + 1], da[o], neu = o, true, true
                    end
                end
            end
        end
    end
    return out
end

zeile("JT_sitz", false, function(hb, c)
    local waren = ausWolle(hb)
    local t, m = liefer(hb, c, waren, c.min, function(w) return w ~= "WOOL" or bau().erzeugt(hb, w) end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

zeile("JT_praktikum", false, function(hb)
    if tierZahl(hb) < 5 then return nil end
    return { monat("gesund", 2), monat("trog", 2) }
end)

zeile("JT_jung", false, function(hb, c)
    local t, m = jung(hb, c, c.min)
    if t == nil then return nil end
    -- reichen die Tiere nicht fuer den ganzen Weg, kommt Futter dazu
    local teile = { t }
    if m < 0.8 * c.min then
        local tr = futter(hb)
        if tr == nil then return nil end
        teile[2] = tr
        m = c.min
    end
    return reicht(c, teile, m)
end)

zeile("JT_korb", false, function(hb, c)
    local teile = {}
    return reicht(c, teile, gaben(hb, c, bau().eigeneWaren(hb), 4, c.min, teile))
end)

zeile("JT_aufnahme", false, function(hb, c)
    local tr = futter(hb)
    if tr == nil then return nil end
    -- das Futter ist der ganze Weg: so viel wie bei "Futter fuer alle"
    tr.ziel = math.max(tr.ziel, math.ceil((hb.verbrauchFutter or 0) * 1.5 * teilVon(c) / 100) * 100)
    return { tr }
end)

zeile("JT_leistung", false, function(hb, c)
    local t, m = liefer(hb, c, HW.brett.STALLWARE, c.min, function(w) return bau().erzeugt(hb, w) end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)

zeile("JT_gesund", false, function(hb)
    if tierZahl(hb) < 5 then return nil end
    return { monat("gesund", 2) }
end)

local function veredeln(anteilHerstellen)
    return function(hb, c)
        local h, hm = herstellen(hb, c, neueWare(hb, c, true), c.min * anteilHerstellen)
        if h == nil then return nil end
        local l, lm = liefer(hb, c, { h.ware }, c.min - hm, function(w) return w == h.ware end)
        if l == nil then return nil end
        return reicht(c, { h, l }, hm + lm)
    end
end
zeile("JT_veredeln", false, veredeln(0.6))
zeile("JT_probe", false, veredeln(0.6))

zeile("JT_werkstatt", false, function(hb, c)
    local teile = {}
    return reicht(c, teile, werkstatt(hb, c, c.min, teile))
end)

zeile("JT_wintervorrat", false, function(hb)
    local tr = futter(hb)
    if tr == nil or (hb.verbrauchFutter or 0) <= 0 then return nil end
    return { tr, monat("vorrat", 1) }
end)


-- Zaun: wird nie mehr vergeben (im Spiel laesst sich nur der ganze Zaun neu ziehen); der Titel bleibt fuer alte
zeile("JT_zaun", false, function() return nil end)
zeile("JT_lj_zaun", false, function() return nil end)

zeile("JT_regal", false, function(hb, c)
    local t, m = liefer(hb, c, neueWare(hb, c, true), c.min, function() return true end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)
zeile("JT_regalkorb", false, regalKorb(true))

-- Feldarbeit und Werkstatt sind auf der Tierseite nur Ersatz: eine Stallaufgabe derselben Etappe geht vor
JP.ZEILEN.JT_ballen.spaeter = true
JP.ZEILEN.JT_werkstatt.spaeter = true
-- Warten ist kein eigener Teil: Monatspruefungen und Jungtiere stehen nie vorn, solange es etwas zu tun gibt
for _, kid in ipairs({ "JT_praktikum", "JT_jung", "JT_gesund", "JF_vorrat" }) do JP.ZEILEN[kid].spaeter = true end

-- Tiere dazukaufen (nur wenn Platz ist)
local function zukauf(hb, c, euroJe50)
    local euro = math.floor(euroJe50 * c.min / 50 * g(c) / 100 + 0.5) * 100
    local frei = 0
    for _, s in ipairs(hb.staelle) do frei = frei + (s.frei or 0) end
    if tierZahl(hb) == 0 or frei < math.ceil(euro / 1000) then return nil end
    return { art = "kauf", ziel = euro }
end

zeile("JT_zukauf", false, function(hb, c)
    local t = zukauf(hb, c, 6000)
    return t ~= nil and { t } or nil
end)

zeile("JT_futterfuhre", false, function(hb, c)
    local tr = futter(hb)
    if tr == nil then return nil end
    local f = fuhreOrt(hb, c, { "DRYGRASS_WINDROW", "SILAGE", "WHEAT", "BARLEY", "OAT", "MAIZE" }, c.min / 2, 0.5)
    if f == nil then return nil end
    return { f, tr }
end)

zeile("JT_buffet", false, function(hb, c)
    local teile = {}
    return reicht(c, teile, gaben(hb, c, bau().eigeneWaren(hb), 4, c.min, teile))
end)

-- ------------------------------------------------------------------ Lehrjahr: kleine Taetigkeiten (c.min = 15)

local function einFlaeche(arbeit)
    return function(hb, c)
        local t, m = flaeche(hb, c, arbeit, arbeit, PRUEF[arbeit], c.min)
        return t ~= nil and reicht(c, { t }, m) or nil
    end
end
local function einTeil(fn)
    return function(hb, c)
        local t, m = fn(hb, c, c.min)
        return t ~= nil and reicht(c, { t }, m) or nil
    end
end

zeile("JF_lj_saat", false, einFlaeche("saat"))
zeile("JF_lj_mahd", false, einFlaeche("mahd"))
zeile("JF_lj_walze", false, einFlaeche("walze"))
zeile("JF_lj_grubber", false, einFlaeche("grubber"))
zeile("JF_lj_pflug", false, einFlaeche("pflug"))
zeile("JF_lj_kalk", false, einFlaeche("kalk"))
zeile("JF_lj_duengen", false, einFlaeche("duengen"))
zeile("JF_lj_striegel", false, einFlaeche("striegel"))
zeile("JF_lj_mulch", false, einFlaeche("mulch"))
zeile("JF_lj_steine", false, einFlaeche("steine"))
zeile("JF_lj_pressen", false, einTeil(ballen))
zeile("JF_lj_wickeln", false, einTeil(wickel))
zeile("JF_lj_faellen", false, einTeil(faellen))
zeile("JF_lj_pflanz", true, einTeil(pflanz))
zeile("JF_lj_rep", false, function(hb, c)
    local kaputt = bau().fahrzeuge(hb)
    if kaputt < 1 then return nil end
    return { { art = "rep", ziel = math.max(1, math.min(kaputt, runden(c.min * g(c) / S.rep))) } }
end)
zeile("JF_lj_lack", false, function(hb, c)
    local _, lack = bau().fahrzeuge(hb)
    if lack < 1 then return nil end
    return { { art = "lack", ziel = math.max(1, math.min(lack, runden(c.min * g(c) / S.lack))) } }
end)

zeile("JT_lj_trog", true, function(hb)
    local t = futter(hb)
    return t ~= nil and { t } or nil
end)
zeile("JT_lj_jung", false, einTeil(jung))
zeile("JT_lj_herstellen", false, function(hb, c)
    local waren = {}
    for _, w in ipairs(verarbeitet(hb, false)) do waren[#waren + 1] = w end
    for _, w in ipairs(verarbeitet(hb, true)) do waren[#waren + 1] = w end
    local t, m = herstellen(hb, c, waren, c.min)
    return t ~= nil and reicht(c, { t }, m) or nil
end)
zeile("JT_lj_ware", false, function(hb, c)
    local t, m = liefer(hb, c, bau().eigeneWaren(hb), c.min, function() return true end)
    return t ~= nil and reicht(c, { t }, m) or nil
end)
zeile("JT_lj_fuhre", false, function(hb, c)
    local alle = {}
    for _, l in ipairs({ HW.brett.HOLZWARE, HW.brett.FELDWARE, HW.brett.STALLWARE }) do
        for _, w in ipairs(l) do alle[#alle + 1] = w end
    end
    -- eine Fahrt zaehlt als eine Fuhre, auch wenn sie klein ist
    local t = fuhreOrt(hb, c, alle, c.min, 1)
    return t ~= nil and { t } or nil
end)
zeile("JT_lj_gesund", false, function(hb)
    if tierZahl(hb) < 5 then return nil end
    return { monat("gesund", 1) }
end)
zeile("JT_lj_vorrat", false, function(hb)
    if tierZahl(hb) == 0 or (hb.verbrauchFutter or 0) <= 0 then return nil end
    return { monat("vorrat", 1) }
end)
zeile("JT_lj_zukauf", false, function(hb, c)
    local t = zukauf(hb, c, 6000)
    return t ~= nil and { t } or nil
end)
