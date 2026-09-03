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
    platzierten Gebäude. Wird bei jedem `GridManager.cell_changed` (Bau/Abriss)
    frisch aus `GridManager.get_all_buildings()` abgeleitet (Neuberechnung statt
    Delta-Buchhaltung, damit der Wert nie von der Gebäudeliste abdriftet).
    Signal `income_per_minute_changed(value)`.
  - **Einnahmen-Tick** – ein `Timer` (Intervall `TICK_INTERVAL_SECONDS = 1.0`)
    schreibt pro Tick `income_per_minute * (Intervall / 60)` per `earn()` aufs
    Geld. Zeitbasiert und damit unabhängig von der Framerate.
  - Reine, seiteneffektfreie Helfer (in `EconomyManagerTest` getestet):
    `sum_income(buildings)`, `tick_earnings(rate, interval_seconds)`.
- **`GridManager.get_all_buildings()`** – neue API: Kopie der Liste aller
  platzierten Gebäude-Nodes, Grundlage für die Einkommenssumme.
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

Nur Haus (`population_capacity = 8`) liefert derzeit Wohnraum. `jobs` der anderen
Gebäude sind schon in `BuildingData` gepflegt, werden aber noch nicht ausgewertet
(HT-E10).

### Zufriedenheit (HT-E9)

Die Zufriedenheit schließt die Kette `Gebäude → Happiness → Bevölkerung →
Steuern`: Krankenhaus und Schule heben sie, hohe Steuern und ein voller Staat
senken sie, und niedrige Zufriedenheit bremst bzw. stoppt den Zuzug. Damit lohnt
es sich, Wohnraum **vor** der Nachfrage zu bauen und Infrastruktur mitzuziehen.

- **`PopulationManager`** ist der **einzige Schreiber** von
  `GameManager.happiness` (außerhalb von Debug-Werkzeugen), analog zu
  `population`. Der Wert wird bei jeder relevanten Änderung frisch gerechnet
  (Neuberechnung statt Delta-Buchhaltung):

  `happiness = clamp(BASE_HAPPINESS + Σ Gebäude-Happiness − Steuer-Malus −
  Wohnraummangel-Malus, 0, 100)`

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
  - Neuberechnung wird angestoßen von `GridManager.cell_changed` (Gebäude),
    `GameManager.tax_rate_changed` (Steuer-Malus) und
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
  building_sum, tax_malus, shortage_malus)`, `happiness_growth_factor(happiness)`.
- **`.tres`** – Krankenhaus `happiness` 6 → 10, Schule 3 → 5 (Ticket-Vorgabe).
- **`DebugOverlay`** – neue Zeile „Zuzug/min" zwischen „Bevölkerung" und
  „Zufriedenheit".

Kein Balancing-Anspruch: alle Zahlen sind Platzhalter in benannten Konstanten
(Block „Zufriedenheit (HT-E9)" im `PopulationManager`).

## Anknüpfungspunkte für spätere Säulen

- **Staatskapazität (HT-E13):** `GridManager.get_occupied_count()` liefert die
  Anzahl belegter Zellen.
- **Positions-/Synergie-Effizienz (HT-E14):** Nachbarschafts-Abfragen setzen auf
  dem `GridManager`-Zellzustand auf (noch nicht implementiert).
- **Wirtschaft (HT-E6 / HT-E8):** umgesetzt – siehe Abschnitt „Säule
  Wirtschaft" inkl. Steuereinnahmen und einstellbarem Steuersatz. Offen bleibt
  die Modulation des Gebäude-Einkommens über Bevölkerung/Zufriedenheit.
- **Bevölkerung (HT-E7 / HT-E8 / HT-E9):** umgesetzt – siehe Abschnitt „Säule
  Bevölkerung" inkl. Steuer-Bremse und Zufriedenheits-Modulator auf den Zuzug.
  Offen bleiben Arbeitskräfte/Jobs (HT-E10) und der Wissens-Modulator auf
  `get_growth_rate_per_minute()` (HT-E11).
- **Zufriedenheit (HT-E9):** umgesetzt – siehe Abschnitt „Zufriedenheit (HT-E9)".
- **Wissen:** `BuildingData.knowledge` ist gepflegt (Schule 5); die Progression
  kann über `BuildingRegistry` bzw. `Building.data_assigned` andocken.
- **Upgrades (HT-E16):** Jede `Building`-Instanz hat eine eigene `BuildingData`;
  `level` / `upgrade_cost` sind vorbereitet.

## Debug

`DebugOverlay` (Autoload, F3) zeigt den kompletten `GameState` live plus die
Zeilen „Einkommen/min" und „Steuern/min" aus dem `EconomyManager`, die Zeile
„Bevölkerung: pop / cap" aus `PopulationManager.housing_capacity_changed`,
„Zuzug/min" aus `PopulationManager.growth_rate_per_minute_changed` (HT-E9) und
„Bebaut: n / 144" aus `GridManager.cell_changed`. Die Steuersatz-Zeile hat zwei
Buttons `–` / `+`, die den Satz zur Laufzeit durch die Stufen schalten (HT-E8).

## Tests

Selbsttests als `SceneTree`-Skripte (Exit-Code 0 = bestanden):

- `Tests/GridCoordsTest.gd` – Grid-Koordinaten-Funktionen.
- `Tests/BuildingRegistryTest.gd` – Vollzähligkeit der 6 Test-Gebäude,
  Menü-Reihenfolge nach `sort_order`, Rollen-Plausibilität der Werte,
  Verhalten bei unbekannter `id`.
- `Tests/EconomyManagerTest.gd` – Einkommenssumme (`sum_income`) inkl.
  Sonderfälle (leere Liste, Knoten ohne Daten), anteilige Tick-Gutschrift
  (`tick_earnings`), Steuereinnahmen (`tax_income`) und das Durchschalten der
  Steuersatz-Stufen (`next_tax_rate`) inkl. Rändern und krummen Ausgangswerten.
- `Tests/PopulationManagerTest.gd` – Wohnkapazitätssumme
  (`sum_population_capacity`) inkl. Sonderfälle, anteiliges Zuzugswachstum
  (`grow_toward`) inkl. Stopp an der Kapazitätsgrenze, der Steuer-Faktor auf
  die Zuzugsrate (`tax_growth_factor`) und die Zufriedenheit (HT-E9):
  Gebäude-Happiness-Summe (`sum_building_happiness`), Steuer-Malus
  (`tax_happiness_malus`), Wohnraummangel-Malus (`housing_shortage_malus`), das
  geklemmte Zusammenspiel (`compute_happiness`) und der Zufriedenheits-Faktor auf
  den Zuzug (`happiness_growth_factor`) inkl. Stagnation und Rändern.

Ausführen: `Godot --headless --script res://Tests/<Name>.gd`
