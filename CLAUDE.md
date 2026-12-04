# AsynkRPG – Kurzuebergabe

Asynchrones Hex-RPG (Hotseat, LAN, spaeter Drive-Sync), Godot 4.7.2, Ziel u. a. Android.
Godot-Projekt: `asynk-rpg/`. `godot` = `G:\A_Synk_1\godot-console.cmd`. Skills: godot-test, godot-export.

## Wo was steht
- `asynk-rpg/scripts/core/game_rules.gd` Spielregeln · `scripts/net/net.gd` LAN · `scripts/ui/` HUD/Menues
- Docs nur bei Bedarf: `docs/ROADMAP.md` (Ueberblick) · `docs/roadmap-status.md` (aktueller Stand)
  · `docs/TODO.md` (Todos/Tagesplan) · `docs/VORSCHLAEGE.md` (offene Entscheidungen) · `docs/drive.md` (Drive-Spiel, Einrichtung) · `docs/drive-poc.md` (Drive-Recherche) · `docs/roadmap-plan.md` (lang, alt)
- **Nicht lesen:** `asynk-rpg/scenes/node_2d.tscn` (480 KB Tilemap) – hoechstens greppen.
  `tests/test_rules.gd` (75 KB) und `scripts/core/game_rules.gd` (50 KB): nur gezielt per Grep + Read mit offset.

## Tests (Ausgabe mit `| tail -30` kuerzen)
- `godot --headless --path asynk-rpg -s res://tests/test_rules.gd`
- `godot --headless --path asynk-rpg res://tests/test_hotseat.tscn` (ebenso test_menu, test_ui_fit = jede Oberflaeche bei kleinem Bildschirm)
- Drive (2 Prozesse, lokaler Ordner): `asynk-rpg/tests/run_drive_test.sh`, Google-Pfad gegen Nachbau: `run_drive_google_test.sh` (GODOT=... setzen), echtes Google: `tests/drive_smoke.gd`, dann `ASYNK_DRIVE_REAL=1 run_drive_test.sh`
- LAN: `asynk-rpg/tests/run_lan_test.sh`, `run_lan_resume_test.sh`, `run_lan_team_test.sh`
  (laeuft das Spiel nebenher: `ASYNK_PORT=47100` setzen, sonst ist Port 47000 belegt)
