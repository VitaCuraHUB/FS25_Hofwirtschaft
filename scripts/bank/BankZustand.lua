-- FS25_Hofwirtschaft - Bank: Zustand je Hof, Speichern/Laden, Abgleich zum Client.
-- Der Zustand liegt NUR auf dem Server. Der Client bekommt je Hof eine kleine "Sicht" (Einstufung, Sperre,
-- Festgeldsumme, finanzierte Fahrzeuge, freie Kaufkraft aus dem Dispo), weil Haken auch auf dem Client rechnen.
-- Die Sicht aendert sich nur am Monatswechsel und nach einer Aktion - beide Seiten rechnen also mit
-- denselben Ganzzahlen.

local B = HWBank
local R = HWBankRegeln

-- ------------------------------------------------------------------ Hilfen (Spielzugriff)

function B.cfg(baustein, name)
    return HW.settings.get(baustein, name)
end

-- Euro-Einstellung mit Preisniveau (V4)
function B.euroCfg(baustein, name)
    return HW.preis(B.cfg(baustein, name) or 0)
end

function B.an(baustein)
    return HW.settings.isOn(baustein)
end

function B.manager()
    local mgr = HW.access.bc()
    if mgr == nil and g_currentMission ~= nil then mgr = g_currentMission.bankManager end
    return mgr
end

function B.basisZins(mgr)
    mgr = mgr or B.manager()
    local rate = nil
    if mgr ~= nil and mgr.rateModel ~= nil then
        pcall(function() rate = mgr.rateModel:getRate() end)
    end
    return type(rate) == "number" and rate or 0
end

-- Echtes Konto, auf Server und Client. Zuerst farm.money: getMoney liefert waehrend einer Kaufpruefung das Konto
-- plus freien Dispo (HWDispo.lua) - die Bank darf nie mit diesem groesseren Wert rechnen.
function B.kontostand(farmId)
    local geld = nil
    pcall(function() geld = g_farmManager:getFarmById(farmId).money end)
    if type(geld) ~= "number" then
        pcall(function() geld = g_currentMission:getMoney(farmId) end)
    end
    return type(geld) == "number" and geld or 0
end

-- S: was der Hof selbst ausgeben darf: Konto ohne die Gutschrift eines noch offenen finanzierten Kaufs
function B.verfuegbar(farmId)
    local geld = B.kontostand(farmId)
    for _, e in ipairs(HW.vehicles.vorschussExport()) do
        if e.farmId == farmId then geld = geld - e.betrag end
    end
    return geld
end

-- S: freier Rahmen fuer einen neuen Hofkredit in Euro (auf 1.000 abgerundet); nil = nicht unsere Sache
function B.hofkreditRahmen(farmId)
    local st = B.farms[farmId]
    if st == nil or not B.an("B9") then return nil end
    B.akte.auffrischen(farmId)
    local rate = B.akte.von(farmId, st).hkLuft or 0
    if rate <= 0 then return 0 end
    local p = HWBankBonitaet.P
    local jeEuro = HWBankBonitaet.annuitaet(1, B.basisZins(B.manager()) or 3.5, p.hkNorm)
    local betrag = math.min(p.hkMax, rate / jeEuro)
    -- DARLEHEN 1.2.0: nie mehr, als unter den Gesamtschulden-Deckel passt
    local mgr = B.manager()
    if mgr ~= nil then
        local b, l, pp = B.akte.rechne(farmId, st, mgr, HW.month(), false)
        betrag = math.min(betrag, HWBankBonitaet.schuldenPlatz(l.umsatz, B.akte.deckelStufe(b), l.schulden, pp, B.gruender.boden(farmId, st, pp), l.R))
    end
    return math.floor(betrag / 1000) * 1000
end

-- Einkaufen im Dispo (HW.dispo im Kern): bewilligter Rahmen minus die Raten des naechsten Monatswechsels minus eine
-- kleine Reserve (manche Mods buchen nach dem Kauf noch etwas nach). 0 ohne Dispo, ab der ersten Mahnstufe und bei
-- Kreditsperre. Der nur geduldete Ueberzug zaehlt nicht. Ein Minus auf dem Konto muss nicht abgezogen werden: der
-- Kern zaehlt die Kaufkraft auf den Kontostand drauf.
function B.dispoKaufkraft(farmId)
    if not HW.isServer() then
        local c = B.client[farmId]
        return c ~= nil and c.kauf or 0
    end
    local st = B.farms[farmId]
    if st == nil or not B.an("B3") or (B.cfg("B3", "dispoEinkauf") or 1) < 1 then return 0 end
    local d = st.dispo
    if not d.bewilligt or B.akte.sperre(st) or B.verzug.stufe(st) > 0 then return 0 end
    local rahmen = d.rahmen or 0
    if d.neu ~= nil then rahmen = math.min(rahmen, d.neu) end      -- angekuendigte Kuerzung gilt beim Einkaufen sofort
    local reserve = math.max(B.euroCfg("B3", "dispoReserve"), rahmen * 0.03)
    return math.max(0, math.floor((rahmen - B.naechsteRaten(farmId) - reserve) / 100) * 100)
end

-- Jeder Kredit von BankCredit, den wir noch nicht fuehren, ist aus der Zeit davor: aufnehmen, damit der Monatslauf
-- ihn nicht als neuen Vertrag zaehlt (Befund E1)
function B.altkredite(farmId)
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil then return end
    local st = B.hof(farmId)
    for _, loan in pairs(B.kredite(farmId, mgr.repository)) do
        if st.kredite[loan.id] == nil and not loan.paidOff then
            st.kredite[loan.id] = B.kreditEintrag(loan, HW.month())
            HW.log(B.ID, string.format("Hof %d, Kredit %d von BankCredit neu aufgenommen (%d Raten bisher)", farmId, loan.id, st.kredite[loan.id].raten))
        end
    end
end

-- Alle echten Hoefe (ohne Zuschauer-Hof 0)
function B.hofIds()
    local ids = {}
    local farms = nil
    pcall(function() farms = g_farmManager:getFarms() end)
    if type(farms) ~= "table" then
        pcall(function() farms = g_farmManager.farms end)
    end
    for _, farm in pairs(farms or {}) do
        local id = type(farm) == "table" and farm.farmId or nil
        if type(id) == "number" and id > 0 and HW.vehicles.isRealFarm(id) then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

-- Kredite eines Hofs aus BankCredits Bestand (BankRepository.lua:76-84), auch getilgte
function B.kredite(farmId, repository)
    local list = nil
    if repository ~= nil then
        pcall(function() list = repository:getByFarm(farmId) end)
    end
    return type(list) == "table" and list or {}
end

function B.restschuld(farmId, repository)
    local total = 0
    for _, loan in pairs(B.kredite(farmId, repository)) do
        if not loan.paidOff then total = total + (loan.restAmount or 0) end
    end
    return total
end

-- Monatsrate eines laufenden Kredits, wie BankCredit sie einzieht (LoanService.lua:207-249).
-- voraus: der wievielte kommende Einzug (1 = naechster). 0, wenn der Kredit dann schon getilgt ist.
function B.rateVon(loan, voraus)
    if loan.paidOff then return 0 end
    voraus = voraus or 1
    if loan.type == 3 then      -- REVOLVING: Zins auf den gezogenen Betrag
        return (loan.restAmount or 0) * ((loan.interestRate or 0) / 100) / 12
    end
    local rest = loan.restDuration or 0
    if rest < voraus then return 0 end
    local rate = loan.monthlyPayment or 0
    if loan.type == 2 and rest == voraus then rate = rate + (loan.restAmount or 0) end     -- BULLET: Schlussrate
    return rate
end

-- Summe der laufenden Monatsraten des ganzen Hofs (Hof- und Fahrzeugkredite)
function B.ratenBestand(farmId, repository)
    local total = 0
    for _, loan in pairs(B.kredite(farmId, repository)) do
        total = total + B.rateVon(loan, 1)
    end
    -- Fahrzeugfinanzierungen der Hofwirtschaft zaehlen mit: beide Kreditarten sehen sich gegenseitig.
    -- Auf dem Spieler-PC kommt die Summe aus dem Abgleich (sonst zeigt BankCredits Assistent dort "genehmigt",
    -- waehrend der Server ablehnt - Durchsicht M1).
    if B.finanz ~= nil then total = total + B.finanz.raten(farmId) end
    return total
end

-- "2,50" - Zinssatz in Meldungen und Zeilen
function B.prozent(satz)
    local s = string.format("%.2f", satz or 0)
    return (string.gsub(s, "%.", ","))
end

-- ------------------------------------------------------------------ Zustand je Hof (Server)

function B.neuerHof()
    return {
        score = R.SCORE_START,
        scoreJahr = -1,         -- Jahr, fuer das scorePlus gilt
        scorePlus = 0,          -- in diesem Jahr vergebene Punkte fuer puenktliche Raten
        getilgt = 0,            -- sauber getilgte Kredite (mit Bonus)
        kredite = {},           -- loanId -> { betrag, raten, restD, start, fz, uid, name, bis, fertig, fertigMonat }
        einnahmen = {},         -- monat -> Einnahmen des abgeschlossenen Monats (Ganzzahl)
        netto = {},             -- monat -> Konto - Schulden + Festgeld zu Monatsbeginn
        gesaet = false,         -- Historie wurde einmal aus BankCredit vorbelegt
        schnitt = 0,            -- Schnitt der Monatseinnahmen, Stand letzter Monatswechsel (Haushaltspruefung)
        monate = 0,             -- bekannte Monate dazu
        dispo = { bewilligt = false, rahmen = 0, seit = 0, sperrBis = 0 },
        mahn = { stufe = 0, minusMonate = 0 },
        sperre = false,         -- Kreditsperre (Mahnstufe 3)
        festgeld = {},          -- Liste { id, betrag, laufzeit, start, ende, satz100 }
        festgeldNr = 0,
        antwort = "",           -- Textschluessel der letzten Antwort der Bank auf einen Antrag
        antwortMonat = 0,
        zinsSoll = 0,           -- zuletzt gebuchter (oder in der Einfuehrung nur gezeigter) Sollzins
        zinsHaben = 0,          -- zuletzt gebuchter Guthabenzins
        zinsHabenGrund = "",    -- warum er null war: "schulden" | "satz" | "klein" | ""
        ueber = 0,              -- Betrag ueber der Grenze beim letzten Monatswechsel
        warn = false,           -- Minus nahe an der Grenze beim letzten Monatswechsel
        steuerGewarnt = 0,
        minusGesehen = false,   -- G10: das Konto war wirklich einmal negativ
        zukaufRein = true,      -- Ballen einfach gezaehlt; nur aeltere Staende ohne Merker werden einmal berichtigt
    }
end

function B.hof(farmId)
    local st = B.farms[farmId]
    if st == nil then
        st = B.neuerHof()
        B.farms[farmId] = st
        if B.gruender ~= nil then B.gruender.anlegen(farmId, st) end
    end
    return st
end

function B.festgeldSumme(st)
    local total = 0
    for _, fg in ipairs(st.festgeld) do total = total + (fg.betrag or 0) end
    return total
end

-- Geltende Grenze fuers Minus: bewilligter Dispo, sonst der geduldete Ueberzug. Oberhalb setzt die
-- Mahnleiter (B7) an. Die Grenze gilt auch bei abgeschaltetem B3 - B3 schaltet nur Sollzins und Dispo.
function B.grenze(st)
    return B.linie(st)       -- Dispo plus geduldeter Ueberzug (BankVerzug.lua)
end

-- Die Sicht, mit der die Haken rechnen - auf Server und Client dieselben Felder.
-- nil, solange der Client noch keinen Stand hat (dann rechnen die Haken nichts um).
function B.sicht(farmId)
    if farmId == nil or farmId <= 0 then return nil end
    if HW.isServer() then
        local st = B.hof(farmId)
        local b = st.bon or {}
        return { stufe = b.stufe or 1, sperre = B.akte.sperre(st), hkLuft = b.hkLuft or 0, festgeld = B.festgeldSumme(st),
            fzRaten = B.finanz ~= nil and B.finanz.raten(farmId) or 0, fzRest = B.finanz ~= nil and B.finanz.restSumme(farmId) or 0,
            zutrauen = b.zutrauen }
    end
    return B.client[farmId]
end

-- ------------------------------------------------------------------ Abgleich Server -> Client

function B.encodeState(farmId)
    if farmId == nil or farmId == 0 then return HW.codec.encode({ v = 1 }) end
    local st = B.farms[farmId]
    -- ein Hof, der nach dem Start gegruendet wurde, hat sofort seine Bank (Befund E3)
    if st == nil and HW.isServer() and HW.vehicles.isRealFarm(farmId) then st = B.hof(farmId) end
    if st == nil then return HW.codec.encode({ v = 1 }) end
    local fz = {}
    local raten, restSumme = 0, 0
    for _, f in ipairs(st.fz or {}) do
        raten, restSumme = raten + (f.rate or 0), restSumme + (f.rest or 0)
        if f.uid ~= nil and f.uid ~= "" then
            -- oid = Objekt-Nummer im Netz: nur darueber findet der Spieler-PC das Fahrzeug sicher (Durchsicht S3)
            local vehicle = HW.vehicles.find(farmId, f.uid)
            fz[f.uid] = { rest = f.rest, name = f.name, oid = vehicle ~= nil and HW.vehicles.objectId(vehicle) or nil }
        end
    end
    -- stufe und hkLuft braucht BankCredits Kreditassistent auf dem Spieler-PC (Zins und Zusage rechnet er dort selbst).
    -- Die Luft ist eine Zahl der Bank; sie wird nirgends angezeigt (Regelwerk Grundsatz 6, bewusst hingenommen).
    local b = st.bon or {}
    -- kauf = freie Kaufkraft aus dem Dispo, kz = dessen Zinssatz (beides eigene Vertragswerte des Hofs)
    local kz = st.dispo.bewilligt and (B.basisZins() + (B.cfg("B3", "dispoAufschlag") or 0)) or 0
    return HW.codec.encode({
        v = 3, stufe = b.stufe or 1, sperre = B.akte.sperre(st), hkLuft = b.hkLuft or 0, festgeld = B.festgeldSumme(st),
        wunsch = st.wunsch ~= nil and st.wunsch.xml or nil,
        fz = fz, fzRaten = raten, fzRest = restSumme, kauf = B.dispoKaufkraft(farmId), kz = kz,
        zutrauen = b.zutrauen,      -- KERN 1.2.0: so weit geht die Bank bei einem Neugeraet mit (nil = keine Aussage)
    })
end

function B.applyState(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" or farmId == nil or farmId == 0 then return end
    if type(data.stufe) ~= "number" then
        B.client[farmId] = nil
        return
    end
    B.client[farmId] = {
        stufe = data.stufe, sperre = data.sperre == true, hkLuft = tonumber(data.hkLuft) or 0, festgeld = tonumber(data.festgeld) or 0,
        fz = type(data.fz) == "table" and data.fz or {},      -- uid -> { rest, name, oid }: fuer das Fenster vor dem Verkauf
        fzRaten = tonumber(data.fzRaten) or 0, fzRest = tonumber(data.fzRest) or 0,
        kauf = math.max(0, tonumber(data.kauf) or 0), kz = tonumber(data.kz) or 0,
        zutrauen = tonumber(data.zutrauen),
        wunsch = type(data.wunsch) == "string" and data.wunsch or nil,      -- Wunschmaschine (Knopf im Laden)
    }
end

-- S: Sicht und Menue-Zeilen eines Hofs neu senden (nur bei Aenderung geht etwas ueber die Leitung)
function B.sende(farmId)
    -- Einstufung und Hofkredit-Spielraum vor dem Senden auf den Stand bringen (BankAkte.lua)
    if HW.isServer() and B.akte ~= nil then
        local ok, err = pcall(B.akte.auffrischen, farmId)
        if not ok then HW.warnOnce("akte:" .. tostring(farmId), "Bank: Akte nicht berechenbar: " .. tostring(err)) end
    end
    HW.net.setState(B.ID, farmId)
    HW.menu.push(farmId)
end

-- ------------------------------------------------------------------ Speichern und Laden (nur Server)

local function sortierteSchluessel(t)
    local keys = {}
    for k in pairs(t) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end

local function schreibeReihe(xml, basis, reihe)
    for i, monat in ipairs(sortierteSchluessel(reihe)) do
        local e = string.format("%s.m(%d)", basis, i - 1)
        setXMLInt(xml, e .. "#monat", monat)
        setXMLInt(xml, e .. "#wert", R.round(reihe[monat]))
    end
end

local function liesReihe(xml, basis)
    local reihe = {}
    local i = 0
    while true do
        local e = string.format("%s.m(%d)", basis, i)
        if not hasXMLProperty(xml, e) then break end
        local monat, wert = getXMLInt(xml, e .. "#monat"), getXMLInt(xml, e .. "#wert")
        if monat ~= nil and wert ~= nil then reihe[monat] = wert end
        i = i + 1
    end
    return reihe
end

function B.onSave(xml, key)
    B.gruender.save(xml, key)
    -- Kuendigungen aus geloeschten Hoefen (BankPfand.lua)
    if B.darlehen ~= nil then B.darlehen.savePersonen(xml, key) end
    for h, farmId in ipairs(sortierteSchluessel(B.farms)) do
        local st = B.farms[farmId]
        local k = string.format("%s.hof(%d)", key, h - 1)
        setXMLInt(xml, k .. "#id", farmId)
        setXMLInt(xml, k .. "#score", st.score)
        B.finanz.save(xml, k .. ".fahrzeuge", st)
        B.akte.save(xml, k, st)
        -- Wunschmaschine (BankWunsch.lua)
        if B.wunsch ~= nil then B.wunsch.save(xml, k, st) end
        if B.ziel ~= nil then B.ziel.save(xml, k, st) end
        if st.gruend ~= nil then
            setXMLInt(xml, k .. ".gruender#ab", st.gruend.ab)
            setXMLInt(xml, k .. ".gruender#aktiv", st.gruend.aktiv)
            setXMLString(xml, k .. ".gruender#wer", st.gruend.wer)
            setXMLBool(xml, k .. ".gruender#nein", st.gruend.nein == true)
            if st.gruend.normal then setXMLBool(xml, k .. ".gruender#normal", true) end
            if st.gruend.hilfe ~= nil then setXMLString(xml, k .. ".gruender#hilfe", st.gruend.hilfe) end
            if st.gruend.kauf ~= nil then setXMLString(xml, k .. ".gruender#kauf", HW.codec.encode(st.gruend.kauf)) end
            if st.gruend.geschenk ~= nil then setXMLString(xml, k .. ".gruender#geschenk", HW.codec.encode(st.gruend.geschenk)) end
            if st.gruend.d ~= nil then setXMLString(xml, k .. ".gruender#darlehen", HW.codec.encode(st.gruend.d)) end
        end
        setXMLInt(xml, k .. "#spielMin", st.spielMin or 0)
        setXMLInt(xml, k .. "#scoreJahr", st.scoreJahr)
        setXMLInt(xml, k .. "#scorePlus", st.scorePlus)
        setXMLInt(xml, k .. "#getilgt", st.getilgt)
        setXMLBool(xml, k .. "#gesaet", st.gesaet)
        setXMLInt(xml, k .. "#schnitt", st.schnitt)
        setXMLInt(xml, k .. "#monate", st.monate)
        setXMLBool(xml, k .. "#sperre", st.sperre)
        setXMLBool(xml, k .. "#minusGesehen", st.minusGesehen)
        setXMLBool(xml, k .. "#zukaufRein", st.zukaufRein == true)
        setXMLInt(xml, k .. "#steuerGewarnt", st.steuerGewarnt)
        setXMLString(xml, k .. "#antwort", st.antwort)
        setXMLInt(xml, k .. "#antwortMonat", st.antwortMonat)
        setXMLInt(xml, k .. "#zinsSoll", st.zinsSoll)
        setXMLInt(xml, k .. "#zinsHaben", st.zinsHaben)
        setXMLString(xml, k .. "#zinsHabenGrund", st.zinsHabenGrund)
        setXMLInt(xml, k .. "#ueber", st.ueber)
        setXMLBool(xml, k .. "#warn", st.warn)
        setXMLBool(xml, k .. ".dispo#bewilligt", st.dispo.bewilligt)
        setXMLInt(xml, k .. ".dispo#rahmen", st.dispo.rahmen)
        setXMLInt(xml, k .. ".dispo#seit", st.dispo.seit)
        setXMLInt(xml, k .. ".dispo#sperrBis", st.dispo.sperrBis)
        setXMLInt(xml, k .. ".dispo#neu", st.dispo.neu or -1)
        setXMLInt(xml, k .. ".dispo#ab", st.dispo.ab or 0)
        setXMLInt(xml, k .. ".dispo#antragMonat", st.dispo.antragMonat or -1)
        B.post.save(xml, k, st)
        setXMLInt(xml, k .. ".mahn#stufe", st.mahn.stufe)
        setXMLInt(xml, k .. ".mahn#minusMonate", st.mahn.minusMonate)
        setXMLBool(xml, k .. ".mahn#still", st.mahn.still == true)       -- Stillstand (BankVerzug.lua)
        -- Mahnleiter: Monate ohne Besuch, Ratenplan statt Versteigerung, wer zum Hof gehoert
        setXMLInt(xml, k .. ".mahn#weg", st.mahn.weg or 0)
        setXMLInt(xml, k .. ".mahn#luecke", st.mahn.luecke or 0)
        if st.mahn.leute ~= nil then setXMLString(xml, k .. ".mahn#leute", st.mahn.leute) end
        setXMLInt(xml, k .. ".festgelder#naechsteNr", st.festgeldNr)
        for i, fg in ipairs(st.festgeld) do
            local e = string.format("%s.festgelder.festgeld(%d)", k, i - 1)
            setXMLInt(xml, e .. "#id", fg.id)
            setXMLInt(xml, e .. "#betrag", fg.betrag)
            setXMLInt(xml, e .. "#laufzeit", fg.laufzeit)
            setXMLInt(xml, e .. "#start", fg.start)
            setXMLInt(xml, e .. "#ende", fg.ende)
            setXMLInt(xml, e .. "#satz100", fg.satz100)
        end
        for i, loanId in ipairs(sortierteSchluessel(st.kredite)) do
            local kr = st.kredite[loanId]
            local e = string.format("%s.kredite.kredit(%d)", k, i - 1)
            setXMLInt(xml, e .. "#id", loanId)
            setXMLInt(xml, e .. "#betrag", kr.betrag)
            setXMLInt(xml, e .. "#raten", kr.raten)
            setXMLInt(xml, e .. "#restD", kr.restD)
            setXMLInt(xml, e .. "#start", kr.start)
            setXMLBool(xml, e .. "#fz", kr.fz == true)
            setXMLString(xml, e .. "#uid", kr.uid or "")
            setXMLString(xml, e .. "#name", kr.name or "")
            setXMLInt(xml, e .. "#bis", kr.bis or 0)
            setXMLBool(xml, e .. "#fertig", kr.fertig == true)
            setXMLInt(xml, e .. "#fertigMonat", kr.fertigMonat or 0)
            if kr.hk == 1 then      -- bei unserer Bank aufgenommener Hofkredit
                setXMLString(xml, e .. "#hk", HW.codec.encode({ zweck = kr.zweck, gedeckt = kr.gedeckt, ungedeckt = kr.ungedeckt,
                    gebuehr = kr.gebuehr, wer = kr.wer, werId = kr.werId }))
            end
            -- DARLEHEN 1.2.0: Zweckbindung (fehlt in alten Staenden: keine Bindung)
            if type(kr.bind) == "table" then setXMLString(xml, e .. "#bind", HW.codec.encode(kr.bind)) end
        end
        if type(st.hkAngebot) == "table" then setXMLString(xml, k .. "#hkAngebot", HW.codec.encode(st.hkAngebot)) end
        schreibeReihe(xml, k .. ".einnahmen", st.einnahmen)
        schreibeReihe(xml, k .. ".netto", st.netto)
    end
end

-- Defensiv lesen: fehlende Felder bekommen den Startwert. version = Version des Abschnitts.
function B.onLoad(xml, key, version)
    B.farms = {}
    B.gruender.load(xml, key)
    if B.darlehen ~= nil then B.darlehen.loadPersonen(xml, key) end
    local h = 0
    while true do
        local k = string.format("%s.hof(%d)", key, h)
        if not hasXMLProperty(xml, k) then break end
        local farmId = getXMLInt(xml, k .. "#id")
        if farmId ~= nil and farmId > 0 then
            local st = B.neuerHof()
            st.score = R.clamp(getXMLInt(xml, k .. "#score") or R.SCORE_START, R.SCORE_MIN, R.SCORE_MAX)
            st.scoreJahr = getXMLInt(xml, k .. "#scoreJahr") or -1
            B.finanz.load(xml, k .. ".fahrzeuge", st)
            B.akte.load(xml, k, st)
            if B.wunsch ~= nil then B.wunsch.load(xml, k, st) end      -- Wunschmaschine
            if B.ziel ~= nil then B.ziel.load(xml, k, st) end
            local ab = getXMLInt(xml, k .. ".gruender#ab")
            if ab ~= nil then       -- fehlt bei Hoefen aus aelteren Staenden: sie werden nie nachtraeglich Gruender
                st.gruend = { ab = ab, aktiv = getXMLInt(xml, k .. ".gruender#aktiv") or 0,
                    wer = getXMLString(xml, k .. ".gruender#wer") or "", nein = getXMLBool(xml, k .. ".gruender#nein") == true }
                st.gruend.normal = getXMLBool(xml, k .. ".gruender#normal") == true or nil
                st.gruend.hilfe = getXMLString(xml, k .. ".gruender#hilfe")
                local kauf = getXMLString(xml, k .. ".gruender#kauf")
                if kauf ~= nil then
                    local ok, t = pcall(HW.codec.decode, kauf)
                    if ok and type(t) == "table" then st.gruend.kauf = t end
                end
                local geschenk = getXMLString(xml, k .. ".gruender#geschenk")
                if geschenk ~= nil then
                    local ok, t = pcall(HW.codec.decode, geschenk)
                    if ok and type(t) == "table" then st.gruend.geschenk = t end
                end
                local d = getXMLString(xml, k .. ".gruender#darlehen")
                if d ~= nil then st.gruend.d = B.darlehen.lesen(d) end
            end
            st.spielMin = getXMLInt(xml, k .. "#spielMin") or 0
            st.scorePlus = getXMLInt(xml, k .. "#scorePlus") or 0
            st.getilgt = getXMLInt(xml, k .. "#getilgt") or 0
            st.gesaet = getXMLBool(xml, k .. "#gesaet") == true
            st.schnitt = getXMLInt(xml, k .. "#schnitt") or 0
            st.monate = getXMLInt(xml, k .. "#monate") or 0
            st.sperre = getXMLBool(xml, k .. "#sperre") == true
            st.minusGesehen = getXMLBool(xml, k .. "#minusGesehen") == true
            st.zukaufRein = getXMLBool(xml, k .. "#zukaufRein") == true
            st.steuerGewarnt = getXMLInt(xml, k .. "#steuerGewarnt") or 0
            st.antwort = getXMLString(xml, k .. "#antwort") or ""
            st.antwortMonat = getXMLInt(xml, k .. "#antwortMonat") or 0
            st.zinsSoll = getXMLInt(xml, k .. "#zinsSoll") or 0
            st.zinsHaben = getXMLInt(xml, k .. "#zinsHaben") or 0
            st.zinsHabenGrund = getXMLString(xml, k .. "#zinsHabenGrund") or ""
            st.ueber = getXMLInt(xml, k .. "#ueber") or 0
            st.warn = getXMLBool(xml, k .. "#warn") == true
            st.dispo.bewilligt = getXMLBool(xml, k .. ".dispo#bewilligt") == true
            st.dispo.rahmen = getXMLInt(xml, k .. ".dispo#rahmen") or 0
            st.dispo.seit = getXMLInt(xml, k .. ".dispo#seit") or 0
            st.dispo.sperrBis = getXMLInt(xml, k .. ".dispo#sperrBis") or 0
            local dNeu = getXMLInt(xml, k .. ".dispo#neu") or -1
            st.dispo.neu = dNeu >= 0 and dNeu or nil
            st.dispo.ab = getXMLInt(xml, k .. ".dispo#ab") or 0
            st.dispo.antragMonat = getXMLInt(xml, k .. ".dispo#antragMonat") or -1
            B.post.load(xml, k, st)
            st.mahn.stufe = R.clamp(getXMLInt(xml, k .. ".mahn#stufe") or 0, 0, 5)
            st.mahn.minusMonate = getXMLInt(xml, k .. ".mahn#minusMonate") or 0
            st.mahn.still = getXMLBool(xml, k .. ".mahn#still") == true
            st.mahn.weg = getXMLInt(xml, k .. ".mahn#weg") or 0
            st.mahn.luecke = getXMLInt(xml, k .. ".mahn#luecke") or 0
            st.mahn.leute = getXMLString(xml, k .. ".mahn#leute")
            st.festgeldNr = getXMLInt(xml, k .. ".festgelder#naechsteNr") or 0
            local i = 0
            while true do
                local e = string.format("%s.festgelder.festgeld(%d)", k, i)
                if not hasXMLProperty(xml, e) then break end
                local fg = {
                    id = getXMLInt(xml, e .. "#id") or (i + 1),
                    betrag = getXMLInt(xml, e .. "#betrag") or 0,
                    laufzeit = getXMLInt(xml, e .. "#laufzeit") or 12,
                    start = getXMLInt(xml, e .. "#start") or 0,
                    ende = getXMLInt(xml, e .. "#ende") or 0,
                    satz100 = getXMLInt(xml, e .. "#satz100") or 0,
                }
                if fg.betrag > 0 then
                    st.festgeld[#st.festgeld + 1] = fg
                    if fg.id > st.festgeldNr then st.festgeldNr = fg.id end
                end
                i = i + 1
            end
            i = 0
            while true do
                local e = string.format("%s.kredite.kredit(%d)", k, i)
                if not hasXMLProperty(xml, e) then break end
                local loanId = getXMLInt(xml, e .. "#id")
                if loanId ~= nil then
                    local uid = getXMLString(xml, e .. "#uid") or ""
                    local name = getXMLString(xml, e .. "#name") or ""
                    st.kredite[loanId] = {
                        betrag = getXMLInt(xml, e .. "#betrag") or 0,
                        raten = getXMLInt(xml, e .. "#raten") or 0,
                        restD = getXMLInt(xml, e .. "#restD") or 0,
                        start = getXMLInt(xml, e .. "#start") or 0,
                        fz = getXMLBool(xml, e .. "#fz") == true,
                        uid = uid ~= "" and uid or nil,
                        name = name ~= "" and name or nil,
                        bis = getXMLInt(xml, e .. "#bis") or 0,
                        fertig = getXMLBool(xml, e .. "#fertig") == true,
                        fertigMonat = getXMLInt(xml, e .. "#fertigMonat") or 0,
                    }
                    local text = getXMLString(xml, e .. "#hk")
                    if type(text) == "string" and text ~= "" then
                        local m = HW.codec.decode(text)
                        local kr = st.kredite[loanId]
                        kr.hk = 1       -- auch mit kaputten Zusatzdaten bleibt er ein Hofkredit unserer Bank
                        if type(m) == "table" then
                            kr.zweck, kr.wer, kr.werId = tonumber(m.zweck), m.wer, m.werId
                            kr.gedeckt, kr.ungedeckt, kr.gebuehr = tonumber(m.gedeckt), tonumber(m.ungedeckt), tonumber(m.gebuehr)
                        end
                    end
                    -- DARLEHEN 1.2.0: Zweckbindung
                    local bindText = getXMLString(xml, e .. "#bind")
                    local bind = type(bindText) == "string" and bindText ~= "" and HW.codec.decode(bindText) or nil
                    if type(bind) == "table" and type(bind.soll) == "number" and type(bind.ab) == "number" then
                        for _, name in ipairs({ "gebaut", "verkauft", "zurueck", "beanstandet" }) do
                            bind[name] = tonumber(bind[name]) or 0
                        end
                        st.kredite[loanId].bind = bind
                    end
                end
                i = i + 1
            end
            st.einnahmen = liesReihe(xml, k .. ".einnahmen")
            st.netto = liesReihe(xml, k .. ".netto")
            local angebot = getXMLString(xml, k .. "#hkAngebot")
            angebot = type(angebot) == "string" and angebot ~= "" and HW.codec.decode(angebot) or nil
            st.hkAngebot = type(angebot) == "table" and angebot or nil
            B.farms[farmId] = st
        end
        h = h + 1
    end
end

-- ------------------------------------------------------------------ reconcile und Abbau (nur Server)

-- Drei Spielstand-Dateien koennen auseinanderlaufen (Backup-Mischmasch): Waisen in beide Richtungen aufloesen.
function B.reconcile(ctx)
    local mgr = B.manager()
    if mgr == nil or mgr.repository == nil then
        HW.log(B.ID, "reconcile: BankCredit-Bestand nicht erreichbar - nichts abgeglichen")
        return
    end
    for _, farmId in ipairs(sortierteSchluessel(B.farms)) do
        local st = B.farms[farmId]
        B.finanz.reconcile(farmId, st)
        local vorhanden = {}
        for _, loan in pairs(B.kredite(farmId, mgr.repository)) do vorhanden[loan.id] = loan end
        -- Markierung ohne Kredit
        for _, loanId in ipairs(sortierteSchluessel(st.kredite)) do
            local kr = st.kredite[loanId]
            if vorhanden[loanId] == nil then
                if not kr.fertig then
                    HW.log(B.ID, string.format("reconcile: Hof %d, Kredit %d steht bei Hofwirtschaft, fehlt aber bei BankCredit - Eintrag entfernt", farmId, loanId))
                end
                st.kredite[loanId] = nil
            end
        end
        -- Kredit ohne Markierung: als Altbestand aufnehmen (bisher gezahlte Raten zaehlen mit)
        B.altkredite(farmId)
    end
end

-- hwAbbau: eigenen Zustand aufloesen. BankCredits Daten bleiben unberuehrt (die Haken reichen danach durch).
function B.teardown(ctx)
    if not HW.isServer() then return end
    local monat = HW.month()
    for _, farmId in ipairs(sortierteSchluessel(B.farms)) do
        local st = B.farms[farmId]
        B.finanz.teardown(farmId, st)
        for _, fg in ipairs(st.festgeld) do
            local gelaufen = R.clamp(monat - fg.start, 0, fg.laufzeit)
            local zins = R.festgeldZins(fg.betrag, fg.satz100 / 100, gelaufen)
            HW.money.book(farmId, fg.betrag, "bank_festgeld")
            if zins > 0 then HW.money.book(farmId, zins, "bank_zinsertrag") end
            HW.log(B.ID, string.format("Abbau: Hof %d, Festgeld %d ausgezahlt (%d + %d Zins)", farmId, fg.id, fg.betrag, zins))
        end
        local fz = 0
        for _, kr in pairs(st.kredite) do
            if kr.fz then fz = fz + 1 end
        end
        if fz > 0 then HW.log(B.ID, string.format("Abbau: Hof %d, %d Fahrzeugkredit-Markierungen verworfen (die Kredite bleiben bei BankCredit)", farmId, fz)) end
        if st.dispo.bewilligt or st.sperre or st.mahn.stufe > 0 then
            HW.log(B.ID, string.format("Abbau: Hof %d, Dispo/Mahnstufe/Kreditsperre aufgehoben", farmId))
        end
    end
    B.farms = {}
end

-- Eintrag fuer einen Kredit, den BankCredit fuehrt. Schon gezahlte Raten zaehlen mit.
function B.kreditEintrag(loan, monat)
    local dauer, rest = loan.duration or 0, loan.restDuration or 0
    return {
        betrag = R.round(loan.amount or 0),
        raten = math.max(0, dauer - rest),
        restD = rest,
        start = monat - math.max(0, dauer - rest),
        fz = false, uid = nil, name = nil, bis = 0, fertig = false, fertigMonat = 0,
    }
end
