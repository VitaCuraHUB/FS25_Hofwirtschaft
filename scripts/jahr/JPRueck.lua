-- FS25_Hofwirtschaft - Rueckmeldung bei den Aufgaben (nur Spieler-PC): "Baeume faellen: 3 von 6", sobald sich am Stand
-- etwas tut, und "Geschafft: ...", wenn eine Aufgabe fertig ist. Quelle ist nur, was der PC ohnehin kennt: die Sicht der
-- Vorhaben und die Dorfbrett-Zettel. Nichts davon wird gespeichert oder verschickt. Nur ASCII.

local JP = HW.jahr or {}
HW.jahr = JP

JP.rueck = {}
local R = JP.rueck

R.EINZELN = 12          -- bis zu so vielen Stueck wird jedes gemeldet, sonst das erste, die Haelfte und das letzte
R.AUF_EINMAL = 2        -- mehr Meldungen zeigt ein Takt nicht

-- was in Stuecken zaehlt; alles andere (Hektar, Liter) waechst fliessend
local STUECK = {}
for k in string.gmatch("faellen stamm stammDa staemme ortBallen ballen wickel rep lack jung pflanz", "%S+") do
    STUECK["hw_brett_s_" .. k] = true
end

local function T(key, ...) return HW.menu.cell({ key = key, ... }) end

-- lohnt dieser Schritt von war auf jetzt eine Meldung?
function R.faellig(war, jetzt, ziel, stueck)
    if jetzt <= war + 0.001 then return false end
    if jetzt >= ziel - 0.001 or war <= 0.001 then return true end
    if stueck and ziel <= R.EINZELN then return math.floor(jetzt + 0.001) > math.floor(war + 0.001) end
    return war < ziel / 2 and jetzt >= ziel / 2
end

local function wegTitel(w) return T("hw_jp_z_" .. tostring(w.kid) .. "_t") end       -- was zu tun ist, nicht die Geschichte

-- was in dieser Etappe nach diesem Teil noch fehlt, als fertiger Satz oder nil
local function rest(s)
    if (s.soll or 0) > (s.ok or 0) then
        local offen, seite = {}, nil
        for _, w in ipairs(s.wege) do
            if not w.ok then
                offen[#offen + 1] = wegTitel(w)
                seite = (seite == nil or seite == w.seite) and w.seite or "beide"
            end
        end
        if #offen ~= s.soll - s.ok then
            if s.soll - s.ok == 1 then return T("hw_jf_rueck_rest_eine") end
            return T("hw_jf_rueck_rest_zahl", s.soll - s.ok)
        end
        local wo = (seite == "feld" or seite == "tiere") and seite or "beide"
        local satz = T("hw_jf_rueck_rest_" .. wo, table.concat(offen, ", "))
        -- ein Teil reicht auch: den anderen macht dann die Person
        return s.kannRest == true and satz .. " " .. T("hw_jf_rueck_oder") or satz
    end
    if s.bezahlt == false and (s.betrag or 0) > 0 then return T("hw_jf_rueck_rechnung", HW.menu.cell({ geld = s.betrag })) end
    return nil
end

-- alle laufenden Aufgaben dieses Hofs: Schluessel -> { ok, teile = { { stand, ziel, stueck, text } }, fertig = Satz }
function R.lage(brett, jahr)
    local out = {}
    for _, slot in ipairs(jahr ~= nil and JP.SLOTS or {}) do
        local s = jahr[slot]
        if s ~= nil and s.zustand == "etappe" then
            for _, w in ipairs(s.wege or {}) do
                local e = { ok = w.ok == true, teile = {}, fertig = function()
                    local r = rest(s)
                    return T("hw_jf_rueck_fertig", wegTitel(w)) .. (r ~= nil and " " .. r or "")
                end }
                for i, p in ipairs(w.zahlen or {}) do
                    local zelle = (w.teile or {})[i]
                    if type(zelle) == "table" then
                        e.teile[i] = { p[1] or 0, p[2] or 0, STUECK[zelle.key] == true, zelle }
                    end
                end
                out[table.concat({ slot, tostring(s.id), tostring(s.kapitel), tostring(s.etappe), tostring(w.kid) }, ":")] = e
            end
        end
    end
    local br = HW.brett
    for _, z in ipairs(brett ~= nil and brett.zettel or {}) do
        if z.an and not z.gescheitert then
            local e = { ok = z.fertig == true, teile = {} }     -- "fertig" meldet der Server selbst
            for i, t in ipairs(z.teile) do
                local zelle = br.standZelle(z, t)
                e.teile[i] = { t.stand or 0, t.ziel or 0, STUECK[zelle.key] == true, zelle }
            end
            out["zettel:" .. tostring(z.id)] = e
        end
    end
    return out
end

function R.zeige(text)
    pcall(function() g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_OK, text) end)
end

-- ein Takt: mit dem vorigen vergleichen und sagen, was dazugekommen ist. Neues wird nur gemerkt.
function R.pruefe(farmId, brett, jahr)
    local jetzt = R.lage(brett, jahr)
    local war = R.farmId == farmId and R.war or nil
    R.farmId, R.war = farmId, jetzt
    if war == nil then return 0 end
    local texte = {}
    for key, e in pairs(jetzt) do
        local w = war[key]
        if w ~= nil and not w.ok then
            if e.ok then
                if e.fertig ~= nil then texte[#texte + 1] = { 1, key, e.fertig() } end
            else
                for i, p in ipairs(e.teile) do
                    local q = w.teile[i]
                    if q ~= nil and R.faellig(q[1], p[1], p[2], p[3]) then
                        texte[#texte + 1] = { 2, key .. i, HW.menu.cell(p[4]) }
                    end
                end
            end
        end
    end
    table.sort(texte, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[2] < b[2]
    end)
    for i = 1, math.min(R.AUF_EINMAL, #texte) do R.zeige(texte[i][3]) end
    return #texte
end

function R.weg() R.war, R.farmId = nil, nil end
