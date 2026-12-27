-- Anleitung zum Nachpflanzen (Wunsch von Alex, 27.12.2026): fuenf Schritte bei der Richtlinie "Nachhaltige Forstwirtschaft",
-- auf der Seite "Mein Hof" und als Verweis in RedTapes Detailfeld. Andere Richtlinien bleiben ohne Anleitung.
reloadMod({ rl = true })
Stub.start()
Stub.rl.keineEinfuehrung()
local wald, andere
for _, z in ipairs(HW.rl.zeilenFuer(1)) do
    if z.name == "rt_policy_sustainable_forestry" then wald = z elseif andere == nil and z.rt then andere = z end
end
T.ok(wald ~= nil and andere ~= nil, "Richtlinien vorhanden")
T.eq(#HW.rl.hilfe(wald), 5, "fuenf Schritte beim Wald")
T.eq(#HW.rl.hilfe(andere), 0, "keine Anleitung bei anderen Richtlinien")
T.ok(string.find(HW.rl.zeileBlock(wald), HW.rl.t("hw_rl_hilfe_verweis"), 1, true) ~= nil, "Detailfeld verweist auf die Anleitung")
T.ok(string.find(HW.rl.zeileBlock(andere), HW.rl.t("hw_rl_hilfe_verweis"), 1, true) == nil, "andere Richtlinien ohne Verweis")

-- auf der Seite: die Schritte stehen im Eintrag, in der richtigen Reihenfolge
HW.menu.apply(1, HW.menu.encode(1))
local gefunden, mitHilfe = nil, 0
for _, e in ipairs(HW.menu.entries(1, "hof", false)) do
    local n = 0
    for _, r in ipairs(e.rows or {}) do
        for i = 1, 5 do
            if r.c1 == HW.menu.text("hw_rl_hilfe_wald_" .. i) then
                n = n + 1
                T.eq(i, n, "Schritt " .. i .. " steht an seiner Stelle")
            end
        end
    end
    if n > 0 then gefunden, mitHilfe = n, mitHilfe + 1 end
end
T.eq(gefunden, 5, "alle fuenf Schritte auf der Seite")
T.eq(mitHilfe, 1, "genau eine Richtlinie zeigt sie")
