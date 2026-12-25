-- FS25_Hofwirtschaft - Bank: Hofkredit direkt bei unserer Bank (ab 1.0). Entwurf dist/final/entwurf-hofkredit.md.
--   * Antrag -> Angebot (oder Gegenangebot oder Ablehnung) -> Annahme im selben Monat. Nur der Hofleiter.
--   * Ausgezahlt und eingezogen wird ueber BankCredits eigene Verwaltung (Darlehen mit gleichbleibender Rate); Pruefung
--     und Zins sind unsere (Freigabe B.hkFreigabe, gelesen von BankHaken.lua).
--   * Sondertilgung und Abloesung kosten nichts. Alte Kredite und Kreditlinien lassen sich nur noch zurueckzahlen.
-- Die Zahlen der Pruefung stehen nirgends in Texten oder Zeilen (nur die Werte des eigenen Vertrags).
-- UNGETESTET im Spiel: alles hier.

local B = HWBank
local Q = HWBankBonitaet

local K = {}
B.hk = K

K.ZWECKE = { 1, 2, 3 }
K.BETRAEGE = { 25000, 50000, 100000, 150000, 250000, 400000, 500000, 750000, 1000000 }
K.JAHRE = { 3, 5, 10, 15, 20 }
K.SONDER = { 1000, 2500, 5000, 10000, 25000, 50000, 100000 }
local ANNUITAET, KREDITLINIE = 1, 3      -- Loan.TYPE (BankCredit, Loan.lua)
local RISIKO = { [0] = 4, 3, 2, 1, 1 }   -- Einstufung -> Risikostufe, die BankCredit fuers Darlehen speichert

local function round(x) return math.floor((tonumber(x) or 0) + 0.5) end

local function endlich(x)
    x = tonumber(x)
    if x == nil or x ~= x or x == math.huge or x == -math.huge then return nil end
    return x
end

local function inListe(liste, x)
    for _, v in ipairs(liste) do
        if v == x then return true end
    end
    return false
end

local function darlehen(id)
    local mgr = B.manager()
    local loan = nil
    if mgr ~= nil and mgr.repository ~= nil then pcall(function() loan = mgr.repository:getById(tonumber(id)) end) end
    return loan, mgr
end

local function eigenes(farmId, id)
    local loan, mgr = darlehen(id)
    if loan == nil or loan.farmId ~= farmId or loan.paidOff then return nil end
    return loan, mgr
end

-- ------------------------------------------------------------------ Sicherheiten (Wert nach Abschlag)

-- eigenes Land, eigene Gebaeude, eigene nicht finanzierte Maschinen; schon beliehene Teile laufender Hofkredite ab
function K.sicherheiten(farmId, st)
    local p = B.akte.p()
    local summe = 0
    local function lesen(was, fn)
        local ok, err = pcall(fn)
        if not ok then HW.warnOnce("sicher:" .. was, "Bank: Sicherheiten (" .. was .. ") nicht lesbar: " .. tostring(err)) end
    end
    lesen("Land", function()
        if g_farmlandManager == nil then return end
        for _, land in pairs(g_farmlandManager:getFarmlands()) do
            if g_farmlandManager:getFarmlandOwner(land.id) == farmId then
                summe = summe + math.max(0, tonumber(land.price) or 0) * p.hkLand / 100
            end
        end
    end)
    lesen("Gebaeude", function()
        local system = g_currentMission.placeableSystem
        for _, gebaeude in pairs((system ~= nil and system.placeables) or {}) do
            local besitzer = gebaeude.ownerFarmId
            if type(gebaeude.getOwnerFarmId) == "function" then besitzer = gebaeude:getOwnerFarmId() end
            if besitzer == farmId and type(gebaeude.getSellPrice) == "function" then
                summe = summe + math.max(0, tonumber((gebaeude:getSellPrice())) or 0) * p.hkGebaeude / 100
            end
        end
    end)
    lesen("Maschinen", function()
        local finanziert = {}
        for _, f in ipairs(st.fz or {}) do
            if (f.uid or "") ~= "" then finanziert[f.uid] = true end
        end
        for _, v in pairs(g_currentMission.vehicleSystem.vehicles) do
            if v.ownerFarmId == farmId and HW.vehicles.verwertbar(v) then
                local uid = HW.vehicles.identify(v)
                if uid == nil or not finanziert[uid] then summe = summe + HW.vehicles.valueOf(v) * p.hkMaschinen / 100 end
            end
        end
    end)
    for loanId, kr in pairs(st.kredite or {}) do
        local loan = kr.hk == 1 and eigenes(farmId, loanId) or nil
        if loan ~= nil and (loan.amount or 0) > 0 then
            summe = summe - (tonumber(kr.gedeckt) or 0) * math.min(1, (loan.restAmount or 0) / loan.amount)
        end
    end
    return math.max(0, math.floor(summe))
end

-- ------------------------------------------------------------------ Pruefung

function K.entscheide(farmId, st, zweck, betrag, monate)
    local mgr = B.manager()
    local monat = HW.month()
    local b, l, p = B.akte.rechne(farmId, st, mgr, monat, false)
    local r = Q.pruefeHof({
        zweck = zweck, betrag = betrag, monate = monate, stufe = b.stufe, n = b.n, sperre = B.akte.sperre(st),
        mahnStufe = st.mahn ~= nil and st.mahn.stufe or 0, basisZins = B.basisZins(mgr) or 3.5,
        anzahl = l.hkAnzahl, hkRest = l.hkNeuRest, H = l.H, vertraege = l.vertraege, R = l.R, dispo = l.dispo,
        umsatz = l.umsatz, q = l.q, sicherFrei = K.sicherheiten(farmId, st),
        z1 = Q.zufall(b.saat, farmId, "hofkredit:" .. zweck, monat, "kulanz"),
        z2 = Q.zufall(b.saat, farmId, "hofkredit:" .. zweck, monat, "gegen"),
        betraege = K.BETRAEGE, jahre = K.JAHRE, boden = B.gruender.boden(farmId, st, p),
    }, p)
    return r, b
end

local function ablehnZelle(r)
    local knapp = r.knapp and "hw_bank_bon_knapp" or "hw_bank_bon_deutlich"
    local zellen = {}
    for i, g in ipairs(r.gruende or {}) do zellen[i] = { key = Q.HK_GRUND[g] or "hw_bank_bon_g_hk_gross", knapp } end
    local zelle = zellen[1] or { key = "hw_bank_bon_g_hk_gross" }
    if #zellen >= 2 then zelle = { key = "hw_bank_bon_zwei", zellen[1], zellen[2] } end
    -- ohne genanntes Gegenangebot: sagen, dass ein anderer Antrag anders ausgehen kann
    if r.stumm then return { key = "hw_bank_bon_mehr", zelle, "hw_bank_hk_stumm" } end
    return zelle
end

-- Brief in die Bankpost und dieselbe Antwort als Fenster an den, der gefragt hat
local function antworte(farmId, st, connection, zelle)
    B.post.brief(farmId, st, zelle)
    local args = {}
    for i = 1, #zelle do args[i] = zelle[i] end
    HW.notifyTo(connection, farmId, "fenster", zelle.key, args[1], args[2], args[3], args[4], args[5], args[6])
end

local function nein(connection, farmId, key)
    HW.notifyTo(connection, farmId, "hinweis", key)
    return false
end

-- Platz in der Kasse der Bank (BankCredit) und in der Hof-Obergrenze
local function bankHatPlatz(mgr, farmId, betrag)
    local ok, res = pcall(function()
        return mgr.bankService:getAvailableCapacity() >= betrag
            and mgr.bankService:getFarmExposure(farmId, mgr.repository) + betrag <= mgr.bankService:getConcentrationLimit()
    end)
    return not ok or res == true
end

-- ------------------------------------------------------------------ Antrag und Annahme

-- args = { zweck, betrag, jahre }
function K.antrag(farmId, args, connection)
    if not HW.isServer() then return false end
    if not B.an("B9") then return nein(connection, farmId, "hw_bankv_hk_aus") end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local zweck, betrag, jahre = tonumber(args.zweck), tonumber(args.betrag), tonumber(args.jahre)
    if not (inListe(K.ZWECKE, zweck) and inListe(K.BETRAEGE, betrag) and inListe(K.JAHRE, jahre)) then
        return nein(connection, farmId, "hw_bankv_hk_fehler")
    end
    local mgr = B.manager()
    if mgr == nil or mgr.bankService == nil then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    if not bankHatPlatz(mgr, farmId, betrag) then return nein(connection, farmId, "hw_bankv_hk_bank_voll") end
    local st = B.hof(farmId)
    if B.gruender.nurEins(farmId, st, "hk") then return nein(connection, farmId, "hw_bank_gr_nur_eins_hk") end
    local r, b = K.entscheide(farmId, st, zweck, betrag, jahre * 12)
    HW.log(B.ID, string.format("Hof %d: Hofkredit-Antrag Zweck %d, %d ueber %d Jahre, Einstufung %d, Auslastung %.1f %% bei Grenze %.0f %% -> %s [%s]",
        farmId, zweck, betrag, jahre, b.stufe, r.A == math.huge and 999 or r.A * 100, r.grenze * 100, r.art, table.concat(r.gruende, ", ")))
    st.hkAngebot = nil
    if r.art == "nein" then
        antworte(farmId, st, connection, { key = "hw_bankv_hk_antwort_nein", ablehnZelle(r) })
        return false
    end
    local wer, werId = HW.net.userOf(connection)
    local gedeckt = math.min(r.betrag, round(r.gedeckt))
    st.hkAngebot = { zweck = zweck, betrag = r.betrag, monate = r.monate, zins100 = round(r.zins * 100), rate = r.rate,
        gebuehr = r.gebuehr, gedeckt = gedeckt, ungedeckt = r.betrag - gedeckt, monat = HW.month(), wer = wer, werId = werId }
    local zins = B.prozent(r.zins)
    if r.art == "zusage" then
        antworte(farmId, st, connection, { key = "hw_bankv_hk_antwort_zusage", { key = r.kulanz and "hw_bank_bon_z_kulanz" or "hw_bank_bon_z_ok" },
            { geld = r.betrag }, r.monate / 12, zins, { geld = r.rate }, { geld = r.gebuehr } })
    else
        antworte(farmId, st, connection, { key = "hw_bankv_hk_antwort_gegen", { geld = r.betrag }, r.monate / 12, zins, { geld = r.rate },
            { geld = r.gebuehr } })
    end
    return true
end

-- das Angebot dieses Monats, nil wenn keines (mehr) gilt
function K.angebot(st)
    local a = st.hkAngebot
    if type(a) ~= "table" then return nil end
    for _, name in ipairs({ "zweck", "betrag", "monate", "zins100", "rate", "gebuehr", "monat" }) do
        if type(a[name]) ~= "number" then return nil end
    end
    if a.monat ~= HW.month() or a.betrag <= 0 or a.monate <= 0 then return nil end
    return a
end

-- wie MP-05: der Knopf schickt das gezeigte Angebot mit. Ohne Angaben (Server, Test) gilt das aktuelle.
local ANGEBOT_ARGS = { "zweck", "betrag", "monate", "zins100", "rate" }
local function anderesAngebot(a, args)
    for _, name in ipairs(ANGEBOT_ARGS) do
        local gesehen = type(args) == "table" and tonumber(args[name]) or nil
        if gesehen ~= nil and gesehen ~= a[name] then return true end
    end
    return false
end

local function auszahlen(farmId, st, a, r, b, connection)
    local mgr = B.manager()
    local zins = a.zins100 / 100
    B.hkFreigabe = { farmId = farmId, betrag = a.betrag, monate = a.monate, zins = zins, risiko = RISIKO[b.stufe or 1] or 3 }
    local loan, check = nil, nil
    local ok, err = pcall(function()
        check = mgr.loanService:canDisburse(farmId, a.betrag, ANNUITAET, a.monate)
        local ev = type(check) == "table" and check.ok and check.evaluation or nil
        if ev ~= nil and ev.effectiveAmount == a.betrag and math.abs((ev.effectiveRate or -1) - zins) <= 0.001 then
            loan = mgr.loanService:disburse(farmId, a.betrag, ANNUITAET, a.monate)
        end
    end)
    B.hkFreigabe = nil
    if not ok then HW.warnOnce("hkauszahlen", "Hofkredit: Auszahlung wirft: " .. tostring(err)) end
    if loan == nil then
        local voll = type(check) == "table" and check.hw == "bank_voll"
        HW.log(B.ID, string.format("Hof %d: Hofkredit %d nicht ausgezahlt (%s)", farmId, a.betrag, tostring(check ~= nil and check.reason)))
        HW.notifyTo(connection, farmId, "fenster", voll and "hw_bankv_hk_bank_voll" or "hw_bankv_hk_f_auszahlung")
        return false
    end
    st.kredite = st.kredite or {}
    local kr = B.kreditEintrag(loan, HW.month())
    kr.hk, kr.zweck, kr.gedeckt, kr.ungedeckt, kr.gebuehr = 1, a.zweck, a.gedeckt or 0, a.ungedeckt or a.betrag, a.gebuehr
    kr.wer, kr.werId = a.wer, a.werId
    st.kredite[loan.id] = kr
    B.gruender.merkeHilfe(farmId, st, "hk")
    st.hkAngebot = nil
    local fertig, fehler = pcall(function()
        B.akte.vertrag(farmId, st, false)
        local gebuehr = a.gebuehr > 0 and -HW.money.book(farmId, -a.gebuehr, "bank_hk_gebuehr") or 0
        kr.gebuehr = gebuehr
        HW.log(B.ID, string.format("Hof %d: Hofkredit %d ausgezahlt: %d, Zins %.2f, %d Monate, Gebuehr %d, gedeckt %d", farmId, loan.id,
            a.betrag, zins, a.monate, gebuehr, round(kr.gedeckt)))
        antworte(farmId, st, connection, { key = "hw_bankv_hk_ausgezahlt", { geld = a.betrag }, { geld = a.rate }, a.monate / 12, { geld = gebuehr } })
    end)
    if not fertig then HW.warnOnce("hknacharbeit", "Hofkredit: Nacharbeit wirft: " .. tostring(fehler)) end
    return true
end

function K.annehmen(farmId, connection, args)
    if not HW.isServer() then return false end
    if not B.an("B9") then return nein(connection, farmId, "hw_bankv_hk_aus") end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local st = B.hof(farmId)
    if B.gruender.nurEins(farmId, st, "hk") then return nein(connection, farmId, "hw_bank_gr_nur_eins_hk") end
    local a = K.angebot(st)
    if a == nil then
        st.hkAngebot = nil
        return nein(connection, farmId, "hw_bankv_hk_kein_angebot")
    end
    if anderesAngebot(a, args) then return nein(connection, farmId, "hw_bank_antwort_stand") end
    local mgr = B.manager()
    if mgr == nil or mgr.loanService == nil then return nein(connection, farmId, "hw_bankv_hk_fehler") end
    -- zwischen Angebot und Annahme kann sich die Lage geaendert haben (neue Vertraege, Rueckstand)
    local r, b = K.entscheide(farmId, st, a.zweck, a.betrag, a.monate)
    if r.art ~= "zusage" or round(r.zins * 100) ~= a.zins100 then
        HW.log(B.ID, string.format("Hof %d: Hofkredit-Angebot gilt nicht mehr (%s, Zins %.2f statt %.2f)", farmId, r.art, r.zins, a.zins100 / 100))
        st.hkAngebot = nil
        HW.notifyTo(connection, farmId, "fenster", "hw_bankv_hk_f_geaendert")
        return false
    end
    return auszahlen(farmId, st, a, r, b, connection)
end

function K.verwerfen(farmId, connection, args)
    if not HW.isServer() then return false end
    if not HW.net.isFarmManager(connection, farmId) then return nein(connection, farmId, "hw_bankv_hk_nur_leiter") end
    local st = B.hof(farmId)
    local a = K.angebot(st)
    if a ~= nil and anderesAngebot(a, args) then return nein(connection, farmId, "hw_bank_antwort_stand") end
    st.hkAngebot = nil
    HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_hk_verworfen")
    return true
end

-- ------------------------------------------------------------------ Zurueckzahlen (kostenlos)

local function fertigMerken(farmId, st, loan)
    local kr = (st.kredite or {})[loan.id]
    if kr == nil then return end
    kr.restD = loan.restDuration or 0
    if loan.paidOff then
        kr.fertig, kr.fertigMonat = true, HW.month()
        st.getilgt = (st.getilgt or 0) + 1
    end
end

function K.sonder(farmId, id, betrag, connection, gesehen)
    if not HW.isServer() then return false end
    local loan, mgr = eigenes(farmId, id)
    -- Kredit schon weg (ein anderer Spieler war schneller): sagen statt schweigen
    if loan == nil then return connection ~= nil and nein(connection, farmId, "hw_bank_antwort_stand") or false end
    if loan.type == KREDITLINIE then return false end
    betrag = endlich(betrag)
    if betrag == nil or betrag <= 0 then return false end
    if tonumber(gesehen) ~= nil and tonumber(gesehen) ~= round(loan.restAmount or 0) then
        return nein(connection, farmId, "hw_bank_antwort_stand")
    end
    betrag = math.min(betrag, loan.restAmount or 0)
    if betrag <= 0 then return false end
    if B.verfuegbar(farmId) < betrag then
        return nein(connection, farmId, B.kontostand(farmId) < betrag and "hw_bankv_hk_geld" or "hw_bank_fin_wartet")
    end
    -- BankCredits Vorfaelligkeitsgebuehr fuer diesen Aufruf abschalten (unsere Bank verlangt keine)
    local einstellungen = g_currentMission.bankSettings
    local alt = einstellungen ~= nil and einstellungen.earlyRepaymentPenalty or nil
    if einstellungen ~= nil then einstellungen.earlyRepaymentPenalty = B.akte.p().hkSonderGebuehr or 0 end
    local ok, gebuehr = pcall(function() return mgr.loanService:earlyRepayment(loan, betrag) end)
    if einstellungen ~= nil then einstellungen.earlyRepaymentPenalty = alt end
    if not ok then
        HW.warnOnce("hksonder", "Hofkredit: Sondertilgung wirft: " .. tostring(gebuehr))
        return nein(connection, farmId, "hw_bankv_hk_fehler")
    end
    local st = B.hof(farmId)
    fertigMerken(farmId, st, loan)
    HW.log(B.ID, string.format("Hof %d: Sondertilgung %d auf Kredit %d, Rest %d", farmId, round(betrag), loan.id, round(loan.restAmount or 0)))
    if loan.paidOff then
        B.post.brief(farmId, st, { key = "hw_bankv_hk_abbezahlt", { geld = loan.amount or betrag } })
        HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_hk_abbezahlt", { geld = loan.amount or betrag })
    else
        HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_hk_sonder_ok", { geld = betrag }, { geld = loan.restAmount or 0 })
    end
    return true
end

function K.abloesen(farmId, id, connection)
    local loan = eigenes(farmId, id)
    if loan == nil then return connection ~= nil and nein(connection, farmId, "hw_bank_antwort_stand") or false end
    return K.sonder(farmId, id, loan.restAmount, connection)
end

-- alte Kreditlinie: nur noch zurueckzahlen und schliessen
function K.linieZurueck(farmId, id, betrag, connection, gesehen)
    if not HW.isServer() then return false end
    local loan, mgr = eigenes(farmId, id)
    if loan == nil then return connection ~= nil and nein(connection, farmId, "hw_bank_antwort_stand") or false end
    if loan.type ~= KREDITLINIE then return false end
    betrag = endlich(betrag)
    if betrag == nil or betrag <= 0 then return false end
    -- Mehrere Spieler: hat inzwischen ein anderer zurueckgezahlt, nichts doppelt tun
    if tonumber(gesehen) ~= nil and tonumber(gesehen) ~= round(loan.restAmount or 0) then
        return nein(connection, farmId, "hw_bank_antwort_stand")
    end
    betrag = math.min(betrag, loan.restAmount or 0)
    if betrag <= 0 then return false end
    if B.verfuegbar(farmId) < betrag then
        return nein(connection, farmId, B.kontostand(farmId) < betrag and "hw_bankv_hk_geld" or "hw_bank_fin_wartet")
    end
    local ok, err = pcall(function() mgr.loanService:repayRevolving(loan, betrag) end)
    if not ok then
        HW.warnOnce("hklinie", "Kreditlinie: Rueckzahlung wirft: " .. tostring(err))
        return nein(connection, farmId, "hw_bankv_hk_fehler")
    end
    HW.log(B.ID, string.format("Hof %d: Kreditlinie %d: %d zurueckgezahlt, gezogen noch %d", farmId, loan.id, round(betrag), round(loan.restAmount or 0)))
    HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_hk_linie_ok", { geld = betrag }, { geld = loan.restAmount or 0 })
    return true
end

function K.linieSchliessen(farmId, id, connection)
    if not HW.isServer() then return false end
    local loan, mgr = eigenes(farmId, id)
    if loan == nil then return connection ~= nil and nein(connection, farmId, "hw_bank_antwort_stand") or false end
    if loan.type ~= KREDITLINIE then return false end
    if (loan.restAmount or 0) > 0 and not K.linieZurueck(farmId, id, loan.restAmount, connection) then return false end
    local ok, err = pcall(function() mgr.loanService:closeRevolving(loan) end)
    if not ok or not loan.paidOff then
        HW.warnOnce("hklinieab", "Kreditlinie: Schliessen nicht moeglich: " .. tostring(err))
        return nein(connection, farmId, "hw_bankv_hk_fehler")
    end
    fertigMerken(farmId, B.hof(farmId), loan)
    HW.notifyTo(connection, farmId, "hinweis", "hw_bankv_hk_linie_zu")
    return true
end

-- ------------------------------------------------------------------ Tilgungsplan (wie BankCredit bucht)

-- Liefert { monate, zins (Summe), jahre = { [n] = Restschuld nach n Jahren } } oder nil, wenn die Rate nie tilgt
function K.plan(rest, zins, rate)
    local monate, summe, jahre = 0, 0, {}
    while rest > 0 and monate < 600 do
        local z = rest * zins / 100 / 12
        local tilgung = rate - z
        if tilgung <= 0 then return nil end
        monate, summe = monate + 1, summe + z
        if tilgung >= rest or rest - tilgung < 1 then
            rest = 0
        else
            rest = math.floor((rest - tilgung) * 100 + 0.5) / 100
        end
        if monate % 12 == 0 then jahre[monate / 12] = rest end
    end
    return { monate = monate, zins = summe, jahre = jahre }
end

-- ------------------------------------------------------------------ Anzeige

local function neuEintrag(st)
    local status = (st.bon or {}).hkStatus or "zu"
    local zwecke = {}
    for i = 1, #K.ZWECKE do zwecke[i] = "hw_bankv_hk_zweck_" .. K.ZWECKE[i] end
    return { "hw_bankv_hk_neu", { key = "hw_bank_w_hk_" .. status }, "hw_bankv_hk_neu_text", eintrag = true,
        zeilen = { { text = "hw_bankv_hk_row_spielraum", w = { key = "hw_bank_w_hk_" .. status } },
            status == "zu" and { text = "hw_bankv_hk_zu_grund" } or nil },
        aktionen = { { name = "hk_antrag", titel = "hw_bankv_hk_btn_antrag", recht = "TRANSFER_MONEY",
            aus = not B.an("B9") and "hw_bankv_hk_aus" or nil,
            wahl = {
                { name = "zweck", titel = "hw_bankv_hk_wahl_zweck", werte = K.ZWECKE, texte = zwecke },
                { name = "betrag", titel = "hw_bank_wahl_betrag", werte = K.BETRAEGE, geld = true },
                { name = "jahre", titel = "hw_bank_wahl_jahre", werte = K.JAHRE, einheit = "hw_bank_wahl_jahre_n" },
            } } } }
end

local function angebotEintrag(a, farmId, st)
    local gezeigt = { zweck = a.zweck, betrag = a.betrag, monate = a.monate, zins100 = a.zins100, rate = a.rate }
    return { "hw_bankv_hk_angebot", { geld = a.betrag }, "hw_bankv_hk_angebot_text", eintrag = true,
        zeilen = {
            { text = "hw_bankv_hk_row_betrag", w = { geld = a.betrag } },
            { text = "hw_bankv_hk_row_zweck", w = "hw_bankv_hk_zweck_" .. a.zweck },
            { text = "hw_bankv_hk_row_jahre", w = { key = "hw_bank_wahl_jahre_n", a.monate / 12 } },
            { text = "hw_bankv_hk_row_zins", w = B.prozent(a.zins100 / 100) .. " %" },
            { text = "hw_bankv_hk_row_rate", w = { geld = a.rate } },
            { text = "hw_bankv_hk_row_gebuehr", w = { geld = a.gebuehr } },
        },
        aktionen = {
            { name = "hk_annehmen", titel = "hw_bankv_hk_btn_annehmen", recht = "TRANSFER_MONEY", confirm = true, args = gezeigt,
                folge = B.gruender.mitWarnung(farmId, st,
                    { key = "hw_bankv_folge_hk_annehmen", { geld = a.betrag }, { geld = a.rate }, { geld = a.gebuehr } }) },
            { name = "hk_verwerfen", titel = "hw_bankv_hk_btn_verwerfen", args = gezeigt },
        } }
end

local function kreditEintragZeilen(farmId, loan, kr, konto)
    local rest, zins = loan.restAmount or 0, loan.interestRate or 0
    local art = loan.type or ANNUITAET
    local zeilen = {}
    local function zeile(key, w) zeilen[#zeilen + 1] = { text = key, w = w } end
    local aktionen = {}
    if art == KREDITLINIE then
        zeile("hw_bankv_hk_row_rahmen", { geld = loan.amount or 0 })
        zeile("hw_bankv_hk_row_gezogen", { geld = rest })
        zeile("hw_bankv_hk_row_frei", { geld = math.max(0, (loan.amount or 0) - rest) })
        zeile("hw_bankv_hk_row_zins", B.prozent(zins) .. " %")
        local werte = {}
        for _, x in ipairs(K.SONDER) do
            if x < rest then werte[#werte + 1] = x end
        end
        if #werte > 0 then
            aktionen[#aktionen + 1] = { name = "hk_linie_zurueck", titel = "hw_bankv_hk_btn_linie_zurueck", args = { id = loan.id, stand = round(rest) },
                recht = "TRANSFER_MONEY", folge = "hw_bankv_folge_hk_linie_zurueck",
                wahl = { { name = "betrag", titel = "hw_bankv_hk_wahl_zurueck", werte = werte, geld = true } } }
        end
        aktionen[#aktionen + 1] = { name = "hk_linie_schliessen", titel = "hw_bankv_hk_btn_linie_zu", args = { id = loan.id },
            recht = "TRANSFER_MONEY", confirm = true, aus = konto < rest and "hw_bankv_aus_geld" or nil,
            folge = { key = "hw_bankv_folge_hk_linie_zu", { geld = rest } } }
    else
        zeile("hw_bankv_hk_row_rest", { geld = rest })
        zeile("hw_bankv_hk_row_zins", B.prozent(zins) .. " %")
        if art == ANNUITAET then
            zeile("hw_bankv_hk_row_rate", { geld = round(loan.monthlyPayment or 0) })
            local plan = K.plan(rest, zins, loan.monthlyPayment or 0)
            if plan ~= nil then
                zeile("hw_bankv_hk_row_noch", { key = "hw_bank_fin_monate", plan.monate })
                zeile("hw_bankv_hk_row_zinsrest", { geld = round(plan.zins) })
                for _, n in ipairs({ 1, 2, 3, 5, 10, 15 }) do
                    if plan.jahre[n] ~= nil and plan.jahre[n] > 0 then
                        -- a als Text: Zahlen wuerde das Menue als Geld schreiben
                        zeilen[#zeilen + 1] = { text = n == 1 and "hw_bankv_hk_row_nach1" or "hw_bankv_hk_row_nach", a = tostring(n),
                            w = { geld = round(plan.jahre[n]) } }
                    end
                end
            end
        else
            zeile("hw_bankv_hk_row_rate", { geld = round(rest * zins / 100 / 12) })
            zeile("hw_bankv_hk_row_noch", { key = "hw_bank_fin_monate", loan.restDuration or 0 })
            zeile("hw_bankv_hk_row_schluss", { geld = rest })
        end
        local werte = {}
        for _, x in ipairs(K.SONDER) do
            if x < rest then werte[#werte + 1] = x end
        end
        if #werte > 0 then
            aktionen[#aktionen + 1] = { name = "hk_sonder", titel = "hw_bank_fin_btn_sonder", args = { id = loan.id, stand = round(rest) },
                recht = "TRANSFER_MONEY", folge = "hw_bankv_folge_hk_sonder",
                wahl = { { name = "betrag", titel = "hw_bank_fin_sonder_frage", werte = werte, geld = true } } }
        end
        aktionen[#aktionen + 1] = { name = "hk_abloesen", titel = "hw_bank_fin_btn_abloesen", args = { id = loan.id },
            recht = "TRANSFER_MONEY", confirm = true, aus = konto < rest and "hw_bankv_aus_geld" or nil,
            folge = { key = "hw_bankv_folge_hk_abloesen", { geld = rest } } }
    end
    if kr ~= nil and kr.start ~= nil then
        zeile("hw_bankv_hk_row_start", { monat = kr.start })
    end
    zeile("hw_bankv_hk_row_betrag", { geld = loan.amount or 0 })
    zeile("hw_bankv_hk_row_zweck", (kr ~= nil and kr.hk == 1 and kr.zweck ~= nil) and ("hw_bankv_hk_zweck_" .. kr.zweck) or "hw_bankv_hk_zweck_alt")
    if kr ~= nil and type(kr.wer) == "string" and kr.wer ~= "" then zeile("hw_bankv_hk_row_wer", kr.wer) end
    return zeilen, aktionen
end

-- Zeilen "Hofkredite": Summe, neuer Kredit, offenes Angebot, je Kredit ein Eintrag
function K.zeilen(farmId)
    local rows = B.zeilenHofkredite(farmId)
    local st = B.farms[farmId]
    local mgr = B.manager()
    if st == nil or mgr == nil then return rows end
    rows[#rows + 1] = neuEintrag(st)
    local a = K.angebot(st)
    if a ~= nil then rows[#rows + 1] = angebotEintrag(a, farmId, st) end
    local loans = {}
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        if not loan.paidOff then loans[#loans + 1] = loan end
    end
    table.sort(loans, function(x, y) return (x.id or 0) < (y.id or 0) end)
    local konto = B.kontostand(farmId)
    for i, loan in ipairs(loans) do
        local zeilen, aktionen = kreditEintragZeilen(farmId, loan, (st.kredite or {})[loan.id], konto)
        local linie = loan.type == KREDITLINIE
        rows[#rows + 1] = { { key = linie and "hw_bankv_hk_name_linie" or "hw_bankv_hk_name", i, { geld = loan.amount or 0 } },
            { key = "hw_bankv_hk_noch", { geld = loan.restAmount or 0 } },
            linie and "hw_bankv_hk_linie_text" or "hw_bankv_hk_eintrag_text",
            eintrag = true, zeilen = zeilen, aktionen = aktionen }
    end
    return rows
end

-- C: ist der eigene Spieler Hofleiter? Nur fuer die Darstellung (der Server prueft selbst); unbekannt = ja.
function K.binHofleiter(farmId)
    if HW.isServer() then return true end
    local ok, res = pcall(function()
        return g_farmManager:getFarmById(farmId):isUserFarmManager(g_currentMission.playerUserId)
    end)
    return not ok or res ~= false
end

local LEITER_AKTIONEN = { hk_antrag = true, hk_annehmen = true, hk_verwerfen = true, gr_waehlen = true, gr_normal = true }

local function leiterKnoepfe(farmId, eintraege)
    if type(eintraege) ~= "table" or K.binHofleiter(farmId) then return eintraege end
    for _, e in ipairs(eintraege) do
        for _, a in ipairs(e.actions or {}) do
            if a.action ~= nil and a.action.modul == B.ID and LEITER_AKTIONEN[a.action.name] then
                a.aus, a.ausKey = HW.menu.cell("hw_bankv_hk_nur_leiter"), "hw_bankv_hk_nur_leiter"
            end
        end
    end
    return eintraege
end

function K.register()
    HW.hooks.wrap(HW.menu, "entries", B.ID, function(orig, farmId, ...)
        return leiterKnoepfe(farmId, orig(farmId, ...))
    end, { label = "HW.menu.entries (Bank)" })
    HW.menu.registerSection(B.ID, { key = "bank:hofkredite", reiter = "bank", titel = "hw_bank_titel_hofkredite",
        beschreibung = "hw_bankv_hk_text", reihenfolge = 50, rows = K.zeilen, actions = {} })
end

-- ------------------------------------------------------------------ Monatswechsel, Laden

-- ein nicht angenommenes Angebot verfaellt mit dem Monatswechsel
function K.monat(farmId, st, monat)
    local a = st.hkAngebot
    if type(a) ~= "table" or (tonumber(a.monat) or -1) >= monat then return end
    st.hkAngebot = nil
    B.post.brief(farmId, st, { key = "hw_bankv_hk_verfallen", { geld = tonumber(a.betrag) or 0 } })
end

-- nach dem Laden: ein kaputtes oder altes Angebot wegwerfen
function K.reconcile(farmId, st)
    if st.hkAngebot ~= nil and K.angebot(st) == nil then st.hkAngebot = nil end
end
