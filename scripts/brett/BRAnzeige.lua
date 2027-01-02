-- FS25_Hofwirtschaft - Dorfbrett: Anzeige. Der Server schickt Schluessel und Zahlen, uebersetzt wird am Spieler-PC.
-- Liste "Heute" (hofMenu.heute.hwBrett), Kopfzeile (hofMenu.kopf.hwBrett), Schlaf-Rueckfrage, Hofchronik und ohne
-- ServerRules eine einfache Liste in der Uebersicht.

local BR = HW.brett
local W = BR.WERTE

-- ------------------------------------------------------------------ Server: Sicht und Abgleich

-- ein Teil, wie er zum Spieler-PC geht (auch fuer Zettel anderer Module)
function BR.teilSicht(t)
    -- Hektar mit Nachkommastellen, alles andere in ganzen Zahlen
    local ha = t.art == "flaeche"
    return { art = t.art, ware = t.ware,
        ziel = ha and math.floor(t.ziel * 10 + 0.5) / 10 or math.floor(t.ziel + 0.5),
        stand = ha and math.floor((t.stand or 0) * 100 + 0.001) / 100 or math.floor((t.stand or 0) + 0.001),
        sname = t.sname, nid = t.station ~= nil and BR.netzId(t.station) or nil, x = t.x, z = t.z,
        darfLeer = t.darfLeer, arbeit = t.arbeit, land = t.land, was = t.was,
        zwischen = t.zwischen, pruef = t.pruef,
        waren = t.waren ~= nil and table.concat(t.waren, " ") or nil }
end

function BR.sicht(farmId)
    local st = BR.hof(farmId)
    local monat = HW.month()
    local zettel = {}
    for i, z in ipairs(st.zettel) do
        local teile = {}
        for k, t in ipairs(z.teile) do teile[k] = BR.teilSicht(t) end
        zettel[i] = { id = z.id, kid = z.kid, satz = z.satz, revier = z.revier, wer = z.wer, name = z.name,
            person = z.person, teile = teile, wert = z.wert,
            bes = z.bes, zuschuss = z.zuschuss, an = z.an, fertig = z.fertig, gescheitert = z.gescheitert,
            monat = z.monat, bis = z.bis, macher = z.macher, ende = BR.amMonatsende(z) or nil,
            ohneGeld = z.an and z.ohneGeld or (not z.an and BR.kasseLeer(farmId)) or nil,
            genug = not z.an and not BR.kasseLeer(farmId) and BR.genug(farmId, z) or nil }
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

function BR.wer(z)
    if z.name ~= nil then return z.name end
    if z.person ~= nil then return T("hw_brett_p_wer_" .. z.person) end
    return T("hw_brett_wer_" .. z.wer)
end

function BR.titelText(z)
    local t = T(BR.titel(z))
    if z.bes then return T("hw_brett_besonders", t) end
    return t
end

-- erlaubte Waren eines Teils (am Spieler-PC ist t.waren ein Text mit Leerzeichen)
local function warenListe(waren)
    if type(waren) ~= "string" then return waren or {} end
    local liste = {}
    for w in string.gmatch(waren, "%S+") do liste[#liste + 1] = w end
    return liste
end

-- die Warennamen in einer Zeile: "A", "A oder B", "A, B oder C", sonst "A, B, C ..."
function BR.warenZelle(waren)
    local l = warenListe(waren)
    if #l == 0 then return nil end
    if #l == 1 then return "fillType_" .. l[1] end
    local key = #l == 2 and "hw_brett_liste2" or #l == 3 and "hw_brett_liste3" or "hw_brett_listeMehr"
    local zelle = { key = key }
    for i = 1, math.min(3, #l) do zelle[i] = "fillType_" .. l[i] end
    return zelle
end

-- ein Teil eines Zettels als Zelle (Schluessel und Zahlen, uebersetzt wird am Spieler-PC)
function BR.standZelle(z, t)
    local stand = z.fertig and t.ziel or t.stand or 0
    if t.art == "erledigt" then
        return { key = "hw_brett_s_erledigt" }
    elseif t.art == "liefer" then
        return { key = "hw_brett_s_liefer", stand, t.ziel, "fillType_" .. t.ware, BR.stellenName(t) or "?" }
    elseif t.art == "herstellen" then
        if t.sname ~= nil then return { key = "hw_brett_s_herstellenBei", stand, t.ziel, "fillType_" .. t.ware, t.sname } end
        return { key = "hw_brett_s_herstellen", stand, t.ziel, "fillType_" .. t.ware }
    elseif t.art == "kauf" then
        return { key = "hw_brett_s_kauf", { geld = stand }, { geld = t.ziel } }
    elseif t.art == "gesund" then
        return { key = "hw_brett_s_gesund", W.gesundZiel }
    elseif t.art == "flaeche" then
        local was = { key = "hw_brett_s_flaeche", "hw_brett_a_" .. (t.arbeit == "*" and "alles" or t.arbeit), stand, t.ziel }
        if t.land ~= nil then return { key = "hw_brett_s_aufFeld", was, t.land } end
        return was
    elseif t.art == "stehen" then
        return { key = "hw_brett_s_stehen", t.ziel }
    elseif t.art == "ort" then
        local name = BR.stellenName(t) or "?"
        if t.was == "ballen" then
            local sorten = BR.warenZelle(t.waren)
            if sorten ~= nil then return { key = "hw_brett_s_ortBallenWare", stand, t.ziel, sorten, name } end
            return { key = "hw_brett_s_ortBallen", stand, t.ziel, name }
        end
        if t.was == "stamm" and t.ziel > 1 then
            return { key = "hw_brett_s_staemme", stand, t.ziel, name }
        end
        if t.was == "stamm" then
            return { key = stand >= t.ziel and "hw_brett_s_stammDa" or "hw_brett_s_stamm", name }
        end
        local waren = BR.warenZelle(t.waren)
        if waren ~= nil then return { key = "hw_brett_s_ladungWare", stand, t.ziel, waren, name } end
        return { key = "hw_brett_s_ladung", stand, t.ziel, name }
    end
    return { key = "hw_brett_s_" .. t.art, stand, t.ziel }
end

-- "So geht's": je Art von Ziel ein Textschluessel, jeder nur einmal. z = der Zettel (fuer den Trog, der nie leer sein darf)
function BR.wieKey(t, z)
    if t.art == "flaeche" then
        if t.zwischen then return "hw_brett_wie_a_zwischen" end
        return "hw_brett_wie_a_" .. (t.arbeit == "*" and "alles" or tostring(t.arbeit))
    elseif t.art == "ort" then
        return "hw_brett_wie_ort_" .. tostring(t.was)
    elseif t.art == "monat" then
        return "hw_brett_wie_monat_" .. tostring(t.pruef)
    elseif t.art == "trog" and not t.darfLeer and z ~= nil and z.fremd == nil then
        -- BRMotor.messenHof: dieser Zettel scheitert, sobald ein Trog leer ist
        return BR.amMonatsende(z) and "hw_brett_wie_trogVoll" or "hw_brett_wie_trogDicht"
    end
    return "hw_brett_wie_" .. tostring(t.art)
end

local HOLZ = { BOARDS = true, PLANKS = true, WOODBEAM = true, PREFABWALL = true, WOODCHIPS = true }

-- Zusatzsatz zu einer Abladestelle, aus den erlaubten Waren des Teils
local function wieZusatz(t)
    if t.art ~= "ort" then return nil end
    local da, n = {}, 0
    for _, w in ipairs(warenListe(t.waren)) do
        da[w], n = true, n + 1
        if t.was == "ladung" and HOLZ[w] then return "hw_brett_wie_nurHolz" end
    end
    if t.was ~= "ballen" then return nil end
    local heu, stroh = da.DRYGRASS_WINDROW, da.STRAW
    if heu and stroh and n == 2 then return "hw_brett_wie_nurHeuStroh" end
    if heu and n == 1 then return "hw_brett_wie_nurHeu" end
    if stroh and n == 1 then return "hw_brett_wie_nurStroh" end
    return nil
end

function BR.wieKeys(teile, z)
    local out, da, feld = {}, {}, false
    local function dazu(k)
        if k ~= nil and not da[k] then
            da[k] = true
            out[#out + 1] = k
        end
    end
    for _, t in ipairs(teile or {}) do
        dazu(BR.wieKey(t, z))
        dazu(wieZusatz(t))
        if t.art == "flaeche" and t.land ~= nil then feld = true end
    end
    if feld then dazu("hw_brett_wie_nurFeld") end
    return out
end

function BR.wieText(keys)
    local out = {}
    for _, k in ipairs(keys or {}) do out[#out + 1] = T(k) end
    return table.concat(out, "\n")
end

function BR.standText(z)
    local out = {}
    for _, t in ipairs(z.teile) do out[#out + 1] = HW.menu.cell(BR.standZelle(z, t)) end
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

-- was fuer diesen Zettel zaehlt
local function zaehlt(z)
    if z.zuschuss then return "hw_brett_zaehlt_zuschuss" end
    local land, ort = false, false
    for _, t in ipairs(z.teile) do
        if t.art == "flaeche" or t.art == "ballen" or t.art == "pflanz" or t.art == "faellen" then land = true end
        if t.art == "ort" then ort = true end
    end
    if land and ort then return "hw_brett_zaehlt_beides" end
    return land and "hw_brett_zaehlt_land" or ort and "hw_brett_zaehlt_ort" or "hw_brett_zaehlt"
end

local function zeile(z, frei, dorf)
    local block = BR.laeuftAb(z) and "muss" or "dorf"
    -- im Dorfbrett-Block setzt ServerRules selbst "Besonders:" davor (Feld besonders)
    local r = { key = "hof:hwBrett:" .. z.id, block = block, revier = z.revier, besonders = z.bes == true,
        text = block == "dorf" and T(BR.titel(z)) or BR.titelText(z), rechts = rechts(z), ort = wo(z),
        farbe = z.bes and "blau" or nil }
    -- "wer" heisst: wer es macht. Der Absender steht im Blatt
    if z.an then
        r.wer = (z.macher ~= nil and z.macher ~= "") and z.macher or T("hw_brett_wer_hof")
        -- in der Liste ist neben dem Betrag nur Platz fuer ein paar Worte
        r.kurz = z.fertig and T("hw_brett_k_fertig") or z.gescheitert and T("hw_brett_k_leer")
            or T("hw_brett_k_stand", r.wer, zahl(math.floor(BR.fortschritt(z) * 100)))
    end
    if z.fertig then
        r.folge = T(z.zuschuss and "hw_brett_f_wartet" or "hw_brett_f_fertig")
    elseif z.gescheitert then
        r.folge = T("hw_brett_f_leer")
    elseif z.an then
        r.folge = BR.standText(z)
        if z.macher ~= nil and z.macher ~= "" then r.folge = T("hw_brett_f_macht", z.macher, r.folge) end
        r.aktion = { text = T("hw_brett_btn_nicht"), disabled = false, run = sende("abgeben", z.id) }
    else
        local voll = (not z.bes and frei <= 0) or z.genug == true
        if z.genug then
            r.folge = T("hw_brett_f_genug")
        elseif voll then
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
        { T("hw_brett_l_was"), T("hw_brett_was", BR.wer(z), T(BR.satzSchluessel(z))) },
        { T("hw_brett_l_stand"), BR.standText(z) },
        { T("hw_brett_l_bis"), T("hw_brett_bis", HW.menu.monthText(BR.bisMonat(z))) },
        { T("hw_brett_l_dank"), dank(z) },
        { T("hw_brett_l_sonst"), T("hw_brett_sonst") },
        { T("hw_brett_l_zaehlt"), T(zaehlt(z)) },
        { T("hw_brett_l_wo"), r.ort },
        { T("hw_brett_l_wie"), BR.wieText(BR.wieKeys(z.teile, z)) },
    }
    if dorf ~= nil then r.blatt[#r.blatt + 1] = BR.dorfSatz(dorf) end
    return HW.heute.saetze(r)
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
        local c2 = z.fertig and "hw_brett_f_fertig" or BR.standZelle(z, z.teile[1])
        local r = { c1 = BR.titel(z), c2 = c2, c3 = z.ohneGeld and "hw_brett_ehre"
            or z.zuschuss and { key = "hw_brett_bis_geld", { geld = z.wert } } or { geld = z.wert } }
        if not z.fertig and not z.gescheitert then
            r.aktion = z.an and "abgeben" or "annehmen"
            r.aktionTitel = z.an and "hw_brett_btn_nicht" or "hw_brett_btn_mach"
            r.args = { z.id }
            if not z.an and ((not z.bes and data.frei <= 0) or z.genug) then r.aktion, r.args, r.aktionTitel = nil, nil, nil end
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
    HW.menu.registerSection("brett", { reiter = "uebersicht", titel = "hw_brett_titel", key = "brett:brett", nurOhneWirt = true,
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
