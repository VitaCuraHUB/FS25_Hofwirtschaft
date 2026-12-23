-- Modul 2 (pg): der Programm-Zustand eines Spielstands aus 0.4.93 (woertlich aus savegame11) laedt ohne Verlust
reloadMod{ pg = true, afterCore = Stub.pgAfterCore }
Stub.start()
local DATEN = [[t5;s4:farmt1;n1;t3;s4:jahrt0;s2:p8t2;s4:haltt0;s6:kaeufet0;s2:p9t1;s6:monatet0;s9:kaufteilet0;s2:p3t5;s3:curs7:SPINACHs5:drawnt1;n1;s7:SPINACHs9:durchgangn1;s4:jahrn3;s6:letztes7:SPINACHs3:runt0;s7:zuletztt11;s8:p1_bodent4;n1;s9:L460a47a0n2;s9:Le62350b7n3;s9:Le36d5f88n4;s9:Lc79735e5s11:p1_dreschert4;n1;s9:Ld82a4d1cn2;s9:L004ef259n3;s9:L8b07a088n4;s9:L61cdad21s13:p1_hackfruchtt2;n1;s9:L5195d877n2;s9:Ld4595ee0s12:p1_haeckslert4;n1;s9:L41a55d8cn2;s9:Lb209ac8bn3;s9:L81a34278n4;s9:L41a55d8cs8:p1_ladert4;n1;s9:L4861c045n2;s9:L10e20b79n3;s9:L9b44aad6n4;s9:L10ac5e62s9:p1_pfleget4;n1;s9:Lb2651ebcn2;s9:Lf24d4edbn3;s9:L69624bcfn4;s9:L1160dc0bs7:p1_saatt4;n1;s9:L293fb184n2;s9:Lbb5c0ca7n3;s9:Lb46703ecn4;s9:Ldafd01d2s12:p1_schleppert4;n1;s9:L1e162522n2;s9:L990b9f88n3;s9:Ledbfd735n4;s9:L0a63fe2fs8:p2_bodent4;n1;s9:L9afd32b8n2;s9:Lcbd13d57n3;s9:Lf1c12a9dn4;s9:L6e86655ds8:p2_erntet4;n1;s9:Lf28281c6n2;s9:L004ef259n3;s9:L20f7fb27n4;s9:Lf5909265s12:p2_schleppert3;n1;s9:La2caab7en2;s9:L64b06053n3;s9:Ldeb1f491]]
local orig = getXMLString
getXMLString = function(h, key) if h == -1 then return DATEN end return orig(h, key) end
local ok, err = pcall(HW.modules.pg.onLoad, -1, "x.pg", 1)
getXMLString = orig
T.ok(ok, "laedt ohne Fehler " .. tostring(err))
T.eq(PG.s.p3.cur, "SPINACH", "laufende Kultur des Jahres bleibt")
T.eq(PG.s.p3.gemeldet, PG.s.p3.jahr, "sie wird nicht noch einmal angekuendigt")
T.eq(PG.s.p3.drawn[1], "SPINACH", "schon gezogene Fruechte bleiben gemerkt")
T.ok(PG.s.farm[1] ~= nil and PG.s.farm[1].jahr ~= nil, "Hof-Zustand da")
T.ok(type(PG.s.diesel) == "table", "neue Dieselzaehlung beginnt leer")
T.ok(PG.s.zuletzt ~= nil and PG.s.zuletzt.p1_boden ~= nil, "alte Leihlisten-Verlaeufe bleiben lesbar")
local ok2 = pcall(function() Stub.nextMonth(); Stub.nextMonth() end)
T.ok(ok2 and not T.logHas(" wirft"), "Monatswechsel danach ohne Fehler")
