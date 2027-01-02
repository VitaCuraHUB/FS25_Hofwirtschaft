-- hw_jp_ui_eine steht nur noch bei alten laufenden Etappen: dort reicht ein Weg, und das muss der Satz sagen
reloadMod{ dedicated = true }
T.ok(g_i18n.texts["FS25_Hofwirtschaft"].hw_jp_ui_eine:find("reicht", 1, true) ~= nil, "einer reicht")
