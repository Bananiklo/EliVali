---
name: pract
description: Führt einen vollständigen Feature-Zyklus durch sequenzielle Sub-Agenten aus. (Godot Version)
---

# /pract — Godot Entwicklungs-Orchestrator

Führe einen vollständigen Feature-Zyklus durch. Kein Agent startet bevor der vorherige fertig ist.
**Das Ticket darf erst als Done markiert werden, nachdem Eli/Vali explizit bestätigt hat.**

## Ablauf
1. **PLAN (architect)**: Ticket analysieren, Teilschritte festlegen (nutze `pro` Modell).
2. **ACT (game-dev)**: Code (Szenen, GDScript) schreiben.
3. **CHECK (gdscript-reviewer)**: Code Review (Typisierung, Godot-Konventionen).
4. **CONFIRM**: ⚠️ **PFLICHT-STOP**: Warte auf die Freigabe des Users im Chat!
5. **TRANSFER (doc-writer)**: Doku aktualisieren und Ticket auf Done setzen.
