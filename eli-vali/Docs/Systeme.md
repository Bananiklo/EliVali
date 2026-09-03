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
  - Linksklick freie Zelle → im Bau-Menü aktives Gebäude platzieren (`Building`
    mit einer eigenen `BuildingData`-Kopie) + `occupy`.
  - Linksklick belegte Zelle → Gebäude auswählen (gelbe Randmarkierung),
    Rechtsklick → abwählen.
  - Aktion `build_demolish` (Entf / X) → ausgewähltes Gebäude entfernen +
    `free_cell`; `refund_ratio` (Export, Default 0) erstattet
    `Building.get_cost() * refund_ratio` an `GameManager.money`.
  - `@export`: `building_scene` (die generische `Building.tscn`),
    `build_menu_path`, `refund_ratio`, `ground_mask`, Highlight-Farben.

### Gebäude als Datensystem (HT-E5)

Gebäude sind vollständig datengetrieben: ein Ressourcen-Typ, ein Katalog-Autoload,
eine generische Szene, sechs Test-Gebäude und eine Bau-Leiste.

- **`BuildingData`** (`Scripts/Buildings/BuildingData.gd`, `extends Resource`) –
  reine Datenbeschreibung eines Gebäudetyps, keine Logik. Felder:
  - Identität/UI: `id` (StringName), `display_name`, `sort_order`
    (Menü-Reihenfolge, aufsteigend).
  - Wirtschaft (HT-E6): `cost`, `level` (Start 1), `upgrade_cost`, `income`.
  - Bevölkerung (HT-E7/E10): `population_capacity`, `jobs`.
  - Zufriedenheit/Wissen (HT-E9/E11): `happiness` (darf negativ sein),
    `knowledge`.
  - Staat (HT-E13/E15): `state_capacity`, `unlock_level` (noch nicht erzwungen).
  - Darstellung: `mesh` (optional), `mesh_color` (Platzhalter-Würfel-Einfärbung).
- **`BuildingRegistry`** (Autoload, `Scripts/Buildings/BuildingRegistry.gd`,
  `class_name BuildingCatalog`) – lädt beim Start alle `.tres` aus
  `res://Data/Buildings/` (inkl. `.remap` für Exporte). API: `get_data(id)`
  (statt `get`, das `Object.get` überschreiben würde – analog `free_cell`),
  `get_all()` (Kopie, nach `sort_order` sortiert), `has(id)`, `count()`,
  `reload()`. Fehlender Ordner, falscher Typ, fehlende oder doppelte `id`
  erzeugen `push_warning`; eine fehlende `id` wird aus dem Dateinamen ergänzt.
- **`Building`** (`Scenes/Buildings/Building.tscn` + `Scripts/Buildings/Building.gd`,
  `extends Node3D`) – eine Szene für alle Gebäudetypen. Bezieht Mesh und Farbe aus
  der zugewiesenen `data` (Platzhalter-Würfel `0.8³`, wenn kein Mesh), setzt das
  Mesh mit der Unterkante auf `y = 0`. Signal `data_assigned(data)` für
  Wirtschafts-/Bevölkerungssysteme, `get_cost()` liefert die Baukosten.
- **`Data/Buildings/*.tres`** – 6 Test-Gebäude mit groben Platzhalter-Werten:
  Haus (Wohnraum), Büro (Einkommen + Jobs), Fabrik (viel Einkommen + viele Jobs,
  Happiness-Malus), Krankenhaus (Happiness), Schule (Happiness + Wissen),
  Regierung (Staatskapazität). Bewusst noch keine weiteren Gebäude.
- **`BuildMenu`** (`Scenes/UI/BuildMenu.tscn` + `Scripts/UI/BuildMenu.gd`,
  `extends CanvasLayer`) – Bau-Leiste unten mittig. Erzeugt pro
  `BuildingRegistry`-Eintrag einen Umschalt-Button (`ButtonGroup` = visuelles
  Feedback), das erste Gebäude ist vorausgewählt. Signal
  `building_selected(data)`, Getter `get_selected_data()`. Der `BuildController`
  hört darauf und platziert entsprechend.

Beim Platzieren erhält jede Instanz über `BuildingData.duplicate()` eine eigene
Kopie, damit spätere Pro-Gebäude-Zustände (Level/Upgrades, HT-E16) die geteilte
Katalog-Resource nicht verändern.

## Anknüpfungspunkte für spätere Säulen

- **Staatskapazität (HT-E13):** `GridManager.get_occupied_count()` liefert die
  Anzahl belegter Zellen.
- **Positions-/Synergie-Effizienz (HT-E14):** Nachbarschafts-Abfragen setzen auf
  dem `GridManager`-Zellzustand auf (noch nicht implementiert).
- **Wirtschaft (HT-E6):** `BuildingData.cost` / `income` / `upgrade_cost` stehen
  bereit; aktuell zieht das Platzieren noch kein Geld ab, nur der Abriss erstattet
  über `refund_ratio`.
- **Bevölkerung / Zufriedenheit / Wissen:** `BuildingData` trägt die Felder
  (`population_capacity`, `jobs`, `happiness`, `knowledge`); die Fach-Manager
  können über `BuildingRegistry` bzw. `Building.data_assigned` daran andocken.
- **Upgrades (HT-E16):** Jede `Building`-Instanz hat eine eigene `BuildingData`;
  `level` / `upgrade_cost` sind vorbereitet.

## Debug

`DebugOverlay` (Autoload, F3) zeigt den kompletten `GameState` live plus die
Zeile „Bebaut: n / 100" aus `GridManager.cell_changed`.

## Tests

Selbsttests als `SceneTree`-Skripte (Exit-Code 0 = bestanden):

- `Tests/GridCoordsTest.gd` – Grid-Koordinaten-Funktionen.
- `Tests/BuildingRegistryTest.gd` – Vollzähligkeit der 6 Test-Gebäude,
  Menü-Reihenfolge nach `sort_order`, Rollen-Plausibilität der Werte,
  Verhalten bei unbekannter `id`.

Ausführen: `Godot --headless --script res://Tests/<Name>.gd`
