# AsynkRPG – Roadmap

Stand: 2026-11-29. Grundlage ist der Mega-Prompt (Spielkonzept) und die Absprachen danach.

## Umgesetzt

- **Welt:** Hex-Karte (Godot-Koordinaten + Umrechnung `HexCoord` auf axial/kubisch),
  Kartengenerator mit Seed, 5 Vorlagen, 4 Größen, gemalte Standardkarte.
- **Gelände:** Wiese, Strand, Meer in 4 Tiefen, Teich, See, Fluss (mit Fließrichtung),
  Wald, dichter Wald, Hügel, Gebirge, Sumpf, Wüste, Tundra – jeweils mit Schrittkosten.
- **Jahreszeiten:** Wechsel alle N Runden, Gelände bleibt, Darstellung wechselt;
  Schwimmen nur im Sommer, Zufrieren je nach Winterhärte, Ertrag je Jahreszeit.
- **Wetter:** Sonne, Regen, Sturm, Schnee, Schneesturm, Nebel, Dürre – Wirkung je Gelände.
- **Charakter:** 7 Attribute, Dual-Attribut-System (21 Paare, `data/attributes.json`),
  Bewegung = END+DEX, Tragen = STR+END, Sicht = PER+INT, Diplomatie = CHA+WIL.
  Optischer Charaktergenerator (Tierart als Herkunft mit kleinem Bonus, Fell, Kleidung).
- **Rohstoffe:** Holz, Äste, Obst, Laub, Stein, Fisch, Kräuter, Erz, Fasern, Seltenes;
  Lager (Zelt) am Startfeld; Wald wächst nach, solange er nicht ganz abgeholzt ist.
- **Tierstämme:** 8 Arten (Fuchs, Dachs, Hase, Bär, Igel, Eule, Rabe, Biber), mehrere
  Stämme pro Art, Beziehung pro Spieler, Geschenke, Bedürfnisse je Jahreszeit, Handel,
  Aufträge, Produktion bei Bündnis (`data/tribes.json`).
- **Begleiter:** einer pro Spieler, ab „vertraut“, jede Art mit eigener Fähigkeit.
- **Nebel des Krieges** pro Spieler.
- **Mehrspieler:** Hotseat, LAN (Host prüft alle Züge, Wiederbeitritt, KI-Vertretung),
  mehrere Spielstände, jeder Spielstand lokal oder im LAN fortsetzbar.

## Geplant: Gebäude, Lagerstätten, Werkzeuge, Fahrzeuge

Für viele davon braucht man die Unterstützung bestimmter Stämme (Beziehung mindestens
„freundlich“ oder ein Bündnis). Vorschlag zur Zuordnung – noch nicht festgelegt:

| Vorhaben | Art | Braucht Hilfe von | Idee |
|---|---|---|---|
| Lagerstätten / Lagerhaus | Gebäude | Dachs (Gruben, Keller) | mehr Platz, Vorräte halten über den Winter |
| Werkstatt | Gebäude | Bär (Handwerk) | Werkzeuge herstellen |
| Sammelstation / Jagdlager | Gebäude | Hase (Sammeln) | produziert Kräuter/Obst pro Runde |
| Handelsplatz | Gebäude | Fuchs (Kontakte) | Handel mit entfernten Stämmen |
| Bibliothek / Sternwarte | Gebäude | Rabe, Eule (Wissen) | Forschung, Wettervorhersage |
| Axt, Spitzhacke, Angel, Sichel | Werkzeug | Bär / Dachs | mehr Ertrag pro Aktion |
| Boot | Fahrzeug | **Biber** | Seen und seichtes Meer befahren, mehr Fisch |
| Brücke | Bauwerk | **Biber** | Fluss kostet nur noch 1 Schritt |
| Bollerwagen | Fahrzeug | Dachs oder Bär | deutlich mehr Tragekapazität, langsamer im Gelände |
| Schlitten | Fahrzeug | Bär | schnell über Schnee und Eis |

Regeln dazu (Vorschlag): Bauen kostet Rohstoffe + Schritte, Gebäude arbeiten rundenbasiert
weiter (auch wenn der Spieler offline ist), Werkzeuge nutzen sich ab.

## Weitere offene Punkte aus dem Mega-Prompt

- **Spezialisierungen** (Wildnishüter, Wissender, Erbauer, Diplomat, Krieger, Wanderer)
  als kombinierbare Fortschritts-Pfade; Attribute im Spielverlauf steigern.
- **Kampf** (taktisch, rundenbasiert), Konflikte mit Stämmen.
- **Forschung** und langfristiger Fortschritt.
- **Ruinen und besondere Orte** (Entdeckung über PER+INT).
- **Asynchroner Mehrspieler:** zuerst die Google-Drive-Variante testen (Zugdateien),
  später ggf. ein Server. Die Spiellogik ist darauf vorbereitet (Züge sind Daten,
  Regeln deterministisch, Spieldaten als JSON).
- **Browser-Version:** Grundgerüst vorhanden (WebSocket/TLS, eingebauter HTTPS-Server),
  wird fertiggestellt, wenn der Rest steht.
- **Balancing:** Attributwerte, Beziehungspunkte, Produktionsmengen nach Tests nachjustieren.
