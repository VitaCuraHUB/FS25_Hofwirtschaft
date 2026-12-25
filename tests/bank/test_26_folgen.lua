-- Bank: Startpakete, Folgen (BankFolgen.lua): Geschenk, Strafe in Raten mit Anteil, Rueckzahlplan, Eintrag,
-- Ausstieg, Ueberweisungssperre, Hoechstdauer, Meldung an alle. Testdaten aus gruender_attrappe.lua.
loadFileFn(MOD_ROOT .. "tests/bank/gruender_attrappe.lua")
local setup, waehle, darl, vertrag, maschine, monate, sauber = Gr.setup, Gr.waehle, Gr.darl, Gr.vertrag, Gr.maschine, Gr.monate, Gr.sauber
local brief, meldung = Gr.brief, Gr.meldung

local function eintraege() return B.akte.von(1, st).eintraege end

-- ------------------------------------------------------------------ geschafft: Geschenk, alle erfahren es
setup()
T.ok(waehle("klein"), "klein"); maschine(60000, "m")
local andere = {}
local orig = B.post.brief
B.post.brief = function(farmId, s, z) if farmId == 2 then andere[#andere + 1] = z.key end return orig(farmId, s, z) end
monate(5)
local vorher = vertrag().rest
monate(1)
T.eq(darl().et[1].s, "ok", "geschafft"); T.ok(vertrag().rest <= vorher - 5000, "5.000 Schuld gestrichen")
T.ok(brief("hw_bank_gr_post_erlass") ~= nil, "Brief"); T.eq(andere[#andere], "hw_bank_gr_an_alle_ja", "an die anderen Hoefe")
T.eq(vertrag(2), nil, "keine Strafe"); sauber("geschafft")
T.ok(not D.offeneSache(st), "nichts mehr offen")

-- ------------------------------------------------------------------ verfehlt: Strafe in Raten, Zins, Eintrag
setup()
T.ok(waehle("klein"), "klein"); maschine(30000, "m")
f1.money = 300000
monate(6)
local s = vertrag(2)
T.eq(darl().et[1].s, "verfehlt", "verfehlt"); T.ok(s ~= nil and s.betrag == 10000 and s.rate == 2500 and s.monate == 4, "Strafe in 4 Raten")
T.eq(s.rest, 7500, "die erste Rate ist gleich faellig")
T.ok(brief("hw_bank_gr_post_strafe") ~= nil, "Brief zur Strafe")
T.eq(eintraege()[#eintraege()].art, "p", "Eintrag in der Akte"); T.eq(eintraege()[#eintraege()].frist, 24, "24 Monate")
T.ok(D.offeneSache(st), "Strafe noch offen"); sauber("verfehlt")
local vomSpieler = { getIsServer = function() return false end, userId = 7 }
TransferMoneyEvent.run({ amount = 1 }, vomSpieler)
T.eq(Gr.ueberwiesen, 0, "nichts an andere Hoefe, solange die Strafe offen ist")
monate(3)
T.eq(vertrag(2), nil, "Strafe abbezahlt"); TransferMoneyEvent.run({ amount = 1 }, vomSpieler); T.eq(Gr.ueberwiesen, 1, "danach wieder")

-- ------------------------------------------------------------------ Strafe mit Anteil der besten Jahreseinnahmen
setup()
local x = { betrag = 60000, best = 50, hoechstens = 90000 }
T.eq(D.strafHoehe({ beste = 0 }, x), 60000, "Mindestbetrag"); T.eq(D.strafHoehe({ beste = 150000 }, x), 75000, "die Haelfte")
T.eq(D.strafHoehe({ beste = 900000 }, x), 90000, "Deckel"); T.eq(D.strafHoehe({}, { betrag = 5 }), 5, "fest")
B.PAKETE[1].etappen.alle[1].verfehlt[1] = { art = "strafe", betrag = 1000, anteilBestesEinnahmenJahr = 50, hoechstens = 4000, raten = 2 }
T.ok(waehle("klein"), "klein"); maschine(30000, "m")
monate(6, 1000)
T.eq(vertrag(2).betrag, 3000, "die Haelfte von 6.000")

-- ------------------------------------------------------------------ unter der Haelfte: Rueckzahlplan dazu
setup()
T.ok(waehle("klein"), "klein")
f1.money = 300000
local alles = vertrag().rest
monate(6)
T.eq(darl().et[1].s, "gescheitert", "unter der Haelfte")
local p = vertrag(3)
T.ok(p ~= nil and p.betrag > 20000 and p.betrag <= 25000 and p.monate == 6, "ein Viertel der Restschuld in 6 Raten")
T.ok(vertrag().rest + p.rest <= alles and vertrag().betrag == 100000, "die Schuld wird nur geteilt")
T.ok(brief("hw_bank_gr_post_plan") ~= nil, "Brief"); sauber("gescheitert")
monate(7)
T.eq(vertrag(3), nil, "Plan abbezahlt")

-- ------------------------------------------------------------------ Ausstieg: Restschuld plus Gebuehr
setup()
T.ok(waehle("klein"), "klein")
f1.money = 102000
T.ok(not B.finanz.abloesen(1, vertrag().id, conn), "Gebuehr nicht gedeckt"); T.ok(meldung("hw_bank_gr_ausstieg_geld") ~= nil, "mit Grund")
T.eq(darl().stand, "offen", "laeuft weiter")
T.eq(D.gebuehr(darl()), 4000, "vor der Halbzeit")
f1.money = 200000
T.ok(B.finanz.sonder(1, vertrag().id, 10000, conn), "ein Teil geht ohne Gebuehr"); T.eq(darl().stand, "offen", "Ziel bleibt")
local konto, rest = f1.money, vertrag().rest
T.ok(B.finanz.abloesen(1, vertrag().id, conn), "ausgestiegen")
T.eq(f1.money, konto - rest - 4000, "Rest und Gebuehr"); T.eq(darl().stand, "frei", "kein Versprechen mehr")
monate(12); T.eq(vertrag(2), nil, "keine Strafe"); sauber("ausgestiegen")
setup()
T.ok(waehle("klein"), "klein")
monate(3); T.eq(D.gebuehr(darl()), 8000, "ab der Halbzeit")
darl().gebuehrSpaet = nil
T.eq(D.gebuehr(darl()), 10000, "sonst die volle Strafe")

-- ------------------------------------------------------------------ Uhr anhalten hilft nicht: doppelte Frist
setup()
T.ok(waehle("klein"), "klein")
monate(1)
g_currentMission.connectionsToPlayer = {}
Stub.nextMonth(5)
T.ok(brief("hw_bank_gr_post_hoechst") ~= nil, "Brief 6 Monate vorher"); T.eq(darl().stand, "offen", "noch nicht")
Stub.nextMonth(6)
T.eq(darl().et[1].s, "gescheitert", "nach 12 Spielmonaten abgerechnet"); T.eq(darl().stand, "fertig", "Ende")

-- ------------------------------------------------------------------ Speichern mit Strafe und Plan
setup()
T.ok(waehle("klein"), "klein"); f1.money = 300000
monate(6)
Stub.save()
setup({ keepFiles = true, welt = "alt" })
T.ok(vertrag(2) ~= nil and vertrag(3) ~= nil and vertrag() ~= nil, "drei Vertraege geladen")
T.ok(D.offeneSache(st), "Sperre bleibt"); T.eq(eintraege()[#eintraege()].art, "p", "Eintrag geladen")

-- ------------------------------------------------------------------ 1.2.0 (S5): kein Geld an andere Hoefe im Verzug
setup()
local hof = HWBank.hof(1)
f1.money = 50000
T.eq(D.ueberweisSperre(1, hof, 10000), nil, "S5: ohne offene Sache frei")
T.eq(D.ueberweisSperre(1, hof, 60000), "hw_bankv_ueberweisen_minus", "S5: nicht ins Minus")
T.eq(D.ueberweisSperre(1, nil, 60000), "hw_bankv_ueberweisen_minus", "auch wenn die Bank den Hof noch nicht kennt")
hof.mahn.stufe = 1
T.eq(D.ueberweisSperre(1, hof, 1), "hw_bankv_ueberweisen_mahnung", "S5: mit Mahnung gesperrt")
hof.mahn.stufe = 0
hof.fz = { { id = 1, uid = "", name = "x", rest = 5000, rate = 200, rueck = 200, plan = 0 } }
T.eq(D.ueberweisSperre(1, hof, 1), "hw_bankv_ueberweisen_rueck", "S5: offene Rate")
hof.fz[1].rueck, hof.fz[1].plan = 0, 1
T.eq(D.ueberweisSperre(1, hof, 1), "hw_bankv_ueberweisen_plan", "S5: Ratenplan")
local vorher = Gr.ueberwiesen
TransferMoneyEvent.run({ amount = 1 }, vomSpieler)
T.eq(Gr.ueberwiesen, vorher, "der Haken haelt die Ueberweisung an")
hof.fz = {}
TransferMoneyEvent.run({ amount = 1 }, vomSpieler)
T.eq(Gr.ueberwiesen, vorher + 1, "danach geht sie wieder")
