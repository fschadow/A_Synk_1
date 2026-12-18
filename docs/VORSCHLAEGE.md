# Vorschläge für die offenen Punkte

Stand: 2026-11-29. Zu jedem Punkt: Idee, konkreter Vorschlag, offene Entscheidungen
(★ = meine Empfehlung), grober Aufwand. Reihenfolge am Ende.

---

## Offene Entscheidungen (Stand 2026-12-18)

Bitte beantworten (Vorschlag ★):
- **Siegbedingung Abenteuer** (aktuell „none“): z. B. alle Schattenwesen besiegt ★, oder Ruine erreicht, oder Rundenlimit.
- **Blockieren Gegner Felder?** Ja (nicht betretbar, solange sie leben) ★ oder nur Kampf bei Berührung.
- **Mehrere Brücken je Dorf?** Eine je Dorf ★ oder beliebig viele.
- **Ruf bei Bauprojekten:** 2 je Beteiligtem, verteilt – nur Annahme; bestätigen oder ändern.
- **Handy-Bedienung für Hover/Schwebetext:** Tipp-Info ★ oder Langdruck.
- **Balancing** (Gegnerwerte, Kosten, Ertrag): nach Spieltests; vorher nichts ändern.
- **Idee Heimlichkeit (später):** Fähigkeit „verstohlen“ könnte erlauben, unbemerkt an einem Gegnerfeld vorbeizukommen (derzeit sperren Gegner Felder vollständig).

---

## 1. Fortschritt und Spezialisierungen

**Idee:** Der Charakter wächst durch das, was er tut – ohne starre Klassen.

**Vorschlag:**
- Jede Aktion gibt **Erfahrung auf das passende Attribut-Paar** (Laufen → END+DEX,
  Tragen voller Lasten → STR+END, Erkunden neuer Felder → PER+INT, Geschenke/Aufträge →
  CHA+WIL, Abbauen → STR+DEX …). Alle X Erfahrungspunkte auf einem Paar: +1 auf eines der
  beiden Attribute (Spieler wählt). Das passt direkt zum Dual-Attribut-System.
- **Spezialisierungen** als Pfade mit je 3 Stufen, frei kombinierbar (höchstens 2–3
  gleichzeitig aktiv). Freigeschaltet durch Paar-Werte + Taten:
  - *Wanderer* (END+DEX, 50 Felder erkundet): Stufe 1 Wald kostet 1 weniger, Stufe 2 +1 Schritt, Stufe 3 Gebirge passierbar im Schneesturm
  - *Wildnishüter* (WIL+PER, 3 Stämme freundlich): Begleiter-Fähigkeit stärker, 2. Begleiter auf Stufe 3
  - *Erbauer* (STR+INT, 5 Bauwerke): Bauen billiger, Fahrzeuge
  - *Diplomat* (CHA+WIL, 1 Bündnis): Geschenke +25 %, Bedürfnisse sichtbar eine Jahreszeit früher
  - *Wissender* (INT+WIL, 2 Ruinen erforscht): Wettervorhersage, Forschung schneller
  - *Krieger* (STR+DEX, 3 Kämpfe gewonnen): Kampfboni, Schutz für Begleiter
- Daten in `data/specializations.json`.

**Entscheidungen:** Erfahrung pro Paar ★ oder klassische Level? Wie viele Pfade gleichzeitig (2 ★ / 3 / alle)?
**Aufwand:** mittel.

## 2. Kampf

**Idee:** Kämpfe sind selten, taktisch und mit den Tieren verwoben – kein Abschlachten von Tieren
(die sind Völker). Gegner sind z. B. **Plagen und Naturgefahren**: Wildschweinrotten?
Lieber neutral: *Wildlinge* (verwilderte Geister), *Schattenwesen aus Ruinen*, Sturmgeister im Winter.

**Vorschlag:**
- Rundenbasiert auf einem kleinen Hex-Ausschnitt um den Ort des Kampfes (z. B. 7 Felder),
  Spieler + Begleiter + ggf. verbündete Stammeskrieger gegen 1–3 Gegner.
- Werte aus Paaren: Angriff STR+DEX, Verteidigung END+WIL, Initiative DEX+PER, Ausweichen DEX+PER.
- Ausgang deterministisch aus Seed + Zügen (für LAN/asynchron wichtig), kein Echtzeit-Zufall.
- Verlieren = zurück ins Lager, Teil des Inventars verloren; kein Tod.
- Stämme können um Hilfe bitten („Schattenwesen bedrohen unser Dorf“) → Auftrag mit Kampf.

**Entscheidungen:** Wer/was sind die Gegner? ★ Naturgefahren/Schattenwesen. Eigener Kampfbildschirm oder direkt auf der Karte ★ (Karte, Ausschnitt hervorgehoben)?
**Aufwand:** groß.

## 3. Forschung

**Vorschlag:**
- Forschungsbaum mit ~15 Einträgen in 3 Zweigen: *Handwerk* (Werkzeuge, Bauwerke),
  *Natur* (Ertrag, Wetter, Jahreszeiten), *Gemeinschaft* (Diplomatie, Handel, Begleiter).
- Forschungspunkte entstehen pro Runde aus INT+WIL, im Lager mit Bibliothek mehr,
  durch Ruinen und Raben-/Eulenstämme (Bündnis) zusätzlich.
- Manche Einträge brauchen einen Stamm: z. B. *Bootsbau* nur mit Biber freundlich.

**Entscheidungen:** Forschung pro Spieler ★ oder gemeinsam? Kosten in Punkten ★ oder in Rohstoffen?
**Aufwand:** mittel.

## 4. Ruinen und besondere Orte

**Vorschlag:**
- Generator setzt pro Karte einige Orte: Ruinen, alte Steinkreise, Quellen, Bienenwälder,
  Bärenhöhlen, Schiffswrack an der Küste. Manche verborgen (nur mit PER+INT ≥ X sichtbar).
- Erkunden kostet Schritte, Ergebnis aus Seed: seltene Rohstoffe, Forschungspunkte,
  Kartenstücke (deckt Gegend auf), manchmal ein Kampf (Schattenwesen).
- Raben wollen Funde aus Ruinen (Bedürfnisse/Aufträge daran koppeln).

**Entscheidungen:** Einmalig pro Spieler ★ oder pro Welt (wer zuerst kommt)?
**Aufwand:** klein–mittel.

## 5. Gebäude, Lagerstätten, Werkzeuge, Fahrzeuge

(Liste mit Stammes-Abhängigkeiten in `docs/ROADMAP.md`.)

**Vorschlag:**
- **Bauen** auf eigenem oder freiem Feld nahe dem Lager: Rohstoffe + Schritte, manche nur
  mit Hilfe eines Stammes (Beziehung ≥ freundlich, Biber für Boot/Brücke usw.).
- Gebäude arbeiten **rundenbasiert** weiter (Sammelstation erzeugt Kräuter, Lagerhaus
  schützt Vorräte im Winter vor Verderb).
- **Werkzeuge** als Inventar-Gegenstände mit Haltbarkeit: Axt (+1 Holz), Spitzhacke (+1 Stein/Erz),
  Angel (+1 Fisch), Sichel (+1 Fasern/Kräuter).
- **Fahrzeuge:** Boot (Seen/seichtes Meer befahrbar), Bollerwagen (+10 Tragen, aber Wald/Gebirge
  +1 Schritt), Schlitten (Schnee/Eis 1 Schritt). Bau braucht Holz, Fasern, Erz.
- Optional: **Verderb** von Obst/Fisch ohne Lagerhaus (macht Gebäude wertvoll).

**Entscheidungen:** Verderb ja/nein? Gebäude nur am Lager ★ oder überall (Außenposten)?
**Aufwand:** groß (in Etappen: Werkzeuge → Lagerhaus/Station → Fahrzeuge).

## 6. Asynchroner Mehrspieler (Google Drive)

**Vorschlag (Drive-Variante zum Testen):**
- Ein Spiel = ein geteilter Drive-Ordner mit `game.json` (Einstellungen, Startstand) und
  einer Zugdatei je Runde und Spieler (`r12_p2.json` mit der Zugliste).
- Wer dran ist, lädt die neuen Zugdateien, spielt sie nach (die Regeln sind deterministisch),
  macht seinen Zug, lädt seine Datei hoch. Kein Server nötig.
- Prüfung: Jeder spielt alle Züge selbst nach; Prüfsumme des Spielstands in jeder Datei
  erkennt Abweichungen/Schummeln.
- Benachrichtigung: zuerst „aktualisieren“-Knopf, später Push über einen kleinen Dienst.
- Später: Server mit derselben Spiellogik (JSON-Daten liegen dafür schon vor).

**Stand 2026-12-04:** umgesetzt (reihum, eine Datei pro Gerät, Codes per Hand), siehe `drive.md`. Seit 9b8a5d4 auch verschlüsselt, Frist + KI-Vertretung, Teams nacheinander. Offen: Test mit echtem Google-Konto, Push.
**Aufwand:** mittel (OAuth/Drive-Anbindung ist der aufwendigste Teil; ein Platzhalter existiert).

## 7. Browser-Version

**Stand:** WebSocket/TLS für alle, eingebauter HTTPS-Server, Web-Export – nicht im Browser getestet.

**Vorschlag:** Wenn der Rest steht: im Browser durchtesten, Zertifikat-Hinweis für
Mitspieler (einmal „trotzdem fortfahren“), Spielstände im Browser, Touch-Bedienung.
**Aufwand:** klein–mittel.

## 8. Balancing und Kleinigkeiten

- Attribut-Formeln, Beziehungspunkte, Produktionsmengen nach Testspielen nachjustieren.
- **Handel mit Spielern:** zurzeit über jede Entfernung. Optionen: so lassen ★ (Boten-Idee),
  nur bei ≤ 3 Feldern Abstand, oder per Boten-Rabe mit 1–2 Runden Verzögerung.
- Angebote verfallen nach X Runden (Vorschlag: 5).
- KI etwas klüger: sammelt gezielt, was sie für Bedürfnisse/Aufträge braucht.
- Minikarte / Übersichtskarte für große Welten.

---

## Empfohlene Reihenfolge

1. **Ruinen und besondere Orte** (klein, macht Erkunden sofort spannender)
2. **Fortschritt und Spezialisierungen** (Herz des Charakter-Systems)
3. **Werkzeuge → Gebäude → Fahrzeuge** (nutzt Stämme und Rohstoffe)
4. **Forschung** (verbindet 2 und 3)
5. **Kampf** (braucht Spezialisierungen und Ruinen)
6. **Asynchron über Google Drive**, danach **Browser-Version** und Balancing
