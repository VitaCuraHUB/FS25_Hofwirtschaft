# FS25_Hofwirtschaft

Wirtschaftspaket für Landwirtschafts-Simulator 25 auf Basis von FS25_RedTape und FS25_BankCredit.
**Im Aufbau – bisher nur das Kern-Gerüst, im Spiel ungetestet, nirgends eingespielt.**

- Bauplan: `C:\AlexGameserver\docs\HOFWIRTSCHAFT-BAUPLAN.md`
- Für Modul-Sitzungen: `MODULE-ANLEITUNG.md`
- Abweichungen vom Bauplan: `ABWEICHUNGEN.md`
- Vertrag: `scripts/core/HW.lua`

Bauen (Prüfungen, Offline-Tests, Zip nach `dist\`):

```powershell
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

Nur die Offline-Tests (Lua 5.1 über lupa, Umgebung `C:\GameServer\tools\venv-lua`):

```powershell
C:\GameServer\tools\venv-lua\Scripts\python.exe -I tests\run.py
```
