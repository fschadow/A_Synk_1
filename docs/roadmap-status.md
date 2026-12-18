# AsynkRPG – Stand der Roadmap

Automatischer Lauf vom 2026-11-29 auf Branch `feature/startmenue` (nichts gepusht, kein PR).
Plan: [roadmap.md](roadmap-plan.md). Reihenfolge wie in „Vorschlag Start“.

## Stand 2026-12-18

Auf `feature/startmenue` umgesetzt (Tests: `test_rules` 715 Checks, 0 Fehler; Hotseat, Menü, UI-Fit OK):

- `8a98685` Traglimit: Fund/Handel/Abholen blockiert; Inventar gelb ab 70 %, rot voll
- `70be2d1` Bauen im Lager: Lagerhaus (+4 Tragen), Sammelstation (Ertrag je Runde)
- `8456d9e` Werkstatt + Werkzeuge Axt, Spitzhacke, Angel, Sichel (10 Nutzungen, +1 Ertrag)
- `5d8de11` Fahrzeuge: Bollerwagen (+3 Tragen), Schlitten (Schnee/Eis billiger), Boot (Seen/seichtes Meer 2 Schritte)
- `7cbad41` Dorf-Bauprojekte Brücke (Biber) und Steinweg (Dachs), Ruf je Spielerzahl (2 je Beteiligtem, verteilt)
- `ea3bba6` Kampf auf der Karte: Schattenwesen, Angriff mit Gegenschlag, LP, Beute, Niederlage zurück ins Lager
- `bd60364` Menüs: Werkzeuge, Fahrzeuge, Dorfprojekte, Angriff; Ereignis-Log
- `d579243` Karten-Rückmeldung: Gegner-Marker, LP, erreichbare Felder, Toasts, Zugwechsel-Banner/Kamera, Schwebetext
- `9ec203f` Brücke: Fluss bis 2 Felder um fertige Brücke kostet 1 Schritt

Ausbau (Regel-Ebene, noch nicht committet; `test_rules` 854 Checks, 0 Fehler):
- Gebäude Handelsplatz (Dorf-Handel doppelte Beziehungspunkte), Bibliothek (+50 % Erfahrung), Sternwarte (+1 Sicht, `Buildings.forecast_weather` = Wetter nächste Runde)
- Ausrüstung `Equipment` (Zug `craft` mit Feld `gear`, braucht Kampf + Bauen): Speer (Werkstatt, 10 Kämpfe, +2 statt Axt +1), Fellrüstung (dauerhaft, Gegenschlag −1)
- Abenteuer hat jetzt Bauen an (sonst wäre Ausrüstung nie erreichbar); Gegner nur auf Feldern, die man vom Lager aus erreicht
- Koop-Winter: Zug `vorrat` (`DorfVorrat`), Sieg = 10 Aufträge UND Wintervorrat von 2 Dörfern (bzw. allen, wenn weniger); Winterbedarf = Winter-Bedürfnis der Art (sonst frühestes) × 3. Alte Koop-Stände ohne `win.vorrat`: wie bisher
- KI: greift an (LP > 2× Angriff), baut im Lager, liefert Aufträge/Vorrat/Projekte, meidet Verfolger bei niedrigen LP, erkundet in Modi mit Ziel
- `tests/sim_balance.gd`: 6 Seeds × 3 Modi, ~95 s. Aufbau Ø 45 Runden, Abenteuer Ø 36 (alle enden), Koop 4/6 gewonnen

Damit erledigt: Phase 2.1 (Traglimit-Regeln), 2.2 (Bauprojekte), 2.5 (Kampf, Grundstufe), 4.3/4.4 (erreichbare Felder, Schwebetext, Toasts; Schwebetext nur PC).

Offen:
- Siegbedingung Abenteuer (aktuell „none“): Entscheidung des Nutzers nötig
- Blockieren Gegner Felder? (noch nicht entschieden)
- Mehrere Brücken je Dorf? (Entscheidung nötig)
- Ruf-Verteilung Bauprojekte (2 je Beteiligtem) ist eine Annahme, Nutzer soll bestätigen
- Schwebetext nur am PC; Handy-Bedienung für Hover fehlt
- Keine Brückengrafik, keine Anzeige, warum ein Fluss nur 1 kostet
- Tests für die neuen Anzeigen (Gegner, Toasts, Banner) fehlen
- Hinweis „N resources still in use at exit“ bei Szenen-Tests, Ursache nicht geprüft
- Balancing (Werte Gegner, Kosten, Ertrag) nach Spieltests

## Übersicht

| Abschnitt | Status | Commit |
|---|---|---|
| Phase 0 – Browser-Version im LAN | fertig (Browser-Test manuell offen) | `d713993` |
| 1d – Skalierung | fertig (Geräte-Test manuell offen) | `c4ddc97` |
| 1a – Attribute | fertig | `84c83ed` |
| 1b – Wegvorschau & Ziele über mehrere Runden | fertig | `b8c2b52` |
| 1c – Erkundung & Ressourcen-Pips | fertig | `fd32601` |
| 1d – Rest: Auswahl-Modus, Kontextmenü, Füße, Sammeln einzeln | fertig | `bf165ad` |
| Phase 1 – Spielmodi + Kampf-Gate | fertig (Kampf selbst ist Phase 2) | `746a613` |
| 4.1 – Aufräumen | fertig (zwei Tilesets offen, siehe Fragen) | `a8f014f` |
| 4.2 – Theme | teilweise (Theme da, freie Schrift fehlt) | `fc78ff5` |
| Phase 2.1, 2.2, 2.5 (Grundstufe), 4.3/4.4 | fertig (Stand 2026-12-18, siehe oben) | `8a98685`…`9ec203f` |
| Phase 3 (Drive) | umgesetzt 2026-12-04, Test mit echtem Google offen | – |
| Phase 2 Rest, 4.5/4.6 | offen | – |

## Testergebnisse (letzter Lauf, alles grün)

- `test_rules.gd`: **334 Checks, 0 Fehler** (vorher 163)
- `test_hotseat.tscn`: OK (neu: Wegvorschau, Kontextmenü, Pips/Ring, Endbildschirm)
- `test_menu.tscn`: OK (neu: Einstellungen/Skalierung, Modus-Auswahl in der Lobby)
- `run_lan_test.sh`: OK (Host + Client, jetzt über WSS)
- `run_lan_resume_test.sh`: OK (neu: Spielstand mit über 3000 Zügen kommt komplett an, prüft die Puffergröße)
- Web-Export baut ohne Fehler (`builds/web/`, frisch gebaut, nicht im Repo)

Nach jedem Abschnitt liefen alle fünf Testläufe, committet wurde nur bei Grün. Es musste nichts gestasht werden.

## Was gemacht wurde

**Phase 0 – Browser-Version.** Verbindung läuft jetzt über WebSocket mit TLS. Der Webserver bedient
alle Verbindungen reihum (eine hängende Verbindung blockiert die anderen nicht, jede Verbindung hat eine Frist),
und `stop()` hängt nicht mehr. Der WebSocket-Puffer ist 4 MB groß, der Spielstand geht kompakt übers Netz.
Das Zertifikat wird beim ersten Start im Hintergrund erzeugt. Im Browser gibt es bei Fehlschlag einen Hinweis
„https://host:47000 öffnen und bestätigen“, IPv6 wird geklammert, es gibt nur noch einen Beitreten-Knopf, und
`builds/web` wird nur im Editor-Build verwendet. Nebenbei behoben: `StreamPeerTLS` hat `disconnect_from_stream()`,
nicht `disconnect_from_host()` – der alte Code wäre an dieser Stelle abgestürzt.

**1d – Skalierung.** Neuer Autoload `UiScale`, Stretch-Modus `canvas_items`, Basis 1280×720, `always_on_top` entfernt.
Die Größe richtet sich nach der DPI (Handy wie Android-dp, PC nach Windows-Skalierung, Browser nach CSS-Pixeln),
begrenzt auf mindestens 540×800 sichtbare Basis-Pixel. Die Kamera gleicht aus, damit die Karte nicht mitwächst.
Im Hauptmenü gibt es unter „Einstellungen“ die Stufe „Größe der Oberfläche“ (75–150 %).
HUD-Knöpfe haben eine Mindestgröße (`MenuStyle.touch`).

**1a – Attribute.** Neues Modul `Attributes` mit Sicht, Wahrnehmung, Ausdauer, Stärke und Geschick (1–5, Start 2).
Die Formeln stehen im Plan; mit den Startwerten verhält sich alles wie bisher. Spielstand `FORMAT_VERSION 4`,
`PROTOCOL` steht jetzt auf 4 (hochgezählt in 1a und in Phase 1).

**1b – Wegvorschau.** `GameRules.plan_route` und der neue Zug `set_goal`. `PathPreview` zeichnet eine Linie mit
Rundenzahlen, „N Runden“ am Ziel und ein rotes Feld, wenn das Ziel unerreichbar ist; am eigenen Ziel steht ein Fähnchen.
Am PC erscheint die Vorschau schon beim Hovern. Liegt das Ziel weiter weg, zeigt der erste Tipp die Vorschau und
der zweite läuft los. Im HUD gibt es „Loslaufen (noch N Runden)“ und „Ziel löschen“; die KI folgt dem gesetzten Ziel.

**1c – Erkundung.** Erkundete Felder werden pro Spieler gespeichert (`player["explored"]`, als Zelle statt als
Objekt-ID, damit `apply()` ohne Kartenobjekte auskommt). `seen` für Nebel (Feature `fog`) ist eingebaut.
`ResourcePips` zeigt Symbole mit Pips (B = Baum, S = Stein, F = Fisch, selbst gezeichnet). Dazu gibt es einen Ring
für die Erkundungsweite (im HUD abschaltbar), und beim Rauszoomen werden die Pips ausgeblendet.
Mit Feature `fog` legt sich eine einfache Nebelschicht über die Karte.

**1d – Rest.** Der helle Knopf ist jetzt „Auswahl“ (Standard): Ein Tipp öffnet das Kontextmenü `TileMenu` mit
den Einträgen aus `GameRules.actions_at`; was gerade nicht geht, ist ausgegraut und nennt den Grund. Neuer Knopf
„Füße“ (direkt laufen) mit eigenem SVG-Icon. Sammeln gibt jetzt genau 1 Stück der gewählten Sorte; alte Züge ohne
`item` verhalten sich wie früher. Die KI wählt die Sorte nach Auftrag bzw. Bedarf.

**Phase 1 – Modi.** `GameModes` kennt Frei, Aufbau, Punkte-Rennen, Kooperativ Winter und Abenteuer.
`has_feature` ist das zentrale Gate: `validate` lehnt Kampfzüge ab, wenn Kampf aus ist. Siegbedingungen prüft
`check_winner`, das Signal `game_over` öffnet den Endbildschirm. In der Lobby wählt man den Modus und schaltet
Kampf, Jahreszeiten, Nebel und das Rundenlimit. Alte Spielstände laden als „Frei“.

## Eigene Entscheidungen (bitte prüfen)

1. **Ruf im Aufbau-Modus = Anzahl erledigter Aufträge.** Bauprojekte gibt es erst in Phase 2, dann zählen sie mit. Ziel: 5 Ruf.
2. **Koop-Winter vorläufig:** Alle zusammen müssen bis Ende des ersten Winters 6 Aufträge erledigen, sonst verlieren alle.
   Sinkende Dorf-Vorräte kommen in Phase 2.4.
3. **Punkte (Rennen):** 5 je Auftrag + 1 je getragenem Rohstoff. Ein Rundenlimit in anderen Modi beendet das Spiel nach Punkten (Aufbau: nach Ruf).
4. **Abenteuer:** Kampf und Nebel sind an, ein Ziel gibt es noch nicht. `attack` geht durch das Gate, wird aber noch mit „kommt später“ abgelehnt (Modul `Combat` ist nur ein Gerüst).
   Kampf-Oberfläche, Gegner auf der Karte und Kampf-KI gibt es noch nicht, also war dort nichts auszublenden.
5. **Geschick-Bonus** gilt auch beim neuen Einzel-Sammeln (ab Geschick 4 gibt es 2 Stück statt 1). Mit den Startwerten tritt das nicht auf.
6. **Kontextmenü:** Sammel-Sorten stehen als flache Einträge „Sammeln ▸ Obst“ statt in einem echten Untermenü. Das Menü ist ein normales
   Control (kein Popup-Fenster), damit es sauber mitskaliert.
7. **Skalierung:** Am Handy werden auf niedrigen Bildschirmen die Knöpfe etwas kleiner als 9 mm (bei 1080 px Höhe quer etwa 6 mm),
   weil sonst die Menüs nicht passen. Falls zu klein: `MIN_SHORT` in `scripts/ui/ui_scale.gd` senken oder die Stufe in den Einstellungen erhöhen.
8. **Karte bei Skalierung:** Die Kamera gleicht so aus, dass die Karte so groß bleibt wie früher (nach Fenstergröße gestreckt).

## Offene Fragen an dich

- Sollen `Ressurses/tile_set_UL.tres`, `tile_set_UR.tres` und `tile_set_Chelly_1.tres` gelöscht werden? Sie werden nirgends mehr benutzt
  (Chelly_1 hing nur am entfernten `TileMapLayerOld`). Ich habe sie stehen lassen.
- Passen die vorläufigen Siegbedingungen (Ruf = Aufträge, Koop = 6 Aufträge bis Winterende), bis Phase 2 sie ausbaut?
- Soll Kampf auch in den friedlichen Modi zuschaltbar bleiben (so ist es jetzt) oder dort gesperrt sein?

## Was noch gebraucht wird (nicht selbst heruntergeladen)

- **Freie Schrift (OFL)** für das Theme, z. B. eine Google-Font wie „Nunito“ oder „Atkinson Hyperlegible“ → `assets/fonts/` + Lizenzdatei, dann in `tools/gen_theme.gd` als `default_font` setzen.
- **Icons:** Füße (`assets/icons/feet.svg`) und Ressourcen-Symbole (B/S/F als Buchstaben im Kreis) sind selbst gezeichnete Platzhalter;
  auch Sammeln nutzt noch die Gießkanne. Später passende CC0-Icons (z. B. Kenney) mit `assets/LICENSES.md`.
- **Sounds (Phase 4.5):** CC0-Effekte und Musik.

## Bitte manuell prüfen

1. **Web-Version:** Windows-Host starten („LAN-Spiel → Spiel eröffnen“). Die Adresse `https://<PC-IP>:8080` steht in der Lobby.
   Dann in **Chrome**, **Firefox** und am **Handy-Browser** öffnen, die Zertifikatswarnung bestätigen und beitreten.
   Bei Firefox wahrscheinlich zusätzlich `https://<PC-IP>:47000` einmal öffnen und bestätigen (die Seite zeigt den Hinweis, wenn es scheitert).
   Dabei auch prüfen, ob große Spielstände ankommen und ob mehrere Browser gleichzeitig laden können.
2. **Skalierung:** Windows-Fenster klein und groß sowie 4K-Vollbild, Handy (APK) hoch und quer, Browser am Handy.
   Sind Knöpfe gut tippbar? Ist die Karte zu klein oder zu groß? Die Stufe unter Einstellungen ausprobieren.
3. **Neue Bedienung:** Auswahl-Modus (Tipp → Menü), Füße (direkt laufen, fernes Ziel zweimal tippen), Hover-Vorschau am PC,
   „Loslaufen“ in der nächsten Runde, Pips beim Laufen und Zoomen, Erkundungsring-Schalter.
4. **Modi:** In der Lobby je einen Modus starten; prüfen, ob das HUD den Fortschritt zeigt und der Endbildschirm erscheint.
   Die Lobby ist länger geworden und scrollt; auf dem Handy ansehen.
5. **Alte Spielstände** laden (werden „Frei“, mit Startattributen und Erkundung ab der aktuellen Position).
   Achtung: LAN-Geräte mit altem Stand können wegen `PROTOCOL` 4 nicht mehr beitreten – alle neu bauen.

## Wie es weitergeht

1. Manuelle Prüfung oben, vor allem Browser und Handy.
2. ~~Phase 2.1, 2.2, 2.5, 4.3/4.4~~ erledigt am 2026-12-18 (siehe „Stand 2026-12-18“); offene Punkte dort.
6. **Phase 3** (Drive): umgesetzt 2026-12-04 (siehe `docs/drive.md`), Test mit echtem Google-Konto offen.

## Zusammenführung mit G:\Claud\Asynk (2026-11-29)

Die Roadmap-Commits aus `G:\A_Synk_1\Asynk` wurden in diesen Stand (Charakter mit 7 Attributen, Stämme,
Nebel, Wetter, Handel) gemergt, Branch `merge/synk1-roadmap`. Entscheidungen (vom Nutzer bestätigt):

- **Attribute:** das 7-Attribute-System (Charakter, Paare, Tierart) bleibt. Schritte, Traglimit und Sicht kommen
  von `GameState.move_points/carry_limit/sight_range`; Erkundungsweite = halbe Sichtweite (mind. 1).
  Mein 5-Attribute-Modul und der Geschick-Sammelbonus sind entfallen.
- **Browser-Version:** meine fertige Fassung (robuster Webserver, 4-MB-Puffer, Zertifikat im Hintergrund, Tests).
- **Nebel/Erkundung:** Nebel des Krieges (`GameState.explored`, FogView, Karten-Handel) bleibt und ist immer an;
  das Modus-Feature „fog“ und der Lobby-Schalter „Nebel“ sind entfallen. Die Ressourcen-Pips nutzen die
  erkundeten Felder des Nebels; aktueller Bestand in Erkundungsweite.
- **Feld antippen:** Kontextmenü (Auswahl-Modus) bleibt; neu darin „Info zum Feld“ (Feld-Info-Fenster) und
  „Lager öffnen“ (im eigenen Lager). Im Nebel nur „Hinlaufen“. Am PC zeigt die Maus weiter die Feld-Info.
  Die „Vorräte zeigen“-Anzeige (ResourceOverlay) ist durch die Pips ersetzt und entfernt.
- Sammeln mit Sorte gibt genau 1 Stück; Begleiter-Bonus nur, wenn er dieselbe Sorte betrifft.
- `docs/roadmap.md` heißt hier `docs/roadmap-plan.md` (Windows kennt keinen Unterschied zu `ROADMAP.md`).
- LAN-`PROTOCOL` 5 (gemeinsamer Stand), alte Spielstände ohne Nebel-Daten bekommen die Umgebung aufgedeckt.

Tests nach dem Merge: `test_rules` 394 Checks / 0 Fehler, Hotseat, Menü, LAN und LAN-Resume grün.
