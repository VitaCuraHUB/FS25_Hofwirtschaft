"""Erzeugt scripts/bank/BankPakete.lua aus tools/pakete.json (alle Zahlen der Startpakete).

Aufruf:  python -I tools/pakete.py [Quelle.json]     (mit Quelle: wird zuerst nach tools/pakete.json kopiert)
         python -I tools/pakete.py --pruefen         (Fehler, wenn BankPakete.lua nicht zur JSON passt)
"""
import json
import shutil
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
QUELLE = ROOT / "tools" / "pakete.json"
ZIEL = ROOT / "scripts" / "bank" / "BankPakete.lua"

KOPF = """-- FS25_Hofwirtschaft - Bank: die Startpakete als reine Daten (Mechanik: BankDarlehen.lua und Nachbarn).
-- ERZEUGT von tools/pakete.py aus tools/pakete.json - hier nichts von Hand aendern.
-- Geld in Euro vor Preisniveau, Monate = aktive Monate. Kriterium: allein = Zahl fuer einen Spieler allein.
-- Paket ohne frei = true ist noch nicht freigegeben (Fenster: "kommt spaeter"; Schalter bon_grAlle fuer Tests).
"""


def lua(wert, tiefe=0):
    if isinstance(wert, bool):
        return "true" if wert else "false"
    if isinstance(wert, (int, float)):
        return str(int(wert)) if float(wert).is_integer() else repr(float(wert))
    if isinstance(wert, str):
        assert wert.isascii() and '"' not in wert and "\\" not in wert, wert
        return f'"{wert}"'
    if isinstance(wert, list):
        teile = [lua(x, tiefe + 1) for x in wert]
        auf, zu = "{", "}"
    else:
        teile = [f"{k} = {lua(v, tiefe + 1)}" for k, v in wert.items() if v is not None]
        auf, zu = "{", "}"
    if not teile:
        return "{}"
    eine = auf + " " + ", ".join(teile) + " " + zu
    if "\n" not in eine and len(eine) + 4 * tiefe <= 116:
        return eine
    ein = "    " * (tiefe + 1)
    return auf + "\n" + "".join(f"{ein}{t},\n" for t in teile) + "    " * tiefe + zu


def kriterium(k):
    return {"id": k["art"], "wert": k["wert"], "allein": k.get("wertAllein"), "tier": k.get("tier"), "quelle": k.get("quelle")}


def etappe(e):
    frist = e.get("nachfrist")
    folgen = e.get("folgen", {})
    out = {"id": e["id"], "nach": e["nachMonaten"], "frueh": e.get("frueh", False), "auszahlung": e.get("auszahlung", 0),
           "k": [kriterium(k) for k in e["kriterien"]]}
    if frist:
        out["nachfrist"] = {"monate": frist["monate"], "ab": frist["abProzent"]}
    for name in ("geschafft", "geschafftNachFrist", "verfehlt", "unter50"):
        if folgen.get(name):
            out[name] = folgen[name]
    return out


def paket(p):
    sps = p["schwerpunkte"]
    ids = [s["id"] for s in sps]
    return {
        "id": p["id"], "betrag": p["betrag"], "sofort": p["sofortProzent"], "zins": p["zinsAufschlag"],
        "pause": p["pauseMonate"], "laufzeit": p["laufzeitMonate"], "frist": p["fristMonate"],
        "geschenk": p["geschenk"], "gebuehrHalb": p["ausstiegsGebuehr"]["bisHalbzeit"],
        # "wieStrafe" = nach der Halbzeit die volle Strafe (die Mechanik rechnet sie aus den Folgen)
        "gebuehrSpaet": None if p["ausstiegsGebuehr"]["danach"] == "wieStrafe" else p["ausstiegsGebuehr"]["danach"],
        "frei": p.get("freigegeben", p["id"] != "gross"),
        "schwerpunkte": None if ids == ["alle"] else ids,
        "etappen": {s["id"]: [etappe(e) for e in s["etappen"]] for s in sps},
    }


def regeln(d):
    r, s = d["regeln"], d["standard"]
    oder = {x["art"]: x for x in s["wahlEntwederOder"]}
    return {
        "fenster": r["wahlfensterAktiveMonate"], "messMonate": r["besitzMessung"]["monate"],
        "einnahmenMonate": r["einnahmenFensterAktiveMonate"],
        "standardMaschinen": oder["fahrzeugfinanzierung"]["hoechstens"], "standardDarlehen": oder["hofdarlehen"]["betrag"],
        "pfandAnrechnung": d["pfand"]["anrechnungProzent"], "neuanfangGeld": d["neuanfang"]["startgeld"],
        "neuanfangAkte": d["neuanfang"]["akteMonate"], "hoechstFaktor": 2,
    }


def erzeugen():
    d = json.loads(QUELLE.read_text(encoding="utf-8"))
    teile = [KOPF, "local B = HWBank\n", "B.GRUENDER_REGELN = " + lua(regeln(d)) + "\n",
             "B.PAKETE = " + lua([paket(p) for p in d["pakete"]]) + "\n"]
    return "\n".join(teile)


def main(args):
    if args and args[0] == "--pruefen":
        if ZIEL.read_text(encoding="utf-8") != erzeugen():
            print("BankPakete.lua passt nicht zu tools/pakete.json - bitte tools/pakete.py laufen lassen")
            return 1
        return 0
    if args:
        shutil.copyfile(args[0], QUELLE)
    ZIEL.write_text(erzeugen(), encoding="utf-8", newline="\r\n")
    print("geschrieben:", ZIEL)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
