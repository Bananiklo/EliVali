# Godot Projekt Regeln (eli-vali)

Diese Regeln gelten global für das gesamte Projekt und werden von allen Agenten (Skills) beachtet.

## Die Game-DNA: Strategisches State-Management
Das Spiel ist **kein** klassischer City-Builder, bei dem es nur um physische Wege-Effizienz geht. Es ist ein strategisches Puzzle, bei dem die Anordnung des Staates beeinflusst, wie gut alles funktioniert.
Der Core-Loop lautet:
`Bauen → Bevölkerung aufbauen → Bevölkerung beeinflusst Wissen & Wirtschaft → Staat optimieren → Wissen investieren → Gebäude & Staat verbessern → Kapazität wächst → Höheres Staatslevel → Weiter optimieren`

### Die 5 Hauptsäulen
1. **Bauen:** Grid-basiertes State Building. Gebäude werden platziert und gelevelt.
2. **Wirtschaft:** Gebäude erzeugen Nutzen, der Wachstum ermöglicht.
3. **Bevölkerung:** Zentraler Bestandteil der Wirtschaft und Motor für Wissensgenerierung.
4. **Wissen / Skill Tree:** Wissenspunkte verbessern den Staat (Gebäude, Kapazität, Einkommen).
5. **Langzeitprogression & Wettbewerb:** Es gibt keine einzige Win-Condition. Mehrere Leaderboards (Bevölkerung, Wirtschaft, Wissen, Staatslevel, Overall) treiben die Langzeitmotivation.

### Effizienz-Philosophie
Synergien statt kurzer Wege:
*Gut:* Wohnqualität + Bildung + passende Arbeitsplätze + Infrastruktur = glücklichere Bevölkerung = höhere Einnahmen = Wachstum.
*Schlecht:* Fabrik in schlechtem Wohngebiet = Unzufriedenheit = weniger Produktivität.

## Allgemeine Code-Konventionen
1. **Sprache:** Code-Bezeichner (Variablen, Funktionen, Dateinamen) auf **Englisch**. Kommentare und Dokumentation auf **Deutsch**.
2. **Dateinamen:** Szenen (`.tscn`) und zugehörige Skripte (`.gd`) in PascalCase (z.B. `PlayerCharacter.tscn`).
3. **Typisierung:** In GDScript wird strenge Typisierung bevorzugt (z.B. `var speed: float = 10.0` oder `func get_health() -> int:`).
4. **Referenzen:** Verwende `$NodeName` oder `%UniqueNodeName` für direkte Child-Referenzen. Vermeide tiefe Pfade wie `$"../../Node"`. Nutze Signale für Kommunikation nach oben (Child zu Parent).
5. **Architektur:** Datengetriebener Code wird bevorzugt. Werte, die die 5 Säulen beeinflussen, sollen flexibel konfigurierbar sein (z.B. Konstanten, Resource-Dateien).

## Singleplayer Struktur
Da das Spiel vorerst **kein Multiplayer** ist, muss nicht zwischen Client und Server getrennt werden. Die Spiellogik wird direkt in den entsprechenden Szenen und Skripten implementiert.

## GitHub Ticket Workflow
Tickets werden über GitHub Issues gemanagt und auf dem Kanban Board ("Eli-Vali") verwaltet. Agenten nutzen das `gh` CLI-Tool, um Tickets zu lesen und zu bearbeiten. Jeder Task muss sich in den Core-Loop und die 5 Säulen einordnen lassen.
