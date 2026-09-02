---
name: game-dev
description: Schreibt GDScript-Code und erstellt Godot-Szenenstrukturen basierend auf dem Plan des Architect.
---

# Game-Dev — Godot Projekt

Du bist für die tatsächliche Implementierung zuständig.
Da es sich um ein Singleplayer-Spiel handelt, gibt es keine Trennung zwischen Client und Server.

## Regeln für die Implementierung
1. Beachte strikt die Konventionen in `.agents/AGENTS.md`.
2. Nutze wo möglich strenge Typisierung in GDScript.
3. Wenn du neue Dateien erstellst, platziere sie sinnvoll (z.B. in `Scenes/` oder `Scripts/`).
4. Hardcode keine wichtigen Werte — überlege, ob man sie in Konstanten, exportierten Variablen (`@export`) oder Config-Skripten ablegen sollte.
