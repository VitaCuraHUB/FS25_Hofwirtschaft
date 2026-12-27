-- FS25_Hofwirtschaft - Amt: der neue Gebaeudezuschuss (Regel 2), die Meldung beim Bau, die Rueckforderung bei Abriss
-- oder Verkauf und die Karten "Zuschuesse" der Seite Foerderung. Geladen nach AmtGrants.lua.
--
-- Regel 2 gilt nur fuer Antraege, die mit dieser Fassung gestellt werden (Marke s.regel = 2 an S.grants). Alte
-- Antraege und Zusagen laufen unveraendert nach der alten Regel (AmtGrants.lua).
--   * RedTape bleibt unveraendert: Mindestpreis, Antragsgebuehr und Pause werden zur Laufzeit in RTGrantSystem
--     ueberschrieben (Server UND Spieler-PC), ist die neue Regel aus, gelten wieder RedTapes Werte.
--   * Zuschuss und Antwortmonat stehen beim Antrag fest (s.betrag, grant.assessmentMonth = Antrag + 2).
--   * Verkauf und Abriss: SellPlaceableEvent.run am Server. NIE an delete haengen (Neuladen loescht auch).
-- UNGETESTET im Spiel: alle Haken, das Verkaufsereignis und die Feldnamen des Ereignisses.

HW.amt = HW.amt or {}
local A = HW.amt
local R = A.rules
local S = A.S
local G = A.grants

A.foerder = {}
local F = A.foerder
AMT = A                 -- Name im Datenvertrag der Seite Foerderung (AMT.bauKarten)

local unpackFn = unpack or table.unpack

F.REGEL = 2
F.RT_FELDER = { "MIN_PRICE_FOR_GRANT", "APPLICATION_COST", "COOLDOWN_PERIOD_MONTHS" }

-- ------------------------------------------------------------------ Schalter und RedTapes Werte

-- gilt die neue Regel fuer neue Antraege? (Baustein A3 ist die Pruefung des Amts)
function F.neu()
    return HW.state() == "normal" and HW.isModuleOn("amt") and HW.settings.isOn("A3")
end

function F.rtKlasse()
    local cls = HW.access.env(HW.access.RT, "RTGrantSystem")
    if type(cls) == "table" then return cls end
    return nil
end

-- RedTapes Werte zur Laufzeit ueberschreiben bzw. zurueckstellen. aus = true: immer zurueck (Abbau)
function F.schalter(aus)
    local cls = F.rtKlasse()
    if cls == nil then return false end
    local alt = rawget(cls, "hwOriginal")
    if alt == nil then
        alt = {}
        for _, k in ipairs(F.RT_FELDER) do alt[k] = cls[k] end
        rawset(cls, "hwOriginal", alt)
    end
    local neu = not aus and F.neu()
    local werte = { MIN_PRICE_FOR_GRANT = R.FOERDER.minPreis, APPLICATION_COST = 0, COOLDOWN_PERIOD_MONTHS = R.FOERDER.pauseMonate }
    for _, k in ipairs(F.RT_FELDER) do
        if neu then cls[k] = werte[k] else cls[k] = alt[k] end
    end
    return neu
end

-- Hoechstbetrag mit Preisniveau
function F.hoechst()
    return HW.preis(R.FOERDER.max)
end

function F.betrag(preis)
    return R.zuschussNeu(preis, F.hoechst())
end

-- ------------------------------------------------------------------ Antrag

local function storeItem(xmlFile)
    return HW.vehicles.resolveItem(xmlFile)
end

-- ------------------------------------------------------------------ Gebaeude-Pfade zwischen den Rechnern
-- Mod-Ordner liegen auf jedem PC woanders. RedTape schickt den Pfad roh, seine Suche beim Bau vergleicht aber
-- zeichengenau. Deshalb geht der Pfad in der Netz-Schreibweise ($moddir$...) ueber die Leitung.

-- Netz-Schreibweise zurueck auf den Pfad DIESES Rechners; alles andere bleibt, wie es ist
function F.lokalPfad(xml)
    if type(xml) ~= "string" or string.sub(xml, 1, 1) ~= "$" then return xml end
    local lokal = xml
    pcall(function() lokal = NetworkUtil.convertFromNetworkFilename(xml) or xml end)
    local item = HW.vehicles.resolveItem(lokal)
    return item ~= nil and item.xmlFilename or lokal
end

-- Antrag senden (Spieler-PC und Weitergabe durch den Server): nur fuer die Dauer des Schreibens umstellen
function F.hookWrite(orig, self, ...)
    local pfad = self.xmlFile
    self.xmlFile = HW.vehicles.netFilename(pfad)
    local res = { pcall(orig, self, ...) }
    self.xmlFile = pfad
    if not res[1] then error(res[2], 0) end
    return unpackFn(res, 2)
end

-- Antrag angekommen: vor RedTape auf den eigenen Pfad bringen
function F.hookRun(orig, self, ...)
    self.xmlFile = F.lokalPfad(self.xmlFile)
    return orig(self, ...)
end

-- Beitritt: RedTape schickt alle Antraege mit; gleiche Umstellung
function F.hookWriteState(orig, self, ...)
    local alt = {}
    for id, grant in pairs(self.grants or {}) do
        alt[id] = grant.xmlFile
        grant.xmlFile = HW.vehicles.netFilename(grant.xmlFile)
    end
    local res = { pcall(orig, self, ...) }
    for id, pfad in pairs(alt) do self.grants[id].xmlFile = pfad end
    if not res[1] then error(res[2], 0) end
    return unpackFn(res, 2)
end

function F.hookReadState(orig, self, ...)
    local res = { orig(self, ...) }
    for _, grant in pairs(self.grants or {}) do grant.xmlFile = F.lokalPfad(grant.xmlFile) end
    return unpackFn(res)
end

-- Zusagen von frueher tragen den Pfad des Antragsteller-PCs: gleiche Mod und gleiche Datei = gleiches Gebaeude
function F.gleicheDatei(gespeichert, xmlFilename)
    if type(gespeichert) ~= "string" or type(xmlFilename) ~= "string" then return false end
    local net = HW.vehicles.netFilename(xmlFilename)
    if string.sub(net, 1, 8) ~= "$moddir$" then return false end
    local ende = "/" .. string.lower(string.sub(net, 9))
    local pfad = string.lower((string.gsub(gespeichert, "\\", "/")))
    return string.sub(pfad, -#ende) == ende
end

-- Bild fuer eine Karte: der Mod-Ordner des Servers hilft dem Spieler-PC nicht. "/mods/<Mod>/<Datei>" findet die
-- Seite ueber PG.shopEintrag in ihrem eigenen Mod-Ordner; Grundspiel und DLC bleiben unveraendert.
function F.bildPfad(xml)
    local net = HW.vehicles.netFilename(xml)
    if type(net) == "string" and string.sub(net, 1, 8) == "$moddir$" then return "/mods/" .. string.sub(net, 9) end
    return xml
end

-- Server, vor RedTape: darf dieser Antrag angelegt werden? false = Antwort ist schon raus
function F.pruefeAntrag(connection, farmId, preis)
    if (tonumber(preis) or 0) < R.FOERDER.minPreis then
        HW.notifyTo(connection, farmId, "hinweis", "hw_amtf_antrag_klein", { geld = R.FOERDER.minPreis })
        return false
    end
    local grund = G.sperrGrund(farmId)
    if grund ~= nil then
        HW.notifyTo(connection, farmId, "hinweis", "hw_amtf_antrag_" .. grund)
        return false
    end
    return true
end

-- Server, nach RedTape: Konditionen festschreiben, Antwortmonat setzen
function F.annehmen(grant)
    local s = S.grants[grant.id] or G.neuerZustand(grant)
    s.regel, s.neu = F.REGEL, nil
    s.betrag = F.betrag(grant.price)
    grant.assessmentMonth = HW.month() + R.FOERDER.antwortMonate
    HW.log("amt", string.format("Zuschuss %s Hof %s: Antrag, %d bei Zusage, Antwort Monat %d", tostring(grant.id),
        tostring(grant.farmId), s.betrag, grant.assessmentMonth))
    return s
end

function F.meldeAntrag(connection, farmId, grant)
    local s = S.grants[grant.id]
    if s == nil or s.regel ~= F.REGEL then return end
    HW.notifyTo(connection, farmId, "hinweis", "hw_amtf_antrag", A.storeName(grant.xmlFile),
        "hw_amt_monat_" .. R.moyOf(grant.assessmentMonth), { geld = s.betrag })
end

-- ------------------------------------------------------------------ Entscheidung (Regel 2)

-- die zwei Pflichtpunkte: nichts beim Amt offen, 25 % der Bausumme selbst da (Konto und Kreditrahmen)
function F.pruefungen(inp)
    local list = R.nachweise(inp, { anteilProzent = R.FOERDER.eigenProzent, mindestHa = 0 })
    return { list[1], list[2] }
end

-- ids der offenen Antraege nach Regel 2
function F.offeneIds(gs)
    local st = G.statusIds()
    local ids = {}
    for id, grant in pairs(gs.grants or {}) do
        local s = S.grants[id]
        if grant.status == st.PENDING and s ~= nil and s.regel == F.REGEL then ids[#ids + 1] = id end
    end
    table.sort(ids)
    return ids
end

function F.processOne(grant, monat)
    local st = G.statusIds()
    local s = S.grants[grant.id]
    if monat < ((s.nachfristBis or 0) > 0 and s.nachfristBis or grant.assessmentMonth or 0) then
        return { typ = "warten", offen = {} }
    end
    local checks = F.pruefungen(G.gather(grant.farmId, grant.price))
    local d = R.entscheide({ nachfristBis = (s.nachfristBis or 0) > 0 and s.nachfristBis or nil }, grant, checks, monat,
        { nachfristMonate = R.FOERDER.nachfristMonate })
    local name = A.storeName(grant.xmlFile)
    HW.log("amt", string.format("Zuschuss %s Hof %s: Regel 2, %s", tostring(grant.id), tostring(grant.farmId), d.typ))
    if d.typ == "zusage" then
        local betrag = s.betrag or F.betrag(grant.price)
        if G.sendStatus(grant, st.APPROVED, betrag) then
            s.zusage, s.verfall = monat, R.verfallMonat(monat, R.FOERDER.bauMonate)
            s.nachfristBis, s.offen, s.warnt = 0, {}, false
            HW.sammel(grant.farmId, "hw_amtf_zusage", name, { geld = betrag }, "hw_amt_monat_" .. R.moyOf(s.verfall - 1))
        end
    elseif d.typ == "nachfrist" then
        s.nachfristBis, s.offen = d.bis, d.offen
        HW.sammel(grant.farmId, "hw_amt_nachfrist_warnung", name, G.offeneNamen(checks, d.offen),
            "hw_amt_monat_" .. R.moyOf(d.bis - 1), G.offeneGruende(checks, d.offen))
    else
        if G.sendStatus(grant, st.REJECTED, 0) then
            HW.sammel(grant.farmId, "hw_amtf_abgelehnt", name, G.offeneGruende(checks, d.offen))
            S.grants[grant.id] = nil
        end
    end
    A.push(grant.farmId)
    return d
end

-- Vor RedTapes Pruefung: erst die Antraege nach Regel 2, der Rest laeuft ueber rest()
function F.process(gs, rest)
    local monat = HW.month()
    for _, id in ipairs(F.offeneIds(gs)) do
        local ok, err = pcall(F.processOne, gs.grants[id], monat)
        if not ok then HW.warnOnce("amt:regel2:" .. tostring(id), "Zuschuss " .. tostring(id) .. ": " .. tostring(err)) end
    end
    -- was noch offen ist (Nachfrist, noch nicht faellig), darf RedTapes Wuerfel nicht sehen
    local versteckt = {}
    for _, id in ipairs(F.offeneIds(gs)) do
        versteckt[id] = gs.grants[id]
        gs.grants[id] = nil
    end
    local ok, err = pcall(rest)
    for id, grant in pairs(versteckt) do gs.grants[id] = grant end
    if not ok then error(err, 0) end
end

-- ------------------------------------------------------------------ Bau: Auszahlung und Meldung

-- RedTape zahlt in onPlaceablePurchased: die passende Zusage vorher merken (gleiche Suche wie das Original)
function F.hookPaid(orig, self, farmId, xmlFilename, ...)
    local treffer = nil
    if HW.isServer() then
        local st = G.statusIds()
        for _, grant in pairs(self.grants or {}) do
            if grant.farmId == farmId and grant.xmlFile == xmlFilename and grant.status == st.APPROVED then
                treffer = grant
                break
            end
        end
        if treffer == nil then
            for _, grant in pairs(self.grants or {}) do
                if grant.farmId == farmId and grant.status == st.APPROVED and F.gleicheDatei(grant.xmlFile, xmlFilename) then
                    grant.xmlFile = xmlFilename        -- damit RedTapes eigene Suche sie findet
                    treffer = grant
                    break
                end
            end
        end
    end
    local res = { orig(self, farmId, xmlFilename, ...) }
    if treffer ~= nil then
        local s = S.grants[treffer.id]
        local paid = { id = treffer.id, farm = farmId, xml = xmlFilename, betrag = treffer.amount or 0,
            regel = s ~= nil and s.regel or nil }
        if F.kauf ~= nil then F.kauf.paid = paid else F.meldeGezahlt(paid, nil) end
    end
    return unpackFn(res)
end

-- "Zuschuss gezahlt" an alle Spieler des Hofs. Nur Regel 2 wird bei Abriss oder Verkauf zurueckgefordert.
function F.meldeGezahlt(paid, placeable)
    local uid = nil
    pcall(function() uid = placeable:getUniqueId() end)
    if paid.regel == F.REGEL then
        if uid ~= nil then
            S.gebaut[uid] = { farm = paid.farm, grant = paid.id, betrag = math.floor(paid.betrag + 0.5), monat = HW.month(),
                xml = paid.xml }
        else
            HW.warnOnce("amt:uid", "Zuschuss: gebautes Gebaeude ohne uniqueId - keine Rueckforderung moeglich")
        end
    end
    HW.notify(paid.farm, "hinweis", "hw_amtf_gezahlt", A.storeName(paid.xml), { geld = paid.betrag })
    A.push(paid.farm)
end

-- es wurde gebaut, aber nichts gezahlt: ein Satz, warum
function F.meldeOhne(farmId, xmlFile, preis)
    local st = G.statusIds()
    local gs = G.system()
    local name = A.storeName(xmlFile)
    local item = storeItem(xmlFile)
    local zusage, gleiche = nil, false
    for _, grant in pairs((gs and gs.grants) or {}) do
        if grant.farmId == farmId and grant.status == st.APPROVED then
            zusage = grant
            if grant.xmlFile == xmlFile then gleiche = true break end
        end
    end
    if gleiche then
        HW.notify(farmId, "hinweis", "hw_amtf_nicht_gezahlt", name)
        return
    end
    for _, e in ipairs(S.abgelaufen) do
        if e.farm == farmId and e.xml == xmlFile then
            HW.notify(farmId, "hinweis", "hw_amtf_abgelaufen", name)
            return
        end
    end
    if zusage == nil then return end
    -- anderes Modell: nur melden, wenn es dieselbe Art Gebaeude ist (sonst waere jeder Zaun eine Meldung)
    local zItem = storeItem(zusage.xmlFile)
    if item ~= nil and zItem ~= nil and item.categoryName ~= nil and item.categoryName == zItem.categoryName then
        HW.notify(farmId, "hinweis", "hw_amtf_anderes", A.storeName(zusage.xmlFile), name)
    end
end

-- Haken BuyPlaceableEvent.onPlaceableBoughtCallback: hier ist das gebaute Objekt bekannt (RedTape haengt darin)
function F.hookBought(orig, self, placeable, loadingState, ...)
    if not HW.isServer() then return orig(self, placeable, loadingState, ...) end
    local ctx = {}
    F.kauf = ctx
    local res = { pcall(orig, self, placeable, loadingState, ...) }
    F.kauf = nil
    if not res[1] then error(res[2], 0) end
    local okState = PlaceableLoadingState == nil or loadingState == PlaceableLoadingState.OK
    if okState and placeable ~= nil then
        local ok, err = pcall(function()
            if ctx.paid ~= nil then
                F.meldeGezahlt(ctx.paid, placeable)
            else
                F.meldeOhne(placeable:getOwnerFarmId(), placeable.xmlFile.filename, placeable.price)
            end
        end)
        if not ok then HW.warnOnce("amt:bau", "Zuschuss-Meldung beim Bau: " .. tostring(err)) end
    end
    return unpackFn(res, 2)
end

-- ------------------------------------------------------------------ Abriss und Verkauf: Rueckforderung

function F.onBalance(farmId, betrag, statistik)
    local v = F.verkauf
    if v ~= nil and statistik == "soldBuildings" and betrag > 0 and farmId == v.farm then v.erloes = v.erloes + betrag end
end

function F.fordere(uid, e, voll)
    e.zurueck = true        -- der Eintrag bleibt: die Karte darf nicht mehr "gezahlt" zeigen
    local gehalten = voll and 0 or (HW.month() - e.monat)
    local rueck = R.rueckforderung(e.betrag, R.FOERDER.haltMonate, gehalten)
    if rueck <= 0 then return 0 end
    local gebucht = HW.money.book(e.farm, -rueck, "amt_rueckforderung")
    if gebucht == 0 then return 0 end
    HW.notify(e.farm, "hinweis", "hw_amtf_zurueck", A.storeName(e.xml), { geld = -gebucht })
    HW.log("amt", string.format("Zuschuss %s Hof %s: %d zurueckgefordert (nach %d Monaten)", tostring(e.grant), tostring(e.farm),
        -gebucht, gehalten))
    A.push(e.farm)
    return -gebucht
end

-- Haken SellPlaceableEvent.run (Server): Verkauf im Menue, Abriss im Baumenue und "rueckgaengig" laufen hierueber
function F.hookSell(orig, self, connection, ...)
    local placeable = HW.isServer() and type(self) == "table" and self.placeable or nil
    local uid, e, farm, preis = nil, nil, nil, 0
    if type(placeable) == "table" then
        pcall(function()
            uid = placeable:getUniqueId()
            e = uid ~= nil and S.gebaut[uid] or nil
            if e ~= nil and e.zurueck then e = nil end
            if e ~= nil then
                farm = placeable:getOwnerFarmId()
                preis = tonumber(placeable:getPrice()) or 0
            end
        end)
    end
    if e == nil then return orig(self, connection, ...) end
    local ctx = { farm = farm, erloes = 0 }
    F.verkauf = ctx
    local res = { pcall(orig, self, connection, ...) }
    F.verkauf = nil
    if not res[1] then error(res[2], 0) end
    local ok, err = pcall(function()
        local weg = placeable.markedForDeletion == true or placeable.isDeleted == true or placeable:getOwnerFarmId() ~= farm
        if not weg then return end      -- abgelehnt (keine Berechtigung, in Benutzung)
        -- gerade erst gebaut: das Spiel erstattet den vollen Preis, dann auch den ganzen Zuschuss
        local voll = self.forFullPrice == true or (preis > 0 and ctx.erloes >= preis - 1)
        F.fordere(uid, e, voll)
    end)
    if not ok then HW.warnOnce("amt:verkauf", "Zuschuss: Rueckforderung: " .. tostring(err)) end
    return unpackFn(res, 2)
end

-- ------------------------------------------------------------------ Monatslauf, Haken

function F.pflege(monat)
    local alt = {}
    for uid, e in pairs(S.gebaut) do
        if monat - e.monat >= R.FOERDER.haltMonate then alt[#alt + 1] = uid end
    end
    for _, uid in ipairs(alt) do S.gebaut[uid] = nil end
    for i = #S.abgelaufen, 1, -1 do
        if monat - S.abgelaufen[i].monat >= 12 then table.remove(S.abgelaufen, i) end
    end
end

function F.merkeAbgelaufen(grant)
    S.abgelaufen[#S.abgelaufen + 1] = { farm = grant.farmId, xml = grant.xmlFile, monat = HW.month() }
end

-- Geldart zur Skript-Ladezeit: RedTapes Statistik der Zuschuesse
function F.registerKinds()
    HW.money.registerKind("amt_rueckforderung", { stat = "grantReceived" })
end

function F.install()
    local gsClass = F.rtKlasse()
    if gsClass == nil then return end
    F.schalter()
    -- Modul aus oder Hofwirtschaft ruht: dann laufen weder onHour noch Haken. HW.rt.refresh ruft der Kern bei jedem
    -- solchen Wechsel (Server und Spieler-PC), deshalb haengt das Zuruecksetzen dort als Schutzschicht.
    HW.hooks.wrap(HW.rt, "refresh", "guard", function(orig, ...)
        local res = { orig(...) }
        pcall(F.schalter)
        return unpackFn(res)
    end, { label = "HW.rt.refresh" })
    -- Pfade: Besitzer ohne Modul, damit es auch bei abgeschaltetem Amt auf beiden Seiten gleich bleibt
    local evClass = HW.access.env(HW.access.RT, "RTGrantApplicationEvent")
    if type(evClass) == "table" then
        HW.hooks.wrap(evClass, "writeStream", "amt_pfad", F.hookWrite, { label = "RTGrantApplicationEvent.writeStream" })
        HW.hooks.wrap(evClass, "run", "amt_pfad", F.hookRun, { label = "RTGrantApplicationEvent.run" })
    end
    if type(gsClass.writeInitialClientState) == "function" and type(gsClass.readInitialClientState) == "function" then
        HW.hooks.wrap(gsClass, "writeInitialClientState", "amt_pfad", F.hookWriteState,
            { label = "RTGrantSystem.writeInitialClientState" })
        HW.hooks.wrap(gsClass, "readInitialClientState", "amt_pfad", F.hookReadState,
            { label = "RTGrantSystem.readInitialClientState" })
    end
    if not HW.isServer() then return end
    HW.hooks.wrap(gsClass, "onPlaceablePurchased", "amt", F.hookPaid, { label = "RTGrantSystem.onPlaceablePurchased" })
    if type(BuyPlaceableEvent) == "table" then
        HW.hooks.wrap(BuyPlaceableEvent, "onPlaceableBoughtCallback", "amt", F.hookBought,
            { label = "BuyPlaceableEvent.onPlaceableBoughtCallback" })
    end
    if type(SellPlaceableEvent) == "table" then
        HW.hooks.wrap(SellPlaceableEvent, "run", "amt", F.hookSell, { label = "SellPlaceableEvent.run" })
    else
        HW.warnOnce("amt:sellplaceable", "Zuschuss: SellPlaceableEvent fehlt - keine Rueckforderung bei Abriss oder Verkauf")
    end
    if not F.angemeldet then
        F.angemeldet = true
        HW.vehicles.onBalance(F.onBalance)
    end
end

-- ------------------------------------------------------------------ Karten der Seite Foerderung (Datenvertrag)

local function karte(id, titel, felder)
    local k = { id = id, reiter = "zuschuss", sorte = "gebaeude", von = "hw_amtf_k_von", titel = titel, knoepfe = {} }
    for key, v in pairs(felder) do k[key] = v end
    return k
end

local function gebaeudeKarte(id, xmlFile, felder)
    felder.bild = F.bildPfad(xmlFile)
    return karte("bau:" .. tostring(id), { key = "hw_amtf_k_name", A.storeName(xmlFile) }, felder)
end

-- AMT.bauKarten(farmId): oben die Erklaerkarte, dann beantragt, zugesagt und gezahlt (Server)
function A.bauKarten(farmId)
    local karten = {}
    if not HW.isServer() or not HW.settings.isOn("A3") and not HW.settings.isOn("A1") then return karten end
    local gs = G.system()
    if gs == nil then return karten end
    local st, monat = G.statusIds(), HW.month()
    if F.neu() then
        local grund = G.sperrGrund(farmId)
        karten[#karten + 1] = karte("bau:info", "hw_amtf_k_info_titel", {
            bekommst = { key = "hw_amtf_k_info_bekommst", { geld = F.hoechst() } },
            tust = { key = "hw_amtf_k_info_tust", { geld = R.FOERDER.minPreis } },
            bis = "hw_amtf_k_info_bis", ende = "hw_amtf_k_info_ende",
            status = grund ~= nil and "gesperrt" or "neu",
            grund = grund ~= nil and ("hw_amtf_antrag_" .. grund) or nil })
    end
    local ids = {}
    for id, grant in pairs(gs.grants or {}) do
        if grant.farmId == farmId then ids[#ids + 1] = id end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local grant, s = gs.grants[id], S.grants[id] or {}
        if grant.status == st.PENDING then
            local geld = s.regel == F.REGEL and { key = "hw_amtf_k_geld", { geld = s.betrag or 0 } } or "hw_amtf_k_geld_offen"
            local nach = (s.nachfristBis or 0) > 0
            local grundText = nil
            if nach then
                grundText = G.offeneGruende(F.pruefungen(G.gather(farmId, grant.price)), s.offen or {})
                if grundText == "" then grundText = nil end
            end
            karten[#karten + 1] = gebaeudeKarte(id, grant.xmlFile, {
                bekommst = geld, tust = nach and "hw_amtf_k_tust_nachfrist" or "hw_amtf_k_tust_warten",
                bis = { key = nach and "hw_amtf_k_bis_nachfrist" or "hw_amtf_k_bis_antwort",
                    { monat = nach and s.nachfristBis - 1 or (grant.assessmentMonth or monat) } },
                ende = s.regel == F.REGEL and "hw_amtf_k_ende_zusage" or "hw_amtf_k_ende_alt", status = "wartet", grund = grundText })
        elseif grant.status == st.APPROVED then
            local verfall = s.verfall or 0
            karten[#karten + 1] = gebaeudeKarte(id, grant.xmlFile, {
                bekommst = { key = "hw_amtf_k_geld", { geld = grant.amount or 0 } }, tust = "hw_amtf_k_tust_bauen",
                bis = verfall > 0 and { key = "hw_amtf_k_bis_bauen", { monat = verfall - 1 } } or "hw_amtf_k_bis_offen",
                ende = s.regel == F.REGEL and "hw_amtf_k_ende_halten" or "hw_amtf_k_ende_alt",
                status = (verfall > 0 and monat >= verfall - 1) and "endet" or "zugesagt" })
        elseif grant.status == st.COMPLETE and grant.completionMonth ~= nil and monat - grant.completionMonth < R.FOERDER.haltMonate then
            local bis, zurueck = nil, false
            for _, e in pairs(S.gebaut) do
                if e.grant == id then
                    bis, zurueck = e.monat + R.FOERDER.haltMonate - 1, e.zurueck == true
                end
            end
            if not zurueck then karten[#karten + 1] = gebaeudeKarte(id, grant.xmlFile, {
                bekommst = { key = "hw_amtf_k_gezahlt", { geld = grant.amount or 0 } }, tust = "hw_amtf_k_tust_nichts",
                bis = bis ~= nil and { key = "hw_amtf_k_bis_halten", { monat = bis } } or "hw_amtf_k_bis_offen",
                ende = bis ~= nil and "hw_amtf_k_ende_halten" or "hw_amtf_k_ende_alt", status = "gezahlt" }) end
        end
    end
    return karten
end

return F
