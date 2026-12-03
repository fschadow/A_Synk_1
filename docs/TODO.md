# AsynkRPG – Todos

Stand: 2026-12-03. Quelle: Notizen des Nutzers (WhatsApp, 2026-12-02).

## Plan heute (2026-12-03)

1. [x] **Spielversion anzeigen** im Hauptmenü und in der LAN-Lobby (aus `application/config/version`).
2. [x] **LAN: „Bereit“-Haken** für Spieler, die nicht Host sind; Host sieht, wer fertig ist.
3. [x] **Tasten nur für den eigenen Charakter** (LAN/eigenes Gerät): Eingaben steuern nie den Charakter, der gerade dran ist, sondern nur den eigenen.
4. [x] **Verbindung beim Minimieren halten** (Android Pause / PC minimiert): kein Abbruch, sonst sauberer Wiederbeitritt.
5. [ ] **PC ↔ Android im LAN** testen (gleiche Version/`PROTOCOL` nötig, jetzt Netz 9; Version steht im Menü). Dabei auch Minimieren am Handy prüfen.

## Runde 2 (2026-12-03, alles geklärt)

- [ ] Bereit-Haken blockt den Start (alle verbundenen Spieler an anderen Geräten).
- [ ] Standardkarte (gemalte Karte) komplett entfernen; alte Spielstände darauf: „alte Karte – nicht ladbar“, löschbar.
- [ ] Host-Übernahme: fällt der Host weg, wird der nächste verbundene Spieler mit PC/Android (Spielerreihenfolge)
  Host; der alte Host kommt als Mitspieler zurück. Weitergespielt wird, bis ein getrennter Spieler dran ist.
- [ ] Abstimmung, wenn ein getrennter Spieler dran ist: Mehrheit der verbundenen Spieler, Gleichstand = warten;
  KI spielt, bis er zurück ist.
- [ ] Danach alles für alle Geräte bauen (Windows, Android, Web).

## Danach (größer)

6. [ ] **Schritte und Aktionen trennen** (eigenes Budget für Aktionen wie Sammeln/Abgeben statt Schritte).
   Entschieden (vorläufig): Aktionen = 1 + (PER+DEX)/5 über das Paar „Sammeln“ (Start 2, max. 5).
7. [ ] **Teams bilden** – vor dem Start (Lobby) und im laufenden Spiel.
   Entschieden: im Spiel per Anfrage + Annehmen (wie Handel), Verlassen jederzeit.
   Team teilt: gemeinsamen Sieg und Sicht/Nebel (kein gemeinsames Lager).
8. [ ] **Teammitglieder dürfen auf ein gemeinsames Feld.**
9. [ ] **Gleichzeitige Bewegungen** – nur innerhalb eines Teams: Team zieht gemeinsam,
   Runde des Teams endet, wenn alle „Zug beenden“ gedrückt haben (oder Zeit abläuft).
   Spieler ohne Team ziehen weiter nacheinander.
