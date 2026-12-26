-- FS25_Hofwirtschaft - Amt: die Rueckfrage im Baumenue ("Zuschuss beantragen") passend zur eigenen Regel.
-- RedTape (ConstructionScreenExtension.lua) legt bei jedem ConstructionScreen:setBrush den Klick neu an und nennt
-- dort seine Zahlen (50-60 %, bis 6 Monate). Wir haengen uns dahinter und ersetzen nur diesen Klick. RedTape
-- bleibt unveraendert; ist A3 aus oder Hofwirtschaft ruht, bleibt RedTapes Klick. Laeuft am Spieler-PC.
-- Die Aussicht wird hier NICHT gerechnet: es sind die Werte der Seite, die der Server geschickt hat.
-- Den Pruefmonat nennt der Dialog nicht: RedTape wuerfelt ihn erst beim Antrag (4 bis 6 Monate).
-- Im Spiel UNGETESTET.

local A = HW.amt
local R = A.rules
local G = A.grants

-- Aussicht zum Thema aus den Seitenzeilen; nil, wenn noch kein Stand da ist
function G.seitenWert(farmId, thema)
    local data = HW.menu.get(farmId)
    if data == nil and HW.isServer() then data = { sections = HW.menu.collect(farmId) } end     -- eigenes Spiel: Server
    for _, sec in ipairs((data and data.sections) or {}) do
        if sec.key == "amt:antraege" then
            for _, r in ipairs(sec.rows or {}) do
                if type(r[1]) == "table" and r[1].key == "hw_amt_r_thema_" .. thema then
                    local text = HW.menu.cell(r[2])
                    if text ~= "" then return text end
                end
            end
        end
    end
    return nil
end

local function geldText(v)
    local text = nil
    pcall(function() text = g_i18n:formatMoney(v, 0, true, true) end)
    return text or A.money(v)
end

-- der Text der Rueckfrage
function G.rueckfrage(farmId, storeItem, kosten)
    local teile = { A.text("hw_amt_dlg_frage", tostring(storeItem.name), geldText(kosten)) }
    local preis = tonumber(storeItem.price) or 0
    local konto = A.balance(farmId) - kosten
    local wert = G.seitenWert(farmId, (R.thema(storeItem.categoryName)))
    if wert == nil then
        teile[#teile + 1] = A.text("hw_amt_dlg_keinstand")
    else
        -- die Werte der Seite gelten mit vollem eigenem Geld: sonst dazusagen
        teile[#teile + 1] = A.text(konto >= preis and "hw_amt_dlg_aussicht" or "hw_amt_dlg_aussicht_voll", wert)
    end
    local soll = math.ceil(preis * R.AUSSICHT.anteilProzent / 100)
    if konto < soll then teile[#teile + 1] = A.text("hw_amt_dlg_pflicht", geldText(soll)) end
    teile[#teile + 1] = A.text("hw_amt_dlg_monat")
    return table.concat(teile, " ")
end

-- ersetzt RedTapes Klick auf "Zuschuss beantragen"
function G.klick(brush)
    local farmId = g_currentMission:getFarmId()
    local offen = g_currentMission.RedTape.GrantSystem:getGrantsForFarm(farmId).pending
    if #offen > 0 then
        InfoDialog.show(A.text("hw_amt_dlg_laeuft", A.storeName(offen[1].xmlFile)))
        return
    end
    local gsClass = HW.access.env(HW.access.RT, "RTGrantSystem")
    local evClass = HW.access.env(HW.access.RT, "RTGrantApplicationEvent")
    local item = brush.storeItem
    YesNoDialog.show(function(_, ok)
        if ok then
            g_client:getServerConnection():sendEvent(evClass.new(farmId, item.xmlFilename, item.price))
            InfoDialog.show(A.text("hw_amt_dlg_gestellt"))
        end
    end, g_constructionScreen, G.rueckfrage(farmId, item, gsClass.APPLICATION_COST or 500))
end

function G.hookSetBrush(orig, self, brush, ...)
    local res = orig(self, brush, ...)
    local knopf = self.dealsButton
    if knopf ~= nil and brush ~= nil and brush.storeItem ~= nil and HW.settings.isOn("A3") then
        local rtKlick = self.onClickGrantButton
        -- ohne RedTapes Klassen bleibt RedTapes Klick
        if rtKlick ~= nil and HW.access.env(HW.access.RT, "RTGrantSystem") ~= nil
            and HW.access.env(HW.access.RT, "RTGrantApplicationEvent") ~= nil then
            self.onClickGrantButton = function()
                local ok, err = pcall(G.klick, brush)
                if not ok then
                    HW.warnOnce("amt:baumenue", "Zuschuss-Rueckfrage: " .. tostring(err))
                    rtKlick()
                end
            end
            knopf.onClickCallback = self.onClickGrantButton
        end
    end
    return res
end

function G.installBaumenue()
    if type(ConstructionScreen) == "table" then
        HW.hooks.wrap(ConstructionScreen, "setBrush", "amt", G.hookSetBrush, { label = "ConstructionScreen.setBrush" })
    end
end
