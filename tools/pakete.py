"""Erzeugt scripts/bank/BankPakete.lua aus tools/pakete.json (alle Zahlen der Startpakete).

Aufruf:  python -I tools/pakete.py [Quelle.json]     (mit Quelle: wird zuerst nach tools/pakete.json kopiert)
         python -I tools/pakete.py --pruefen         (Fehler, wenn BankPakete.lua nicht zur JSON passt)
"""
import json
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
    alter = k.get("mindestalterMonate") if k["art"] == "tiere" else None
    if alter:
        alter = {a: m for a, m in alter.items() if a in (k.get("tier") or [])}
    return {"id": k["art"], "wert": k["wert"], "allein": k.get("wertAllein"), "tier": k.get("tier"), "quelle": k.get("quelle"),
            "alter": alter, "ohne": "GOAT" if k.get("ohneRassen") == "Ziegen" else None,
            "mindestpreis": k.get("mindestpreisJeStall")}


def etappe(e, k):
    frist = e.get("nachfrist")
    folgen = e.get("folgen", {})
    out = {"id": e["id"], "nach": e["nachMonaten"], "k": k}
    if frist:
        out["nachfrist"] = {"monate": frist["monate"], "ab": frist["abProzent"],
                            "faktor": frist.get("einnahmenFehlbetragFaktor")}
    for name in ("geschafft", "geschafftNachFrist", "verfehlt", "unter50"):
        if folgen.get(name):
            out[name] = folgen[name]
    return out


def versprechen(p):
    """Waehlbare Versprechen (n aus m) und die Pflichtversprechen je Schwerpunkt.

    Steht im Paket "versprechen" = {"waehle": n, "liste": [...], "pflicht": [...]}, gilt das (ein Eintrag der
    Liste darf "schwerpunkte": [...] tragen). Sonst vorlaeufig aus den Stichtags-Zielen abgeleitet: die
    Einnahmen sind Pflicht, dazu ein Besitzziel nach Wahl aus allen Besitzzielen des Pakets.
    """
    if "versprechen" in p:
        v = p["versprechen"]
        liste = [dict(kriterium(k), sp=k.get("schwerpunkte")) for k in v["liste"]]
        pflicht = [kriterium(k) for k in v.get("pflicht", [])]
        je = {s["id"]: [kriterium(k) for e in s["etappen"] if e["id"] == "stichtag" for k in e["kriterien"]]
              for s in p["schwerpunkte"]}
        return v["waehle"], liste, pflicht and {s["id"]: pflicht for s in p["schwerpunkte"]} or je
    liste, gesehen, pflicht = [], set(), {}
    for s in p["schwerpunkte"]:
        ziel = next(e for e in s["etappen"] if e["id"] == "stichtag")
        pflicht[s["id"]] = [kriterium(k) for k in ziel["kriterien"] if k["art"] == "einnahmen"]
        for k in ziel["kriterien"]:
            name = (k["art"], tuple(k.get("tier") or ()))
            if k["art"] != "einnahmen" and name not in gesehen:
                gesehen.add(name)
                liste.append(kriterium(k))
    return 1, liste, pflicht


def paket(p):
    sps = p["schwerpunkte"]
    ids = [s["id"] for s in sps]
    waehle, liste, pflicht = versprechen(p)
    etappen = {}
    for s in sps:
        # ausgezahlt wird immer alles sofort: Startnachweise entfallen
        etappen[s["id"]] = [etappe(e, pflicht[s["id"]] if e["id"] == "stichtag" else [kriterium(k) for k in e["kriterien"]])
                            for e in s["etappen"] if e["id"] != "startnachweis"]
    return {
        "id": p["id"], "betrag": p["betrag"], "zins": p["zinsAufschlag"],
        "pause": p["pauseMonate"], "laufzeit": p["laufzeitMonate"], "frist": p["fristMonate"],
        "geschenk": p["geschenk"], "gebuehrHalb": p["ausstiegsGebuehr"]["bisHalbzeit"],
        # "wieStrafe" = nach der Halbzeit die volle Strafe (die Mechanik rechnet sie aus den Folgen)
        "gebuehrSpaet": None if p["ausstiegsGebuehr"]["danach"] == "wieStrafe" else p["ausstiegsGebuehr"]["danach"],
        "frei": p.get("freigegeben", p["id"] != "gross"),
        # "wie verfehlt" = wer vorher ganz zurueckzahlt, bekommt alle Folgen statt einer Gebuehr
        "vorzeitig": "verfehlt" if p.get("vorzeitigRaus") == "wie verfehlt" else None,
        "schwerpunkte": None if ids == ["alle"] else ids,
        "waehle": waehle, "liste": liste,
        "etappen": etappen,
    }


def regeln(d):
    r, s, i = d["regeln"], d["standard"], d.get("insolvenz", {})
    oder = {x["art"]: x for x in s["wahlEntwederOder"]}
    return {
        "fenster": r["wahlfensterAktiveMonate"], "messMonate": r["besitzMessung"]["monate"],
        "einnahmenMonate": r["einnahmenFensterAktiveMonate"],
        "standardMaschinen": oder["fahrzeugfinanzierung"]["hoechstens"], "standardDarlehen": oder["hofdarlehen"]["betrag"],
        "pfandAnrechnung": d["pfand"]["anrechnungProzent"], "neuanfangGeld": d["neuanfang"]["startgeld"],
        "neuanfangAkte": d["neuanfang"]["akteMonate"], "hoechstFaktor": 2,
        # Insolvenzverfahren (Vorgabe Alex 24.12.2026), solange die Daten nichts anderes sagen
        "insolvenzMonate": i.get("monate", 36),
        "insolvenzAnteil": i.get("anteil", 50),
        "insolvenzJahr": i.get("jahresFreibetrag", 96000),
    }


GESICHTER = ["acker", "lohn", "milch", "fabrik", "vieh", "molkerei"]


def mutkarten(d):
    m = d["mutkarten"]
    out = []
    for k in m["karten"]:
        out.append({"id": k["id"], "klein": k["klein"], "mittel": k["mittel"], "gross": k["gross"],
                    "verpasst": k.get("verpasstHoechstens"), "alter": k.get("mindestalterMonate"), "liter": k.get("literJeFrucht")})
    return {"raten": m["raten"], "belohnung": m["belohnung"], "strafe": m["strafe"], "karten": out}


def erzeugen():
    d = json.loads(QUELLE.read_text(encoding="utf-8"))
    teile = [KOPF, "local B = HWBank\n", "B.GRUENDER_REGELN = " + lua(regeln(d)) + "\n",
             "B.PAKETE = " + lua([paket(p) for p in d["pakete"]]) + "\n",
             "-- Reihenfolge im Fenster \"Wer bist du?\"\nB.GESICHTER = " + lua(GESICHTER) + "\n",
             "B.MUTKARTEN = " + lua(mutkarten(d)) + "\n"]
    return "\n".join(teile)


def main(args):
    if args and args[0] == "--pruefen":
        if ZIEL.read_text(encoding="utf-8") != erzeugen():
            print("BankPakete.lua passt nicht zu tools/pakete.json - bitte tools/pakete.py laufen lassen")
            return 1
        return 0
    if args:
        # eine neue Datei ohne Mutkarten behaelt die bisherigen
        neu = json.loads(Path(args[0]).read_text(encoding="utf-8"))
        if "mutkarten" not in neu and QUELLE.exists():
            neu["mutkarten"] = json.loads(QUELLE.read_text(encoding="utf-8")).get("mutkarten")
        QUELLE.write_text(json.dumps(neu, ensure_ascii=False, indent=1) + "\n", encoding="utf-8", newline="\n")
    ZIEL.write_text(erzeugen(), encoding="utf-8", newline="\r\n")
    print("geschrieben:", ZIEL)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
