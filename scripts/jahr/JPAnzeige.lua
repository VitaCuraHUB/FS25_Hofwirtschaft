-- FS25_Hofwirtschaft - Jahresprogramm: Anzeige. Karten in "Besonderes" (hofBesonderes), Zeilen in "Heute"
-- (hofMenu.heute.hwJahr) und der Abgleich zum Spieler-PC. Der Server schickt Schluessel und Zahlen, uebersetzt
-- wird am Spieler-PC.
-- Das Menue ist nur der Merkzettel: wer wartet, was fehlt, was kommt als Naechstes. Reden, entscheiden und zuschauen
-- passiert bei der Person. Im Spiel gesehen (02.01.2027): Heute, Auftragsbuch, Kartenknopf; offen sind Englisch und 1280 x 720.

local JP = HW.jahr
local W = JP.WERTE

local REVIER = { feld = "acker", tiere = "stall", beide = "zusammen" }

-- ------------------------------------------------------------------ Texte fuer die Karten (hofText.hw)

-- Texte, deren erster Wert eine Monatszahl ist
local function monatsText(key, wert)
    local m = tonumber(wert)
    if m == nil then return HW.menu.text(key, wert) end
    local k = HW.monthOfYear(m)
    return HW.menu.text(key, HW.monthName(k) or tostring(k))
end

local MIT_MONAT = { hw_jp_ui_weiter_im = true, hw_jp_ui_bis = true }

function JP.hofText(key, ...)
    if MIT_MONAT[key] then return monatsText(key, (...)) end
    local args = { ... }
    for i, a in ipairs(args) do
        -- nur unsere eigene Kommazahl (eine Stelle, zahlWert); "17.000" ist schon eine fertig geschriebene Tausenderzahl
        if type(a) == "string" and string.match(a, "^%-?%d+%.%d$") ~= nil then
            local n = tonumber(a)
            pcall(function() args[i] = g_i18n:formatNumber(n, 1) end)
        end
    end
    local text = HW.menu.text(key)
    if #args > 0 then
        local ok, s = pcall(string.format, text, unpack(args))
        if ok then return s end
    end
    return text
end

-- ein Wert ohne die Trennzeichen der Kartentexte
local function rein(v)
    local s = string.gsub(tostring(v), "|", " ")
    if s == "" then return "?" end
    return s
end

-- !schluessel|wert|wert
local function K(key, ...)
    local out = { "!" .. key }
    for i = 1, select("#", ...) do out[#out + 1] = rein((select(i, ...))) end
    return table.concat(out, "|")
end

local function geldWert(n) return "$" .. tostring(math.floor((n or 0) + 0.5)) end
local function zahlWert(n)
    n = n or 0
    if n == math.floor(n) then return "#" .. tostring(n) end
    return string.format("%.1f", n)
end

-- Zelle des Dorfbretts (Schluessel und Zahlen) als Kartentext(e)
local function wert(c)
    local t = type(c)
    if t == "number" then return zahlWert(c) end
    if t == "string" then
        if string.sub(c, 1, 9) == "fillType_" then return "~" .. string.sub(c, 10) end
        if string.sub(c, 1, 3) == "hw_" then return "!" .. c end
        return c
    end
    if t == "table" then
        if c.geld ~= nil then return geldWert(c.geld) end
        if c.key ~= nil then return "!" .. c.key end
    end
    return "?"
end

local function kartenZeilen(c, out)
    if type(c) ~= "table" or c.key == nil then
        out[#out + 1] = wert(c)
        return out
    end
    -- verschachtelte Zellen passen nicht in einen Kartentext: je eine Zeile
    local args = {}
    for _, a in ipairs(c) do
        if type(a) == "table" and a.key ~= nil and #a > 0 then kartenZeilen(a, out)
        else args[#args + 1] = wert(a) end
    end
    if c.key == "hw_brett_s_aufFeld" then out[#out + 1] = K("hw_jp_ui_auf_feld", args[#args])
    else out[#out + 1] = K(c.key, unpack(args)) end
    return out
end

-- ------------------------------------------------------------------ Stand der Wege

local function teilZelle(z, t)
    if t.art == "monat" then
        return { key = "hw_jp_ui_s_monat_" .. tostring(t.pruef), t.stand or 0, t.ziel }
    end
    local br = HW.brett
    if br ~= nil and br.standZelle ~= nil then
        local ok, c = pcall(br.standZelle, z, t)
        if ok and c ~= nil then return c end
    end
    return { key = "hw_jp_ui_s_allg", math.floor((t.stand or 0) + 0.001), math.floor((t.ziel or 0) + 0.5) }
end

local function wegZellen(w)
    local out = {}
    for _, t in ipairs(w.z.teile) do out[#out + 1] = teilZelle(w.z, t) end
    return out
end

-- was dieser Weg noch irgendwo abliefern soll, fuer Symbole und Hilfezeile am Spieler-PC
local function abladeZiele(w)
    local out = nil
    for _, t in ipairs(w.z.teile) do
        if t.art == "ort" and t.x ~= nil and (t.stand or 0) < t.ziel then
            out = out or {}
            local br = HW.brett
            out[#out + 1] = { x = t.x, z = t.z, was = t.was, stand = math.floor(t.stand or 0), ziel = math.floor(t.ziel + 0.5),
                waren = t.waren ~= nil and table.concat(t.waren, " ") or nil, sname = t.sname,
                nid = t.station ~= nil and br ~= nil and br.netzId ~= nil and br.netzId(t.station) or nil }
        end
    end
    return out
end

-- ------------------------------------------------------------------ Karten in "Besonderes" (Server)

local function titel(d) return "!" .. JP.textKey(d, "t") end

local function rechnungenZahl(d)
    local n = 0
    for _, et in ipairs(d.etappen) do
        if d.art == "geschenk" and (et.rechnung or 0) > 0 then n = n + 1 end
    end
    return n
end

-- ab Stufe 2 kennt Auftragsketten Kopf- und Standzeilen, eigene Tasten und die zweite Zeile links
local function kann()
    return (g_currentMission ~= nil and tonumber(g_currentMission.hofBesonderesKann) or 0) >= 2
end

local function kopfZeile(lines, text, rechts)
    if kann() then lines[#lines + 1] = "\th\t" .. text .. "\t" .. (rechts or "")
    else
        lines[#lines + 1] = text
        if rechts ~= nil then lines[#lines + 1] = rechts end
    end
end

-- Name, Wert, Stand: eine Zeile mit drei Spalten (aeltere Auftragsketten: untereinander)
local function standZeile(lines, name, was, stand)
    if kann() then lines[#lines + 1] = "\ts\t" .. name .. "\t" .. (was or "") .. "\t" .. (stand or "")
    else
        lines[#lines + 1] = name
        if was ~= nil then lines[#lines + 1] = was end
        if stand ~= nil then lines[#lines + 1] = stand end
    end
end

local function ortVon(wer)
    local l = JP.LEUTE ~= nil and JP.LEUTE[wer] or nil
    return l ~= nil and l.ort ~= "feld" and l.ort or nil
end

-- Karte und Fenster wirken nur am PC: aeltere Auftragsketten wuerden den Knopf zum Server schicken (Fehlermeldung)
local function karteGeht(wer)
    return kann() and ortVon(wer) ~= nil and JP.karteStimmt()
end

local function fensterGeht(was)
    return kann() and JP.fenster ~= nil and JP.fenster[was] ~= nil
end

-- "Henning an der Wagnerei": wo man die Person trifft (die Orte gibt es nur auf unserer Karte)
local function beiKey(wer, sonst)
    if JP.karteStimmt() and JP.LEUTE ~= nil and JP.LEUTE[wer] ~= nil then return "!hw_jk_bei_" .. tostring(wer) end
    return sonst
end

-- Portraet der Person ("bild:hw:leute_werkstatt": der Spieler-PC macht daraus seine eigene Datei, JP.bild)
local function leuteBild(wer)
    return kann() and JP.LEUTE ~= nil and JP.LEUTE[wer] ~= nil and ("bild:hw:leute_" .. tostring(wer)) or ""
end
function JP.bild(name)
    if type(name) ~= "string" or string.match(name, "^[%w_]+$") == nil then return nil end
    return HW.dir .. "images/" .. name .. ".dds"
end

local function ansehenKnopf() return { id = "ansehen", text = "!hw_jk_ansehen" } end
local function karteKnopf() return { id = "karte", text = "!hw_jk_karte" } end

local function angebotKarte(farmId, d, key)
    local n, e = JP.zahlen(farmId, d)
    local lines = { "!" .. JP.textKey(d, "a"), "" }
    standZeile(lines, "!hw_jk_dauer", #d.etappen == 1 and "!hw_jk_etappe1" or K("hw_jk_etappen", #d.etappen))
    if d.art == "geschenk" then
        standZeile(lines, "!hw_jk_anteil", geldWert(e), K("hw_jk_raten", rechnungenZahl(d)))
        standZeile(lines, "!hw_jk_ende", K("hw_jk_ende_geschenk", geldWert(n)))
        lines[#lines + 1] = "!hw_jk_sperre"
    elseif d.art == "kauf" then
        standZeile(lines, "!hw_jk_anteil", K("hw_jk_kauf", math.floor((d.nachlass or 0) * 100 + 0.5)))
        standZeile(lines, "!hw_jk_ende", K("hw_jk_ende_geschenk", geldWert(n)))
        lines[#lines + 1] = "!hw_jk_sperre"
    else
        lines[#lines + 1] = "!hw_jp_ui_ohne_rechnung"
    end
    if d.art ~= "fest" and JP.katalogDienst ~= nil and JP.katalogDienst() ~= nil then
        lines[#lines + 1] = "!hw_jk_frei_waehlen"
    end
    if JP.karteStimmt() then
        local werName = JP.werText(farmId, { id = d.id, kapitel = d.kapitel }, d)
        if d.wer == "nachbar" then
            -- "dort ... euer Nachbar" sagt keiner: der Nachbar hat meist einen Namen
            lines[#lines + 1] = string.sub(tostring(werName), 1, 3) ~= "hw_" and K("hw_jk_besprechen_nachbar", werName)
                or "!hw_jk_besprechen_nachbar_ohne"
        else
            lines[#lines + 1] = K("hw_jk_besprechen", beiKey(d.wer, wert(werName)))
        end
    end
    local e2 = { key = key, revier = REVIER[d.schwer] or "", title = titel(d), lines = lines, tasten = 2,
        buttons = { { id = "ja", text = "!hw_jp_ui_btn_ja", confirm = K("hw_jp_ui_frage_ja", titel(d)) } } }
    if karteGeht(d.wer) then e2.buttons[2] = karteKnopf() end
    -- in der Liste nur der Name, mit Ort wird er abgeschnitten
    if kann() then e2.image, e2.unter = leuteBild(d.wer), wert(JP.werText(farmId, { id = d.id, kapitel = d.kapitel }, d)) end
    return e2
end

local function neinKnopf(v)
    local zurueck = math.floor((v.bezahlt or 0) * W.zurueck + 0.5)
    return { id = "nein", text = "!hw_jp_ui_btn_nein",
        confirm = zurueck > 0 and K("hw_jp_ui_frage_nein", geldWert(zurueck), geldWert(v.bezahlt))
            or "!hw_jp_ui_frage_nein_leer" }
end

-- "Vorhaben beenden" steht im Fenster unter "Mehr ..."; nur solange es das Fenster nicht gibt, bleibt der Knopf hier
local function endeAnhaengen(e, v)
    if not fensterGeht("stand") then e.buttons[#e.buttons + 1] = neinKnopf(v) end
    return e
end

-- offene Fragen: eine Texteingabe ("name:...") oder je Antwort ein Knopf. Die Frage haelt nichts auf.
local function frageAnhaengen(e, v)
    for _, q in ipairs(JP.fragen(v)) do
        if q.antwort == nil then
            e.lines[#e.lines + 1] = ""
            e.lines[#e.lines + 1] = "!" .. q.text
            if q.art == "text" then
                e.buttons[#e.buttons + 1] = { id = "name:q_" .. q.id, text = "!" .. (q.knopf or q.text) }
            else
                for _, w in ipairs(q.wahl or {}) do
                    local t = string.sub(w.text, 1, 3) == "hw_" and "!" .. w.text or rein(w.text)
                    e.buttons[#e.buttons + 1] = { id = "antw:" .. q.id .. ":" .. w.id, text = t,
                        confirm = K("hw_jp_ui_frage_antwort", t) }
                end
            end
        end
    end
    return e
end

-- blaettert jemand, steht an derselben Stelle eine andere Maschine: der Knopf traegt ihre Kennung mit
local function wahlId(v, m)
    if v.arten == nil then return "wahl" end
    return "wahl-" .. tostring(JP.wahlKennung(v, m))
end

local function wahlKarten(out, d, v, slot)
    for i, m in ipairs(v.maschinen or {}) do
        local lines = { titel(d), "" }
        lines[#lines + 1] = K("hw_jp_ui_wahl_neu", geldWert(m.neu))
        if (m.age or 0) > 0 or (m.hours or 0) > 0 then
            lines[#lines + 1] = K("hw_jp_ui_wahl_alt", math.floor((m.age or 0) + 0.5), math.floor((m.hours or 0) + 0.5))
        else
            lines[#lines + 1] = "!hw_jp_ui_wahl_ungebraucht"
        end
        lines[#lines + 1] = "!hw_jp_ui_seite_" .. (REVIER[m.seite] ~= nil and m.seite or "beide")
        if d.art == "kauf" then lines[#lines + 1] = K("hw_jp_ui_wahl_preis", geldWert(m.wert)) end
        local e = { key = "wahl:" .. slot .. ":" .. i, revier = REVIER[m.seite] or "zusammen", title = rein(m.name or "?"),
            image = m.files ~= nil and m.files[1] ~= nil and ("xml:" .. m.files[1]) or "", lines = lines,
            buttons = { { id = wahlId(v, m), text = "!hw_jp_ui_btn_wahl", confirm = K("hw_jp_ui_frage_wahl", m.name or "?") } } }
        out[#out + 1] = e
    end
    local doch = { key = "doch:" .. slot, revier = "zusammen", title = titel(d), leise = true, tasten = 2,
        lines = { #(v.maschinen or {}) > 0 and "!hw_jp_ui_wahl_offen" or "!hw_jp_ui_keine" }, buttons = {} }
    if fensterGeht("wahl") and #(v.maschinen or {}) > 0 then doch.buttons[1] = ansehenKnopf() end
    if karteGeht(d.wer) then doch.buttons[#doch.buttons + 1] = karteKnopf() end
    -- hier immer: das Fenster hat waehrend der Maschinenwahl kein "Vorhaben beenden"
    doch.buttons[#doch.buttons + 1] = neinKnopf(v)
    out[#out + 1] = doch
end

-- kurzer Stand eines Wegs: "fertig", "3/7" oder "3/7 . 0/1"
local function kurzStand(w)
    if w.ok then return "!hw_jk_fertig" end
    local args = {}
    for i, t in ipairs(w.z.teile) do
        if i > 2 then break end
        args[#args + 1] = zahlWert(math.floor((t.stand or 0) * 10 + 0.001) / 10)
        args[#args + 1] = zahlWert(math.floor((t.ziel or 0) * 10 + 0.5) / 10)
    end
    if #args == 0 then return "!hw_jk_offen" end
    return K("hw_jk_q" .. (#args / 2), unpack(args))
end

local function wegTitel(et, w)
    return "!hw_jp_z_" .. w.kid .. "_t", JP.eigenText(et, w.seite, w)       -- was zu tun ist; die Geschichte steht im Fenster
end

local function seitenName(seite)
    return "!hw_jk_" .. (seite == "feld" and "feld" or seite == "tiere" and "tiere" or "beide")
end

local function personBild(v)
    local m = v.maschinen ~= nil and v.maschinen[v.wahl or 0] or nil
    return m ~= nil and m.files ~= nil and m.files[1] ~= nil and ("xml:" .. m.files[1]) or ""
end

-- der dritte, gemeinsame Teil der Etappe (Suche)
local function gemZeile(lines, v)
    local g = v.gem
    if type(g) ~= "table" then return end
    local orte = g.orte or {}
    local was = orte[2] ~= nil and K("hw_jk_suche2", "!hw_jp_ort_" .. orte[1], "!hw_jp_ort_" .. orte[2])
        or K("hw_jk_suche1", "!hw_jp_ort_" .. tostring(orte[1] or g.ort))
    standZeile(lines, "!hw_jk_gemeinsam", was, g.ok and "!hw_jk_fertig" or "!hw_jk_offen")
end

local function etappenKarte(farmId, d, v, slot)
    local et = d.etappen[v.etappe]
    if et == nil then return nil end
    local e = { key = "etappe:" .. slot, revier = REVIER[d.schwer] or "zusammen", title = titel(d), buttons = {},
        tasten = 2, image = personBild(v), unter = K("hw_jk_etappe", v.etappe, #d.etappen) }
    local lines = { wert(JP.werText(farmId, v, d)) }
    kopfZeile(lines, K("hw_jk_kopf", v.etappe, #d.etappen, "!" .. JP.textKey(d, "e" .. v.etappe .. "_t")))
    local ok, soll = JP.regelStand(v, et)
    local wege = v.wege or {}
    -- was gilt: bei alten laufenden Etappen reicht ein Weg (JPTaten setzt sonst "jeder seinen Teil" ein)
    if et.regel == "eine" then lines[#lines + 1] = "!hw_jp_ui_eine" end
    if et.regel == "anzahl" then
        -- viele Wege: die ersten vier, dann nur noch die Zahl
        for i = 1, math.min(#wege, 4) do
            standZeile(lines, seitenName(wege[i].seite), (wegTitel(et, wege[i])), kurzStand(wege[i]))
        end
        standZeile(lines, "!hw_jk_geschafft", nil, K("hw_jk_von", ok, soll))
    else
        for _, w in ipairs(wege) do standZeile(lines, seitenName(w.seite), (wegTitel(et, w)), kurzStand(w)) end
    end
    gemZeile(lines, v)
    local r = v.rechnung or {}
    if (r.betrag or 0) > 0 then
        standZeile(lines, "!hw_jk_rechnung", geldWert(r.betrag), r.ok and "!hw_jk_bezahlt" or "!hw_jk_offen")
        if not r.ok then
            e.buttons[1] = { id = "zahlen", text = "!hw_jp_ui_btn_zahlen",
                confirm = K("hw_jp_ui_frage_zahlen", geldWert(r.betrag)) }
        end
    end
    if v.rest ~= nil then lines[#lines + 1] = "!hw_jk_rest"
    elseif v.bisMonat ~= nil then lines[#lines + 1] = K("hw_jp_ui_bis", v.bisMonat)
    else
        -- der Hinweis nur, wenn Platz ist: eine Karte bleibt bei acht Zeilen
        local frage = false
        for _, q in ipairs(JP.fragen(v)) do frage = frage or q.antwort == nil end
        if #lines <= 6 and not frage then lines[#lines + 1] = "!hw_jk_mehr" end
    end
    if fensterGeht("stand") then e.buttons[#e.buttons + 1] = ansehenKnopf() end
    if #e.buttons < 2 and karteGeht(d.wer) then e.buttons[#e.buttons + 1] = karteKnopf() end
    e.tasten = math.min(2, #e.buttons)
    e.leise = r.ok == true or (r.betrag or 0) <= 0
    e.lines = lines
    return frageAnhaengen(endeAnhaengen(e, v), v)
end

-- Wartemonat und Uebergabe: dieselben zwei Tasten, Ansehen und Karte
local function wegKnoepfe(e, d)
    if fensterGeht("stand") then e.buttons[#e.buttons + 1] = ansehenKnopf() end
    if karteGeht(d.wer) then e.buttons[#e.buttons + 1] = karteKnopf() end
    e.tasten = math.min(2, #e.buttons)
    return e
end

local function slotKarten(out, farmId, v, slot)
    local d = JP.defVon(v)
    if d == nil then return end
    if v.zustand == "angebot" then
        out[#out + 1] = angebotKarte(farmId, d, "fest:" .. v.id .. ":" .. v.kapitel)
    elseif v.zustand == "wahl" then
        wahlKarten(out, d, v, slot)
    elseif v.zustand == "etappe" then
        out[#out + 1] = etappenKarte(farmId, d, v, slot)
    elseif v.zustand == "warten" then
        local lines = { wert(JP.werText(farmId, v, d)) }
        kopfZeile(lines, K("hw_jp_ui_etappen_geschafft", v.etappe or 0, #d.etappen))
        lines[#lines + 1] = K("hw_jp_ui_weiter_im", v.weiterAb or HW.month())
        local e = { key = "warten:" .. slot, revier = REVIER[d.schwer] or "zusammen", title = titel(d), leise = true,
            image = personBild(v), unter = K("hw_jk_etappe", v.etappe or 0, #d.etappen), lines = lines, buttons = {} }
        out[#out + 1] = frageAnhaengen(endeAnhaengen(wegKnoepfe(e, d), v), v)
    elseif v.zustand == "uebergabe" then
        local m = (v.maschinen or {})[v.wahl or 0]
        if m == nil then return end
        local lines = { titel(d), wert(JP.werText(farmId, v, d)), "!hw_jk_wartet" }
        standZeile(lines, "!hw_jk_danach", "!hw_jk_haendler")
        local confirm
        if d.art == "kauf" then
            local preis = JP.kaufPreis(d, v, m)
            standZeile(lines, "!hw_jk_preis", geldWert(preis))
            confirm = K("hw_jp_ui_frage_kauf", m.name or "?", geldWert(preis))
        end
        if d.art == "fest" then lines[#lines + 1] = K("hw_jp_ui_sperre_fest", geldWert(JP.festDeckel(m))) end
        local e = { key = "uebergabe:" .. slot, revier = REVIER[m.seite] or "zusammen", title = rein(m.name or "?"),
            image = "xml:" .. m.files[1], unter = "!hw_jk_abholbereit", lines = lines, tasten = 2,
            buttons = { { id = "abholen", text = "!hw_jp_ui_btn_abholen", confirm = confirm } } }
        if karteGeht(d.wer) then e.buttons[2] = karteKnopf() end
        out[#out + 1] = frageAnhaengen(endeAnhaengen(e, v), v)
    end
end

-- entries fuer hofBesonderes: wird oft gerufen, liest nur
function JP.karten(farmId)
    local out = {}
    if not JP.laeuft() or not HW.vehicles.isRealFarm(farmId) then return out end
    local st = JP.s.farms[farmId]
    if st == nil then return out end
    if st.angebot ~= nil and st.reihe == nil then
        for _, k in ipairs(st.angebot.paar) do
            local id, kap = string.match(k, "^(.-):(%d+)$")
            local d = id ~= nil and JP.def(id, tonumber(kap)) or nil
            if d ~= nil then out[#out + 1] = angebotKarte(farmId, d, "angebot:" .. k) end
        end
    end
    for _, slot in ipairs(JP.SLOTS) do
        if st[slot] ~= nil then slotKarten(out, farmId, st[slot], slot) end
    end
    local knoepfe, lines = {}, {}
    for i, f in ipairs(st.fertig or {}) do
        local d = JP.def(f.id, f.kapitel)
        local name = f.taufe ~= nil and K("hw_jp_ui_getauft", f.taufe, f.name) or rein(f.name)
        lines[#lines + 1] = name
        if d ~= nil then lines[#lines + 1] = titel(d) end
        knoepfe[#knoepfe + 1] = { id = "name:" .. i, text = K("hw_jp_ui_btn_name", f.taufe or f.name) }
        if f.id == "nachbar" then
            knoepfe[#knoepfe + 1] = { id = "schild:" .. i, text = "!hw_jp_spur_schild",
                confirm = "!hw_jp_ui_frage_schild" }
        end
    end
    if #knoepfe > 0 then
        out[#out + 1] = { key = "maschinen", revier = "zusammen", title = "!hw_jp_ui_maschinen", lines = lines,
            buttons = knoepfe, leise = true }
    end
    return out
end

-- Geld und Zusagen nur, wer im Hof ueberweisen darf
local function darf(farmId, userId)
    if userId == nil or HW.net == nil or HW.net.hasPermission == nil then return true end
    -- userId kommt bei Auftragsketten aus getUserByConnection(connection):getId(): genau so zurueckfinden
    local connection = nil
    pcall(function()
        for conn in pairs(g_currentMission.connectionsToPlayer or {}) do
            local user = g_currentMission.userManager:getUserByConnection(conn)
            if user ~= nil and user:getId() == userId then connection = conn end
        end
    end)
    if connection == nil then return true end
    return HW.net.hasPermission(connection, farmId, "TRANSFER_MONEY")
end

-- action fuer hofBesonderes
function JP.karteAktion(farmId, key, id, userId)
    if not JP.laeuft() or not HW.vehicles.isRealFarm(farmId) then return false, "!hw_jp_ui_weg_nicht" end
    key, id = tostring(key), tostring(id)
    local index, name = string.match(id, "^name:(%d+):(.*)$")
    if index ~= nil then return JP.taufen(farmId, tonumber(index), name) end
    if not darf(farmId, userId) then return false, "!hw_jp_ui_recht" end
    local schild = string.match(id, "^schild:(%d+)$")
    if schild ~= nil then return JP.spur.schildHier(farmId, tonumber(schild), userId) end
    local art, rest = string.match(key, "^(%a+):(.*)$")
    local frageId, wert = string.match(id, "^name:q_([^:]+):(.*)$")
    if frageId == nil then frageId, wert = string.match(id, "^antw:([^:]+):(.+)$") end
    if frageId ~= nil then
        if rest == "reihe" or rest == "fest" then return JP.antworten(farmId, rest, frageId, wert) end
        return false, "!hw_jp_ui_weg_nicht"
    end
    if (art == "angebot" or art == "fest") and id == "ja" then
        local vid, kap = string.match(rest, "^(.-):(%d+)$")
        if vid == nil then return false, "!hw_jp_ui_weg_nicht" end
        return JP.annehmen(farmId, art == "fest" and "fest" or "reihe", vid, tonumber(kap))
    end
    if art == "wahl" and (id == "wahl" or string.match(id, "^wahl%-%d+$") ~= nil) then
        local slot, i = string.match(rest, "^(%a+):(%d+)$")
        if slot == "reihe" or slot == "fest" then
            local v = (JP.s.farms[farmId] or {})[slot]
            local m = v ~= nil and (v.maschinen or {})[tonumber(i)] or nil
            if m ~= nil and id ~= wahlId(v, m) then return false, "!hw_jp_ui_andere_seite" end
            return JP.waehlen(farmId, slot, tonumber(i))
        end
    end
    if rest == "reihe" or rest == "fest" then
        if id == "nein" then return JP.abbrechen(farmId, rest) end
        if art == "etappe" and id == "zahlen" then return JP.bezahlen(farmId, rest) end
        if art == "uebergabe" and id == "abholen" then return JP.abholen(farmId, rest, userId) end
    end
    return false, "!hw_jp_ui_weg_nicht"
end

-- ------------------------------------------------------------------ Abgleich zum Spieler-PC

-- "offen", "halb", "fertig" (abzuholen) oder "warten": fuer den Besuch bei der Person
local function standWort(v)
    if v.zustand == "warten" then return "warten" end
    if v.zustand == "uebergabe" then return "fertig" end
    if v.zustand ~= "etappe" then return "offen" end
    local r = v.rechnung or {}
    if r.ok and (r.betrag or 0) > 0 then return "halb" end
    for _, w in ipairs(v.wege or {}) do
        if w.ok then return "halb" end
        for _, t in ipairs(w.z.teile) do
            if (t.stand or 0) > 0 then return "halb" end
        end
    end
    return "offen"
end

local function slotSicht(farmId, v, slot)
    local d = JP.defVon(v)
    if d == nil then return nil end
    local s = { id = v.id, kapitel = v.kapitel, zustand = v.zustand, etappe = v.etappe, etappen = #d.etappen,
        weiterAb = v.weiterAb, bisMonat = v.bisMonat, etappeMonat = v.etappeMonat, uebergabeMonat = v.uebergabeMonat,
        schwer = d.schwer, slot = slot, wer = d.wer, werText = JP.werText(farmId, v, d), stand = standWort(v),
        fragen = JP.fragen(v), rest = v.rest, gem = v.gem ~= nil and { art = v.gem.art, ok = v.gem.ok == true,
            ort = v.gem.ort, orte = v.gem.orte } or nil }
    -- die ausgesuchte Maschine und wie viele Etappen geschafft sind (JPSchau.lua stellt sie zur Person)
    local m = v.maschinen ~= nil and v.maschinen[v.wahl or 0] or nil
    if m ~= nil and m.files ~= nil then
        s.datei, s.maschine = m.files[1], m.name
        s.geschafft = v.zustand == "etappe" and math.max(0, (v.etappe or 1) - 1) or v.zustand == "uebergabe" and #d.etappen or (v.etappe or 0)
    end
    if v.zustand == "etappe" then
        local et = d.etappen[v.etappe]
        s.regel = et.regel
        s.ok, s.soll = JP.regelStand(v, et)
        s.betrag, s.bezahlt = (v.rechnung or {}).betrag, (v.rechnung or {}).ok == true
        s.wege = {}
        for i, w in ipairs(v.wege or {}) do
            local x, z
            for _, t in ipairs(w.z.teile) do
                if t.x ~= nil then x, z = t.x, t.z break end
            end
            local zahlen = {}
            for n, t in ipairs(w.z.teile) do
                if n > 2 then break end
                zahlen[n] = { math.floor((t.stand or 0) * 10 + 0.001) / 10, math.floor((t.ziel or 0) * 10 + 0.5) / 10 }
            end
            s.wege[i] = { seite = w.seite, kid = w.kid, ok = w.ok == true, teile = wegZellen(w), x = x, z = z,
                tk = JP.eigenText(et, w.seite, w), zahlen = zahlen,
                wie = HW.brett ~= nil and HW.brett.wieKeys ~= nil and HW.brett.wieKeys(w.z.teile, w.z) or nil,
                -- reichen die geschafften Aufgaben schon, nimmt dort niemand mehr etwas an (JP.anbieter.liste)
                ab = not w.ok and ((s.soll or 0) == 0 or (s.ok or 0) < s.soll) and abladeZiele(w) or nil,
                tausch = JP.tauschbar(v, d, i) }
        end
    end
    -- was die Taten sonst noch ueber das Vorhaben wissen (JPTaten.lua), ohne Vorhandenes zu ueberschreiben
    if JP.sichtExtra ~= nil then
        local ok, extra = pcall(JP.sichtExtra, farmId, v, slot)
        if ok and type(extra) == "table" then
            for k, w in pairs(extra) do
                if s[k] == nil and k ~= "wer" then s[k] = w end
            end
        end
    end
    return s
end

function JP.sicht(farmId)
    local st = JP.hof(farmId)
    local data = { monat = HW.month(), lauf = st.monat, fertig = {} }
    for _, slot in ipairs(JP.SLOTS) do
        if st[slot] ~= nil then data[slot] = slotSicht(farmId, st[slot], slot) end
    end
    -- offene Angebote: wer wartet auf den Hof
    local offen = {}
    local function angeboten(id, kapitel)
        local d = JP.def(id, kapitel)
        if d ~= nil then
            offen[#offen + 1] = { id = id, kapitel = kapitel, wer = d.wer, schwer = d.schwer,
                werText = JP.werText(farmId, { id = id, kapitel = kapitel }, d) }
        end
    end
    if st.angebot ~= nil and st.reihe == nil then
        for _, k in ipairs(st.angebot.paar) do
            local id, kap = string.match(k, "^(.-):(%d+)$")
            if id ~= nil then angeboten(id, tonumber(kap)) end
        end
    end
    for _, slot in ipairs(JP.SLOTS) do
        local v = st[slot]
        if v ~= nil and v.zustand == "angebot" then angeboten(v.id, v.kapitel) end
    end
    if #offen > 0 then data.angebot = offen end
    for i, f in ipairs(st.fertig) do
        data.fertig[i] = { id = f.id, kapitel = f.kapitel, monat = f.monat, name = f.name, taufe = f.taufe,
            werName = f.werName, uids = f.uids, spur = f.spur, antwort = f.antwort }
    end
    return data
end

-- Maschinen aus Mods liegen auf jedem PC in einem anderen Ordner: uebers Netz geht der Name, den alle Spiele verstehen
-- (sonst fehlen beim Mitspieler im Fenster Bild und Leistung und bei Henning die Maschine)
local function netzDateien(data, umwandeln)
    local function um(t, feld)
        if type(t[feld]) ~= "string" or NetworkUtil == nil or NetworkUtil[umwandeln] == nil then return end
        local ok, name = pcall(NetworkUtil[umwandeln], t[feld])
        if ok and type(name) == "string" and name ~= "" then t[feld] = name end
    end
    for _, slot in ipairs(JP.SLOTS) do
        local s = data[slot]
        if type(s) == "table" then
            um(s, "datei")
            for _, m in ipairs(type(s.kandidaten) == "table" and s.kandidaten or {}) do
                um(m, "datei")
                um(m, "datei2")
            end
        end
    end
    return data
end

function JP.encode(farmId)
    if not HW.vehicles.isRealFarm(farmId) then return nil end
    return HW.codec.encode(netzDateien(JP.sicht(farmId), "convertToNetworkFilename"))
end

function JP.apply(farmId, text)
    local data = HW.codec.decode(text)
    if type(data) ~= "table" then return false end
    if not HW.isServer() then JP.client[farmId] = netzDateien(data, "convertFromNetworkFilename") end
    if HW.heute ~= nil and HW.heute.neu ~= nil then HW.heute.neu() end
    return true
end

function JP.daten(farmId)
    if HW.isServer() then return JP.sicht(farmId) end
    return JP.client[farmId]
end

-- ------------------------------------------------------------------ "Heute" (Spieler-PC)

local function T(key, ...) return HW.menu.cell({ key = key, ... }) end
local function C(c) return HW.menu.cell(c) end
local function geld(n) return HW.menu.cell({ geld = n }) end

local function aktiv()
    return HW.state() == "normal" and HW.isModuleOn("jahr") and HW.settings.isOn("J1")
end

local function vorhabenTitel(s) return T("hw_jp_" .. s.id .. (s.kapitel or 1) .. "_t") end

local function hatText(key) return HW.net ~= nil and HW.net.hatText ~= nil and HW.net.hatText(key) end

-- rechts in "Heute" stehen nie mehr als 24 Zeichen
local KURZ = 24
local function laenge(s)
    local _, n = string.gsub(s, "[^\128-\191]", "")
    return n
end
local function kurz(s, sonst)
    if laenge(s) <= KURZ then return s end
    if sonst ~= nil and laenge(sonst) <= KURZ then return sonst end
    local out, n = {}, 0
    for zeichen in string.gmatch(s, "[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > KURZ - 3 then break end
        out[#out + 1] = zeichen
    end
    return table.concat(out) .. "..."
end

local function zahl(n)
    local t = nil
    if n ~= math.floor(n) then pcall(function() t = g_i18n:formatNumber(n, 1) end)
    else pcall(function() t = g_i18n:formatNumber(n, 0) end) end
    return t or tostring(n)
end

-- "fertig", "3/7" oder "offen"
local function wegKurz(w)
    if w.ok then return T("hw_jk_fertig") end
    local out = {}
    for _, p in ipairs(w.zahlen or {}) do out[#out + 1] = zahl(p[1]) .. "/" .. zahl(p[2]) end
    if #out == 0 then return T("hw_jk_offen") end
    return table.concat(out, ", ")
end

local function seitenName(seite)
    return T("hw_jk_" .. (seite == "feld" and "feld" or seite == "tiere" and "tiere" or "beide"))
end

-- "Henning an der Wagnerei" und "Henning"
local function bei(s)
    if not JP.karteStimmt() then return C(s.werText) end
    if s.wer == "nachbar" and type(s.werText) == "string" and string.sub(s.werText, 1, 3) ~= "hw_" then return s.werText end
    local key = "hw_jk_bei_" .. tostring(s.wer)
    return hatText(key) and T(key) or C(s.werText)
end

local function rufName(s)
    if s.wer == "nachbar" and type(s.werText) == "string" and string.sub(s.werText, 1, 3) ~= "hw_" then return s.werText end
    local key = "hw_jp_besuch_kurz_" .. tostring(s.wer)
    return hatText(key) and T(key) or C(s.werText)
end

-- wo die Person steht (nil auf anderen Karten)
local function beiPerson(s)
    local x, _, z = JP.standplatz(s.wer, s.wer == "nachbar" and s.werText or nil)
    return x, z
end

local function ortVon(s)
    local l = JP.LEUTE ~= nil and JP.LEUTE[s.wer] or nil
    return l ~= nil and l.ort ~= "feld" and l.ort or nil
end

-- Kartenziel nur auf Knopfdruck; ohne die Marken nur der Hinweis, wo die Person steht
-- die erste offene Abladestelle eines Vorhabens, sonst nil
function JP.offeneAblage(s)
    for _, w in ipairs(s ~= nil and s.zustand == "etappe" and s.wege or {}) do
        if not w.ok and w.ab ~= nil and w.ab[1] ~= nil then return w.ab[1] end
    end
    return nil
end

function JP.zeigeKarte(s)
    -- ist noch etwas abzugeben, geht es zur Abladestelle, sonst zur Person
    local ab = JP.offeneAblage(s)
    if ab ~= nil and JP.marke ~= nil and JP.marke.zeigeStelle ~= nil then
        local ok, gezeigt = pcall(JP.marke.zeigeStelle, ab.x, ab.z)
        if ok and gezeigt then return true end
    end
    local ort = ortVon(s)
    if ort ~= nil and JP.marke ~= nil and JP.marke.zeige ~= nil then
        local ok, gezeigt = pcall(JP.marke.zeige, ort)
        if ok and gezeigt ~= false then return true end
    end
    pcall(function()
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, T("hw_jk_dort", bei(s)))
    end)
    return false
end

local function karteAktion(s)
    if JP.offeneAblage(s) == nil and (ortVon(s) == nil or not JP.karteStimmt()) then return nil end
    return { text = T("hw_jk_karte"), disabled = false, run = function() JP.zeigeKarte(s) end }
end

local function ansehenAktion(s, slot)
    if JP.fenster == nil or JP.fenster[s.zustand == "wahl" and "wahl" or "stand"] == nil then return karteAktion(s) end
    return { text = T("hw_jk_ansehen"), disabled = false, run = function()
        if s.zustand == "wahl" then JP.fenster.wahl(slot) else JP.fenster.stand(slot) end
    end }
end

-- der Brief der letzten Etappe als Rueckblick
local function bisher(s)
    local nr = (s.zustand == "warten" and (s.etappe or 0)) or (s.etappe or 1) - 1
    local key = "hw_jp_" .. s.id .. (s.kapitel or 1) .. "_g" .. tostring(nr)
    if nr >= 1 and hatText(key) then return T(key) end
    return nil
end

-- die eine Karte je Vorhaben: rechts der Kurzstand, im Blatt alles Noetige
local function karte(s, slot, rechts, blatt, x, z)
    local zeilen = {}
    for _, b in ipairs(blatt) do zeilen[#zeilen + 1] = b end
    if x == nil then x, z = beiPerson(s) end
    return { key = "hof:hwJahr:" .. slot, block = "lohnt", revier = s.schwer or "beide", text = vorhabenTitel(s),
        rechts = kurz(rechts), blatt = zeilen, x = x, z = z, aktion = ansehenAktion(s, slot) }
end

-- so viele Zeilen hat das Blatt eines Vorhabens hoechstens (die Leerzeile des Wirts zaehlt nicht)
JP.BLATT_MAX = 12

-- die Aufgaben der Etappe als Zeilen: je Weg Seite und Titel, darunter je Ziel eine Zeile mit Stand. Wird es zu
-- viel: die Ziele eines Wegs in eine Zeile, dann ganz weg, zuletzt nur noch der Hinweis auf das Fenster.
local function wegBlatt(wege, platz)
    local liste, summe = {}, 0
    for i, w in ipairs(wege) do
        local titel = T("hw_jp_z_" .. w.kid .. "_t")
        local ziele = {}
        if w.ok then titel = T("hw_jk_mit", titel, T("hw_jp_ui_geschafft"))
        else
            for _, c in ipairs(w.teile or {}) do ziele[#ziele + 1] = C(c) end
        end
        liste[i] = { kopf = { seitenName(w.seite), titel }, ziele = ziele }
        summe = summe + 1 + #ziele
    end
    while summe > platz do        -- zusammenziehen, der laengste zuerst
        local dick = nil
        for _, e in ipairs(liste) do
            if #e.ziele > 1 and (dick == nil or #e.ziele > #dick.ziele) then dick = e end
        end
        if dick == nil then break end
        summe = summe - #dick.ziele + 1
        dick.ziele = { table.concat(dick.ziele, ", ") }
    end
    for i = #liste, 1, -1 do
        if summe <= platz then break end
        summe, liste[i].ziele = summe - #liste[i].ziele, {}
    end
    local out = {}
    for _, e in ipairs(liste) do
        out[#out + 1] = e.kopf
        for _, z in ipairs(e.ziele) do out[#out + 1] = { "", z } end
    end
    if #out > platz then
        while #out > math.max(0, platz - 1) do table.remove(out) end
        out[#out + 1] = { "", T("hw_jp_ui_mehr_ansehen") }
    end
    return out
end

-- die Seite "Heute": Etappe, der Satz dazu, Feld und Tiere mit ihren Zielen, Rechnung, Wo. Geschichte und
-- Anleitung stehen im Fenster "Ansehen".
local function etappenZeilen(out, s, slot)
    local basis = "hw_jp_" .. s.id .. (s.kapitel or 1) .. "_e" .. tostring(s.etappe)
    local name = T(basis .. "_t")
    if s.bisMonat ~= nil then
        local m = HW.monthOfYear(s.bisMonat)
        name = T("hw_jk_mit", name, T("hw_jp_ui_bis", HW.monthName(m) or tostring(m)))
    end
    local blatt = { { T("hw_jp_ui_l_etappe"), name } }
    if hatText(basis .. "_s") then blatt[#blatt + 1] = { "", T(basis .. "_s") } end
    -- die Zeile auf "Heute" traegt zuerst die offene Abladestelle
    local ab = JP.offeneAblage(s)
    local x, z = ab ~= nil and ab.x or nil, ab ~= nil and ab.z or nil
    for _, w in ipairs(s.wege or {}) do
        if not w.ok and w.x ~= nil and x == nil then x, z = w.x, w.z end
    end
    local unten = {}
    if s.gem ~= nil then
        local orte = s.gem.orte or {}
        local was = orte[2] ~= nil and T("hw_jk_suche2", T("hw_jp_ort_" .. orte[1]), T("hw_jp_ort_" .. orte[2]))
            or T("hw_jk_suche1", T("hw_jp_ort_" .. tostring(orte[1] or s.gem.ort)))
        unten[#unten + 1] = { T("hw_jk_gemeinsam"), T("hw_jk_mit", was, T(s.gem.ok and "hw_jk_fertig" or "hw_jk_offen")) }
    end
    if (s.betrag or 0) > 0 then
        unten[#unten + 1] = { T("hw_jk_rechnung"), T("hw_jk_mit", geld(s.betrag), T(s.bezahlt and "hw_jk_bezahlt" or "hw_jk_offen")) }
    end
    if s.rest ~= nil then unten[#unten + 1] = { "", T("hw_jk_rest") } end
    unten[#unten + 1] = { T("hw_jk_wo"), bei(s) }
    if s.regel == "eine" then blatt[#blatt + 1] = { "", T(s.zwei and "hw_jt_beide" or "hw_jp_ui_eine") } end
    if s.regel == "anzahl" then
        blatt[#blatt + 1] = { T("hw_jk_geschafft"), T("hw_jp_ui_von", tostring(s.ok), tostring(s.soll)) }
    end
    for _, b in ipairs(wegBlatt(s.wege or {}, JP.BLATT_MAX - #blatt - #unten)) do blatt[#blatt + 1] = b end
    for _, b in ipairs(unten) do blatt[#blatt + 1] = b end
    out[#out + 1] = karte(s, slot, T("hw_jk_etappe", tostring(s.etappe), tostring(s.etappen)), blatt, x, z)
end

-- vor dem Annehmen: wer auf den Hof wartet
local function angebotZeile(out, data)
    local liste = data.angebot
    if liste == nil or liste[1] == nil then return end
    local namen, blatt, revier = {}, {}, nil
    for i, a in ipairs(liste) do
        namen[i] = rufName(a)
        blatt[#blatt + 1] = { vorhabenTitel(a), bei(a) }
        if i == 1 then revier = a.schwer elseif revier ~= a.schwer then revier = "beide" end
    end
    blatt[#blatt + 1] = { "", T(JP.karteStimmt() and "hw_jk_warten_wo" or "hw_jk_warten_buch") }
    local x, z = beiPerson(liste[1])
    local text
    -- "Der Foerster wartet": manche brauchen den Artikel
    local eigen = "hw_jk_warten1_" .. tostring(liste[1].wer)
    if #liste == 1 then text = hatText(eigen) and T(eigen) or T("hw_jk_warten1", namen[1])
    elseif #liste == 2 then text = T("hw_jk_warten2")
    else text = T("hw_jk_warten_viele", tostring(#liste)) end
    out[#out + 1] = { key = "hof:hwJahr:angebot", block = "lohnt", revier = revier or "beide", text = text,
        rechts = kurz(table.concat(namen, ", "), T("hw_jk_leute", tostring(#liste))), blatt = blatt, x = x, z = z,
        aktion = x == nil and karteAktion(liste[1]) or nil }        -- mit x, z bietet die Seite "Auf Karte zeigen" selbst an
end

local function frageName(index)
    return function()
        if TextInputDialog == nil or TextInputDialog.show == nil then return end
        local frage = T("hw_jp_ui_name_frage")
        pcall(TextInputDialog.show, function(text, bestaetigt)
            if bestaetigt then HW.net.sendAction("jahr", "taufen", { index, tostring(text or "") }) end
        end, nil, "", frage, frage, W.nameMax, T("hw_jp_ui_name_ok"))
    end
end

-- offene Fragen in "Heute": Text gleich beantworten, eine Auswahl unter "Besonderes"
local function frageZeilen(out, s, slot)
    for _, q in ipairs(s.fragen or {}) do
        if q.antwort == nil then
            local r = { key = "hof:hwJahr:" .. slot .. ":frage:" .. q.id, block = "lang", revier = s.schwer or "beide",
                text = vorhabenTitel(s), rechts = T("hw_jp_ui_eine_frage"),
                blatt = { { T("hw_jp_ui_l_frage"), T("hw_jp_ui_eine_frage") }, { "", T(q.text) } } }
            if q.art == "text" then
                local frage = T(q.text)
                local vorgabe = q.vorgabe ~= nil and T(q.vorgabe) or ""
                r.aktion = { text = T(q.knopf or "hw_jp_ui_btn_antwort"), disabled = false, run = function()
                    if TextInputDialog == nil or TextInputDialog.show == nil then return end
                    pcall(TextInputDialog.show, function(text, bestaetigt)
                        if bestaetigt then HW.net.sendAction("jahr", "antwort", { slot, q.id, tostring(text or "") }) end
                    end, nil, vorgabe, frage, frage, W.nameMax, T("hw_jp_ui_name_ok"))
                end }
            else
                r.blatt[#r.blatt + 1] = { "", T("hw_jp_ui_frage_dort") }
            end
            out[#out + 1] = r
        end
    end
end

local function maschinenZeile(fertig)
    if #fertig == 0 then return nil end
    local index, blatt = #fertig, {}
    for i, f in ipairs(fertig) do
        if f.taufe == nil then index = i end
        local name = f.taufe ~= nil and T("hw_jp_ui_getauft", f.taufe, f.name) or f.name
        blatt[#blatt + 1] = { name, T("hw_jp_ui_maschine_woher", T("hw_jp_" .. f.id .. (f.kapitel or 1) .. "_t"),
            HW.menu.monthText(f.monat)) }
    end
    return { key = "hof:hwJahr:maschinen", block = "lang", revier = "beide", text = T("hw_jp_ui_maschinen"),
        rechts = C(#fertig), blatt = blatt,
        aktion = { text = T("hw_jp_ui_btn_name_kurz"), disabled = false, run = frageName(index) } }
end

-- hofMenu.heute.hwJahr: nil = die Daten sind noch nicht da
function JP.zeilen(farmId)
    if not aktiv() or not HW.vehicles.isRealFarm(farmId) then return {} end
    local data = JP.daten(farmId)
    if data == nil then return nil end
    local out = {}
    angebotZeile(out, data)
    for _, slot in ipairs(JP.SLOTS) do
        local s = data[slot]
        if s ~= nil and s.zustand == "etappe" then
            etappenZeilen(out, s, slot)
        elseif s ~= nil and s.zustand == "wahl" then
            out[#out + 1] = karte(s, slot, T("hw_jk_waehlen"), { { T("hw_jk_wo"), bei(s) } })
        elseif s ~= nil and s.zustand == "warten" then
            local m = HW.monthOfYear(s.weiterAb or data.monat)
            local monat = HW.monthName(m) or tostring(m)
            local blatt = { { T("hw_jp_ui_l_stand"),
                T("hw_jp_ui_etappen_geschafft", tostring(s.etappe or 0), tostring(s.etappen)) } }
            local b = bisher(s)
            if b ~= nil then blatt[#blatt + 1] = { "", b } end
            blatt[#blatt + 1] = { T("hw_jk_wo"), bei(s) }
            out[#out + 1] = karte(s, slot, kurz(T("hw_jk_weiter", monat), monat), blatt)
        elseif s ~= nil and s.zustand == "uebergabe" then
            out[#out + 1] = karte(s, slot, T("hw_jk_abholbereit"), { { T("hw_jk_wo"), bei(s) },
                { T("hw_jk_danach"), T("hw_jk_haendler") } })
        end
        if s ~= nil and s.zustand ~= "angebot" and s.id ~= nil then frageZeilen(out, s, slot) end
    end
    out[#out + 1] = maschinenZeile(data.fertig or {})
    return out
end

-- hofMenu.monat.hwJahr: hoechstens ein Satz; nil = der Server ist mit dem Monat noch nicht durch
function JP.monatsSaetze(farmId)
    if not aktiv() or not HW.vehicles.isRealFarm(farmId) then return {} end
    local data = JP.daten(farmId)
    local monat = HW.month()
    if data == nil or data.lauf ~= monat then return nil end
    for _, slot in ipairs(JP.SLOTS) do
        local s = data[slot]
        if s ~= nil and s.zustand == "etappe" and s.etappeMonat == monat then
            return { T("hw_jp_ui_mon_etappe", vorhabenTitel(s), tostring(s.etappe)) }
        elseif s ~= nil and s.zustand == "uebergabe" and s.uebergabeMonat == monat then
            return { T("hw_jp_ui_mon_abholen", vorhabenTitel(s)) }
        end
    end
    return {}
end

-- ------------------------------------------------------------------ Anmelden

-- auf Server und Spieler-PC: Uebersetzer fuer die Kartentexte
function JP.textAnbieten()
    if g_currentMission == nil then return end
    g_currentMission.hofText = g_currentMission.hofText or {}
    g_currentMission.hofText.hw = JP.hofText
    g_currentMission.hofBild = g_currentMission.hofBild or {}
    g_currentMission.hofBild.hw = JP.bild
end

-- was der Wirt bekommt: Saetze ohne Beschriftung als linksbuendige Textzeilen
function JP.heuteZeilen(farmId)
    local out = JP.zeilen(farmId)
    for _, r in ipairs(out or {}) do HW.heute.saetze(r) end
    return out
end

-- Spieler-PC: beim Wirt anmelden (nie auf dem Dedicated Server)
function JP.anbieten()
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    local m = g_currentMission.hofMenu or { api = 1 }
    g_currentMission.hofMenu = m
    m.heute, m.monat = m.heute or {}, m.monat or {}
    m.heute.hwJahr = JP.heuteZeilen
    m.monat.hwJahr = JP.monatsSaetze
    -- Knoepfe unter "Besonderes", die nur an diesem PC etwas tun (Auftragsketten schickt sie nicht zum Server)
    local lokal = g_currentMission.hofBesonderesLokal or {}
    g_currentMission.hofBesonderesLokal = lokal
    lokal.jahr = { ansehen = JP.lokalAnsehen, karte = JP.lokalKarte }
    return true
end

-- wer zu einer Karte gehoert ("etappe:reihe", "wahl:reihe:1", "angebot:scheune:1")
local function zurKarte(raw)
    local data = JP.daten(HW.net ~= nil and HW.net.ownFarmId ~= nil and HW.net.ownFarmId() or g_currentMission:getFarmId())
    if data == nil then return nil end
    local art, rest = string.match(tostring(raw), "^(%a+):(.+)$")
    if art == nil then return nil end
    if art == "angebot" or art == "fest" then
        local id, kap = string.match(rest, "^(.-):(%d+)$")
        local d = id ~= nil and JP.def(id, tonumber(kap)) or nil
        if d == nil then return nil end
        for _, a in ipairs(data.angebot or {}) do
            if a.id == id then return a end
        end
        return { wer = d.wer }
    end
    local slot = string.match(rest, "^(%a+)")
    return data[slot], slot
end

function JP.lokalKarte(raw)
    local s = zurKarte(raw)
    if s == nil then return false end
    return JP.zeigeKarte(s)
end

function JP.lokalAnsehen(raw)
    local s, slot = zurKarte(raw)
    if s == nil or slot == nil or JP.fenster == nil then return false end
    local fn = s.zustand == "wahl" and JP.fenster.wahl or JP.fenster.stand
    if fn == nil then return false end
    fn(slot)
    return true
end

-- beim Beitritt einmal je Sitzung: wer euch sprechen moechte (nur solange ein Angebot offen ist)
local B = { uhr = 0, gemeldet = false }
JP.beitritt = B

function B.meldung(farmId)
    local data = JP.daten(farmId)
    if data == nil then return nil end
    local liste = data.angebot
    if liste == nil or liste[1] == nil then return false end
    local namen = {}
    for i, a in ipairs(liste) do namen[i] = bei(a) end
    local text
    if #namen == 1 then text = T("hw_jk_sprechen1", namen[1])
    else
        local letzter = table.remove(namen)
        text = T("hw_jk_sprechen2", table.concat(namen, ", "), letzter)
    end
    return (string.gsub(text, "^%l", string.upper))
end

function B.update(dt)
    if B.gemeldet or not JP.gestartet or g_dedicatedServer ~= nil or g_currentMission == nil or not aktiv() then return end
    B.uhr = B.uhr + dt
    if B.uhr < 3000 then return end
    B.uhr = 0
    local farmId = HW.net ~= nil and HW.net.ownFarmId ~= nil and HW.net.ownFarmId() or g_currentMission:getFarmId()
    if farmId == nil or not HW.vehicles.isRealFarm(farmId) then return end
    local text = B.meldung(farmId)
    if text == nil then return end
    -- auch ohne Angebot ist die Sitzung damit erledigt
    B.gemeldet = true
    if text ~= false then
        pcall(function() g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, text) end)
    end
end

addModEventListener({
    update = function(_, dt)
        local ok, err = pcall(B.update, dt)
        if not ok then HW.warnOnce("jahr:beitritt", "Beitritt: " .. tostring(err)) end
    end,
    deleteMap = function() B.uhr, B.gemeldet = 0, false end,
})

function JP.abmelden()
    if g_currentMission == nil then return end
    local m = g_currentMission.hofMenu
    if m ~= nil then
        if m.heute ~= nil then m.heute.hwJahr = nil end
        if m.monat ~= nil then m.monat.hwJahr = nil end
    end
    if g_currentMission.hofText ~= nil then g_currentMission.hofText.hw = nil end
    if g_currentMission.hofBild ~= nil then g_currentMission.hofBild.hw = nil end
    if g_currentMission.hofBesonderesLokal ~= nil then g_currentMission.hofBesonderesLokal.jahr = nil end
    B.uhr, B.gemeldet = 0, false
end
