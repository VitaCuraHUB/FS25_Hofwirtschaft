-- FS25_Hofwirtschaft - Dorfbrett: Anzeige. Der Server schickt Schluessel und Zahlen, uebersetzt wird am Spieler-PC.
-- Liste "Heute" (hofMenu.heute.hwBrett), Kopfzeile (hofMenu.kopf.hwBrett), Schlaf-Rueckfrage, Hofchronik und ohne
-- ServerRules eine einfache Liste in der Uebersicht. UNGETESTET im Spiel.

local BR = HW.brett
local W = BR.WERTE

-- ------------------------------------------------------------------ Server: Sicht und Abgleich

function BR.sicht(farmId)
    local st = BR.hof(farmId)
    local monat = HW.month()
    local zettel = {}
    for i, z in ipairs(st.zettel) do
        local teile = {}
        for k, t in ipairs(z.teile) do
            teile[k] = { art = t.art, ware = t.ware, ziel = math.floor(t.ziel + 0.5), stand = math.floor((t.stand or 0) + 0.001),
                sname = t.sname, nid = t.station ~= nil and BR.netzId(t.station) or nil, x = t.x, z = t.z,
                darfLeer = t.darfLeer }
        end
        zettel[i] = { id = z.id, kid = z.kid, revier = z.revier, wer = z.wer, name = z.name, teile = teile, wert = z.wert,
            bes = z.bes, zuschuss = z.zuschuss, an = z.an, fertig = z.fertig, gescheitert = z.gescheitert,
            monat = z.monat, bis = z.bis, macher = z.macher, ende = BR.amMonatsende(z) or nil,
            ohneGeld = z.an and z.ohneGeld or (not z.an and BR.kasseLeer(farmId)) or nil }
    end
    return { monat = monat, lauf = st.monat, zettel = zettel, frei = BR.nochFrei(farmId), chronik = st.chronik, leer = st.leer == true,
        dorf = BR.dorfSicht() }
end

function BR.encode(farmId)
    if not HW.vehicles.isRealFarm(farmId) then return nil end
    return HW.codec.encode(BR.sicht(farmId))
end

function BR.apply(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return false end
    if not HW.isServer() then BR.client[farmId] = data end
    if HW.heute ~= nil and HW.heute.neu ~= nil then HW.heute.neu() end
    return true
end

function BR.melde(farmId)
    BR.schmutzig[farmId] = nil
    if HW.net ~= nil then HW.net.setState("brett", farmId) end
end

-- die Sicht, die dieser PC kennt
function BR.daten(farmId)
    if HW.isServer() then return BR.sicht(farmId) end
    return BR.client[farmId]
end

-- ------------------------------------------------------------------ Texte

local function T(key, ...) return HW.menu.cell({ key = key, ... }) end
local function zahl(n) return HW.menu.cell(n) end
local function geld(n) return HW.menu.cell({ geld = n }) end
local function ware(w) return HW.menu.cell("fillType_" .. tostring(w)) end

function BR.wer(z) return z.name or T("hw_brett_wer_" .. z.wer) end

function BR.titelText(z)
    local t = T("hw_brett_" .. z.kid .. "_t")
    if z.bes then return T("hw_brett_besonders", t) end
    return t
end

function BR.standText(z)
    local out = {}
    for _, t in ipairs(z.teile) do
        local stand = z.fertig and t.ziel or t.stand
        local s
        if t.art == "liefer" then
            s = T("hw_brett_s_liefer", zahl(stand), zahl(t.ziel), ware(t.ware), BR.stellenName(t) or "?")
        elseif t.art == "herstellen" then
            s = T("hw_brett_s_herstellen", zahl(stand), zahl(t.ziel), ware(t.ware))
        elseif t.art == "kauf" then
            s = T("hw_brett_s_kauf", geld(stand), geld(t.ziel))
        elseif t.art == "gesund" then
            s = T("hw_brett_s_gesund", zahl(W.gesundZiel))
        else
            s = T("hw_brett_s_" .. t.art, zahl(stand), zahl(t.ziel))
        end
        out[#out + 1] = s
    end
    return table.concat(out, ", ")
end

-- letzter Monat, in dem der Zettel noch zaehlt
function BR.bisMonat(z)
    if z.bis ~= nil then return z.bis end
    if z.ende then return math.max(z.monat, HW.month()) end
    return z.monat + 1
end

-- laeuft beim naechsten Monatswechsel ab und ist schon etwas wert: gehoert vor das Schlafen
function BR.laeuftAb(z)
    if not z.an or z.fertig or z.gescheitert or BR.bisMonat(z) > HW.month() then return false end
    if z.ende then return true end
    return BR.fortschritt(z) > 0
end

local function dank(z)
    if z.ohneGeld then return T("hw_brett_dank_chronik") end
    if z.zuschuss then return T("hw_brett_dank_zuschuss", geld(z.wert)) end
    return geld(z.wert)
end

local function wo(z)
    local namen, gesehen = {}, {}
    for _, t in ipairs(z.teile) do
        local name = BR.stellenName(t)
        if name ~= nil and not gesehen[name] then
            gesehen[name] = true
            namen[#namen + 1] = name
        end
    end
    if #namen == 0 then return T("hw_brett_wo_hof") end
    return table.concat(namen, ", ")
end

local function rechts(z)
    if z.ohneGeld then return T("hw_brett_ehre") end
    if z.zuschuss then return T("hw_brett_bis_geld", geld(z.wert)) end
    return geld(z.wert)
end

local function sende(name, id)
    return function() HW.net.sendAction("brett", name, { id }) end
end

local function zeile(z, frei, dorf)
    local block = BR.laeuftAb(z) and "muss" or "dorf"
    -- im Dorfbrett-Block setzt ServerRules selbst "Besonders:" davor (Feld besonders)
    local r = { key = "hof:hwBrett:" .. z.id, block = block, revier = z.revier, besonders = z.bes == true,
        text = block == "dorf" and T("hw_brett_" .. z.kid .. "_t") or BR.titelText(z), rechts = rechts(z), ort = wo(z),
        farbe = z.bes and "blau" or nil }
    -- "wer" heisst: wer es macht. Der Absender steht im Blatt
    if z.an then r.wer = (z.macher ~= nil and z.macher ~= "") and z.macher or T("hw_brett_wer_hof") end
    if z.fertig then
        r.folge = T(z.zuschuss and "hw_brett_f_wartet" or "hw_brett_f_fertig")
    elseif z.gescheitert then
        r.folge = T("hw_brett_f_leer")
    elseif z.an then
        r.folge = BR.standText(z)
        if z.macher ~= nil and z.macher ~= "" then r.folge = T("hw_brett_f_macht", z.macher, r.folge) end
        r.aktion = { text = T("hw_brett_btn_nicht"), disabled = false, run = sende("abgeben", z.id) }
    else
        local voll = not z.bes and frei <= 0
        if voll then
            r.folge = T("hw_brett_f_voll")
        elseif z.bes then
            r.folge = T("hw_brett_f_bes")
        else
            r.folge = T("hw_brett_f_frei", zahl(frei))
        end
        r.aktion = { text = T("hw_brett_btn_mach"), disabled = voll, run = sende("annehmen", z.id) }
    end
    for _, t in ipairs(z.teile) do
        if t.x ~= nil then r.x, r.z = t.x, t.z break end
    end
    r.blatt = {
        { T("hw_brett_l_was"), T("hw_brett_was", BR.wer(z), T("hw_brett_" .. z.kid .. "_s")) },
        { T("hw_brett_l_stand"), BR.standText(z) },
        { T("hw_brett_l_bis"), T("hw_brett_bis", HW.menu.monthText(BR.bisMonat(z))) },
        { T("hw_brett_l_dank"), dank(z) },
        { T("hw_brett_l_sonst"), T("hw_brett_sonst") },
        { T("hw_brett_l_zaehlt"), T(z.zuschuss and "hw_brett_zaehlt_zuschuss" or "hw_brett_zaehlt") },
        { T("hw_brett_l_wo"), r.ort },
    }
    if dorf ~= nil then r.blatt[#r.blatt + 1] = BR.dorfSatz(dorf) end
    return r
end

-- besondere zuerst, dann offene Angebote (brauchen den Knopf), dann die angenommenen
local function rang(z)
    if z.bes then return 1 end
    if not z.an then return 2 end
    return 3
end

-- hofMenu.heute.hwBrett
function BR.zeilen(farmId)
    if HW.state() ~= "normal" or not HW.vehicles.isRealFarm(farmId) then return {} end
    if not HW.isModuleOn("brett") or not HW.settings.isOn("Z1") then return {} end
    local data = BR.daten(farmId)
    if data == nil then return nil end
    if data.leer and #data.zettel == 0 then
        local leer = { { key = "hof:hwBrett:leer", block = "dorf", revier = "beide", text = T("hw_brett_leer"), rechts = "" } }
        if data.dorf ~= nil then leer[2] = BR.dorfZeile(data.dorf) end
        return leer
    end
    local liste = {}
    for i, z in ipairs(data.zettel) do liste[i] = { z = z, i = i } end
    table.sort(liste, function(a, b)
        if rang(a.z) ~= rang(b.z) then return rang(a.z) < rang(b.z) end
        return a.i < b.i
    end)
    local out = {}
    for _, e in ipairs(liste) do out[#out + 1] = zeile(e.z, data.frei, data.dorf) end
    if #out > 0 then
        -- fuer ServerRules: Ueberschrift "ihr koennt noch n annehmen" und die Zeile "Im Dorf"
        out.frei, out.kopf = data.frei, BR.kopf()
    end
    if data.dorf ~= nil then out[#out + 1] = BR.dorfZeile(data.dorf) end
    return out
end

-- hofMenu.monat.hwBrett (Spieler-PC): kurze Saetze fuer die eine Meldung zum Monatswechsel.
-- nil = der Server ist mit dem neuen Monat noch nicht durch, {} = nichts
function BR.monatsSaetze(farmId)
    if HW.state() ~= "normal" or not HW.vehicles.isRealFarm(farmId) then return {} end
    if not HW.isModuleOn("brett") or not HW.settings.isOn("Z1") then return {} end
    local data = BR.daten(farmId)
    local monat = HW.month()
    if data == nil or data.lauf ~= monat then return nil end
    local out, dank, summe, neu = {}, {}, 0, 0
    for _, e in ipairs(data.chronik or {}) do
        if e.monat == monat and e.dorf == nil then
            dank[#dank + 1] = e
            summe = summe + (e.wert or 0)
        end
    end
    if #dank > 0 then
        local wer = #dank == 1 and BR.wer(dank[1]) or T("hw_brett_mon_dorf")
        out[#out + 1] = summe > 0 and T("hw_brett_msg_danke", wer, geld(summe)) or T("hw_brett_mon_ehre", wer)
    end
    for _, z in ipairs(data.zettel) do
        if z.monat == monat then neu = neu + 1 end
    end
    if neu == 1 then
        out[#out + 1] = T("hw_brett_mon_neu1")
    elseif neu > 1 then
        out[#out + 1] = T("hw_brett_mon_neu", zahl(neu))
    end
    return out
end

-- hofMenu.kopf.hwBrett: die Zeile ueber dem Dorfbrett
function BR.kopf()
    local monat = HW.month()
    return T("hw_brett_kopf", T("hw_brett_thema_" .. HW.monthOfYear(monat)),
        T("hw_brett_thema_" .. HW.monthOfYear(monat + 1)))
end

-- Schlaf-Rueckfrage ohne ServerRules (mit ServerRules kommen sie aus den "muss"-Zeilen)
function BR.offenZeilen(farmId)
    local out = {}
    if HW.state() ~= "normal" or not HW.settings.isOn("Z1") then return out end
    local data = BR.daten(farmId)
    for _, z in ipairs(data ~= nil and data.zettel or {}) do
        if BR.laeuftAb(z) then
            out[#out + 1] = { text = T("hw_brett_schlaf", BR.titelText(z), BR.standText(z)), folge = T("hw_brett_sonst"),
                ort = wo(z) }
        end
    end
    return out
end

-- ------------------------------------------------------------------ Seiten der Hofwirtschaft

-- ohne ServerRules: das Brett als einfache Liste (der Reiter ist mit ServerRules ausgeblendet)
function BR.uebersichtZeilen(farmId)
    local rows = {}
    if not HW.settings.isOn("Z1") then return rows end
    local data = BR.sicht(farmId)
    local d = data.dorf
    if d ~= nil then
        rows[1] = { c1 = { key = "hw_brett_dorf_titel", "hw_brett_dorf_" .. d.id },
            c2 = { key = "hw_brett_dorf_phase", d.phase, d.phasen } }
    end
    if #data.zettel == 0 then
        if data.leer then rows[#rows + 1] = { c1 = "hw_brett_leer" } end
        return rows
    end
    rows[#rows + 1] = { c1 = "hw_brett_erklaerung" }
    if d ~= nil then rows[#rows + 1] = { c1 = { key = "hw_brett_dorf_zettel", "hw_brett_dorf_" .. d.id } } end
    for _, z in ipairs(data.zettel) do
        local t = z.teile[1]
        local c2
        if z.fertig then
            c2 = "hw_brett_f_fertig"
        elseif t.art == "liefer" then
            c2 = { key = "hw_brett_s_liefer", t.stand, t.ziel, "fillType_" .. t.ware, t.sname or "?" }
        elseif t.art == "herstellen" then
            c2 = { key = "hw_brett_s_herstellen", t.stand, t.ziel, "fillType_" .. t.ware }
        elseif t.art == "kauf" then
            c2 = { key = "hw_brett_s_kauf", { geld = t.stand }, { geld = t.ziel } }
        elseif t.art == "gesund" then
            c2 = { key = "hw_brett_s_gesund", W.gesundZiel }
        else
            c2 = { key = "hw_brett_s_" .. t.art, t.stand, t.ziel }
        end
        local r = { c1 = "hw_brett_" .. z.kid .. "_t", c2 = c2, c3 = z.ohneGeld and "hw_brett_ehre"
            or z.zuschuss and { key = "hw_brett_bis_geld", { geld = z.wert } } or { geld = z.wert } }
        if not z.fertig and not z.gescheitert then
            r.aktion = z.an and "abgeben" or "annehmen"
            r.aktionTitel = z.an and "hw_brett_btn_nicht" or "hw_brett_btn_mach"
            r.args = { z.id }
            if not z.an and not z.bes and data.frei <= 0 then r.aktion, r.args, r.aktionTitel = nil, nil, nil end
        end
        rows[#rows + 1] = r
    end
    return rows
end

function BR.chronikZeilen(farmId)
    local rows = {}
    for i, e in ipairs(BR.hof(farmId).chronik) do
        if i > 12 then break end
        if e.dorf ~= nil then
            local ort = "hw_brett_dorf_" .. e.dorf
            rows[#rows + 1] = { c1 = { monat = e.monat }, c3 = "",
                c2 = e.fertig and { key = "hw_brett_dorf_chr_fertig", ort }
                    or { key = "hw_brett_dorf_chr_phase", ort, e.phase, e.phasen } }
        else
            rows[#rows + 1] = { c1 = { monat = e.monat }, c2 = "hw_brett_" .. e.kid .. "_t",
                c3 = e.wert > 0 and { geld = e.wert } or "hw_brett_ehre" }
        end
    end
    return rows
end

function BR.register()
    HW.menu.registerSection("brett", { reiter = "uebersicht", titel = "hw_brett_titel", key = "brett:brett",
        gruppe = "hw_brett_g", rows = BR.uebersichtZeilen })
    HW.menu.registerSection("brett", { reiter = "jahr", titel = "hw_brett_titel_chronik", key = "brett:chronik",
        gruppe = "hw_amt_g_berichte", rows = BR.chronikZeilen })
end

-- Spieler-PC: beim Wirt anmelden (nie auf dem Dedicated Server)
function BR.anbieten()
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    local m = g_currentMission.hofMenu or { api = 1 }
    g_currentMission.hofMenu = m
    m.heute, m.kopf, m.monat = m.heute or {}, m.kopf or {}, m.monat or {}
    m.heute.hwBrett = BR.zeilen
    m.monat.hwBrett = BR.monatsSaetze
    m.kopf.hwBrett = BR.kopf
    g_currentMission.hofOffen = g_currentMission.hofOffen or {}
    g_currentMission.hofOffen.hwBrett = BR.offenZeilen
    return true
end

function BR.abmelden()
    local m = g_currentMission ~= nil and g_currentMission.hofMenu or nil
    if m ~= nil then
        if m.heute ~= nil then m.heute.hwBrett = nil end
        if m.kopf ~= nil then m.kopf.hwBrett = nil end
        if m.monat ~= nil then m.monat.hwBrett = nil end
    end
    if g_currentMission ~= nil and g_currentMission.hofOffen ~= nil then g_currentMission.hofOffen.hwBrett = nil end
end
