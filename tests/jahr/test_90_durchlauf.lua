-- Durchlauf: echter Motor, echte Daten, echtes Dorfbrett und echter Code der Auftragsketten (Maschinensuche,
-- Lieferung, Verkaufsgrenze, Karten in "Besonderes"). Jedes Vorhaben vom Angebot bis "Unsere Maschinen" auf vier
-- Hoefen und beiden Wegen, Abbruch in jeder Etappe, Speichern und Laden, Stoerfaelle. Geld wird nachgerechnet.
-- DL_NEU (gesetzt von test_91): statt der ersten acht die neuen Vorhaben und zweiten Kapitel, ohne Stoerfaelle.
-- Dazu mit Orten (alle Hoefe ausser "acker", dort eine andere Karte): Briefe, Fragen (beantwortet auf der Feldseite,
-- sonst offen), Besuche, Spur, Uebergabe mit Schleife, Taufe, Jahrbuch und Jahrestag; ein Spielstand wie aus 1.10.0.
-- Mit der Umgebungsvariable JP_TEXTE=<Datei> werden alle gesehenen Texte ausgeschrieben.
-- Nicht nachgestellt: wie das Spiel die Arbeit misst (dafuer die Tests des Dorfbretts); die Staende der Teile werden
-- hier gesetzt und dem Brett zur Pruefung gegeben.
loadFileFn(MOD_ROOT .. "tests/jahrdaten/lib.lua")
local ladeAk = loadFileFn(MOD_ROOT .. "tests/jahr/ak.lua")
local AKW = ladeAk()
if AKW == nil then
    realPrintFn("TEST Durchlauf uebersprungen: Auftragsketten liegt nicht daneben")
    return
end
local env = AKW.env
local AK = env.Auftragsketten

local TITEL = { WOOL = "Wolle", GOATMILK = "Ziegenmilch", FABRIC = "Stoff", CLOTHES = "Kleidung", CHEESE = "Käse",
    GOATCHEESE = "Ziegenkäse", BOARDS = "Bretter", PLANKS = "Dielen", WOODBEAM = "Balken", WHEAT = "Weizen",
    BARLEY = "Gerste", DRYGRASS_WINDROW = "Heu", STRAW = "Stroh", SILAGE = "Silage", EGG = "Eier", OAT = "Hafer",
    MAIZE = "Mais", MILK = "Milch" }

-- ------------------------------------------------------------------ Texte einsammeln

local TEXTE, GESEHEN, SCHLECHT = {}, {}, {}
local abschnitt = "?"
local function merke(wo, text)
    if text == nil or text == "" then return end
    text = tostring(text)
    local zeile = wo .. ": " .. text
    if GESEHEN[zeile] then return end
    GESEHEN[zeile] = true
    TEXTE[#TEXTE + 1] = "[" .. abschnitt .. "] " .. zeile
    if text:find("Missing", 1, true) or text:find("hw_", 1, true) or text:find("ak_", 1, true) or text:find("akb_", 1, true) or text:find("%%[sd]")
        or text:find("^[!@~#]") or text:find("|", 1, true) or text:find("fillType_", 1, true) then
        SCHLECHT[#SCHLECHT + 1] = abschnitt .. " " .. zeile
    end
end

-- ------------------------------------------------------------------ Welt

local JP, BR, umsatz, geld, deckel, kandidatenRufe, liefernRufe

local function monatZurueck(n) return HW.month() - n end

local function takt() Stub.update(6000) end

local function anschliessen(o)
    o = o or {}
    local m = g_currentMission
    if not o.ohneAk then
        m.hofMaschine = { api = 1,
            kandidaten = function(farmId, w) kandidatenRufe = kandidatenRufe + 1 return env.g_currentMission.hofMaschine.kandidaten(farmId, w) end,
            liefern = function(farmId, masch, opt, fertig)
                liefernRufe = liefernRufe + 1
                deckel = opt.deckel
                return env.g_currentMission.hofMaschine.liefern(farmId, masch, opt, fertig)
            end,
            letzterGrosserFund = function(farmId) return env.g_currentMission.hofMaschine.letzterGrosserFund(farmId) end,
        }
        m.hofBesonderes = function(name, anbieter) return env.g_currentMission.hofBesonderes(name, anbieter) end
    else
        m.hofMaschine, m.hofBesonderes = nil, nil
    end
end

-- frischer Hof der Bauvorgabe; o.keepFiles: Neustart mit dem gespeicherten Spielstand
local function welt(name, o)
    o = o or {}
    local h = L.HOEFE[name]
    local zeit = o.keepFiles and g_currentMission.environment or nil
    if g_currentMission ~= nil then
        local m = g_currentMission
        m.hofMenu, m.hofPost, m.hofText, m.hofJahr, m.hofMaschine, m.hofBesonderes = nil, nil, nil, nil, nil, nil
    end
    reloadMod{ dedicated = true, mit = "brett", keepFiles = o.keepFiles }
    for n in pairs(TITEL) do
        if g_fillTypeManager.byName[n] == nil then
            local i = #g_fillTypeManager.names + 1
            g_fillTypeManager.byName[n], g_fillTypeManager.names[i] = i, n
        end
    end
    function g_fillTypeManager:getFillTypeByName(n) return { title = TITEL[n] or n, index = self.byName[n] } end
    L.stationen()
    for i, n in ipairs({ "Januar", "Februar", "März", "April", "Mai", "Juni", "Juli", "August", "September", "Oktober",
        "November", "Dezember" }) do g_i18n.texts._global["ui_month" .. i] = n end
    -- die Namen aller Leute stehen in jahr_*.xml; solange zwei davon dort fehlen, springt der Test ein
    local texte = g_i18n.texts["FS25_Hofwirtschaft"]
    texte.hw_jp_wer_lueders = texte.hw_jp_wer_lueders or "Kapitän Lüders"
    texte.hw_jp_wer_zwillinge = texte.hw_jp_wer_zwillinge or "Spielplatzbauer und Zwillinge"
    h.baue()
    -- die Orte gibt es nur auf der gemessenen Karte
    local karte = o.karte
    if karte == nil then karte = name ~= "acker" end
    g_currentMission.missionInfo.mapId = karte and "MapUS" or nil
    if zeit ~= nil then
        g_currentMission.environment.currentPeriod, g_currentMission.environment.currentYear = zeit.currentPeriod, zeit.currentYear
    end
    umsatz = h.umsatz
    local get = HW.facts.get
    HW.facts.get = function(key, farmId, fallback)
        if key == "umsatz12" then return umsatz end
        return get(key, farmId, fallback)
    end
    if not o.keepFiles then
        AKW.welt.world()
    end
    anschliessen(o)
    Stub.start()
    Stub.newConnection(1)
    -- die Auftragsketten uebersetzen wie im Spiel ueber die geteilte Mission
    env.g_currentMission.hofText = g_currentMission.hofText
    env.g_currentMission.hofJahr = g_currentMission.hofJahr
    env.g_fillTypeManager.getFillTypeIndexByName = function(_, n) return TITEL[n] and n or nil end
    env.g_fillTypeManager.getFillTypeTitleByIndex = function(_, n) return TITEL[n] end
    JP, BR = HW.jahr, HW.brett
    if not o.keepFiles then
        JP.hof(1).start = monatZurueck(6)
        geld = 600000
    end
    g_farmManager:getFarmById(1).money = geld
    takt()
    return JP
end

local function konto() return g_farmManager:getFarmById(1).money end
local function platz(slot) local st = JP.s.farms[1] return st ~= nil and st[slot] or nil end

-- ------------------------------------------------------------------ Karten, Heute, Post (echt gerendert)

local function karten(alle)
    env.Auftragsketten.specialShowAll = alle ~= false
    local out = {}
    for _, e in ipairs(AK.getBookEntries("offers", 1)) do
        if tostring(e.key):sub(1, 7) == "s:jahr:" then out[#out + 1] = e end
    end
    env.Auftragsketten.specialShowAll = false
    return out
end

local function karte(muster)
    for _, e in ipairs(karten()) do
        if e.key:find("s:jahr:" .. muster, 1, true) == 1 then return e end
    end
    return nil
end

local function klick(key, id)
    local ok, text = AK.special.run(1, key, id, nil, "Anna")
    if type(text) == "string" and text:sub(1, 1) == "!" then merke("Antwort", AK.special.text(text)) end
    return ok, text
end

local function opt(e, id)
    for _, a in ipairs(e ~= nil and e.actions or {}) do
        for _, o in ipairs(a.options or {}) do if o.id == id then return o end end
    end
    return nil
end

local function zelle(v)
    if v == nil then return "" end
    if type(v) == "table" then return HW.menu.cell(v) end
    return tostring(v)
end

local function lesen()
    for _, e in ipairs(karten()) do
        merke("Karte Titel", e.title)
        for _, r in ipairs(e.rows) do merke("Karte (" .. e.title .. ")", r.c1) end
        for _, a in ipairs(e.actions) do
            for _, o in ipairs(a.options) do
                merke("Knopf", o.text)
                merke("Rueckfrage", o.confirm)
            end
        end
    end
    for _, r in ipairs(JP.zeilen(1) or {}) do
        merke("Heute", zelle(r.text) .. "  --  " .. zelle(r.rechts))
        for _, z in ipairs(r.blatt or {}) do merke("Heute Blatt", zelle(z[1]) .. " = " .. zelle(z[2])) end
        for _, z in ipairs(r.mehr or {}) do merke("Heute mehr", zelle(z[2]) .. " = " .. zelle(z[3])) end
        if r.aktion ~= nil then merke("Heute Knopf", r.aktion.text) end
    end
    for _, s in ipairs(JP.monatsSaetze(1) or {}) do merke("Monatssatz", zelle(s)) end
    local data = JP.daten(1)
    if data ~= nil then
        for wer, p in pairs(JP.besuch.personen(data)) do
            local stand = p.s ~= nil and JP.besuch.stand(p.s) or "danach"
            merke("Besuch " .. wer .. " " .. stand, JP.besuch.knopf(p) .. " -- " .. JP.besuch.satz(p))
            local x = JP.standplatz(wer, p.name)
            T.eq(x ~= nil, JP.karteStimmt() and (wer ~= "nachbar" or x ~= nil), abschnitt .. " Standplatz " .. wer)
        end
        for _, f in ipairs(data.fertig or {}) do merke("Spur " .. f.id .. (f.kapitel or 1), JP.spur.satz(f)) end
        for _, slot in ipairs(JP.SLOTS) do
            local s = data[slot]
            for _, w in ipairs(s ~= nil and s.wege or {}) do
                if not JP.karteStimmt() then T.eq(w.tk, nil, abschnitt .. " ohne Orte keine eigenen Saetze") end
            end
        end
    end
    for _, p in ipairs(HW.heute.postListe(1)) do merke("Post", p[2]) end
    for _, zeile in ipairs(AK.getHeute(1) or {}) do
        if tostring(zeile.key):find("s:jahr:", 1, true) then merke("Heute (Auftragsketten)", zelle(zeile.text)) end
    end
end

-- ------------------------------------------------------------------ Speichern und Laden (Abschnitte beider Module)

local function neuladen()
    local vorher = HW.codec.encode(JP.s)
    local xml = createXMLFile("t", "durchlauf.xml", "t")
    HW.modules.brett.onSave(xml, "t.brett")
    HW.modules.jahr.onSave(xml, "t.jahr")
    BR.s = { farms = {} }
    JP.s = { farms = {} }
    BR.letzte, BR.troege, BR.gefallen = {}, {}, {}
    JP.pause, JP.schmutzig = {}, {}
    HW.modules.brett.onLoad(xml, "t.brett")
    HW.modules.jahr.onLoad(xml, "t.jahr")
    T.eq(HW.codec.encode(JP.s), vorher, abschnitt .. " Speichern und Laden ohne Verlust")
end

-- echter Neustart ueber den Spielstand der Mod
local function neustart(name)
    local vorher = JP.s.farms[1]
    Stub.save()
    geld = konto()
    local baeume = g_treePlantManager      -- gepflanzte Baeume stehen nach dem Neustart noch
    welt(name, { keepFiles = true })
    g_treePlantManager = baeume
    local v, n = (vorher.reihe or vorher.fest), (platz("reihe") or platz("fest"))
    T.eq(n and n.zustand, v and v.zustand, abschnitt .. " Zustand nach Neustart")
    T.eq(n and n.bezahlt, v and v.bezahlt, abschnitt .. " bezahlt nach Neustart")
    T.eq(#JP.s.farms[1].fertig, #vorher.fertig, abschnitt .. " fertig nach Neustart")
end

local function monat(n)
    for _ = 1, n or 1 do
        Stub.nextMonth(1)
        takt()
        -- derselbe Monatswechsel noch einmal: darf nichts doppelt zaehlen
        local vorher = HW.codec.encode(JP.s)
        g_messageCenter:publish(MessageType.PERIOD_CHANGED)
        takt()
        T.eq(HW.codec.encode(JP.s), vorher, abschnitt .. " Monat doppelt gerufen")
    end
    env.g_currentMission.hofJahr = g_currentMission.hofJahr
end

-- ------------------------------------------------------------------ Wege schaffen

local function schaffe(w)
    local z = w.z
    local offen, getan = false, false
    for _, t in ipairs(z.teile) do
        if t.art == "monat" then offen = true
        else
            getan = true
            if t.art == "pflanz" then
                -- gepflanzte Baeume: Stellen wie vom Brett gemerkt und fuer "stehen" auch da
                t.orte = t.orte or {}
                g_treePlantManager = g_treePlantManager or { treesData = { growingTrees = {}, splitTrees = {} } }
                for i = 1, t.ziel do
                    local x, zz = 1200 + i * 3, 900
                    t.orte[i] = { x, zz }
                    local liste = g_treePlantManager.treesData.growingTrees
                    liste[#liste + 1] = { x = x, z = zz }
                end
            end
            t.stand = t.ziel
        end
    end
    if getan then BR.geprueft(1, z) end
    return offen
end

-- seite "feld": erster passender Weg zuerst, "tiere": der letzte
local function waehle(v, et, seite)
    local offen = {}
    for _, w in ipairs(v.wege or {}) do
        if not w.ok then offen[#offen + 1] = w end
    end
    -- neue Etappen (v.zwei) brauchen beide Seiten, alte Spielstaende nur eine
    if et.regel == "beide" or v.zwei then return offen end
    if et.regel == "anzahl" then
        local ok, soll = JP.regelStand(v, et)
        local out = {}
        for i = 1, math.min(soll - ok, #offen) do out[i] = seite == "feld" and offen[i] or offen[#offen - i + 1] end
        return out
    end
    for _, w in ipairs(offen) do if w.seite == seite then return { w } end end
    return { offen[1] }
end

-- ------------------------------------------------------------------ ein Vorhaben

local STAT = {}          -- [hof] = { id = Ergebnis }

-- Angebot ueber die echte Auswahl: alles andere sperren, bis der Kalender passt
local function angebot(d)
    if d.art == "fest" then
        for _, fn in ipairs(BR.dorfFertig) do fn("speicher") end
        takt()
        return platz("fest") ~= nil
    end
    local st = JP.hof(1)
    st.erstesWar = true
    st.gesperrt = {}
    for _, x in ipairs(JP.VORHABEN) do if x.id ~= d.id then st.gesperrt[JP.sperrKey(x.id, x.kapitel)] = 100000 end end
    st.angebot, st.naechstesAb, st.paare, st.paareAb, st.letzteTags = nil, nil, 0, nil, {}
    if d.vor ~= nil then    -- zweites Kapitel: das erste ist lange fertig, der Hof im fuenften Jahr
        local id, kap = d.vor:match("^(.-):(%d+)$")
        for _, x in ipairs(JP.VORHABEN) do if x.id == id and x.kapitel == tonumber(kap) then x.abJahr = 99 end end    -- nicht noch einmal das erste
        st.start = monatZurueck(48)
        st.fertig = { { id = id, kapitel = tonumber(kap), monat = monatZurueck(40), name = "Altes Stueck", files = {} } }
    end
    JP.pause = {}
    if d.monate ~= nil then
        for _ = 1, 12 do
            local passt = false
            for _, m in ipairs(d.monate) do passt = passt or HW.monthOfYear(HW.month()) == m end
            if passt then break end
            monat(1)
        end
    end
    takt()
    return st.angebot ~= nil and st.angebot.paar[1] == d.id .. ":" .. d.kapitel
end

-- die erste offene Frage ueber ihre Karte beantworten (Text bzw. zweite Wahl)
local beantwortet = 0
local function antworte()
    for _, c in ipairs(karten()) do
        for _, a in ipairs(c.actions) do
            for _, o in ipairs(a.options) do
                local id = tostring(o.id)
                local frage = id:match("^name:q_([^:]+)")
                if frage ~= nil then
                    T.ok((klick(c.key, "name:q_" .. frage .. ":Wolke Sieben")), abschnitt .. " Frage beantwortet " .. frage)
                    beantwortet = beantwortet + 1
                    return
                end
                local w, wahl = id:match("^antw:([^:]+):(.+)$")
                if w ~= nil then
                    T.ok((klick(c.key, id)), abschnitt .. " Wahl beantwortet " .. w .. " " .. wahl)
                    beantwortet = beantwortet + 1
                    return
                end
            end
        end
    end
end

-- nach der Uebergabe: Spur, Besuch, Jahrbuch, Jahrestag. Kostet und bringt nichts
local function nachleben(d, nr)
    local f = JP.s.farms[1].fertig[nr]
    local data = JP.daten(1)
    local z = data.fertig[nr]
    local x, y, zz, _, modell = JP.spur.stelle(z)
    if JP.karteStimmt() then
        T.ok(x ~= nil and y ~= nil and math.abs(x) < 2048 and math.abs(zz) < 2048 and modell ~= nil,
            abschnitt .. " Spur steht: " .. tostring(x) .. " " .. tostring(modell))
        local p = JP.besuch.personen(data)[d.wer]
        T.ok(p ~= nil and p.f ~= nil, abschnitt .. " Besuch nach dem Vorhaben")
    elseif d.id ~= "nachbar" then
        T.eq(x, nil, abschnitt .. " andere Karte: keine Spur")
    end
    if d.id == "nachbar" then
        T.ok(f.spur == nil or f.spur.auto == true, abschnitt .. " Hofschild noch nicht gewaehlt")
        JP.spur.schild(1, nr, 100, 50, 120, 90)
        T.ok(f.spur ~= nil and f.spur.x == 100 and not f.spur.auto, abschnitt .. " Hofschild aufgestellt")
        local sx = JP.spur.stelle(JP.daten(1).fertig[nr])
        T.eq(sx, 100, abschnitt .. " Hofschild an der eigenen Stelle")
        if JP.karteStimmt() and #(BR.nachbarn() or {}) > 0 then T.ok(f.werName ~= nil, abschnitt .. " Name des Nachbarn gemerkt") end
    end
    local geld0, uebergabe = konto(), f.monat
    JP.jahrbuch.geboren(1, "breedSheepCount", 3)
    JP.hofLeben().stand.katzen = function() return { { name = "Mimi" }, { name = "Paul" } } end
    local jahr = HW.yearOf(uebergabe)
    local buch
    for _ = 1, 15 do
        monat(1)
        lesen()
        for _, b in ipairs(JP.s.farms[1].jahrbuch or {}) do
            if b.jahr == jahr then buch = b end
        end
        if buch ~= nil and HW.month() - uebergabe >= 13 then break end
    end
    T.ok(buch ~= nil, abschnitt .. " Jahrbuch fuer das Jahr der Uebergabe")
    if buch ~= nil then
        T.ok(#buch.saetze >= 4 and #buch.saetze <= 6, abschnitt .. " Jahrbuch Saetze " .. #buch.saetze)
        local text = JP.jahrbuch.text(buch)
        merke("Jahrbuch", (text:gsub("\n+", " / ")))
        T.ok(text:find("Bertha", 1, true) ~= nil, abschnitt .. " Jahrbuch nennt den Taufnamen: " .. text)
    end
    if d.jahrestag then T.ok(f.jahrestagWar, abschnitt .. " Jahrestag geschickt") end
    T.eq(konto(), geld0, abschnitt .. " danach kein Cent")
    neuladen()
    lesen()
end

-- o = { seite, ab = { zustand, etappe, bezahlt }, neustart }
local function lauf(hof, d, o)
    abschnitt = hof .. " " .. d.id .. " " .. (o.seite or "") .. (o.ab and (" Abbruch " .. o.ab[1] .. " " .. tostring(o.ab[2] or "")
        .. (o.ab[3] and " bezahlt" or "")) or "")
    welt(hof)
    local start, ausgaben, schritte = konto(), 0, 0
    local function sichern()
        lesen()
        neuladen()
        if o.neustart then neustart(hof) end
        takt()
    end
    if not angebot(d) then return "nicht angeboten" end
    local slot = d.art == "fest" and "fest" or "reihe"
    local key = d.art == "fest" and "fest:" or ("angebot:" .. d.id)
    sichern()
    local e = karte(key)
    T.ok(e ~= nil, abschnitt .. " Angebotskarte")
    if e == nil then return "keine Karte" end
    if d.art == "fest" then
        local text = ""
        for _, r in ipairs(e.rows) do text = text .. " " .. (r.c1 or "") end
        T.ok(not text:find("Maschine", 1, true), abschnitt .. " vorher kein Wort von einer Maschine: " .. text)
    end
    T.eq(konto(), start, abschnitt .. " Angebot kostet nichts")
    T.ok((klick(e.key, "ja")), abschnitt .. " angenommen")
    local letzteEtappe = 0
    local function abbrechen(v)
        local bezahlt = v.bezahlt or 0
        local zurueck = math.floor(bezahlt * 0.5 + 0.5)
        local k
        for _, c in ipairs(karten()) do if opt(c, "nein") ~= nil then k = c break end end
        T.ok(k ~= nil, abschnitt .. " Knopf Doch nicht")
        if k == nil then return end
        local frage = opt(k, "nein").confirm
        if zurueck > 0 then
            T.ok(frage:find(g_i18n:formatMoney(zurueck, 0, true, true), 1, true) ~= nil
                or frage:find(env.Auftragsketten.formatMoney(zurueck), 1, true) ~= nil, abschnitt .. " Betrag genannt: " .. frage)
        end
        local vorher = konto()
        T.ok((klick(k.key, "nein")), abschnitt .. " abgebrochen")
        T.eq(konto() - vorher, zurueck, abschnitt .. " Haelfte zurueck")
        local nochmal = klick(k.key, "nein")
        T.ok(not nochmal, abschnitt .. " nicht zweimal abbrechen")
        T.eq(konto(), start - ausgaben + zurueck, abschnitt .. " Bilanz nach Abbruch")
        T.eq(platz(slot), nil, abschnitt .. " Platz frei")
        T.ok(JP.s.farms[1].gesperrt[JP.sperrKey(d.id, d.kapitel)] == HW.month() + 48, abschnitt .. " gesperrt")
        T.eq(#BR.fremd.jahr.liste(1), 0, abschnitt .. " keine Zettel mehr")
        for _, c in ipairs(karten()) do
            -- ein neues Angebot darf liegen, vom beendeten Vorhaben darf nichts bleiben
            T.ok((d.vor ~= nil and c.key == "s:jahr:maschinen")
                or (c.key:find("s:jahr:angebot:", 1, true) == 1 and not c.key:find(d.id, 1, true)), abschnitt .. " keine Karte mehr: " .. c.key)
        end
        lesen()
        neuladen()
        monat(2)
        T.eq(konto(), start - ausgaben + zurueck, abschnitt .. " auch spaeter kein Cent mehr")
    end

    while platz(slot) ~= nil and schritte < 150 do
        schritte = schritte + 1
        local v = platz(slot)
        local zustand = v.zustand
        sichern()
        if o.seite == "feld" and o.ab == nil then antworte() end
        v = platz(slot)
        if v == nil then break end
        if v.zustand == "etappe" and v.etappe ~= letzteEtappe then letzteEtappe = v.etappe end
        if o.ab ~= nil and o.ab[1] == v.zustand and (o.ab[2] == nil or o.ab[2] == v.etappe) and not o.ab[3] then
            abbrechen(v)
            return "abgebrochen"
        end
        if v.zustand == "angebot" then
            T.ok(false, abschnitt .. " haengt im Angebot") break
        elseif v.zustand == "wahl" then
            local n = #v.maschinen
            T.ok(n >= 1, abschnitt .. " Maschinen zur Wahl: " .. n)
            env.Auftragsketten.specialShowAll = false
            local sicht = 0
            for _, c in ipairs(karten(false)) do if c.key:find("s:jahr:wahl:", 1, true) then sicht = sicht + 1 end end
            T.eq(sicht, n, abschnitt .. " alle Maschinen sofort zu sehen")
            local i = o.seite == "tiere" and n or 1
            local c = karte("wahl:" .. slot .. ":" .. i)
            T.ok(c ~= nil and c.image ~= nil, abschnitt .. " Karte mit Bild")
            if c == nil then break end
            T.ok((klick(c.key, "wahl")), abschnitt .. " gewaehlt")
        elseif v.zustand == "etappe" then
            local et = d.etappen[v.etappe]
            if not v.rechnung.ok then
                local c = karte("etappe:" .. slot)
                local betrag, vorher = v.rechnung.betrag, konto()
                g_farmManager:getFarmById(1).money = betrag - 1
                local ok, text = klick(c.key, "zahlen")
                T.ok(not ok and text == "!hw_jp_ui_geld", abschnitt .. " ohne Geld nichts")
                T.eq(konto(), betrag - 1, abschnitt .. " ohne Geld kein Abzug")
                g_farmManager:getFarmById(1).money = vorher
                T.ok((klick(c.key, "zahlen")), abschnitt .. " bezahlt")
                ausgaben = ausgaben + betrag
                T.eq(konto(), vorher - betrag, abschnitt .. " genau die Rechnung")
                T.ok(not (klick(c.key, "zahlen")), abschnitt .. " zweiter Klick zahlt nicht")
                T.eq(konto(), vorher - betrag, abschnitt .. " nur einmal bezahlt")
                if o.ab ~= nil and o.ab[1] == "etappe" and o.ab[2] == letzteEtappe and o.ab[3] then
                    local jetzt = platz(slot)
                    if jetzt ~= nil and jetzt.zustand == "etappe" then abbrechen(jetzt) return "abgebrochen" end
                end
                sichern()
                v = platz(slot)
            end
            if v ~= nil and v.zustand == "etappe" and v.etappe == letzteEtappe then
                T.ok(#v.wege >= 1, abschnitt .. " Etappe " .. v.etappe .. " hat einen Weg")
                local nurMonat = false
                for _, w in ipairs(waehle(v, et, o.seite)) do
                    STAT[abschnitt] = (STAT[abschnitt] or "") .. " " .. w.kid
                    if platz(slot) == v and v.zustand == "etappe" and v.wege ~= nil then nurMonat = schaffe(w) or nurMonat end
                end
                if platz(slot) == v and v.zustand == "etappe" and v.etappe == letzteEtappe then
                    if not nurMonat then
                        T.ok(false, abschnitt .. " Etappe " .. v.etappe .. " bleibt trotz geschaffter Wege offen: " .. HW.codec.encode(v.wege)) break
                    end
                    sichern()
                    monat(1)
                    v = platz(slot)
                    if v ~= nil and v.zustand == "etappe" and (v.monateOffen or 0) > 8 then
                        T.ok(false, abschnitt .. " Monats-Weg wird nie voll: " .. HW.codec.encode(v.wege) .. " merk " .. HW.codec.encode(v.merk)) break
                    end
                    if v ~= nil then v.monateOffen = (v.monateOffen or 0) + 1 end
                end
            end
        elseif v.zustand == "warten" then
            monat(1)
        elseif v.zustand == "uebergabe" then
            local m = v.maschinen[v.wahl]
            local c = karte("uebergabe:" .. slot)
            T.ok(c ~= nil, abschnitt .. " Uebergabekarte")
            local preis = d.art == "kauf" and JP.kaufPreis(d, v, m) or 0
            if d.art == "fest" then
                local text = ""
                for _, r in ipairs(c.rows) do text = text .. " " .. (r.c1 or "") end
                T.ok(text:find("zwei Jahren", 1, true) ~= nil, abschnitt .. " Verkaufsgrenze steht vorher auf der Karte: " .. text)
            end
            if preis > 0 then
                local vorher = konto()
                g_farmManager:getFarmById(1).money = preis - 1
                local ok = klick(c.key, "abholen")
                T.ok(not ok and konto() == preis - 1 and platz(slot) ~= nil, abschnitt .. " Kauf ohne Geld")
                g_farmManager:getFarmById(1).money = vorher
            end
            AKW.env.T.spawnBlocked = true
            local vorher, zahl = konto(), #env.g_currentMission.vehicleSystem.vehicles
            local ok, text = klick(c.key, "abholen")
            if not ok then
                T.eq(konto(), vorher, abschnitt .. " kein Platz: Geld bleibt")
                merke("Antwort", AK.special.text(text))
            end
            env.T.spawnBlocked = false
            if platz(slot) ~= nil then
                T.ok(not ok and text == "!hw_jp_ui_blocked", abschnitt .. " kein Platz beim Haendler: " .. tostring(text))
                ok = klick(c.key, "abholen")
            end
            T.ok(ok, abschnitt .. " abgeholt")
            T.ok(not (klick(c.key, "abholen")), abschnitt .. " nicht zweimal abholen")
            ausgaben = ausgaben + preis
            T.eq(konto(), start - ausgaben, abschnitt .. " Bilanz nach Abholen")
            local soll = d.art == "kauf" and preis or d.art == "fest" and math.floor(0.3 * m.wert + 0.5) or v.bezahlt
            T.eq(deckel, soll, abschnitt .. " Verkaufsgrenze")
            local marken = 0
            for _, mark in pairs(AK.fund.farm(1).marks or {}) do marken = marken + (mark.cap or 0) end
            if AK.fund.farm(1).marks ~= nil then T.eq(marken, soll, abschnitt .. " Marken der Auftragsketten") end
            T.eq(#env.g_currentMission.vehicleSystem.vehicles, zahl + #m.files, abschnitt .. " Maschine steht da")
            if d.art == "geschenk" then
                T.eq(v.bezahlt, ausgaben, abschnitt .. " bezahlt = Rechnungen")
                T.ok(v.bezahlt <= v.e and v.bezahlt >= 0.85 * v.e, abschnitt .. " Eigenanteil " .. v.bezahlt .. "/" .. v.e)
            end
        end
    end
    T.ok(platz(slot) == nil, abschnitt .. " fertig geworden")
    if o.ab ~= nil and o.ab[1] ~= "uebergabe" then return "Abbruchpunkt nicht erreicht" end
    if platz(slot) ~= nil then return "haengt" end
    local nr = #JP.s.farms[1].fertig
    T.eq(JP.s.farms[1].fertig[nr].id, d.id, abschnitt .. " in Unsere Maschinen")
    lesen()
    neuladen()
    local c = karte("maschinen")
    T.ok(c ~= nil, abschnitt .. " Karte Unsere Maschinen")
    JP.sicht(1)
    local neu = JP.s.farms[1].fertig[nr]
    T.ok(neu.uids ~= nil and #neu.uids >= 1, abschnitt .. " Kennungen der Maschine")
    T.ok(neu.schleife == true, abschnitt .. " rote Schleife bis zur Taufe")
    TextInputDialog = nil
    T.ok((klick(c.key, "name:" .. nr .. ":Bertha")), abschnitt .. " Name gegeben")
    T.eq(JP.s.farms[1].fertig[nr].taufe, "Bertha", abschnitt .. " Taufname")
    T.eq(neu.schleife, nil, abschnitt .. " Schleife weg nach der Taufe")
    lesen()
    T.eq(konto(), start - ausgaben, abschnitt .. " Endbilanz")
    monat(3)
    T.eq(konto(), start - ausgaben, abschnitt .. " auch spaeter kein Cent mehr")
    T.ok(g_currentMission.hofJahr.fundPause(1), abschnitt .. " Fund-Pause")
    if o.seite == "feld" and o.ab == nil then nachleben(d, nr) end
    return "fertig"
end

-- ------------------------------------------------------------------ alle Durchlaeufe

kandidatenRufe, liefernRufe = 0, 0
welt("heute")
local LISTE = {}
for _, d in ipairs(JP.VORHABEN) do
    if (d.neu == true) == (DL_NEU == true) then LISTE[#LISTE + 1] = d end
end
T.eq(#LISTE, DL_NEU and 7 or 8, "Zahl der Vorhaben")

local ergebnis = {}
for _, hof in ipairs(L.NAMEN) do
    for _, d in ipairs(LISTE) do
        for _, seite in ipairs({ "feld", "tiere" }) do
            local r = lauf(hof, d, { seite = seite, neustart = hof == "heute" and seite == "feld" })
            ergebnis[d] = ergebnis[d] or {}
            ergebnis[d][hof] = r
            T.ok(r == "fertig" or r == "nicht angeboten", abschnitt .. " Ergebnis: " .. r)
        end
    end
end
for _, d in ipairs(LISTE) do
    local zeile, einer = d.id .. d.kapitel .. ":", false
    for _, hof in ipairs(L.NAMEN) do
        zeile = zeile .. " " .. hof .. "=" .. ergebnis[d][hof]
        einer = einer or ergebnis[d][hof] == "fertig"
    end
    realPrintFn("TEST Durchlauf " .. zeile)
    T.ok(einer, d.id .. " mindestens auf einem Hof bis Unsere Maschinen")
end

-- Abbruch in jeder Etappe (vor und nach der Rechnung), in Wahl, Warten und Uebergabe
for _, d in ipairs(LISTE) do
    local hof
    for _, h in ipairs(L.NAMEN) do if ergebnis[d][h] == "fertig" then hof = h break end end
    if hof == nil then hof = "heute" end
    local punkte = { { "wahl" }, { "warten" }, { "uebergabe" } }
    if d.art == "fest" then punkte = { { "wahl" }, { "uebergabe" } } end
    for i, et in ipairs(d.etappen) do
        punkte[#punkte + 1] = { "etappe", i }
        if d.art == "geschenk" and (et.rechnung or 0) > 0 then punkte[#punkte + 1] = { "etappe", i, true } end
    end
    for _, p in ipairs(punkte) do
        local r = lauf(hof, d, { seite = "feld", ab = p })
        -- "warten" gibt es nicht, wenn es sofort weitergeht
        T.ok(r == "abgebrochen" or p[1] == "warten", abschnitt .. " Ergebnis: " .. r)
    end
end

if not DL_NEU then

T.ok(beantwortet >= 20, "Fragen beantwortet: " .. beantwortet)

-- ------------------------------------------------------------------ Spielstand wie aus 1.10.0

abschnitt = "alter Spielstand"
welt("heute", { karte = false })
klick("s:jahr:angebot:scheune:1", "ja")
klick("s:jahr:wahl:reihe:1", "wahl")
klick("s:jahr:etappe:reihe", "zahlen")
do
    local st = JP.s.farms[1]
    -- zwei abgeschlossene Vorhaben, wie 1.10.0 sie schrieb: ohne Kennungen, Spur, Antworten
    st.fertig = { { id = "herdbuch", kapitel = 1, nr = 1, monat = HW.month() - 14, name = "Alter Lader", files = {} },
        { id = "nachbar", kapitel = 1, nr = 2, monat = HW.month() - 3, name = "Alter Schlepper", files = {} } }
    st.festBis, st.briefe, st.briefMonat = nil, nil, nil
    local v = st.reihe
    v.fragen, v.glueckWar, v.glueckRabatt, v.userId = nil, nil, nil, nil
    Stub.save()
    geld = konto()
end
welt("heute", { keepFiles = true, karte = true })
takt()
do
    local st = JP.s.farms[1]
    T.eq(#st.fertig, 2, abschnitt .. " fertige Vorhaben da")
    T.eq(platz("reihe") ~= nil and platz("reihe").zustand, "etappe", abschnitt .. " laufende Etappe da")
    JP.sicht(1)
    T.ok(st.fertig[1].schleife == nil and st.fertig[2].schleife == nil, abschnitt .. " keine Schleife fuer Altes")
    T.ok(st.fertig[1].spur ~= nil or JP.spur.stelle(st.fertig[1]) ~= nil, abschnitt .. " Spur nachgetragen")
    T.ok(not st.fertig[1].jahrestagWar or HW.month() - st.fertig[1].monat >= 12, abschnitt .. " Jahrestag passt")
    lesen()
    for _ = 1, 30 do
        local v = platz("reihe")
        if v == nil then break end
        if v.zustand == "etappe" then
            if not v.rechnung.ok then klick("s:jahr:etappe:reihe", "zahlen") end
            v = platz("reihe")
            if v ~= nil and v.zustand == "etappe" then
                for _, w in ipairs(waehle(v, JP.defVon(v).etappen[v.etappe], "feld")) do
                    if platz("reihe") == v and v.wege ~= nil then schaffe(w) end
                end
            end
            monat(1)
        elseif v.zustand == "warten" then monat(1)
        elseif v.zustand == "uebergabe" then klick("s:jahr:uebergabe:reihe", "abholen")
        else break end
        lesen()
    end
    T.eq(platz("reihe"), nil, abschnitt .. " zu Ende gespielt")
    JP.sicht(1)
    T.eq(#JP.s.farms[1].fertig, 3, abschnitt .. " drittes Vorhaben fertig")
    T.ok(JP.s.farms[1].fertig[3].schleife == true, abschnitt .. " neue Maschine mit Schleife")
end
T.ok(not modLog():find("stack traceback", 1, true), abschnitt .. " kein Fehler im Log")

-- ------------------------------------------------------------------ Kapitel 2 trotz Sperre von Kapitel 1

abschnitt = "Sperre je Kapitel"
welt("heute")
do
    local st = JP.hof(1)
    st.start = monatZurueck(48)
    st.fertig = { { id = "scheune", kapitel = 1, nr = 1, monat = monatZurueck(2), name = "Alt", files = {} } }
    st.gesperrt = { scheune = HW.month() + 40 }
    st.letzteTags = {}
    local d = JP.def("scheune", 2)
    if d ~= nil then
        T.ok(JP.passt(1, st, d, JP.hofbild(1), true), "Kapitel 2 ist nicht von Kapitel 1 gesperrt")
        T.ok(not JP.passt(1, st, JP.def("scheune", 1), JP.hofbild(1), true), "Kapitel 1 bleibt gesperrt")
        st.gesperrt[JP.sperrKey("scheune", 2)] = HW.month() + 40
        T.ok(not JP.passt(1, st, d, JP.hofbild(1), true), "eigene Sperre von Kapitel 2")
    end
end

-- ------------------------------------------------------------------ Stoerfaelle

-- das erste Angebot auf jedem Hof
for _, hof in ipairs(L.NAMEN) do
    abschnitt = hof .. " erstes Angebot"
    welt(hof)
    local st = JP.hof(1)
    local paar = st.angebot ~= nil and table.concat(st.angebot.paar, ",") or "keins"
    realPrintFn("TEST erstes Angebot " .. hof .. ": " .. paar)
    T.ok(st.angebot ~= nil and st.angebot.paar[1] == "scheune:1", abschnitt .. " scheune zuerst: " .. paar)
    if hof ~= "acker" then T.eq(st.angebot and #st.angebot.paar, 2, abschnitt .. " zwei zur Wahl: " .. paar) end
    lesen()
end

-- zwei Spieler klicken gleichzeitig
abschnitt = "zwei Spieler"
welt("heute")
local start = konto()
kandidatenRufe = 0
T.ok((klick("s:jahr:angebot:scheune:1", "ja")), "erster nimmt an")
T.ok(not (klick("s:jahr:angebot:herdbuch:1", "ja")), "zweiter bekommt eine Absage")
T.ok(not (klick("s:jahr:angebot:scheune:1", "ja")), "auch dasselbe nicht")
T.eq(kandidatenRufe, 1, "einmal gesucht")
T.ok((klick("s:jahr:wahl:reihe:1", "wahl")), "erste Wahl")
T.ok(not (klick("s:jahr:wahl:reihe:2", "wahl")), "zweite Wahl zu spaet")

-- Maschinensuche nur auf Knopfdruck und beim Monatswechsel
for _ = 1, 200 do takt() end
T.eq(kandidatenRufe, 1, "nie im Takt gesucht")

-- Meldungen ans Netz bei Feldarbeit: hoechstens alle 2 Sekunden
local gesendet, setState = 0, HW.net.setState
HW.net.setState = function(id, farmId)
    local neu = setState(id, farmId)
    if neu and id == "jahr" then gesendet = gesendet + 1 end
    return neu
end
local z = BR.fremd.jahr.liste(1)[1]
local t = z.teile[1]
for _ = 1, 200 do       -- 20 Sekunden, jedes Zehntel ein neuer Stand
    t.stand = math.min(t.ziel * 0.9, (t.stand or 0) + t.ziel / 400)
    BR.geprueft(1, z)
    Stub.update(100)
end
T.ok(gesendet >= 1 and gesendet <= 10, "Sendungen in 20 s: " .. gesendet)
HW.net.setState = setState

-- Zeitsprung ueber drei Monate
abschnitt = "Zeitsprung"
welt("heute")
klick("s:jahr:angebot:herdbuch:1", "ja")
klick("s:jahr:wahl:reihe:1", "wahl")
local v = platz("reihe")
T.eq(v.zustand, "etappe", "in Etappe 1")
v.wege[#v.wege + 1] = { seite = "tiere", kid = "JT_trogmonat", z = { id = "probe", kid = "JT_trogmonat", fremd = "jahr",
    an = true, sofort = true, teile = { { art = "monat", pruef = "trog", ziel = 2, stand = 0 } } } }
start = konto()
Stub.skipMonths(3)
takt() takt()
T.eq(v.wege[#v.wege].z.teile[1].stand, 1, "drei uebersprungene Monate zaehlen einmal")
T.eq(konto(), start, "Zeitsprung bucht nichts")
Stub.skipMonths(3)
takt()
T.eq(platz("reihe").zustand, "warten" == platz("reihe").zustand and "warten" or "etappe", "kein Absturz")
T.eq(konto(), start, "auch dann nichts")

-- echte Messung durch das Brett: Futter nachfuellen schafft den Trog-Weg
abschnitt = "Trog echt gemessen"
welt("heute")
JP.ZEILEN.JT_aufnahme = JP.ZEILEN.JT_trog
JP.ZEILEN.JT_trogmonat = JP.ZEILEN.JT_trog
-- auch die spaeter dazugekommenen Aufgaben dieser Etappe, sonst wuerfelt es eine davon
for _, d in ipairs(JP.VORHABEN) do
    if d.id == "herdbuch" and d.kapitel == 1 then
        for _, kid in ipairs(d.etappen[1].tiere) do JP.ZEILEN[kid] = JP.ZEILEN.JT_trog end
    end
end
klick("s:jahr:angebot:herdbuch:1", "ja")
klick("s:jahr:wahl:reihe:1", "wahl")
klick("s:jahr:etappe:reihe", "zahlen")
v = platz("reihe")
local trog
for _, w in ipairs(v.wege or {}) do if w.z.teile[1].art == "trog" then trog = w end end
T.ok(trog ~= nil, "Trog-Weg da")
if trog ~= nil then
    local ziel = trog.z.teile[1].ziel
    -- jeder macht seinen Teil: halb so viel wie frueher (anderthalb Monate)
    T.ok(ziel >= 0.75 * BR.hofbild(1, {}, {}).verbrauchFutter, "halbe anderthalb Monate: " .. ziel)
    takt()
    for _, s in ipairs(BR.hofbild(1, {}, {}).staelle) do s.obj.futter = s.obj.futter + ziel break end
    for _ = 1, 4 do Stub.update(10000) end
    local fertig = platz("reihe").zustand ~= "etappe" or platz("reihe").etappe > 1
    for _, w in ipairs(platz("reihe").wege or {}) do fertig = fertig or (w.seite == "tiere" and w.ok == true) end
    T.ok(fertig, "gemessen: " .. tostring(trog.z.teile[1].stand) .. " von " .. ziel)
end

-- Auftragsketten fehlt
abschnitt = "ohne Auftragsketten"
welt("heute", { ohneAk = true })
for _ = 1, 3 do monat(1) end
T.eq(JP.hof(1).angebot, nil, "kein Angebot")
T.eq(#(JP.zeilen(1) or {}), 0, "keine Zeilen")
welt("heute")
klick("s:jahr:angebot:scheune:1", "ja")
klick("s:jahr:wahl:reihe:1", "wahl")
g_currentMission.hofMaschine = nil
klick("s:jahr:etappe:reihe", "zahlen")
start = konto()
for _, w in ipairs(platz("reihe").wege) do
    if platz("reihe").zustand == "etappe" then schaffe(w) end
end
T.eq(platz("reihe").zustand, "warten", "Etappe zaehlt auch ohne")
for _ = 1, 3 do monat(1) end
T.ok(platz("reihe") ~= nil, "Laufendes bleibt")
T.eq(konto(), start, "nichts gebucht")
T.ok(not modLog():find("stack traceback", 1, true), "kein Fehler im Log")

-- Hof ohne Geld von Anfang an
abschnitt = "ohne Geld"
welt("heute")
g_farmManager:getFarmById(1).money = 0
T.ok((klick("s:jahr:angebot:scheune:1", "ja")), "annehmen kostet nichts")
T.ok((klick("s:jahr:wahl:reihe:1", "wahl")), "waehlen kostet nichts")
local ok, text = klick("s:jahr:etappe:reihe", "zahlen")
T.ok(not ok and text == "!hw_jp_ui_geld" and konto() == 0, "Rechnung abgelehnt")
T.ok((klick("s:jahr:etappe:reihe", "nein")), "abbrechen geht")
T.eq(konto(), 0, "nichts zurueck")

-- Hof geloescht
abschnitt = "Hof weg"
welt("heute")
klick("s:jahr:angebot:scheune:1", "ja")
klick("s:jahr:wahl:reihe:1", "wahl")
T.ok(#BR.fremd.jahr.liste(1) > 0, "Zettel da")
g_messageCenter:publish(MessageType.FARM_DELETED, 1)
T.eq(JP.s.farms[1], nil, "alles weg")
T.eq(#BR.fremd.jahr.liste(1), 0, "keine Zettel")
T.eq(#karten(), 0, "keine Karten")

end

-- ------------------------------------------------------------------ Texte

abschnitt = "Texte"
T.eq(#SCHLECHT, 0, "kein roher Schluessel oder Platzhalter: " .. table.concat(SCHLECHT, "\n", 1, math.min(#SCHLECHT, 8)))
T.ok(#TEXTE > 300, "Texte gesehen: " .. #TEXTE)
local ziel = os.getenv("JP_TEXTE")
if ziel ~= nil and ziel ~= "" then
    local f = assert(io.open(ziel, DL_NEU and "ab" or "wb"))
    f:write(table.concat(TEXTE, "\n"), "\n")
    f:close()
end
