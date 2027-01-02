# Offline-Tests: echtes Lua 5.1 (lupa) mit Attrappen des Spiels, von RedTape und von BankCredit.
# Aufruf:  C:\GameServer\tools\venv-lua\Scripts\python.exe -I tests\run.py [ordner] [-v]
#   ohne Ordner: alle Tests (tests\core und tests\<modul>);  mit Ordner: nur dieser (z. B. core, bank)
#   -v: Logzeilen der Mod mit ausgeben
# Jede Testdatei heisst test_*.lua und beginnt mit  reloadMod{ ... }  (frisches Spiel, frische Mod).
# Geladen werden der Kern und das Modul des Testordners (tests\core: nur der Kern); mehr mit mit = "rl,bank" oder alle = true.
# Module: eigene Attrappen in tests\<modul>\stubs.lua (werden nach tests\core\stubs.lua geladen).
import os, re, sys, glob
import importlib; lupa = importlib.import_module('lupa.' + os.environ.get('LUA', 'luajit21'))   # LUA=lua51: die langsame, strenge Maschine

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
verbose = "-v" in sys.argv
only = [a for a in sys.argv[1:] if not a.startswith("-")]
lua = lupa.LuaRuntime(unpack_returned_tuples=True)
g = lua.globals()
log = []

def lua_print(*a):
    line = " ".join(str(x) for x in a)
    log.append(line)
    if verbose or line.startswith("TEST") or line.startswith("  FEHLER"):
        print(line)

g.realPrintFn = lua_print
loader = lua.execute("return function(src, name) local f, err = loadstring(src, name) if not f then error(err, 0) end return f() end")

def run_file(path):
    with open(path, encoding="utf-8") as f:
        src = f.read()
    return loader(src, "@" + os.path.relpath(path, root).replace(os.sep, "/"))

g.loadFileFn = run_file

import xml.etree.ElementTree as ET

# echte Spiel-XML-Datei (z. B. ein alter Spielstand) als flache Schluessel-Tabelle der XML-Attrappe:
# "wurzel.kind(1)#attr" -> Wert; das erste Element einer Reihe steht ohne "(0)"
def read_xml_flat(path):
    data = {}
    def walk(el, key):
        for k, v in el.attrib.items():
            data[key + "#" + k] = v
        if el.text is not None and el.text.strip() != "":
            data[key] = el.text.strip()
        elif not el.attrib:
            data[key] = True
        count = {}
        for child in el:
            i = count.get(child.tag, 0)
            count[child.tag] = i + 1
            walk(child, key + "." + child.tag + ("" if i == 0 else "(%d)" % i))
    with open(path, encoding="utf-8-sig") as f:
        root_el = ET.fromstring(f.read().split("?>", 1)[1])
    walk(root_el, root_el.tag)
    data[root_el.tag] = True
    return lua.table_from(data)

g.readXmlFlat = read_xml_flat
g.MOD_ROOT = root.replace(os.sep, "/") + "/"
g.IDS_ERWARTET = open(os.path.join(root, "tests", "ids-erwartet.txt"), encoding="ascii").read()
mod_desc = open(os.path.join(root, "modDesc.xml"), encoding="utf-8").read()
sources = re.findall(r'<sourceFile filename="([^"]+)"', mod_desc)
MOD_PARTS = re.search(r"<version>([0-9.]+)</version>", mod_desc).group(1).split(".")
g.MOD_VERSION = re.search(r"<version>([0-9.]+)</version>", mod_desc).group(1)

MODUL_ORDNER = {"richtlinien": "rl", "programme": "pg", "amt": "amt", "bank": "bank", "betrieb": "btr", "brett": "brett", "jahr": "jahr"}
current_dir = ["core"]

def reload_mod(opts=None):
    del log[:]
    g.STUB_OPTS = opts if opts is not None else lua.table()
    run_file(os.path.join(root, "tests", "core", "stubs.lua"))
    o = g.STUB_OPTS
    wanted_stubs = {current_dir[0]} | set(str(o["mit"] or "").replace(" ", "").split(","))
    for extra in sorted(glob.glob(os.path.join(root, "tests", "*", "stubs.lua"))):
        name = os.path.basename(os.path.dirname(extra))
        if name != "core" and (o["alle"] or name in wanted_stubs):
            run_file(extra)          # Attrappen eines Moduls nur fuer seine eigenen Tests (oder mit=/alle=)
    # deutsche Texte der Mod (aus den Teilen, wie build.ps1 sie zusammenfuegt)
    texts = lua.table()
    for part in sorted(glob.glob(os.path.join(root, "l10n", "parts", "*_de.xml"))):
        for name, text in re.findall(r'<text name="([^"]+)" text="([^"]*)"', open(part, encoding="utf-8").read()):
            texts[name] = text.replace("&quot;", '"').replace("&#10;", "\n").replace("&amp;", "&")
    g.g_i18n.texts["FS25_Hofwirtschaft"] = texts
    rt = o["rt"] is None or o["rt"]
    bc = o["bc"] is None or o["bc"]
    rt_first = bool(o["rtFirst"])
    if bc:
        g.Stub.loadBC()          # alphabetisch: FS25_BankCredit < FS25_Hofwirtschaft < FS25_RedTape
    if rt and rt_first:
        g.Stub.loadRT()
    if o["beforeMod"] is not None:
        o["beforeMod"]()
    for src in sources:
        if "/core/" not in src:
            # Jeder Testordner laedt nur den Kern und SEIN Modul. Weitere Module: reloadMod{ mit = "rl,bank" },
            # alle: reloadMod{ alle = true }. So stoeren sich Module in ihren Tests nicht gegenseitig.
            kuerzel = MODUL_ORDNER.get(src.split("/")[1], "")
            wanted = {current_dir[0]} | set(str(o["mit"] or "").replace(" ", "").split(","))
            if o["skipModules"] or not (o["alle"] or kuerzel in wanted):
                continue
        if src.endswith("HWProbeModul.lua") and not o["probeModul"]:
            continue             # Tests melden meist ihr eigenes Probe-Modul an (Stub.probeModule)
        run_file(os.path.join(root, src.replace("/", os.sep)))
        if src.endswith("scripts/core/HW.lua"):
            # Testversion ausdruecklich (nicht aus der Nummer), damit die Tests auch bei 1.0.0 gelten:
            # reloadMod{ testVersion = false } prueft die fertige Version.
            if o["testVersion"] is not None:
                g.HW.TEST = bool(o["testVersion"])
            elif int(MOD_PARTS[2]) < 90:
                g.HW.TEST = True
        if src.endswith("HWConsole.lua") and o["afterCore"] is not None:
            o["afterCore"]()     # Stelle, an der Module sich anmelden (vor HWMain)
    if rt and not rt_first:
        g.Stub.loadRT()
    # Bausteine, die mit "aus" starten (z. B. V3), fuer einen Test einschalten: reloadMod{ bausteineAn = "V3" }
    for b in str(o["bausteineAn"] or "").replace(" ", "").split(","):
        if b:
            g.HW.settings.on[b] = True
    return g.HW

g.reloadMod = reload_mod
g.modLog = lambda: "\n".join(log)
run_file(os.path.join(root, "tests", "core", "testlib.lua"))

files = []
for d in sorted(glob.glob(os.path.join(root, "tests", "*"))):
    if os.path.isdir(d) and (not only or os.path.basename(d) in only):
        files += sorted(glob.glob(os.path.join(d, "test_*.lua")))
# -nur=95,96: nur Testdateien, deren Name das enthaelt (so lassen sich die Dateien nebeneinander starten)
nur = [x for a in sys.argv[1:] if a.startswith("-nur=") for x in a[5:].split(",") if x]
if nur:
    files = [f for f in files if any(x in os.path.basename(f) for x in nur)]
for f in files:
    current_dir[0] = os.path.basename(os.path.dirname(f))
    g.T.file(os.path.relpath(f, root).replace(os.sep, "/"))
    try:
        run_file(f)
    except Exception as e:
        g.T.crash(str(e))
ok, fails = g.T.summary()
print("Ergebnis: %d ok, %d Fehler (%d Testdateien)" % (ok, fails, len(files)))
sys.exit(1 if fails or not files else 0)
