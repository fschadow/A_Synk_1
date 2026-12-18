# AsynkRPG – Todos

Stand: 2026-12-03. Quelle: Notizen des Nutzers (WhatsApp, 2026-12-02).

## Plan heute (2026-12-03)

1. [x] **Spielversion anzeigen** im Hauptmenü und in der LAN-Lobby (aus `application/config/version`).
2. [x] **LAN: „Bereit“-Haken** für Spieler, die nicht Host sind; Host sieht, wer fertig ist.
3. [x] **Tasten nur für den eigenen Charakter** (LAN/eigenes Gerät): Eingaben steuern nie den Charakter, der gerade dran ist, sondern nur den eigenen.
4. [x] **Verbindung beim Minimieren halten** (Android Pause / PC minimiert): kein Abbruch, sonst sauberer Wiederbeitritt.
5. [ ] **PC ↔ Android im LAN** testen (gleiche Version/`PROTOCOL` nötig, jetzt Netz 9; Version steht im Menü). Dabei auch Minimieren am Handy prüfen.

## Runde 2 (2026-12-03, alles geklärt)

- [x] Bereit-Haken blockt den Start (alle verbundenen Spieler an anderen Geräten).
- [x] Standardkarte (gemalte Karte) komplett entfernen; alte Spielstände darauf: „alte Karte – nicht ladbar“, löschbar.
- [x] Host-Übernahme: fällt der Host weg, wird der nächste verbundene Spieler mit PC/Android (Spielerreihenfolge)
  Host; der alte Host kommt als Mitspieler zurück. Weitergespielt wird, bis ein getrennter Spieler dran ist.
- [x] Abstimmung, wenn ein getrennter Spieler dran ist: Mehrheit der verbundenen Spieler, Gleichstand = warten;
  KI spielt, bis er zurück ist.
- [x] Danach alles für alle Geräte bauen (Windows, Android, Web).

## Runde 3 (Notizen 2026-12-03, erledigt 2026-12-03)

Handy/Bedienung:
10. [x] **Feldmenü (Dropdown im Spiel) öffnet per Tipp** (am Handy fehlt das). Karte ziehen funktioniert bereits.
11. [x] **Seitenmenü ausblendbar**: Knopf oben links am Menü blendet aus; ist es aus, erscheint oben
    rechts in der Ecke ein Knopf zum Einblenden.
12. [x] **„Du bist dran“-Hinweis**: Nachricht in der Bildschirmmitte + Pling; Pling im Seitenmenü abschaltbar.
13. [x] **Ruckler/Standbilder bei Bewegungen** prüfen und beheben (ohne Einfluss aufs Spiel; sonst nachfragen).
    Ursache: Nebel-Ebene wurde bei jedem Zug komplett geleert und neu gefüllt; jetzt nur geänderte Felder.
    Laufen als ein durchgehender Tween (keine Pause je Feld).

Sammeln/Rohstoffe:
14. [x] **Seltene Rohstoffe**: kein eigenes Vorkommen (Kristall) mehr, 5 % Drop-Chance bei jedem Sammeln
    (Bäume, Stein, Fischen, Schilf).
15. [x] **Erze**: kein eigenes Vorkommen mehr, 10 % Drop-Chance beim Sammeln an Stein.
16. [x] **Kräuter**: kein eigenes Vorkommen mehr, 10 % Drop-Chance beim Sammeln an Bäumen.
17. [x] **Bäume**: zufällig Äste oder Laub. Apfelbaum: zufällig Äste, Laub oder Obst; im Sommer 75 % Obst
    (Rest Äste/Laub je zur Hälfte).
18. [x] **Sammel-Text**: Gesammeltes erscheint einmal als Schrift über dem Kopf;
    bei seltenen/Erz/Kräutern deutlicher hervorgehoben + kurz Konfetti-Partikel.

Animation/Optik:
19. [x] **Bewegung Feld zu Feld halb so schnell** (doppelte Dauer).
20. [x] **Einfache Animationen für alle Aktionen** (wie Sammeln), wo passend tierspezifisch.
21. [x] **Pupillen folgen dem Cursor** (Charakter).

## Danach (größer)

6. [x] **Schritte und Aktionen trennen** (eigenes Budget für Aktionen wie Sammeln/Abgeben statt Schritte).
   Entschieden (vorläufig): Aktionen = 1 + (PER+DEX)/5 über das Paar „Sammeln“ (Start 2, max. 5).
7. [x] **Teams bilden** – vor dem Start (Lobby) und im laufenden Spiel.
   Entschieden: im Spiel per Anfrage + Annehmen (wie Handel), Verlassen jederzeit.
   Team teilt: gemeinsamen Sieg und Sicht/Nebel (kein gemeinsames Lager).
8. [x] **Teammitglieder dürfen auf ein gemeinsames Feld.**
9. [x] **Gleichzeitige Bewegungen** – nur innerhalb eines Teams: Team zieht gemeinsam,
   Runde des Teams endet, wenn alle „Zug beenden“ gedrückt haben (oder Zeit abläuft).
   Spieler ohne Team ziehen weiter nacheinander.

## Offen (Stand 2026-12-18)

- [ ] Siegbedingung Abenteuer festlegen (Entscheidung Nutzer, siehe VORSCHLAEGE.md)
- [ ] Gegner blockieren Felder? (Entscheidung)
- [ ] Mehrere Brücken je Dorf? (Entscheidung)
- [ ] Ruf-Verteilung Bauprojekte (2 je Beteiligtem) vom Nutzer bestätigen lassen
- [ ] Handy-Bedienung für Hover/Schwebetext (bisher nur PC)
- [ ] Brückengrafik und Anzeige, warum ein Fluss nur 1 Schritt kostet
- [ ] KI: Kampf, Bauen und Werkzeuge beibringen
- [ ] Tests für neue Anzeigen (Gegner, Toasts, Banner)
- [ ] Ursache von „N resources still in use at exit“ bei Szenen-Tests prüfen
- [ ] Balancing (Gegnerwerte, Kosten, Ertrag) nach Spieltests
