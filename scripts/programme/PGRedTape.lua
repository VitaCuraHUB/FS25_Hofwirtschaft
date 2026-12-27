-- FS25_Hofwirtschaft - Modul 2 Programme: Red Tapes Unterseiten "Foerderprogramme" (2) und "Zuschuesse" (6)
-- ausblenden, weil die Seite "Foerderung" beides zeigt. Nur Spieler-PC, nur zur Laufzeit; die Mod bleibt unveraendert.
-- Abschalten: Einstellung P1.rtSeitenAus = 0. Fehlt ein Haken oder unsere Seite, bleiben die Unterseiten sichtbar.
-- Die Reiterzahl bleibt 6, weil Red Tape Nummer = Seite rechnet; die beiden werden beim Blaettern uebersprungen.
-- NIE menu:updatePages() aufrufen (bei geschlossenem Menue blockiert das den Beitritt).
-- UNGETESTET im Spiel. Nur ASCII.

PG = PG or {}

PGRT = { VERSTECKT = { [2] = true, [6] = true }, ANZAHL = 6, installiert = false }

table.insert(PG.EINSTELLUNGEN, { "P1", "rtSeitenAus", 1, 0, 1 })

function PGRT.aus()
    return PGRT.installiert and HWFoerder ~= nil and HWFoerder.installed == true and HW.settings.get("P1", "rtSeitenAus") ~= 0
end

-- naechste sichtbare Unterseite von state aus, in der Richtung, aus der man kam (letzte = vorher gezeigte)
function PGRT.ziel(state, letzte)
    if not PGRT.VERSTECKT[state] then return state end
    local n, schritt = PGRT.ANZAHL, 1
    if letzte ~= nil and letzte % n == (state % n) + 1 then schritt = -1 end      -- von rechts her geblaettert
    local s = state
    for _ = 1, n do
        s = (s - 1 + schritt) % n + 1
        if not PGRT.VERSTECKT[s] then return s end
    end
    return state
end

-- vor updateContent: steht Red Tape auf einer ausgeblendeten Unterseite, weiterspringen
function PGRT.updateContent(orig, self, ...)
    if PGRT.aus() then
        pcall(function()
            local state = self.subCategoryPaging:getState()
            local neu = PGRT.ziel(state, self.hwpgLetzte)
            if neu ~= state then self.subCategoryPaging:setState(neu) end
            self.hwpgLetzte = neu
        end)
    end
    return orig(self, ...)
end

-- nach onFrameOpen: die beiden Reiter unsichtbar (Red Tape macht vorher alle sichtbar, abgeschaltet bleibt es so)
function PGRT.onFrameOpen(orig, self, ...)
    local res = orig(self, ...)
    if PGRT.aus() then
        pcall(function()
            for i in pairs(PGRT.VERSTECKT) do self.subCategoryTabs[i]:setVisible(false) end
            self.subCategoryBox:invalidateLayout()
            self.subCategoryPaging:setSize(self.subCategoryBox.maxFlowSize + 140 * g_pixelSizeScaledX)
        end)
    end
    return res
end

function PGRT.install()
    if g_dedicatedServer ~= nil then return false end
    local menu = HW.access.env(HW.access.RT, "MenuRedTape")
    if type(menu) ~= "table" or type(menu.onFrameOpen) ~= "function" or type(menu.updateContent) ~= "function" then
        HW.warnOnce("pgs:rtseiten", "Red-Tape-Seiten bleiben sichtbar: MenuRedTape.onFrameOpen/updateContent nicht gefunden")
        return false
    end
    local a = HW.hooks.wrap(menu, "updateContent", "pg", PGRT.updateContent, { label = "MenuRedTape.updateContent" })
    local b = HW.hooks.wrap(menu, "onFrameOpen", "pg", PGRT.onFrameOpen, { label = "MenuRedTape.onFrameOpen" })
    PGRT.installiert = a == true and b == true
    return PGRT.installiert
end
