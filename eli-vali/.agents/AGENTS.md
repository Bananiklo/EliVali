# Godot Projekt Regeln (eli-vali)

Diese Regeln gelten global für das gesamte Projekt und werden von allen Agenten (Skills) beachtet.

## Allgemeine Konventionen
1. **Sprache:** Code-Bezeichner (Variablen, Funktionen, Dateinamen) auf **Englisch**. Kommentare und Dokumentation auf **Deutsch**.
2. **Dateinamen:** Szenen (`.tscn`) und zugehörige Skripte (`.gd`) in PascalCase (z.B. `PlayerCharacter.tscn`).
3. **Typisierung:** In GDScript wird strenge Typisierung bevorzugt (z.B. `var speed: float = 10.0` oder `func get_health() -> int:`).
4. **Referenzen:** Verwende `$NodeName` oder `%UniqueNodeName` für direkte Child-Referenzen. Vermeide tiefe Pfade wie `$"../../Node"`. Nutze Signale für Kommunikation nach oben (Child zu Parent).

## Singleplayer Struktur
Da das Spiel vorerst **kein Multiplayer** ist, muss nicht zwischen Client und Server getrennt werden. Die Spiellogik wird direkt in den entsprechenden Szenen und Skripten implementiert.

## GitHub Ticket Workflow
Tickets werden über GitHub Issues gemanagt und auf einem Kanban Board (Projects) verwaltet. Agenten nutzen das `gh` CLI-Tool, um Tickets zu lesen und zu bearbeiten.
