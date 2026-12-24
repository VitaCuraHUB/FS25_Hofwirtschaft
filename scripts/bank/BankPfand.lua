-- FS25_Hofwirtschaft - Bank: Pfand und Insolvenz bei Startpaketen. Nur Server.
--   * Pfand: nach den Mahnungen (Stufe 4) holt die Bank je aktivem Monat mit Rueckstand auf einem Paketvertrag
--     eine Sache: erst eine nicht finanzierte Maschine (nie das letzte Zugfahrzeug), dann Land (nie gepachtet,
--     nie der Hofplatz, nie ein Feld mit eigenen Gebaeuden). Gebaeude und Tiere nimmt sie nicht.
--   * Ist nichts mehr zu holen: ein Monat Vorwarnung, dann Insolvenzverfahren. Alle Fahrzeuge gehen weg, der Hof
--     startet mit 25.000, von den Einnahmen ueber dem Freibetrag wird ein Anteil gepfaendet, nach 36 aktiven
--     Monaten (oder wenn alles bezahlt ist) ist man frei.
-- UNGETESTET im Spiel: alles hier (besonders Flaechen und Hofkredit).

local B = HWBank
local D = B.darlehen
local V = B.verzug

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end
local function regeln() return B.GRUENDER_REGELN end

function D.insolvent(st)
    local d = D.von(st)
    return d ~= nil and d.stand == "insolvent"
end

-- Rueckstand auf Paketvertraegen
function D.rueckstand(st)
    local s = 0
    for _, f in ipairs(st.fz or {}) do
        if (f.gr or 0) >= 1 then s = s + (f.rueck or 0) end
    end
    return s
end

-- ------------------------------------------------------------------ Land

-- Flaechen mit eigenen Gebaeuden
local function bebaut(farmId)
    local out = {}
    D.gebaeude(farmId, function(o)
        local id = o.farmlandId
        if id == nil and o.rootNode ~= nil then
            pcall(function()
                local x, _, z = getWorldTranslation(o.rootNode)
                id = g_farmlandManager:getFarmlandIdAtWorldPosition(x, z)
            end)
        end
        if id ~= nil then out[id] = true end
    end)
    return out
end

function D.pfandLand(farmId)
    local liste, pacht, voll = {}, D.pachtland(farmId), bebaut(farmId)
    pcall(function()
        for _, l in pairs(g_farmlandManager:getFarmlands()) do
            if g_farmlandManager:getFarmlandOwner(l.id) == farmId and not pacht[l.id] and not voll[l.id]
                and not l.defaultFarmProperty then
                local erloes = round((tonumber(l.price) or 0) * regeln().pfandAnrechnung / 100)
                if erloes > 0 then liste[#liste + 1] = { id = l.id, erloes = erloes, preis = tonumber(l.price) or 0 } end
            end
        end
    end)
    table.sort(liste, function(a, b)
        if a.erloes ~= b.erloes then return a.erloes < b.erloes end
        return a.id < b.id
    end)
    return liste
end

local function nimmLand(farmId, wahl)
    local frei = FarmlandManager ~= nil and FarmlandManager.NO_OWNER_FARM_ID or 0
    local ok = pcall(function() g_farmlandManager:setLandOwnership(wahl.id, frei) end)
    if not ok or g_farmlandManager:getFarmlandOwner(wahl.id) == farmId then return false end
    pcall(function()
        if FarmlandStateEvent ~= nil then g_server:broadcastEvent(FarmlandStateEvent.new(wahl.id, frei, wahl.preis)) end
    end)
    return true
end

-- ------------------------------------------------------------------ Pfand

local function maschinen(farmId, st)
    local out = {}
    for _, k in ipairs(V.kandidaten(farmId, st)) do
        if not HW.vehicles.inUse(k.v) then out[#out + 1] = k end
    end
    return out
end

-- kleinste Sache, die die Luecke deckt, sonst die groesste
local function passende(liste, luecke)
    for _, k in ipairs(liste) do
        if k.erloes >= luecke then return k end
    end
    return liste[#liste]
end

-- der Erloes geht zuerst auf die Paketvertraege mit Rueckstand, dann auf deren Rest; Ueberschuss bleibt am Konto
local function verrechne(farmId, st, erloes)
    HW.money.book(farmId, erloes, "bank_fz_erloes")
    for durchgang = 1, 2 do
        for i = #(st.fz or {}), 1, -1 do
            local f = st.fz[i]
            if (f.gr or 0) >= 1 then
                local betrag = math.min(erloes, durchgang == 1 and (f.rueck or 0) or f.rest)
                if betrag > 0 then erloes = erloes - V.bezahle(farmId, f, betrag) end
                if f.rest <= 0 then B.finanz.schliessen(farmId, st, i, "durch Pfand bezahlt", false) end
            end
        end
    end
end

-- true = geholt
function D.pfaende(farmId, st)
    local luecke = D.rueckstand(st)
    local k = passende(maschinen(farmId, st), luecke)
    local name, erloes = nil, nil
    if k ~= nil then
        local _, n = HW.vehicles.identify(k.v)
        HW.vehicles.freimachen(k.v)
        if not HW.vehicles.remove(k.v) then return false end
        name, erloes = tostring(n), k.erloes
    else
        local l = passende(D.pfandLand(farmId), luecke)
        if l == nil or not nimmLand(farmId, l) then return false end
        name, erloes = { key = "hw_bank_gr_flaeche", tostring(l.id) }, l.erloes
    end
    verrechne(farmId, st, erloes)
    HW.log(B.ID, string.format("Hof %d: Pfand: %s geholt, %d angerechnet", farmId,
        k ~= nil and name or ("Flaeche " .. name[1]), erloes))
    V.melde(farmId, st, { key = "hw_bank_gr_post_pfand", name, { geld = erloes } }, "hw_bank_gr_s_pfand")
    return true
end

-- Monatswechsel, nach der Mahnleiter
function D.pfandMonat(farmId, st, monat, aktiv)
    local d = D.von(st)
    if d == nil or d.stand == "insolvent" or d.stand == "befreit" then return end
    if not aktiv or V.stufe(st) < 4 or D.rueckstand(st) <= 0 then
        if D.rueckstand(st) <= 0 then d.pleite = nil end
        return
    end
    if D.pfaende(farmId, st) then
        d.pleite = nil
        V.pruefeFrei(farmId, st)
        return
    end
    if #V.kandidaten(farmId, st) > 0 then return end      -- nur gerade in Benutzung
    if d.pleite == nil then
        d.pleite = monat
        B.post.brief(farmId, st, { key = "hw_bank_gr_post_pleite_bald" })
        HW.notify(farmId, "fenster", "hw_bank_gr_post_pleite_bald")
    elseif monat > d.pleite then
        D.insolvenz(farmId, st, d)
    end
end

-- ------------------------------------------------------------------ Insolvenz

-- BankCredit-Kredite abloesen: erst den Betrag aufs Konto, dann zurueckzahlen - die Schuld wandert ins Verfahren
local function hofkrediteEnden(farmId)
    local summe = 0
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil or mgr.loanService == nil then return 0 end
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        local rest = round(loan.restAmount or 0)
        if not loan.paidOff and rest > 0 then
            HW.money.book(farmId, rest, "bank_fz_auszahlung")
            local vorher = g_currentMission.bankSettings ~= nil and g_currentMission.bankSettings.earlyRepaymentPenalty
            if vorher then g_currentMission.bankSettings.earlyRepaymentPenalty = 0 end
            local ok, err = pcall(function()
                if loan.type == 3 then
                    mgr.loanService:repayRevolving(loan, rest)
                    mgr.loanService:closeRevolving(loan)
                else
                    mgr.loanService:earlyRepayment(loan, rest)
                end
            end)
            if vorher then g_currentMission.bankSettings.earlyRepaymentPenalty = vorher end
            if ok then
                summe = summe + rest
            else
                HW.money.book(farmId, -rest, "bank_fz_tilgung")
                HW.log(B.ID, string.format("Hof %d: Insolvenz: Hofkredit %s bleibt stehen: %s", farmId, tostring(loan.id), tostring(err)))
            end
        end
    end
    return summe
end

function D.insolvenz(farmId, st, d)
    local eigene = {}
    for _, v in pairs(g_currentMission.vehicleSystem.vehicles or {}) do
        if v.ownerFarmId == farmId and HW.vehicles.verwertbar(v) then
            if HW.vehicles.inUse(v) then return false end       -- naechsten Monat noch einmal
            eigene[#eigene + 1] = v
        end
    end
    local schuld, erloes = 0, 0
    for _, f in ipairs(st.fz or {}) do schuld = schuld + f.rest end
    for _, v in ipairs(eigene) do
        local wert = round(HW.vehicles.valueOf(v) * regeln().pfandAnrechnung / 100)
        HW.vehicles.freimachen(v)
        if HW.vehicles.remove(v) then erloes = erloes + wert end
    end
    schuld = schuld + hofkrediteEnden(farmId)
    pcall(V.ausFestgeld, farmId, st, schuld)
    -- der Hof startet mit genau dem Neuanfangsgeld: was darueber liegt, geht an die Schuld, ein Minus kommt dazu
    local start, konto = D.euro(regeln().neuanfangGeld), round(B.kontostand(farmId))
    if konto ~= start then
        HW.money.book(farmId, start - konto, start > konto and "bank_fz_auszahlung" or "bank_fz_tilgung")
    end
    schuld = schuld - erloes - math.max(0, konto - start) + math.max(0, -konto)
    schuld = math.max(0, round(schuld))
    for i = #(st.fz or {}), 1, -1 do B.finanz.schliessen(farmId, st, i, "ins Insolvenzverfahren", false) end
    st.dispo.bewilligt, st.dispo.rahmen, st.dispo.neu = false, 0, nil
    st.mahn.stufe, st.mahn.still = 0, false
    d.stand, d.pleite, d.pm = "insolvent", nil, {}
    d.ins = { schuld = schuld, bezahlt = 0, monate = 0, ein = 0 }
    B.akte.paketEintrag(farmId, st, regeln().neuanfangAkte)
    HW.log(B.ID, string.format("Hof %d: Insolvenzverfahren, Schuld %d, %d Fahrzeuge verwertet (%d)", farmId, schuld, #eigene, erloes))
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_insolvenz", { geld = schuld }, { geld = start }, regeln().insolvenzMonate })
    HW.notify(farmId, "fenster", "hw_bank_gr_insolvent")
    D.meldeAlle(farmId, false)
    if schuld <= 0 then D.befreie(farmId, st, d) end
    return true
end

function D.befreie(farmId, st, d)
    local erlassen = math.max(0, d.ins.schuld - d.ins.bezahlt)
    d.stand = "befreit"
    B.akte.paketEintrag(farmId, st, regeln().neuanfangAkte)
    HW.log(B.ID, string.format("Hof %d: Restschuldbefreiung, %d erlassen", farmId, erlassen))
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_befreit", { geld = d.ins.bezahlt }, { geld = erlassen } })
    HW.notify(farmId, "fenster", "hw_bank_gr_befreit")
end

-- Monatswechsel im Verfahren: Anteil der Einnahmen ueber dem Freibetrag
function D.insolvenzMonat(farmId, st, d, aktiv)
    local x = d.ins
    local frei = D.euro(regeln().insolvenzFreibetrag)
    local betrag = math.floor(math.max(0, x.ein - frei) * regeln().insolvenzAnteil / 100)
    betrag = math.min(betrag, x.schuld - x.bezahlt, math.max(0, round(B.kontostand(farmId))))
    x.ein = 0
    if betrag > 0 then
        HW.money.book(farmId, -betrag, "bank_fz_tilgung")
        x.bezahlt = x.bezahlt + betrag
        HW.sammel(farmId, "hw_bank_gr_s_gepfaendet", { geld = betrag })
    end
    if aktiv then x.monate = x.monate + 1 end
    if x.bezahlt >= x.schuld or x.monate >= regeln().insolvenzMonate then D.befreie(farmId, st, d) end
end
