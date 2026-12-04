# Asynchrones Spiel über Google Drive

Stand 2026-12-04. Hintergrund und Recherche: `drive-poc.md`.

## Wie es funktioniert

- Jedes Gerät schreibt **nur seine eigene Datei** (Scope `drive.file`) und gibt sie
  „jeder mit Link: Leser“ frei. Mitspieler lesen sie nur mit dem API-Schlüssel.
- **Host** („Neues Drive-Spiel eröffnen“): legt die Spieldatei an (Lobby, Datei-IDs,
  Startstand, seine Züge). Ihre ID ist der **Einladungscode**.
- **Mitspieler** („Beitreten“ mit Einladungscode): legt seine Zugdatei an. Ihre ID ist
  der **Antwortcode**; der Host trägt ihn in der Lobby ein („Aufnehmen“), dann startet er.
  Der Mitspieler wartet auf der Warteseite (prüft alle 10 s, übersteht App-Neustart).
- Im Spiel ist jedes Gerät lokal Autorität. Züge haben eine fortlaufende Nummer; alle
  Dateien zusammen ergeben eine lückenlose Zugfolge, die jedes Gerät mit `GameRules`
  nachspielt. Prüfsumme in jeder Datei erkennt Abweichungen.
- Hochladen: 2 s nach eigenen Zügen und sofort beim Zugwechsel. Abfragen: alle 20 s
  (nur `version`) und per Knopf „Drive aktualisieren“ im Seitenmenü.
- KI-Spieler zieht das Gerät, das den Zug an die KI weitergegeben hat (am Anfang der Host).
- Spielstände landen wie gewohnt unter „Spiel laden“ (Kennzeichen „Drive“) und laufen
  beim Fortsetzen wieder als Drive-Spiel.
- **Verschlüsselt:** alles außer Dateiart, Spiel- und Geräte-Kennung ist mit AES-256
  verschlüsselt. Der Schlüssel steht nur im Einladungscode (`<Datei-ID>.<Schlüssel>`).
- **Frist pro Zug** (Lobby: keine / 12 / 24 / 48 / 72 Stunden): meldet sich der Spieler,
  der dran ist, nicht, lässt der Host die KI diesen einen Zug spielen (automatisch nach
  Fristende oder sofort per „KI übernimmt diesen Zug“ im Seitenmenü). Zieht der Spieler
  doch noch, gelten die Züge des Hosts; sein Gerät verwirft die eigenen und baut den
  Stand aus Startstand + allen gültigen Zügen neu auf.
- **Teams:** im Drive-Spiel ziehen die Mitglieder eines Team-Zugs nacheinander (immer das
  erste, das seinen Teil noch nicht beendet hat), sonst gäbe es zwei Züge mit derselben
  Nummer. Regeln sonst unverändert. Test: `ASYNK_DRIVE_TEAM=1 tests/run_drive_test.sh`.
- **Testmodus ohne Google:** Speicher „Lokaler Testordner“ (Ordner `user://drive_local`).
  Zwei Spielfenster am selben PC können so gegeneinander spielen.

Code: `scripts/net/drive_game.gd` (Datenformat, Logik, getestet), `drive_sync.gd`
(Autoload `Drive`), `drive_auth.gd` (Anmeldung), `drive_*_backend.gd` (Google / Ordner),
`scripts/ui/drive_menu.gd` (Menü). Tests: `tests/run_drive_test.sh` (zwei Prozesse),
`tests/run_drive_google_test.sh` (dasselbe über den Google-Codepfad gegen den nachgebauten
Server `tests/fake_google.py`: Geräte-Anmeldung, Token-Erneuerung, Hochladen, Freigeben,
öffentlich Lesen, mit Googles Regeln für `drive.file`), `test_drive_game` in `test_rules.gd`,
Drive-Seiten in `test_ui_fit`.

## Einrichtung (einmalig, ca. 20 Minuten, braucht ein Google-Konto)

1. [Google Cloud Console](https://console.cloud.google.com/): Projekt anlegen,
   **Google Drive API** aktivieren.
2. **OAuth-Zustimmungsbildschirm:** „Extern“, Status „Testen“, Scope
   `https://www.googleapis.com/auth/drive.file`, alle Mitspieler als Testnutzer eintragen
   (bis 100 ohne Verifizierung).
3. **Anmeldedaten:**
   - API-Schlüssel, auf die Drive API beschränken.
   - OAuth-Client-ID Typ **„Fernseher und Geräte mit eingeschränkter Eingabe“**
     (für PC und Android; liefert Client-ID + Client-Secret).
   - Optional für die Browser-Version: Client-ID Typ „Webanwendung“ mit der eigenen Domain.
4. Werte in `asynk-rpg/drive_config.json` eintragen (wird mit exportiert; im Spiel nicht
   angezeigt). Zum Testen auf einem Gerät: `user://drive_config.json` überschreibt sie.
5. Im Spiel: Google Drive → „Mit Google anmelden“. Die App zeigt einen Code und öffnet
   google.com/device; Code eingeben, Zugriff erlauben. Die Anmeldung bleibt gespeichert.

## Schnelltest mit echtem Google (nach der Einrichtung)

```
G:\A_Synk_1\godot-console.cmd --path asynk-rpg -s res://tests/drive_smoke.gd
```

Danach ganzes Spiel mit zwei Prozessen gegen echtes Google (nutzt die Anmeldung aus dem
Schnelltest): `ASYNK_DRIVE_REAL=1 tests/run_drive_test.sh` (auch mit `ASYNK_DRIVE_TEAM=1`).

Meldet an (Code im Browser), legt eine verschlüsselte Testdatei an, liest sie ohne
Anmeldung nur mit dem API-Schlüssel, überschreibt sie und prüft die neue Version.
Danach zwei Geräte/Fenster: Spiel eröffnen, Einladungscode schicken, beitreten.

## Grenzen / offen

- Cloud-Projekt `asynk-rpg` eingerichtet (2026-12-04, Status „Test“), Werte in
  `drive_config.json`. Schnelltest und Zwei-Prozess-Spiel (auch Team) gegen echtes Google
  bestanden. Zwei verschiedene Google-Konten/Geräte noch nicht von Hand getestet.
- Google sperrt anonyme Downloads (`alt=media` nur mit API-Schlüssel) zeitweise, wenn
  sehr oft abgefragt wird (403 „Sorry…“-Seite, im Test bei 0,5–1 s Takt). Dann wird
  mit dem eigenen Anmelde-Token gelesen. Im Spiel wird nur alle 20 s abgefragt.
- Godot 4.7.2: In `drive_smoke.gd` lieferte `v2 != ""` nach mehreren `await` ein
  `GDScriptFunctionState` statt `bool` (nicht nachgebaut); dort `is_empty()`.
- Godot 4.7.2 stürzte ab, wenn nach einer `await`-Kette ein Ausdruck wie
  `_session.state.current()["name"]` über zwei Zeilen im Format-Array stand; in
  `drive_sync.gd` deshalb erst in Variablen zerlegt.
- Codes werden von Hand geschickt (Messenger). Spätere Verbesserung: Push über kleinen Dienst.
- Browser: Token gilt eine Stunde, danach neu anmelden.
- Codes per Hand: `drive.file` erlaubt der App nur eigene Dateien; ohne kleinen Dienst
  (Relay/Push) gibt es keinen Weg, den Antwortcode automatisch zum Host zu bringen.
