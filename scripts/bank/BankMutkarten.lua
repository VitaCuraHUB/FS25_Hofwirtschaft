-- FS25_Hofwirtschaft - Bank: die Mutkarte ("Willst du noch einen draufsetzen?"). Freiwillig, eine je Vertrag.
-- Geschafft: zusaetzlich Schuld gestrichen. Gebrochen: kleine Strafe in Raten. Der Hauptvertrag bleibt davon
-- unberuehrt. Abgerechnet wird am Vertragsende. Auftragsbuch (FS25_Auftragsketten) wird nur gelesen.
--   d.mutkarte = { id, wert, verpasst, bonus, strafe, raten, s = "offen" | "ok" | "gebrochen" }
--   d.mut = { done, missed, lose, winter, sonder, alt = { [fahrzeug] = Betriebszeit beim Kauf },
--            acker = { [Feldfrucht] = verkaufte Liter } }
-- Spieltests: Pruefbefehle 137 bis 175, 495 bis 622, 649 bis 659 und 701 bis 710 (Dedicated Server und Bild); mit echtem zweiten PC noch offen.

local B = HWBank
local D = B.darlehen

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local AB = "FS25_Auftragsketten"
local function auftragsbuch() return HW.access.env(AB, "Auftragsketten") end

local function karte(id)
    for _, k in ipairs(B.MUTKARTEN.karten) do
        if k.id == id then return k end
    end
    return nil
end

local function zaehler(d)
    d.mut = d.mut or {}
    local m = d.mut
    for _, n in ipairs({ "done", "missed", "lose", "winter", "sonder" }) do m[n] = m[n] or 0 end
    m.alt = m.alt or {}
    m.acker = m.acker or {}
    return m
end

local VOM_BUCH = { ehrenwort = true, stammkunde = true, losglueck = true }

-- ohne Auftragsbuch sind dessen Karten nicht waehlbar
function D.mutVerfuegbar(id)
    if not VOM_BUCH[id] then return true end
    local AK = auftragsbuch()
    if type(AK) ~= "table" or type(AK.book) ~= "table" then return false end
    if id == "stammkunde" then return type(AK.getRepLevel) == "function" and type(AK.book.rep) == "table" end
    return type(AK.closeContract) == "function"
end

function D.mutKarten()
    local out = {}
    for _, k in ipairs(B.MUTKARTEN.karten) do
        if D.mutVerfuegbar(k.id) then out[#out + 1] = k end
    end
    return out
end

-- die gewaehlte Karte als Teil des Vertrags; groesse = Paket-Kennung, betrag = Darlehen. nil = nicht waehlbar
function D.mutNeu(id, groesse, betrag)
    local k = karte(id)
    if k == nil or k[groesse] == nil or not D.mutVerfuegbar(id) then return nil end
    local wert = k[groesse]
    if id == "winterfest" then wert = D.euro(wert) end
    if id == "schuldenbremse" then wert = round(betrag * wert / 100) end
    return { id = id, wert = wert, verpasst = k.verpasst ~= nil and k.verpasst[groesse] or nil,
        bonus = D.euro(B.MUTKARTEN.belohnung[groesse]), strafe = D.euro(B.MUTKARTEN.strafe[groesse]),
        raten = B.MUTKARTEN.raten, s = "offen" }
end

local function mitKarte(farmId)
    local st = B.farms[farmId]
    local d = D.von(st)
    if D.laeuft(d) and d.mutkarte ~= nil and d.mutkarte.s == "offen" then return d end
    return nil
end

-- ------------------------------------------------------------------ Zaehlen

-- S: Auftragsbuch hat einen Vertrag geschlossen (Haken auf AK.closeContract)
function D.mutVertrag(c, state)
    if type(c) ~= "table" or c.kind == "toll" then return end
    local hoefe = {}
    if c.shared then
        for _, party in ipairs(c.parties or {}) do hoefe[#hoefe + 1] = party.farmId end
    else
        hoefe[1] = c.farmId
    end
    for _, farmId in ipairs(hoefe) do
        local d = mitKarte(farmId)
        if d ~= nil then
            local m = zaehler(d)
            if c.kind == "lot" then
                if state == "done" then m.lose = m.lose + 1 end
            elseif state == "done" then
                m.done = m.done + 1
            elseif state == "missed" then
                m.missed = m.missed + 1
            end
        end
    end
end

-- S: je aktivem Monat: Einnahmen im Winter (Dezember bis Februar) des letzten Vertragsjahrs, ohne Ernte
function D.mutBuchen(d, monat)
    if d.mutkarte == nil or d.mutkarte.id ~= "winterfest" then return end
    local nach = 0
    for _, e in ipairs(d.et) do
        if e.id == "stichtag" then nach = e.nach end
    end
    local kal = HW.monthOfYear(monat - 1)              -- der abgelaufene Kalendermonat; 1 = Januar
    if not (kal == 12 or kal <= 2) or d.aktiv <= nach - 12 then return end
    local ohneErnte = {}
    for quelle, wert in pairs(d.pm) do
        if quelle ~= "ernte" then ohneErnte[quelle] = { wert } end
    end
    local m = zaehler(d)
    m.winter = m.winter + D.einnahmen({ q = ohneErnte })
end

-- S: zusaetzlich zur Rate getilgt
function D.mutSonder(farmId, betrag)
    local d = mitKarte(farmId)
    if d ~= nil and betrag > 0 then
        local m = zaehler(d)
        m.sonder = m.sonder + round(betrag)
    end
end

-- S: Verkauf an einer Stelle: je Feldfrucht mitzaehlen (zugekaufte Ware lohnt nicht, der Einkauf ist teurer als der Verkauf)
function D.mutErnte(farmId, liter, fillType)
    local d = mitKarte(farmId)
    if d == nil or d.mutkarte.id ~= "bunterAcker" or (tonumber(liter) or 0) <= 0 then return end
    if g_fruitTypeManager:getFruitTypeIndexByFillTypeIndex(fillType) == nil then return end
    local name = g_fillTypeManager:getFillTypeNameByIndex(fillType)
    local acker = zaehler(d).acker
    acker[name] = math.floor(((acker[name] or 0) + liter) * 10 + 0.5) / 10
end

-- S: ein nach der Unterschrift gebraucht gekauftes, altes Fahrzeug merken
function D.mutKauf(farmId, vehicle, uid)
    local d = mitKarte(farmId)
    if d == nil or d.mutkarte.id ~= "alterFreund" then return end
    local k = karte("alterFreund")
    if (tonumber(vehicle.age) or 0) >= (k.alter or 60) then
        zaehler(d).alt[tostring(uid)] = tonumber(vehicle.operatingTime) or 0
    end
end

-- ------------------------------------------------------------------ Stand und Abrechnung

local function ist(farmId, d)
    local k, m = d.mutkarte, zaehler(d)
    if k.id == "ehrenwort" then return m.done end
    if k.id == "losglueck" then return m.lose end
    if k.id == "winterfest" then return m.winter end
    if k.id == "schuldenbremse" then return m.sonder end
    if k.id == "stammkunde" then
        local n = 0
        pcall(function()
            local AK = auftragsbuch()
            for _, punkte in pairs(AK.book.rep[farmId] or {}) do
                if AK.getRepLevel(punkte) >= 3 then n = n + 1 end
            end
        end)
        return n
    end
    if k.id == "bunterAcker" then
        local n, mindest = 0, karte("bunterAcker").liter or 10000
        for _, liter in pairs(m.acker) do
            if liter >= mindest then n = n + 1 end
        end
        return n
    end
    if k.id == "alterFreund" then
        local best = 0
        for uid, start in pairs(m.alt) do
            local v = HW.vehicles.find(farmId, uid)
            if v ~= nil then best = math.max(best, ((tonumber(v.operatingTime) or start) - start) / 3600000) end
        end
        return math.floor(best * 10) / 10
    end
    return 0
end

-- Ist-Wert und ob die Karte so erfuellt waere
function D.mutStand(farmId, d)
    local k = d.mutkarte
    local x = ist(farmId, d)
    local ok = x >= k.wert
    if k.id == "ehrenwort" then ok = ok and zaehler(d).missed <= (k.verpasst or 0) end
    return x, ok
end

local function gebrochen(farmId, st, d)
    local k = d.mutkarte
    k.s = "gebrochen"
    D.FOLGEN.strafe(farmId, st, d, nil, { betrag = k.strafe, raten = k.raten })
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_mut_nein", "hw_bank_gr_mut_" .. k.id })
end

function D.mutAbrechnen(farmId, st, d)
    local k = d.mutkarte
    if k == nil or k.s ~= "offen" then return end
    local _, ok = D.mutStand(farmId, d)
    if ok then
        k.s = "ok"
        D.FOLGEN.schuldErlass(farmId, st, d, (D.vertrag(st, d.fz)), { betrag = k.bonus })
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_mut_ja", "hw_bank_gr_mut_" .. k.id, { geld = k.bonus } })
    else
        gebrochen(farmId, st, d)
    end
    HW.log(B.ID, string.format("Hof %d: Mutkarte %s: %s", farmId, k.id, k.s))
end

-- S: vorzeitig ausgestiegen: die Zusage ist gebrochen
function D.mutBrechen(farmId, st, d)
    if d.mutkarte ~= nil and d.mutkarte.s == "offen" then gebrochen(farmId, st, d) end
end

-- ------------------------------------------------------------------ Haken ins Auftragsbuch

-- S: liefert true, wenn die Haken sitzen; ohne Auftragsbuch passiert nichts
function D.hakenAuftragsbuch()
    local AK = auftragsbuch()
    if type(AK) ~= "table" then return false end
    if type(AK.closeContract) == "function" then
        HW.hooks.wrap(AK, "closeContract", B.ID, function(orig, c, state, ...)
            local offen = type(c) == "table" and c.state == "active"
            local r = orig(c, state, ...)
            if offen and HW.isServer() and c.state == state then pcall(D.mutVertrag, c, state) end
            return r
        end, { label = "AK.closeContract" })
    end
    -- der Lohn einer Kartenfabrik kommt wie ein Auftrag aufs Konto; gleich danach meldet das Auftragsbuch ihn so
    if type(AK.notifyFarm) == "function" then
        HW.hooks.wrap(AK, "notifyFarm", B.ID, function(orig, farmId, key, ...)
            if key == "akb_farm_tollPaid" and HW.isServer() then
                local args = { ... }
                pcall(D.lohnfabrik, farmId, tonumber((string.gsub(tostring(args[4]), "[^%d]", ""))))
            end
            return orig(farmId, key, ...)
        end, { label = "AK.notifyFarm" })
    end
    return true
end
