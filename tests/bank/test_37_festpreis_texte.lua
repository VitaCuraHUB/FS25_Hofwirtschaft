-- Die Mutkarte "Losglueck" spricht wie das Spiel von "Festpreis", nicht mehr von Losen
reloadMod({})
local texts = g_i18n.texts["FS25_Hofwirtschaft"]
for _, key in ipairs({"hw_bank_gr_mutr_losglueck", "hw_bank_gr_mutz_losglueck"}) do
    local text = texts[key]
    T.ok(text ~= nil and text:find("Festpreise", 1, true) ~= nil and text:find("Lose", 1, true) == nil, key .. ": " .. tostring(text))
end
