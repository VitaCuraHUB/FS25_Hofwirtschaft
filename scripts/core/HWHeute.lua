-- FS25_Hofwirtschaft - Anbieter "hw" fuer die Liste "Heute" (ServerRules ist der Wirt) und Heimat der Post.
-- Gehoert dem Kern. Nur Anzeige: keine Regel, kein Betrag, kein Vertrag aendert sich hier.
--
-- Spieler-PC:  g_currentMission.hofMenu = { api = 1, heute = {}, ziel = {}, feld = {}, hoerer = {} }
--   heute.hw(farmId) -> nil (Stand fehlt noch) | {} (nichts) | { { key, block = "muss"|"lohnt"|"lang", revier, text,
--       rechts, folge, blatt, ort, ziel, aktion, post, neu }, ... }
--   ziel.hwBank|hwGeld|hwStart|hwHof|hwAmt|hwJahr|hwFoerderung()     Reiter der Seite "Buero"
--   monat.hw(farmId) -> die Saetze der Sammelzeile zum Monatswechsel (der Wirt zeigt sie in seiner einen Meldung)
--   hofMenu.wirt setzt der Wirt. Ohne Wirt bleibt die Hofwirtschaft wie vorher (Uebersicht, Schlaf-Rueckfrage).
-- Server:      g_currentMission.hofPost(farmId, { text, art = "achtung"|"quittung"|"info", ort, mod, args })
--   text = Textschluessel (dann mod = Name der Mod mit dem Text) oder fertiger Satz; args = Liste der Platzhalter.
-- Module liefern ihre Zeilen am Server: HW.heute.add(modulId, fn) mit Zellen wie im Menue; uebersetzt wird am Spieler-PC.
-- Im Spiel UNGETESTET.

HW.heute = { anbieter = {}, order = {}, client = {} }

local H = HW.heute

local function T(key, ...) return HW.menu.text(key, ...) end

-- ------------------------------------------------------------------ Wirt

local function hofMenu()
    return g_currentMission ~= nil and g_currentMission.hofMenu or nil
end

function H.wirt()
    local m = hofMenu()
    return type(m) == "table" and m.wirt ~= nil
end

-- dem Wirt sagen, dass es Neues gibt
function H.neu()
    local m = hofMenu()
    if type(m) ~= "table" then return end
    if type(m.neu) == "function" then pcall(m.neu, "hw") end
end

-- ------------------------------------------------------------------ Server: Zeilen der Module

function H.add(modulId, fn)
    if type(fn) ~= "function" then return false end
    if H.anbieter[modulId] == nil then H.order[#H.order + 1] = modulId end
    H.anbieter[modulId] = fn
    return true
end

local ORT_ZIEL = { hw_pgs_ort_laeuft = "hwFoerderung", hw_pgs_ort_zuschuss = "hwFoerderung", hw_core_offen_ort_hof = "hwAmt" }

local function schluessel(text)
    if type(text) == "table" then return tostring(text.key) .. ":" .. tostring(text[1]) end
    return tostring(text)
end

-- S: offen = Stand der Offen-Liste (Fristen dieses Monats) oder nil
function H.berechnen(farmId, offen)
    local rows = {}
    offen = offen or HW.offen.berechnen(farmId)
    for _, o in ipairs(offen.rows or {}) do
        rows[#rows + 1] = { block = "muss", key = "offen:" .. schluessel(o.text), text = o.text, folge = o.folge, ort = o.ort,
            rechts = "hw_core_heute_monatsende", bis = "hw_core_heute_monatsende", ziel = ORT_ZIEL[o.ort] }
    end
    for _, id in ipairs(H.order) do
        if HW.modules[id] == nil or HW.isModuleOn(id) then
            local ok, list = pcall(H.anbieter[id], farmId)
            if ok then
                for _, r in ipairs(type(list) == "table" and list or {}) do rows[#rows + 1] = r end
            else
                HW.warnOnce("heute:" .. id, "Heute-Zeilen von " .. id .. " werfen: " .. tostring(list))
            end
        end
    end
    -- Januar: die Jahreswahlen
    if HW.monthOfYear() == 1 and #HW.plan.order > 0 then
        rows[#rows + 1] = { block = "lang", key = "jahreswahlen", text = "hw_core_heute_wahlen", was = "hw_core_heute_wahlen_was",
            ort = "hw_core_heute_ort_bank", ziel = "hwBank" }
    end
    -- doppelte Schluessel eindeutig machen
    local gesehen = {}
    for _, r in ipairs(rows) do
        local n = (gesehen[r.key] or 0) + 1
        gesehen[r.key] = n
        if n > 1 then r.key = r.key .. ":" .. n end
    end
    return { monat = HW.month(), rows = rows }
end

-- S: fuer den Zustand "hof"
function H.stand(farmId, offen)
    local ok, data = pcall(H.berechnen, farmId, offen)
    if ok then return data end
    HW.warnOnce("heute:stand", "Heute-Liste: " .. tostring(data))
    return nil
end

-- ------------------------------------------------------------------ Post

local ARTEN = { achtung = true, quittung = true, info = true }

-- S: nur in die Liste des Hofs (ohne Einblendung)
function H.merk(farmId, key, args, art)
    return HW.postNote(farmId, key, args, art or "info", nil, nil, "brief")
end

-- S: Post einer anderen Mod. Liste und, bei Achtung und Quittung, die Einblendung.
function H.post(farmId, msg)
    if not HW.isServer() or HW.state() ~= "normal" or type(msg) ~= "table" then return false end
    local key, args, mod = msg.text or msg.key, {}, msg.mod
    for i, a in ipairs(type(msg.args) == "table" and msg.args or {}) do args[i] = a end
    if type(key) == "table" then      -- auch { key = "x", a, b }
        mod = mod or key.mod
        for i, a in ipairs(key) do args[i] = a end
        key = key.key
    end
    if type(key) ~= "string" or key == "" then return false end
    local art = ARTEN[msg.art] and msg.art or "info"
    local ort = type(msg.ort) == "string" and msg.ort or nil
    if mod ~= nil then args._mod = tostring(mod) end
    if not HW.postNote(farmId, key, args, art, ort, mod, "post") then return false end
    if HW.net ~= nil then HW.net.sendNotice(farmId, art, key, args) end
    return true
end

-- Einteilung der eigenen Meldungen: Achtung = was in "Muss sein" steht, Info = nur Post, sonst Quittung
local ACHTUNG = { "^hw_bank_gr_nachfrist", "^hw_bank_gr_verfehlt", "^hw_bank_gr_post_pleite", "^hw_bank_gr_insolvent" }
local INFO = { "^hw_bank_msg_note_", "^hw_bank_msg_sprosse_", "^hw_bank_msg_vorwarnung", "^hw_bank_msg_jahr",
    "^hw_bank_msg_neues", "^hw_bank_ziel_msg_frage", "^hw_bank_gr_s_willkommen", "^hw_bank_wunsch_msg_weiter",
    "^hw_pg_msg_kultur_des_jahres", "^hw_btr_nachricht_inflation", "^hw_btr_wetter_hagel_verschont",
    "^hw_btr_wetter_schonzeit", "^hw_rl_n_", "^hw_core_seit_besuch" }

local function trifft(key, muster)
    for _, m in ipairs(muster) do
        if string.find(key, m) ~= nil then return true end
    end
    return false
end

function H.art(key)
    key = tostring(key)
    if HW.isRot(key) or trifft(key, ACHTUNG) then return "achtung" end
    if trifft(key, INFO) then return "info" end
    return "quittung"
end

-- alte Spielstaende: eine Meldung, deren Text es nicht mehr gibt, zeigt nur noch ihren Schluessel (hw_amt_fenster_zu)
local function ohneText(text) return string.find(tostring(text), "^%l+_[%w_]+$") ~= nil end

-- Text weg oder Werte fehlen (alter Spielstand): nicht zeigen. Nur eigene Meldungen, andere Mods liefern fertige Texte.
local function unvollstaendig(n)
    if n.mod ~= nil or string.sub(tostring(n.key), 1, 3) ~= "hw_" then return false end
    local zelle = { key = n.key }
    for i, a in pairs(n.args or {}) do
        if type(i) == "number" then zelle[i] = a end
    end
    if n.quelle == "brief" and HW.briefAktuell ~= nil then zelle = HW.briefAktuell(zelle) end
    return not HW.menu.vollstaendig(zelle)
end

-- Meldungen der Bank, die dasselbe sagen wie ein Brief: { Anfang der Meldung, Anfang des Briefs }
local DOPPELT = { { "^hw_bank_msg_sprosse_", "^hw_bank_post_sprosse_" }, { "^hw_bank_msg_note_", "^hw_bank_post_note_" },
    { "^hw_bank_msg_vorwarnung$", "^hw_bank_post_vorwarnung$" }, { "^hw_bank_msg_jahr$", "^hw_bank_post_jahr_" },
    { "^hw_bank_msg_hk_fertig$", "^hw_bankv_hk_abbezahlt$" }, { "^hw_bank_msg_gehoert$", "^hw_bank_post_ende$" } }

-- steht zu dieser Meldung im selben Monat der Brief in der Post? Dann zaehlt nur der Brief (die Einblendung bleibt)
local function doppelt(key, args, monat, kept, quelle)
    key = tostring(key)
    -- die Dispo-Kuerzung steht wortgleich im Brief und in der Sammelmeldung
    if key == "hw_bank_msg_dispo_weniger" and quelle ~= "brief" then
        for _, b in ipairs(kept) do
            if b.monat == monat and b.key == key and b.quelle == "brief" then return true end
        end
        return false
    end
    local brief = nil
    for _, d in ipairs(DOPPELT) do
        if string.find(key, d[1]) ~= nil then brief = d[2] end
    end
    -- Meilenstein: die stille Meldung traegt den ganzen Brief als Wert
    local innen = key == "hw_bank_bon_eins" and type(args) == "table" and args[1] or nil
    if type(innen) == "table" and string.find(tostring(innen.key), "^hw_bank_post_") ~= nil then
        brief = "^" .. innen.key .. "$"
    end
    if brief == nil then return false end
    for _, b in ipairs(kept) do
        if b.monat == monat and string.find(tostring(b.key), brief) ~= nil then return true end
    end
    return false
end

-- S und C: steht diese gespeicherte Meldung wirklich in der Post? kept = alle Meldungen des Hofs. Wer zaehlt, fragt hier,
-- damit "2 neue" auch zwei Zeilen sind
function H.inPost(n, kept)
    return not doppelt(n.key, n.args, n.monat, kept, n.quelle) and not unvollstaendig(n)
end

-- C: alle Meldungen, neueste zuerst: { wann, text }, dazu die Zahl der ungelesenen
function H.postListe(farmId)
    local out, gesehen, neu = {}, {}, 0
    local kept = HW.notices(farmId)
    for i = #kept, 1, -1 do
        local n = kept[i]
        local text = HW.net.noteText(n)
        if doppelt(n.key, n.args, n.monat, kept, n.quelle) then
            gesehen[text] = true
        elseif not ohneText(text) and not unvollstaendig(n) then
            local wann = n.monat ~= nil and HW.menu.monthText(n.monat) or ""
            if not n.gelesen then neu = neu + 1 end
            if not gesehen[text .. "|" .. wann] then
                gesehen[text .. "|" .. wann], gesehen[text] = true, true
                out[#out + 1] = { wann, text }
            end
        end
    end
    local zahl = 0      -- seit dem Spielstart Gemeldetes, das nicht gespeichert ist (Antworten auf eigene Klicks)
    for i = #HW.net.notices, 1, -1 do
        local n = HW.net.notices[i]
        if n.stufe ~= "konsole" and (n.farmId == nil or n.farmId == 0 or n.farmId == farmId) and not gesehen[n.text] and not ohneText(n.text)
            and not doppelt(n.textKey, nil, n.monat, kept) then
            out[#out + 1] = { n.monat ~= nil and HW.menu.monthText(n.monat) or "", tostring(n.text) }
            zahl = zahl + 1
            if zahl >= 20 then break end
        end
    end
    return out, neu
end

-- ------------------------------------------------------------------ Spieler-PC: Lieferant

local function zelle(v)
    if v == nil then return nil end
    return HW.menu.cell(v)
end

-- Saetze ohne Beschriftung stehen beim Wirt sonst rechtsbuendig in der Wertspalte. Ab dem ersten Satz geht das Blatt
-- deshalb in "mehr": dort gibt es die Zeilenart "text" (linksbuendig, ganze Breite, mit Umbruch). Die Reihenfolge
-- bleibt; der Wirt setzt eine Leerzeile davor.
function H.saetze(r)
    local blatt = type(r) == "table" and r.blatt or nil
    if type(blatt) ~= "table" then return r end
    local function ohne(p) return p[1] == nil or p[1] == "" end
    local kopf, mehr = {}, {}
    for _, p in ipairs(blatt) do
        if #mehr == 0 and not (ohne(p) and (p[2] or "") ~= "") then kopf[#kopf + 1] = p
        elseif ohne(p) then mehr[#mehr + 1] = { "text", p[2] or "" }
        else mehr[#mehr + 1] = { "row", p[1], p[2] } end
    end
    if #mehr == 0 then return r end
    for _, m in ipairs(r.mehr or {}) do mehr[#mehr + 1] = m end
    r.blatt, r.mehr = kopf, mehr
    return r
end

local function uebersetzt(r)
    local e = { key = "hof:hw:" .. r.key, block = r.block, revier = r.revier or "beide", text = zelle(r.text),
        rechts = zelle(r.rechts) or "", folge = zelle(r.folge), ort = zelle(r.ort), ziel = r.ziel }
    local blatt = { { T("hw_core_heute_was"), zelle(r.was) or e.text } }
    -- eigene Zeilen des Anbieters { Beschriftung, Wert } stehen anstelle von "Was" (das steht schon oben)
    if type(r.zeilen) == "table" and #r.zeilen > 0 then
        blatt = {}
        for _, z in ipairs(r.zeilen) do blatt[#blatt + 1] = { zelle(z[1]), zelle(z[2]) } end
    end
    local function dazu(label, wert)
        if wert ~= nil and wert ~= "" then blatt[#blatt + 1] = { T(label), wert } end
    end
    dazu("hw_core_heute_bis", zelle(r.bis))
    dazu("hw_core_heute_sonst", e.folge)
    dazu("hw_core_heute_amende", zelle(r.ende))
    dazu("hw_core_heute_wo", e.ort)
    e.blatt = blatt
    return H.saetze(e)
end

function H.zeilen(farmId)
    if HW.state() ~= "normal" or not HW.vehicles.isRealFarm(farmId) then return {} end
    if not HW.offen.bereit(farmId) then return nil end
    local data, offen
    if HW.isServer() then
        offen = HW.offen.berechnen(farmId)
        data = H.stand(farmId, offen)
    else
        data, offen = H.client[farmId], HW.offen.client[farmId]
    end
    if data == nil or data.monat ~= HW.month() then return nil end
    local out = {}
    local money = nil
    pcall(function() money = g_farmManager:getFarmById(farmId).money end)
    if money ~= nil and offen ~= nil then
        local fehlt = (offen.ab or 0) - (offen.zu or 0) - money
        if fehlt > 0 and (offen.ab or 0) > 0 then
            out[#out + 1] = uebersetzt({ block = "muss", key = "konto", text = { key = "hw_core_offen_konto", { geld = fehlt } },
                folge = "hw_core_offen_konto_folge", ort = "hw_core_heute_ort_bank", ziel = "hwBank",
                rechts = "hw_core_heute_monatsende", bis = "hw_core_heute_monatsende" })
        end
    end
    for _, r in ipairs(data.rows or {}) do out[#out + 1] = uebersetzt(r) end
    local post, neu = H.postListe(farmId)
    if #post > 0 then
        local e = { key = "hof:hw:post", block = "lang", revier = "beide", post = true, neu = neu,
            text = neu > 0 and T("hw_core_heute_post_neu", neu) or T("hw_core_heute_post"), rechts = "", blatt = post }
        if neu > 0 then
            e.aktion = { text = T("hw_core_heute_gelesen"), disabled = false,
                run = function() HW.net.sendAction("core", "gelesen", {}) end }
        end
        out[#out + 1] = e
    end
    return out
end

-- die Zeilen "Muss sein" aller Anbieter (fuer die Rueckfrage beim Schlafen); "hw" zuerst
function H.muss(farmId)
    local m, out = hofMenu(), {}
    if type(m) ~= "table" or type(m.heute) ~= "table" or farmId == nil or farmId == 0 then return out end
    local ids = {}
    for id in pairs(m.heute) do
        if id ~= "hw" then ids[#ids + 1] = tostring(id) end
    end
    table.sort(ids)
    if m.heute.hw ~= nil then table.insert(ids, 1, "hw") end
    for _, id in ipairs(ids) do
        local ok, err = pcall(function()
            for _, r in ipairs(m.heute[id](farmId) or {}) do
                if type(r) == "table" and r.block == "muss" and r.text ~= nil then
                    out[#out + 1] = { text = tostring(r.text), folge = tostring(r.folge or r.rechts or "") }
                end
            end
        end)
        if not ok then HW.warnOnce("heute:muss:" .. id, "Muss-Zeilen von " .. id .. " werfen: " .. tostring(err)) end
    end
    return out
end

-- ------------------------------------------------------------------ Spruenge ("Dorthin")

local function seiteOeffnen(feld)
    if g_inGameMenu == nil or g_inGameMenu[feld] == nil or g_inGameMenu.goToPage == nil then return false end
    local ok, err = pcall(function() g_inGameMenu:goToPage(g_inGameMenu[feld]) end)
    if not ok then HW.warnOnce("heute:seite:" .. feld, "Seite oeffnen: " .. tostring(err)) end
    return ok
end

function H.oeffne(tab)
    HWMenuFrame.zielTab = tab
    if not seiteOeffnen("hwMenuFrame") then return false end
    local f = HWMenuFrame.frame
    if f ~= nil and f.hwOffen and f.hwZielTab ~= nil then f:hwZielTab() end
    return true
end

-- ------------------------------------------------------------------ Monatswechsel: eine Meldung
-- Sammelt der Wirt die Saetze ein (hofMenu.monat), steht unsere Sammelzeile in seiner Meldung. Fragt er nicht
-- (aelterer Wirt, Monatswechsel kurz nach dem Beitritt), zeigen wir sie nach kurzer Wartezeit selbst.
H.MONAT_WARTEN_MS, H.MONAT_ALT_MS = 9000, 90000
H.uhr, H.wartet = 0, {}      -- wartet[farmId]: ein Spiel-Host bekommt auch die Zeilen fremder Hoefe

function H.monatSaetze(farmId)
    local p = H.wartet[farmId]
    if p == nil or p.selbst or H.uhr - p.ab > H.MONAT_ALT_MS then return {} end
    p.geholt = true
    return p.zeilen
end

-- true = uebernommen; zeigen() ist unsere eigene Einblendung, falls niemand fragt
function H.monatAbgeben(farmId, zeilen, zeigen)
    local m = hofMenu()
    if not H.wirt() or type(m.monat) ~= "table" or g_dedicatedServer ~= nil then return false end
    -- als abgeholt gilt erst, was der Wirt wirklich bekommen hat (er fragt, solange seine Meldung noch offen ist)
    H.wartet[farmId] = { zeilen = zeilen, zeigen = zeigen, ab = H.uhr }
    return true
end

function H.update(dt)
    H.uhr = H.uhr + (tonumber(dt) or 0)
    for _, p in pairs(H.wartet) do
        if not p.geholt and not p.selbst and H.uhr - p.ab >= H.MONAT_WARTEN_MS then
            p.selbst = true
            local ok, err = pcall(p.zeigen)
            if not ok then HW.warnOnce("heute:monat", "Monatsmeldung: " .. tostring(err)) end
        end
    end
end

-- C: beim Wirt anmelden (nie auf dem Dedicated Server)
function H.install()
    if g_dedicatedServer ~= nil or g_currentMission == nil then return false end
    local m = g_currentMission.hofMenu or { api = 1 }
    g_currentMission.hofMenu = m
    m.heute, m.ziel, m.feld, m.hoerer = m.heute or {}, m.ziel or {}, m.feld or {}, m.hoerer or {}
    m.heute.hw = H.zeilen
    m.monat = m.monat or {}
    m.monat.hw = H.monatSaetze
    H.uhr, H.wartet = 0, {}
    for name, tab in pairs({ hwBank = "geld", hwGeld = "geld", hwStart = "start", hwHof = "amt", hwAmt = "amt", hwJahr = "jahr" }) do
        m.ziel[name] = function() H.oeffne(tab) end
    end
    m.ziel.hwFoerderung = function()
        if HW.menu.kartenDa() then H.oeffne("foerder") else seiteOeffnen("hwFoerderFrame") end
    end
    m.ziel.hwPostGelesen = function() HW.net.sendAction("core", "gelesen", {}) end
    return true
end

-- S: Eingang fuer die Post anderer Mods. Nur im Normalbetrieb: sonst zeigt "Heute" nichts von der Hofwirtschaft,
-- und ohne Eingang melden die anderen Mods wie bisher selbst.
function H.installServer()
    if not HW.isServer() or g_currentMission == nil then return false end
    if HW.state() == "normal" then
        g_currentMission.hofPost = H.post
    elseif g_currentMission.hofPost == H.post then
        g_currentMission.hofPost = nil
    end
    return true
end
