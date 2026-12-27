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

function BR.deckel(umsatz)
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
            local max, zahl = 0, 0
            for _, x in ipairs(hb.stationen) do
                if (x.preise[ware] or 0) > 0 then zahl = zahl + 1; max = math.max(max, x.preise[ware]) end
            end
            if zahl < 2 or s.preise[ware] >= max then beste = true end
        end
        if not beste then erlaubt[#erlaubt + 1] = s end
    end
    if #erlaubt == 0 then return nil end
    table.sort(erlaubt, function(a, b) return a.id < b.id end)
    return erlaubt[BR.streu("stelle", ...) % #erlaubt + 1]
end

local function liter(hb, stelle, ware, euro)
    local l = euro / stelle.preise[ware]
    return math.max(W.warenMin, runde(l, 100))
end

local function lieferTeil(hb, ware, euro, stelle, braucht)
    return { art = "liefer", ware = ware, ziel = liter(hb, stelle, ware, euro), station = stelle.id, sname = stelle.name,
        x = stelle.x, z = stelle.z, braucht = braucht }
end

-- eine einzelne Lieferung aus der ersten passenden Ware
local function einLiefern(hb, c, waren, euro, pruef)
    for _, ware in ipairs(BR.mischen(waren, c.farmId, c.monat, c.kid)) do
        if pruef(ware) then
            local s = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
            if s ~= nil then return { lieferTeil(hb, ware, euro, s) } end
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
                for _, ware in ipairs(wahl) do teile[#teile + 1] = lieferTeil(hb, ware, euro, s) end
                return teile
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
    if s ~= nil then return { lieferTeil(hb, a, euroJe, s), lieferTeil(hb, b, euroJe, s) } end
    local sa = BR.stelle(hb, { a }, c.farmId, c.monat, c.kid)
    local sb = BR.stelle(hb, { b }, c.farmId, c.monat, c.kid)
    if sa == nil or sb == nil then return nil end
    return { lieferTeil(hb, a, euroJe, sa), lieferTeil(hb, b, euroJe, sb) }
end

-- Betriebsrezepte, deren Eingang Stallware ist: ware -> true
local function werkstubenWare(hb)
    local out = {}
    for _, b in ipairs(hb.betriebe) do
        for _, line in ipairs(b.linien) do
            local stall = false
            for _, inp in ipairs(line.inputs) do if BR.istStallware[inp] then stall = true end end
            if stall then for _, o in ipairs(line.outputs) do out[#out + 1] = o end end
        end
    end
    return out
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
    { kid = "T03", revier = "tiere", wer = "nachbar", klasse = "trog", min = 15, monate = { 12, 1, 2, 7, 8 },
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
              if s ~= nil then return { lieferTeil(hb, ware, W.warenwert * c.f, s, true) } end
          end
          return nil
      end },
    { kid = "T07", revier = "tiere", wer = "tieraerztin", klasse = "jung", min = 15, monate = { 2, 3 },
      teile = function(hb)
          local st, zucht = tierStaelle(hb), false
          for _, s in ipairs(st) do if s.tiere >= 2 and s.frei >= 1 then zucht = true end end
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
    { kid = "Z03", revier = "beide", wer = "dorfladen", klasse = "neu", min = 30, monate = alle(),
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
          return { { art = "herstellen", ware = BR.mischen(neu, c.farmId, c.monat, c.kid)[1], ziel = W.herstellenNeu } }
      end },

    -- ------------------------------ besondere Zettel (c.euro = Warenwert insgesamt)
    { kid = "BF1", revier = "feld", wer = "schreiner", klasse = "holz", monate = alle(), bes = true,
      teile = function(hb, c)
          local t = {}
          for _, ware in ipairs(BR.mischen(HOLZWARE, c.farmId, c.monat, c.kid)) do
              if erzeugt(hb, ware) then
                  local s = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
                  if s ~= nil then t[#t + 1] = lieferTeil(hb, ware, c.euro, s) break end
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
      teile = function(hb)
          local kaputt, lack = fahrzeuge(hb)
          if kaputt < 5 or lack < 2 then return nil end
          return { { art = "rep", ziel = 5 }, { art = "lack", ziel = 2 }, { art = "tank", ziel = 1000 } }
      end },
    { kid = "BT1", revier = "tiere", wer = "spinnerin", klasse = "wolle", monate = alle(), bes = true,
      teile = function(hb, c)
          if not erzeugt(hb, "WOOL") then return nil end
          local gewebt = werkstubenWare(hb)
          for _, ware in ipairs(BR.mischen(gewebt, c.farmId, c.monat, c.kid)) do
              local s1 = BR.stelle(hb, { "WOOL" }, c.farmId, c.monat, c.kid)
              local s2 = BR.stelle(hb, { ware }, c.farmId, c.monat, c.kid)
              if s1 ~= nil and s2 ~= nil and ware ~= "WOOL" then
                  return { lieferTeil(hb, "WOOL", c.euro / 2, s1), lieferTeil(hb, ware, c.euro / 2, s2, true) }
              end
          end
          return nil
      end },
    { kid = "BT2", revier = "tiere", wer = "nachbar", klasse = "trog", monate = alle(), bes = true,
      teile = function(hb)
          local st = tierStaelle(hb)
          if #st < 2 then return nil end
          return { { art = "trog", ziel = trogZiel(st, 1.5) } }
      end },
    { kid = "BT3", revier = "tiere", wer = "wirt", klasse = "milch", monate = alle(), bes = true,
      teile = function(hb, c) return einLiefern(hb, c, STALLWARE, c.euro, function(w) return erzeugt(hb, w) end) end },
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
}

BR.byKid = {}
for _, k in ipairs(BR.KATALOG) do BR.byKid[k.kid] = k end

local function enthaelt(t, v) for _, x in ipairs(t or {}) do if x == v then return true end end; return false end

-- Kandidaten eines Reviers bauen: fest sortiert, erster gewinnt
-- ctx = { farmId, monat, kal (1..12), f, hb, verlauf = { kid -> Monat }, klasse = { revier -> Klasse }, besonders = bool }
function BR.waehle(ctx, revier)
    local bes = ctx.besonders == true
    local function liste(pause, ersatz, gleich)
        local out = {}
        for _, k in ipairs(BR.KATALOG) do
            local passt = (k.bes == true) == bes and (revier == nil or k.revier == revier)
            passt = passt and (enthaelt(k.monate, ctx.kal) or (ersatz and k.ersatz == true))
            if passt and not bes and not gleich and ctx.klasse[k.revier] == k.klasse then passt = false end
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
        table.sort(cands, function(a, b) return wert[a.kid] < wert[b.kid] end)
        for _, k in ipairs(cands) do
            local c = { farmId = ctx.farmId, monat = ctx.monat, f = ctx.f, kid = k.kid, euro = ctx.euro }
            local ok, teile = pcall(k.teile, ctx.hb, c)
            if ok and teile ~= nil and #teile > 0 then return k, teile end
            if not ok then HW.warnOnce("brett:kid:" .. k.kid, "Zettel " .. k.kid .. ": " .. tostring(teile)) end
        end
        return nil
    end
    -- erst mit Pause, dann ohne ("ausser es bleibt sonst nichts"), zuletzt die Ersatz-Zettel
    local k, teile = nimm(liste(true, false))
    if k == nil then k, teile = nimm(liste(false, false)) end
    if k == nil and not bes then k, teile = nimm(liste(false, true)) end
    -- sonst lieber dieselbe Taetigkeit noch einmal als ein leerer Platz
    if k == nil and not bes then k, teile = nimm(liste(false, true, true)) end
    return k, teile
end
