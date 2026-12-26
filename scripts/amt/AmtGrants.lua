-- FS25_Hofwirtschaft - Amt (Modul 3): Zuschuss-Verfahren (A1) und Nachweise mit Nachfrist (A3-light).
-- Gilt nur fuer RedTapes Gebaeude-Zuschuesse (Bauplan 3 "Nicht tun": keine eigenen Antragsarten in RTs Liste).
--
-- Was hier anders ist als in RedTape (Quelle: GrantSystem.lua 1.0.3.0):
--   * RT wuerfelt die Zusage (50-60 %) und laesst sie nie verfallen. HW entscheidet vor processGrantApplications
--     anhand von drei Nachweisen aus dem Spielstand. Alle erfuellt = Zusage, sonst eine Nachfrist, dann Ablehnung
--     mit dem echten Grund.
--   * Der Server prueft den Antrag in RT gar nicht (GrantApplicationEvent.lua:34-43). HW huellt RTGrantApplicationEvent.run
--     und entscheidet VOR dem Weitersenden an die Clients - sonst buchen die Clients die Gebuehr lokal.
--   * Ablehnungsgruende laufen NICHT ueber ein eigenes Ereignis (verboten), sondern stehen (rot) in der
--     Sammelmeldung am Monatswechsel und in der Meldungsliste. RTs eigener Protokolleintrag
--     (rt_grant_rejected_notification) kommt zusaetzlich und nennt keinen Grund.
-- UNGETESTET im Spiel: alle Haken, die Statusereignisse, der Weg der Meldungen.

HW.amt = HW.amt or {}
local A = HW.amt
local R = A.rules
local S = A.S

A.grants = {}
local G = A.grants

local unpackFn = unpack or table.unpack

G.DEFAULT_STATUS = { PENDING = 1, APPROVED = 2, REJECTED = 3, COMPLETE = 4 }

-- ------------------------------------------------------------------ Zugriff auf RedTape und BankCredit

function G.statusIds()
    local cls = HW.access.env(HW.access.RT, "RTGrantSystem")
    if type(cls) == "table" and type(cls.STATUS) == "table" then return cls.STATUS end
    return G.DEFAULT_STATUS
end

function G.system()
    local rt = HW.access.rt()
    if rt == nil then return nil end
    return rt.GrantSystem
end

-- Statusaenderung ueber RedTapes eigenes Ereignis (laeuft auf Server und allen Clients)
function G.sendStatus(grant, status, amount)
    local ev = HW.access.env(HW.access.RT, "RTGrantStatusUpdateEvent")
    if type(ev) ~= "table" or g_client == nil then
        HW.warnOnce("amt:statusevent", "Zuschuss-Status kann nicht gesendet werden (RTGrantStatusUpdateEvent fehlt)")
        return false
    end
    local ok, err = pcall(function()
        g_client:getServerConnection():sendEvent(ev.new(grant.farmId, grant.id, status, amount or 0))
    end)
    if not ok then
        HW.warnOnce("amt:statusevent2", "Zuschuss-Status senden scheitert: " .. tostring(err))
        return false
    end
    return true
end

-- ------------------------------------------------------------------ Nachweise sammeln

-- offene Verwarnungen (RT-Richtlinien), die Bussgeld-Vorstufe. Bussgelder selbst werden sofort gebucht.
function G.verwarnungen(farmId)
    local n = 0
    pcall(function()
        local rt = HW.access.rt()
        for _, w in pairs(rt.PolicySystem.warnings or {}) do
            if w.farmId == farmId and (w.warningCount or 0) > 0 then n = n + 1 end
        end
    end)
    return n
end

-- Mahnstufe der Bank (Modul 4). Es gibt noch keinen Kern-Dienst dafuer: siehe KERN-WUNSCH.md.
-- Liefert 0, solange kein Bank-Modul eine Stufe meldet.
function G.mahnstufe(farmId)
    local v = 0
    pcall(function()
        if HW.facts ~= nil and type(HW.facts.get) == "function" then
            v = tonumber(HW.facts.get("mahnstufe", farmId)) or 0
        end
    end)
    return v
end

-- freier Kreditrahmen: was die Bank der Hofwirtschaft meldet (HW.facts "hofkreditRahmen"), sonst BankCredit
-- (Sicherheiten + Einkommen - Schulden). 0 ohne beides. Die Zahl selbst wird nirgends angezeigt.
function G.kreditrahmen(farmId)
    local v = nil
    pcall(function()
        if HW.facts ~= nil then v = tonumber(HW.facts.get("hofkreditRahmen", farmId)) end
    end)
    if v ~= nil then return v end
    v = 0
    pcall(function()
        local bc = HW.access.bc()
        if bc ~= nil then
            v = bc.creditService:getBorrowerLimit(farmId, bc.repository) or 0
        end
    end)
    return v
end

-- eigenes Land in Hektar (Felder, die dem Hof gehoeren)
function G.flaecheHa(farmId)
    local sum = 0
    pcall(function()
        for _, farmland in pairs(g_farmlandManager.farmlands or {}) do
            if farmland.farmId == farmId and farmland.field ~= nil then
                sum = sum + (farmland.field:getAreaHa() or 0)
            end
        end
    end)
    return sum
end

function G.cfgNachweise()
    return { anteilProzent = A.cfg("A3", "eigenanteilProzent", 50), mindestHa = A.cfg("A3", "mindestflaecheHa", 5) }
end

function G.gather(farmId, bausumme)
    return {
        verwarnungen = G.verwarnungen(farmId),
        mahnstufe = G.mahnstufe(farmId),
        konto = A.balance(farmId),
        rahmen = G.kreditrahmen(farmId),
        bausumme = bausumme or 0,
        flaecheHa = G.flaecheHa(farmId),
    }
end

-- ------------------------------------------------------------------ Aussicht: Werte aus dem Spielstand

-- Tiere des Hofs (Huehner zaehlen ein Fuenftel); Zaehlweise wie in richtlinien/RLDaten.lua
function G.tiere(farmId)
    local n = 0
    pcall(function()
        for _, h in pairs(g_currentMission.husbandrySystem.placeables or {}) do
            if not h.isDeleted and h:getOwnerFarmId() == farmId then
                local k = tonumber(h:getNumOfAnimals()) or 0
                local art = nil
                pcall(function() art = g_currentMission.animalSystem:getTypeByIndex(h:getAnimalTypeIndex()).name end)
                if art == "CHICKEN" then k = k / 5 end
                n = n + k
            end
        end
    end)
    return n
end

function G.fabriken(farmId)
    local n = 0
    pcall(function()
        for _, o in pairs(g_currentMission.placeableSystem.placeables or {}) do
            local besitzer = o.ownerFarmId
            if type(o.getOwnerFarmId) == "function" then besitzer = o:getOwnerFarmId() end
            if besitzer == farmId and o.spec_productionPoint ~= nil and o.spec_productionPoint.productionPoint ~= nil then n = n + 1 end
        end
    end)
    return n
end

-- Bank: zuerst die Tatsache des Kerns, sonst nur lesend aus der Akte (legt nichts an). Fehlt beides: 0.
local function bankWert(farmId, tatsache, feld)
    local v = nil
    pcall(function() v = tonumber(HW.facts.get(tatsache, farmId)) end)
    if v == nil then
        pcall(function() v = tonumber(HWBank.farms[farmId].bon[feld]) end)
    end
    return v or 0
end

function G.fruehere(farmId, monat)
    local n = 0
    for _, m in ipairs(S.bauHist[farmId] or {}) do
        if monat - m < R.AUSSICHT.frueherMonate then n = n + 1 end
    end
    return n
end

function G.thema(xmlFile)
    local kat = nil
    pcall(function()
        local item = g_storeManager:getItemByXMLFilename(xmlFile)
        kat = item.categoryName or (item.categoryNames or {})[1]
    end)
    local thema, bekannt = R.thema(kat)
    if not bekannt then
        HW.warnOnce("amt:kategorie:" .. tostring(kat), "Zuschuss: unbekannte Gebaeude-Kategorie " .. tostring(kat) .. " - zaehlt als sonst")
    end
    return thema, kat
end

-- alles, was die Aussicht braucht; inp = G.gather(farmId, bausumme)
function G.aussichtInp(farmId, inp, thema, monat)
    return { thema = thema, tiere = G.tiere(farmId), ha = inp.flaecheHa, fabriken = G.fabriken(farmId),
        alter = bankWert(farmId, "betriebsAlter", "alter"), bankStufe = bankWert(farmId, "bankStufe", "stufe"),
        konto = inp.konto, rahmen = inp.rahmen, bausumme = inp.bausumme, fruehere = G.fruehere(farmId, monat),
        verwarnungen = inp.verwarnungen, mahnstufe = inp.mahnstufe }
end

-- fester Zufall je Spielstand, Hof, Antrag und Pruefmonat: Neuladen wuerfelt nicht neu
function G.zufall(grant, salz)
    local saat = ""
    pcall(function()
        local mi = g_currentMission.missionInfo
        saat = tostring(mi.creationDate) .. "|" .. tostring(mi.mapId)
    end)
    local Q = HWBankBonitaet
    if Q == nil then return salz == "bau" and 0.45 or 0.5 end      -- ohne Bank-Modul-Dateien (nur in Tests): feste Werte
    return Q.zufall(saat, grant.farmId, grant.id, grant.assessmentMonth, salz)
end

-- Stand eines offenen Antrags heute (fuer Entscheidung, Meldung und Seite)
function G.lage(grant, monat)
    local inp = G.gather(grant.farmId, grant.price)
    local alt = R.nachweise(inp, G.cfgNachweise())
    local thema, kat = G.thema(grant.xmlFile)
    local a = R.aussicht(G.aussichtInp(grant.farmId, inp, thema, monat))
    local s = S.grants[grant.id]
    local bestand = s == nil or not s.neu
    local frei = #a.sperre == 0
    -- neue Antraege: nur die Aussicht. Bestand: auch die alte Regel (alle drei Nachweise) oder ab 50 %
    local sicher
    if bestand then sicher = #R.offene(alt) == 0 or (frei and a.prozent >= R.AUSSICHT.bestandAb)
    else sicher = a.sicher end
    return { inp = inp, alt = alt, a = a, bestand = bestand, frei = frei, sicher = sicher, kategorie = kat }
end

local function wortCell(wort) return { key = "hw_amt_wort_" .. wort } end

-- ------------------------------------------------------------------ Texte zu den Nachweisen
-- Der Server schickt nur Schluessel und Zahlen; den Satz bildet der Spieler-PC in seiner Sprache.

local function zehntel(v) return math.floor((v or 0) * 10 + 0.5) / 10 end

function G.nachweisName(id)
    return "hw_amt_nw_" .. id
end

-- konkreter Grund MIT Loesung (Alltagssprache)
function G.grundText(c)
    if c.id == "verwarnung" then
        if (c.verwarnungen or 0) > 0 and (c.mahnstufe or 0) > 0 then
            return { key = "hw_amt_grund_verwarnung_mahnung", c.verwarnungen, c.mahnstufe }
        elseif (c.verwarnungen or 0) > 0 then
            return { key = "hw_amt_grund_verwarnung", c.verwarnungen }
        end
        return { key = "hw_amt_grund_mahnung", c.mahnstufe or 0 }
    elseif c.id == "eigenanteil" then
        return { key = "hw_amt_grund_eigenanteil", { geld = c.soll } }
    end
    return { key = "hw_amt_grund_flaeche", zehntel(c.ist), zehntel(c.soll) }
end

-- mehrere Teile (hoechstens drei) zu einer Zelle: "a, b" bzw. "Satz. Satz."
local function verbinde(art, teile)
    if #teile == 0 then return "" end
    if #teile == 1 then return teile[1] end
    local cell = { key = "hw_amt_" .. art .. "_" .. math.min(#teile, 3) }
    for i = 1, math.min(#teile, 3) do cell[i] = teile[i] end
    return cell
end

local function offenePruefungen(checks, offen)
    local want = {}
    for _, id in ipairs(offen) do want[id] = true end
    local list = {}
    for _, c in ipairs(checks) do
        if want[c.id] then list[#list + 1] = c end
    end
    return list
end

function G.offeneNamen(checks, offen)
    local names = {}
    for _, c in ipairs(offenePruefungen(checks, offen)) do names[#names + 1] = G.nachweisName(c.id) end
    return verbinde("liste", names)
end

function G.offeneGruende(checks, offen)
    local texts = {}
    for _, c in ipairs(offenePruefungen(checks, offen)) do texts[#texts + 1] = G.grundText(c) end
    return verbinde("saetze", texts)
end

-- ------------------------------------------------------------------ Entscheidung (Haken processGrantApplications)

function G.neuerZustand(grant)
    local s = { farm = grant.farmId, nachfristBis = 0, offen = {}, zusage = 0, verfall = 0, warnt = false }
    S.grants[grant.id] = s
    return s
end

function G.prozent(gs, farmId)
    local pct = nil
    pcall(function()
        local tier = gs ~= nil and HW.access.rt().PolicySystem:getProgressForFarm(farmId).tier or nil
        if tier ~= nil and gs.getGrantPercentageForTier ~= nil then pct = gs:getGrantPercentageForTier(tier) end
        if pct == nil and tier ~= nil then pct = R.ZUSAGE_PROZENT[tier] end
    end)
    return pct or 0.33
end

-- Grundwert fuer NEUE Antraege: die Mitte von RedTapes Spanne je Stufe (A 37,5 ... D 32,5 %), ohne RedTapes
-- math.random - so bleibt die Foerderhoehe beim Neuladen gleich
function G.prozentFest(farmId)
    local tier = nil
    pcall(function() tier = HW.access.rt().PolicySystem:getProgressForFarm(farmId).tier end)
    return R.ZUSAGE_PROZENT[tier] or R.ZUSAGE_PROZENT[4]
end

-- kleinste Bausumme, fuer die RedTape einen Zuschuss anbietet; nil, wenn nicht lesbar
function G.mindestPreis()
    local v = nil
    pcall(function() v = tonumber(HW.access.env(HW.access.RT, "RTGrantSystem").MIN_PRICE_FOR_GRANT) end)
    return v
end

function G.verfallFuer(monat)
    local v = R.verfallMonat(monat, A.cfg("A1", "zusageMonate", 6))
    if HW.intro("A1") then v = math.max(v, HW.settings.introEnd("A1") + 1) end
    return v
end

local function tippe(a)
    local texts = {}
    for _, id in ipairs(R.schwaechste(a.teile)) do
        texts[#texts + 1] = { key = id == "thema" and ("hw_amt_tipp_thema_" .. a.thema) or ("hw_amt_tipp_" .. id) }
    end
    if #texts < 2 then return texts[1] or "" end
    return { key = "hw_amt_saetze_2", texts[1], texts[2] }
end

-- ein Antrag: gibt die Entscheidung zurueck (fuer Tests)
-- Neue Antraege (Merker s.neu): allein die Aussicht (sicher ab 90 Punkten, sonst fester Zufall).
-- Antraege von vor dieser Fassung sind nie schlechter gestellt: alte Regel ODER Aussicht, ab 50 % ohne Zufall.
function G.processOne(gs, grant, monat)
    local st = G.statusIds()
    local s = S.grants[grant.id] or G.neuerZustand(grant)
    if monat < ((s.nachfristBis or 0) > 0 and s.nachfristBis or grant.assessmentMonth or 0) then
        return { typ = "warten", offen = {} }
    end
    local l = G.lage(grant, monat)
    local name = A.storeName(grant.xmlFile)
    local z = G.zufall(grant, "bau")
    local checks, d = l.alt, nil
    if l.sicher or (l.frei and z < l.a.prozent / 100) then
        d = { typ = "zusage", offen = {} }
    elseif not l.bestand and l.frei then
        d = { typ = "ablehnung", offen = {}, aussicht = true }
    else
        if not l.bestand then checks = l.a.checks end
        d = R.entscheide({ nachfristBis = (s.nachfristBis or 0) > 0 and s.nachfristBis or nil }, grant, checks, monat,
            { nachfristMonate = A.cfg("A3", "nachfristMonate", 1) })
    end
    HW.log("amt", string.format("Zuschuss %s Hof %s: Kategorie %s, Thema %s, Aussicht %d, Wurf %d, %s: %s", tostring(grant.id),
        tostring(grant.farmId), tostring(l.kategorie), tostring(l.a.thema), math.floor(l.a.prozent), math.floor(z * 100),
        l.bestand and "Bestand" or "neu", d.typ))

    if d.typ == "zusage" then
        local grundwert = l.bestand and G.prozent(gs, grant.farmId) or G.prozentFest(grant.farmId)
        local pct = R.foerderProzent(grundwert, G.zufall(grant, "hoehe"), l.bestand)
        local betrag = R.zusageBetrag(grant.price, pct)
        if G.sendStatus(grant, st.APPROVED, betrag) then
            s.zusage, s.verfall = monat, G.verfallFuer(monat)
            s.nachfristBis, s.offen, s.warnt = 0, {}, false
            local hist = S.bauHist[grant.farmId] or {}
            S.bauHist[grant.farmId] = hist
            table.insert(hist, monat)
            while #hist > 6 do table.remove(hist, 1) end
            HW.sammel(grant.farmId, "hw_amt_zusage", name, { geld = betrag }, "hw_amt_monat_" .. R.moyOf(s.verfall - 1))
            HW.log("amt", string.format("Zuschuss %s Hof %s: Zusage %d, gueltig bis Monat %d", tostring(grant.id), tostring(grant.farmId), betrag, s.verfall - 1))
        end
    elseif d.typ == "nachfrist" then
        s.nachfristBis, s.offen = d.bis, d.offen
        HW.sammel(grant.farmId, "hw_amt_nachfrist_warnung", name, G.offeneNamen(checks, d.offen),
            "hw_amt_monat_" .. R.moyOf(d.bis - 1), G.offeneGruende(checks, d.offen))
        HW.log("amt", string.format("Zuschuss %s Hof %s: Nachfrist bis Monat %d (offen: %s)", tostring(grant.id), tostring(grant.farmId), d.bis, table.concat(d.offen, ",")))
    else
        if G.sendStatus(grant, st.REJECTED, 0) then
            if d.aussicht then
                HW.sammel(grant.farmId, "hw_amt_abgelehnt_aussicht", name, R.rund5(l.a.prozent), tippe(l.a))
            else
                HW.sammel(grant.farmId, "hw_amt_abgelehnt", name, G.offeneGruende(checks, d.offen))
            end
            HW.log("amt", string.format("Zuschuss %s Hof %s: abgelehnt (%s)", tostring(grant.id), tostring(grant.farmId),
                d.aussicht and "Aussicht" or table.concat(d.offen, ",")))
            S.grants[grant.id] = nil
        end
    end
    A.push(grant.farmId)
    return d
end

-- Ersatz fuer RTGrantSystem:processGrantApplications. Nur Server, nur wenn A3 scharf ist.
function G.process(gs)
    local st = G.statusIds()
    local monat = HW.month()
    local ids = {}
    for id, grant in pairs(gs.grants or {}) do
        if grant.status == st.PENDING then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local ok, err = pcall(G.processOne, gs, gs.grants[id], monat)
        if not ok then HW.warnOnce("amt:process:" .. tostring(id), "Zuschuss " .. tostring(id) .. ": " .. tostring(err)) end
    end
end

-- ------------------------------------------------------------------ Haken

function G.hookProcess(orig, self, ...)
    if not HW.isServer() or not A.scharf("A3") then return orig(self, ...) end
    return G.process(self)
end

-- Stand der drei Nachweise fuer diese Bausumme, mit derselben Rechnung wie die Pruefung. Der Kreditrahmen wird nicht gezeigt:
-- beim Eigenanteil steht das Konto, ob es samt freiem Kredit reicht, sagt "erfuellt".
function G.stand(farmId, bausumme)
    local inp = G.gather(farmId, bausumme)
    local checks = R.nachweise(inp, G.cfgNachweise())
    return { verwarnung = checks[1], eigenanteil = checks[2], flaeche = checks[3], konto = math.max(0, math.floor(inp.konto or 0)) }
end

-- persoenliche Antwort beim Beantragen (wird nicht gespeichert)
function G.meldeStand(connection, farmId, grant)
    local l = G.lage(grant, HW.month())
    local soll = { geld = l.a.checks[2].soll }
    if l.sicher then
        HW.notifyTo(connection, farmId, "hinweis", "hw_amt_antrag_sicher", soll)
    else
        HW.notifyTo(connection, farmId, "hinweis", "hw_amt_antrag_aussicht",      -- ruhige Zeile: das Amt macht keine Fenster
            wortCell(l.a.wort), R.rund5(l.a.prozent), soll)
    end
end

-- Merker "mit dieser Fassung gestellt" an den eben angelegten Antraegen (wird mitgespeichert)
function G.merkeNeue(vorher)
    local gs = G.system()
    local neue = {}
    for id, grant in pairs((gs and gs.grants) or {}) do
        if not vorher[id] then
            local s = S.grants[id] or G.neuerZustand(grant)
            s.neu = true
            neue[#neue + 1] = grant
        end
    end
    return neue
end

-- Antrag eines Clients am Server: Fenster pruefen, bevor RT den Antrag an alle Clients weitergibt
function G.hookApplication(orig, self, connection, ...)
    if HW.isServer() and connection ~= nil and not connection:getIsServer() and A.scharf("A1") then
        local farmId = self.farmId
        local connFarm = HW.net.identify(connection)
        if connFarm ~= nil and connFarm ~= 0 and connFarm ~= farmId then
            HW.log("amt", string.format("Zuschuss-Antrag verworfen: Verbindung gehoert zu Hof %s, Antrag nennt Hof %s", tostring(connFarm), tostring(farmId)))
            return
        end
        local moy = HW.monthOfYear()
        if not R.fensterOffen(moy) then
            -- persoenliche Antwort nur an den Spieler, der gerade im Baumenue beantragt
            HW.notifyTo(connection, farmId, "hinweis", "hw_amt_antrag_zu", "hw_amt_monat_" .. R.naechsteOeffnung(moy))
            HW.log("amt", string.format("Zuschuss-Antrag Hof %s abgelehnt: Antragsfenster geschlossen (Monat %d)", tostring(farmId), moy))
            return
        end
    end
    local antrag = HW.isServer() and connection ~= nil and not connection:getIsServer() and A.scharf("A3")
    local vorher = {}
    if HW.isServer() then
        local gs = G.system()
        for id in pairs((gs and gs.grants) or {}) do vorher[id] = true end
    end
    local res = { orig(self, connection, ...) }
    if HW.isServer() then
        local ok, err = pcall(function()
            for _, grant in ipairs(G.merkeNeue(vorher)) do
                if antrag then G.meldeStand(connection, self.farmId, grant) end
            end
        end)
        if not ok then HW.warnOnce("amt:stand", "Zuschuss: Stand beim Antrag: " .. tostring(err)) end
    end
    return unpackFn(res)
end

-- Knopf im Bau-Bildschirm und Anzeige "antragsberechtigt": auf Server UND Client
function G.hookCanApply(orig, self, farmId, ...)
    local ok = orig(self, farmId, ...)
    if ok and A.scharf("A1") and not R.fensterOffen(HW.monthOfYear()) then return false end
    return ok
end

function G.install()
    local gsClass = HW.access.env(HW.access.RT, "RTGrantSystem")
    if type(gsClass) == "table" then
        HW.hooks.wrap(gsClass, "canFarmApplyForGrant", "amt", G.hookCanApply, { label = "RTGrantSystem.canFarmApplyForGrant" })
        if HW.isServer() then
            HW.hooks.wrap(gsClass, "processGrantApplications", "amt", G.hookProcess, { label = "RTGrantSystem.processGrantApplications" })
        end
    end
    local evClass = HW.access.env(HW.access.RT, "RTGrantApplicationEvent")
    if type(evClass) == "table" and HW.isServer() then
        HW.hooks.wrap(evClass, "run", "amt", G.hookApplication, { label = "RTGrantApplicationEvent.run" })
    end
end

-- ------------------------------------------------------------------ Monatslauf: Verfall, Fenster, Abgleich

function G.expire(gs, grant, s)
    local st = G.statusIds()
    local name = A.storeName(grant.xmlFile)
    if G.sendStatus(grant, st.REJECTED, 0) then
        HW.sammel(grant.farmId, "hw_amt_zusage_verfallen", name)
        HW.log("amt", string.format("Zuschuss %s Hof %s: Zusage verfallen (nicht gebaut bis Monat %d)", tostring(grant.id), tostring(grant.farmId), s.verfall - 1))
        S.grants[grant.id] = nil
    end
end

function G.onMonth(monat)
    local gs = G.system()
    if gs == nil then return end
    local st = G.statusIds()
    local ids = {}
    for id in pairs(gs.grants or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local grant = gs.grants[id]
        if grant.status == st.APPROVED then
            local s = S.grants[id]
            if s == nil then s = G.neuerZustand(grant) end
            if (s.zusage or 0) == 0 then
                -- Zusage aus der Zeit vor HW (oder von RTs Wuerfel in der Einfuehrung): Frist beginnt jetzt
                s.zusage, s.verfall = monat, G.verfallFuer(monat)
            end
            if A.scharf("A1") then
                local status = R.verfallStatus(s.verfall, monat)
                if status == "verfallen" then
                    G.expire(gs, grant, s)
                elseif status == "warnung" and not s.warnt then
                    s.warnt = true
                    HW.sammel(grant.farmId, "hw_amt_zusage_warnung", A.storeName(grant.xmlFile), "hw_amt_monat_" .. R.moyOf(s.verfall - 1))
                end
            end
        elseif grant.status == st.PENDING then
            if S.grants[id] == nil then G.neuerZustand(grant) end
        else
            S.grants[id] = nil      -- abgelehnt oder gebaut: nichts mehr zu fuehren
        end
    end
    for id in pairs(S.grants) do
        if gs.grants[id] == nil then S.grants[id] = nil end
    end
end

-- Hinweise zum Antragsfenster (Oeffnung, ein Monat vor Schluss) und zur Einfuehrung
function G.fensterHinweise(monat)
    if not HW.settings.isOn("A1") or HW.state() ~= "normal" then return end
    local moy = R.moyOf(monat)
    local intro = HW.intro("A1")
    for _, farmId in ipairs(A.farmIds()) do
        if intro then
            if A.einmal(farmId, "intro:A1", monat) then
                HW.sammel(farmId, "hw_core_einfuehrung", "hw_amt_monat_" .. R.moyOf(HW.settings.introEnd("A1")),
                    { key = "hw_amt_intro_a1", HW.anzahl(A.cfg("A1", "zusageMonate", 6), "hw_amt_n_monaten_1", "hw_amt_n_monaten") })
            end
        end
        -- Fenster auf/zu nur in die Meldungsliste: die Seite Bau-Zuschuesse zeigt es dauerhaft
        if R.FENSTER_OEFFNET[moy] then
            HW.notify(farmId, "still", "hw_amt_fenster_offen", "hw_amt_monat_" .. (moy + 1))
        elseif R.FENSTER_LETZTER[moy] and not intro then
            HW.notify(farmId, "still", "hw_amt_fenster_zu", "hw_amt_monat_" .. moy)
        end
    end
end

-- ------------------------------------------------------------------ Menue-Zeilen (Server)
-- Zeilenformat des Kerns (Vertrag v2): { Zelle1, Zelle2, Zelle3 }. Schluessel und Zahlen, keine fertigen Saetze.

local row = A.row

-- Warum ist der Knopf im Baumenue gerade gesperrt? Wie RTGrantSystem:canFarmApplyForGrant (GrantSystem.lua:360-385):
-- "antrag" (offen), "zusage" (zugesagt, noch nicht gebaut), "pause" (6 Monate nach dem gefoerderten Bau) oder nil
function G.sperrGrund(farmId)
    local grund = nil
    pcall(function()
        local st, monat = G.statusIds(), nil
        pcall(function() monat = HW.access.env(HW.access.RT, "RedTape").getCumulativeMonth() end)
        local pause = 6
        pcall(function() pause = HW.access.env(HW.access.RT, "RTGrantSystem").COOLDOWN_PERIOD_MONTHS or 6 end)
        for _, grant in pairs(G.system().grants) do
            if grant.farmId == farmId then
                if grant.status == st.PENDING then
                    grund = "antrag"
                elseif grant.status == st.APPROVED then
                    grund = grund or "zusage"
                elseif grant.status == st.COMPLETE and grant.completionMonth ~= nil and (monat or HW.month()) - grant.completionMonth < pause then
                    grund = grund or "pause"
                end
            end
        end
    end)
    return grund
end

function G.rows(farmId)
    local rows = {}
    if not HW.settings.isOn("A1") then
        rows[#rows + 1] = row("hw_amt_r_aus")
        return rows
    end
    local moy = HW.monthOfYear()
    if R.fensterOffen(moy) then
        local letzter = (moy <= 3) and 3 or 9
        rows[#rows + 1] = row("hw_amt_r_fenster", {}, { key = "hw_amt_r_fenster_offen", A.monthCell(letzter) })
    else
        rows[#rows + 1] = row("hw_amt_r_fenster", {}, { key = "hw_amt_r_fenster_zu", A.monthCell(R.naechsteOeffnung(moy)) })
    end
    rows[#rows + 1] = row("hw_amt_r_fenster_info", { HW.anzahl(A.cfg("A1", "zusageMonate", 6), "hw_amt_n_monat_1", "hw_amt_n_monate") })
    local mindest = G.mindestPreis()
    if mindest ~= nil then rows[#rows + 1] = row("hw_amt_r_mindest", {}, { geld = mindest }) end
    rows[#rows + 1] = row("hw_amt_r_wo")
    local grund = G.sperrGrund(farmId)
    if grund ~= nil then
        local r = row("hw_amt_r_belegt_" .. grund)
        r.farbe = "warnung"
        rows[#rows + 1] = r
    end

    -- So entscheidet das Amt: Pflicht, sichere Zusage, Aussicht je Thema (Stand heute), Foerderhoehe
    local inp = G.gather(farmId, 0)
    local checks = R.nachweise(inp, G.cfgNachweise())
    rows[#rows + 1] = row("hw_amt_r_amt_kopf")
    rows[#rows].kopf = true
    local c1 = checks[1]
    local function pruefzeile(ok, key, args)
        local r = row(key, args, ok and "hw_amt_erfuellt" or "hw_amt_nicht_erfuellt")
        r.farbe = ok and "gut" or "schlecht"
        return r
    end
    local nwKey, nwArgs = "hw_amt_r_nw_verwarnung_ok", {}
    if not c1.ok then
        local w, m = c1.verwarnungen or 0, c1.mahnstufe or 0
        if m <= 0 then nwKey, nwArgs = "hw_amt_r_nw_verwarnung_offen", { w }
        elseif w <= 0 then nwKey, nwArgs = "hw_amt_r_nw_mahnung_offen", { m }
        else nwKey, nwArgs = "hw_amt_r_nw_beides_offen", { w, m } end
    end
    rows[#rows + 1] = pruefzeile(c1.ok, nwKey, nwArgs)
    local anteil = row("hw_amt_r_pflicht_eigen", { R.AUSSICHT.anteilProzent }, "hw_amt_beim_antrag")
    anteil.farbe = "grau"
    rows[#rows + 1] = anteil
    rows[#rows + 1] = row("hw_amt_r_hebt")
    rows[#rows + 1] = row("hw_amt_r_senkt")
    for _, thema in ipairs(R.THEMEN) do
        local ai = G.aussichtInp(farmId, inp, thema, HW.month())
        ai.konto, ai.rahmen, ai.bausumme = 1, 0, 1      -- gerechnet mit vollem eigenem Geld
        local a = R.aussicht(ai)
        local wert = { key = "hw_amt_r_etwa", wortCell(a.wort), R.rund5(a.prozent) }
        if a.sicher and c1.ok then wert = "hw_amt_r_wert_sicher" end
        rows[#rows + 1] = row("hw_amt_r_thema_" .. thema, {}, wert)
    end
    rows[#rows + 1] = row("hw_amt_r_heute")
    rows[#rows + 1] = row("hw_amt_r_hoehe", { R.rund5(R.PCT_MIN * 100), R.rund5(R.PCT_MAX * 100) })

    -- laufende Antraege des Hofs
    local gs = G.system()
    if gs ~= nil then
        local st = G.statusIds()
        local ids = {}
        for id, grant in pairs(gs.grants or {}) do
            if grant.farmId == farmId and (grant.status == st.PENDING or grant.status == st.APPROVED) then ids[#ids + 1] = id end
        end
        table.sort(ids)
        if #ids > 0 then
            rows[#rows + 1] = row("hw_amt_r_laufend")
            rows[#rows].kopf = true
        end
        for _, id in ipairs(ids) do
            local grant, s = gs.grants[id], S.grants[id] or {}
            local name = A.storeName(grant.xmlFile)
            if grant.status == st.APPROVED then
                local bis = (s.verfall or 0) > 0 and A.monthCell(R.moyOf(s.verfall - 1)) or "-"
                rows[#rows + 1] = row("hw_amt_r_zusage", { name, { geld = grant.amount or 0 }, bis })
            elseif (s.nachfristBis or 0) > 0 then
                local offen = {}
                for _, oid in ipairs(s.offen or {}) do offen[#offen + 1] = "hw_amt_nw_" .. oid end
                -- die Namen der offenen Nachweise stehen als Schluessel dahinter (Zelle 2 und 3)
                rows[#rows + 1] = row("hw_amt_r_nachfrist", { name, A.monthCell(R.moyOf(s.nachfristBis - 1)) }, offen[1] or "", offen[2] or "")
            else
                rows[#rows + 1] = row("hw_amt_r_pruefung", { name, A.monthCell(R.moyOf(grant.assessmentMonth or HW.month())) })
            end
            if grant.status == st.PENDING then
                local l = G.lage(grant, HW.month())
                local wert = { key = "hw_amt_r_etwa", wortCell(l.a.wort), R.rund5(l.a.prozent) }
                if l.sicher then wert = "hw_amt_r_wert_sicher" end
                local r = row("hw_amt_r_aussicht", {}, wert)
                r.farbe = (l.sicher or l.a.prozent >= 55) and "gut" or "grau"
                rows[#rows + 1] = r
                if l.bestand and l.sicher and #R.offene(l.alt) > 0 then rows[#rows + 1] = row("hw_amt_r_bestand") end
                local v, e = l.a.checks[1], l.a.checks[2]
                rows[#rows + 1] = pruefzeile(v.ok, "hw_amt_r_stand_verwarnung", { v.verwarnungen, v.mahnstufe })
                rows[#rows + 1] = pruefzeile(e.ok, "hw_amt_r_stand_eigenanteil",
                    { { geld = math.max(0, math.floor(l.inp.konto or 0)) }, { geld = e.soll } })
                if l.bestand and not l.sicher then      -- nur fuer Antraege von vor der neuen Regel zaehlt noch die Feldflaeche
                    local f = row("hw_amt_r_stand_sicherha", { zehntel(l.alt[3].ist), zehntel(l.alt[3].soll) })
                    f.farbe = l.alt[3].ok and "gut" or "grau"
                    rows[#rows + 1] = f
                end
                local t = l.a.teile
                local function teil(key, wertTeil, max)
                    local q = wertTeil / max
                    rows[#rows + 1] = row(key, {}, q >= 0.75 and "hw_amt_teil_stark" or (q >= 0.35 and "hw_amt_teil_mittel" or "hw_amt_teil_schwach"))
                end
                teil("hw_amt_r_teil_thema", t.thema, 30)
                teil("hw_amt_r_teil_alter", t.alter, 10)
                teil("hw_amt_r_teil_eigen", t.eigen, 20)
                teil("hw_amt_r_teil_bank", t.bank, 10)
                rows[#rows + 1] = row("hw_amt_r_teil_frueher", {}, t.frueher < 0 and "hw_amt_teil_abzug" or "hw_amt_teil_keine")
            end
        end
    end
    return rows
end

-- Faelligkeiten fuer die Uebersicht (B12): { {monat=, text=, betrag=} }; text ist ein Schluessel oder { key = ... }
function G.due(farmId)
    local list = {}
    local gs = G.system()
    if gs == nil then return list end
    local st = G.statusIds()
    local ids = {}
    for id in pairs(gs.grants or {}) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local grant = gs.grants[id]
        local s = S.grants[id]
        if grant.farmId == farmId and s ~= nil then
            if grant.status == st.APPROVED and (s.verfall or 0) > 0 then
                list[#list + 1] = { monat = s.verfall - 1, text = { key = "hw_amt_due_verfall", A.storeName(grant.xmlFile) }, betrag = 0,
                    offen = A.scharf("A1") and { bis = s.verfall - 1, text = { key = "hw_amt_offen_verfall", A.storeName(grant.xmlFile) },
                        folge = "hw_amt_offen_verfall_folge", ort = "hw_core_offen_ort_hof" } or nil }
            elseif grant.status == st.PENDING and (s.nachfristBis or 0) > 0 then
                list[#list + 1] = { monat = s.nachfristBis - 1, text = { key = "hw_amt_due_nachfrist", A.storeName(grant.xmlFile) }, betrag = 0,
                    offen = { bis = s.nachfristBis - 1, text = { key = "hw_amt_offen_nachfrist", A.storeName(grant.xmlFile) },
                        folge = "hw_amt_offen_nachfrist_folge", ort = "hw_core_offen_ort_hof" } }
            end
        end
    end
    return list
end
