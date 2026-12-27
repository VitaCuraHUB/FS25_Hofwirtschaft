-- 1.9: der Steuerberater sagt ehrlich, wenn er gerade nichts spart
reloadMod{}
Stub.start()
local tax = HW.amt.tax
local altSystem, altBisher = tax.system, tax.steuerBisher
tax.system = function() return { lossRollover = { [1] = 500 } } end
tax.steuerBisher = function() return 0 end
T.eq(tax.planText(1).key, "hw_amt_plan_berater_text_null", "mit Verlustvortrag und ohne Steuer")
tax.steuerBisher = function() return 900 end
T.eq(tax.planText(1).key, "hw_amt_plan_berater_text", "faellt Steuer an, der gewohnte Text")
tax.system = function() return { lossRollover = {} } end
tax.steuerBisher = function() return 0 end
T.eq(tax.planText(1).key, "hw_amt_plan_berater_text", "ohne Verlust der gewohnte Text")
tax.system, tax.steuerBisher = altSystem, altBisher
