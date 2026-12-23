-- Das Spiel speichert in einen neuen Ordner, der den Spielstand ersetzt: auch wenn wir nicht schreiben,
-- muss die alte hofwirtschaft.xml darin liegen.
local ALT, NEU = "save/savegame9/hofwirtschaft.xml", "save/temp/hofwirtschaft.xml"
function copyFile(a, b) VFS[b] = VFS[a] end
local P
local function setup(o)
    o = o or {}
    o.afterCore = function()
        P = Stub.probeModule()
        HW.registerModule(P)
    end
    reloadMod(o)
end
local function speichern()
    local info = g_currentMission.missionInfo
    local dir = info.savegameDirectory
    info.savegameDirectory = "save/temp"
    Stub.save()
    info.savegameDirectory = dir
end

setup(); Stub.start(); Stub.save()
T.eq(type(VFS[ALT]), "table", "erste Datei")

-- unlesbar
setup({ keepFiles = true }); VFS[ALT] = "KAPUTT"; Stub.start()
speichern()
T.eq(VFS[NEU], "KAPUTT", "unlesbare Datei wandert mit")

-- ein Modul kann nicht speichern
VFS[NEU] = nil
setup({ keepFiles = true }); VFS[ALT] = nil; Stub.start(); Stub.save()
local gut = VFS[ALT]
HW.modules.probe.onSave = function() error("kaputt") end
speichern()
T.eq(VFS[NEU], gut, "Modulfehler: der letzte gute Stand wandert mit")
