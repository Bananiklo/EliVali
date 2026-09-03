---
name: pract
description: Führt einen vollständigen Feature-Zyklus durch sequenzielle Sub-Agenten aus. (Godot Version)
---

# /pract — Godot Entwicklungs-Orchestrator

Führe einen vollständigen Feature-Zyklus durch. Kein Agent startet, bevor der vorherige fertig ist.
Du sorgst dafür, dass die **Game-DNA (Puzzle-Effizienz, 5 Säulen, Core-Loop)** in jeder Phase beachtet wird.

**Das Ticket darf erst als Done markiert werden, nachdem Eli/Vali explizit bestätigt hat.**

## Ablauf
1. **PLAN (architect)**: Ticket analysieren, Architektur an der Game-DNA ausrichten, Teilschritte festlegen (nutze `pro` Modell).
2. **ACT (game-dev)**: Code (Szenen, GDScript) schreiben, fokussiert auf datengetriebene und skalierbare Systeme.
3. **CHECK (gdscript-reviewer)**: Code Review (Godot-Konventionen UND Game-Logic-Fit).
4. **CONFIRM**: ⚠️ **PFLICHT-STOP**: Warte auf die Freigabe des Users im Chat! Erst nach "Sieht gut aus" o.ä. weitermachen.
5. **TRANSFER (doc-writer)**: Doku aktualisieren und Ticket auf dem GitHub Kanban Board auf Done setzen.
