-- Einstellungen: Datei nur auf dem Server, automatische Ergaenzung, kaputte Datei, hwSet, Einfuehrungsphase, Versionsliste
local P
local FILE = "profile/modSettings/FS25_Hofwirtschaft/hofwirtschaft.xml"
local function setup(o)
    o = o or {}
    o.afterCore = function() P = Stub.probeModule(o.extra); HW.registerModule(P) end
    reloadMod(o)
end
local function findKey(data, baustein, name)
    for key, v in pairs(data) do
        if v == name and string.find(key, "#name", 1, true) then
            local base = string.sub(key, 1, #key - 5)
            if data[base .. "#baustein"] == baustein then return data[base .. "#wert"] end
        end
    end
end

setup()
Stub.start()
T.eq(type(VFS[FILE]), "table", "Einstellungsdatei wird beim ersten Start angelegt")
T.eq(HW.settings.get("K0", "betrag"), 100, "Vorgabe des Moduls")
T.eq(HW.settings.get("core", "bussgeldMax"), 5000, "Leitplanke als Einstellung")
T.eq(HW.settings.get("K0", "gibtsnicht"), nil, "unbekannte Einstellung: nil")
T.eq(findKey(VFS[FILE], "K0", "betrag"), 100, "angemeldete Einstellung steht in der Datei")
T.ok(HW.settings.isOn("K0"), "Baustein ist an")
T.ok(HW.settings.isReleased("FS25_RedTape", "1.0.3.0"), "getestete RT-Version steht in der Liste")
T.ok(HW.access.usable("FS25_BankCredit"), "BC nutzbar")

-- Datei von Hand aendern: wirkt nach spaetestens 60 s, Werte werden auf min/max begrenzt
local data = VFS[FILE]
for key, v in pairs(data) do
    if v == "betrag" and string.find(key, "#name", 1, true) then data[string.sub(key, 1, #key - 5) .. "#wert"] = 5000 end
end
local rev = HW.settings.revision
Stub.update(59000)
T.eq(HW.settings.get("K0", "betrag"), 100, "vor Ablauf der 60 s noch der alte Wert")
Stub.update(1500)
T.eq(HW.settings.get("K0", "betrag"), 1000, "neuer Wert, auf max begrenzt")
T.eq(HW.settings.revision, rev + 1, "Revision zaehlt hoch")
Stub.update(60000)
T.eq(HW.settings.revision, rev + 1, "unveraenderte Datei: keine neue Revision")

-- kaputte Datei: letzte gueltige Werte bleiben, Datei wird nicht ueberschrieben
VFS[FILE] = "KAPUTT"
Stub.update(60000)
T.eq(HW.settings.get("K0", "betrag"), 1000, "kaputte Datei: letzter gueltiger Wert bleibt")
T.eq(VFS[FILE], "KAPUTT", "kaputte Datei bleibt liegen (Alex kann sie reparieren)")
T.eq(HW.state(), "normal", "kaputte Einstellungsdatei aendert den Betriebszustand nicht")

-- neue Felder werden in einer vorhandenen Datei ergaenzt
setup()
Stub.start()
local old = {}
for key, v in pairs(VFS[FILE]) do old[key] = v end
setup({ keepFiles = true, extra = { settings = { { "K0", "betrag", 100, 0, 1000 }, { "K0", "neu", 7, 0, 10 } } } })
Stub.start()
T.eq(findKey(VFS[FILE], "K0", "neu"), 7, "neues Feld automatisch ergaenzt")
T.eq(findKey(VFS[FILE], "K0", "betrag"), 100, "vorhandene Werte bleiben")

-- hwSet: nur Admin, wirkt sofort, steht in der Datei
local admin, user = Stub.newConnection(1, true), Stub.newConnection(2, false)
HW.net.runAction("core", "set", { "K0", "aus" }, 2, false, user)
T.ok(HW.settings.isOn("K0"), "hwSet ohne Admin-Recht wirkt nicht")
T.eq(HW.codec.decode(user.sent[#user.sent].event.argText)[1], "Nur fuer Admins.", "Antwort an den Nicht-Admin")
HW.net.runAction("core", "set", { "K0", "aus" }, 1, true, admin)
T.ok(not HW.settings.isOn("K0"), "hwSet aus wirkt")
local okFile = false
for key, v in pairs(VFS[FILE]) do
    if v == "K0" and string.find(key, "bausteine", 1, true) then okFile = VFS[FILE][string.sub(key, 1, #key - 5) .. "#an"] == false end
end
T.ok(okFile, "hwSet steht in der Datei")
HW.net.runAction("core", "set", { "XX", "aus" }, 1, true, admin)
T.eq(HW.codec.decode(admin.sent[#admin.sent].event.argText)[1], "Unbekannter Baustein: XX", "unbekannter Baustein")
P.selfTest = function(ctx) return true, "alles da" end
HW.net.runAction("core", "test", { "probe", "selbst" }, 1, true, admin)
T.eq(HW.codec.decode(admin.sent[#admin.sent].event.argText)[1], "Selbsttest probe: ok alles da", "hwTest <modul> selbst ruft selfTest")
HW.net.runAction("core", "test", { "probe", "schaden" }, 1, true, admin)
T.eq(P.action.name, "test", "hwTest <modul> <fall> geht als Aktion test ans Modul"); T.eq(P.action.args[1], "schaden", "mit dem Fall")
HW.net.runAction("core", "status", {}, 1, true, admin)
T.ok(T.logHas("Modul probe: an [K0=aus]"), "hwStatus zeigt den Baustein")

-- Einfuehrungsphase: 3 Monate nach dem ersten Laden nur Hinweise; nach aus/an beginnt sie neu
setup()
Stub.start()
T.ok(HW.intro("K0"), "Monat 0: Einfuehrung")
T.eq(HW.settings.introEnd("K0"), 6, "voll gueltig ab Monat 6 (Start 3 + 3)")
Stub.nextMonth(2)
T.ok(HW.intro("K0"), "Monat 5: noch Einfuehrung")
Stub.nextMonth()
T.ok(not HW.intro("K0"), "Monat 6: Einfuehrung vorbei")
HW.settings.setOn("K0", false)
HW.settings.setOn("K0", true)
T.ok(HW.intro("K0"), "nach aus und wieder an: Einfuehrung beginnt neu")
T.eq(HW.settings.introEnd("K0"), 9, "neues Ende der Einfuehrung")
T.ok(HW.intro("UNBEKANNT"), "unbekannter Baustein: vorsichtshalber Einfuehrung")

-- Version aus der Liste nehmen: fachlich aus, Schutzschicht bleibt; Liste steht in der Datei, nicht im Code
setup({ extra = { needs = { bankCredit = true } }, bcVersion = "1.2.0.0" })
Stub.start()
T.eq(HW.moduleStatus.probe, "aus: Version von BankCredit nicht freigegeben", "neue BC-Version: Modul aus")
T.eq(HW.access.status("FS25_BankCredit"), "aus: Version nicht freigegeben (1.2.0.0)", "Statustext")
T.ok(HW.rt.installed, "Schutzschicht fuer RT davon unberuehrt")
for key, v in pairs(VFS[FILE]) do
    if v == "FS25_BankCredit" then VFS[FILE][string.sub(key, 1, #key - 5) .. "#versionen"] = "1.1.0.1,1.2.0.0" end
end
Stub.update(60000)
T.eq(HW.moduleStatus.probe, "aus: Neustart noetig", "Freigabe waehrend der Sitzung: wirkt erst nach Neustart")
setup({ keepFiles = true, extra = { needs = { bankCredit = true } }, bcVersion = "1.2.0.0" })
Stub.start()
T.eq(HW.moduleStatus.probe, "an", "nach Neustart mit freigegebener Version: an")

-- Client liest keine lokale Datei
setup({ server = false })
VFS = {}
Stub.start()
Stub.update(120000)
T.eq(VFS[FILE], nil, "Client legt keine Einstellungsdatei an")
T.eq(VFS["save/savegame9/hofwirtschaft.xml"], nil, "Client schreibt keinen Spielstand")

-- 0.3.93: Statustext auf dem Spieler-PC (die Freigabeliste kennt nur der Server)
setup({ server = false })
T.ok(string.find(HW.access.status("FS25_BankCredit"), "Freigabe meldet der Server", 1, true) ~= nil, "Client vor dem Abgleich: kein 'nicht freigegeben'")
HW.settings.clientUsable = { FS25_BankCredit = true, FS25_RedTape = false }
T.ok(string.find(HW.access.status("FS25_BankCredit"), "vom Server freigegeben", 1, true) ~= nil, "Client nach dem Abgleich: an")
T.ok(string.find(HW.access.status("FS25_RedTape"), "auf dem Server nicht freigegeben", 1, true) ~= nil, "Client nach dem Abgleich: aus")
