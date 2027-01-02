-- FS25_Hofwirtschaft - Dorfbrett: Katalog, Voraussetzungen, Werte und Auswahl (nur Server, reine Logik).
-- Alles kommt aus dem Hofbild (BRHof.lua); die Auswahl ist fest aus Hof und Monat (kein math.random).

local BR = HW.brett
local W = BR.WERTE

local FELDWARE = { "WHEAT", "BARLEY", "OAT", "CANOLA", "SORGHUM", "SUNFLOWER", "SOYBEAN", "MAIZE", "POTATO", "SUGARBEET",
    "BEETROOT", "CARROT", "PARSNIP", "RICE", "RICELONGGRAIN", "GREENBEAN", "PEA", "SPINACH", "COTTON", "SUGARCANE" }
local HOLZWARE = { "BOARDS", "PLANKS", "WOODBEAM", "PREFABWALL" }
local STALLWARE = { "WOOL", "GOATMILK", "MILK", "EGG", "HONEY", "BUFFALOMILK" }
BR.FELDWARE, BR.HOLZWARE, BR.STALLWARE = FELDWARE, HOLZWARE, STALLWARE

local function menge(t) local s = {}; for _, v in ipairs(t) do s[v] = true end; return s end
BR.istStallware = menge(STALLWARE)

-- ------------------------------------------------------------------ fester Streuwert

-- aus Hof, Monat und Kennung: Neuladen aendert nichts
function BR.streu(...)
    local h = 2166136
    for _, v in ipairs({ ... }) do
        local text = tostring(v) .. "|"
        for i = 1, #text do h = (h * 131 + string.byte(text, i)) % 2147483647 end
    end
    for _ = 1, 3 do h = (h * 48271 + 11) % 2147483647 end
    return h
end

local function zufall(...) return BR.streu(...) / 2147483647 end

-- Liste in fester, vom Hof und Monat abhaengiger Reihenfolge
function BR.mischen(liste, ...)
    local out, wert = {}, {}
    for i, v in ipairs(liste) do
        out[i] = v
        wert[v] = BR.streu(v, ...)
    end
    table.sort(out, function(a, b)
        if wert[a] ~= wert[b] then return wert[a] < wert[b] end
        return tostring(a) < tostring(b)
    end)
    return out
end

local function runde(x, stufe) return math.floor(x / stufe + 0.5) * stufe end

-- ------------------------------------------------------------------ Werte

function BR.faktor(umsatz)
    local f = math.sqrt(math.max(0, tonumber(umsatz) or 0) / W.faktorBasis)
    return math.min(W.faktorMax, math.max(W.faktorMin, f))
end

-- kleiner Hof (wenig Umsatz in zwoelf Monaten): enger Deckel, kein besonderer Zettel
function BR.klein(umsatz)
    return (tonumber(umsatz) or 0) < W.kleinUmsatz
end

function BR.deckel(umsatz)
    if BR.klein(umsatz) then return W.kleinDeckel end
    return math.min(W.deckelMax, math.max(W.deckelMin, W.deckelAnteil * (tonumber(umsatz) or 0)))
end

function BR.wert(minuten, f)
    local roh = math.min(W.wertMax, math.max(W.wertMin, W.jeMinute * minuten))
    return runde(roh * f, W.rundung)
end

-- besonderer Zettel: zwei Wuerfel, der kleinere zaehlt. Liefert Betrag und Minuten.
function BR.besWert(farmId, monat, f)
    local stufen = math.floor((W.besBis - W.besVon) / W.besSchritt) + 1
    local a = BR.streu("w1", farmId, monat) % stufen
    local b = BR.streu("w2", farmId, monat) % stufen
    local roh = W.besVon + math.min(a, b) * W.besSchritt
    local minuten = math.min(W.besMinutenMax, math.max(W.besMinutenMin, math.floor(roh / W.besJeMinute)))
    return runde(roh * math.min(W.besFaktorMax, f), W.rundung), minuten
end

-- haengt in diesem Monat ein besonderer Zettel? letzter = Monat des vorigen
function BR.besonderesJetzt(farmId, monat, letzter)
    if not W.besonders then return false end
    local abstand = monat - (letzter or (monat - 1))
    if abstand < W.besAbstandMin then return false end
    if abstand >= W.besAbstandMax then return true end
    return zufall("bes", farmId, monat) < W.besChance
end

-- ------------------------------------------------------------------ Bausteine der Voraussetzungen

-- Ware, die der Hof selbst in den letzten 3 Monaten erzeugt hat
local function erzeugt(hb, ware) return hb.erzeugt[ware] == true end

-- Verkaufsstelle fuer die Waren: nie die mit dem derzeit besten Preis. nil = keine passende
function BR.stelle(hb, waren, ...)
    for _, ware in ipairs(waren) do
        if hb.belegt ~= nil and hb.belegt[ware] then return nil end   -- nie zwei Zettel mit derselben Ware
    end
    local passende = {}
    for _, s in ipairs(hb.stationen) do
        local alle = true
        for _, ware in ipairs(waren) do
            if (s.preise[ware] or 0) <= 0 then alle = false break end
        end
        if alle then passende[#passende + 1] = s end
    end
    local erlaubt = {}
    for _, s in ipairs(passende) do
        local beste = false
        for _, ware in ipairs(waren) do
            local max, min = 0, nil
            for _, x in ipairs(hb.stationen) do
                local p = x.preise[ware] or 0
                if p > 0 then max, min = math.max(max, p), math.min(min or p, p) end
            end
            -- "nie die beste" gilt nur, wenn es eine Wahl gibt
            if min ~= nil and min < max and s.preise[ware] >= max then beste = true end
        end
        if not beste then erlaubt[#erlaubt + 1] = s end
    end
    if #erlaubt == 0 then return nil end
    table.sort(erlaubt, function(a, b) return a.id < b.id end)
    return erlaubt[BR.streu("stelle", ...) % #erlaubt + 1]
end

-- was bis zum Ende des Zettels da sein kann: Bestand plus Erzeugung. nil = nicht schaetzbar (Feld)
function BR.moeglich(hb, ware)
    local zu = hb.zuwachs ~= nil and hb.zuwachs[ware] or nil
    if zu == nil then return nil end
    local netto = math.max(0, zu - ((hb.verbrauch or {})[ware] or 0))
    return (hb.bestand[ware] or 0) + netto * W.lieferMonate * W.lieferSicher
end

-- nil = die Menge ist fuer diesen Hof nicht zu schaffen
local function lieferTeil(hb, c, ware, euro, stelle, braucht)
    local ziel = math.max(W.warenMin, runde(euro / stelle.preise[ware], 100))
    local max = BR.moeglich(hb, ware)
    if max ~= nil and ziel > max then
        local gedeckelt = math.floor(max / 100) * 100
        if gedeckelt < W.warenMin or gedeckelt < ziel * (c.bes and W.lieferAnteilBes or W.lieferAnteil) then return nil end
        ziel = gedeckelt
    end
    return { art = "liefer", ware = ware, ziel = ziel, station = stelle.id, sname = stelle.name,
        x = stelle.x, z = stelle.z, braucht = braucht }
end

-- eine einzelne Lieferung aus der ersten passenden Ware
local function einLiefern(hb, c, waren, euro, pruef)
    for _, ware in ipairs(BR.mischen(waren, c.farmId, c.monat, c.kid)) do
        if pruef(ware) then
            local s = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
            local t = s ~= nil and lieferTeil(hb, c, ware, euro, s) or nil
            if t ~= nil then return { t } end
        end
    end
    return nil
end

local function fahrzeuge(hb)
    local kaputt, lack = 0, 0
    for _, v in ipairs(hb.fahrzeuge) do
        if v.schaden >= W.schadenAb then kaputt = kaputt + 1 end
        if v.lack >= W.schadenAb then lack = lack + 1 end
    end
    return kaputt, lack
end

local function tierStaelle(hb)
    local out = {}
    for _, s in ipairs(hb.staelle) do if s.tiere > 0 then out[#out + 1] = s end end
    return out
end

local function trogZiel(staelle, anteil)
    local monat = 0
    for _, s in ipairs(staelle) do monat = monat + (s.verbrauch or 0) end
    return math.max(W.trogMin, runde(monat * anteil, 100))
end

-- Waren des Hofs, die vorraetig UND selbst erzeugt sind
local function eigeneWaren(hb, arten)
    local out = {}
    for ware, l in pairs(hb.bestand) do
        if l > 0 and erzeugt(hb, ware) and (arten == nil or arten[ware]) then out[#out + 1] = ware end
    end
    table.sort(out)
    return out
end

-- erste Liste aus n Waren, die alle an eine Stelle passen
local function korb(hb, c, waren, n, euro)
    local liste = BR.mischen(waren, c.farmId, c.monat, c.kid)
    for start = 1, math.max(1, #liste - n + 1) do
        local wahl = {}
        for i = start, math.min(#liste, start + n - 1) do wahl[#wahl + 1] = liste[i] end
        if #wahl == n then
            local s = BR.stelle(hb, wahl, c.farmId, c.monat, c.kid)
            if s ~= nil then
                local teile = {}
                for _, ware in ipairs(wahl) do teile[#teile + 1] = lieferTeil(hb, c, ware, euro, s) end
                if #teile == n then return teile end
            end
        end
    end
    return nil
end


local function feldUndStall(hb, c, euroJe)
    local feld, andere = {}, {}
    local istFeld = menge(FELDWARE)
    for _, ware in ipairs(eigeneWaren(hb)) do
        if istFeld[ware] then feld[#feld + 1] = ware else andere[#andere + 1] = ware end
    end
    if #feld == 0 or #andere == 0 then return nil end
    local a = BR.mischen(feld, c.farmId, c.monat, c.kid)[1]
    local b = BR.mischen(andere, c.farmId, c.monat, c.kid)[1]
    local s = BR.stelle(hb, { a, b }, c.farmId, c.monat, c.kid)
    local sa, sb = s, s
    if s == nil then
        sa = BR.stelle(hb, { a }, c.farmId, c.monat, c.kid)
        sb = BR.stelle(hb, { b }, c.farmId, c.monat, c.kid)
        if sa == nil or sb == nil then return nil end
    end
    local x, y = lieferTeil(hb, c, a, euroJe, sa), lieferTeil(hb, c, b, euroJe, sb)
    if x == nil or y == nil then return nil end
    return { x, y }
end

local function alleDrin(menge, liste)
    for _, v in ipairs(liste) do if not menge[v] then return false end end
    return true
end

-- was der Hof wirklich haben kann: Lager, eigene Ernte und Stallware, dazu alles,
-- was die eigenen Rezepte daraus machen (auch ueber mehrere Stufen)
function BR.erreichbar(hb)
    local eigen, hat = {}, {}
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do for _, o in ipairs(line.outputs) do eigen[o] = true end end
    end
    for ware in pairs(hb.erzeugt) do if not eigen[ware] then hat[ware] = true end end
    for ware, l in pairs(hb.bestand) do if l > 0 then hat[ware] = true end end
    local neu = true
    while neu do
        neu = false
        for _, b in ipairs(hb.betriebe) do
            for _, line in ipairs(b.linien) do
                if alleDrin(hat, line.inputs) then
                    for _, o in ipairs(line.outputs) do
                        if not hat[o] then hat[o], neu = true, true end
                    end
                end
            end
        end
    end
    return hat
end

-- Betriebsrezepte mit Stallware als Eingang, deren Zutaten alle erreichbar sind
local function werkstubenWare(hb)
    local out, hat = {}, BR.erreichbar(hb)
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do
            local stall = false
            for _, inp in ipairs(line.inputs) do if BR.istStallware[inp] then stall = true end end
            if stall and alleDrin(hat, line.inputs) then for _, o in ipairs(line.outputs) do out[#out + 1] = o end end
        end
    end
    return out
end

-- ------------------------------------------------------------------ Bausteine Stufe 2: Feld, Wald, Dorf

local function zehntel(x) return math.floor(x * 10 + 0.5) / 10 end

-- A: 40 % der eigenen Flaeche, mindestens ein halber Hektar (nie mehr als da ist), hoechstens 6
local function aZiel(basis)
    return zehntel(math.min(basis, W.flaecheMax, math.max(W.flaecheMin, W.flaecheAnteil * basis)))
end

local function felderHa(hb, pruef)
    local ha, liste = 0, {}
    for _, f in ipairs(hb.felderInfo or {}) do
        if pruef(f) then ha, liste[#liste + 1] = ha + f.ha, f end
    end
    return ha, liste
end

local function hat(hb, art) return (hb.geraete or {})[art] == true end

-- eine Feldarbeit: Geraet da, passende Felder da, Ziel A (vom Acker oder von der Wiese)
local function feldArbeit(hb, geraet, arbeit, pruef, basis, anteil)
    if not hat(hb, geraet) then return nil end
    local ha, liste = felderHa(hb, pruef)
    if ha <= 0 then return nil end
    local ziel = math.min(zehntel(aZiel(basis or hb.acker or 0) * (anteil or 1)), zehntel(ha))
    if ziel < 0.2 then return nil end
    local f = liste[1]
    return { { art = "flaeche", arbeit = arbeit, ziel = ziel, x = f.x, z = f.z } }
end

local function baeume(hb)
    if hb.baeume == nil then hb.baeume = hb.baeumeZaehlen ~= nil and hb.baeumeZaehlen() or 0 end
    return hb.baeume
end

-- eine Stelle im Dorf: eine Abladestelle (nie eine Baustelle, immer mit Zufahrt)
local function platz(hb, c, fuerStamm)
    local out, ohneHolz = {}, {}
    for _, s in ipairs(hb.stationen or {}) do
        if (s.x or 0) ~= 0 or (s.z or 0) ~= 0 then
            out[#out + 1] = s
            if not s.holz then ohneHolz[#ohneHolz + 1] = s end
        end
    end
    -- ein Stamm nicht dorthin, wo ohnehin Holz zum Verkauf liegt
    if fuerStamm and #ohneHolz > 0 then out = ohneHolz end
    -- Feste sind auf dem Dorfplatz: gibt es einen Bauernmarkt, dann dort
    local markt = {}
    for _, s in ipairs(out) do if s.markt then markt[#markt + 1] = s end end
    if #markt > 0 then out = markt end
    if #out == 0 then return nil end
    table.sort(out, function(a, b) return a.id < b.id end)
    return out[BR.streu("platz", c.farmId, c.monat, c.kid) % #out + 1]
end

local function ortTeil(s, was, waren, ziel)
    return { art = "ort", was = was, waren = waren, ziel = ziel, station = s.id, sname = s.name, x = s.x, z = s.z }
end

local HOLZFUHRE = { "BOARDS", "PLANKS", "WOODBEAM", "PREFABWALL", "WOODCHIPS" }

-- eigene Waren aus der Liste, die vorraetig sind
local function vorraetig(hb, liste, mind)
    local out, summe = {}, 0
    for _, ware in ipairs(liste) do
        local l = hb.bestand[ware] or 0
        if l > 0 and hb.erzeugt[ware] then out[#out + 1], summe = ware, summe + l end
    end
    if summe < (mind or 1) then return nil end
    return out
end

-- kann der Hof die Ware ueberhaupt fahren? (BRHof; ohne Angabe ja)
local function ladbar(hb, ware) return BR.ladbar == nil or BR.ladbar(hb, ware) end

local function eineLadbar(hb, waren)
    for _, ware in ipairs(waren) do
        if ladbar(hb, ware) then return true end
    end
    return false
end

-- Fuhre ins Dorf nach Warenwert: Menge aus dem hoechsten Preis, gedeckelt auf den Vorrat
local function fuhreNachWert(hb, c, waren, euro, s, anteil)
    for _, ware in ipairs(BR.mischen(waren, c.farmId, c.monat, c.kid)) do
        local preis = 0
        for _, x in ipairs(hb.stationen) do preis = math.max(preis, x.preise[ware] or 0) end
        local da = hb.bestand[ware] or 0
        if preis > 0 and da > 0 and hb.erzeugt[ware] and not (hb.belegt ~= nil and hb.belegt[ware]) and ladbar(hb, ware) then
            local ziel = math.max(W.warenMin, runde(euro / preis, 100))
            if da >= ziel * (anteil or W.lieferAnteil) then
                return ortTeil(s, "ladung", { ware }, math.min(ziel, math.floor(da / 100) * 100))
            end
        end
    end
    return nil
end

-- ------------------------------------------------------------------ Bausteine der gemeinsamen Zettel

-- zwei Lieferungen je halber Warenwert: eine Holzware und eine Ware aus der zweiten Liste
local function holzUnd(hb, c, andere, pruef)
    local euro = W.warenwert * c.f / 2
    local a = einLiefern(hb, c, HOLZWARE, euro, function(w) return erzeugt(hb, w) end)
    if a == nil then return nil end
    local b = einLiefern(hb, c, andere, euro, function(w) return w ~= a[1].ware and pruef(w) end)
    if b == nil then return nil end
    return { a[1], b[1] }
end

local function stallDazu(hb, c, waren)
    return holzUnd(hb, c, waren, function(w) return erzeugt(hb, w) end)
end

-- Futter nachfuellen als Teil eines gemeinsamen Zettels: zaehlt sofort, ohne Bedingung zum Monatsende.
-- nil, wenn schon ein anderer Zettel dasselbe Futter zaehlt
local function futterTeil(hb)
    local st = tierStaelle(hb)
    if #st == 0 or (hb.belegt ~= nil and hb.belegt.TROG) then return nil end
    return { art = "trog", ziel = trogZiel(st, W.trogAnteil), darfLeer = true }
end

-- selbst hergestellt: aus einem eigenen Betrieb, keine Rohware
local function hergestellteWare(hb)
    local roh, out, da = {}, {}, {}
    for _, l in ipairs({ FELDWARE, HOLZWARE, STALLWARE }) do for _, w in ipairs(l) do roh[w] = true end end
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do
            for _, o in ipairs(line.outputs) do
                if not roh[o] and not da[o] and erzeugt(hb, o) then out[#out + 1], da[o] = o, true end
            end
        end
    end
    return out
end

-- drei kleine Gaben: Feld oder Holz, Stall, selbst gemacht; eine Stelle fuer alle, sonst je eine passende
local function dreiGaben(hb, c)
    local euro = W.warenwertKorb * c.f
    local istFeld = menge(FELDWARE)
    local ersteListe = {}
    for _, l in ipairs({ FELDWARE, HOLZWARE }) do for _, w in ipairs(l) do ersteListe[#ersteListe + 1] = w end end
    -- je Gabe die erste Ware, die eine Stelle hat und deren Menge zu schaffen ist
    local teile, waren = {}, {}
    for i, liste in ipairs({ ersteListe, STALLWARE, hergestellteWare(hb) }) do
        for _, ware in ipairs(BR.mischen(liste, c.farmId, c.monat, c.kid)) do
            if teile[i] == nil and erzeugt(hb, ware) then
                local s = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
                local t = s ~= nil and lieferTeil(hb, c, ware, euro, s) or nil
                -- Feldware laesst sich nicht schaetzen: sie muss im Lager liegen
                if t ~= nil and (not istFeld[ware] or (hb.bestand[ware] or 0) >= t.ziel) then teile[i], waren[i] = t, ware end
            end
        end
        if teile[i] == nil then return nil end
    end
    local s = BR.stelle(hb, waren, c.farmId, c.monat, c.kid)
    if s ~= nil then
        local an = {}
        for i, ware in ipairs(waren) do an[i] = lieferTeil(hb, c, ware, euro, s) end
        if #an == #waren then return an end
    end
    return teile
end

-- ------------------------------------------------------------------ Katalog

local function alle() return { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } end

-- monate = Kalendermonate (1 = Januar); klasse = Taetigkeit (nicht zwei Monate hintereinander je Revier)
BR.KATALOG = {
    { kid = "F01", revier = "feld", wer = "schreiner", klasse = "holz", min = 15, monate = alle(), mag = { 11, 12, 1, 2 },
      teile = function(hb, c) return einLiefern(hb, c, HOLZWARE, W.warenwert * c.f, function(w) return erzeugt(hb, w) end) end },
    { kid = "F02", revier = "feld", wer = "lagerhaus", klasse = "fuhre", min = 15, monate = alle(),
      teile = function(hb, c)
          local t = einLiefern(hb, c, FELDWARE, W.warenwert * c.f, function(w) return erzeugt(hb, w) and (hb.bestand[w] or 0) > 0 end)
          if t ~= nil and (hb.bestand[t[1].ware] or 0) >= t[1].ziel then return t end
          return nil
      end },
    { kid = "F03", revier = "feld", wer = "werkstatt", klasse = "werkstatt", min = 15, monate = { 11 },
      teile = function(hb)
          local kaputt = fahrzeuge(hb)
          if kaputt < 2 then return nil end
          return { { art = "tank", ziel = W.tankLiter }, { art = "rep", ziel = 2 } }
      end },
    { kid = "F04", revier = "feld", wer = "werkstatt", klasse = "werkstatt", min = 15, monate = { 1, 2 },
      teile = function(hb)
          local kaputt, lack = fahrzeuge(hb)
          if kaputt < 3 or lack < 1 then return nil end
          return { { art = "rep", ziel = 3 }, { art = "lack", ziel = 1 } }
      end },

    { kid = "F05", revier = "feld", wer = "nachbar", klasse = "bau", min = 15, monate = alle(), mag = { 3, 4, 5 },
      teile = function(hb, c)
          return einLiefern(hb, c, { "WOODBEAM", "PLANKS", "PREFABWALL" }, W.warenwert * c.f, function(w) return erzeugt(hb, w) end)
      end },
    { kid = "T01", revier = "tiere", wer = "spinnerin", klasse = "wolle", min = 15, monate = { 4, 5, 6, 7, 8, 9 },
      teile = function(hb, c) return einLiefern(hb, c, { "WOOL" }, W.warenwert * c.f, function(w) return erzeugt(hb, w) end) end },
    { kid = "T02", revier = "tiere", wer = "baeckerin", klasse = "milch", min = 15, monate = alle(),
      teile = function(hb, c)
          for _, ware in ipairs({ "GOATMILK", "MILK", "EGG", "HONEY" }) do
              local t = einLiefern(hb, c, { ware }, W.warenwert * c.f, function(w) return erzeugt(hb, w) end)
              if t ~= nil then return t end
          end
          return nil
      end },
    { kid = "T03", revier = "tiere", wer = "nachbar", klasse = "trog", min = 15, monate = { 12, 1, 2, 7, 8, 9 },
      teile = function(hb)
          local st = tierStaelle(hb)
          if #st == 0 then return nil end
          return { { art = "trog", ziel = trogZiel(st, W.trogAnteil) } }
      end },
    { kid = "T04", revier = "tiere", wer = "tieraerztin", klasse = "gesund", min = 20, monate = alle(),
      teile = function(hb)
          local st, krank = tierStaelle(hb), false
          for _, s in ipairs(st) do if s.gesund < W.gesundUnter then krank = true end end
          if not krank then return nil end
          return { { art = "gesund", ziel = 1 }, { art = "trog", ziel = trogZiel(st, W.trogAnteil), darfLeer = true } }
      end },
    { kid = "T05", revier = "tiere", wer = "amt", klasse = "kauf", min = 15, monate = { 4, 10 }, zuschuss = true,
      teile = function(hb, c)
          local kauf = runde(W.zuschussKaufMin * c.f, W.rundung)
          local frei = 0
          for _, s in ipairs(hb.staelle) do frei = frei + s.frei end
          if frei < math.ceil(kauf / W.tierPreisSchaetzung) then return nil end
          return { { art = "kauf", ziel = kauf } }
      end },
    { kid = "T06", revier = "tiere", wer = "dorfladen", klasse = "werkstube", min = 20, monate = alle(), mag = { 11, 12, 1, 2, 3 },
      teile = function(hb, c)
          local waren = werkstubenWare(hb)
          for _, ware in ipairs(BR.mischen(waren, c.farmId, c.monat, c.kid)) do
              local s = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
              local t = s ~= nil and lieferTeil(hb, c, ware, W.warenwert * c.f, s, true) or nil
              if t ~= nil then return { t } end
          end
          return nil
      end },
    { kid = "T07", revier = "tiere", wer = "tieraerztin", klasse = "jung", min = 15, monate = { 2, 3 },
      teile = function(hb)
          local st, zucht = tierStaelle(hb), false
          for _, s in ipairs(st) do if s.zucht ~= false and s.tiere >= 2 and s.frei >= 1 then zucht = true end end
          if not zucht then return nil end
          return { { art = "jung", ziel = W.jungtiere }, { art = "trog", ziel = trogZiel(st, W.trogAnteil) } }
      end },

    { kid = "Z01", revier = "beide", wer = "dorfladen", klasse = "korb", min = 25, monate = { 8, 12, 2 }, ersatz = true,
      teile = function(hb, c)
          local w = eigeneWaren(hb)
          if #w < 3 then return nil end
          return korb(hb, c, w, 3, W.warenwertKorb * c.f)
      end },
    { kid = "Z02", revier = "beide", wer = "wirt", klasse = "tisch", min = 20, monate = { 6, 10, 1 },
      teile = function(hb, c) return feldUndStall(hb, c, W.warenwert * c.f / 2) end },
    { kid = "Z03", revier = "beide", wer = "dorfladen", klasse = "neu", min = 30, monate = alle(), oft = 2, reserve = true,
      teile = function(hb, c)
          local neu = {}
          for _, b in ipairs(hb.betriebe) do
              for _, line in ipairs(b.linien) do
                  local zutaten = true
                  for _, inp in ipairs(line.inputs) do
                      if not ((hb.bestand[inp] or 0) > 0 or hb.erzeugt[inp]) then zutaten = false end
                  end
                  for _, o in ipairs(line.outputs) do
                      if zutaten and not hb.gemacht[o] and not ((hb.bestand[o] or 0) > 0) then neu[#neu + 1] = o end
                  end
              end
          end
          if #neu == 0 then return nil end
          local ware = BR.mischen(neu, c.farmId, c.monat, c.kid)[1]
          local teil = { art = "herstellen", ware = ware, ziel = W.herstellenNeu }
          -- welcher Betrieb das macht, steht mit im Blatt
          for _, b in ipairs(hb.betriebe) do
              for _, line in ipairs(b.linien) do
                  for _, o in ipairs(line.outputs) do if o == ware then teil.sname = teil.sname or b.name end end
              end
          end
          return { teil }
      end },

    -- ------------------------------ Stufe 2: Feld, Heu, Wald, Dorf
    { kid = "F10", revier = "feld", wer = "nachbar", klasse = "boden", min = 15, monate = { 3, 4 },
      teile = function(hb) return feldArbeit(hb, "steine", "steine", function(f) return f.steine end) end },
    { kid = "F11", revier = "feld", wer = "nachbar", klasse = "boden", min = 15, monate = { 3, 4 },
      teile = function(hb) return feldArbeit(hb, "walze", "walze", function(f) return f.gesaet and not f.gras end) end },
    { kid = "F12", revier = "feld", wer = "nachbar", klasse = "pflege", min = 15, monate = { 5 },
      teile = function(hb) return feldArbeit(hb, "duengen", "duengen", function(f) return f.duengen and not f.gras end) end },
    { kid = "F13", revier = "feld", wer = "imker", klasse = "pflege", min = 15, monate = { 4, 5, 6 },
      teile = function(hb) return feldArbeit(hb, "striegel", "striegel", function(f) return f.unkraut and f.bewuchs and not f.gras end) end },
    { kid = "F14", revier = "feld", wer = "nachbar", klasse = "boden", min = 15, monate = { 7, 8, 9 },
      teile = function(hb) return feldArbeit(hb, "grubber", "grubber", function(f) return f.stoppel end) end },
    { kid = "F15", revier = "feld", wer = "landhandel", klasse = "pflege", min = 15, monate = { 8, 9, 10 },
      teile = function(hb, c)
          if not hat(hb, "kalk") then return nil end
          local _, liste = felderHa(hb, function(f) return f.kalk and not f.gras end)
          if #liste == 0 then return nil end
          local f = liste[BR.streu("kalk", c.farmId, c.monat) % #liste + 1]
          return { { art = "flaeche", arbeit = "kalk", land = f.land, ziel = zehntel(math.min(W.flaecheMax, f.ha * 0.8)), x = f.x, z = f.z } }
      end },
    { kid = "F16", revier = "feld", wer = "nachbar", klasse = "boden", min = 20, monate = { 9, 10, 11 },
      teile = function(hb) return feldArbeit(hb, "pflug", "pflug", function(f) return not f.gras and f.frei end) end },
    { kid = "F17", revier = "feld", wer = "jaeger", klasse = "boden", min = 15, monate = { 8, 9, 10 },
      teile = function(hb) return feldArbeit(hb, "mulch", "mulch", function(f) return f.bewuchs and not f.gras end) end },
    { kid = "F18", revier = "feld", wer = "imker", klasse = "pflege", min = 15, monate = { 8, 9, 10 },
      teile = function(hb)
          local t = feldArbeit(hb, "saat", "saat", function(f) return f.frei and not f.gras end)
          if t == nil then return nil end
          t[1].zwischen, t[1].steht = true, true
          return t
      end },
    { kid = "F19", revier = "feld", wer = "nachbar", klasse = "ballen", min = 20, monate = { 5, 6, 7, 8, 9 },
      teile = function(hb)
          if not hat(hb, "presse") then return nil end
          local ha = felderHa(hb, function(f) return f.gras or f.stoppel end)
          if ha <= 0 then return nil end
          return { { art = "ballen", ziel = 8 } }
      end },
    { kid = "F20", revier = "feld", wer = "nachbar", klasse = "ballen", min = 15, monate = { 6, 7, 8 },
      teile = function(hb)
          if not hat(hb, "wickler") then return nil end
          return { { art = "wickel", ziel = 6 } }
      end },
    { kid = "F21", revier = "feld", wer = "foerster", klasse = "wald", min = 15, monate = { 4, 7, 11 },
      teile = function(hb, c)
          if not hb.land then return nil end
          local kal = HW.monthOfYear(c.monat)
          if kal == 7 then
              if (c.patenwald or 0) <= 0 then return nil end
              return { { art = "stehen", ziel = c.patenwald }, { art = "pflanz", ziel = 5 }, satz = "F21b" }
          end
          return { { art = "pflanz", ziel = 10 }, satz = kal == 11 and "F21c" or nil }
      end },
    { kid = "F22", revier = "feld", wer = "nachbar", klasse = "wald", min = 20, monate = { 11, 12, 1, 2 },
      teile = function(hb)
          if not hb.land or baeume(hb) < 5 then return nil end
          return { { art = "faellen", ziel = 5 } }
      end },

    { kid = "T10", revier = "tiere", wer = "nachbar", klasse = "mahd", min = 15, monate = { 5, 6 },
      teile = function(hb) return feldArbeit(hb, "mahd", "mahd", function(f) return f.gras end, hb.wiese) end },
    { kid = "T11", revier = "tiere", wer = "nachbar", klasse = "mahd", min = 15, monate = { 7, 8 },
      teile = function(hb, c)
          local function frueh(f)
              local m = (c.gemaeht or {})[tostring(f.land)]
              if not f.gras or m == nil or c.monat - m > 3 then return false end
              local kal = HW.monthOfYear(m)
              return kal == 5 or kal == 6
          end
          return feldArbeit(hb, "mahd", "mahd", frueh, hb.wiese)
      end },
    -- Zaun: wird nicht mehr ausgehaengt (im Spiel laesst sich nur der ganze Zaun neu ziehen); Texte fuer alte Zettel
    { kid = "T12", revier = "tiere", wer = "nachbar", klasse = "zaun", min = 20, monate = { 4 },
      teile = function() return nil end },
    { kid = "T13", revier = "tiere", wer = "nachbar", klasse = "mahd", min = 30, monate = { 8, 9, 10, 11 },
      teile = function(hb)
          if not hat(hb, "mahd") or (hb.wiese or 0) <= 0 then return nil end
          if hb.reichweite == nil or hb.reichweite >= W.reichweiteHeu then return nil end
          local ziel = runde(2 * (hb.verbrauchFutter or 0), 100)
          if ziel < W.trogMin or ziel > hb.wiese * W.heuJeHa then return nil end
          return { { art = "bestand", waren = W.heuWaren, ziel = ziel } }
      end },

    { kid = "Z10", revier = "beide", wer = "nachbar", klasse = "saat", min = 25, monate = { 4, 9, 10 },
      teile = function(hb, c)
          if not hat(hb, "walze") or not hat(hb, "saat") then return nil end
          local _, liste = felderHa(hb, function(f) return f.frei and not f.gras and f.ha >= 0.25 end)
          if #liste == 0 then return nil end
          local f = liste[BR.streu("hand", c.farmId, c.monat) % #liste + 1]
          local ziel = zehntel(math.min(W.flaecheMax, f.ha * 0.8))
          return { { art = "flaeche", arbeit = "saat", land = f.land, ziel = ziel, x = f.x, z = f.z },
              { art = "flaeche", arbeit = "walze", land = f.land, ziel = ziel, x = f.x, z = f.z } }
      end },
    { kid = "Z11", revier = "beide", wer = "gemeinde", klasse = "ort", min = 30, monate = { 5, 12 },
      teile = function(hb, c)
          local s = platz(hb, c, true)
          if s == nil or not hb.land or #hb.fahrzeuge == 0 or baeume(hb) < 1 then return nil end
          return { { art = "faellen", ziel = 1 }, ortTeil(s, "stamm", nil, 1), satz = HW.monthOfYear(c.monat) == 12 and "Z11b" or nil }
      end },
    { kid = "Z12", revier = "beide", wer = "feuerwehr", klasse = "ort", min = 20, monate = { 6 },
      teile = function(hb, c)
          local s, waren = platz(hb, c), vorraetig(hb, HOLZFUHRE, W.fuhreLiter)
          if s == nil or waren == nil or #hb.fahrzeuge == 0 or not eineLadbar(hb, waren) then return nil end
          return { ortTeil(s, "ladung", waren, W.fuhreLiter) }
      end },

    -- ------------------------------ gemeinsame Zettel: je einer fuers Feld oder Holz und fuer den Stall
    { kid = "Z20", revier = "beide", wer = "gemeinde", klasse = "bank", min = 20, monate = { 4, 5, 6, 7, 8, 9 },
      teile = function(hb, c) return stallDazu(hb, c, { "GOATMILK", "MILK", "EGG", "WOOL" }) end },
    { kid = "Z21", revier = "beide", wer = "pfarrer", klasse = "krippe", min = 20, monate = { 11, 12 },
      teile = function(hb, c) return stallDazu(hb, c, { "WOOL" }) end },
    { kid = "Z22", revier = "beide", wer = "nachbar", klasse = "holzstall", min = 25, monate = { 12, 1, 2 },
      teile = function(hb)
          local trog = futterTeil(hb)
          if trog == nil or not hb.land or (hb.belegt ~= nil and hb.belegt.BAUM) or baeume(hb) < 3 then return nil end
          return { { art = "faellen", ziel = 3 }, trog }
      end },
    { kid = "Z23", revier = "beide", wer = "nachbar", klasse = "wiesestall", min = 25, monate = { 5, 6, 7, 8, 9 },
      teile = function(hb)
          local trog = futterTeil(hb)
          if trog == nil then return nil end
          local t = feldArbeit(hb, "mahd", "mahd", function(f) return f.gras end, hb.wiese, 0.6)
          if t == nil then return nil end
          return { t[1], trog }
      end },
    { kid = "Z24", revier = "beide", wer = "werkstatt", klasse = "putz", min = 25, monate = { 3, 4 },
      teile = function(hb)
          local kaputt, lack = fahrzeuge(hb)
          local trog = futterTeil(hb)
          if kaputt < 2 or lack < 1 or trog == nil then return nil end
          return { { art = "rep", ziel = 2 }, { art = "lack", ziel = 1 }, trog }
      end },
    { kid = "Z25", revier = "beide", wer = "pfarrer", klasse = "dank", min = 25, monate = { 9, 10 }, teile = dreiGaben },
    { kid = "Z26", revier = "beide", wer = "gemeinde", klasse = "fasching", min = 20, monate = { 1, 2 },
      teile = function(hb, c)
          local weich, werk = { "WOOL" }, {}
          for _, ware in ipairs(werkstubenWare(hb)) do
              weich[#weich + 1], werk[ware] = ware, true
          end
          return holzUnd(hb, c, weich, function(w) return werk[w] == true or erzeugt(hb, w) end)
      end },

    -- ------------------------------ besondere Zettel (c.euro = Warenwert insgesamt)
    { kid = "BF1", revier = "feld", wer = "schreiner", klasse = "holz", monate = alle(), bes = true,
      teile = function(hb, c)
          local t = {}
          for _, ware in ipairs(BR.mischen(HOLZWARE, c.farmId, c.monat, c.kid)) do
              if erzeugt(hb, ware) then
                  local s = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
                  t[1] = s ~= nil and lieferTeil(hb, c, ware, c.euro, s) or nil
                  if t[1] ~= nil then break end
              end
          end
          if #t == 0 then return nil end
          return t
      end },
    { kid = "BF2", revier = "feld", wer = "lagerhaus", klasse = "fuhre", monate = alle(), bes = true,
      teile = function(hb, c)
          local t = einLiefern(hb, c, FELDWARE, c.euro, function(w) return erzeugt(hb, w) end)
          if t ~= nil and (hb.bestand[t[1].ware] or 0) >= t[1].ziel / 2 then return t end
          return nil
      end },
    { kid = "BF3", revier = "feld", wer = "werkstatt", klasse = "werkstatt", monate = { 11, 12, 1, 2 }, bes = true,
      teile = function(hb, c)
          local kaputt, lack = fahrzeuge(hb)
          local min = c.min or 40
          local rep, neu = math.floor(min / 10 + 0.5), math.floor(min / 20 + 0.5)
          if kaputt < rep or lack < neu then return nil end
          return { { art = "rep", ziel = rep }, { art = "lack", ziel = neu }, { art = "tank", ziel = 20 * min } }
      end },
    { kid = "BT1", revier = "tiere", wer = "spinnerin", klasse = "wolle", monate = alle(), bes = true,
      teile = function(hb, c)
          if not erzeugt(hb, "WOOL") then return nil end
          local gewebt = werkstubenWare(hb)
          for _, ware in ipairs(BR.mischen(gewebt, c.farmId, c.monat, c.kid)) do
              local s1 = BR.stelle(hb, { "WOOL" }, c.farmId, c.monat, c.kid)
              local s2 = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
              if s1 ~= nil and s2 ~= nil and ware ~= "WOOL" then
                  local a = lieferTeil(hb, c, "WOOL", c.euro / 2, s1)
                  local b = lieferTeil(hb, c, ware, c.euro / 2, s2, true)
                  if a ~= nil and b ~= nil then return { a, b } end
              end
          end
          return nil
      end },
    -- BT2 haengt nicht mehr aus: zwei Fuhren Futter sind zu wenig Muehe fuer einen besonderen Zettel (Server-Test 27.12.2026)
    { kid = "BT2", revier = "tiere", wer = "nachbar", klasse = "trog", monate = {}, bes = true,
      teile = function(hb)
          local st = tierStaelle(hb)
          if #st < 2 then return nil end
          return { { art = "trog", ziel = trogZiel(st, 1.5) } }
      end },
    { kid = "BT3", revier = "tiere", wer = "wirt", klasse = "milch", monate = alle(), bes = true,
      teile = function(hb, c)
          local darf = function(w) return erzeugt(hb, w) end
          local t = einLiefern(hb, c, STALLWARE, c.euro, darf)
          if t ~= nil then return t end
          -- passt der Betrag nicht in eine Ware: zwei Waren je zur Haelfte
          local a = einLiefern(hb, c, STALLWARE, c.euro / 2, darf)
          if a == nil then return nil end
          local b = einLiefern(hb, c, STALLWARE, c.euro / 2, function(w) return w ~= a[1].ware and erzeugt(hb, w) end)
          if b == nil then return nil end
          return { a[1], b[1] }
      end },
    { kid = "BZ1", revier = "beide", wer = "gemeinde", klasse = "korb", monate = alle(), bes = true,
      teile = function(hb, c)
          local w = eigeneWaren(hb)
          if #w < 4 then return nil end
          local liste = BR.mischen(w, c.farmId, c.monat, c.kid)
          local a = korb(hb, c, { liste[1], liste[2] }, 2, c.euro / 4)
          local b = korb(hb, c, { liste[3], liste[4] }, 2, c.euro / 4)
          if a == nil or b == nil then return nil end
          return { a[1], a[2], b[1], b[2] }
      end },
    { kid = "BZ2", revier = "beide", wer = "wirt", klasse = "tisch", monate = alle(), bes = true,
      teile = function(hb, c) return feldUndStall(hb, c, c.euro / 2) end },
    { kid = "BF4", revier = "feld", wer = "foerster", klasse = "wald", monate = alle(), bes = true,
      teile = function(hb, c)
          if not hb.land then return nil end
          return { { art = "pflanz", ziel = math.floor((c.min or 40) * 0.8 + 0.5) } }
      end },
    { kid = "BF5", revier = "feld", wer = "lagerhaus", klasse = "boden", monate = alle(), bes = true,
      teile = function(hb, c)
          if not hat(hb, "grubber") or not hat(hb, "walze") then return nil end
          -- ein kleiner Acker macht den Zettel nicht billiger: dann haengt er nicht
          local ziel = zehntel(math.min(W.flaecheMax, (c.min or 40) / 12))
          if (hb.acker or 0) < ziel then return nil end
          return { { art = "flaeche", arbeit = "grubber", ziel = ziel }, { art = "flaeche", arbeit = "walze", ziel = ziel } }
      end },
    { kid = "BT4", revier = "tiere", wer = "tieraerztin", klasse = "zaun", monate = alle(), bes = true,
      teile = function() return nil end },
    { kid = "BT5", revier = "tiere", wer = "wirt", klasse = "ort", monate = alle(), bes = true,
      teile = function(hb, c)
          local s = platz(hb, c)
          if s == nil or #hb.fahrzeuge == 0 then return nil end
          local t = fuhreNachWert(hb, c, STALLWARE, c.euro, s, W.lieferAnteilBes)
          if t == nil then return nil end
          return { t }
      end },
    { kid = "BZ3", revier = "beide", wer = "gemeinde", klasse = "ort", monate = alle(), bes = true,
      teile = function(hb, c)
          local s = platz(hb, c)
          if s == nil or #hb.fahrzeuge == 0 then return nil end
          local a = fuhreNachWert(hb, c, HOLZFUHRE, c.euro / 2, s, W.lieferAnteilBes)
          local b = fuhreNachWert(hb, c, STALLWARE, c.euro / 2, s, W.lieferAnteilBes)
          if a == nil or b == nil then return nil end
          return { a, b }
      end },
    { kid = "BZ4", revier = "beide", wer = "foerster", klasse = "wald", monate = alle(), bes = true,
      teile = function(hb, c)
          local n = math.floor((c.min or 40) / 10 + 0.5)
          if not hb.land or baeume(hb) < n then return nil end
          return { { art = "faellen", ziel = n }, { art = "pflanz", ziel = 2 * n } }
      end },
}

-- die Bausteine der Voraussetzungen, auch fuer Zettel anderer Module (Teile wie im Katalog)
BR.bau = { liefer = lieferTeil, einLiefern = einLiefern, korb = korb, platz = platz, ortTeil = ortTeil,
    fuhreNachWert = fuhreNachWert, feldArbeit = feldArbeit, felderHa = felderHa, futterTeil = futterTeil,
    tierStaelle = tierStaelle, eigeneWaren = eigeneWaren, vorraetig = vorraetig, werkstubenWare = werkstubenWare,
    hergestellteWare = hergestellteWare, fahrzeuge = fahrzeuge, baeume = baeume, hat = hat, erzeugt = erzeugt,
    runde = runde, trogZiel = trogZiel, menge = menge, ladbar = ladbar }

BR.byKid = {}
for _, k in ipairs(BR.KATALOG) do BR.byKid[k.kid] = k end

local function enthaelt(t, v) for _, x in ipairs(t or {}) do if x == v then return true end end; return false end

-- passt der Zettel zu diesem Kalendermonat (nicht nur "geht das ganze Jahr")?
function BR.saison(k, kal)
    if enthaelt(k.mag, kal) then return true end
    return #k.monate < 12 and enthaelt(k.monate, kal)
end

-- wie oft hing die Zettelart in den elf Monaten davor?
function BR.oft(oft, kid, monat)
    local n = 0
    for _, m in ipairs((oft or {})[kid] or {}) do
        if m > monat - 12 and m < monat then n = n + 1 end
    end
    return n
end

function BR.merkeAushang(st, kid, monat)
    st.verlauf[kid] = monat
    local neu = { monat }
    for _, m in ipairs(st.oft[kid] or {}) do
        if m > monat - 12 and m ~= monat then neu[#neu + 1] = m end
    end
    st.oft[kid] = neu
end

-- Kandidaten eines Reviers bauen: fest sortiert, erster gewinnt
-- ctx = { farmId, monat, kal (1..12), f, hb, verlauf = { kid -> Monat }, klasse = { revier -> Klasse }, besonders = bool }
function BR.waehle(ctx, revier)
    local bes = ctx.besonders == true
    ctx.hb.belegt = ctx.belegt
    local function liste(pause, ersatz, gleich, nochmal)
        local out = {}
        -- die Suche zur Jahreszeit nimmt nicht gleich den Zettel vom Vormonat oder dieselbe Taetigkeit
        if ctx.nurSaison and not ctx.locker and (gleich or nochmal) then return out end
        for _, k in ipairs(BR.KATALOG) do
            local passt = (k.bes == true) == bes and (revier == nil or k.revier == revier)
            passt = passt and (enthaelt(k.monate, ctx.kal) or (ersatz and k.ersatz == true))
            if passt and ctx.nurSaison and not BR.saison(k, ctx.kal) then passt = false end
            -- feste Grenze, auch wenn der Platz dann leer bleibt
            if passt and BR.oft(ctx.oft, k.kid, ctx.monat) >= (k.oft or W.oftHoechstens) then passt = false end
            -- das letzte Mal eines Saisonzettels bleibt fuer einen Monat, in dem sonst nichts zur Jahreszeit passt
            if passt and ctx.sparen and #k.monate < 12 and BR.oft(ctx.oft, k.kid, ctx.monat) >= W.oftHoechstens - 1 then passt = false end
            if passt and not bes and not gleich and ctx.klasse[k.revier] == k.klasse then passt = false end
            if passt and not nochmal and ctx.verlauf[k.kid] == ctx.monat - 1 then passt = false end
            if passt and pause and ctx.verlauf[k.kid] ~= nil and ctx.monat - ctx.verlauf[k.kid] < W.pauseMonate then passt = false end
            if passt then out[#out + 1] = k end
        end
        return out
    end
    local function nimm(cands)
        local wert = {}
        for _, k in ipairs(cands) do
            local v = BR.streu("wahl", ctx.farmId, ctx.monat, k.kid)
            if enthaelt(k.mag, ctx.kal) then v = math.min(v, BR.streu("mag", ctx.farmId, ctx.monat, k.kid)) end
            wert[k.kid] = v
        end
        -- erst die seltener gehaengten, dann der feste Streuwert
        table.sort(cands, function(a, b)
            -- die Reserve erst, wenn kein anderer passt: sie muss fuer die duennen Monate reichen
            if (a.reserve == true) ~= (b.reserve == true) then return b.reserve == true end
            local na, nb = BR.oft(ctx.oft, a.kid, ctx.monat), BR.oft(ctx.oft, b.kid, ctx.monat)
            if na ~= nb then return na < nb end
            return wert[a.kid] < wert[b.kid]
        end)
        for _, k in ipairs(cands) do
            local c = { farmId = ctx.farmId, monat = ctx.monat, f = ctx.f, kid = k.kid, euro = ctx.euro, bes = k.bes,
                min = ctx.min, patenwald = ctx.patenwald, gemaeht = ctx.gemaeht }
            local ok, teile = pcall(k.teile, ctx.hb, c)
            if ok and teile ~= nil and #teile > 0 then return k, teile end
            if not ok then HW.warnOnce("brett:kid:" .. k.kid, "Zettel " .. k.kid .. ": " .. tostring(teile)) end
        end
        return nil
    end
    -- erst mit Pause, dann ohne ("ausser es bleibt sonst nichts"), dann die Ersatz-Zettel. Den Zettel vom
    -- letzten Monat gibt es erst wieder, wenn wirklich nichts anderes geht (lieber als ein leerer Platz)
    local k, teile = nimm(liste(true, false))
    if k == nil then k, teile = nimm(liste(false, false)) end
    if not bes then
        if k == nil then k, teile = nimm(liste(false, true)) end
        if k == nil then k, teile = nimm(liste(false, true, true)) end
    end
    if k == nil then k, teile = nimm(liste(false, false, false, true)) end
    if not bes then
        if k == nil then k, teile = nimm(liste(false, true, false, true)) end
        if k == nil then k, teile = nimm(liste(false, true, true, true)) end
    end
    return k, teile
end

-- Die drei Zettel eines Monats: revier -> { kat, teile }. Zuerst bekommt ein Revier einen Zettel zur Jahreszeit,
-- ohne Wiederholung aus dem Vormonat; erst wenn es den in keinem Revier gibt, wird gelockert gesucht.
function BR.dreiZettel(ctx, belege)
    local wahl = {}
    local function nimm(revier)
        local k, teile = BR.waehle(ctx, revier)
        if k ~= nil then
            wahl[revier] = { kat = k, teile = teile }
            belege(teile)
        end
        return k ~= nil
    end
    local da = false
    for _, locker in ipairs({ false, true }) do
        for _, revier in ipairs(BR.REVIERE) do
            if not da then
                ctx.nurSaison, ctx.locker = true, locker
                da = nimm(revier)
                ctx.nurSaison, ctx.locker = false, false
            end
        end
    end
    for _, revier in ipairs(BR.REVIERE) do
        if wahl[revier] == nil then
            ctx.sparen = true
            nimm(revier)
            ctx.sparen = false
        end
    end
    -- der gemeinsame Platz soll nicht leer bleiben: dafuer darf auch das aufgesparte Mal dran
    if wahl.beide == nil then nimm("beide") end
    return wahl
end
