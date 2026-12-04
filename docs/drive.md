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
4. Werte in `asynk-rpg/drive_config.json` eintragen (wird mit exportiert) oder im Spiel
   unter Google Drive → „Einrichtung“ (gilt nur für dieses Gerät).
5. Im Spiel: Google Drive → „Mit Google anmelden“. Die App zeigt einen Code und öffnet
   google.com/device; Code eingeben, Zugriff erlauben. Die Anmeldung bleibt gespeichert.

## Grenzen / offen

- Mit echtem Google-Konto noch nicht getestet (Cloud-Projekt fehlt). Geprüft: kompletter
  Google-Codepfad gegen den Nachbau, echte Google-Endpunkte antworten wie erwartet
  (ungültiger Schlüssel/Client werden sauber gemeldet).
- Godot 4.7.2 stürzte ab, wenn nach einer `await`-Kette ein Ausdruck wie
  `_session.state.current()["name"]` über zwei Zeilen im Format-Array stand; in
  `drive_sync.gd` deshalb erst in Variablen zerlegt.
- Keine Teams im Drive-Spiel (Team-Züge laufen gleichzeitig, das passt nicht zur
  fortlaufenden Zugnummer). Keine Zugzeit.
- Codes werden von Hand geschickt (Messenger). Spätere Verbesserung: Push über kleinen Dienst.
- Spieler, der nicht mehr zieht, hält das Spiel an (noch kein „KI übernimmt“ im Drive-Spiel).
- Browser: Token gilt eine Stunde, danach neu anmelden.
- Wer einen Code kennt, kann die Datei lesen (lange zufällige ID; Inhalte unverschlüsselt).
