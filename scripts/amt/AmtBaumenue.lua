-- FS25_Hofwirtschaft - Amt: die Rueckfrage im Baumenue ("Zuschuss beantragen") passend zur eigenen Regel.
-- RedTape (ConstructionScreenExtension.lua) legt bei jedem ConstructionScreen:setBrush den Klick neu an und nennt
-- dort seine Zahlen (50-60 %, bis 6 Monate, Gebuehr). Wir haengen uns dahinter und ersetzen nur diesen Klick. RedTape
-- bleibt unveraendert; ist A3 aus oder Hofwirtschaft ruht, bleibt RedTapes Klick. Laeuft am Spieler-PC.
-- Betrag und Antwortmonat rechnet der Spieler-PC mit derselben Regel wie der Server (AmtRules R.FOERDER).
-- Im Spiel UNGETESTET.

local A = HW.amt
local R = A.rules
local G = A.grants

local function geldText(v)
    local text = nil
    pcall(function() text = g_i18n:formatMoney(v, 0, true, false) end)
    return text or A.money(v)
end

-- der Text der Rueckfrage: Betrag vorher, Antwortmonat, Pflicht, Haltefrist
function G.rueckfrage(farmId, storeItem)
    local preis = tonumber(storeItem.price) or 0
    local antwort = HW.month() + R.FOERDER.antwortMonate
    local monat = A.text("hw_amt_monat_" .. R.moyOf(antwort))
    local soll = math.ceil(preis * R.FOERDER.eigenProzent / 100)
    local teile = {
        A.text("hw_amtf_dlg_frage", tostring(storeItem.name), geldText(A.foerder.betrag(preis))),
        A.text("hw_amtf_dlg_antwort", monat),
        A.text("hw_amtf_dlg_regel", geldText(soll)),
    }
    if A.balance(farmId) < soll then teile[#teile + 1] = A.text("hw_amt_dlg_pflicht", geldText(soll)) end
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
    local evClass = HW.access.env(HW.access.RT, "RTGrantApplicationEvent")
    local item = brush.storeItem
    YesNoDialog.show(function(_, ok)
        if ok then
            g_client:getServerConnection():sendEvent(evClass.new(farmId, item.xmlFilename, item.price))
            InfoDialog.show(A.text("hw_amt_dlg_gestellt"))
        end
    end, g_constructionScreen, G.rueckfrage(farmId, item))
end

function G.hookSetBrush(orig, self, brush, ...)
    A.foerder.schalter()            -- vor RedTapes Pruefung, ob der Knopf benutzbar ist
    local res = orig(self, brush, ...)
    local knopf = self.dealsButton
    if knopf ~= nil and brush ~= nil and brush.storeItem ~= nil and A.foerder.neu() then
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
