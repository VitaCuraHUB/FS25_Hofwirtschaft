reloadMod{ mit = "pg" }
-- Faelligkeiten der Zuschuesse nennen die Seite Foerderung
Stub.start()
local G = HW.amt.grants
local st = G.statusIds()
local gs = G.system()
gs.grants = gs.grants or {}
gs.grants["z1"] = { id = "z1", farmId = 1, status = st.APPROVED, xmlFile = "a.xml" }
gs.grants["z2"] = { id = "z2", farmId = 1, status = st.PENDING, xmlFile = "b.xml" }
HW.amt.S.grants["z1"] = { regel = 2, verfall = HW.month() + 3 }
HW.amt.S.grants["z2"] = { regel = 2, nachfristBis = HW.month() + 2 }
local list = G.due(1)
T.eq(#list, 2, "zwei Faelligkeiten")
for _, r in ipairs(list) do T.eq(r.offen.ort, "hw_pgs_ort_zuschuss", "Seite Foerderung") end
HW.moduleStatus.pg = "aus"
for _, r in ipairs(G.due(1)) do T.eq(r.offen.ort, "hw_core_offen_ort_hof", "ohne Programme: Mein Hof") end
