# Lauf T1: Kern + Probe-Modul (Testversion 0.1.90)

Zip: `dist\FS25_Hofwirtschaft.zip` (nach `tools\build.ps1`). **Im Spiel ungetestet.** Nur auf einer
Spielstand-Kopie, nie auf Alex' Welt. Server und Client brauchen dieselbe Datei (E-032). Die Probe-Mod
`FS25_HWProbe` vorher wieder herausnehmen (beide hängen an denselben Stellen; der Lauf soll den Kern allein zeigen).

Die Testversion enthält keine Fachmodule. Das Probe-Modul bucht je Monat und Hof **-100 Euro**
(Fahrzeug-Betriebskosten) und **+40 Euro** (eigene Zeile „Probe-Gutschrift") – nur auf der Kopie.

## Ablauf

1. Testpaket = Paket 6 + `FS25_Hofwirtschaft` auf einer Kopie der Welt. Server starten, Log ansehen:
   `[Hofwirtschaft][core] Hofwirtschaft 0.1.90 geladen (Server), Module: 1, RedTape: an (1.0.3.0 …), BankCredit: an (1.1.0.1 …)`,
   `Schutzschicht aktiv: 5 Richtlinien-IDs, 64 Programm-IDs eingetragen (Server)`, `MoneyType registriert: hwProbeGutschrift id=…`,
   `Start abgeschlossen, Zustand: normal`. Keine Zeile mit `LUA`/`Error` von Hofwirtschaft.
2. Alex verbindet sich. Im Spielmenü gibt es die Seite **Hofwirtschaft** (letzter Reiter).
   - Knopfleiste unten: „Ausführen", „Nächster Reiter", „Aktualisieren".
   - Reiter Übersicht zeigt „Probe-Modul (nur Testversion)" mit Zählern.
   - „Nächster Reiter" bis **Verwaltung (nur Admin)** (Alex muss als Admin angemeldet sein).
3. Verwaltung: Zeile „Status abrufen" markieren → Ausführen → unten erscheint „Antwort des Servers".
   Dann „Selbsttest probe" → erwartet „Selbsttest probe: ok alles da".
4. „Zeitraffer bis zum nächsten Monatswechsel" → Ausführen. Die Zeit läuft schnell bis zum Monatswechsel und
   fällt dann auf das alte Tempo zurück (sonst „Zeitraffer stoppen"). Erwartet beim Monatswechsel:
   **eine** Einblendung „Monatsabrechnung: -60 € (2 Posten) …", Kontostand −60, auf der Finanzseite eine Zeile
   „Probe-Gutschrift". Zweimal machen (zwei Monate).
5. Ein billiges Gerät kaufen und wieder verkaufen → Übersicht zeigt „1 gekauft, 1 verkauft".
   Einen Kauf versuchen, den ServerRules sperrt → Zähler bleibt.
6. Verwaltung → „K0 (probe)" → Ausführen (schaltet aus). Monatswechsel: keine Probe-Buchung. Wieder einschalten.
7. Speichern. **Trennen und neu verbinden ohne Spielneustart.** Monatswechsel → wieder genau −100 und +40.
8. Server neu starten (mit Spielstand), verbinden, Monatswechsel → Zähler laufen weiter, kein Doppel-Lauf.
9. RedTape-Menü öffnen: Unter den Richtlinien steht „Probe-Richtlinie (Hofwirtschaft)" mit Bericht; unter den
   Programmen kann „Probe-Programm (Hofwirtschaft)" angeboten werden. Steuerseite: Probe-Kosten als Ausgabe.
10. Am Ende (nur wenn T5 gleich mit geprüft werden soll): Verwaltung → „Abbau" → Rückfrage Ja → speichern →
    trennen. Dann `tools\pruef-abbau.ps1 -Spielstand <Ordner>` → „ABBAU OK".

## Was im Server-Log stehen soll (nach `[Hofwirtschaft]` filtern)

| Zeile | Bedeutung |
|---|---|
| `[probe] onMonth N: Hof 1 gebucht -100 (Lauf k)` | genau **eine** je Monat und Hof; `k` zählt lückenlos hoch |
| `[probe] onBankMonth N: Hof 1 gebucht 40 (Lauf k)` | ebenso |
| `[probe] Kauf gemeldet: Hof 1, Preis …` / `Verkauf gemeldet: Hof 1, Erloes …` | Andockstellen stimmen |
| `Zeitraffer an (Tempo 6000, vorher …)` / `Zeitraffer aus (Monatswechsel erreicht) …` | Zeitraffer |
| keine Zeile `WARNUNG …` | jede Warnung ist ein Befund – bitte ganz melden |
| keine Zeile `Warning: Uncategorised tax line item statistic 'hwProbeGutschrift'` (von RedTape) | Steuer-Einordnung greift |

Client-Log: `Menueseite Hofwirtschaft eingehaengt` oder `WARNUNG Menueseite nicht eingehaengt, Schritt '…'`.

## Wahrscheinlichste Stolperstellen (ehrlich)

- Die Liste der Menüseite (eigene GUI-Profile, `SmoothList`) – noch nie im Spiel gelaufen.
- `g_currentMission:setTimeScale(6000)` – Name und höchstes Tempo ungeprüft; bei Fehler kommt die Antwort
  „Zeitraffer nicht moeglich: …".
- Admin-Erkennung auf dem Client (`g_currentMission.isMasterUser`) und auf dem Server
  (`userManager:getUserByConnection(...):getIsMasterUser()`).
- `g_currentMission:addMoney(betrag, farmId, moneyType, true, false)` als Buchungsweg.
- Speicher-Haken `FSCareerMissionInfo.saveToXMLFile`: Nach dem Speichern muss im Spielstandordner
  `hofwirtschaft.xml` liegen.
