# Systeme – Überblick

Kurzdoku der bereits implementierten Systeme und wie sie in die 5 Säulen und
den Core-Loop passen. Wird pro Epic ergänzt.

## Säule „Bauen"

### Spielwelt & Kamera (HT-E3)

- **`Scenes/World/World.tscn`** – Hauptszene. Enthält `WorldEnvironment`
  (prozeduraler Sky, Ambient) und ein `DirectionalLight3D` für eine neutrale,
  gleichmäßige Ausleuchtung auf dem Mobile-Renderer.
- **`CityMap`** (`Scenes/World/citybuildkarte.glb`) – die Hauptmap und alleinige
  Optik der Spielwelt: Boden-Platform, Randrahmen (`BuildBorder`), Bau-Kacheln
  (`BuildTiles`) sowie dekorative Bäume und Felsen (`Environment`). Die
  Baufläche reicht von -6 bis +6 auf X/Z und deckt sich damit exakt mit dem
  12×12-Grid. Die GLB bringt **keine** Kollision mit – der Raycast-Boden bleibt
  `StateGround`.
- **`StateGround`** (`Scripts/World/StateGround.gd`) – flache Bodenfläche mit
  dünnem Box-Collider auf **Physik-Layer 1**; der Collider ist die
  Zieloberfläche für alle Bau-Raycasts. In `World.tscn` auf `area_size = 12`
  gesetzt und mit `show_visuals = false` betrieben (Boden-Mesh und Randrahmen
  aus, da `CityMap` die Optik liefert). Gruppe `state_ground`, Methode
  `get_area_extent()`.
- **`CameraRig`** (`Scripts/World/CameraRig.gd`) – RTS-Kamera. Pan per
  `camera_pan_*` (WASD/Pfeile) und Bildschirmrand, Zoom per Mausrad und
  Magnify-Gesture. Pan wird auf die Gebietsgrenze geclampt (Extent vom
  `StateGround`), Zoom auf `min_zoom`/`max_zoom`. Alle Kennwerte `@export`.

### Grid- & Bausystem (HT-E4)

- **`GridManager`** (Autoload, `Scripts/Core/GridManager.gd`,
  `class_name GridState`) – reines Datengrid. Hält belegte Zellen als
  `Dictionary` (`Vector2i → Gebäude-Node`); ein fehlender Schlüssel bedeutet
  „frei". Der Manager enthält bewusst keine Bau-Logik und instanziiert nichts.
  - Konstanten: `GRID_SIZE = 12`, `CELL_SIZE = 1.0`, `CELL_COUNT = 144`,
    `INVALID_CELL = Vector2i(-1, -1)`. `GRID_SIZE * CELL_SIZE` passt zu
    `StateGround.area_size` und zur Baufläche der `citybuildkarte.glb`.
  - Zustands-API: `is_valid_cell`, `is_free`, `get_cell_state`,
    `occupy(cell, building)`, `free_cell(cell)`, `get_building(cell)`,
    `get_building_cell(building)`, `get_occupied_count()`,
    `get_occupied_cells()`, `reset_grid()`, `get_neighbours(cell, mode)`.
  - Mehrfeld-Belegung (HT-E17, Sonderfall Rathaus): `is_area_free(origin, size)`,
    `occupy_area(origin, size, building)` (alles-oder-nichts), `free_area(origin,
    size)`, statisch `cells_in_area(origin, size)` / `area_to_world(origin,
    size)`. Ein Mehrfeld-Gebäude steht mit demselben Node in mehreren Zellen;
    `get_all_buildings()` entdoppelt es (sonst würden Kapazitäts-/Happiness-/
    Job-Summen es mehrfach zählen). In `GridAreaTest` getestet.
  - Koordinaten-Helper (statisch, seiteneffektfrei, in `GridCoordsTest`
    getestet): `half_extent()`, `world_to_cell(pos)` (liefert `INVALID_CELL`
    außerhalb des Grids), `cell_to_world(cell)` (Zellmittelpunkt, y = 0). Das
    Grid ist um den Ursprung zentriert.
  - Nachbarschafts-Abfrage (HT-E14, HT-47/#63, in `GridNeighboursTest`
    getestet): `get_neighbours(cell, mode)` liefert die belegten Nachbarzellen
    von `cell` als `Array[Neighbour]`; unbelegte oder außerhalb liegende
    Nachbarn tauchen im Ergebnis gar nicht auf. `mode` (`NeighbourMode.FOUR`
    für Himmelsrichtungen, `NeighbourMode.EIGHT` inkl. Diagonalen, Default
    `DEFAULT_NEIGHBOUR_MODE = EIGHT`) wählt zwischen den Konstanten
    `NEIGHBOUR_OFFSETS_4`/`NEIGHBOUR_OFFSETS_8`. `Neighbour` (innere Klasse)
    ist eine reine Werteklasse mit `cell: Vector2i` und `building: Node` –
    keine Synergie-/Effektlogik. `building` bleibt ein roher `Node`, da der
    GridManager `Building`/`BuildingData` bewusst nicht kennt; Aufrufer casten
    selbst (`(neighbour.building as Building).data.id`).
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
    `Building.get_cost() * refund_ratio` an `GameManager.money`. Gebäude mit
    `BuildingData.demolishable == false` (Rathaus, HT-E17) prallen mit
    `Toast`-Hinweis ab.
  - Beim Start stellt `_place_initial_town_hall()` das einzigartige Rathaus
    (`id &"town_hall"`) mittig als 2×2 ins Grid (`occupy_area`), ohne Baukosten
    und ohne Kapazitätsprüfung – es ist die Quelle der Staatskapazität.
  - `@export`: `building_scene` (die generische `Building.tscn`),
    `build_menu_path`, `refund_ratio`, `ground_mask`, Highlight-Farben.

### Gebäude als Datensystem (HT-E5)

Gebäude sind vollständig datengetrieben: ein Ressourcen-Typ, ein Katalog-Autoload,
eine generische Szene, sechs Test-Gebäude und eine Bau-Leiste.

- **`BuildingData`** (`Scripts/Buildings/BuildingData.gd`, `extends Resource`) –
  reine Datenbeschreibung eines Gebäudetyps, keine Logik. Felder:
  - Identität/UI: `id` (StringName), `display_name`, `sort_order`
    (Menü-Reihenfolge, aufsteigend), `player_buildable` (im Bau-Menü wählbar,
    Default `true`), `demolishable` (abreißbar, Default `true`) – das Rathaus
    (HT-E17) setzt beide auf `false`.
  - Wirtschaft (HT-E6): `cost`, `level` (Start 1), `upgrade_cost`, `income`.
  - Bevölkerung (HT-E7/E10): `population_capacity` (Wohnraum, HT-E7), `jobs`
    (Arbeitsplätze, ab HT-E10 ausgewertet).
  - Zufriedenheit/Wissen (HT-E9/E11): `happiness` (darf negativ sein),
    `knowledge`.
  - Staat (HT-E13/E15): `state_capacity_cost` (Verbrauch an Staatskapazität, fast
    alle Gebäude), `state_capacity_per_level` (gelieferte Kapazität je Level,
    nur Versorgungsbauten), `unlock_level` (Mindest-Staatslevel; vom `BuildMenu`
    und `BuildController` erzwungen, HT-E15).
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
  Rathaus (`TownHall.tres`, `id &"town_hall"`, Modell
  `VerwaltungsgebaeudeLvl1.glb`, liefert Staatskapazität je Level – siehe
  „Rathaus (HT-E17)"). Alle außer dem Rathaus verbrauchen Staatskapazität
  (`state_capacity_cost`, HT-E13). Bewusst noch keine weiteren Gebäude.
- **`BuildMenu`** (`Scenes/UI/BuildMenu.tscn` + `Scripts/UI/BuildMenu.gd`,
  `extends CanvasLayer`) – Bau-Leiste unten mittig. Erzeugt pro
  `BuildingRegistry`-Eintrag mit `player_buildable == true` einen
  Umschalt-Button (`ButtonGroup` = visuelles Feedback) – das Rathaus taucht
  daher nicht auf. Das erste Gebäude ist vorausgewählt. Signal
  `building_selected(data)`, Getter `get_selected_data()`. Der `BuildController`
  hört darauf und platziert entsprechend.

Beim Platzieren erhält jede Instanz über `BuildingData.duplicate()` eine eigene
Kopie, damit spätere Pro-Gebäude-Zustände (Level/Upgrades, HT-E16) die geteilte
Katalog-Resource nicht verändern.

### Positions- & Synergie-Effizienz (HT-E14)

Die Position im Grid bekommt Bedeutung: benachbarte Gebäudetypen verändern die
Zufriedenheit. Damit wird das Platzieren selbst zur strategischen Entscheidung
(Puzzle-DNA statt Wege-Effizienz).

- **`GridManager.get_neighbours(cell, mode)`** (HT-47/#63) – liefert die belegten
  Nachbarzellen; Details im Abschnitt „Grid- & Bausystem".
- **`GridManager.get_occupied_cells()`** – neue read-only API: Kopie aller
  belegten Zellen, Basis für die Nachbarschafts-Iteration.
- **`SynergyRuleData`** (`Scripts/Core/SynergyRuleData.gd`, `extends Resource`) –
  reine Datenbeschreibung einer Regel, keine Logik (Muster wie `BuildingData`):
  `id`, `display_name`, `type_a` / `type_b` (Gebäude-ids, ungeordnet), `effect`
  (freier `StringName`-Schlüssel wie `SkillData.effect_type`, aktuell nur
  `&"happiness"`), `value` (Betrag je benachbartem Paar, darf negativ sein).
  Helfer `involves(id_x, id_y)` prüft die Typen reihenfolge-unabhängig.
- **`SynergyRegistry`** (Autoload, `Scripts/Core/SynergyRegistry.gd`,
  `class_name SynergyCatalog`) – lädt beim Start alle `.tres` aus
  `res://Data/Synergies/` (inkl. `.remap`, Warnungen bei falschem Typ / fehlender
  oder doppelter `id` / unvollständigen Typen – Muster wie `BuildingCatalog`).
  In der Autoload-Reihenfolge **vor** `PopulationManager` (der die Regeln liest).
  API: `get_all()`, `get_rule(id)`, `has(id)`, `count()`,
  `sum_effect_for_pairs(pairs, effect_name)` (summiert `value` jeder Regel, deren
  `effect` passt und deren Typen zum Paar passen) sowie statisch
  `collect_adjacent_type_pairs(grid)` (sammelt aus dem Grid jedes benachbarte
  Gebäudepaar genau einmal, entdoppelt über die Zellen, Standard-Nachbarschafts-
  modus `GridState.DEFAULT_NEIGHBOUR_MODE`).
- **`Data/Synergies/*.tres`** – 3 Test-Regeln, alle auf `happiness`: Wohnen neben
  Schule **+3**, Wohnen neben Krankenhaus **+3**, Wohnen neben Fabrik **−5**.
  Bewusst wenige Regeln zum Testen.
- **`PopulationManager`** (HT-49/#65) – rechnet den Synergie-Beitrag in die
  Zufriedenheit ein: `_synergy_happiness_sum` wird bei jedem
  `GridManager.cell_changed` (Bau/Abriss) frisch aus
  `SynergyCatalog.collect_adjacent_type_pairs()` + `sum_effect_for_pairs(…,
  &"happiness")` abgeleitet und geht als eigener Summand in
  `compute_happiness()` ein (positiv wie negativ, wie die Gebäude-Happiness).
  Neuberechnung nur bei relevanten Änderungen, nicht im Zuzugs-Tick. Signal
  `synergy_happiness_changed(value)` und Getter `get_synergy_happiness_sum()`.
- **`DebugOverlay`** – neue Zeile „Synergie" (mit Vorzeichen) unter
  „Zufriedenheit".
- Reiner, seiteneffektfreier Helfer (in `SynergyRulesTest` getestet):
  `SynergyCatalog.collect_adjacent_type_pairs(grid)`.

Kein Balancing-Anspruch: die drei Werte (+3 / +3 / −5) sind Platzhalter in den
`.tres`.

### Rathaus (HT-E17)

Das Rathaus (Verwaltungsgebäude) ist das Herz des Staates: **einzigartig**, ein
**2×2-Gebäude**, das beim Spielstart mittig im Grid steht, die **Staatskapazität**
liefert (übernimmt die Rolle der früheren 1×1-„Regierung") und nur per Upgrade
wächst – nicht abreißbar, nicht neu platzierbar.

- **`Data/Buildings/TownHall.tres`** – `id &"town_hall"`, `display_name
  "Rathaus"`, `model_scene = VerwaltungsgebaeudeLvl1.glb` (bringt seine
  Materialien/Texturen selbst mit), `player_buildable = false`, `demolishable =
  false`, `state_capacity_per_level = [100, 250, 500]`, `state_capacity_cost =
  0`. Ersetzt die alte `Government.tres`.
- **`GridManager`** – Mehrfeld-Belegung (Sonderfall, kein generisches
  Footprint-System): `is_area_free` / `occupy_area` / `free_area`,
  `cells_in_area`, `area_to_world`. `get_all_buildings()` entdoppelt das Rathaus,
  damit Kapazitäts-, Happiness- und Job-Summen es einmal zählen. `SynergyCatalog`
  überspringt ein Mehrfeld-Gebäude als seinen eigenen Nachbarn.
- **`BuildController`** – `_place_initial_town_hall()` im `_ready`: Rathaus mittig
  (Zellen (5,5)–(6,6)) über `occupy_area`, eigene `data.duplicate()`, ohne
  Baukosten/Kapazitätsprüfung. Der Abriss (`build_demolish`) prallt bei
  `demolishable == false` mit `Toast`-Hinweis ab. TODO(HT-E16): die eigentliche
  Upgrade-Aktion (Level 1→2→3, Modell-/Kapazitätswechsel über
  `state_capacity_per_level`).
- **`BuildMenu`** – zeigt nur Typen mit `player_buildable == true`; das Rathaus
  ist damit nicht baubar. Zusätzlich sperrt es Gebäude mit `unlock_level >
  state_level` (HT-E15).
- Tests: `GridAreaTest` (Mehrfeld-Belegung inkl. Dedup), `BuildingRegistryTest`
  (Rathaus-Flags), `SynergyRulesTest` (2×2 ist nicht sein eigener Nachbar).

Kein Balancing-Anspruch: `model_scale`, Kosten und Kapazitäts-Level sind
Platzhalter in der `.tres`.

### Gebäude-Upgrades (HT-E16)

Ein platziertes Gebäude lässt sich ausbauen: `upgrade_cost` bezahlen → `level++`
→ die laufenden Kennwerte skalieren nach einer datengetriebenen Kurve, und der
Ausbau ist am Gebäude sichtbar. Der Ausbau ist der Schlüssel für den
Staatslevel-Sockel (HT-E15): erst ein Rathaus-Upgrade hebt `state_level` über 1.

- **`BuildingData`** (`Scripts/Buildings/BuildingData.gd`) – neue Felder, alle
  `@export` und damit pro Gebäudetyp konfigurierbar:
  - `max_level` (Default 3) – `can_upgrade()` sperrt den Ausbau darüber.
  - `level_stat_growth` (Default 0.5) – lineare Kurve
    `Basiswert · (1 + (level-1) · growth)`. Skaliert `income`,
    `population_capacity`, `jobs`, `knowledge` und `state_capacity_cost`.
    `happiness` bleibt **bewusst unskaliert**, damit die Nachbarschafts-Synergien
    (HT-E14) lesbar bleiben.
  - `upgrade_cost_growth` (Default 0.6) – der Preis fürs nächste Upgrade ist
    `upgrade_cost · (1 + (level-1) · upgrade_cost_growth)`.
  - `model_scene_per_level: Array[PackedScene]` – Modell je Ausbaustufe (Index 0
    = Level 1). Fehlt ein Eintrag, greift `model_scene`, dann der Platzhalter.
  - `level_visual_scale_step` (Default 0.1, Rathaus 0.05) – zusätzlicher
    Größenzuwachs je Stufe, damit ein Upgrade auch bei Platzhalter- und
    Ein-Modell-Gebäuden sichtbar ist.
  - Die Fach-Systeme lesen die Kennwerte über die neuen Getter (`get_income()`,
    `get_jobs()`, `get_population_capacity()`, `get_knowledge()`,
    `get_state_capacity_cost()`, `get_happiness()`), nicht mehr direkt aus den
    Rohfeldern – so wirkt `level` überall, ohne die Katalog-Basiswerte zu
    verändern.
  - Reine, seiteneffektfreie Helfer (in `BuildingUpgradeTest` getestet):
    `scaled_by_level(base, level, growth)`, `get_next_upgrade_cost()`,
    `capacity_cost_delta_for_next_level()`, `can_upgrade()`,
    `model_scene_for_level()`, `level_visual_scale()`.
- **`GridManager`** – neues Signal `building_changed(cell)` und
  `notify_building_changed(cell)`. Ein Upgrade ändert keine Zellbelegung, stößt
  aber über dieses Signal dieselbe Neuberechnung an wie `cell_changed`. Die drei
  Fach-Manager (`EconomyManager`, `PopulationManager`, `ProgressionManager`)
  hängen `building_changed` an ihren bestehenden Grid-Refresh; ein
  Rathaus-Upgrade hebt so `state_capacity_max` **und** den Staatslevel-Sockel.
- **`Building`** (`Scripts/Buildings/Building.gd`) – `upgrade()` erhöht das Level,
  baut die Darstellung neu auf und spielt einen kurzen „Pop"-Effekt (Tween).
  Signal `upgraded(level)`. Das Level-Modell hängt in einem Halter-Knoten im
  Building-Ursprung; das GLB darin wird über seine zusammengefasste Bounding-Box
  ausgerichtet (horizontal mittig, Unterkante y = 0). Damit bleibt ein Gebäude
  beim Modell-Tausch an derselben Stelle, auch wenn die Level-Modelle
  unterschiedliche Pivots mitbringen (wichtig für das 2×2-Rathaus).
- **`BuildController`** – Aktion `build_upgrade` (Taste **U**) baut das
  ausgewählte Gebäude aus: prüft `can_upgrade()`, das Geld
  (`get_next_upgrade_cost()`) und den zusätzlichen Staatskapazitäts-Bedarf
  (`capacity_cost_delta_for_next_level()`), bucht über `EconomyManager.spend()`
  ab und ruft `Building.upgrade()` + `GridManager.notify_building_changed()`.
  Toast bei Erfolg / zu teuer / zu wenig Kapazität / höchste Stufe. Beim
  Auswählen zeigt ein Toast Stufe und Ausbau-Preis. Das Rathaus
  (`demolishable = false`) ist wählbar und damit ausbaubar.
- **`Data/Buildings/*.tres`** – Haus (`max_level = 6`, `HausLvl1..6`), Büro
  (`max_level = 4`, `Bürolvl1..4`), Rathaus (`max_level = 6`,
  `VerwaltungsgebaeudeLvl1..6`, `state_capacity_per_level` auf 6 Einträge
  erweitert). Fabrik, Krankenhaus und Schule bleiben bei `max_level = 3` ohne
  Level-Modell (sichtbar über die Skalierung).
- **`project.godot`** – neue Input-Action `build_upgrade` (U).

Kein Balancing-Anspruch: alle Wachstumsraten, `max_level`-Werte und die
Rathaus-Kapazitäten `[100, 250, 500, 850, 1300, 1900]` sind Platzhalter.

## Säule „Wirtschaft"

### Geld & Einnahmen (HT-E6)

Der Geld-Kreislauf: Bezahlen beim Bauen, laufendes Einkommen aus den Gebäuden,
periodische Gutschrift.

- **`EconomyManager`** (Autoload, `Scripts/Economy/EconomyManager.gd`,
  `class_name EconomyLedger`) – Fach-Manager der Wirtschaft. Klassenname bewusst
  abweichend vom Autoload-Namen (Muster wie `GameState`/`GameManager`).
  - **Kauf-/Erstattungs-API** – der einzige Schreiber von `GameManager.money`
    außerhalb von Debug-Werkzeugen:
    - `can_afford(amount) -> bool`
    - `spend(amount) -> bool` – bucht ab, wenn das Geld reicht; gibt sonst
      `false` zurück, ohne etwas zu ändern (auch bei negativem Betrag).
    - `earn(amount)` – schreibt gut (Abriss-Erstattung, Einnahmen-Tick, später
      Steuern); Beträge <= 0 werden ignoriert.
  - **`income_per_minute`** – Summe der `BuildingData.income`-Werte aller
    platzierten Gebäude, ab HT-E10 pro Betrieb um den Job-Deckungsgrad skaliert
    (siehe „Arbeitskräfte & Produktivität"). Wird bei jedem
    `GridManager.cell_changed` (Bau/Abriss) und bei jeder Änderung der
    Arbeitskräfte frisch aus `GridManager.get_all_buildings()` abgeleitet
    (Neuberechnung statt Delta-Buchhaltung, damit der Wert nie von der
    Gebäudeliste abdriftet). Signal `income_per_minute_changed(value)`.
  - **Einnahmen-Tick** – ein `Timer` (Intervall `TICK_INTERVAL_SECONDS = 1.0`)
    schreibt pro Tick `income_per_minute * (Intervall / 60)` per `earn()` aufs
    Geld. Zeitbasiert und damit unabhängig von der Framerate.
  - Reine, seiteneffektfreie Helfer (in `EconomyManagerTest` getestet):
    `sum_income(buildings)`, `tick_earnings(rate, interval_seconds)`.
- **`GridManager.get_all_buildings()`** – neue API: Kopie der Liste aller
  platzierten Gebäude-Nodes (Mehrfeld-Gebäude entdoppelt, HT-E17), Grundlage für
  die Einkommenssumme.
- **`BuildController`** – beim Platzieren wird `BuildingData.cost` über
  `EconomyManager.can_afford()` geprüft; reicht das Geld nicht, bricht der Bau ab
  und es erscheint eine Toast-Meldung. Sonst wird erst nach erfolgreicher
  `GridManager.occupy()` per `spend()` abgebucht. Die Abriss-Erstattung
  (`refund_ratio`) läuft über `EconomyManager.earn()`.
- **`Toast`** (Autoload, `Scenes/UI/Toast.tscn` + `Scripts/UI/Toast.gd`,
  `class_name ToastLayer`) – generische, kurzlebige Hinweis-Meldung unten mittig
  (`show_message(text)`, sichtbar `DISPLAY_SECONDS = 2.5` s, liegt auf
  CanvasLayer 200 über dem DebugOverlay). Aktuell genutzt für den
  fehlgeschlagenen Kauf; steht jedem System für Spieler-Feedback offen.

Kein Balancing: `income` der Test-Gebäude sind grobe Platzhalter (Büro 12,
Fabrik 30). Bevölkerung/Zufriedenheit modulieren das Einkommen noch nicht – das
kommt mit HT-E7 ff.

### Steuersystem (HT-E8)

Die Bevölkerung wird zu Geld, und der Steuersatz ist die erste echte
strategische Entscheidung: hohe Steuern bringen mehr Geld, bremsen aber den
Zuzug (Zielkonflikt Geld vs. Wachstum). Die Zustands-Basis stand schon aus
HT-E1 (`GameManager.tax_rate`: Property, Clamp `0..1`, Signal `tax_rate_changed`,
Start 10 %).

- **`EconomyManager`** – zweiter Einnahmen-Posten neben dem Gebäude-Einkommen:
  - **`tax_income_per_minute`** – Steuereinnahmen `population × tax_rate` pro
    Minute. Wird bei jedem `GameManager.population_changed` und
    `tax_rate_changed` frisch berechnet (Neuberechnung statt Delta-Buchhaltung,
    wie `income_per_minute`). Signal `tax_income_per_minute_changed(value)`.
  - **`get_total_income_per_minute()`** – Gebäude-Einkommen plus Steuern; der
    Einnahmen-Tick bucht diese Gesamtrate. Gebäude- und Steuerposten bleiben
    getrennt auslesbar (Overlay).
  - **`step_tax_rate(direction)`** – schaltet `GameManager.tax_rate` eine Stufe
    hoch/runter durch die konfigurierbare Liste `GameState.TAX_RATE_STEPS`
    (`[5, 10, 15, 20, 25] %`); an den Enden bleibt der Satz stehen. Das
    Einkommen reagiert über `tax_rate_changed` sofort.
  - Reine, seiteneffektfreie Helfer (in `EconomyManagerTest` getestet):
    `tax_income(population, tax_rate)`, `next_tax_rate(current, steps, direction)`.
- **`GameManager.TAX_RATE_STEPS`** – die wählbaren Stufen als reine Daten; die
  Auswahl-Logik liegt im EconomyManager (der Autoload bleibt „dumm").
- **`DebugOverlay`** – neue Zeile „Steuern/min" und zwei Buttons `–` / `+` in
  der Steuersatz-Zeile, die `EconomyManager.step_tax_rate()` aufrufen. Damit ist
  der Satz zur Laufzeit umstellbar.

Kein Balancing: Die Steuerformel ist bewusst literal `population × tax_rate` –
gebalanced wird über den Steuersatz selbst und (für den Zuzug) über die
`TAX_GROWTH_*`-Konstanten im PopulationManager.

### Arbeitskräfte & Produktivität (HT-E10)

Die Bevölkerung wird zur Arbeitskraft: Betriebe (Büro, Fabrik …) brauchen
`jobs`, und wer sie nicht besetzen kann, produziert weniger. Damit schließt sich
der Loop `mehr Betriebe → mehr Jobs → mehr Bevölkerung nötig → mehr Häuser →
mehr Steuern`.

- **`PopulationManager`** (Säule Bevölkerung, HT-E10):
  - **`workforce: int`** – `WORKFORCE_SHARE` (60 %) der `population`, abgerundet.
    Bei jedem `GameManager.population_changed` frisch abgeleitet. Signal
    `workforce_changed(value)`. Reiner Helfer (getestet):
    `workforce_from_population(population, share)`. Der PopulationManager kennt
    die Jobs bewusst **nicht** – die Verteilung ist Sache der Wirtschaft.
- **`EconomyManager`** (Säule Wirtschaft, HT-E10):
  - **`jobs_total: int`** – Summe der `BuildingData.jobs` aller platzierten
    Gebäude, bei `GridManager.cell_changed` frisch aus
    `GridManager.get_all_buildings()` abgeleitet. Signal `jobs_total_changed`.
  - **`job_coverage: float`** – globaler Anteil der gedeckten Jobs,
    `clamp(workforce / jobs_total, 0, 1)`; ohne Jobs 1.0. Bewusst **ein**
    globaler Wert (statistische Verteilung, kein Standort-/Wege-Matching, passt
    zur Puzzle-DNA). Neuberechnung bei `cell_changed` **und**
    `PopulationManager.workforce_changed`. Signal `job_coverage_changed`.
  - **Einkommens-Skalierung** – `income_per_minute` summiert pro Gebäude
    `income * productivity_factor(job_coverage)`; Gebäude ohne Jobs bleiben
    passiv (Faktor 1.0). Die Kurve läuft von `UNSTAFFED_PRODUCTIVITY` (0.15,
    Sockel bei Deckungsgrad 0) bis 1.0 (voll besetzt) über
    `coverage ^ PRODUCTIVITY_EXPONENT` (1.0 = linear). Alle drei Werte sind
    Balancing-Konstanten im `EconomyManager`.
  - Reine, seiteneffektfreie Helfer (in `EconomyManagerTest` getestet):
    `sum_jobs(buildings)`, `job_coverage_ratio(workforce, jobs)`,
    `productivity_factor(coverage)`, `building_income(data, coverage)`,
    `effective_income(buildings, coverage)`.
- **Autoload-Reihenfolge** – `PopulationManager` steht jetzt **vor**
  `EconomyManager` (Bevölkerung ist im Core-Loop upstream), damit der
  EconomyManager die Arbeitskräfte typisiert über `/root/PopulationManager`
  liest.
- **`DebugOverlay`** – neue Zeilen „Jobs", „Jobabdeckung" (bei den
  Wirtschaftszeilen) und „Arbeitskräfte" (unter „Bevölkerung").

Kein Balancing-Anspruch: `jobs` der Test-Gebäude (Büro 6, Fabrik 14, …) und die
Produktivitätskonstanten sind Platzhalter.

## Säule „Bevölkerung"

### Wohnraum & Zuzug (HT-E7)

Wohngebäude erzeugen Wohnkapazität; Einwohner ziehen zeitbasiert und schrittweise
nach, solange Wohnraum frei ist. Damit wird die Bevölkerung zum Motor für
Wirtschaft und Wissen.

- **`PopulationManager`** (Autoload, `Scripts/Population/PopulationManager.gd`,
  `class_name PopulationRegister`) – Fach-Manager der Bevölkerung. Klassenname
  bewusst abweichend vom Autoload-Namen (Muster wie `GameState`/`GameManager`,
  `EconomyLedger`/`EconomyManager`).
  - **`housing_capacity: int`** – Summe der `BuildingData.population_capacity`
    aller platzierten Gebäude. Wird bei jedem `GridManager.cell_changed`
    (Bau/Abriss) frisch aus `GridManager.get_all_buildings()` abgeleitet
    (Neuberechnung statt Delta-Buchhaltung, wie bei `income_per_minute`). Signal
    `housing_capacity_changed(value)`.
  - **Zuzug** – ein `Timer` (Intervall `GROWTH_TICK_INTERVAL_SECONDS = 1.0`)
    lässt die Bevölkerung um `BASE_GROWTH_PER_MINUTE` (Default 6) Einwohner pro
    Minute anteilig Richtung `housing_capacity` wachsen und stoppt exakt an der
    Grenze. Der exakte Stand wird intern als `float` gehalten
    (`_population_exact`), nach außen geht nur der abgerundete Wert – so steigt
    die Bevölkerung schrittweise statt sprunghaft. Zeitbasiert, also
    framerate-unabhängig.
  - Der PopulationManager ist der **einzige Schreiber** von
    `GameManager.population` außerhalb von Debug-Werkzeugen und hält damit die
    Invariante `population <= housing_capacity` – auch nach einem Abriss, der die
    Kapazität unter die aktuelle Bevölkerung senkt (Einwohner werden geräumt).
  - **`get_growth_rate_per_minute() -> float`** – zentraler Andockpunkt für
    Modifikatoren. Zufriedenheit (HT-E9) und Wissen (HT-E11) greifen hier an,
    statt den Tick selbst anzufassen. Die Verdrahtung zu
    `GameManager.happiness_changed` steht bereits (noch ohne Wirkung).
  - **Steuer-Bremse (HT-E8)** – die Rate wird mit `tax_growth_factor(tax_rate)`
    multipliziert: linear um `TAX_GROWTH_REFERENCE_RATE` (10 % → Faktor 1.0),
    `TAX_GROWTH_SENSITIVITY` pro vollem Steuersatz-Punkt, geklemmt auf
    `[TAX_GROWTH_FACTOR_MIN, TAX_GROWTH_FACTOR_MAX]`. Platzhalter-Balancing:
    5 % → 1.15, 25 % → 0.55 (≈ doppelt so langsamer Zuzug). Der Tick liest die
    Rate jeden Schritt frisch, daher wirkt eine Steuersatz-Änderung sofort.
  - Reine, seiteneffektfreie Helfer (in `PopulationManagerTest` getestet):
    `sum_population_capacity(buildings)`, `grow_toward(current, capacity, rate,
    interval_seconds)`, `tax_growth_factor(tax_rate)`.
- **`GameManager.population`** – bleibt der zentrale Leaderboard-Stat (`int`,
  Start 0, Signal `population_changed`); der PopulationManager füttert ihn.
- **`DebugOverlay`** – die Zeile „Bevölkerung" zeigt jetzt
  `population / housing_capacity` (Stil wie die Kapazitätszeile).

Nur Haus (`population_capacity = 8`) liefert derzeit Wohnraum. Die `jobs` der
Betriebe werten Wirtschaft und Bevölkerung ab HT-E10 aus (siehe „Arbeitskräfte &
Produktivität").

### Zufriedenheit (HT-E9)

Die Zufriedenheit schließt die Kette `Gebäude → Happiness → Bevölkerung →
Steuern`: Krankenhaus und Schule heben sie, hohe Steuern und ein voller Staat
senken sie, und niedrige Zufriedenheit bremst bzw. stoppt den Zuzug. Damit lohnt
es sich, Wohnraum **vor** der Nachfrage zu bauen und Infrastruktur mitzuziehen.

- **`PopulationManager`** ist der **einzige Schreiber** von
  `GameManager.happiness` (außerhalb von Debug-Werkzeugen), analog zu
  `population`. Der Wert wird bei jeder relevanten Änderung frisch gerechnet
  (Neuberechnung statt Delta-Buchhaltung):

  `happiness = clamp(BASE_HAPPINESS + Σ Gebäude-Happiness + Σ Synergie-Beitrag −
  Steuer-Malus − Wohnraummangel-Malus, 0, 100)`

  Der Synergie-Beitrag (Nachbarschafts-Effekte) kommt aus HT-E14, siehe
  „Positions- & Synergie-Effizienz" unter der Säule „Bauen".

  - **`BASE_HAPPINESS = 70`** – Sockel; deckt sich mit
    `GameState.START_HAPPINESS` (von 50 auf 70 angehoben), damit das Overlay auch
    vor der ersten Neuberechnung stimmt.
  - **Gebäudebeiträge** – Summe aller `BuildingData.happiness`-Werte, positiv wie
    negativ. Platzhalter: Haus +1, Krankenhaus +10, Schule +5, Fabrik −4.
    Abgeleitet aus `GridManager.get_all_buildings()` bei jedem `cell_changed` und
    zwischengespeichert (`_building_happiness_sum`), damit der Zuzugs-Tick nicht
    über alle Gebäude iterieren muss.
  - **Steuer-Malus** (`tax_happiness_malus`) – 0 bis
    `TAX_HAPPINESS_REFERENCE_RATE` (10 %), darüber linear
    `TAX_HAPPINESS_MALUS_PER_RATE` (80) Punkte pro vollem Steuersatz-Punkt →
    bei 25 % also −12. Nie negativ (niedrige Steuern geben keinen Bonus, sie
    beschleunigen nur den Zuzug).
  - **Wohnraummangel-Malus** (`housing_shortage_malus`) – 0 unterhalb von
    `HOUSING_SHORTAGE_THRESHOLD` (85 %) Auslastung, dann linear bis
    `HOUSING_SHORTAGE_MAX_MALUS` (15) bei voller Auslastung. `capacity <= 0` → 0.
    Da der Zuzug exakt an der Kapazität stoppt, sitzt ein voll gebauter Staat
    bewusst im vollen Malus – der Anreiz, Wohnraum auf Vorrat zu bauen.
  - Neuberechnung wird angestoßen von `GridManager.cell_changed` (Gebäude **und**
    Nachbarschafts-Synergien), `GameManager.tax_rate_changed` (Steuer-Malus) und
    `GameManager.population_changed` (Auslastung).
- **Happiness → Zuzug** – `get_growth_rate_per_minute()` bekommt neben dem
  Steuer-Faktor (HT-E8) einen dritten Multiplikator
  `happiness_growth_factor(happiness)`, stückweise linear:
  - `≤ HAPPINESS_STAGNATION_THRESHOLD` (20) → **0.0**, die Bevölkerung stagniert
  - 20 → `HAPPINESS_GROWTH_REFERENCE` (70): Rampe 0.0 → 1.0
  - 70 → 100: Rampe 1.0 → `HAPPINESS_GROWTH_FACTOR_MAX` (1.5)

  Der Tick liest die Rate jeden Schritt frisch, daher wirkt eine
  Happiness-Änderung sofort.
- **`growth_rate_per_minute_changed(value)`** – neues Signal, gefeuert bei
  Steuersatz- und Zufriedenheits-Änderung; speist die Overlay-Zeile „Zuzug/min",
  damit die Kette Gebäude → Happiness → Zuzugsrate live sichtbar ist.
- Reine, seiteneffektfreie Helfer (in `PopulationManagerTest` getestet):
  `sum_building_happiness(buildings)`, `tax_happiness_malus(tax_rate)`,
  `housing_shortage_malus(population, capacity)`, `compute_happiness(base,
  building_sum, synergy_sum, tax_malus, shortage_malus)`,
  `happiness_growth_factor(happiness)`.
- **`.tres`** – Krankenhaus `happiness` 6 → 10, Schule 3 → 5 (Ticket-Vorgabe).
- **`DebugOverlay`** – neue Zeile „Zuzug/min" zwischen „Bevölkerung" und
  „Zufriedenheit".

Kein Balancing-Anspruch: alle Zahlen sind Platzhalter in benannten Konstanten
(Block „Zufriedenheit (HT-E9)" im `PopulationManager`).

## Säule „Wissen"

### Wissens-Ressource & Schul-Produktion (HT-E11)

Die Ressource, die Eli-Vali klar von einem klassischen City-Builder abhebt:
Schulen produzieren Wissen pro Minute, das später in den Skill-Tree (HT-E12)
investiert wird.

- **`GameManager.knowledge: float`** – zentraler Leaderboard-Stat (Start 0,
  Signal `knowledge_changed`), geklemmt auf `>= 0` (gleiches Muster wie
  `population`/`state_capacity_*`), damit ein künftiger Abzug nie ins Negative
  rutscht.
- **`ProgressionManager`** (Autoload, `Scripts/Progression/ProgressionManager.gd`,
  `class_name ProgressionCore`) – Fach-Manager des Wissens. Klassenname bewusst
  abweichend vom Autoload-Namen (Muster wie `GameState`/`GameManager`,
  `EconomyLedger`/`EconomyManager`).
  - **Abzugs-API** – der einzige Schreiber von `GameManager.knowledge` außerhalb
    von Debug-Werkzeugen (Muster wie `EconomyLedger` bei `money`):
    - `can_afford_knowledge(amount) -> bool`
    - `spend_knowledge(amount) -> bool` – bucht ab, wenn das Wissen reicht; gibt
      sonst `false` zurück, ohne etwas zu ändern (auch bei negativem Betrag).
    - `earn_knowledge(amount)` – schreibt gut (Wissens-Tick); Beträge <= 0 werden
      ignoriert.
  - **`knowledge_per_minute: float`** – Summe der `BuildingData.knowledge`-Werte
    aller platzierten Gebäude, bei jedem `GridManager.cell_changed` (Bau/Abriss)
    frisch aus `GridManager.get_all_buildings()` abgeleitet (Neuberechnung statt
    Delta-Buchhaltung, gleiches Muster wie `income_per_minute`). Signal
    `knowledge_per_minute_changed(value)`.
  - **Wissens-Tick** – ein `Timer` (Intervall `TICK_INTERVAL_SECONDS = 1.0`)
    schreibt pro Tick `knowledge_per_minute * (Intervall / 60)` per
    `earn_knowledge()` gut. Zeitbasiert und damit unabhängig von der Framerate
    (gleiches Muster wie der Einnahmen-Tick im `EconomyManager`).
  - Reine, seiteneffektfreie Helfer (in `ProgressionManagerTest` getestet):
    `sum_knowledge(buildings)`, `tick_knowledge(rate_per_minute,
    interval_seconds)`.
  - TODO (Folgeticket): optionaler Bevölkerungs-/Bildungsfaktor auf die Rate,
    analog zum Job-Deckungsgrad in `EconomyLedger.productivity_factor`.
- **`.tres`** – nur Schule liefert bislang Wissen (`knowledge = 5.0`).
- **`DebugOverlay`** – neue Zeile „Wissen/min" direkt unter „Wissen".

Kein Balancing-Anspruch: `knowledge` der Schule ist ein grober Platzhalter.

### Skill-Tree (HT-E12)

Ein kleiner Skill-Tree mit drei Einstiegs-Skills (Wissen, Wirtschaft,
Bevölkerung), die Wissen und Geld in dauerhafte globale Modifikatoren
umwandeln – der Langzeit-Grund, weiterzuspielen.

- **`SkillData`** (`Scripts/Progression/SkillData.gd`, `extends Resource`) –
  reine Datenbeschreibung eines Skills, keine Logik (Muster wie
  `BuildingData`). Felder: `id`, `display_name`, `description`,
  `cost_knowledge`, `cost_money`, `effect_type` (freier `StringName`-Schlüssel
  statt Enum, z. B. `&"income_multiplier"`), `effect_value`,
  `requires: Array[StringName]` (Voraussetzungs-ids, leer = keine – erlaubt
  Skill-Ketten und -Bäume).
- **`SkillManager`** (Autoload, `Scripts/Progression/SkillManager.gd`,
  `class_name SkillLedger`) – Fach-Manager der Skill-Käufe. Klassenname bewusst
  abweichend vom Autoload-Namen (Muster wie `GameState`/`GameManager`).
  - Lädt beim Start alle `.tres` aus `res://Data/Skills/` (Muster wie
    `BuildingCatalog`): `get_all()`, `get_data(id)`, `reload()`.
  - **Status-API** fürs UI: `is_purchased(id)`, `requirements_met(id)`,
    `can_afford(id)`, `can_purchase(id)`, `get_status(id) -> Status`
    (`LOCKED` / `PURCHASABLE` / `PURCHASED`).
  - **`purchase(id) -> bool`** – prüft `can_purchase`, zieht `cost_knowledge`
    über `ProgressionManager.spend_knowledge()` und `cost_money` über
    `EconomyManager.spend()` ab (bucht das Wissen zurück, falls der
    Geld-Abzug scheitert), markiert den Skill als gekauft und wendet den
    Effekt sofort an. Signal `skill_purchased(id)`.
  - **Effekt-Dispatch** – `effect_type` wird auf einen Multiplikator im
    Zielsystem abgebildet: `&"income_multiplier"` →
    `EconomyManager.set_income_multiplier()`, `&"knowledge_multiplier"` →
    `ProgressionManager.set_knowledge_multiplier()`, `&"growth_multiplier"` →
    `PopulationManager.set_growth_multiplier()`. Mehrere Skills mit demselben
    `effect_type` summieren sich (`1.0 + Σ effect_value`).
  - Reiner, seiteneffektfreier Helfer (in `SkillManagerTest` getestet):
    `prerequisites_met(requires, purchased)`.
- **Multiplikator-Hooks** – `EconomyLedger.income_multiplier`,
  `ProgressionCore.knowledge_multiplier`, `PopulationRegister.growth_multiplier`
  (je 1.0 = kein Bonus, einziger Schreiber `SkillManager`), gehen direkt in
  `_recompute_income()`, `_recompute_knowledge_per_minute()` bzw.
  `get_growth_rate_per_minute()` ein – der Effekt wirkt dadurch sofort messbar.
- **`Data/Skills/*.tres`** – 3 Einstiegs-Skills, je einer pro Ast:
  `ResearchBasics` (+10 % Wissen, 50 Wissen), `TradeEfficiency` (+5 %
  Einkommen, 30 Wissen + 200 Geld), `CommunityWelcome` (+10 % Zuzug, 30 Wissen
  + 100 Geld). Alle ohne Voraussetzung.
- **`SkillTree`** (Autoload, `Scenes/UI/SkillTree.tscn` +
  `Scripts/UI/SkillTree.gd`, `extends CanvasLayer`) – provisorische Übersicht
  oben rechts (HT-43), mit `F4` ein-/ausblendbar, startet sichtbar. Zeigt pro
  Skill Name, Beschreibung, Kosten und Status; der Kaufen-Button ist nur bei
  `PURCHASABLE` aktiv. Zeichnet sich nach jedem Kauf sowie bei jeder
  Geld-/Wissensänderung neu (Button wird aktiv, sobald die Ressourcen
  reichen).

Kein Balancing-Anspruch: Kosten und Effekt-Werte der drei Skills sind
Platzhalter.

### Staatskapazität (HT-E13)

Eine abstrakte Sammelressource, die Energie, Wasser, Infrastruktur und Verwaltung
zusammenfasst – ein bewusster Workaround statt eines eigenen Versorgungsnetzes.
Fast jedes Gebäude verbraucht Kapazität, nur das Rathaus (HT-E17, früher
„Regierung") liefert sie; ist die Kapazität ausgeschöpft, lässt sich nichts
Verbrauchendes mehr bauen. Höhere Rathaus-Level heben die Kapazität (Upgrades:
HT-E16).

- **`GameManager.state_capacity_used` / `state_capacity_max`** (HT-44/#60) –
  bleiben die zentralen Werte (`int`, Start je 0, Clamp `>= 0`, Signale
  `state_capacity_used_changed` / `state_capacity_max_changed`). Die Bedeutung
  ist im `GameManager` am Konstanten-Block kommentiert. Einziger Schreiber
  (außerhalb Debug) ist der `ProgressionManager`.
- **`BuildingData`** (HT-45/#61, HT-46/#62):
  - `state_capacity_cost: int` – Verbrauch, sobald das Gebäude steht.
    Platzhalter: Haus 3, Büro 5, Schule 6, Krankenhaus 8, Fabrik 12, Rathaus 0.
  - `state_capacity_per_level: PackedInt32Array` – gelieferte Kapazität je
    Ausbaustufe (Index 0 = Level 1). Leer = kein Versorgungsbau. Nur das
    Rathaus füllt sie: `[100, 250, 500]`. Damit sind die Level-Werte pro
    Gebäudetyp konfigurierbar (Upgrades: HT-E16).
- **`ProgressionManager`** (`Scripts/Progression/ProgressionManager.gd`) – leitet
  bei jedem `GridManager.cell_changed` beide Werte frisch aus
  `GridManager.get_all_buildings()` ab (Neuberechnung statt Delta-Buchhaltung,
  Muster wie `knowledge_per_minute` / `housing_capacity`):
  `state_capacity_used = Σ state_capacity_cost`,
  `state_capacity_max = Σ` (Level-Eintrag je Versorgungsbau). Ohne Rathaus wäre
  `max` 0 – im Spiel steht es aber immer (HT-E17). `has_capacity_for(additional_cost)
  -> bool` beantwortet dem BuildController die Bau-Sperre.
  - Reine, seiteneffektfreie Helfer (in `ProgressionManagerTest` getestet):
    `sum_capacity_cost(buildings)`, `sum_capacity_supply(buildings)`,
    `capacity_for_level(per_level, level)` (1-basiert, auf die Listengrenzen
    geklemmt), `can_place(used, max, additional_cost)`.
- **`BuildController`** – prüft vor dem Platzieren nach dem Geld-Check zusätzlich
  `ProgressionManager.has_capacity_for(data.state_capacity_cost)`; reicht die
  freie Kapazität nicht, bricht der Bau ab und `Toast` meldet „Nicht genug
  Staatskapazität für …".
- **`DebugOverlay`** – Zeile „Kapazität" zeigt `used / max` (Stil wie schon
  angelegt, jetzt mit echten Werten).

Kein Balancing-Anspruch: Verbrauchswerte und die Rathaus-Level `[100, 250, 500]`
sind Platzhalter in den `.tres`.

### Staatslevel & Freischaltungen (HT-E15)

Das Staatslevel ist der Fortschritts-Zähler des Staates: das Rathaus-Level bildet
den Sockel (HT-50/#66), datengetriebene Bedingungen heben es darüber
(HT-51/#67), und höhere Level schalten neue Gebäude frei (HT-52/#68). Es fällt
nie – einmal erreicht, bleibt es (kein Rück-Level).

- **`GameManager.state_level`** – bleibt der zentrale Wert (`int`, Start 1, Signal
  `state_level_changed`). Einziger Schreiber (außerhalb Debug) ist der
  `ProgressionManager`.
- **`LevelData`** (`Scripts/Progression/LevelData.gd`, `extends Resource`) – reine
  Aufstiegs-Bedingungen für ein Level (>= 2), keine Logik: `level`,
  `display_name`, `min_population`, `min_money`, `min_knowledge`,
  `required_buildings` (`id -> Mindestanzahl`). Level 1 ist der Start und braucht
  keine Datei.
- **`Data/Levels/*.tres`** – Platzhalter: `Level2.tres` („Aufstrebende Gemeinde",
  25 Einwohner + 400 Geld + 3 Häuser), `Level3.tres` („Wachsende Stadt", 70
  Einwohner + 1200 Geld + 40 Wissen + 6 Häuser + 1 Schule).
- **`ProgressionManager`** – lädt die `LevelData` beim Start (`_load_levels`,
  sortiert nach `level`) und rechnet `state_level` neu bei jedem
  `GameManager.money_changed` / `population_changed` / `knowledge_changed` und
  jedem `GridManager.cell_changed`. Sockel = `town_hall_level()` (das `level` des
  Versorgungsbaus); darüber steigt es Stufe für Stufe, solange die nächste
  `LevelData` direkt anschließt und ihre Bedingungen erfüllt sind. Bei einem
  echten Aufstieg feuert `state_level_up(level, display_name)` und ein `Toast`
  meldet „Staatslevel N: …". Die Gebäude-Bedingung liegt zwischen den Ticks
  gecacht vor (`_building_counts`, `_town_hall_level`, aktualisiert bei
  `cell_changed`).
  - Reine, seiteneffektfreie Helfer (in `ProgressionManagerTest` getestet):
    `town_hall_level(buildings)`, `count_buildings_by_id(buildings)`,
    `level_requirements_met(data, population, money, knowledge, counts)`,
    `highest_reached_level(base, levels, …)`, `level_data_for(levels, level)`.
- **`BuildingData.unlock_level`** – Mindest-Staatslevel für diesen Typ.
  Platzhalter: Fabrik/Schule `2`, Krankenhaus `3`, alles andere `1`.
- **`BuildMenu`** – gesperrte Gebäude (`unlock_level > state_level`) erscheinen
  als deaktivierter Button „Name (Lvl N)"; ein Aufstieg (`state_level_changed`)
  schaltet sie sofort frei. **`BuildController`** blockt zusätzlich das
  Platzieren eines gesperrten Typs mit `Toast` „… braucht Staatslevel N".
- **`DebugOverlay`** – Zeile „Staatslevel" (war schon da, jetzt bewegt sie sich).

Kein Balancing-Anspruch: alle Level-Bedingungen und `unlock_level`-Werte sind
Platzhalter in den `.tres`.

## Anknüpfungspunkte für spätere Säulen

- **Staatskapazität (HT-E13):** umgesetzt – siehe Abschnitt „Staatskapazität
  (HT-E13)". Verbrauch je Gebäude, Angebot des Rathauses je Level und die
  Bau-Sperre bei Kapazitätsmangel stehen.
- **Staatslevel & Freischaltungen (HT-E15):** umgesetzt – siehe Abschnitt
  „Staatslevel & Freischaltungen (HT-E15)". Rathaus-Level als Sockel,
  `LevelData`-Bedingungen heben das Level, `unlock_level` sperrt Gebäude im
  Bau-Menü. Offen bleibt die Upgrade-Aktion fürs Rathaus (HT-E16), damit der
  Sockel überhaupt über 1 steigen kann.
- **Positions-/Synergie-Effizienz (HT-E14):** umgesetzt – siehe Abschnitt
  „Positions- & Synergie-Effizienz (HT-E14)" unter der Säule „Bauen".
  Nachbarschafts-Abfrage (HT-47/#63), Synergie-Regeln als Daten (HT-48/#64) und
  ihre Anwendung auf die Zufriedenheit (HT-49/#65) sind fertig. Offen bleibt die
  Erweiterung auf weitere Ziele (z. B. `&"productivity"` – der `effect`-Schlüssel
  ist dafür schon vorbereitet).
- **Wirtschaft (HT-E6 / HT-E8 / HT-E10):** umgesetzt – siehe Abschnitt „Säule
  Wirtschaft" inkl. Steuereinnahmen, einstellbarem Steuersatz und der
  Einkommens-Skalierung über den Job-Deckungsgrad. Offen bleibt die Modulation
  über die Zufriedenheit.
- **Bevölkerung (HT-E7 / HT-E8 / HT-E9 / HT-E10):** umgesetzt – siehe Abschnitt
  „Säule Bevölkerung" inkl. Steuer-Bremse, Zufriedenheits-Modulator auf den
  Zuzug und der Arbeitskräfte-Ableitung (`workforce`). Offen bleibt der
  Wissens-Modulator auf `get_growth_rate_per_minute()` (HT-E11).
- **Zufriedenheit (HT-E9):** umgesetzt – siehe Abschnitt „Zufriedenheit (HT-E9)".
- **Wissen (HT-E11):** umgesetzt – siehe Abschnitt „Säule Wissen". Offen bleibt
  der Wissens-Modulator auf `PopulationManager.get_growth_rate_per_minute()`
  und der Bevölkerungs-/Bildungsfaktor auf `knowledge_per_minute` (beide als
  TODO markiert).
- **Upgrades (HT-E16):** umgesetzt – siehe Abschnitt „Gebäude-Upgrades (HT-E16)"
  unter der Säule „Bauen". Upgrade-Aktion (Taste U), datengetriebene
  Stat-Skalierung über die `get_*`-Getter, sichtbarer Modell-/Größenwechsel und
  das Anstoß-Signal `GridManager.building_changed` stehen. Das Rathaus-Upgrade
  hebt jetzt `state_capacity_max` und den Staatslevel-Sockel (HT-E15).
- **Rathaus (HT-E17):** umgesetzt – siehe Abschnitt „Rathaus (HT-E17)" unter der
  Säule „Bauen". Einzigartiges 2×2-Startgebäude mit Modell, liefert die
  Staatskapazität, ausbaubar über HT-E16.
- **Skill-Tree (HT-E12):** umgesetzt – siehe Abschnitt „Skill-Tree (HT-E12)".
  Drei Einstiegs-Skills sind spielbar; weitere Äste/Ketten nutzen das bereits
  vorbereitete `requires`-Feld.

## Spiel-UI

### UI-Kit: Design-Tokens, Theme & Komponenten (HT-E18 / HT-59–HT-61)

Das Fundament der Spieler-UI (Epic HT-E18). Style-Guide: dunkel, wenige
abgestimmte Farben, viel Freiraum, klare Hierarchie, einheitliche
Radien/Abstände, keine Emojis, Touch-Größen. Der ausführliche Style-Guide steht
im Ticket HT-E18.

- **`Scripts/UI/UiTokens.gd`** (`class_name UiTokens`, HT-59) – die **einzige
  Quelle der Wahrheit** für das UI-Aussehen. Reine Konstanten (nie
  instanziiert): fünf Kernfarben (`COLOR_BG`, `COLOR_SURFACE`,
  `COLOR_SURFACE_ALT`, `COLOR_TEXT`, `COLOR_TEXT_MUTED`), ein `COLOR_ACCENT`
  (+ `_PRESSED` / `COLOR_ON_ACCENT`) für die jeweils primäre Aktion, dazu
  `COLOR_POSITIVE/NEGATIVE/WARNING` und `COLOR_BORDER`. Weiter: die Spacing-Skala
  `SPACE_XS…XXL` (4/8/12/16/24/32), `RADIUS_SM/MD/LG/PILL`, die Font-Größen
  `FONT_SM/MD/LG/XL`, `TOUCH_MIN = 48` (Mindest-Kantenlänge interaktiver Flächen)
  und `ANIM_FAST/MED`. Statische Helfer `core_palette()` / `spacing_scale()` nur
  für Tests. Code-gebautes UI (DebugOverlay, BuildMenu, künftiges HUD) liest
  diese Konstanten direkt.
- **`Tools/BuildTheme.gd`** (`SceneTree`-Skript, HT-59) – erzeugt das Theme
  **aus** den `UiTokens` und speichert es nach `Data/UI/MainTheme.tres`. Das
  Theme wird also nicht von Hand gepflegt; nach einer Token-Änderung
  `Godot --headless --script res://Tools/BuildTheme.gd` neu ausführen, damit
  `.tscn`-Szenen (über das Theme) und Code (über die Konstanten) übereinstimmen.
- **`Data/UI/MainTheme.tres`** (HT-59) – generiertes Default-Theme, in
  `project.godot` als `gui/theme/custom` gesetzt und damit projektweit aktiv
  (auch für die bestehenden Provisorien `DebugOverlay` / `SkillTree` /
  `BuildMenu`). Definiert `Panel`/`PanelContainer`, `Label`, `Button` (vier
  Zustände, leerer Fokus, Icon-Farbe folgt der Schrift), `HSeparator`/
  `VSeparator` sowie die Typ-Variationen `PrimaryButton` (gefüllte Akzentfläche),
  `SecondaryButton` (nur Umriss – bewusst zurückgenommen), `IconButton`
  (quadratisch, kompakt), `StatChip` (erhöhte Kachel), `MutedLabel`, `TitleLabel`.
- **`Assets/Icons/*.svg`** (HT-61) – 11 monochrome Line-Icons, einheitlich
  24×24 und im selben Strichstil: `money`, `population`, `knowledge`,
  `happiness`, `state_capacity`, `state_level`, `upgrade`, `demolish`, `lock`,
  `menu`, `close`. Weiß gezeichnet und damit über die Theme-Icon-Farbe bzw.
  `modulate` einfärbbar.
- **`Scenes/UI/Kit/`** (HT-60) – wiederverwendbare Bausteine, alle über das
  Theme gestylt:
  - `Panel.tscn` – `PanelContainer` mit `%Content` (`VBoxContainer`,
    Separation `SPACE_MD`); Konsumenten hängen ihre Zeilen dort ein.
  - `PrimaryButton.tscn` / `SecondaryButton.tscn` – `Button` mit der jeweiligen
    Typ-Variation, `custom_minimum_size.y = 48`.
  - `IconButton.tscn` + `Scripts/UI/Kit/KitIconButton.gd` – 48×48-Button;
    `@export var icon_texture: Texture2D` wird auf die eingebaute
    `icon`-Property gespiegelt.
  - `StatChip.tscn` + `Scripts/UI/Kit/KitStatChip.gd` – Icon + Wert;
    `@export`-Felder `icon_texture` / `value_text` und `set_value(text)` für
    Laufzeit-Updates (Baustein des künftigen Ressourcen-HUDs, HT-62).
  - `Divider.tscn` – `HSeparator` (feine Linie aus dem Theme).
  - `KitDemo.tscn` + `Scripts/UI/Kit/KitDemo.gd` – Demo-/Referenzscreen, der
    jede Komponente und den kompletten Icon-Satz auf dunklem Grund zeigt (per
    F6 starten, kein Teil des Spiels).

`.tscn`-Dateien können keine Script-Konstanten lesen; wo dort Zahlen literal
stehen (z. B. `48`, Separation `8`/`12`), spiegeln sie bewusst die passenden
`UiTokens`. `UiKitTest` erzwingt die Touch-Mindesthöhe und die Konsistenz.

## Debug

`DebugOverlay` (Autoload, F3) zeigt den kompletten `GameState` live plus die
Zeilen „Einkommen/min" und „Steuern/min" aus dem `EconomyManager`, die Zeile
„Bevölkerung: pop / cap" aus `PopulationManager.housing_capacity_changed`,
„Zuzug/min" aus `PopulationManager.growth_rate_per_minute_changed` (HT-E9),
„Synergie" aus `PopulationManager.synergy_happiness_changed` (HT-E14), die
Zeilen „Jobs" / „Jobabdeckung" aus dem `EconomyManager` und „Arbeitskräfte" aus
`PopulationManager.workforce_changed` (HT-E10), „Wissen/min" aus
`ProgressionManager.knowledge_per_minute_changed` (HT-E11), „Kapazität: used /
max" aus `GameManager.state_capacity_*_changed` (HT-E13) sowie „Bebaut: n / 144"
aus `GridManager.cell_changed` (das Rathaus belegt davon 4, HT-E17). Die
Steuersatz-Zeile hat zwei
Buttons `–` / `+`, die den Satz zur Laufzeit durch die Stufen schalten (HT-E8).

## Tests

Selbsttests als `SceneTree`-Skripte (Exit-Code 0 = bestanden):

- `Tests/GridCoordsTest.gd` – Grid-Koordinaten-Funktionen.
- `Tests/GridNeighboursTest.gd` – Nachbarschafts-Abfrage
  (`get_neighbours`, HT-E14/HT-47): leeres Grid an Eck-, Rand- und
  Mittelzellen, vollständig umgebene Mittel-, Eck- und Randzellen (inkl.
  Selbstausschluss), gemischt belegte/freie Nachbarn, 4er- vs. 8er-Modus,
  ungültige Ursprungszelle sowie der Default-Modus gegen ein explizites
  `EIGHT`.
- `Tests/BuildingRegistryTest.gd` – Vollzähligkeit der 6 Test-Gebäude,
  Menü-Reihenfolge nach `sort_order`, Rollen-Plausibilität der Werte (inkl.
  Staatskapazität HT-E13: Rathaus liefert je Level, alle anderen verbrauchen,
  Fabrik am meisten; Rathaus-Flags `player_buildable` / `demolishable` = false,
  HT-E17; Freischalt-Stufen `unlock_level`, HT-E15; Upgrade-Aufbau HT-E16:
  `max_level >= 2`, jedes Gebäude ausbaubar, Level-Modelle passen zu `max_level`,
  Rathaus-Kapazität je Stufe, skalierte Getter steigen mit dem Level), Verhalten
  bei unbekannter `id`.
- `Tests/GridAreaTest.gd` – Mehrfeld-Belegung (HT-E17): `cells_in_area`,
  `area_to_world` (mittiges 2×2 → Weltursprung), `is_area_free` inkl.
  Randüberlauf, `occupy_area` (alle 4 Zellen, alles-oder-nichts),
  `get_all_buildings()`-Entdopplung und `free_area`.
- `Tests/SynergyRulesTest.gd` – Nachbarschafts-Synergien (HT-E14/#64/#65):
  Vollzähligkeit und Rollen-Plausibilität der 3 Regeln (Schule/Krankenhaus
  heben, Fabrik senkt), ungeordnete Typ-Prüfung (`SynergyRuleData.involves`),
  die Summen-Rechnung (`sum_effect_for_pairs`) inkl. fremdem Paar, falschem
  `effect_name` und Mehrfach-Paaren sowie die Nachbarschafts-Sammlung aus dem
  Grid (`collect_adjacent_type_pairs`) inkl. Entdopplung, wirkungslosem
  Haus-neben-Haus und einem 2×2-Gebäude, das nicht sein eigener Nachbar ist
  (HT-E17).
- `Tests/EconomyManagerTest.gd` – Jobsumme (`sum_jobs`) inkl. Sonderfälle,
  Job-Deckungsgrad (`job_coverage_ratio`), Produktivitätskurve
  (`productivity_factor`), Einkommen pro Gebäude und in Summe
  (`building_income`, `effective_income`) inkl. Unterbesetzung, anteilige
  Tick-Gutschrift (`tick_earnings`), Steuereinnahmen (`tax_income`) und das
  Durchschalten der Steuersatz-Stufen (`next_tax_rate`) inkl. Rändern und
  krummen Ausgangswerten.
- `Tests/PopulationManagerTest.gd` – Wohnkapazitätssumme
  (`sum_population_capacity`) inkl. Sonderfälle, die Arbeitskräfte-Ableitung
  (`workforce_from_population`, HT-E10), anteiliges Zuzugswachstum
  (`grow_toward`) inkl. Stopp an der Kapazitätsgrenze, der Steuer-Faktor auf
  die Zuzugsrate (`tax_growth_factor`) und die Zufriedenheit (HT-E9):
  Gebäude-Happiness-Summe (`sum_building_happiness`), Steuer-Malus
  (`tax_happiness_malus`), Wohnraummangel-Malus (`housing_shortage_malus`), das
  geklemmte Zusammenspiel (`compute_happiness`) und der Zufriedenheits-Faktor auf
  den Zuzug (`happiness_growth_factor`) inkl. Stagnation und Rändern sowie der
  Synergie-Summand in `compute_happiness` (HT-E14, positiv wie negativ).
- `Tests/ProgressionManagerTest.gd` – Wissenssumme (`sum_knowledge`) inkl.
  Sonderfälle und die anteilige Tick-Gutschrift (`tick_knowledge`, HT-E11) sowie
  die Staatskapazität (HT-E13): Verbrauchssumme (`sum_capacity_cost`),
  Angebotssumme je Level (`sum_capacity_supply`), der geklemmte Level-Zugriff
  (`capacity_for_level`) und die Bau-Sperre (`can_place`) inkl. exakter Grenze
  und fehlender Kapazität. Dazu das Staatslevel (HT-E15): Rathaus-Level als
  Sockel (`town_hall_level`), Gebäudezählung (`count_buildings_by_id`), die
  Bedingungsprüfung (`level_requirements_met`) mit jeder Teil-Bedingung einzeln,
  der stufenweise Aufstieg (`highest_reached_level`) inkl. Lücke und
  `level_data_for`.
- `Tests/SkillManagerTest.gd` – Vollständigkeit der 3 Basis-Skills,
  Rollen-Plausibilität der Werte (passender `effect_type` je Ast, positiver
  Effekt, Wissenskosten, keine Voraussetzung), Verhalten bei unbekannter `id`
  sowie die reine Voraussetzungs-Prüfung (`prerequisites_met`) inkl.
  Skill-Ketten (HT-E12).
- `Tests/BuildingUpgradeTest.gd` – Gebäude-Upgrades (HT-E16): die lineare
  Level-Kurve (`scaled_by_level`) inkl. Rändern, der wachsende Upgrade-Preis
  (`get_next_upgrade_cost`), die Ausbau-Sperre (`can_upgrade`) bei fehlendem
  Preis und ab `max_level`, die skalierten Getter (Einkommen, Jobs, Wohnraum,
  Wissen, Kapazitätsverbrauch), das bewusst unskalierte `get_happiness`, der
  Kapazitäts-Mehrbedarf des nächsten Levels (`capacity_cost_delta_for_next_level`),
  der Modell-Fallback (`model_scene_for_level`), der Skalierungsfaktor
  (`level_visual_scale`) und die reine Zustandsänderung in `Building.upgrade()`
  (Level + `upgraded`-Signal).
- `Tests/UiKitTest.gd` – UI-Kit (HT-E18 / HT-59–HT-61): Token-Invarianten
  (streng aufsteigende Spacing-/Font-Skala, `TOUCH_MIN >= 44`, fünf
  unterscheidbare Kernfarben), das generierte Theme (lädt, hat Basis-Schriftgröße
  und alle Komponenten-Variationen mit passendem `base_type`), der sichtbare
  Vorrang des `PrimaryButton` vor dem `SecondaryButton` (deckendere Fläche,
  Akzentfarbe), die Instanziierbarkeit jeder Kit-Szene inkl. Touch-Mindesthöhe
  der Buttons, `KitStatChip.set_value` / `icon_texture` und die Vollzähligkeit
  plus Ladbarkeit des Icon-Satzes.

Ausführen: `Godot --headless --script res://Tests/<Name>.gd`
