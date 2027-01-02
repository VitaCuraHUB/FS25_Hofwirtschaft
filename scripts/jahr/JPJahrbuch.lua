-- FS25_Hofwirtschaft - Jahresprogramm: das Jahrbuch. Im Januar ein Brief mit vier bis sechs Saetzen aus dem, was
-- im alten Jahr wirklich war. Der Server sammelt und speichert Schluessel und Zahlen, uebersetzt wird beim Spieler.
-- Er geht nie von selbst auf: er liegt als Post da und als Zeile unter "Heute". Den ersten gibt es erst, wenn
-- mindestens eine Etappe geschafft ist. Im Spiel gesehen: Brief im Januar nach einem ganzen Vorhaben.

local JP = HW.jahr
local J = {}
JP.jahrbuch = J

J.MIN, J.MAX = 4, 6          -- Saetze je Brief
J.BEHALTEN = 12              -- Jahre
J.HOFALTER = 3               -- Monate, die ein Hof mindestens da sein muss
J.AUFTAKTE, J.SCHLUESSE, J.FUELLER = 3, 3, 2

local function warne(was, err)
    HW.warnOnce("jahr:buch:" .. was, "Jahrbuch (" .. was .. "): " .. tostring(err))
end

local function S(key, ...) return { k = key, a = { ... } } end

-- ------------------------------------------------------------------ Nachwuchs zaehlen

local ARTEN = { { "heep", "schaf" }, { "oat", "ziege" }, { "hick", "huhn" }, { "orse", "pferd" }, { "ig", "schwein" },
    { "ow", "rind" } }

function J.geboren(farmId, name, anzahl)
    if not HW.isServer() or not HW.vehicles.isRealFarm(farmId) then return end
    local art = "tier"
    for _, a in ipairs(ARTEN) do
        if string.find(name, a[1], 1, true) ~= nil then art = a[2] break end
    end
    local st = JP.hof(farmId)
    local jahr = HW.yearOf(HW.month())
    st.nachwuchs = st.nachwuchs or {}
    st.nachwuchs[jahr] = st.nachwuchs[jahr] or {}
    st.nachwuchs[jahr][art] = (st.nachwuchs[jahr][art] or 0) + anzahl
end

function J.haken()
    if not HW.isServer() or HW.hooks == nil or FarmManager == nil or FarmManager.updateFarmStats == nil then return end
    HW.hooks.wrap(FarmManager, "updateFarmStats", "jahr", function(orig, self, farmId, name, value, ...)
        local r = orig(self, farmId, name, value, ...)
        if type(name) == "string" and string.sub(name, 1, 5) == "breed" and (tonumber(value) or 0) > 0 then
            local ok, err = pcall(J.geboren, farmId, name, value)
            if not ok then warne("geboren", err) end
        end
        return r
    end, { label = "FarmManager.updateFarmStats (Jahrbuch)", lean = true })
end

-- ------------------------------------------------------------------ Was war

local function zettel(farmId, jahr)
    local br = HW.brett
    local st = br ~= nil and br.s ~= nil and br.s.farms ~= nil and br.s.farms[farmId] or nil
    local n = 0
    for _, c in ipairs(st ~= nil and st.chronik or {}) do
        if c.monat ~= nil and HW.yearOf(c.monat) == jahr then n = n + 1 end
    end
    return n
end

-- Monat mit den hoechsten Einnahmen (aus den Buechern der Bank)
local function besterMonat(farmId, jahr)
    local bank = HWBank
    local st = bank ~= nil and bank.farms ~= nil and bank.farms[farmId] or nil
    local bester, summe = nil, 0
    for m = jahr * 12 + 1, jahr * 12 + 12 do
        local e = st ~= nil and st.einnahmen ~= nil and tonumber(st.einnahmen[m]) or 0
        if e > summe then bester, summe = m, e end
    end
    return bester, summe
end

local function katzen(farmId)
    local leben = g_currentMission ~= nil and g_currentMission.hofLeben or nil
    local fn = leben ~= nil and leben.stand ~= nil and leben.stand.katzen or nil
    local out = {}
    if type(fn) ~= "function" then return out end
    local ok, liste = pcall(fn, farmId)
    if not ok then
        warne("katzen", liste)
        return out
    end
    for _, k in ipairs(type(liste) == "table" and liste or {}) do
        if type(k) == "table" and type(k.name) == "string" and k.name ~= "" then out[#out + 1] = k.name end
    end
    return out
end

local function titel(f) return "hw_jp_" .. f.id .. (f.kapitel or 1) .. "_t" end

-- der erste Anlasser (Monat steht am Vorhaben oder am fertigen Eintrag)
local function anlasser(x, jahr)
    local a = x ~= nil and x.moment ~= nil and x.moment.anlasser or nil
    if a == nil or a.monat == nil or HW.yearOf(a.monat) ~= jahr then return nil end
    return S("hw_jb_anlasser", { m = HW.monthOfYear(a.monat) })
end

-- was es von den Maschinen dieses Jahres noch zu erzaehlen gibt
local function ausDerWerkstatt(st, fertig, jahr, out)
    for _, slot in ipairs({ "reihe", "fest" }) do
        local a = anlasser(st[slot], jahr)
        if a ~= nil then out[#out + 1] = a end
    end
    for _, f in ipairs(fertig) do
        local a = anlasser(f, jahr)
        if a ~= nil then out[#out + 1] = a end
        if f.id == "scheune" and (f.fundOrt == "museum" or f.fundOrt == "bahnhof") then
            out[#out + 1] = S("hw_jb_vergaser_" .. f.fundOrt)
        end
        if f.lack == "alt" or f.lack == "neu" then out[#out + 1] = S("hw_jb_lack_" .. f.lack) end
    end
end

-- gibt es schon etwas zu erzaehlen? Den ersten Brief erst nach der ersten geschafften Etappe
function J.erlebt(st)
    if #(st.jahrbuch or {}) > 0 or #(st.fertig or {}) > 0 then return true end
    for _, slot in ipairs({ "reihe", "fest" }) do
        local v = st[slot]
        if v ~= nil and (v.zustand == "warten" or v.zustand == "uebergabe" or (v.zustand == "etappe" and (v.etappe or 1) > 1)) then
            return true
        end
    end
    return false
end

-- die Saetze ueber das Jahr, wichtigstes zuerst; was nur ergaenzt (Namen), kommt ans Ende
function J.tatsachen(farmId, st, jahr)
    local out, dazu = {}, {}

    local fertig = {}
    for _, f in ipairs(st.fertig or {}) do
        if f.monat ~= nil and HW.yearOf(f.monat) == jahr then fertig[#fertig + 1] = f end
    end
    if #fertig == 1 then
        local f = fertig[1]
        if f.taufe ~= nil then out[#out + 1] = S("hw_jp_fest_jb_vorhaben_taufe", { t = titel(f) }, f.taufe)
        else
            out[#out + 1] = S("hw_jp_fest_jb_vorhaben", { t = titel(f) })
            dazu[#dazu + 1] = S("hw_jp_fest_jb_namenlos", tostring(f.name))
        end
    elseif #fertig > 1 then
        local namen, getauft = {}, {}
        for i, f in ipairs(fertig) do
            namen[i] = { t = titel(f) }
            if f.taufe ~= nil then getauft[#getauft + 1] = f.taufe end
        end
        out[#out + 1] = S("hw_jp_fest_jb_mehrere", { liste = namen })
        if #getauft > 0 then dazu[#dazu + 1] = S("hw_jp_fest_jb_getauft", { liste = getauft }) end
    end

    ausDerWerkstatt(st, fertig, jahr, out)

    local n = zettel(farmId, jahr)
    if n == 1 then out[#out + 1] = S("hw_jp_fest_jb_zettel1")
    elseif n > 1 then out[#out + 1] = S("hw_jp_fest_jb_zettel", n) end

    local monat, summe = besterMonat(farmId, jahr)
    if monat ~= nil then
        out[#out + 1] = S("hw_jp_fest_jb_monat", { m = HW.monthOfYear(monat) }, { geld = math.floor(summe + 0.5) })
    end

    local nach = st.nachwuchs ~= nil and st.nachwuchs[jahr] or nil
    local art, zahl = nil, 0
    for _, a in ipairs({ "schaf", "ziege", "rind", "schwein", "huhn", "pferd", "tier" }) do
        local w = nach ~= nil and nach[a] or 0
        if w > zahl then art, zahl = a, w end
    end
    if art ~= nil then
        if zahl == 1 then out[#out + 1] = S("hw_jp_fest_jb_" .. art .. "1")
        else out[#out + 1] = S("hw_jp_fest_jb_" .. art, zahl) end
    end

    local k = katzen(farmId)
    if #k == 1 then out[#out + 1] = S("hw_jp_fest_jb_katze", k[1])
    elseif #k > 1 then out[#out + 1] = S("hw_jp_fest_jb_katzen", { liste = k }) end

    local v = st.reihe
    if v ~= nil and (v.zustand == "etappe" or v.zustand == "warten" or v.zustand == "uebergabe") then
        dazu[#dazu + 1] = S("hw_jp_fest_jb_laeuft", { t = "hw_jp_" .. v.id .. (v.kapitel or 1) .. "_t" })
    end
    for _, x in ipairs(dazu) do out[#out + 1] = x end
    return out
end

-- Auftakt, Tatsachen, Schluss: zusammen J.MIN bis J.MAX Saetze
function J.brief(farmId, st, jahr)
    local tat = J.tatsachen(farmId, st, jahr)
    local function wahl(was, n) return (JP.streu("jp_buch_" .. was, farmId, jahr) % n) + 1 end
    local out = { S("hw_jp_fest_jb_auftakt_" .. wahl("auftakt", J.AUFTAKTE)) }
    for i = 1, math.min(#tat, J.MAX - 1) do out[#out + 1] = tat[i] end
    for i = 1, J.FUELLER do
        if #out + 1 >= J.MIN then break end
        out[#out + 1] = S("hw_jp_fest_jb_still_" .. i)
    end
    if #out < J.MAX then out[#out + 1] = S("hw_jp_fest_jb_schluss_" .. wahl("schluss", J.SCHLUESSE)) end
    return out
end

-- Server: ist ein neues Jahr angebrochen, kommt der Brief ueber das alte (nachgeholte Jahre nur einmal)
function J.pruefen(farmId)
    local st = JP.s.farms[farmId]
    local monat = HW.month()
    if st == nil or st.start == nil or monat <= 0 then return false end
    -- "neu" gilt fuer den Monat, in dem der Brief kam: so sieht ihn jeder am Hof, nicht nur der erste
    for _, b in ipairs(st.jahrbuch or {}) do
        if b.neu then
            b.monat = b.monat or monat
            if monat > b.monat then
                b.neu = nil
                JP.melde(farmId)
            end
        end
    end
    local jahr = HW.yearOf(monat)
    if st.jbJahr == nil then
        -- erster Blick (auch alter Spielstand): steht gerade der Januar an, gleich ueber das alte Jahr
        st.jbJahr = (HW.monthOfYear(monat) == 1 and HW.yearOf(st.start) < jahr) and jahr - 1 or jahr
    end
    if jahr <= st.jbJahr then return false end
    st.jbJahr = jahr
    if monat - st.start < J.HOFALTER or not J.erlebt(st) then return false end
    st.jahrbuch = st.jahrbuch or {}
    table.insert(st.jahrbuch, { jahr = jahr - 1, saetze = J.brief(farmId, st, jahr - 1), neu = true,
        monat = monat })
    while #st.jahrbuch > J.BEHALTEN do table.remove(st.jahrbuch, 1) end
    for alt in pairs(st.nachwuchs or {}) do
        if alt < jahr then st.nachwuchs[alt] = nil end
    end
    JP.post(farmId, "info", "hw_jp_fest_msg_jahrbuch")
    JP.melde(farmId)
    return true
end

function J.tick()
    if not JP.laeuft() then return end
    for _, farmId in ipairs(JP.hoefe()) do J.pruefen(farmId) end
end

-- ------------------------------------------------------------------ Abgleich und Aktion

local sichtVorher = JP.sicht
function JP.sicht(farmId)
    local data = sichtVorher(farmId)
    local st = JP.s.farms[farmId]
    local buch = st ~= nil and st.jahrbuch or nil
    if buch ~= nil and #buch > 0 then
        data.fest = data.fest or {}
        data.fest.jahre = {}
        -- die letzten drei reichen zum Nachlesen
        for i = #buch, math.max(1, #buch - 2), -1 do
            table.insert(data.fest.jahre, buch[i])
        end
    end
    return data
end

-- ------------------------------------------------------------------ Texte (Spieler-PC)

local function teil(a)
    if type(a) == "table" then
        if a.liste ~= nil then
            local namen = {}
            for i, x in ipairs(a.liste) do namen[i] = teil(x) end
            if #namen < 2 then return namen[1] or "" end
            local letzter = table.remove(namen)
            return table.concat(namen, ", ") .. " " .. HW.menu.text("hw_jp_fest_und") .. " " .. letzter
        end
        if a.m ~= nil then return HW.monthName(a.m) or tostring(a.m) end
        -- Titel eines Vorhabens, in Anfuehrungszeichen der Sprache
        if a.t ~= nil then return string.format(HW.menu.text("hw_jp_fest_zitat"), HW.menu.text(a.t)) end
        return HW.menu.cell(a)
    end
    if type(a) == "string" and string.sub(a, 1, 3) == "hw_" then return HW.menu.text(a) end
    return tostring(a)
end

function J.satz(s)
    local args = {}
    for i, a in ipairs(s.a or {}) do args[i] = teil(a) end
    local text = HW.menu.text(s.k)
    if #args > 0 then
        local ok, res = pcall(string.format, text, unpack(args))
        if ok then return res end
    end
    return text
end

local function jahrText(b) return HW.menu.cell({ key = "hw_jp_fest_jb_jahr", tostring(b.jahr + 1) }) end

-- der ganze Brief eines Jahres
function J.text(b)
    local zeilen = {}
    for i, s in ipairs(b.saetze or {}) do zeilen[i] = J.satz(s) end
    return HW.menu.cell({ key = "hw_jp_fest_jb_kopf", tostring(b.jahr + 1) }) .. "\n\n" .. table.concat(zeilen, "\n")
end

local function jahre(farmId)
    local data = JP.daten(farmId)
    return data ~= nil and data.fest ~= nil and data.fest.jahre or nil
end

function J.lesen(farmId, b)
    b = b or (jahre(farmId) or {})[1]
    if b == nil or HW.net == nil or HW.net.queueWindow == nil then return false end
    HW.net.queueWindow(J.text(b), farmId)
    return true
end

local zeilenVorher = JP.zeilen
function JP.zeilen(farmId)
    local out = zeilenVorher(farmId)
    if out == nil or not (HW.state() == "normal" and HW.isModuleOn("jahr") and HW.settings.isOn("J1"))
        or not HW.vehicles.isRealFarm(farmId) then return out end
    for _, r in ipairs(out) do
        if r.key == "hof:hwJahr:maschinen" then r.text = HW.menu.text("hw_jp_fest_maschinen_jahre") end
    end
    local liste = jahre(farmId)
    if liste == nil or liste[1] == nil then return out end
    local blatt = {}
    for _, b in ipairs(liste) do
        for i, s in ipairs(b.saetze or {}) do
            blatt[#blatt + 1] = { i == 1 and jahrText(b) or "", J.satz(s) }
        end
    end
    local neuestes = liste[1]
    out[#out + 1] = { key = "hof:hwJahr:jahrbuch", block = "lang", revier = "beide", neu = neuestes.neu == true,
        text = HW.menu.text("hw_jp_fest_jb_zeile"), rechts = jahrText(neuestes), blatt = blatt,
        aktion = { text = HW.menu.text("hw_jp_fest_jb_lesen"), disabled = false,
            run = function() J.lesen(farmId, neuestes) end } }
    return out
end

-- Karte "Unsere Maschinen" unter "Besonderes": heisst mit Jahrbuch "Unsere Maschinen und Jahre"
local kartenVorher = JP.karten
function JP.karten(farmId)
    local out = kartenVorher(farmId)
    for _, k in ipairs(out) do
        if k.key == "maschinen" then
            k.title = "!hw_jp_fest_maschinen_jahre"
            local st = JP.s.farms[farmId]
            if st ~= nil and st.jahrbuch ~= nil and #st.jahrbuch > 0 then
                k.lines[#k.lines + 1] = "!hw_jp_fest_karte_jahrbuch"
            end
        end
    end
    return out
end

function J.update(dt)
    if not JP.gestartet then return end
    J.uhr = (J.uhr or 0) + dt
    if J.uhr < JP.WERTE.takt_ms then return end
    J.uhr = 0
    if HW.isServer() then
        local ok, err = pcall(J.tick)
        if not ok then warne("takt", err) end
    end
end

local startVorher = JP.onStart
function JP.onStart()
    startVorher()
    J.uhr = 0
    local ok, err = pcall(J.haken)
    if not ok then warne("haken", err) end
end

addModEventListener({ update = function(_, dt) J.update(dt) end })
