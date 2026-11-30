# AsynkRPG – Kurzuebergabe

Asynchrones Hex-RPG (Hotseat, LAN, spaeter Drive-Sync), Godot 4.7.2, Ziel u. a. Android.
Godot-Projekt: `asynk-rpg/`. `godot` = `G:\A_Synk_1\godot-console.cmd`. Skills: godot-test, godot-export.

## Wo was steht
- `asynk-rpg/scripts/core/game_rules.gd` Spielregeln · `scripts/net/net.gd` LAN · `scripts/ui/` HUD/Menues
- Docs nur bei Bedarf: `docs/ROADMAP.md` (Ueberblick) · `docs/roadmap-status.md` (aktueller Stand)
  · `docs/VORSCHLAEGE.md` (offene Entscheidungen) · `docs/drive-poc.md` (Drive) · `docs/roadmap-plan.md` (lang, alt)
- **Nicht lesen:** `asynk-rpg/scenes/node_2d.tscn` (480 KB Tilemap) – hoechstens greppen.
  `tests/test_rules.gd` ist 60 KB: nur gezielt per Grep.

## Tests (Ausgabe mit `| tail -30` kuerzen)
- `godot --headless --path asynk-rpg -s res://tests/test_rules.gd`
- `godot --headless --path asynk-rpg res://tests/test_hotseat.tscn` (ebenso test_menu)
- LAN: `asynk-rpg/tests/run_lan_test.sh`, `run_lan_resume_test.sh`
