# AsynkRPG – Roadmap & nächste Schritte

## Context
Stand (Branch `feature/startmenue`): Hotseat, LAN bis 20 Spieler (Lobby, Zugzeit, KI-Vertretung),
Kartengenerator + Jahreszeiten, Tier-Dörfer mit Aufträgen. Uncommittet: Browser-Version im LAN
(WebSocket+TLS statt ENet, eigener HTTPS-`WebServer`, Web-Preset). Drive-Async ist nur PoC.
Gameplay hat kein Ziel, kein Bauen, keinen Kampf; Feedback ist fast nur Text, kein Audio, kein Theme.

Wünsche des Nutzers: Web fertig, Async über Drive, mehr Gameplay mit **mehreren Spielmodi**, wobei
**Kampf samt allem Zubehör komplett abschaltbar** sein muss; optische Aufarbeitung + Feedback;
erst freie Assets (CC0/OFL), eigene im Polish später.

Architektur-Vorteil, den alle Phasen nutzen: Züge sind JSON-Dicts, `GameRules.validate/apply/replay`
sind rein/deterministisch, `GameSession` ist der einzige Zustandsänderer, Karte wird aus
`settings` (Seed) regeneriert. → Modi = Einstellungen in `GameState.settings`, Async = Zuglisten tauschen.

Reihenfolge: 0 → 1 → 2 → 3 → 4 (2 und 4 können überlappen; 3 profitiert von 2, weil Modus-Settings dann im Turn-File stehen).

---

## Phase 0 – Web-Version fertigstellen & committen (klein, zuerst)
Dateien: `scripts/net/net.gd`, `scripts/net/web_server.gd`, `scripts/ui/lan_menu.gd`, `scripts/core/game_state.gd`

1. **WebSocket-Puffer**: auf Server- und Client-Peer `inbound_buffer_size`/`outbound_buffer_size` = 4 MB
   (in `_open_server()` und `join()`); `GameState.to_json()` ohne `"\t"`-Einrückung für Netz (Speicherdateien dürfen hübsch bleiben).
2. **Zertifikat für Port 47000 (Firefox)**: Web-Join-Seite zeigt Link „https://<host>:47000 öffnen und bestätigen“,
   wenn die Verbindung scheitert. (Langfristig: HTTP+WS auf einem Port – nicht jetzt.)
3. **WebServer robuster**:
   - pro Verbindung kein Blockieren der Accept-Schleife: kleine Liste offener Verbindungen im Thread reihum abarbeiten
     (Zustände: Handshake → Request lesen → Senden in Chunks), Timeouts je Verbindung.
   - Sende-Schleife prüft `_is_running()`; `stop()` setzt Flag, schließt Sockets, dann `wait_to_finish()` → kein Hänger.
   - `put_data`-Rückgabe prüfen, vor `disconnect_from_host()` kurz `poll()` bis gesendet.
4. RSA-Schlüssel beim ersten Hosten in einem Thread erzeugen (oder „Erzeuge Zertifikat …“ anzeigen).
5. IPv6 in `join()` mit `[...]` klammern; doppelten Beitreten-Button im Web-Menü entfernen.
6. `web_folder()`: im Export nur Pfad neben der .exe; Repo-Pfad nur `OS.has_feature("editor")`.

Verifikation: `tests/run_lan_test.sh` + `run_lan_resume_test.sh` (laufen jetzt über WSS);
neuer Test in `test_lan.gd` mit großem State (z. B. 2000 Züge in `history`) für die Puffergröße;
Web-Export bauen (`--export-release "Web" ../builds/web/index.html`), Windows-Host starten,
Chrome + Firefox + Handy-Browser treten bei. Dann Commit „Browser-Version im LAN“.

---

## Phase 1 – Spielmodi-Grundgerüst + Kampf als abschaltbares Modul
Ziel: Modi sind Daten, nicht Codezweige. Kampf ist ein Modul, das bei „aus“ nirgends auftaucht.

1. **`scripts/core/game_modes.gd`** (neu, `class_name GameModes`): Modus-Definitionen als Dictionaries
   `{id, name, beschreibung, features: {combat, building, seasons, fog}, win: {...}, defaults: {...}}`.
   Start-Modi:
   - **Aufbau** (friedlich): Dörfern beim Bauen helfen, Sieg = zuerst N Bauprojekte / Ruf.
   - **Punkte-Rennen** (friedlich): Rundenlimit, Punkte für Aufträge/Rohstoffe.
   - **Kooperativ Winter** (friedlich): alle versorgen Dörfer bis Winterende.
   - **Abenteuer** (Kampf an): wilde Tiere/Gegner, Ausrüstung, später Fortschritt.
2. `GameState.settings` bekommt `mode` + `features` (FORMAT_VERSION 4, Migration: alte Saves → Modus „Frei“ ohne Ziel = heutiges Verhalten).
3. **Feature-Gates zentral**: `GameRules.has_feature(state, "combat")`. Regel:
   - `validate()` lehnt Zugtypen ab, deren Feature aus ist (z. B. `attack`).
   - UI fragt dasselbe ab: Aktionsleiste (`scripts/ui/GameUI.gd`), HUD (`turn_hud.gd`), Inventar blenden Kampf-Elemente aus.
   - Kartengenerator (`map_gen.gd`) spawnt Gegner/Lager nur mit Feature.
   - `simple_ai.gd` nutzt Kampfzüge nur mit Feature.
   - Kampf-Code liegt in eigenem Modul `scripts/core/combat.gd` (+ `scripts/world/enemy_view.gd`), der Rest ruft ihn nur hinter dem Gate auf.
4. **Siegbedingungen**: `GameRules.check_winner(state) -> {winner, reason}` nach jedem `apply`; Signal in `GameSession`, Endbildschirm.
5. Lobby/Neues-Spiel: Modus-Auswahl + Schalter (Kampf, Jahreszeiten, Rundenlimit) in `lan_menu.gd`/`main_menu.gd`
   über `MenuStyle`; LAN-Protokoll `PROTOCOL` hochzählen.

Verifikation: `test_rules.gd` – je Modus: Gate lehnt `attack` ab wenn aus; `check_winner` für jeden Modus;
alter Save v3 lädt als „Frei“. `test_menu.gd`: Modus-Auswahl landet in settings.

---

## Phase 1a – Attribute der Figur (Vorschlag)
Heute gibt es keine Attribute (nur `STEPS_PER_TURN := 4`, `CARRY_LIMIT := 10`). Neu `player["attr"]`, Werte 1–5,
Start je 2 (später Verteilung beim Erstellen / Steigerung durch Fortschritt). Abgeleitete Werte in
`scripts/core/attributes.gd` (neu, rein statisch), alles über `GameRules` abgefragt:

| Attribut | wirkt auf | Formel (Startwert 2) |
|---|---|---|
| **Sicht** | Sichtweite (Nebel/Gelände aufdecken) | `sichtweite = 2 + Sicht` → 4 |
| **Wahrnehmung** | Erkundungsweite (Ressourcen erkennen) | `erkundung = min(floor(sichtweite / 2), 1 + floor(Wahrnehmung / 2))` → 2 |
| **Ausdauer** | Schritte pro Zug | `schritte = 2 + Ausdauer` → 4 (wie heute) |
| **Stärke** | Traglimit; im Kampfmodus Schaden | `traglimit = 6 + 2·Stärke` → 10 (wie heute) |
| **Geschick** | Ertrag/Chance beim Sammeln & Fischen; im Kampfmodus Ausweichen | +1 Ertrag ab 4 |

Erkundung ist damit eine Kombination aus Sicht und Wahrnehmung und nie größer als die halbe Sichtweite.
Startwerte ergeben genau das heutige Verhalten → alte Saves/Tests bleiben gültig (Migration: `attr` fehlt → alle 2).
Kampfbezogene Wirkungen nur hinter `has_feature("combat")`.

## Phase 1b – Wegvorschau & Ziele über mehrere Runden (wie Civilization)
Dateien: `scripts/core/game_rules.gd`, `hex_map.gd`, `scenes/WoldControl.gd`, `scripts/player/hex_agent.gd`,
neu `scripts/world/path_preview.gd`, `scripts/ui/turn_hud.gd`.

1. **Planung (rein, testbar)**: `GameRules.plan_route(state, map, player, ziel) -> {path, turns, segments}`.
   Pfad über `HexMap.find_path` mit Gelände-Kosten; andere Spieler blockieren nur für den laufenden Zug
   (für spätere Runden ignorieren, wird beim Weiterlaufen neu berechnet). Segmente = Teilpfade je Zug,
   erster mit `steps_left`, danach je `schritte` (Ausdauer).
2. **Anzeige**: Tipp/Hover auf Ziel → Linie (Line2D) entlang des Pfads, an jedem Zugende ein Kreis mit Rundenzahl
   („1“, „2“ …), am Ziel „3 Runden“. Erstes Segment kräftig, spätere blasser. Unerreichbar → rotes Ziel-Hex.
3. **Bestätigen**: zweiter Tipp aufs selbe Ziel bzw. Knopf „Loslaufen“. Liegt das Ziel in diesem Zug → läuft wie heute.
   Sonst wird das **Ziel gespeichert** über neuen Zugtyp `set_goal {player, cell}` (kostet nichts, steht in
   `player["goal"]`, damit es Speichern/LAN/Async übersteht; `cell = null` löscht) und das erste Segment gelaufen.
4. **Weiterlaufen**: bei eigenem Zugbeginn mit gesetztem Ziel zeigt das HUD „Loslaufen (noch 2 Runden)“ +
   „Ziel löschen“; der Knopf erzeugt die `move`-Züge für das nächste Segment (Pfad neu berechnet). Ziel erreicht →
   `goal` automatisch geleert. Blockiert/unerreichbar → Hinweis, Ziel bleibt zum Ändern.
   KI-Vertretung (`turn_director.gd` / `simple_ai.gd`) folgt einem gesetzten Ziel zuerst.
5. Ziel-Marker (Fähnchen) am Ziel-Hex dauerhaft sichtbar, auch in fremden Zügen nur für den Besitzer.

Tests (`test_rules.gd`): `plan_route` – Rundenzahl bei Fluss/See-Kosten, Segmentgrenzen, unerreichbar;
`set_goal` validate/apply/replay; Ziel wird beim Erreichen geleert.

## Phase 1c – Erkundung & Ressourcen-Symbole an den Tiles
Dateien: `scripts/core/game_state.gd`, `game_rules.gd`, `scripts/world/resource_view.gd`, neu `scripts/world/resource_pips.gd`.

1. **Wissen pro Spieler im Zustand**: `player["explored"]` = Menge der Objekt-IDs, die je in Erkundungsweite waren
   (bei `apply` von `move`/`join` aus der neuen Position ergänzt → deterministisch, replay-fest).
   Sichtweite/Nebel (Gelände aufdecken, `player["seen"]`) als Modus-Feature `fog` gleich mitbauen, standardmäßig aus.
2. **Anzeige wie Civ** (`resource_pips.gd`, eigener Layer über der Karte): kleine Symbole (Holz, Stein, Obst, Fisch …)
   am Rand des Tiles mit Pips für die Menge:
   - nie erkundet → nichts;
   - erkundet, aber außerhalb der aktuellen Erkundungsweite → Symbol + **Maximum** als leere/graue Pips;
   - in Erkundungsweite → gefüllte Pips = **aktueller Bestand** (`GameState.resource_amount()`), Rest leer.
   Angezeigt für den Spieler, der gerade am Gerät dran ist (Hotseat: wechselt mit dem Zug).
3. Erkundungsradius als dezenter Ring um die Figur (umschaltbar). Zoom: Pips unter einer Zoomstufe ausblenden.
4. Später für Async/Nebel: Wissen ist im Zustand für alle lesbar – reicht für kooperatives Spiel; echtes Verstecken
   braucht Verschlüsselung (siehe Phase 3).

Tests: `explored` wächst beim Laufen und nur im Radius `erkundung`; Radius nie > `sichtweite/2`;
Save/Replay ergibt dieselbe Menge.

## Phase 1d – Skalierung, Aktionsleiste neu, Sammeln einzeln
**Skalierung (alle Fenster, Leisten, Dialoge)**
1. `project.godot`: `window/stretch/mode="canvas_items"`, `aspect="expand"`, Basisgröße 1280×720 beibehalten/prüfen;
   `always_on_top` raus.
2. Autoload `scripts/ui/ui_scale.gd`: Faktor aus physischer Bildschirmgröße (`DisplayServer.screen_get_dpi()` +
   Fenstergröße in Zoll) → Handy groß genug (Finger ≈ 9 mm Knöpfe), großer Monitor nicht riesig; auf
   `get_tree().root.content_scale_factor` setzen, bei Fenstergrößenänderung neu. Kamera gleicht den Faktor im Zoom aus,
   damit die Karte nicht mitwächst. Manuelle Stufe (75–150 %) in Einstellungen, gespeichert in `settings.cfg`.
3. Alle code-gebauten UIs (`MenuStyle`, `turn_hud.gd`, `resource_bar.gd`, `village_dialog.gd`, `GameUI.gd`) auf feste
   Basis-Pixelgrößen ohne eigene Bildschirm-Abfragen umstellen; HUD-Knöpfe mit Mindestgröße. Passt zu Theme in Phase 4.2.
4. Prüfen: Windows-Fenster klein/groß/4K-Vollbild, Handy hoch/quer, Browser.

**Aktionsleiste** (`scripts/ui/GameUI.gd`, `Glob.Status` in `Globals.gd`, `scenes/WoldControl.gd`)
1. Neuer Knopf **Füße = direkt laufen** (heutiges Verhalten von „Laufen“, inkl. Wegvorschau aus 1b), neues Icon.
2. Bisheriger heller Knopf wird **Auswahl**-Modus (`Glob.Status.Select`, Standard beim Start): Tippen aufs Feld öffnet
   dort ein kleines Kontextmenü (`scripts/ui/tile_menu.gd`, PopupPanel am Hex, touchgroß) mit allen dort möglichen
   Aktionen – Hinlaufen (mit Rundenzahl), Sammeln ▸ Sorte, Fällen, Abbauen, Fischen, Dorf besuchen – nicht mögliche
   ausgegraut mit Grund (zu weit, keine Schritte, gefroren …). Einträge kommen aus einer reinen Funktion
   `GameRules.actions_at(state, map, objects, player, cell)` (testbar, nutzt `make_action_at`).
   Löst auch das Problem „unklar, was auf einem Tile ist“ (zusammen mit den Pips aus 1c).
3. Einzelknöpfe Sammeln/Fällen/Mine/Fisch bleiben als Schnellwahl.

**Sammeln = 1 Stück einer gewählten Sorte** (`game_rules.gd`, `resource_config.gd`)
- `collect`-Zug bekommt `"item"` (aeste/obst/laub – je nach Jahreszeit verfügbar); jede Aktion gibt genau 1 Stück,
  kostet 1 Schritt, zieht 1 vom Bestand ab. Validierung: Sorte jetzt verfügbar, Traglimit nicht voll.
- Auswahl: im Kontextmenü als Untermenü; beim Schnellwahl-Knopf „Sammeln“ ein kleines Sorten-Menü am Feld
  (bei nur einer Sorte ohne Rückfrage). Alte Züge ohne `item` (Saves/Replay) behalten das alte Verhalten.
- KI (`simple_ai.gd`) wählt Sorte nach Bedarf (z. B. für Auftrag).

Tests: `actions_at` für Baum/Stein/Wasser/Dorf/leer, Gründe für ausgegraut; `collect` mit `item` (1 Stück, Bestand −1,
Sorte außerhalb der Saison abgelehnt); Replay alter `collect`-Züge unverändert.

---

## Phase 2 – Gameplay-Inhalte (pro Modus, iterativ)
Reihenfolge nach Nutzen; jeder Punkt ein eigener Commit mit Tests in `test_rules.gd`.

1. **Kleine Regelfehler zuerst** (aus Analyse): Auftrag abgeben kostet 1 Schritt; Belohnung über Traglimit →
   Warnung statt still verlieren; Nachwachsen behält Teilfortschritt (`_apply_harvest`, `since`).
2. **Bauprojekte** (Aufbau/Koop): `villages.gd` – Projekte pro Dorf (Dach, Brücke, Steinweg) mit Rohstoffbedarf,
   mehrere Spieler können beitragen (`contribute`-Zug); fertige Projekte verändern die Karte
   (Brücke = begehbarer Fluss) und geben Ruf. Aufträge als Daten (Bedingungen, Ketten, Jahreszeit) statt fester 12.
3. **Punkte & Rundenlimit** (Rennen): Punkteformel in `GameModes`, Anzeige im HUD.
4. **Koop-Winter**: Dorf-Vorräte sinken im Winter, Niederlage wenn ein Dorf leer ist.
5. **Kampf-Modul** (nur Abenteuer): Gegner-Objekte auf der Karte, `attack`-Zug, einfache Werte (LP, Angriff),
   deterministisch (Würfel aus Seed + Runde + Zugindex, damit replay/async stimmen), Ausrüstung aus Rohstoffen.
6. KI (`simple_ai.gd`) lernt Aufträge/Beitragen je Modus.

---

## Phase 3 – Asynchron über Google Drive
Bestehendes: `scripts/net/drive_client.gd` (create/update/share/read_public/get_public_version),
`google_auth_web.gd` (nur Web), `docs/drive-poc.md` (drive.file + „Jeder mit Link liest“ + API-Key).

1. **Erst manuell prüfen** (braucht dich): Cloud-Projekt, OAuth-Client, API-Key, 2 Konten →
   PoC-Ablauf „A schreibt, B liest“ aus `docs/drive-poc.md` durchspielen. Ohne das keine weitere Arbeit.
2. **Turn-File-Format** (`scripts/net/async_game.gd`, neu): pro Spieler eine Datei
   `{game_id, player_id, format, settings (nur Ersteller), moves:[...], snapshot_round?}`.
   Zustand = Settings + Replay aller Zuglisten in Zugreihenfolge (`GameRules.replay`).
   Einladungslink enthält game_id + Datei-IDs (+ Schlüssel, falls später Nebel).
3. **Async-Modus in `GameSession`**: wie LAN-Client, aber Transport = Drive. Eigener Zug → anhängen → hochladen;
   Polling nur `get_public_version` beim Start + alle paar Minuten; „Du bist dran“-Hinweis.
4. Menüpunkt „Google Drive“ in `main_menu.gd` freischalten (Web zuerst); Android-Login als eigener späterer Schritt
   (Godot-Plugin oder Browser-Redirect).
5. Tests: `test_async.gd` mit Fake-Transport (Dictionary statt Drive): zwei Spieler, Dateien abwechselnd → identischer Zustand.

---

## Phase 4 – Optik & Feedback (kann parallel zu 2 laufen)
1. **Aufräumen**: `scripts/ui/new_script.gd`, `assets/ui/ContextMenu.tscn`, alte Testszene/`TileMapLayerOld`/versteckter
   `CanvasModulate` in `node_2d.tscn` entfernen; `scenes/WoldControl.gd` → `scripts/world/world_control.gd`;
   ungenutzte TileSets in `Ressurses/` prüfen. `always_on_top=true` in project.godot raus.
2. **Einheitliches Theme**: `assets/ui/theme.tres` aus `MenuStyle`-Palette erzeugen, als Projekt-Theme setzen;
   HUD/Dialoge darauf umstellen; freie Schrift (OFL, z. B. eine Google-Font) einbinden; HUD-Buttons Mindestgröße für Touch.
3. **Karten-Feedback**: erreichbare Felder dieses Zuges einfärben (`GameRules` reachable vorhanden), Hover-Hex-Rahmen.
   (Pfadvorschau + Ziele → Phase 1b, Ressourcen-Pips → Phase 1c.)
4. **Ereignis-Feedback**: schwebender Text („+3 Holz“), kleine Partikel beim Abbauen, animiertes Zug-Banner
   statt sofortigem Overlay, Kamera-Tween beim Spielerwechsel, Toast-System statt `_show_hint`, Laufanimation
   (AnimatedSprite2D existiert schon).
5. **Audio**: Autoload `AudioManager` mit Bussen (Musik/Effekte), Lautstärke in echten Einstellungen
   (`main_menu.gd` „Einstellungen“ ausbauen: Lautstärke, Name, Zugzeit-Standard). Freie CC0-Sounds
   (z. B. Kenney) + Lizenzdatei `assets/LICENSES.md`.
6. Eigenes Icon statt Godot-Standard; eigenes Sammel-Icon.

Verifikation: Spiel per Editor/Export starten, Hotseat-Runde spielen, auf Handy (APK) Touch-Größen prüfen;
`test_hotseat`/`test_menu` müssen weiter grün sein.

---

## Allgemeine Verifikation (jede Phase)
```
godot --headless --path asynk-rpg -s res://tests/test_rules.gd
godot --headless --path asynk-rpg res://tests/test_hotseat.tscn
godot --headless --path asynk-rpg res://tests/test_menu.tscn
bash asynk-rpg/tests/run_lan_test.sh && bash asynk-rpg/tests/run_lan_resume_test.sh
```
(Godot-Konsole: `/g/A_Synk_1/Godot_v4.5.1-stable_win64.exe/Godot_v4.5.1-stable_win64_console.exe`)
Export Android/Windows/Web nach größeren Phasen.

## Ausführung
Einmaliger geplanter Task (Desktop-App, lokal) heute 2026-11-29 um 20:00 Uhr. Er arbeitet diesen Plan in der Reihenfolge
von „Vorschlag Start“ ab:
- Zuerst den Plan als `docs/roadmap.md` ins Repo kopieren.
- Branch `feature/startmenue` verwenden, nicht pushen.
- Nach jedem Abschnitt alle Tests laufen lassen und einzeln committen.
- Bei roten Tests oder unklaren Design-Fragen anhalten und notieren statt raten.
- Am Ende einen Fortschrittsbericht in `docs/roadmap-status.md` schreiben.
- Phase 3 Schritt 1 (Google-Cloud-Projekt) und Asset-Auswahl nicht selbst machen. Freie Assets nur mit Lizenzhinweis.

## Vorschlag Start
Phase 0 sofort (kleiner Umfang, schließt offene Änderungen ab). Dann 1d-Skalierung (klein, sofort spürbar), 1a → 1b → 1c → Rest von 1d (Kontextmenü nutzt Wegvorschau + Pips) (Attribute sind Basis für
Schritte/Erkundung; 1b ist der sichtbarste Gewinn), danach Modi (Phase 1). Phase 4.1–4.2 (Aufräumen, Theme)
lassen sich unabhängig davon in einer eigenen Sitzung erledigen. Alle neuen Zugtypen (`set_goal`) und Zustandsfelder
(`attr`, `goal`, `explored`) zusammen in FORMAT_VERSION 4 + `PROTOCOL` +1, mit Migration alter Saves.
