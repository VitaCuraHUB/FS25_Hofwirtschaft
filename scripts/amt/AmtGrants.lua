-- FS25_Hofwirtschaft - Amt (Modul 3): Zuschuss-Verfahren (A1) und Nachweise mit Nachfrist (A3-light).
-- Gilt nur fuer RedTapes Gebaeude-Zuschuesse (Bauplan 3 "Nicht tun": keine eigenen Antragsarten in RTs Liste).
--
-- Was hier anders ist als in RedTape (Quelle: GrantSystem.lua 1.0.3.0):
--   * RT wuerfelt die Zusage (50-60 %) und laesst sie nie verfallen. HW entscheidet vor processGrantApplications
--     anhand von drei Nachweisen aus dem Spielstand. Alle erfuellt = Zusage, sonst eine Nachfrist, dann Ablehnung
--     mit dem echten Grund.
--   * Der Server prueft den Antrag in RT gar nicht (GrantApplicationEvent.lua:34-43). HW huellt RTGrantApplicationEvent.run
--     und entscheidet VOR dem Weitersenden an die Clients - sonst buchen die Clients die Gebuehr lokal.
--   * Ablehnungsgruende laufen NICHT ueber ein eigenes Ereignis (verboten), sondern ueber HW.notify "wichtig".
--     RTs eigener Protokolleintrag (rt_grant_rejected_notification) kommt zusaetzlich und nennt keinen Grund.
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

-- freier Kreditrahmen laut BankCredit (Sicherheiten + Einkommen - Schulden). 0 ohne BC.
function G.kreditrahmen(farmId)
    local v = 0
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

-- ------------------------------------------------------------------ Texte zu den Nachweisen

function G.nachweisName(id)
    return A.text("hw_amt_nw_" .. id)
end

-- konkreter Grund MIT Loesung (Alltagssprache)
function G.grundText(c)
    if c.id == "verwarnung" then
        if (c.verwarnungen or 0) > 0 and (c.mahnstufe or 0) > 0 then
            return A.text("hw_amt_grund_verwarnung_mahnung", c.verwarnungen, c.mahnstufe)
        elseif (c.verwarnungen or 0) > 0 then
            return A.text("hw_amt_grund_verwarnung", c.verwarnungen)
        end
        return A.text("hw_amt_grund_mahnung", c.mahnstufe or 0)
    elseif c.id == "eigenanteil" then
        return A.text("hw_amt_grund_eigenanteil", A.money(c.ist), A.money(c.soll))
    end
    return A.text("hw_amt_grund_flaeche", string.format("%.1f", c.ist or 0), string.format("%.1f", c.soll or 0))
end

local function joinTexts(list, sep)
    return table.concat(list, sep or " ")
end

function G.offeneNamen(checks, offen)
    local want = {}
    for _, id in ipairs(offen) do want[id] = true end
    local names = {}
    for _, c in ipairs(checks) do
        if want[c.id] then names[#names + 1] = G.nachweisName(c.id) end
    end
    return joinTexts(names, ", ")
end

function G.offeneGruende(checks, offen)
    local want = {}
    for _, id in ipairs(offen) do want[id] = true end
    local texts = {}
    for _, c in ipairs(checks) do
        if want[c.id] then texts[#texts + 1] = G.grundText(c) end
    end
    return joinTexts(texts, " ")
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

function G.verfallFuer(monat)
    local v = R.verfallMonat(monat, A.cfg("A1", "zusageMonate", 6))
    if HW.intro("A1") then v = math.max(v, HW.settings.introEnd("A1") + 1) end
    return v
end

-- ein Antrag: gibt die Entscheidung zurueck (fuer Tests)
function G.processOne(gs, grant, monat)
    local st = G.statusIds()
    local s = S.grants[grant.id] or G.neuerZustand(grant)
    local checks = R.nachweise(G.gather(grant.farmId, grant.price), G.cfgNachweise())
    local d = R.entscheide({ nachfristBis = (s.nachfristBis or 0) > 0 and s.nachfristBis or nil }, grant, checks, monat,
        { nachfristMonate = A.cfg("A3", "nachfristMonate", 1) })
    local name = A.storeName(grant.xmlFile)
    if d.typ == "warten" then return d end

    if d.typ == "zusage" then
        local betrag = R.zusageBetrag(grant.price, G.prozent(gs, grant.farmId))
        if G.sendStatus(grant, st.APPROVED, betrag) then
            s.zusage, s.verfall = monat, G.verfallFuer(monat)
            s.nachfristBis, s.offen, s.warnt = 0, {}, false
            HW.notify(grant.farmId, "sammel", "hw_amt_zusage", name, A.money(betrag), A.monthName(R.moyOf(s.verfall - 1)))
            HW.log("amt", string.format("Zuschuss %s Hof %s: Zusage %d, gueltig bis Monat %d", tostring(grant.id), tostring(grant.farmId), betrag, s.verfall - 1))
        end
    elseif d.typ == "nachfrist" then
        s.nachfristBis, s.offen = d.bis, d.offen
        HW.notify(grant.farmId, "wichtig", "hw_amt_nachfrist", name, G.offeneNamen(checks, d.offen),
            A.monthName(R.moyOf(d.bis - 1)), G.offeneGruende(checks, d.offen))
        HW.log("amt", string.format("Zuschuss %s Hof %s: Nachfrist bis Monat %d (offen: %s)", tostring(grant.id), tostring(grant.farmId), d.bis, table.concat(d.offen, ",")))
    else
        if G.sendStatus(grant, st.REJECTED, 0) then
            HW.notify(grant.farmId, "wichtig", "hw_amt_abgelehnt", name, G.offeneGruende(checks, d.offen))
            HW.log("amt", string.format("Zuschuss %s Hof %s: abgelehnt (%s)", tostring(grant.id), tostring(grant.farmId), table.concat(d.offen, ",")))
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
            HW.notify(farmId, "wichtig", "hw_amt_antrag_zu", A.monthName(R.naechsteOeffnung(moy)))
            HW.log("amt", string.format("Zuschuss-Antrag Hof %s abgelehnt: Antragsfenster geschlossen (Monat %d)", tostring(farmId), moy))
            return
        end
    end
    return orig(self, connection, ...)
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
        HW.notify(grant.farmId, "wichtig", "hw_amt_zusage_verfallen", name)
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
                    HW.notify(grant.farmId, "wichtig", "hw_amt_zusage_warnung", A.storeName(grant.xmlFile), A.monthName(R.moyOf(s.verfall - 1)))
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
                HW.notify(farmId, "sammel", "hw_core_einfuehrung", A.monthName(R.moyOf(HW.settings.introEnd("A1"))), A.text("hw_amt_intro_a1"))
            end
        end
        if R.FENSTER_OEFFNET[moy] then
            HW.notify(farmId, intro and "sammel" or "wichtig", "hw_amt_fenster_offen", A.monthName(moy + 1))
        elseif R.FENSTER_LETZTER[moy] and not intro then
            HW.notify(farmId, "wichtig", "hw_amt_fenster_zu", A.monthName(moy))
        end
    end
end

-- ------------------------------------------------------------------ Menue-Zeilen (Server)

local function row(t, key, args, v, ok)
    local r = { t = t, key = key, a = args or {}, text = A.text(key, unpackFn(args or {})) }
    if v ~= nil then r.v = v end
    if ok ~= nil then r.ok = ok end
    return r
end
A.row = row

function G.rows(farmId)
    local rows = {}
    rows[#rows + 1] = row("kopf", "hw_amt_r_antraege")
    if not HW.settings.isOn("A1") then
        rows[#rows + 1] = row("hinweis", "hw_amt_r_aus")
        return rows
    end
    local moy = HW.monthOfYear()
    if HW.intro("A1") then
        rows[#rows + 1] = row("hinweis", "hw_amt_r_intro", { A.monthName(R.moyOf(HW.settings.introEnd("A1"))) })
    end
    if R.fensterOffen(moy) then
        local letzter = (moy <= 3) and 3 or 9
        rows[#rows + 1] = row("zeile", "hw_amt_r_fenster_offen", { A.monthName(letzter) }, nil, true)
    else
        rows[#rows + 1] = row("zeile", "hw_amt_r_fenster_zu", { A.monthName(R.naechsteOeffnung(moy)) }, nil, false)
    end
    rows[#rows + 1] = row("hinweis", "hw_amt_r_fenster_info")

    -- Nachweise vorab (ohne Bausumme): was das Amt vor einer Zusage prueft
    local inp = G.gather(farmId, 0)
    local cfg = G.cfgNachweise()
    local checks = R.nachweise(inp, cfg)
    rows[#rows + 1] = row("kopf", "hw_amt_r_nachweise")
    local c1, c2, c3 = checks[1], checks[2], checks[3]
    rows[#rows + 1] = row("nachweis", c1.ok and "hw_amt_r_nw_verwarnung_ok" or "hw_amt_r_nw_verwarnung_offen",
        c1.ok and {} or { c1.verwarnungen, c1.mahnstufe }, nil, c1.ok)
    local maxBau = cfg.anteilProzent > 0 and math.floor(c2.ist * 100 / cfg.anteilProzent) or c2.ist
    rows[#rows + 1] = row("nachweis", "hw_amt_r_nw_eigenanteil", { A.money(c2.ist), cfg.anteilProzent, A.money(maxBau) }, c2.ist, c2.ok or c2.ist > 0)
    rows[#rows + 1] = row("nachweis", c3.ok and "hw_amt_r_nw_flaeche_ok" or "hw_amt_r_nw_flaeche_offen",
        { string.format("%.1f", c3.ist), string.format("%.1f", c3.soll) }, nil, c3.ok)

    -- laufende Antraege des Hofs
    local gs = G.system()
    if gs ~= nil then
        local st = G.statusIds()
        local ids = {}
        for id, grant in pairs(gs.grants or {}) do
            if grant.farmId == farmId and (grant.status == st.PENDING or grant.status == st.APPROVED) then ids[#ids + 1] = id end
        end
        table.sort(ids)
        if #ids > 0 then rows[#rows + 1] = row("kopf", "hw_amt_r_laufend") end
        for _, id in ipairs(ids) do
            local grant, s = gs.grants[id], S.grants[id] or {}
            local name = A.storeName(grant.xmlFile)
            if grant.status == st.APPROVED then
                local bis = (s.verfall or 0) > 0 and A.monthName(R.moyOf(s.verfall - 1)) or "-"
                rows[#rows + 1] = row("zeile", "hw_amt_r_zusage", { name, A.money(grant.amount or 0), bis }, grant.amount or 0)
            elseif (s.nachfristBis or 0) > 0 then
                local offen = {}
                for _, oid in ipairs(s.offen or {}) do offen[#offen + 1] = G.nachweisName(oid) end
                rows[#rows + 1] = row("warn", "hw_amt_r_nachfrist", { name, A.monthName(R.moyOf(s.nachfristBis - 1)), joinTexts(offen, ", ") })
            else
                rows[#rows + 1] = row("zeile", "hw_amt_r_pruefung", { name, A.monthName(R.moyOf(grant.assessmentMonth or HW.month())) })
            end
        end
    end
    return rows
end

-- Faelligkeiten fuer die Uebersicht (B12): { {monat=, text=, betrag=} }
function G.due(farmId)
    local list = {}
    local gs = G.system()
    if gs == nil then return list end
    local st = G.statusIds()
    for id, grant in pairs(gs.grants or {}) do
        local s = S.grants[id]
        if grant.farmId == farmId and s ~= nil then
            if grant.status == st.APPROVED and (s.verfall or 0) > 0 then
                list[#list + 1] = { monat = s.verfall - 1, text = A.text("hw_amt_due_verfall", A.storeName(grant.xmlFile)), betrag = 0 }
            elseif grant.status == st.PENDING and (s.nachfristBis or 0) > 0 then
                list[#list + 1] = { monat = s.nachfristBis - 1, text = A.text("hw_amt_due_nachfrist", A.storeName(grant.xmlFile)), betrag = 0 }
            end
        end
    end
    return list
end
