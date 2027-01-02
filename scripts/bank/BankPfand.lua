-- FS25_Hofwirtschaft - Bank: Pfand und Insolvenz bei Startpaketen. Nur Server.
--   * Pfand: nach den Mahnungen (Stufe 4) holt die Bank je aktivem Monat mit Rueckstand auf einem Paketvertrag
--     eine Sache: erst eine nicht finanzierte Maschine (nie das letzte Zugfahrzeug), dann Land (nie gepachtet,
--     nie der Hofplatz, nie ein Feld mit eigenen Gebaeuden). Gebaeude und Tiere nimmt sie nicht.
--   * Ist nichts mehr zu holen: ein Monat Vorwarnung, dann Insolvenzverfahren. Verwertet wird alles ausser dem
--     Hofplatz (Fahrzeuge, Tiere, Gebaeude, Land, Silo-Inhalt, Paletten), der Hof startet mit 25.000.
--     Jahreskonto: je 12 aktive Monate geht alles ueber dem Freibetrag an die Bank (Einnahmen minus Zukauf und
--     Tierkauf); was nicht eingezogen werden konnte, bleibt offen. Nach 36 aktiven Monaten (und bezahltem Rest
--     der Jahreskonten) ist man frei. Die offene Summe bleibt beim Spieler, auch wenn der Hof geloescht wird.
--   * Hof geloescht: dasselbe gilt fuer jede offene Schuld (Hofkredit, Finanzierungen, Ratenplaene) und eine frische
--     Kuendigung - siehe unten.
-- UNGETESTET im Spiel: alles hier (besonders Flaechen, Gebaeude, Tiere, Silos und Hofkredit).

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
        -- eine Maschine waere da, sie ist nur gerade in Benutzung: das Land bleibt, naechsten Monat wieder
        if #V.kandidaten(farmId, st) > 0 then return false end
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
    aktiv = V.hart(st, aktiv)       -- wie die Mahnleiter: geholt wird erst, wenn wieder jemand da war (oder nach 12 Monaten)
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

-- Ware im Lager zum Ankaufspreis (je Liter Grundpreis); das Lager ist danach leer
local function wareWert(art, liter)
    local preis = 0
    pcall(function() preis = tonumber(g_fillTypeManager:getFillTypeByIndex(art).pricePerLiter) or 0 end)
    return liter * preis
end

local function leereLager(o)
    local lager, schon, summe = {}, {}, 0
    local function nimm(s)
        if type(s) == "table" and not schon[s] then
            schon[s] = true
            lager[#lager + 1] = s
        end
    end
    for _, s in pairs((o.spec_silo ~= nil and o.spec_silo.storages) or {}) do nimm(s) end
    if o.spec_husbandry ~= nil then nimm(o.spec_husbandry.storage) end
    if o.spec_productionPoint ~= nil and o.spec_productionPoint.productionPoint ~= nil then
        nimm(o.spec_productionPoint.productionPoint.storage)
    end
    for _, s in ipairs(lager) do
        local arten = {}
        for art, liter in pairs(s.fillLevels or {}) do
            if type(liter) == "number" and liter > 0 then arten[art] = liter end
        end
        for art, liter in pairs(arten) do
            if pcall(function() s:setFillLevel(0, art) end) then summe = summe + wareWert(art, liter) end
        end
    end
    return summe
end

-- Tiere eines Stalls verkaufen (nur was danach wirklich weg ist, wird angerechnet)
local function leereStall(o)
    local summe = 0
    pcall(function()
        local system = o.spec_husbandryAnimals.clusterSystem
        local weg = {}
        for _, c in pairs(o:getClusters()) do
            weg[#weg + 1] = c
            summe = summe + (tonumber(c:getSellPrice()) or 0) * (tonumber(c.numAnimals) or 0)
        end
        for _, c in ipairs(weg) do system:addPendingRemoveCluster(c) end
        system:updateNow()
        if (o:getNumOfAnimals() or 0) > 0 then summe = 0 end
    end)
    return summe
end

local function aufHofplatz(o)
    local id = o.farmlandId
    if id == nil and o.rootNode ~= nil then
        pcall(function()
            local x, _, z = getWorldTranslation(o.rootNode)
            id = g_farmlandManager:getFarmlandIdAtWorldPosition(x, z)
        end)
    end
    local l = id ~= nil and g_farmlandManager:getFarmlandById(id) or nil
    return l ~= nil and l.defaultFarmProperty == true
end

-- alles verwerten: Fahrzeuge und Paletten, Tiere, Silo-Inhalt, Gebaeude und Land (der Hofplatz bleibt).
-- Liefert den Erloes fuer die Bank.
local function verwerteAlles(farmId, fahrzeuge, paletten)
    local anteil = regeln().pfandAnrechnung / 100
    local erloes = 0
    for _, v in ipairs(fahrzeuge) do
        local wert = HW.vehicles.valueOf(v) * anteil
        HW.vehicles.freimachen(v)
        if HW.vehicles.remove(v) then erloes = erloes + wert end
    end
    for _, v in ipairs(paletten) do
        local wert = 0
        pcall(function()
            for i, unit in pairs(v.spec_fillUnit.fillUnits) do
                wert = wert + wareWert(v:getFillUnitFillType(i), v:getFillUnitFillLevel(i))
            end
        end)
        if HW.vehicles.remove(v) then erloes = erloes + wert end
    end
    local gebaeude = {}
    D.gebaeude(farmId, function(o) gebaeude[#gebaeude + 1] = o end)
    for _, o in ipairs(gebaeude) do
        if o.spec_husbandryAnimals ~= nil then erloes = erloes + leereStall(o) end
        erloes = erloes + leereLager(o)
        if not aufHofplatz(o) then
            local wert = 0
            pcall(function() wert = (tonumber(o:getSellPrice()) or 0) * anteil end)
            if pcall(function() o:delete() end) then erloes = erloes + wert end
        end
    end
    local pacht, flaechen = D.pachtland(farmId), {}
    pcall(function()
        for _, l in pairs(g_farmlandManager:getFarmlands()) do
            if g_farmlandManager:getFarmlandOwner(l.id) == farmId and not pacht[l.id] and not l.defaultFarmProperty then
                flaechen[#flaechen + 1] = { id = l.id, preis = tonumber(l.price) or 0 }
            end
        end
    end)
    for _, l in ipairs(flaechen) do
        if nimmLand(farmId, l) then erloes = erloes + l.preis * anteil end
    end
    return round(erloes)
end

function D.insolvenz(farmId, st, d)
    local eigene, paletten = {}, {}
    for _, v in pairs(g_currentMission.vehicleSystem.vehicles or {}) do
        if v.ownerFarmId == farmId then
            local palette = false
            pcall(function() palette = HW.vehicles.istPalette(v) == true end)
            if palette then
                -- Ware aus einem laufenden Auftrag gehoert dem Hof nicht
                if VehiclePropertyState == nil or v.propertyState == nil or v.propertyState == VehiclePropertyState.OWNED then
                    paletten[#paletten + 1] = v
                end
            elseif HW.vehicles.verwertbar(v) then
                if HW.vehicles.inUse(v) then return false end       -- naechsten Monat noch einmal
                eigene[#eigene + 1] = v
            end
        end
    end
    D.mutBrechen(farmId, st, d)
    local schuld = 0
    for _, f in ipairs(st.fz or {}) do schuld = schuld + f.rest end
    local erloes = verwerteAlles(farmId, eigene, paletten)
    schuld = schuld + hofkrediteEnden(farmId)
    -- auch das ganze Festgeld wird verwertet (aufs Konto; was ueber dem Neuanfangsgeld liegt, geht an die Schuld)
    for i = #(st.festgeld or {}), 1, -1 do
        local fg = st.festgeld[i]
        if HW.money.book(farmId, fg.betrag, "bank_festgeld") == fg.betrag then
            table.remove(st.festgeld, i)
            HW.log(B.ID, string.format("Hof %d: Insolvenz: Festgeld %d (%d) aufgeloest", farmId, fg.id, fg.betrag))
        end
    end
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
    D.beginneVerfahren(d, schuld)
    B.akte.paketEintrag(farmId, st, regeln().neuanfangAkte)
    HW.log(B.ID, string.format("Hof %d: Insolvenzverfahren, Schuld %d, %d Fahrzeuge, verwertet fuer %d", farmId, schuld, #eigene, erloes))
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_insolvenz", { geld = schuld }, { geld = start }, regeln().insolvenzMonate })
    HW.notify(farmId, "fenster", "hw_bank_gr_insolvent")
    D.meldeAlle(farmId, false)
    if schuld <= 0 then D.befreie(farmId, st, d) end
    return true
end

-- jahr = Einnahmen des laufenden Verfahrensjahrs, offen = festgestellt, aber noch nicht eingezogen
function D.beginneVerfahren(d, schuld)
    d.stand, d.pleite, d.pm = "insolvent", nil, {}
    d.ins = { schuld = schuld, bezahlt = 0, monate = 0, ein = 0, aus = 0, jahr = 0, offen = 0 }
end

function D.befreie(farmId, st, d)
    local erlassen = math.max(0, d.ins.schuld - d.ins.bezahlt)
    d.stand = "befreit"
    B.akte.paketEintrag(farmId, st, regeln().neuanfangAkte)
    HW.log(B.ID, string.format("Hof %d: Restschuldbefreiung, %d erlassen", farmId, erlassen))
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_befreit", { geld = d.ins.bezahlt }, { geld = erlassen } })
    HW.notify(farmId, "fenster", "hw_bank_gr_befreit")
end

-- Monatswechsel im Verfahren: Jahreskonto abrechnen und Offenes einziehen
function D.insolvenzMonat(farmId, st, d, aktiv)
    local x, r = d.ins, regeln()
    x.jahr = (x.jahr or 0) + (x.ein or 0) - (x.aus or 0)
    x.ein, x.aus, x.offen = 0, 0, x.offen or 0
    if aktiv and x.monate < r.insolvenzMonate then
        x.monate = x.monate + 1
        if x.monate % 12 == 0 or x.monate >= r.insolvenzMonate then
            local ueber = math.max(0, x.jahr - D.euro(r.insolvenzJahr))
            local pfand = math.floor(ueber * r.insolvenzAnteil / 100)
            x.offen, x.jahr = x.offen + pfand, 0
            if pfand > 0 then B.post.brief(farmId, st, { key = "hw_bank_gr_post_jahr", { geld = pfand } }) end
        end
    end
    local betrag = math.min(x.offen, x.schuld - x.bezahlt, math.max(0, round(B.kontostand(farmId))))
    if betrag > 0 then
        HW.money.book(farmId, -betrag, "bank_fz_tilgung")
        x.bezahlt, x.offen = x.bezahlt + betrag, x.offen - betrag
        HW.sammel(farmId, "hw_bank_gr_s_gepfaendet", { geld = betrag })
    end
    if x.bezahlt >= x.schuld or (x.monate >= r.insolvenzMonate and x.offen <= 0) then D.befreie(farmId, st, d) end
end

-- ------------------------------------------------------------------ Hof geloescht: die Schuld bleibt beim Spieler
-- Alles, was offen ist (Hofkredit, Finanzierungen abzueglich der geholten Maschinen, Ratenplaene, Startpaket), und
-- eine frische Kuendigung folgen der Person zu ihrem naechsten neuen Hof. Die Kredite in BankCredits Bestand werden
-- als erledigt markiert: die Hofnummer wird neu vergeben, der naechste Hof darf sie nicht erben.

local FRISCH = 12            -- Monate, so lange gilt eine erledigte Kuendigung noch als frisch

B.vorbelastet = {}           -- Spielerkennung -> Kuendigungs-Eintrag aus einem geloeschten Hof

-- Kennungen der Leute, die gerade zum Hof gehoeren (beim Loeschen ist der Hof meist schon leer, deshalb merkt sich
-- die Mahnleiter sie jeden Monat)
local function mitglieder(farmId)
    local ids, schon = {}, {}
    local function nimm(id)
        id = tostring(id or "")
        if id ~= "" and not schon[id] then
            schon[id] = true
            ids[#ids + 1] = id
        end
    end
    pcall(function()
        for _, player in pairs(g_farmManager:getFarmById(farmId).players) do nimm(player.uniqueUserId) end
    end)
    pcall(function()
        for conn, player in pairs(g_currentMission.connectionsToPlayer or {}) do
            if player.farmId == farmId then
                local _, id = HW.net.userOf(conn)
                nimm(id)
            end
        end
    end)
    table.sort(ids)
    return ids
end

function D.leuteMerken(farmId, st)
    local ids = mitglieder(farmId)
    if #ids > 0 and st.mahn ~= nil then st.mahn.leute = table.concat(ids, ",") end
end

local function kreditBestand(farmId)
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil then return {}, mgr end
    local out = {}
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        if not loan.paidOff then out[#out + 1] = loan end
    end
    table.sort(out, function(a, b) return (a.id or 0) < (b.id or 0) end)
    return out, mgr
end

-- BankCredits Kredite des Hofs als erledigt markieren (Daten am Objekt), auch auf den Spieler-PCs
local function krediteErledigen(farmId)
    local loans, mgr = kreditBestand(farmId)
    for _, loan in ipairs(loans) do
        local rest = tonumber(loan.restAmount) or 0
        loan.paidOff, loan.restAmount, loan.restDuration = true, 0, 0
        pcall(function() mgr.bankService:onRepaymentReceived(rest, loan.riskLevel) end)
        pcall(function()
            local ev = HW.access.env(HW.access.BC, "LoanPaymentEvent")
            if ev ~= nil and g_server ~= nil then
                g_server:broadcastEvent(ev.new(loan.id, 0, 0, true, 0, rest, loan.riskLevel), false)
            end
        end)
        HW.log(B.ID, string.format("Hof %d geloescht: Kredit %s (Rest %d) als erledigt markiert", farmId, tostring(loan.id), round(rest)))
    end
end

-- Die Bank holt beim Loeschen die finanzierte Maschine. Liefert, was sie von der Schuld deckt.
local function holeMaschine(farmId, f)
    if (f.uid or "") == "" then return 0 end
    local vehicle = HW.vehicles.find(farmId, f.uid)
    local wert = f.preis or 0       -- schon weg (das Spiel hat sie mit dem Hof entfernt): Kaufpreis als Massstab
    if vehicle ~= nil then
        wert = HW.vehicles.valueOf(vehicle)
        HW.vehicles.freimachen(vehicle)
        if not HW.vehicles.remove(vehicle) then return 0 end
    end
    return round(wert * (100 - (B.cfg("B9", "fzPfandVerlust") or 50)) / 100)
end

-- offene Summe und die Person, die unterschrieben hat (der groesste Posten mit Namen)
local function offeneSumme(farmId, st)
    local summe, wer, groesste = 0, nil, 0
    local function posten(betrag, id)
        betrag = math.max(0, round(betrag))
        summe = summe + betrag
        if betrag > groesste and id ~= nil and id ~= "" then wer, groesste = id, betrag end
    end
    local d = st ~= nil and D.von(st) or nil
    if d ~= nil and d.stand == "insolvent" then posten(d.ins.schuld - d.ins.bezahlt) end
    for _, f in ipairs(st ~= nil and st.fz or {}) do
        posten((f.rest or 0) - holeMaschine(farmId, f), f.werId)
    end
    for _, loan in ipairs((kreditBestand(farmId))) do
        local kr = st ~= nil and st.kredite[loan.id] or nil
        posten(loan.restAmount or 0, kr ~= nil and kr.werId or nil)
    end
    return summe, wer
end

local function wem(farmId, st, groesster)
    -- Startpaket: wie bisher, wer es unterschrieben hat
    if D.von(st) ~= nil then
        local f = D.vertrag(st, st.gruend.d.fz)
        local id = (f ~= nil and f.werId ~= "" and f.werId) or st.gruend.d.werId
        if id ~= nil and id ~= "" then return id end
    end
    if groesster ~= nil then return groesster end
    for _, text in ipairs({ (st.gruend and st.gruend.wer) or "", st.mahn.leute or "", table.concat(mitglieder(farmId), ",") }) do
        local id = string.match(text, "[^,]+")
        if id ~= nil then return id end
    end
    return nil
end

local function frischeKuendigung(st)
    for _, e in ipairs((st.bon or {}).eintraege or {}) do
        if e.art == "k" and (e.t == nil or e.t < FRISCH) then return e end
    end
    return nil
end

-- eine offene oder noch frische Kuendigung bzw. Startpaket-Strafe in der Akte?
local function eintragFrisch(st)
    for _, e in ipairs((st.bon or {}).eintraege or {}) do
        if (e.art == "k" or e.art == "p") and (e.t == nil or e.t < FRISCH) then return true end
    end
    return false
end

-- S: vor dem Entfernen des Hofs (st = nil: die Bank kannte den Hof nicht, nur BankCredits Kredite)
function D.hofGeloescht(farmId, st)
    local summe, groesster = offeneSumme(farmId, st)
    -- das Festgeld des Hofs verschwindet mit ihm: es wird gegen die Schuld gerechnet
    local fest = st ~= nil and math.min(summe, round(B.festgeldSumme(st))) or 0
    if fest > 0 then
        summe = summe - fest
        HW.log(B.ID, string.format("Hof %d geloescht: %d Festgeld gegen die Schuld gerechnet, offen bleiben %d", farmId, fest, summe))
    end
    local eintrag = st ~= nil and frischeKuendigung(st) or nil
    local id = st ~= nil and (summe > 0 or eintrag ~= nil) and wem(farmId, st, groesster) or nil
    krediteErledigen(farmId)
    if id == nil then
        if summe > 0 then HW.log(B.ID, string.format("Hof %d geloescht: %d Schuld, aber niemand bekannt - erlassen", farmId, summe)) end
        return
    end
    if summe > 0 then
        B.schulden[id] = (B.schulden[id] or 0) + summe
        -- ein gesunder Hof, der nur aufgeloest wird, landet nicht im Verfahren: die Schuld laeuft als Ratenplan weiter
        -- (ein erfuelltes Startpaket, alte verblasste Eintraege oder eine freiwillige Rueckgabe zaehlen nicht)
        if eintrag == nil and not D.offeneSache(st) and not eintragFrisch(st) and (st.mahn.stufe or 0) < 3 then
            B.schuldenSanft[id] = (B.schuldenSanft[id] or 0) + summe
        end
    end
    if eintrag ~= nil then
        B.vorbelastet[id] = { gewicht = eintrag.gewicht, frist = eintrag.frist, t = eintrag.t or 0, gefangen = eintrag.gefangen == true }
    end
    HW.log(B.ID, string.format("Hof %d geloescht: %d Schuld%s bleiben beim Spieler", farmId, summe,
        eintrag ~= nil and " und eine Kuendigung" or ""))
end

-- S: ein neu gegruendeter Hof eines Spielers mit offener Schuld faengt im Verfahren an
function D.schuldUebernehmen(farmId, st, ids)
    local summe, sanft, eintrag = 0, 0, nil
    for _, id in ipairs(ids) do
        summe = summe + (B.schulden[id] or 0)
        sanft = sanft + (B.schuldenSanft[id] or 0)
        B.schulden[id], B.schuldenSanft[id] = nil, nil
        eintrag = eintrag or B.vorbelastet[id]
        B.vorbelastet[id] = nil
    end
    if eintrag ~= nil then
        local b = B.akte.von(farmId, st)
        b.eintraege[#b.eintraege + 1] = { art = "k", gewicht = eintrag.gewicht, frist = eintrag.frist, t = eintrag.t, gefangen = eintrag.gefangen }
        HW.log(B.ID, string.format("Hof %d: Kuendigung aus einem geloeschten Hof uebernommen", farmId))
        if summe <= 0 then B.post.brief(farmId, st, { key = "hw_bankv_post_vorbelastet" }) end
    end
    if summe <= 0 then return end
    -- ein gewaehltes Startpaket (st.gruend.d) wird nie ueberschrieben: dann laeuft auch eine harte Schuld als Plan
    local mild = eintrag == nil and sanft >= summe
    if mild or st.gruend.d ~= nil then
        local monate = math.max(36, math.min(120, math.ceil(summe / 2000)))
        local zins = (B.basisZins(B.manager()) or 3.5) + 2
        local f = D.neuerVertrag(st, 0, HW.menu.text("hw_bankv_plan_uebernahme"), summe, round(zins * 100), HWBankBonitaet.rate(summe, zins, monate), monate, 0, "", "")
        f.plan = 1
        B.post.brief(farmId, st, { key = mild and "hw_bankv_post_uebernahme_plan" or "hw_bankv_post_uebernahme_hart",
            { geld = summe }, { geld = f.rate }, monate })
        HW.log(B.ID, string.format("Hof %d: %d Schuld aus einem aufgeloesten Hof laeuft als Ratenplan weiter, Rate %d, %d Monate", farmId, summe, f.rate, monate))
        return
    end
    local d = { paket = "alt", sp = "alle", betrag = 0, aktiv = 0, start = HW.month(), q = {}, m = {}, leute = {}, et = {} }
    D.beginneVerfahren(d, summe)
    st.gruend.d = d
    B.post.brief(farmId, st, { key = "hw_bank_gr_post_uebernahme", { geld = summe } })
    HW.log(B.ID, string.format("Hof %d: %d Schuld aus einem geloeschten Hof - Insolvenzverfahren", farmId, summe))
end

-- ------------------------------------------------------------------ Speichern und Laden der Vorbelastung

function D.savePersonen(xml, key)
    local ids = {}
    for id in pairs(B.vorbelastet) do ids[#ids + 1] = id end
    table.sort(ids)
    for i, id in ipairs(ids) do
        local e, k = B.vorbelastet[id], string.format("%s.vorbelastet.person(%d)", key, i - 1)
        setXMLString(xml, k .. "#id", id)
        setXMLInt(xml, k .. "#gewicht", e.gewicht)
        setXMLInt(xml, k .. "#frist", e.frist)
        setXMLInt(xml, k .. "#t", e.t)
        setXMLBool(xml, k .. "#gefangen", e.gefangen)
    end
end

function D.loadPersonen(xml, key)
    B.vorbelastet = {}
    local i = 0
    while true do
        local k = string.format("%s.vorbelastet.person(%d)", key, i)
        if not hasXMLProperty(xml, k) then break end
        local id = getXMLString(xml, k .. "#id")
        if id ~= nil and id ~= "" then
            B.vorbelastet[id] = { gewicht = getXMLInt(xml, k .. "#gewicht") or 0, frist = getXMLInt(xml, k .. "#frist") or 36,
                t = getXMLInt(xml, k .. "#t") or 0, gefangen = getXMLBool(xml, k .. "#gefangen") == true }
        end
        i = i + 1
    end
end
