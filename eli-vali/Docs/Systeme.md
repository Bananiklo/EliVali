# Systeme – Überblick

Kurzdoku der bereits implementierten Systeme und wie sie in die 5 Säulen und
den Core-Loop passen. Wird pro Epic ergänzt.

## Säule „Bauen"

### Spielwelt & Kamera (HT-E3)

- **`Scenes/World/World.tscn`** – Hauptszene. Enthält `WorldEnvironment`
  (prozeduraler Sky, Ambient) und ein `DirectionalLight3D` für eine neutrale,
  gleichmäßige Ausleuchtung auf dem Mobile-Renderer.
- **`StateGround`** (`Scripts/World/StateGround.gd`) – flache Bodenfläche
  (`area_size`, Default 10) mit dünnem Box-Collider auf **Physik-Layer 1** und
  gelbem Randrahmen. Der Collider ist die Zieloberfläche für alle Bau-Raycasts.
  Gruppe `state_ground`, Methode `get_area_extent()`.
- **`CameraRig`** (`Scripts/World/CameraRig.gd`) – RTS-Kamera. Pan per
  `camera_pan_*` (WASD/Pfeile) und Bildschirmrand, Zoom per Mausrad und
  Magnify-Gesture. Pan wird auf die Gebietsgrenze geclampt (Extent vom
  `StateGround`), Zoom auf `min_zoom`/`max_zoom`. Alle Kennwerte `@export`.

### Grid- & Bausystem (HT-E4)

- **`GridManager`** (Autoload, `Scripts/Core/GridManager.gd`,
  `class_name GridState`) – reines Datengrid. Hält belegte Zellen als
  `Dictionary` (`Vector2i → Gebäude-Node`); ein fehlender Schlüssel bedeutet
  „frei". Der Manager enthält bewusst keine Bau-Logik und instanziiert nichts.
  - Konstanten: `GRID_SIZE = 10`, `CELL_SIZE = 1.0`, `CELL_COUNT = 100`,
    `INVALID_CELL = Vector2i(-1, -1)`. `CELL_SIZE` passt zu
    `StateGround.area_size = GRID_SIZE * CELL_SIZE`.
  - Zustands-API: `is_valid_cell`, `is_free`, `get_cell_state`,
    `occupy(cell, building)`, `free_cell(cell)`, `get_building(cell)`,
    `get_building_cell(building)`, `get_occupied_count()`, `reset_grid()`.
  - Koordinaten-Helper (statisch, seiteneffektfrei, in `GridCoordsTest`
    getestet): `half_extent()`, `world_to_cell(pos)` (liefert `INVALID_CELL`
    außerhalb des Grids), `cell_to_world(cell)` (Zellmittelpunkt, y = 0). Das
    Grid ist um den Ursprung zentriert.
  - Signal: `cell_changed(cell: Vector2i, state: CellState)` bei jeder
    Belegung/Freigabe.
- **`BuildController`** (`Scripts/World/BuildController.gd`, Node in `World.tscn`)
  – die gesamte Maus-Interaktion. Raycast Kamera → Boden → Zelle, dann:
  - Hover-Highlight (grün = frei, rot = belegt), kein Highlight außerhalb.
  - Linksklick freie Zelle → `BuildingPlaceholder` platzieren + `occupy`.
  - Linksklick belegte Zelle → Gebäude auswählen (gelbe Randmarkierung),
    Rechtsklick → abwählen.
  - Aktion `build_demolish` (Entf / X) → ausgewähltes Gebäude entfernen +
    `free_cell`; `refund_ratio` (Export, Default 0) erstattet einen Anteil der
    Baukosten an `GameManager.money`.
- **`BuildingPlaceholder`** (`Scenes/Buildings/BuildingPlaceholder.tscn`) –
  grauer Würfel als Platzhalter für ein Wohnhaus. Nur ein Feld `@export cost`
  (aktuell 0). Wird in HT-E5 durch `BuildingData`-getriebene Gebäude ersetzt.

## Anknüpfungspunkte für spätere Säulen

- **Staatskapazität (HT-E13):** `GridManager.get_occupied_count()` liefert die
  Anzahl belegter Zellen.
- **Positions-/Synergie-Effizienz (HT-E14):** Nachbarschafts-Abfragen setzen auf
  dem `GridManager`-Zellzustand auf (noch nicht implementiert).
- **Wirtschaft (HT-E6):** Baukosten/Rückerstattung laufen über
  `BuildController` bzw. künftig `BuildingData`; `refund_ratio` ist der erste
  konfigurierbare Balancing-Parameter.

## Debug

`DebugOverlay` (Autoload, F3) zeigt den kompletten `GameState` live plus die
Zeile „Bebaut: n / 100" aus `GridManager.cell_changed`.

## Tests

`Tests/GridCoordsTest.gd` – Selbsttest der Grid-Koordinaten-Funktionen.
Ausführen: `Godot --headless --script res://Tests/GridCoordsTest.gd`
(Exit-Code 0 = bestanden).
