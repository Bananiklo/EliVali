# Systeme – Überblick

Kurzdoku der bereits implementierten Systeme und wie sie in die 5 Säulen und
den Core-Loop passen. Wird pro Epic ergänzt.

## Säule „Bauen"

### Spielwelt & Kamera (HT-E3)

- **`Scenes/World/World.tscn`** – Hauptszene. Enthält `WorldEnvironment`
  (prozeduraler Sky, Ambient) und ein `DirectionalLight3D` für eine neutrale,
  gleichmäßige Ausleuchtung auf dem Mobile-Renderer.
- **`CityMap`** (`Scripts/World/StateMap.gd`) – hält die Plattform des Staates und
  tauscht sie mit der Ausbaustufe (Epic HT-E29, siehe „Bauland-Expansion").
  Startplattform ist die `citybuildkarte.glb`, die alleinige Optik der
  Spielwelt: Boden-Platform, Randrahmen (`BuildBorder`), Bau-Kacheln
  (`BuildTiles`) sowie dekorative Bäume und Felsen (`Environment`). Die
  Baufläche reicht von -6 bis +6 auf X/Z und deckt sich damit exakt mit dem
  12×12-Grid. Die GLB bringt **keine** Kollision mit – der Raycast-Boden bleibt
  `StateGround`.
- **`StateGround`** (`Scripts/World/StateGround.gd`) – flache Bodenfläche mit
  dünnem Box-Collider auf **Physik-Layer 1**; der Collider ist die
  Zieloberfläche für alle Bau-Raycasts. In `World.tscn` auf `area_size = 12`
  gesetzt; Größe und Sichtbarkeit stellt seit Epic HT-E29 die `StateMap` nach
  der bebaubaren Fläche ein (Boden-Mesh und Randrahmen bleiben aus, solange die
  Plattform die Optik liefert). Gruppe `state_ground`, Methode
  `get_area_extent()`.
- **`CameraRig`** (`Scripts/World/CameraRig.gd`) – RTS-Kamera. Pan per
  `camera_pan_*` (WASD/Pfeile) und Bildschirmrand, Zoom per Mausrad und
  Magnify-Gesture, Drehung per `camera_rotate_*` (Q/E) und rechter Maustaste.
  Pan wird auf die **bebaubare Fläche** geclampt (HT-115: `get_pan_bounds()` aus
  `GridManager.active_bounds()`, siehe „Bauland-Expansion"; ohne Grid ersatzweise
  der Extent vom `StateGround`), Zoom auf
  `min_zoom`/`max_zoom`, die Drehung bewusst gar nicht. Alle Kennwerte `@export`.
  Touch (HT-E21): siehe „Touch-Steuerung" weiter unten, Drehung und Neigung
  (HT-E49): siehe direkt hier drunter.

### Kamera-Rework: Drehung & Neigung (HT-E49)

Für ein Spiel, bei dem die **Anordnung** des Staates zählt, reicht eine feste
Blickrichtung nicht: Ecken, die von der Standardansicht verdeckt liegen, waren
vorher gar nicht einsehbar. Das Rig trägt darum jetzt einen Drehwinkel, und die
Neigung ist kein fester Wert mehr.

- **Drehung um die Mitte der Baufläche (HT-198, HT-200)** – der Drehpunkt ist
  `AREA_CENTRE` (der Weltursprung, dort steht das Rathaus), nicht die aktuelle
  Kameraposition. `_apply_yaw()` dreht deshalb **beides**: den Blickwinkel
  (`rotation.y`) und den Zielpunkt, der um die Mitte kreist. Dadurch dreht sich
  der ganze Staat unter der Kamera weg, statt dass sie nur den Kopf wendet.
  - **Unbegrenzt**: es gibt keinen Anschlag, die Ansicht läuft durch volle 360°
    und zeigt jedes Gebäude auch von hinten. Nach vollen Umdrehungen faltet
    `_update_rotation()` `_yaw` und `_target_yaw` **gemeinsam** um `TAU` zurück –
    ihre Differenz und damit die Glättung bleiben dabei unverändert.
  - **Drei Eingabewege**, alle über dasselbe `_target_yaw` und dieselbe Glättung
    (`rotate_smoothing`, analog zu `zoom_smoothing`):
    gedrückte **rechte Maustaste** + Ziehen (`mouse_rotate_sensitivity`),
    **Q/E** (`camera_rotate_left`/`_right`, `rotate_speed_deg`) und die
    **Zwei-Finger-Geste** auf Touch (`touch_rotate_sensitivity`).
    Überall gilt direkte Manipulation: nach rechts gezogen dreht sich der Staat
    nach rechts.
  - **Folgearbeit an bestehenden Systemen**: `_update_pan()` dreht die
    Eingaberichtung über den reinen Helfer `pan_motion(direction, yaw)` mit, sonst
    schöbe W nach einer 90°-Drehung seitwärts. `_apply_view_offset()` (HT-196)
    misst den Versatz jetzt entlang der **Rechts-Achse des Rigs** statt entlang
    Welt-X. Der Gebietsclamp bleibt unverändert und greift bei jedem Drehwinkel.
- **Neigung zwischen Top-View und 45° (HT-199)** – statt `camera_pitch_deg`
  gibt es einen Bereich, gekoppelt an den Zoom: weit draußen fast senkrecht von
  oben (`camera_pitch_far_deg`, -85°), nah dran schräg
  (`camera_pitch_near_deg`, -45°), dazwischen linear (`pitch_for_zoom`, rein und
  getestet). Bewusst **kein** dritter Regler – die Neigung hängt an einer
  Steuergröße, die der Spieler ohnehin bedient.
  - `FLATTEST_PITCH_DEG = -45` / `STEEPEST_PITCH_DEG = -90` begrenzen beide
    Kennwerte hart. Die Kamera bleibt immer „in der Luft"; eine ebenerdige oder
    horizontnahe Sicht ist Design-Vorgabe, kein einstellbarer Wert.
  - Weil Neigung und Lage nicht mehr unabhängig sind, ersetzt **ein**
    `camera_boom_length` (14.2) die früheren `camera_height`/`camera_distance`:
    die Kamera sitzt auf einem Ausleger fester Länge, die Neigung entscheidet,
    wie viel davon Höhe und wie viel waagerechter Abstand ist. So blickt sie in
    jeder Stufe exakt auf das Rig. Der Übergang ist geglättet, weil er am schon
    geglätteten `_zoom` hängt.
- **Rechtsklick teilt sich auf (HT-200)** – der `BuildController` bricht die
  Platzierung erst beim **Loslassen** ab und nur, wenn der Zeiger unter
  `tap_slop_px` geblieben ist (`_handle_secondary_button`). Genau dieselbe
  Unterscheidung wie Tipp gegen Kamera-Pan beim Finger: Drehen kostet keine
  Platzierung, ein Rechtsklick auf der Stelle hebt weiterhin auf. Der `CameraRig`
  prüft zusätzlich `Input.is_mouse_button_pressed()`, damit die Ansicht nicht an
  der Maus kleben bleibt, wenn ein Panel das Loslassen abfängt.
- **`project.godot`** – neue Input-Actions `camera_rotate_left` (Q) und
  `camera_rotate_right` (E).
- Tests: `TouchInputTest` – reine Helfer (`classify_two_finger`,
  `pitch_for_zoom`, `pan_motion`) sowie in der echten `World.tscn` Pinch →
  flachere Neigung, Zwei-Finger-Streifen → Drehziel ohne Zoom, das Rig kreist um
  die Mitte, Rechts-Ziehen dreht proportional zum Weg und über 360° hinaus und
  behält den Platzier-Modus.

Kein Balancing-Anspruch: `touch_rotate_sensitivity` (0,35 °/px),
`mouse_rotate_sensitivity` (0,25 °/px), `rotate_speed_deg` (90 °/s),
`rotate_smoothing` (12) und `two_finger_deadzone_px` (1,5) sind Platzhalter als
`@export`.

### Grid- & Bausystem (HT-E4)

- **`GridManager`** (Autoload, `Scripts/Core/GridManager.gd`,
  `class_name GridState`) – reines Datengrid. Hält belegte Zellen als
  `Dictionary` (`Vector2i → Gebäude-Node`); ein fehlender Schlüssel bedeutet
  „frei". Der Manager enthält bewusst keine Bau-Logik und instanziiert nichts.
  - Konstanten: `GRID_SIZE = 20` (die Obergrenze, siehe „Bauland-Expansion"),
    `START_AREA_SIZE = 12` (die Startplattform, -6 bis +6 wie die
    `citybuildkarte.glb`), `CELL_SIZE = 1.0`, `CELL_COUNT = 400`,
    `INVALID_CELL = Vector2i(-1, -1)`.
  - Zustands-API: `is_valid_cell`, `is_free`, `get_cell_state`,
    `occupy(cell, building)`, `free_cell(cell)`, `get_building(cell)`,
    `get_building_cell(building)`, `get_occupied_count()`,
    `get_occupied_cells()`, `reset_grid()`, `get_neighbours(cell, mode)`.
  - Seit HT-112 trägt jede Zelle einen **zweiten, davon unabhängigen** Zustand:
    aktiv oder gesperrt (`is_active_cell`, `set_active_area`, `set_zone_active`,
    `get_active_cells`, `get_active_area_size`, `is_area_active`,
    `active_bounds`, `reset_active_cells`, Signal `active_cells_changed`).
    „Frei" heißt seitdem „aktiv **und** unbelegt" – Einzelheiten unter
    „Bauland-Expansion".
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
  – die gesamte Zeige-Interaktion und die **einzige Stelle mit Bau-Regeln**. Die
  UI (HT-E18) stellt nur Fragen und meldet Wünsche; Tastatur und Panel-Button
  laufen dadurch über denselben Pfad. Raycast Kamera → Boden → Zelle, dann:
  - **Platzier-Modus** (HT-E18/HT-65): `start_placement(data)` /
    `cancel_placement()` / `confirm_placement()`, dazu `set_target_cell(cell)`.
    Ein Tipp wählt die Zielzelle (Akzent-Markierung), das Bestätigen baut. Nach
    dem Bau bleibt der Modus aktiv (mehrere Gebäude hintereinander), nur die
    Zielmarkierung wird zurückgesetzt. Signale `placement_changed(data)` und
    `placement_status_changed(status)`.
  - `get_placement_status()` liefert den Grund, der gerade gegen den Bau spricht,
    als Schlüssel (`PLACEMENT_OK` / `_NO_TARGET` / `_OCCUPIED` / `_LOCKED_LAND` /
    `_LOCKED` / `_NO_MONEY` / `_NO_CAPACITY`) – der Controller kennt die Regel, die
    `PlacementBar` die Formulierung. Der Zustand zieht auch ohne Zutun des
    Spielers nach (Einnahmen-Tick, Kapazität, Level-Aufstieg).
  - Die frühere Hover-/Ziel-Markierung (zwei flache Quads) ist seit HT-E39 die
    **Vorschau** (`PlacementGhost`, siehe unten): Umriss, Größe und Zustand an
    einer Stelle. Ohne Maus (Touch) folgt sie nicht dem Zeiger, sondern steht
    erst auf der angetippten Zelle.
  - Linksklick auf eine belegte Zelle → `select_building_at(cell)` (gelbe
    Randmarkierung, Signal `selection_changed`, öffnet das Gebäude-Panel);
    Linksklick auf freien Boden oder Rechtsklick → `deselect()`. Der Rechtsklick
    wirkt seit HT-200 erst beim Loslassen und nur, wenn der Zeiger stehen
    geblieben ist – gezogen gehört er der Kamera-Drehung.
  - Jeder Klick rechnet seine **eigene** Bildschirmposition in eine Zelle um
    (`_cell_at`), statt die Hover-Zelle des letzten Frames zu nehmen – auf Touch
    springt der Finger zwischen zwei Frames.
  - `demolish_selected()` (Aktion `build_demolish`, Entf / X, und der
    Abriss-Button) → Gebäude entfernen + `free_cell`; `refund_ratio` (Export,
    Default 0) erstattet `Building.get_cost() * refund_ratio` an
    `GameManager.money`. Gebäude mit `BuildingData.demolishable == false`
    (Rathaus, HT-E17) prallen mit `Toast`-Hinweis ab.
  - Beim Start stellt `_place_initial_town_hall()` das einzigartige Rathaus
    (`id &"town_hall"`) mittig als 2×2 ins Grid (`occupy_area`), ohne Baukosten
    und ohne Kapazitätsprüfung – es ist die Quelle der Staatskapazität. Die
    Mitte kommt seit HT-115 aus der **aktiven** Fläche
    (`start_town_hall_origin(bounds, size)`, statisch und getestet) und nicht
    mehr aus der Grid-Größe: das Grid ist seit der Bauland-Expansion größer als
    der Staat.
  - `@export`: `building_scene` (die generische `Building.tscn`),
    `build_menu_path`, `refund_ratio`, `ground_mask`, `color_selection`
    (Warnfarbe aus den `UiTokens` für die Auswahl-Markierung; frei/belegt/Ziel
    trägt die Vorschau selbst).

### Bauland-Expansion (Epic HT-E29)

Der Staat fängt auf der ganzen Startplattform an – Platz muss niemand kaufen.
Größer wird das Gebiet über das **Rathaus**: ab einer bestimmten Ausbaustufe
wächst die bebaubare Fläche, und die Karte wird gegen eine größere Plattform
getauscht. Neues Bauland ist damit kein Posten auf der Rechnung, sondern die
sichtbare Folge davon, dass der Staat selbst gewachsen ist – und weil die
Anordnung über den Erfolg entscheidet (Synergien, HT-E14), ist mehr Fläche auch
mehr Spielraum im Puzzle.

- **`GridManager`** (HT-112) trägt den Zustand: neben „belegt/frei" jetzt
  „aktiv/gesperrt".
  - `GRID_SIZE = 20` ist die **Obergrenze**, nicht die Startgröße: das Grid ist
    so groß wie die größte Ausbaustufe. `START_AREA_SIZE = 12` ist die
    Startplattform (`citybuildkarte.glb`, -6 bis +6) und zugleich die
    Rückfallebene ohne Stufen-Katalog.
  - `is_active_cell(cell)`, `set_active_area(size)` (mittiges Quadrat),
    `set_zone_active(cells)`, `get_active_cells()`, `get_active_count()`,
    `get_active_area_size()`, `is_area_active(origin, size)`, `active_bounds()`,
    `reset_active_cells()`, Signal `active_cells_changed`.
  - `is_free(cell)` ist seitdem „aktiv **und** unbelegt"; Zellen außerhalb des
    Staatsgebiets melden `CellState.OCCUPIED`. Damit greift die Grenze überall,
    wo schon nach „frei" gefragt wurde – auch bei `is_area_free` und `occupy`.
  - `reset_grid()` lässt die aktive Fläche bewusst stehen: beim Laden steht das
    Gebiet vor dem Wiederaufbau (HT-116), ein Reset würde die geladenen Gebäude
    außerhalb landen lassen.
- **`LandStageData`** (`Scripts/World/LandStageData.gd`, HT-113) – eine
  Ausbaustufe als reine Daten: `id`, `display_name`, `required_town_hall_level`,
  `area_size` (Kantenlänge des mittigen Quadrats) und `map_scene` (die Plattform
  dieser Stufe). Dazu die reinen, statischen Helfer `stage_for_level(stages,
  level)` (die letzte erfüllte Stufe) und `area_for_level(stages, level,
  fallback)` (aufs Grid geklemmt).
  - Balancing steht explizit je `.tres` in `Data/LandStages/` – keine Formel:

    | Stufe | ab Rathaus-Stufe | Fläche | Plattform |
    | --- | --- | --- | --- |
    | `stage_start` „Staatsgebiet" | 1 | 12 × 12 | `citybuildkarte.glb` |
    | `stage_expanded` „Erweitertes Staatsgebiet" | 5 | 16 × 16 | `citybuildkarte2.glb` |
    | `stage_metropolis` „Großes Staatsgebiet" | 10 | 20 × 20 | `citybuildkarte3.glb` |

    Die beiden verschobenen Karten (HT-187) stehen in `Stage2.tres` /
    `Stage3.tres` **ohne `uid=`** und nur mit ihrem Pfad. Grund: der UID-Cache
    von Godot (`.godot/uid_cache.bin`, nicht versioniert) hatte
    `uid://xul71b60nxgl` noch auf den alten Ort unter `Scenes/Buildings/`
    zeigen. Beim Laden gewinnt die UID über den Pfad – die Karte war dort nicht
    mehr, `Stage3.tres` liess sich deshalb gar nicht laden und fiel still aus dem
    Katalog. Ergebnis: Rathaus 10 blieb bei 16 × 16, weil es die 20er-Stufe zur
    Laufzeit nicht gab. Ohne `uid=` entscheidet der Pfad, und ein veralteter
    Cache kann keine Stufe mehr verschlucken. Dass **jede** Datei im Ordner auch
    wirklich ankommt, prüft `LandStageTest._test_catalog`; ein Fehlschlag beim
    Laden ist seitdem ein `push_error` und keine Warnung mehr.

  - Die größte Stufe füllt das Grid genau aus, die erste ist genau die
    Startfläche – beides prüft `LandStageTest`, damit Daten und Grid nicht
    auseinanderlaufen.
  - Das Rathaus reicht dafür bis `max_level = 10` (Stufen 7–10 in
    `Data/Buildings/TownHall.tres`, siehe „Gebäude-Upgrades"); `LandStageTest`
    prüft, dass es die höchste verlangte Stufe wirklich erreichen kann.
  - Alle drei Plattformen liegen seit HT-187 in `Scenes/World/` und sind in den
    `.tres` eingetragen; der Ersatzboden des `StateGround` ist damit wieder das,
    was er sein soll – eine Rückfallebene und kein Regelfall.
- **`LandStageManager`** (Autoload, `Scripts/World/LandStageManager.gd`,
  `class_name LandStageLedger`) – rechnet aus der Rathaus-Stufe die Fläche aus
  und überträgt sie ans Grid. `get_all()`, `get_current()`,
  `next_town_hall_level()` (Ausblick fürs UI), `refresh()`,
  `apply_for_town_hall_level(level)` und `restore_for_town_hall_level(level)`
  (dasselbe ohne Meldung, fürs Laden).
  - Die Rathaus-Stufe kommt aus dem Grid über `ProgressionCore.town_hall_level()`
    – dieselbe Quelle wie beim Staatslevel, damit es dafür nicht zwei
    Auslegungen gibt. Angestoßen wird die Rechnung von `cell_changed` und
    `building_changed`.
  - Signale: `stage_changed(stage)` bei jedem Wechsel (auch beim Laden) und
    `stage_reached(stage)` nur beim echten Aufstieg im laufenden Spiel.
  - Der Zustand ist vollständig **abgeleitet** und steht darum nicht im
    Spielstand.
- **`StateMap`** (`Scripts/World/StateMap.gd`, Node `CityMap` in `World.tscn`) –
  hält immer genau eine Plattform und tauscht sie bei `stage_changed`. Bringt
  eine Stufe keine eigene `map_scene` mit, bleibt die bisherige stehen und der
  `StateGround` legt ringsum seine schlichte Fläche in der neuen Größe darunter
  (knapp tiefer, damit nichts flackert). So ist neues Bauland sofort sichtbar
  und bebaubar, auch bevor es die größere `.glb` gibt.
  - In beiden Fällen folgt der `StateGround` der bebaubaren Fläche: sein
    Collider ist die Zieloberfläche aller Bau-Raycasts, außerhalb des
    Staatsgebiets landet ein Tipp also gar nicht erst auf einer Zelle.
  - Wie viel die Plattform abdeckt, wird **gemessen** und nicht aus
    `LandStageData.area_size` geglaubt (`_covered_area()`). Der Unterschied
    zählt genau dann, wenn etwas nicht stimmt: eine Karte, die kleiner ist als
    die Stufe behauptet, würde sonst als volle Abdeckung gelten – und weil der
    `StateGround` sich dann versteckt, stünde der Staat auf gar nichts mehr.
    Gemessen fällt der Boden in dem Fall wieder ein.
  - **Jede Karte wird beim Einhängen zentriert** (`center_platform()`): die
    `.glb`s der Stufen sind in Blender nebeneinander modelliert
    (`citybuildkarte2.glb` mit +32 auf X, `citybuildkarte3.glb` mit +70), damit
    man sie in einer Reihe vergleichen kann. Ungerückt läge die neue Karte beim
    Rathaus-Upgrade weit rechts neben dem Staatsgebiet und unter den bereits
    gebauten Häusern wäre nichts mehr. Der Versatz wird darum nicht eingetragen,
    sondern gemessen: die Mitte des Kachelfelds (`BuildTiles*`) kommt auf den
    Weltursprung – denselben Mittelpunkt, um den auch das Grid und jede
    Ausbaustufe zentriert sind. Beim Wachsen verschiebt sich damit nichts, es
    kommen nur Felder dazu. `LandStageTest` misst das für jede Stufe nach.
- **`BuildController`** (HT-114): neuer Platzier-Zustand
  `PLACEMENT_LOCKED_LAND` – ein eigener Grund und kein „belegt". Er trifft vor
  allem Mehrfeld-Gebäude an der Kante; die Vorschau zeigt dafür das
  Schloss-Symbol, die `PlacementBar` sagt „Hier endet der Staat – ein größeres
  Rathaus schafft Platz."
- **`GameUi`** macht aus dem Aufstieg einen Moment (`stage_reached`): derselbe
  Vollbild-Akzent wie beim Level-Aufstieg (HT-149) plus eine Karte im
  Benachrichtigungs-Zentrum („Neues Bauland · Erweitertes Staatsgebiet · 16 × 16
  Felder").
- **Kamera** (HT-115): `CameraRig.get_pan_bounds()` folgt `active_bounds()` und
  wird bei jeder Änderung neu gesetzt – die Ansicht wächst mit dem Staat.
- **Spielstand** (HT-116): die Fläche steht **nicht** im Spielstand, sie folgt
  aus dem Rathaus. Beim Laden liest `SaveLedger.town_hall_level_in(entries,
  registry)` die Rathaus-Stufe aus den Gebäude-Einträgen, setzt darüber das
  Gebiet und baut **erst danach** die Gebäude auf. `new_game()` setzt auf
  Rathaus-Stufe 1 und damit auf die Startfläche zurück.
  - Weil das Grid für dieses Epic von 12 auf 20 gewachsen und um den Ursprung
    zentriert ist, meint dieselbe Zellkoordinate seitdem einen anderen Ort:
    `SAVE_VERSION = 2`, und `migrate_building_cells()` rückt die Gebäude älterer
    Spielstände um die halbe Differenz nach innen.

Bildschirmfotos: `Docs/Screenshots/HT-E29/`.

Tests: `LandStageTest` (Katalog, Passung zum Grid, `stage_for_level` /
`area_for_level`, Wachstum samt Meldung, stilles Wiederherstellen),
`GridAreaTest` (aktive Fläche), `TouchInputTest` (mitwachsende Pan-Grenze),
`SaveManagerTest` (Zell-Migration, Rathaus-Stufe aus den Einträgen),
`SaveRoundTripTest` (Rathaus ausbauen, neue Fläche bebauen, laden, Neugründung).

### Gebäude als Datensystem (HT-E5)

Gebäude sind vollständig datengetrieben: ein Ressourcen-Typ, ein Katalog-Autoload,
eine generische Szene, sechs Test-Gebäude und ein Baukatalog.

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
    nur Versorgungsbauten), `unlock_level` (Mindest-Staatslevel; vom `BuildCatalogUI`
    und `BuildController` erzwungen, HT-E15).
  - Darstellung: `mesh` (optional), `mesh_color` (Platzhalter-Würfel-Einfärbung),
    `icon` (monochromes Menü-Icon aus `Assets/Icons/` für Bau-Karte und
    Gebäude-Panel, HT-64).
  - Ausbaustufen (HT-E19): `levels: Array[BuildingLevelData]` – Preis und Wirkung
    je Stufe explizit; die `get_*`-Getter lesen daraus. Siehe „Datengetriebene
    Gebäude-Level-Tabellen (HT-E19)". Die Rohfelder oben bleiben als
    Formel-Fallback.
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
- **`BuildCatalogUI`** (`Scenes/UI/BuildCatalog.tscn` +
  `Scripts/UI/BuildCatalog.gd`, `extends CanvasLayer`) – Baukatalog als
  Schublade am rechten Rand (Epic HT-E48; löst die waagerechte Bau-Leiste
  HT-64 ab). Erzeugt pro `BuildingRegistry`-Eintrag mit
  `player_buildable == true` eine Karte (`BuildCard`) in einer `ButtonGroup` –
  das Rathaus taucht daher nicht auf. Signal `building_selected(data)`, Getter
  `get_selected_data()`. Die `GameUi` hängt `BuildController.start_placement`
  daran; der Controller selbst kennt die Bau-UI nicht. Aussehen, Gruppierung
  und Zustände: siehe „Baukatalog-Schublade (Epic HT-E48)" unter „Spiel-UI".

Beim Platzieren erhält jede Instanz über `BuildingData.duplicate()` eine eigene
Kopie, damit spätere Pro-Gebäude-Zustände (Level/Upgrades, HT-E16) die geteilte
Katalog-Resource nicht verändern.

### Bau-Vorschau & Platzier-Komfort (Epic HT-E39)

Das Platzieren ist der Kern-Moment des Spiels und war der schwächste Moment auf
dem Bildschirm: eine flache eingefärbte Kachel, das Gebäude erschien erst **nach**
dem Bestätigen. Der Spieler hat blind gebaut und zweimal getippt, obwohl die
Regel-Prüfung längst alles wusste. Diese Epic macht daraus eine sichtbare
Entscheidung.

#### Vorschau in der Welt (HT-150 / HT-151)

**`Scripts/World/PlacementGhost.gd`** (`class_name PlacementGhost`,
`extends Node3D`) – ein Kind des `BuildController`, das die früheren
`_hover_marker`/`_target_marker` vollständig ersetzt.

- Auf der Zelle steht das **Modell der Stufe 1** in exakt der Größe und Position,
  die es nach dem Bau hätte. Zentrierung und Skalierung kommen aus denselben
  statischen Helfern wie beim gebauten Gebäude
  (`Building.center_model_content` / `Building.merged_aabb` /
  `Building.placeholder_mesh`) – keine zweite Rechnung, die auseinanderlaufen
  könnte. Gebäudetypen ohne Modell-Szene zeigen ihr Ersatz-Mesh, kein Sonderweg.
- **Zwei Ausbaustufen der Information**, gekoppelt an den Entdeckt-Zustand aus
  HT-193:
  - *noch nie platziert* → unbeleuchtete **schwarze Silhouette**: Grundfläche,
    Höhe und Umriss stimmen, Farben und Details fehlen.
  - *schon einmal platziert* → dasselbe Modell halbtransparent, nach Zustand
    eingefärbt.
  Beides läuft über **dasselbe** `material_override` auf allen `MeshInstance3D`
  der Vorschau; die Silhouette ist damit garantiert der echte Umriss und keine
  zweite, von Hand gepflegte Darstellung.
- **Footprint-Rahmen** (HT-151): Füllfläche plus vier Kanten decken die *volle*
  Grundfläche ab (`_footprint_for`, also 2×2 beim Rathaus). Weil an einer
  schwarzen Silhouette keine Modellfarbe zur Verfügung steht, trägt der Rahmen
  den Zustand – in beiden Fällen.
- **Zustandsfarben** aus `PlacementGhost.color_for_status(status)` (statisch,
  getestet): OK = Akzent, belegt/gesperrt = Negativ, kein Geld/keine Kapazität =
  Warnung, kein Ziel = gedämpft. Dieselbe Funktion färbt die Hinweiszeile der
  `PlacementBar` – Welt und Leiste behaupten nie Verschiedenes.
- **Sperr-Grund als Symbol** (`icon_for_status`): `Sprite3D` in Billboard-Modus
  über der Vorschau zeigt Schloss / Münze / Kapazität / Kreuz. Farbe allein
  reicht nicht (Farbfehlsichtigkeit); wo es nichts zu erklären gibt (bereit, kein
  Ziel), bleibt das Symbol aus.
- Die Vorschau hat **keine Kollision** (`_strip_collision` räumt
  `CollisionObject3D`/`CollisionShape3D` aus dem instanziierten GLB), wirft
  keinen Schatten, belegt keine Zelle und steht nie im Grid. Ein Kartenwechsel
  baut das neue Modell auf, bevor das alte abgeräumt wird – kein Flackern.
- Deckkraft, Silhouettenfarbe, Tint-Stärke, Rahmenbreite und Symbolgröße sind
  `@export`-Werte: nachjustierbar ohne Code-Änderung.
- Screenshots: `Docs/Screenshots/HT-150/` (Silhouette, entdecktes Modell,
  gesperrter Zustand).

#### Schnellbau (HT-152)

Der ausdrückliche Bestätigen-Schritt (HT-65) ist für Touch gedacht, kostet beim
Aufbau von zehn Häusern aber zwanzig Tipps.

- `BuildController.set_quick_build(enabled)` / `is_quick_build()`; die
  Entscheidung selbst ist der reine, getestete Helfer
  `should_build_immediately(quick_build, status)` – gebaut wird **nur** bei
  `PLACEMENT_OK`. Eine ungültige Zelle bleibt folgenlos: die Vorschau steht rot
  da, die Leiste nennt den Grund, ein danebengegangener Tipp kostet nichts.
- Der Platzier-Modus bleibt nach dem Bau aktiv (Verhalten wie bisher). Umschalten
  mitten im Platzieren verwirft die gewählte Zielzelle **nicht**.
- In der `PlacementBar` sitzt der `CheckButton` „Direkt bauen" in Touch-Größe
  (`UiTokens.TOUCH_MIN`); „Bauen" heißt dann „Fertig" und beendet den Modus, weil
  es nichts mehr zu bestätigen gibt.

#### Wirkungs-Vorschau (HT-154)

Die Game-DNA sagt: die Anordnung entscheidet, nicht der kurze Weg. Genau diese
Entscheidung konnte der Spieler nicht treffen – er sah die Wirkung einer Position
erst, *nachdem* er gebaut hatte.

- `BuildController.get_placement_impact() -> Dictionary` (Aufbau in
  `empty_impact()`): `valid`, `income`, `synergy_income`, `jobs`, `housing`,
  `happiness`, `synergy_happiness`.
- Die Rechnung **dupliziert keine Formel**: die Nachbarschafts-Paare kommen aus
  `SynergyCatalog.pairs_for_candidate(grid, cell, id)` (rein hypothetisch, das
  Grid wird nicht angefasst; ein mehrfeldiger Nachbar zählt einmal), die
  Einkommensrate aus `EconomyLedger.building_income` /
  `synergy_income_factor`, die Kennwerte je Stufe aus der `BuildingData`.
  `synergy_income` ist die Differenz „mit" minus „ohne" den Beitrag *dieser*
  Zelle und kann negativ sein.
- Aktualisierung nur bei **Zellwechsel** über
  `placement_impact_changed(impact)` – nicht je Frame, damit die
  Nachbarschafts-Iteration beim Ziehen nicht spürbar wird.

### Positions- & Synergie-Effizienz (HT-E14)

Die Position im Grid bekommt Bedeutung: benachbarte Gebäudetypen verändern die
Zufriedenheit und (seit HT-91) die Produktivität. Damit wird das Platzieren
selbst zur strategischen Entscheidung (Puzzle-DNA statt Wege-Effizienz).

- **`GridManager.get_neighbours(cell, mode)`** (HT-47/#63) – liefert die belegten
  Nachbarzellen; Details im Abschnitt „Grid- & Bausystem".
- **`GridManager.get_occupied_cells()`** – neue read-only API: Kopie aller
  belegten Zellen, Basis für die Nachbarschafts-Iteration.
- **`SynergyRuleData`** (`Scripts/Core/SynergyRuleData.gd`, `extends Resource`) –
  reine Datenbeschreibung einer Regel, keine Logik (Muster wie `BuildingData`):
  `id`, `display_name`, `type_a` / `type_b` (Gebäude-ids, ungeordnet), `effect`
  (freier `StringName`-Schlüssel wie `SkillData.effect_type`; ausgewertet werden
  `&"happiness"` und – seit HT-91 – `&"productivity"`), `value` (Betrag je
  benachbartem Paar, darf negativ sein).
  Helfer `involves(id_x, id_y)` prüft die Typen reihenfolge-unabhängig.
- **`SynergyRegistry`** (Autoload, `Scripts/Core/SynergyRegistry.gd`,
  `class_name SynergyCatalog`) – lädt beim Start alle `.tres` aus
  `res://Data/Synergies/` (inkl. `.remap`, Warnungen bei falschem Typ / fehlender
  oder doppelter `id` / unvollständigen Typen – Muster wie `BuildingCatalog`).
  Die Regeln lesen zwei Fach-Manager, jeder für seinen eigenen `effect`-Topf:
  `PopulationManager` (`&"happiness"`, HT-49/#65) und `EconomyManager`
  (`&"productivity"`, HT-91/#116) – beide typisiert über `/root/SynergyRegistry`.
  API: `get_all()`, `get_rule(id)`, `has(id)`, `count()`,
  `sum_effect_for_pairs(pairs, effect_name)` (summiert `value` jeder Regel, deren
  `effect` passt und deren Typen zum Paar passen) sowie statisch
  `collect_adjacent_type_pairs(grid)` (sammelt aus dem Grid jedes benachbarte
  Gebäudepaar genau einmal, entdoppelt über die Zellen, Standard-Nachbarschafts-
  modus `GridState.DEFAULT_NEIGHBOUR_MODE`).
- **`Data/Synergies/*.tres`** – 5 Test-Regeln, bewusst wenige:
  - auf `happiness` (HT-E14): Wohnen neben Schule **+3**, Wohnen neben
    Krankenhaus **+3**, Wohnen neben Fabrik **−5**.
  - auf `productivity` (HT-91, Prozentpunkte aufs Einkommen): Büro neben Schule
    **+8 %**, Fabrik neben Krankenhaus **−6 %**.
- **`PopulationManager`** (HT-49/#65) – rechnet den Synergie-Beitrag in die
  Zufriedenheit ein: `_synergy_happiness_sum` wird bei jedem
  `GridManager.cell_changed` (Bau/Abriss) frisch aus
  `SynergyCatalog.collect_adjacent_type_pairs()` + `sum_effect_for_pairs(…,
  &"happiness")` abgeleitet und geht als eigener Summand in
  `compute_happiness()` ein (positiv wie negativ, wie die Gebäude-Happiness).
  Neuberechnung nur bei relevanten Änderungen, nicht im Zuzugs-Tick. Signal
  `synergy_happiness_changed(value)` und Getter `get_synergy_happiness_sum()`.
- **`EconomyManager`** (HT-91/#116) – rechnet den zweiten Effekt-Topf ins
  Einkommen ein, siehe „Synergie-Produktivität (HT-91)" unter der Säule
  „Wirtschaft".
- **`DebugOverlay`** – Zeile „Synergie (Zufr.)" (mit Vorzeichen) unter
  „Zufriedenheit", seit HT-91 dazu „Synergie (Prod.)" bei den Wirtschaftszeilen.
- Reiner, seiteneffektfreier Helfer (in `SynergyRulesTest` getestet):
  `SynergyCatalog.collect_adjacent_type_pairs(grid)`.

Die beiden Effekt-Töpfe sind streng getrennt: `sum_effect_for_pairs()` filtert
über `effect`, ein Paar zählt also nie in beide Größen (außer eine Regel sagt es
ausdrücklich). Preis der Trennung: die Nachbarschaft wird pro `cell_changed`
zweimal durchlaufen (einmal je Manager). Bei 12×12 Zellen vernachlässigbar – und
die Manager bleiben unabhängig voneinander.

Kein Balancing-Anspruch: alle fünf Werte (+3 / +3 / −5 / +8 % / −6 %) sind
Platzhalter in den `.tres`.

### Rathaus (HT-E17)

Das Rathaus (Verwaltungsgebäude) ist das Herz des Staates: **einzigartig**, ein
**2×2-Gebäude**, das beim Spielstart mittig im Grid steht, die **Staatskapazität**
liefert (übernimmt die Rolle der früheren 1×1-„Regierung") und nur per Upgrade
wächst – nicht abreißbar, nicht neu platzierbar.

- **`Data/Buildings/TownHall.tres`** – `id &"town_hall"`, `display_name
  "Rathaus"`, `model_scene = VerwaltungsgebaeudeLvl1.glb` (bringt seine
  Materialien/Texturen selbst mit), `player_buildable = false`, `demolishable =
  false`, `state_capacity_per_level = [100, 250, 500]`, `state_capacity_cost =
  0`. Ersetzt die alte `Government.tres`. Seit HT-156 steht die 2×2-Belegung als
  `footprint = Vector2i(2, 2)` in derselben Datei, und `allow_variation = false`
  hält das Wahrzeichen gerade (HT-159).
- **`GridManager`** – Mehrfeld-Belegung: `is_area_free` / `occupy_area` /
  `free_area`,
  `cells_in_area`, `area_to_world`. `get_all_buildings()` entdoppelt das Rathaus,
  damit Kapazitäts-, Happiness- und Job-Summen es einmal zählen. `SynergyCatalog`
  überspringt ein Mehrfeld-Gebäude als seinen eigenen Nachbarn.
- **`BuildController`** – `_place_initial_town_hall()` im `_ready`: Rathaus mittig
  (Zellen (5,5)–(6,6)) über `occupy_area`, eigene `data.duplicate()`, ohne
  Baukosten/Kapazitätsprüfung. Der Abriss (`build_demolish`) prallt bei
  `demolishable == false` mit `Toast`-Hinweis ab. TODO(HT-E16): die eigentliche
  Upgrade-Aktion (Level 1→2→3, Modell-/Kapazitätswechsel über
  `state_capacity_per_level`).
- **`BuildCatalogUI`** – zeigt nur Typen mit `player_buildable == true`; das
  Rathaus ist damit nicht baubar. Zusätzlich sperrt es Gebäude mit `unlock_level >
  state_level` (HT-E15).
- Tests: `GridAreaTest` (Mehrfeld-Belegung inkl. Dedup), `BuildingRegistryTest`
  (Rathaus-Flags), `SynergyRulesTest` (2×2 ist nicht sein eigener Nachbar).

Kein Balancing-Anspruch: Kosten und Kapazitäts-Level sind Platzhalter in der
`.tres`. (Die Modellgröße ist seit HT-155 keine gepflegte Zahl mehr, sondern
gemessen – siehe Epic HT-E40.)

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
  - `level_visual_scale_step` – zusätzlicher Größenzuwachs je Stufe, damit ein
    Upgrade auch bei Platzhalter- und Ein-Modell-Gebäuden sichtbar war.
    **Entfällt seit HT-155** (Epic HT-E40): der sichtbare Zuwachs ist heute der
    Füllgrad der Kachel, nicht ein frei multiplizierender Faktor.
  - Die Fach-Systeme lesen die Kennwerte über die neuen Getter (`get_income()`,
    `get_jobs()`, `get_population_capacity()`, `get_knowledge()`,
    `get_state_capacity_cost()`, `get_happiness()`), nicht mehr direkt aus den
    Rohfeldern – so wirkt `level` überall, ohne die Katalog-Basiswerte zu
    verändern.
  - Reine, seiteneffektfreie Helfer (in `BuildingUpgradeTest` getestet):
    `scaled_by_level(base, level, growth)`, `get_next_upgrade_cost()`,
    `capacity_cost_delta_for_next_level()`, `can_upgrade()`,
    `model_scene_for_level()`, `cell_fill_for()` (seit HT-155).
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
  (`max_level = 4`, `Bürolvl1..4`), Rathaus (`max_level = 10`,
  `VerwaltungsgebaeudeLvl1..6`, `state_capacity_per_level` auf 10 Einträge
  erweitert). Fabrik, Krankenhaus und Schule bleiben bei `max_level = 3` ohne
  Level-Modell (sichtbar über die Skalierung).
- **`project.godot`** – neue Input-Action `build_upgrade` (U).

Kein Balancing-Anspruch: alle Wachstumsraten, `max_level`-Werte und die
Rathaus-Kapazitäten `[100, 250, 500, 850, 1300, 1900, 2600, 3400, 4300, 5300]`
sind Platzhalter.

Das Rathaus reicht seit Epic HT-E29 bis **Stufe 10**, weil daran das
Staatsgebiet hängt (Stufe 5 und 10 vergrößern es). Die Stufen 7–10 setzen die
bisherige Reihe fort – `upgrade_cost` weiter in 450er-Schritten (3000, 3450,
3900, 4350), Jobs 20/23/25/28, gelieferte Staatskapazität 2600/3400/4300/5300.
Eigene Modelle gibt es für sie noch nicht: sie tragen das Modell von Stufe 6.

> **Seit HT-E19** kommen die Stufenwerte primär aus einer expliziten Tabelle
> (`BuildingData.levels`); die hier beschriebene Wachstumsformel
> (`level_stat_growth`, `upgrade_cost_growth`) ist nur noch der Fallback für
> Gebäude ohne Tabelle. Siehe „Datengetriebene Gebäude-Level-Tabellen (HT-E19)".

### Datengetriebene Gebäude-Level-Tabellen (HT-E19)

Statt die Stufenwerte aus einer Wachstumsformel abzuleiten, bekommt jeder
Gebäudetyp eine explizite Tabelle: Preis **und** Wirkung jeder Ausbaustufe stehen
direkt im Godot-Inspector und sind ohne Code anpassbar. Kein Balancing-Anspruch –
nur die Datenstruktur; die Werte sind das bisherige Formel-Ergebnis, Stufe für
Stufe eingetragen.

- **`BuildingLevelData`** (`Scripts/Buildings/BuildingLevelData.gd`,
  `extends Resource`) – Kennwerte **einer** Ausbaustufe, keine Logik (Muster wie
  `BuildingData`). Alle Felder `@export`: `build_cost` (Platzier-Kosten, nur
  Level 1 zählt), `upgrade_cost` (Kosten für den Sprung **auf** diese Stufe),
  `income`, `population_capacity`, `jobs`, `knowledge`, `happiness`,
  `state_capacity_cost`, `state_capacity_supply` (löst
  `BuildingData.state_capacity_per_level` ab), optional `model_scene`.
- **`BuildingData`** (`Scripts/Buildings/BuildingData.gd`) – neues Feld
  `@export var levels: Array[BuildingLevelData]` (Index 0 = Level 1). Ist die
  Liste gefüllt, lesen die `get_*`-Getter (`get_income`, `get_jobs`,
  `get_population_capacity`, `get_knowledge`, `get_happiness`,
  `get_state_capacity_cost`) den zum `level` passenden Eintrag (Index geklemmt);
  sonst rechnet die HT-E16-Formel weiter (Rückwärtskompatibilität, mit einmaliger
  `push_warning`).
  - `get_cost()` – Platzier-Kosten aus `levels[0].build_cost` (sonst `cost`).
  - `get_next_upgrade_cost()` – `levels[level].upgrade_cost` (Preis für die
    nächste Stufe).
  - `get_state_capacity_supply()` / `is_supply_building()` – gelieferte Kapazität
    bzw. Versorgungsbau-Erkennung aus der Tabelle (Fallback: die Alt-Liste
    `state_capacity_per_level`).
  - `effective_max_level()` – `levels.size()`, sonst das `max_level`-Feld;
    `can_upgrade()` und die Panel-Anzeige richten sich danach.
  - `level_data(level)` – geklemmter Tabelleneintrag oder `null` (dann Formel).
- **Konsumenten auf die Getter umgestellt:** `Building.get_cost()`,
  `BuildController` (Platzier-Kosten & -Kapazität, „höchste Stufe"-Meldung),
  `BuildCard`, `BuildCatalogUI`, `PlacementBar`, `BuildingPanel` (Stufenanzeige,
  Staatskapazität), `ProgressionManager` (`sum_capacity_supply`,
  `town_hall_level`).
- **`Data/Buildings/*.tres`** – alle 6 Gebäude tragen jetzt eine `levels`-Tabelle
  mit einem Eintrag je `max_level`. Werte = bisheriges Formel-Ergebnis
  (Upgrade-Preise auf ganze Beträge gerundet). Das Rathaus führt seine
  Kapazität je Stufe in `state_capacity_supply`. Die Roh-Basisfelder (`income`,
  `jobs`, …) bleiben als Formel-Fallback-Saat erhalten.
- Reine Helfer / Tests: `BuildingUpgradeTest` (Tabellen-Lookup, Index-Klemmung,
  Upgrade-Preise, Kapazitäts-Delta, Versorgung, Formel-Fallback bei leerer
  Tabelle), `BuildingRegistryTest` (`_test_level_tables`: Tabellenlänge je
  Gebäude, `get_cost` = Level-1-`build_cost`, nicht fallende Getter je Stufe).

Kein Balancing-Anspruch: alle Tabellenwerte sind die übertragenen
Platzhalter-Formelwerte, jetzt pro Stufe direkt editierbar.

### Gebäude-Optik: Größen, Level-Modelle & Standort-Vielfalt (Epic HT-E40)

Vier zusammenhängende Fragen an einer Stelle beantwortet: **wie groß** ein
Gebäude ist, **wie viel Platz** es braucht, **welches Modell** es je Stufe zeigt
und **wie sehr** zwei gleiche Gebäude sich unterscheiden dürfen.

Vorher hing die Größe an zwei von Hand gepflegten Zahlen (`model_scale` je
Gebäude, `level_visual_scale_step` je Stufe). Ein Stufe-6-Haus war dadurch 1,5×
so groß wie das Stufe-1-Modell und schob sich in die Nachbarzelle; ob ein neues
Modell überhaupt in eine Kachel passte, war Zufall des Exports.

#### Die Entscheidung zur Größenlogik

**Die Grundfläche bleibt beim Ausbau konstant, die Füllung der Kachel wächst.**
Ein Upgrade, das 1×1 auf 2×1 vergrößert, würde in einem dicht gebauten Staat
regelmäßig am Nachbarn scheitern – der Spieler hätte bezahlt und dürfte nicht
bauen. Das bestraft genau das dichte, durchdachte Bauen, das die Game-DNA
belohnen will. Flächenwachstum bleibt darum eine bewusste Daten-Eigenschaft
einzelner Sonderbauten (Rathaus 2×2, später Wonders) – nie eine Nebenwirkung
eines Upgrades.

#### Zell-normierte Skalierung (HT-155)

Die Größe ist keine gepflegte Zahl mehr, sondern eine Regel: das Spiel **misst**
das Modell und passt es an die Kachel an.

- **`BuildingData.FILL_MIN = 0.80` / `FILL_MAX = 1.00`** – die beiden einzigen
  Grenzwerte. `cell_fill_for(level, max_level)` läuft linear dazwischen,
  `cell_fill()` liefert den Wert der aktuellen Stufe. Ein Gebäude mit nur einer
  Stufe steht sofort auf `FILL_MAX` (es kann nicht wachsen, also gibt es nichts
  anzudeuten); ausserhalb der Tabelle wird geklemmt statt extrapoliert.
- **`Building.fit_scale(size, footprint, fill, fine)`** – der Skalierungsfaktor.
  Es entscheidet die **engere** der beiden Grundriss-Kanten, damit nichts in die
  Nachbarzelle ragt; die **Höhe** geht nicht ein (ein Hochhaus darf hoch sein).
- **`Building.fit_model(holder, size, data, level, cell, lift)`** – setzt Größe,
  Drehung und Versatz eines Modell-Halters. Statisch, weil die Vorschau
  (`PlacementGhost`, HT-150) dieselbe Rechnung braucht: was der Geist zeigt, wird
  das Gebäude.
- **`Building._refit()`** – misst die Bounding-Box im Halter-Maßstab
  (`merged_aabb`) und ruft `fit_model`. Der Halter geht dafür erst auf die
  Ausgangslage zurück, damit die Messung nicht ihre eigene Skalierung mitmisst.
- Der **Platzhalter-Würfel** läuft über denselben Weg – kein Sonderweg.
- **`model_scale`** bleibt als optionaler Feinkorrektur-Faktor (Default 1.0),
  wird aber nicht mehr gebraucht, damit ein Modell passt. In allen sechs `.tres`
  ist er entfernt. `level_visual_scale_step` / `level_visual_scale()` sind weg.

#### `footprint` in den Daten (HT-156)

Die 2×2-Belegung des Rathauses war ein Sonderfall im `BuildController`
(`TOWN_HALL_SIZE`, `_footprint_for(id)`). Jetzt ist sie eine Eigenschaft der
Daten:

- **`BuildingData.footprint: Vector2i`** (Default `(1,1)`), gelesen über
  `get_footprint()` (klemmt auf mindestens 1×1). `TownHall.tres` trägt `(2,2)`.
- **`BuildController`** platziert, prüft und räumt **jedes** Gebäude über
  `is_area_free` / `occupy_area` / `free_area`: `get_status_for_cell()` prüft den
  ganzen Grundriss (sonst ließe sich ein 2×2 halb über den Rand setzen),
  `confirm_placement()`, `_place_initial_town_hall()` und `_spawn_saved_building()`
  gehen über den gemeinsamen `_spawn_building(data, origin, size)`.
- **Auswahl und Abriss** merken sich die **Ursprungszelle** (`_origin_cell_of`),
  nicht die angetippte: die Auswahl-Markierung liegt über dem ganzen Grundriss,
  und `free_area` gibt alle Zellen frei.
- **Vorschau und Footprint-Rahmen** (HT-151) lesen denselben Wert über
  `PlacementGhost.set_building(data, discovered, data.get_footprint())`.
- **Stufenunabhängig:** `upgrade()` fasst die belegten Zellen nie an.
- **UI:** Gebäude-Panel und Bau-Karte zeigen die Grundfläche nur, wenn sie größer
  als 1×1 ist – bei 1×1 wäre sie eine Selbstverständlichkeit.
- **Spielstände** bleiben gültig: die Grundfläche steht nicht im Spielstand,
  sondern in den Daten. Das Rathaus behält seine 2×2-Belegung.

#### Echte Modelle für Schule, Krankenhaus und Fabrik (HT-157)

Schule und Krankenhaus standen als eingefärbte Platzhalter-Würfel im Spiel,
obwohl `schulelvl1–6.glb` und `Krankenhauslvl1–6.glb` längst in
`Scenes/Buildings/` lagen; die Fabrik nutzte nur `fabriklvl1.glb` von sechs.
Ursache: in den `.tres` war kein `model_scene` gesetzt, `model_scene_for_level()`
lieferte `null`, und `_apply_placeholder_mesh()` sprang ein.

- Schule, Krankenhaus und Fabrik tragen ihre Stufen-Modelle jetzt in
  `BuildingLevelData.model_scene` – der kanonische Weg, wie bei Haus und Rathaus.
- Das **Alt-Feld `model_scene_per_level`** ist aus allen `.tres` entfernt; jede
  Stufe steht in ihrer eigenen Tabellenzeile. Das Top-Level-`model_scene` bleibt
  als Notfall-Rückfall.
- Der Platzhalter-Würfel ist damit **nur noch Notfall-Darstellung im Code** –
  kein Zustand, in dem ein Gebäude im Spiel landen darf.
  `BuildingRegistryTest._test_models_complete` schlägt fehl, sobald ein
  Gebäudetyp für irgendeine Stufe kein Modell auflöst.

#### Sechs Stufen für alle (HT-158)

Haus und Rathaus hatten sechs Stufen, das Büro vier, Fabrik / Schule /
Krankenhaus drei: der Ausbau-Pfad endete je Typ unterschiedlich früh, ohne dass
ein Grund dahinterstand.

Die Kurve folgt je Gebäude **einer** nachvollziehbaren Regel – derselben, aus der
die bestehenden Stufen 1–3 stammen:

| Größe | Regel |
| --- | --- |
| Wirkung (`income`, `jobs`, `population_capacity`, `knowledge`) | linear: `Basis · (1 + 0,5 · (Stufe − 1))`, kaufmännisch gerundet |
| `state_capacity_cost` | dieselbe lineare Regel |
| `happiness` | bleibt je Gebäude konstant (die Synergien sollen lesbar bleiben) |
| `upgrade_cost` | **×1,4** je Stufe, auf ganze Zehner gerundet |

Weil Wirkung und Kapazitätsbedarf derselben Kurve folgen, bleibt das Verhältnis
„Nutzen je Kapazität" über alle Stufen gleich: der Ausbau ist nie automatisch die
beste Aktion, sondern konkurriert über den Geldpreis mit einem Neubau.

Neue Stufen (`Data/Buildings/*.tres`, `max_level = 6` bei allen sechs Typen):

| Gebäude | Stufe | `upgrade_cost` | Wirkung | Kapazität |
| --- | --- | --- | --- | --- |
| Fabrik | 4 | 1080 | Einkommen 75, Jobs 35 | 30 |
| Fabrik | 5 | 1510 | Einkommen 90, Jobs 42 | 36 |
| Fabrik | 6 | 2120 | Einkommen 105, Jobs 49 | 42 |
| Schule | 4 | 810 | Wissen 12,5, Jobs 8 | 15 |
| Schule | 5 | 1130 | Wissen 15,0, Jobs 9 | 18 |
| Schule | 6 | 1580 | Wissen 17,5, Jobs 11 | 21 |
| Krankenhaus | 4 | 940 | Jobs 10 | 20 |
| Krankenhaus | 5 | 1320 | Jobs 12 | 24 |
| Krankenhaus | 6 | 1850 | Jobs 14 | 28 |
| Büro | 5 | 860 | Einkommen 36, Jobs 18 | 15 |
| Büro | 6 | 1200 | Einkommen 42, Jobs 21 | 18 |

**Entscheidung Büro:** Für das Büro gibt es bisher nur vier Modelle
(`Bürolvl1–4.glb`). Die Stufen 5 und 6 existieren mit Kosten und Wirkung und
zeigen **vorerst das Stufe-4-Modell**; `Bürolvl5.glb` und `Bürolvl6.glb` werden
nachgeliefert. Zu tauschen sind dann genau die beiden `model_scene`-Zeilen der
Stufen 5 und 6 in `Data/Buildings/Office.tres` – sonst nichts.

`max_level` und die Länge von `levels` widersprechen sich bei keinem Gebäude
mehr; `BuildingRegistryTest` prüft das. Das Gebäude-Panel zeigt weiterhin
„Stufe X / Y" und auf der Maximalstufe einen gesperrten Knopf mit dem Satz
„Stufe X von Y erreicht." statt eines toten Buttons.

#### Standort-Vielfalt (HT-159)

Zehn Häuser der Stufe 1 standen exakt gleich ausgerichtet nebeneinander – ein
Staat aus Kopien wirkt wie ein Raster, nicht wie ein Ort.

- **Deterministisch, kein `randi()`:** `Building.variation_seed(id, cell)` hasht
  Gebäude-id und Zelle. Die **Ausbaustufe geht nicht ein** – ein Ausbau bleibt
  dasselbe Gebäude, nur größer. Nach dem Laden eines Spielstands steht der Staat
  darum exakt so da wie beim Speichern.
- **Drei Größen aus verschiedenen Bits desselben Werts**, damit sie nicht
  aneinanderhängen: `variation_rotation_steps` (0–3 Vierteldrehungen),
  `variation_scale` (±2 %), `variation_offset` (±3 % einer Zelle).
- **Ein rechteckiger Grundriss dreht nur um 180°** – eine Vierteldrehung würde
  Breite und Tiefe tauschen und das Gebäude über seine Zellen schieben.
- **Die Kachel bleibt die harte Grenze:** die Größen-Streuung ist auf `FILL_MAX`
  gedeckelt (auf der Maximalstufe streut die Größe also nur noch nach unten), und
  der Versatz wird auf den tatsächlich freien Rand geklemmt.
- **`BuildingData.allow_variation`** (Default `true`) schaltet es je Gebäudetyp
  ab; das Rathaus steht als Wahrzeichen gerade und mittig.
- **`Building.origin_cell`** ist die Zutat: der `BuildController` setzt sie in
  `_spawn_building()`, bevor das Gebäude in den Baum kommt. Die **Vorschau** setzt
  sie bei jedem Zellwechsel (`PlacementGhost.set_cell`) und zeigt damit schon die
  Drehung, die das Gebäude tatsächlich bekommt.

Kein Balancing-Anspruch für die Zahlen aus HT-158: sie setzen die bestehende
Kurve fort und sind wie bisher direkt in der `.tres` editierbar.

### Touch-Steuerung (HT-E21)

Kamera und Bau-Interaktion sind fingertauglich: Ein-Finger-Pan,
Zwei-Finger-Pinch-Zoom und Tap / Long-Press statt Maus und Hover. Die
Maus-Emulation aus Touch ist projektweit **aus**
(`project.godot`, `input_devices/pointing/emulate_mouse_from_touch=false`),
darum behandeln `CameraRig` und `BuildController` Finger explizit; der Maus-Pfad
bleibt für Editor und Desktop erhalten.

- **`CameraRig`** (HT-81 / HT-82) – führt in `_touch_points` Buch über die
  aktiven Finger:
  - **Ein-Finger-Drag** pannt (`InputEventScreenDrag`, genau ein Finger):
    ground-locked über `_ground_point()` (Kamerastrahl ∩ Ebene y = 0) – der
    Weltpunkt unter dem Finger bleibt unter dem Finger, damit stimmt die
    Empfindlichkeit bei jedem Zoom. `touch_pan_sensitivity` (`@export`) skaliert
    zusätzlich. Der Clamp auf `StateGround.get_area_extent()` bleibt. WASD /
    Edge-Scroll (`_update_pan`) unverändert.
  - **Zwei Finger** werden **einmal je Frame** ausgewertet
    (`_update_two_finger`), nicht je Ereignis: Godot liefert pro Finger ein
    eigenes `InputEventScreenDrag`, und für sich betrachtet sähe jedes
    gemeinsame Streifen wie ein Pinch aus (ein Finger nähert sich dem anderen).
    Erst die Stellung beider Finger am Frame-Ende sagt, welche Geste gemeint war.
    `classify_two_finger(spread, slide, deadzone)` (rein/getestet) entscheidet:
    ändert sich der Fingerabstand stärker als der Mittelpunkt seitlich wandert,
    ist es **Zoom**, sonst **Drehung** (HT-198) – nie beides im selben Frame.
    Unter der Totzone (`two_finger_deadzone_px`) bleibt der Bezugswert stehen,
    damit sich langsame Bewegung über mehrere Frames aufsummiert.
  - **Zwei-Finger-Pinch** zoomt (`_zoom_from_pinch`): Verhältnis der
    Fingerabstände (`pinch_zoom_ratio`, rein/getestet) auf `_target_zoom`,
    direkt angewandt (umgeht die Zoom-Glättung, damit der Pinch am Finger
    klebt). Zoom-zu-Punkt: das Rig wird um die Verschiebung des Bodenpunkts
    unter dem Pinch-Mittelpunkt nachgezogen. `touch_zoom_sensitivity` (`@export`,
    Exponent auf das Verhältnis). Mausrad und Magnify-Gesture bleiben parallel.
  - **Zwei-Finger-Streifen** dreht (HT-198, siehe „Kamera-Rework" oben): beide
    Finger wandern bei gleichbleibendem Abstand gemeinsam zur Seite.
  - Drag über UI pannt nicht: Panels (`mouse_filter = STOP`) fangen den Touch
    vor `_unhandled_input` ab, der transparente `overlay_root` lässt ihn durch.
- **`BuildController`** (HT-83) – Touch-Zustandsautomat in `_unhandled_input`:
  - **Tap** (Finger unter `tap_slop_px` bewegt, vor Ablauf von
    `long_press_seconds` losgelassen) = derselbe Pfad wie ein Linksklick
    (`_on_primary_click`): wählen / Zielzelle setzen / abwählen. „Tap ins Leere"
    hebt die Auswahl auf.
  - **Long-Press** (Finger ruhig, `long_press_seconds` überschritten) auf ein
    Gebäude → `select_building_at` + Signal `context_requested(building,
    screen_position)`.
  - **Drag** über `tap_slop_px` verwirft Tap und Long-Press – die Geste gehört
    der Kamera. Ein zweiter Finger (Pinch) verwirft sie ebenfalls.
  - Helfer `is_tap(travel_px, slop_px)` (rein/getestet).
  - Hover-Highlight nur bei Maus: `_pointer_is_touch` kippt bei Touch-Events auf
    `true` (bei Maus-Motion/-Button zurück); auf Touch trägt das Platzier-Overlay
    (HT-65) die Bestätigung.
- **`ContextMenu`** (`Scenes/UI/ContextMenu.tscn` + `Scripts/UI/ContextMenu.gd`,
  `class_name BuildContextMenu`, `extends CanvasLayer`) – kleines Overlay am
  Finger als Touch-Äquivalent zum Rechtsklick-Menü. Bietet **Ausbauen** und
  **Abreißen** (Abriss-Button aus bei `demolishable == false`, Ausbauen-Button
  gesperrt/„Höchste Stufe" nach `can_upgrade()`), kennt aber keine Bau-Regeln –
  es meldet per Signal `upgrade_requested` / `demolish_requested`. Ganzflächige
  fangende Ebene dahinter: ein Tipp daneben schließt. Ebene 15 (über HUD/Panels,
  unter Modals).
- **`GameUi`** verdrahtet das Menü wie die anderen Bau-Panels: auf
  `context_requested` blendet es das Gebäude-Panel aus und öffnet das
  Kontextmenü; nach einer Aktion stellt `_restore_after_context()` den
  passenden Zustand des unteren Rands wieder her (Panel bei bestehender
  Auswahl, sonst nichts).
- **Nebenkorrektur** durch die abgeschaltete Emulation: `RateStrip`,
  `SkillTree`, `TaxPanel` reagierten bisher nur auf `InputEventMouseButton` –
  jetzt über den neuen Helfer `UiBuild.is_primary_press(event)` (Linksklick
  **oder** Finger-Tipp) auch auf Touch.
- Tests: `TouchInputTest` (reine Helfer `pinch_zoom_ratio` / `is_tap`; in der
  echten `World.tscn` synthetische `InputEventScreenTouch`/`Drag` → Pinch rückt
  die Kamera näher, ein Drag wählt nichts aus – der Boden-Raycast des Taps ist
  headless nicht prüfbar). Seit HT-E49 läuft der Weltteil in Etappen (Geste
  auslösen, Frames warten, prüfen), weil Zwei-Finger-Gesten je Frame ausgewertet
  werden und die Drehung geglättet nachzieht. `GameUiTest._test_context_menu` prüft die
  Menü-Verdrahtung (öffnen, Ausbauen/Abreißen denselben Controller-Weg,
  Zustandswechsel des unteren Rands).

Kein Balancing-Anspruch: `touch_pan_sensitivity`, `touch_zoom_sensitivity`,
`long_press_seconds` (0,45 s) und `tap_slop_px` (12 px) sind Platzhalter als
`@export`.

### Bauzeit & Bauarbeiter (HT-E33)

Bis hierher war Fortschritt sofort: platzieren, bezahlen, fertig. Die einzige
Grenze war Geld – wer genug hatte, stellte einen halben Staat in zehn Sekunden
hin, und die Anordnung war die einzige Entscheidung, die noch etwas kostete.
Seit HT-E33 hat **jeder** Bauschritt eine Dauer, und es gibt nur drei
Bauarbeiter. Damit wird aus „was kann ich mir leisten?" ein „was zuerst?".

**Die Kurve** steht in `Scripts/Buildings/BuildTimes.gd` und **nur** dort – eine
Regel statt einer Zahl je `.tres` (gleiches Muster wie die Kostenkurve des
Skill-Baums, HT-166):

| Schritt | Dauer |
| --- | --- |
| Platzieren (Stufe 1) | 30 s |
| Ausbau auf Stufe 2 | 1 min |
| Ausbau auf Stufe 3 | 3 min |
| Ausbau auf Stufe 4 | 5 min |
| Ausbau auf Stufe 5 | 10 min |
| Ausbau auf Stufe 6 und höher | 10 min |

Stufen über der Tabelle behalten den letzten Eintrag – das Rathaus geht bis
Stufe 10 (HT-E29), ohne dass die Liste jede Stufe einzeln nennen müsste. Die
einzige Ausnahme sind die Großprojekte: sie tragen ihre Bauzeit selbst
(`WonderData.build_time_minutes`, 10–20 min), weil sie als Fern-Ziel bewusst in
einer anderen Größenordnung liegen. Welche der beiden Quellen gilt, entscheidet
`BuildTimes.seconds_for()` – auch dafür gibt es damit genau eine Stelle.

**Die Uhr gehört dem Gebäude.** `Building.begin_construction(ends_at,
next_level)` merkt sich den **absoluten** Fertigstellungs-Zeitpunkt (Unix-Zeit),
zählt im Sekundentakt herunter und schließt sich selbst ab. Genau deshalb läuft
ein Bau weiter, während das Spiel geschlossen ist: beim Laden ist er schlicht
fällig, und der Offline-Fortschritt (HT-92) muss nichts nachrechnen. Kein
Manager führt eine zweite Liste laufender Bauten – auch der `WonderManager`
nicht mehr, der seine Bauzeit vorher selbst hielt.

**Neubau und Ausbau sehen verschieden aus, weil sie verschiedene Dinge sind:**

- **Neubau** (`is_new_build()`): das Gebäude **wächst aus dem Boden**. Es steht
  von Anfang an in seiner fertigen Gestalt da, aber versenkt, und kommt über die
  Bauzeit heraus (`_update_construction_rise()`); der Boden verdeckt sauber, was
  noch fehlt. Der Fortschritt ist damit das Gebäude selbst – es braucht keine
  zweite Fläche, die dasselbe noch einmal sagt. Die Bewegung läuft weich mit (ein
  Frame-Aufruf je Baustelle, und mehr als drei kann es nie geben), darüber die
  Restzeit in weißer Systemschrift mit dunkler Kontur (dieselben `UiTokens` wie
  die Oberfläche, damit Welt und UI dieselbe Sprache sprechen) – auf der Höhe,
  auf der das Dach am Ende stehen wird, damit sie nicht mitwandert. Das Gebäude
  liefert **nichts** –
  kein Einkommen, keine Arbeitsplätze, keinen Wohnraum, kein Wissen, keine
  Zufriedenheit, keine Nachbarschafts-Synergie, und es zählt in keiner
  Gebäude-Bedingung (Staatslevel, Erfolge, Aufträge, Wonder-Freischaltung).
- **Ausbau**: das Modell der aktuellen Stufe bleibt stehen, darüber nur die
  Restzeit – kein Auftauchen, denn das Gebäude ist schon da; den
  Fortschrittsbalken trägt das Gebäude-Panel. Es liefert weiter seine **bisherige** Stufe; die
  neuen Werte springen erst am Ende an. Bezahlt ist trotzdem sofort.

Die Trennlinie zieht `Building.is_operational()`, abgefragt über
`GridState.get_active_buildings()` – „was steht hier?" (Zellen, Abriss,
Staatskapazität) und „was bringt der Staat ein?" sind seitdem zwei
verschiedene Listen. Die **Staatskapazität** hängt bewusst an der ersten:
verbraucht wird ab dem ersten Tag, geliefert erst, wenn der Versorgungsbau
steht. Sonst ließe sich das Kapazitätslimit umgehen, indem man alles
gleichzeitig anfängt.

**Zeitraffer.** Die Bauzeit hängt an der **Echtzeit**-Uhr und wäre damit als
Einzige im Spiel immun gegen einen Zeitraffer – alle Ticks (Einkommen, Zuzug,
Wissen) laufen über Timer und damit über die skalierte Zeit, ein Bau liefe stur
weiter. `ConstructionManager._process()` gleicht das aus und **misst** die
Geschwindigkeit dafür, statt sie zu glauben: `delta` ist die skalierte
Frame-Zeit, `Time.get_ticks_usec()` die echte, ihr Verhältnis der tatsächliche
Faktor. Das gilt unabhängig davon, wer ihn gesetzt hat (`Engine.time_scale`, der
Zeitraffer im Godot-Spielfenster, ein Debug-Werkzeug) – ein Blick allein auf
`Engine.time_scale` hatte den Editor-Zeitraffer nicht mitbekommen. Die Differenz
beider Zeiten (`time_scale_bonus()`, rein/getestet) zieht jeden laufenden Bau um
genau so viel vor; bei halber Geschwindigkeit ist sie negativ und schiebt ihn
nach hinten. Ein Totband von 5 % hält das Rauschen geglätteter Frame-Zeiten
draußen, damit sich bei normaler Geschwindigkeit nichts aufsummiert.

**Test-Knöpfe im HUD.** Neben der Einwohnerzahl stehen zwei Icon-Knöpfe: einer
schreibt `GameHud.CHEAT_MONEY` (100k) über `EconomyLedger.earn()` gut, der andere
schließt jede laufende Bauzeit sofort ab – kein Spielinhalt, sondern ein Werkzeug:
sonst ließe sich eine Bauzeit nur durch Warten prüfen. Der Knopf sitzt bewusst
oben im HUD und nicht im Debug-Overlay (F3), weil man beim Ausprobieren die Welt
im Blick behalten will; er ist grau, solange kein Bauarbeiter gebunden ist. Die
Arbeit macht `ConstructionLedger.finish_all()`, das es für die Selbsttests
ohnehin gibt: jedes Gebäude geht dabei durch dieselbe Fertigstellung wie im
Spiel (`construction_finished`), es bleibt also nichts aus. Der Weg führt über
`GameHud.skip_construction_pressed` / `cheat_money_pressed` → `GameUi`, damit das
HUD weiterhin nur liest und nie schreibt.

**`DebugOverlay`** (F3) – zwei Zeilen zum Wachsen des Staatsgebiets:
„Rathaus-Stufe" und „Staatsgebiet" (Kantenlänge · geltende Stufe · ab welcher
Rathaus-Stufe es das nächste Mal mehr gibt). Bewusst zwei und nicht eine, weil
der Fehler beim Wachsen genau dazwischen sitzen kann: steht das Rathaus schon
auf 10, während das Gebiet 16 Felder breit bleibt, liegt es an der Stufen-Regel;
stimmen beide Zeilen und die Karte fehlt trotzdem, liegt es an der Plattform.

**Drei Bauarbeiter** (`BuildTimes.BUILDER_COUNT`) begrenzen, wie viel
gleichzeitig laufen darf – Neubau wie Ausbau, jeder Schritt bindet einen. Der
`ConstructionManager` (Autoload, `class_name ConstructionLedger`) führt dafür
**keine eigene Liste**: er zählt die Gebäude im Grid, an denen gerade gebaut
wird. Sein Stand kann dadurch nie von der Welt abweichen, es gibt nichts zu
speichern und nichts, was nach einem Absturz mitten im Bau hängen bliebe
(gleiches Muster wie die Neuableitung der Kennwerte in den Fach-Managern).

- **`BuildController`** – neuer Platzier-Zustand `PLACEMENT_NO_BUILDER` („Alle
  Bauarbeiter sind beschäftigt"), geprüft **nach** Geld und Kapazität: er
  erledigt sich am schnellsten von selbst und soll die anderen Gründe nicht
  verdecken. `upgrade_selected()` weist außerdem einen zweiten Schritt am selben
  Gebäude ab – sonst ließe sich eine ganze Ausbaureihe in einer Sekunde
  bezahlen. Abriss und Fertigstellung geben den Bauarbeiter zurück.
- **HUD** – eine kleine Pille „frei / gesamt" neben Staatslevel, Wissen,
  Zufriedenheit und Staatskapazität (`Assets/Icons/builder.svg`), mit Warnfarbe
  bei null. Ohne sie wäre die Bau-Sperre eine Überraschung statt einer
  Planungsgröße.
- **Gebäude-Panel** – direkt unter der Stufe eine eigene Bau-Zeile: was gerade
  passiert („Wird gebaut" / „Ausbau auf Stufe 3"), die Restzeit in der
  Akzentfarbe und ein Fortschrittsbalken. Sie erscheint nur, solange wirklich
  gebaut wird; der Ausbau-Button sagt derweil „Im Bau" statt eines Preises, den
  man gerade nicht zahlen kann. Ein Sekunden-Takt hält die Restzeit lebendig,
  solange das Panel offen ist – sonst stünde sie bei leerer Kasse still.
- **Spielstand** – ein laufender Schritt steht im Gebäude-Eintrag (`ends_at`,
  bei einem Ausbau zusätzlich `pending_level`). Ein fertiges Gebäude schreibt
  keines der beiden Felder, ein Alt-Spielstand ohne sie gilt als „steht".

- **`project.godot`** – Autoload `ConstructionManager` (nach `LandStageManager`).

### Großprojekte / Wonders (HT-E33)

Einzigartige Großbauten mit Bauzeit und staatsweiter Wirkung: das Fern-Ziel, auf
das ein Staat hinarbeitet. Sie sind bewusst **kein** weiterer Gebäudetyp im
Baukatalog – ein Wonder baut man einmal, es kostet ein Vielfaches, es dauert
Minuten, und es wirkt danach auf alle Säulen.

**Ein Wonder ist trotzdem ein Gebäude.** `WonderData`
(`Scripts/Buildings/WonderData.gd`) **erbt** von `BuildingData` und bringt nur
mit, was ein Haus nicht hat. Alles andere – Grundfläche, Modell, Icon, Baukosten,
Kapazitätsverbrauch, Platzier-Vorschau, Spielstand-Eintrag – kommt unverändert
aus dem bestehenden Bau-Weg. Es gibt keinen zweiten Platzier-Modus und keine
zweite Gebäudeliste in der Welt.

- **`unique`** – es gibt je Staat höchstens eines. Bewusst ein Feld und keine
  feste Regel, damit ein späteres „davon darf es mehrere geben" ohne Sonderweg
  auskommt.
- **`build_time_minutes`** – die Bauzeit (HT-130).
- **`effects: Array[EffectData]`** – die Modifikator-Liste (HT-132). Ein Wonder
  wirkt auf mehrere Kennwerte; sonst wäre es ein teures Gebäude.
- **`unlock_condition` / `unlock_target` / `unlock_threshold`** – die
  Freischalt-Bedingung in der **Bedingungs-Sprache der Erfolge**
  (`AchievementLedger.CONDITION_*`). Dieselbe Frage („erreiche X von Y") gibt es
  im Spiel schon; sie wird nicht zweimal beantwortet. `measure_condition()` ist
  dafür aus `measure()` herausgelöst, `condition_text()` schreibt sie als Satz.
  Das geerbte `unlock_level` gilt zusätzlich – es ist eine Eigenschaft **jedes**
  Gebäudetyps, keine Wonder-Besonderheit.

**Katalog.** Die `.tres` liegen in `Data/Wonders/`; der `BuildingRegistry` lädt
den Ordner mit (`_load_dir`), führt Wonders aber in einer eigenen Liste:
`get_all()` bleibt der Baukatalog, `get_wonders()` ist die Wonder-Liste. In
welche Liste ein Eintrag gehört, entscheidet sein **Typ** und nicht sein Ordner.
Über `get_data(id)` sind beide erreichbar – nur so findet ein Spielstand ein
Wonder wieder.

Drei Platzhalter (Balancing ausdrücklich vorläufig, Werte direkt in den `.tres`):

| Wonder | Bedingung | Kosten | Bauzeit | Wirkung |
| --- | --- | --- | --- | --- |
| Große Bibliothek (2×2) | Staatslevel 2, 500 Wissen | 6 000 | 10 min | +25 % Wissen, −15 % Forschungszeit |
| Handelsbörse (2×2) | Staatslevel 3, 250 Einwohner | 12 000 | 20 min | +20 % Einkommen, +5 % steuerfreie Spanne |
| Volkspark (3×3) | Staatslevel 3, 40 Gebäude | 9 000 | 15 min | +25 % Zuzug, +10 Punkte Zuzugs-Toleranz |

Alle drei sind `player_buildable = false` (sie stehen nicht im Baukatalog) und
`demolishable = false` (ein Wahrzeichen bleibt). Ihre eigenen Kennwerte
(Einkommen, Jobs, Wissen) sind bewusst 0 bis auf Zufriedenheit und
Kapazitätsverbrauch: die Kraft eines Wonders steckt in seinem globalen Effekt,
nicht in seiner Kachel.

**Ausbaustufen (seit HT-129-Nachtrag).** Jedes Wonder trägt drei Einträge in
seiner `levels`-Tabelle (`max_level = 3`) und damit ein eigenes Modell je Stufe
(`bibliotheklvl1..3.glb`, `handelsbörselvl1..3.glb`, `volksparklvl1..3.glb`).
Das ist **kein** Sonderweg: derselbe generische Ausbau-Pfad wie bei jedem
anderen Gebäude greift unverändert – `BuildController.upgrade_selected()`,
`BuildingPanel` und `BuildTimes.seconds_for()` kennen `WonderData` gar nicht
extra, sie fragen nur `BuildingData`-Getter ab. Nur die Bauzeit jedes Schritts
bleibt die eigene (`build_time_minutes`, siehe unten) – auch ein Ausbau eines
Großprojekts dauert also Minuten, nicht Sekunden. Skalieren mit der Stufe:
`build_cost`/`upgrade_cost`, `happiness`/`jobs` und `state_capacity_cost`. Der
globale Effekt (`effects`) bleibt bewusst stufenunabhängig – er greift einmalig
bei der ersten Fertigstellung (`WonderLedger.complete()`), ein zweites
Anwenden beim Ausbau ist absichtlich ein No-op (`_completed.has(id)`-Guard).
„Einmal gebaut" (oben) heißt also: einmal platziert, danach optional dreimal
gewachsen – nicht: für immer unverändert.

#### Bauzeit & Baustelle (HT-130)

- **`WonderManager`** (Autoload, `Scripts/Progression/WonderManager.gd`,
  `class_name WonderLedger`) merkt sich je laufendem Bau den **absoluten**
  Fertigstellungs-Zeitpunkt (Unix-Zeit), genau wie ein Forschungsprojekt
  (HT-142). Damit läuft die Bauzeit weiter, während das Spiel geschlossen ist –
  der Offline-Fortschritt (HT-92) muss dafür **nichts** nachrechnen, der Bau ist
  beim Laden schlicht fällig. Ein Sekunden-Timer (`complete_due()`) schließt ab,
  was dran ist, und meldet `wonder_completed(id)`.
- **`Building`** stellt die Bauzeit nur dar: `construction_ends_at` schaltet auf
  eine **Baustelle** um – ein flacher Klotz über der belegten Grundfläche und
  darüber die Restzeit als `Label3D` (`UiFormat.duration`, im Sekundentakt
  nachgezogen). Das Gebäude entscheidet nicht, wann es fertig ist; der
  `BuildController` ruft auf `wonder_completed` sein `finish_construction()`,
  das Modell tritt an die Stelle der Baustelle und bekommt denselben kurzen
  „Pop" wie ein Ausbau.
- Kennwerte gelten ab dem ersten Tag: eine Baustelle belegt ihre Zellen und
  verbraucht ihre Staatskapazität. Nur die **Wirkung** kommt mit der
  Fertigstellung – sonst wäre die Bauzeit folgenlos.
- **`BuildController`** kennt zwei zusätzliche Nein: `PLACEMENT_BUILT` („gibt es
  nur einmal") und der schon vorhandene `PLACEMENT_LOCKED`, der bei einem Wonder
  seine eigene Bedingung nennt statt eines Staatslevels (`PlacementBar`,
  `PlacementGhost.color_for_status` / `icon_for_status`). Beide Prüfungen stehen
  **vor** der Geldprüfung: niemand soll erst sparen und dann abprallen.

#### Auswahl-UI (HT-131)

- **`WonderPanel`** (`Scenes/UI/WonderPanel.tscn` + `Scripts/UI/WonderPanel.gd`)
  – Modal wie Steuer-, Leaderboard- und Erfolge-Panel (Ebene 20, `SheetPanel`,
  Backdrop, Escape schließt), erreichbar über einen eigenen HUD-Knopf
  (`Assets/Icons/wonder.svg`).
- Eine Zeile je Wonder, und jede Zeile ist in **genau einem** von vier
  Zuständen: *fertig* (Wirkung aktiv), *im Bau* (Restzeit + Balken), *baubar*
  (Preis, Bauzeit, Kapazität, „Bauen") oder *gesperrt* (Bedingung + Balken zum
  Fortschritt dahin). Gesperrte Wonders bleiben ausdrücklich sichtbar – sie sind
  das Fern-Ziel; wer sie nicht sieht, arbeitet nicht darauf hin.
- Der Bauen-Button bleibt auch bei leerer Kasse anwählbar (der Preis färbt sich
  rot): der Platzier-Modus sagt danach, was fehlt – ein toter Button verschwiege
  denselben Grund.
- Die Auswahl startet den ganz normalen Platzier-Modus. Verdrahtet wird das in
  der `GameUi` (`wonder_selected` → `BuildController.start_placement`), genau wie
  bei der Baukatalog-Schublade – der Controller merkt nicht, aus welcher Liste
  die Auswahl kam.

#### Wirkung & Spielstand (HT-132)

Bis HT-165 gab es genau **eine** Quelle globaler Modifikatoren: gekaufte Skills.
Mit den Wonders gibt es eine zweite, die dieselben `SkillEffects`-Schlüssel
setzt. Damit kein Fach-Manager anfängt, seine Modifikatoren aus zwei Töpfen
zusammenzusuchen, sind drei Teile entstanden:

- **`EffectTotals`** (`Scripts/Progression/EffectTotals.gd`) – die Buchhaltung
  `effect_type -> { effect_target -> Summe }`, die vorher direkt im
  `SkillLedger` lag. Beide Quellen führen jetzt je eine davon und geben sie über
  `get_effect_totals()` heraus.
- **`StateEffects`** (`Scripts/Progression/StateEffects.gd`) – die **eine**
  Auskunft: `total()`, `multiplier()`, `has()`, `targets()`,
  `range_bonus_by_building()` legen die Summen aller Quellen (`SOURCES`)
  zusammen. `EconomyLedger`, `PopulationRegister`, `ProgressionCore`,
  `BuildingCosts` und der Offline-Bonus im `SaveLedger` fragen ab sofort dort.
  Eine dritte Quelle (Events, Verfassung) braucht damit keine Zeile in den
  Fach-Managern, nur einen Eintrag in `SOURCES`.
- **`StateEffects.push_multipliers()`** – die drei ältesten Effekte (HT-42)
  gehen weiter einen Push-Weg in ihr Zielsystem. Geschrieben wird dabei immer
  die **Gesamtsumme**, nie der Anteil einer Quelle: sonst überschriebe die
  zweite Quelle die erste. Jede Quelle ruft das nach einer Änderung, und auch
  `SkillLedger.restore_purchased()` setzt darüber zurück statt hart auf 1.0.

Die Fach-Manager verbinden sich weiterhin mit **jeder** Quelle einzeln
(`_connect_effect_sources`, vormals `_connect_skills`) – nur die Quelle weiß,
wann sich bei ihr etwas geändert hat.

Im Spielstand steht unter `wonders` beides: die fertigen ids und die laufenden
Bauten mit ihrem absoluten Fertigstellungs-Zeitpunkt
(`WonderLedger.capture_state()` / `restore_state()`). Wiederhergestellt wird
**vor** dem Wiederaufbau der Gebäude – der `BuildController` fragt beim
Aufstellen, ob ein Wonder noch im Bau ist, um seine Baustelle mit der richtigen
Restzeit zu zeigen. Anders als Erfolge und Bestwerte sind Wonders Fortschritt
**dieses** Staates: `new_game()` räumt sie mit ab.

- **`project.godot`** – Autoload `WonderManager` (nach `SkillManager`).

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
  `class_name ToastLayer`) – generische, kurzlebige Hinweis-Meldung oben mittig
  (`show_message(text)`, sichtbar `DISPLAY_SECONDS = 3` s). Genutzt für den
  fehlgeschlagenen Kauf; steht jedem System für Spieler-Feedback offen. Aussehen,
  Stapelung und die Ereignis-Variante: siehe „Benachrichtigungs-Zentrum (HT-71)"
  unter „Spiel-UI".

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
  - **`tax_income_per_minute`** – Steuereinnahmen pro Minute. Seit HT-188
    `population × tax_rate × CITIZEN_OUTPUT × employment_ratio` (siehe
    „Balancing der sechs Startgebäude"). Wird bei `population_changed`,
    `tax_rate_changed`, `workforce_changed` und jeder Änderung des Jobbestands
    frisch berechnet (Neuberechnung statt Delta-Buchhaltung, wie
    `income_per_minute`). Signal `tax_income_per_minute_changed(value)`.
  - **`get_total_income_per_minute()`** – Gebäude-Einkommen plus Steuern; der
    Einnahmen-Tick bucht diese Gesamtrate. Gebäude- und Steuerposten bleiben
    getrennt auslesbar (Overlay).
  - **`step_tax_rate(direction)`** – schaltet `GameManager.tax_rate` eine Stufe
    hoch/runter durch die konfigurierbare Liste `GameState.TAX_RATE_STEPS`
    (`[5, 10, 15, 20, 25] %`); an den Enden bleibt der Satz stehen. Das
    Einkommen reagiert über `tax_rate_changed` sofort.
  - Reine, seiteneffektfreie Helfer (in `EconomyManagerTest` getestet):
    `tax_income(population, tax_rate, employment)`, `employment_ratio(workforce,
    jobs)`, `next_tax_rate(current, steps, direction)`.
- **`GameManager.TAX_RATE_STEPS`** – die wählbaren Stufen als reine Daten; die
  Auswahl-Logik liegt im EconomyManager (der Autoload bleibt „dumm").
- **`DebugOverlay`** – neue Zeile „Steuern/min" und zwei Buttons `–` / `+` in
  der Steuersatz-Zeile, die `EconomyManager.step_tax_rate()` aufrufen. Damit ist
  der Satz zur Laufzeit umstellbar.

Die Steuerformel war bis HT-188 literal `population × tax_rate`; bei 10 % waren
das 0,1 Geld je Einwohner und Minute – neben einem Büro mit 24 pro Minute kein
zweiter Einnahmen-Posten, sondern ein Rundungsfehler. Seit HT-188 steht das
Modell dahinter ausdrücklich da: ein Einwohner **mit Arbeit** erwirtschaftet
`CITIZEN_OUTPUT` (30) pro Minute, und der Steuersatz ist der Anteil, den der
Staat davon nimmt. Gebalanced wird weiter über den Steuersatz selbst und (für den
Zuzug) über die `TAX_GROWTH_*`-Konstanten im PopulationManager.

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

### Synergie-Produktivität (HT-91, Epic HT-E24)

Der Synergie-Mechanismus (HT-E14) wirkt jetzt nicht nur auf die Zufriedenheit,
sondern auch aufs Konto: passende Nachbarschaften heben die Produktivität, falsche
senken sie. Damit zahlt die **Anordnung** des Staates direkt aufs Einkommen ein –
die „Synergien statt kurzer Wege"-Philosophie im Geldbeutel.

- **`EconomyManager.synergy_productivity_sum: float`** – Summe aller
  Nachbarschafts-Regeln mit `effect = &"productivity"` in **Prozentpunkten**
  (mit Vorzeichen). Bei jedem `GridManager.cell_changed` **und**
  `building_changed` (Upgrade) frisch aus
  `SynergyCatalog.collect_adjacent_type_pairs()` +
  `sum_effect_for_pairs(…, &"productivity")` abgeleitet – Neuberechnung statt
  Delta-Buchhaltung, gleiches Muster wie `PopulationRegister._recompute_synergy_happiness()`.
  Signal `synergy_productivity_changed(value)`.
- **`synergy_income_factor(percent_sum)`** – reiner Helfer: `1 + percent_sum / 100`,
  geklemmt auf `[SYNERGY_INCOME_FACTOR_MIN, SYNERGY_INCOME_FACTOR_MAX]`
  (0.25 / 3.0). 0 Prozentpunkte → exakt 1.0, +25 → 1.25, −40 → 0.6. Die Klemmung
  verhindert, dass eine Extrem-Anordnung oder ein Datenfehler das Einkommen
  kippt. Die 100 steht als `SYNERGY_PERCENT_PER_FACTOR` benannt daneben.
- **`income_per_minute`** ist damit
  `Σ building_income(data, job_coverage) × income_multiplier ×
  synergy_income_factor(synergy_productivity_sum)`. Der Faktor ist bewusst
  **global** – wie `job_coverage`, kein Standort-Matching pro Gebäude.
- **Reihenfolge** – `_refresh_from_buildings()` bündelt beide Ableitungen: erst
  der Synergie-Beitrag, dann Jobs und Deckungsgrad; die Einkommens-Neuberechnung
  am Ende braucht beides. Aufgerufen aus `_ready()`, `cell_changed` und
  `building_changed`.
- **`DebugOverlay`** – neue Zeile „Synergie (Prod.)" unter „Jobabdeckung"; die
  bestehende Happiness-Zeile heißt jetzt „Synergie (Zufr.)".
- Reiner, seiteneffektfreier Helfer (in `EconomyManagerTest` getestet):
  `synergy_income_factor(percent_sum)`. Der volle Pfad Grid → Nachbarpaare →
  Summe → Faktor steht in `SynergyRulesTest`.

Kein Balancing-Anspruch: die Regelwerte (+8 % / −6 %) und die Klemm-Grenzen sind
Platzhalter in benannten Konstanten bzw. den `.tres`.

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
    Modifikatoren. Zufriedenheit (HT-E9) und Wissen (HT-89) greifen hier an,
    statt den Tick selbst anzufassen; beide sind inzwischen wirksam (siehe die
    Abschnitte „Zufriedenheit (HT-E9)" und „Wissens-Modulator auf den Zuzug
    (HT-89)").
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

### Wissens-Modulator auf den Zuzug (HT-89, Epic HT-E24)

Der vierte und letzte Multiplikator auf die Zuzugsrate: ein gebildeter Staat ist
attraktiv. Damit schließt sich der Kreis `Bevölkerung → Wissen → Bevölkerung` –
Wissen ist nicht mehr nur eine Sackgasse in den Skill-Tree, sondern speist den
Core-Loop zurück.

- **`get_growth_rate_per_minute()`** ist jetzt
  `BASE_GROWTH_PER_MINUTE × tax_growth_factor(tax_rate) ×
  happiness_growth_factor(happiness) × knowledge_growth_factor(knowledge) ×
  growth_multiplier`. Wie die anderen Modifikatoren greift auch dieser an der
  Rate an, nicht am Tick – der Tick liest sie jeden Schritt frisch, die Wirkung
  ist also sofort da.
- **`knowledge_growth_factor(knowledge)`** – reiner Helfer, sanft sättigende
  Kurve über den Anteil `knowledge / (knowledge + KNOWLEDGE_GROWTH_HALF_POINT)`:
  - kein oder (theoretisch) negatives Wissen → **1.0** – Wissen bremst nie
  - `KNOWLEDGE_GROWTH_HALF_POINT` (200) Wissen → exakt der halbe Bonus (1.25)
  - sehr viel Wissen → nähert sich `KNOWLEDGE_GROWTH_FACTOR_MAX` (1.5), ohne ihn
    je zu erreichen

  Sättigend statt linear, damit ein spätes Spiel mit Tausenden Wissenspunkten den
  Zuzug nicht ins Absurde treibt.
- **Verdrahtung** – `GameManager.knowledge_changed` stößt
  `_broadcast_growth_rate()` an. Weil der Wissens-Tick den Stand sekündlich
  ändert, meldet `_broadcast_growth_rate()` seit HT-89 nur noch **echte**
  Änderungen (`_last_growth_rate`, Muster wie `housing_capacity_changed`) – sonst
  würde die Overlay-Zeile „Zuzug/min" im Sekundentakt feuern, auch wenn der Bonus
  längst gesättigt ist.
- **`DebugOverlay`** – die bestehende Zeile „Zuzug/min" spiegelt den Effekt ohne
  Änderung mit.
- Reiner, seiteneffektfreier Helfer (in `PopulationManagerTest` getestet):
  `knowledge_growth_factor(knowledge)`.

Kein Balancing-Anspruch: Halbwertspunkt und Obergrenze sind Platzhalter im Block
„Wissens-Modulator (HT-89)" im `PopulationManager`.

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
    Delta-Buchhaltung, gleiches Muster wie `income_per_minute`), seit HT-90
    zusätzlich um den Bevölkerungs-/Bildungsfaktor skaliert. Signal
    `knowledge_per_minute_changed(value)`.
  - **Wissens-Tick** – ein `Timer` (Intervall `TICK_INTERVAL_SECONDS = 1.0`)
    schreibt pro Tick `knowledge_per_minute * (Intervall / 60)` per
    `earn_knowledge()` gut. Zeitbasiert und damit unabhängig von der Framerate
    (gleiches Muster wie der Einnahmen-Tick im `EconomyManager`).
  - Reine, seiteneffektfreie Helfer (in `ProgressionManagerTest` getestet):
    `sum_knowledge(buildings)`, `tick_knowledge(rate_per_minute,
    interval_seconds)`.
- **`.tres`** – nur Schule liefert bislang Wissen (`knowledge = 5.0`).
- **`DebugOverlay`** – neue Zeile „Wissen/min" direkt unter „Wissen".

Kein Balancing-Anspruch: `knowledge` der Schule ist ein grober Platzhalter.

### Bevölkerungs-/Bildungsfaktor auf die Wissensrate (HT-90, Epic HT-E24)

Eine Schule ohne Schüler forscht nicht: die Bevölkerung skaliert die Wissensrate –
das Gegenstück zum Job-Deckungsgrad in der Wirtschaft. Damit hängt die Säule
„Wissen" nicht mehr allein an gebauten Quadratmetern, sondern an den Menschen
darin. Der TODO aus HT-E11 ist damit erledigt.

- **`knowledge_per_minute`** ist jetzt
  `Σ BuildingData.knowledge × knowledge_multiplier ×
  population_knowledge_factor(population)`.
- **`population_knowledge_factor(population)`** – reiner Helfer, dieselbe sanft
  sättigende Kurve wie beim Wissens-Modulator (HT-89):
  - keine Bevölkerung → **1.0** (neutraler Default, die Rate bleibt unangetastet –
    ein frischer Staat verliert nichts, er gewinnt nur nichts dazu)
  - `KNOWLEDGE_POPULATION_HALF_POINT` (120) Einwohner → exakt der halbe Bonus (1.5)
  - sehr große Bevölkerung → nähert sich `KNOWLEDGE_POPULATION_FACTOR_MAX` (2.0),
    ohne ihn je zu erreichen
- **Verdrahtung** – `GameManager.population_changed` bekommt im
  `ProgressionManager` einen **eigenen** Handler `_on_population_changed()`, weil
  die Bevölkerung dort doppelt relevant ist: Wissensrate (HT-90) **und**
  Level-Bedingung (HT-E15). Geld- und Wissensänderungen laufen weiter über
  `_on_progress_stat_changed()`. Bau/Abriss/Upgrade stoßen die Rate wie gehabt
  über `cell_changed` / `building_changed` an.
- Reiner, seiteneffektfreier Helfer (in `ProgressionManagerTest` getestet):
  `population_knowledge_factor(population)`.

Kein Balancing-Anspruch: Halbwertspunkt und Obergrenze sind Platzhalter im Block
„Bevölkerungs-/Bildungsfaktor (HT-90)" im `ProgressionManager`.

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
  Skill-Ketten und -Bäume). Ab HT-E36 dazu `branch`, `sort_order`, `excludes`
  und `research_time` (siehe „Skill-Tree-Ausbau").
- **`SkillManager`** (Autoload, `Scripts/Progression/SkillManager.gd`,
  `class_name SkillLedger`) – Fach-Manager der Skill-Käufe. Klassenname bewusst
  abweichend vom Autoload-Namen (Muster wie `GameState`/`GameManager`).
  - Lädt beim Start alle `.tres` aus `res://Data/Skills/` (Muster wie
    `BuildingCatalog`): `get_all()`, `get_data(id)`, `reload()`.
  - **Status-API** fürs UI: `is_purchased(id)`, `requirements_met(id)`,
    `can_afford(id)`, `can_purchase(id)`, `get_status(id) -> Status`
    (`LOCKED` / `BLOCKED` / `PURCHASABLE` / `RESEARCHING` / `PURCHASED` – die
    beiden mittleren kommen aus HT-E36).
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
- **`Data/Skills/*.tres`** – die drei Einstiegs-Skills, je einer pro Ast:
  `ResearchBasics` (+10 % Wissen, 50 Wissen), `TradeEfficiency` (+5 %
  Einkommen, 30 Wissen + 200 Geld), `CommunityWelcome` (+10 % Zuzug, 30 Wissen
  + 100 Geld). Alle ohne Voraussetzung; darüber baut HT-E36 auf.
- **`SkillTree`** (Autoload, `Scenes/UI/SkillTree.tscn` +
  `Scripts/UI/SkillTree.gd`, `extends CanvasLayer`) – Vollbild-Overlay mit einer
  Karte je Skill (Name, Beschreibung, Wirkung, Kosten, Status); der
  Kaufen-Button ist nur bei `PURCHASABLE` aktiv. Zeichnet sich nach jedem Kauf
  sowie bei jeder Geld-/Wissensänderung neu (Button wird aktiv, sobald die
  Ressourcen reichen). Details: „Skill-Tree-UI (HT-70)" unter „Spiel-UI".

Kein Balancing-Anspruch: Kosten und Effekt-Werte der drei Skills sind
Platzhalter.

### Skill-Tree-Ausbau: Äste & exklusive Pfade (Epic HT-E36)

Aus den drei Einstiegs-Skills wird ein echter Baum: 15 Skills in vier Ästen,
mehrere Stufen tief, mit einer nicht rückgängig machbaren Weichenstellung und
Forschungsprojekten, die Zeit brauchen. Das ist der Langzeit-Grund
weiterzuspielen – und die erste Stelle, an der der Spieler etwas **ausschließt**,
statt nur zu sammeln.

#### Äste & Tiefe (HT-140)

- **`SkillData.branch`** – freier `StringName`-Schlüssel für den Ast
  (`&"knowledge"`, `&"economy"`, `&"population"`, `&"state"`). Die **Tiefe**
  steht dagegen nirgends in den Daten: `SkillLedger.depth_of()` leitet sie aus
  `requires` ab (0 ohne Voraussetzung, sonst eine Stufe hinter der tiefsten).
  Ein Zyklus in fehlerhaften Daten endet dort in 0 statt in einer
  Endlosschleife.
- **`SkillData.sort_order`** und **`SkillLedger.BRANCH_ORDER`** – Anzeige- und
  Layout-Reihenfolge. Nötig, weil die Ordner-Reihenfolge nicht garantiert ist:
  ohne beides könnten zwei Skills derselben Tiefe bei jedem Start die Plätze
  tauschen. Die Ast-Reihenfolge steht bewusst im Manager und nicht als Zahl in
  jeder `.tres` – sie ist eine Eigenschaft des Baums, nicht des Skills.
- **`Data/Skills/*.tres`** – 15 Skills:
  - **Wissen** (4): Grundlagenforschung → Wissenschaftliche Methode →
    Öffentliche Bibliotheken → Forschungsinstitut.
  - **Wirtschaft** (6): Handelsabkommen → Logistiknetz → **Schwerindustrie |
    Ökologische Wende** → Börsenplatz bzw. Kreislaufwirtschaft.
  - **Bevölkerung** (4): Willkommenskultur → Gesundheitsreform → Stadtplanung →
    Einwanderungsbehörde (braucht zusätzlich Grundlagenforschung – eine Kette
    über Ast-Grenzen hinweg).
  - **Staat** (1): Verfassungsreform als Kapstein, braucht Forschungsinstitut
    **und** Einwanderungsbehörde.
- Ein noch laufendes Forschungsprojekt zählt **nicht** als Voraussetzung – erst
  der fertige Effekt schaltet die nächste Stufe frei.

#### Exklusive Äste (HT-141)

- **`SkillData.excludes: Array[StringName]`** – der Kauf sperrt die genannten
  Skills dauerhaft. Beispiel: Schwerindustrie (+25 % Einkommen) gegen
  Ökologische Wende (+25 % Zuzug) – beide hängen an derselben Voraussetzung und
  wirken auf **verschiedene** Ziele, die Wahl macht also einen Unterschied.
- **`SkillLedger.blocked_by(id, by_id, committed)`** – reiner Helfer, prüft die
  Beziehung in **beide** Richtungen („ein entschiedener Skill nennt mich" und
  „ich nenne einen entschiedenen"). Deshalb muss eine Weiche nur auf **einer**
  Seite in den Daten stehen; eine asymmetrisch gepflegte Regel kann nicht
  entstehen. Ein bereits entschiedener Skill sperrt sich nicht selbst.
- **„Entschieden" heißt gekauft *oder* laufend** (`_committed()`): ein laufendes
  Projekt ist bezahlt, seine Weiche ist gestellt.
- Erzwungen wird die Sperre in `can_purchase()` **und** in
  `restore_purchased()`: ein von Hand bearbeiteter Spielstand mit beiden Seiten
  bekommt nicht beide Effekte – der zuerst genannte gilt, der zweite wird mit
  Warnung übersprungen.
- Was hinter einer gesperrten Seite hängt, bleibt damit automatisch
  unerreichbar (die Voraussetzung ist nie erfüllbar).

#### Forschungsprojekte mit Laufzeit (HT-142)

- **`SkillData.research_time`** (Sekunden, 0 = sofort) – darüber wird aus dem
  Kauf ein Projekt: die Kosten sind sofort weg, der Effekt greift erst nach
  Ablauf. Fünf Skills tief im Baum tragen eine Laufzeit (5–10 min); Wartezeit
  ist bewusst eine Spätspiel-Mechanik.
- Gemerkt wird der **absolute** Fertigstellungs-Zeitpunkt (Unix-Zeit), nicht die
  Restzeit. Dadurch läuft ein Projekt weiter, während das Spiel geschlossen ist
  – der Offline-Fortschritt (HT-92) muss dafür nichts nachrechnen, und ein
  Spielstand, dessen Zeitpunkt beim Laden vorbei ist, ist sofort fertig.
- API: `is_researching(id)`, `research_remaining_seconds(id)`,
  `research_progress(id)`, `complete_due_research()`, Signal
  `research_started(id)`. Ein `Timer` (`RESEARCH_TICK_SECONDS`) prüft laufend
  auf Fertigstellung; der Takt bestimmt nur, wie schnell sie auffällt, nicht
  **ob** sie eintritt.
- Fertigstellung feuert `skill_purchased(id)` wie ein normaler Kauf und meldet
  sich per `Toast.show_research_done()` in der Ereignis-Form.
- **Spielstand:** neuer Payload-Schlüssel `research` (id →
  Fertigstellungs-Zeitpunkt) über `capture_research()` /
  `restore_research(data)`. `restore_purchased()` leert auch die laufenden
  Projekte – die Reihenfolge im `SaveManager` ist deshalb erst `_apply_skills()`,
  dann `_apply_research()`. Reiner Helfer:
  `progress_from_remaining(remaining, total)`.

#### Baum-Layout (HT-143)

- **`SkillLedger.layout_slots(skills, by_id)`** – reiner Helfer, liefert je
  Skill `Vector2i(spalte, zeile)`: Spalte = Tiefe, Zeile = Bahn. Jeder Ast
  bekommt einen eigenen Block untereinander, und innerhalb eines Astes stapeln
  sich Skills derselben Tiefe (genau die beiden Seiten einer Weiche). Damit ist
  die Layout-Rechnung ohne Szene testbar; `get_layout_slots()` ist der bequeme
  Zugriff mit dem eigenen Katalog.
- **`SkillTreeUI`** setzt die Karten auf ihre Rasterplätze statt in einen
  `HFlowContainer`. Die Zeilenhöhe kommt aus der höchsten Karte, ermittelt in
  einem aufgeschobenen `_layout_cards()` – vorher kennen die Karten ihre
  Mindesthöhe nicht.
- **`SkillTreeEdges`** (`Scripts/UI/SkillTreeEdges.gd`, `extends Control`) –
  reine Zeichenfläche unter den Karten. Sie kennt keine Skills, nur fertige
  Segmente: Voraussetzungs-Kanten rechtwinklig, Ausschluss-Kanten als Klammer in
  der Negativ-Farbe (ohne Pfeil – die Beziehung hat keine Richtung).
- **Pan & Zoom** lagen zunächst auf einem `ScrollContainer` mit zwei
  Zoom-Buttons. Beides ist mit HT-161 abgelöst (freies Ziehen, Pinch, Einpassen)
  – siehe „Skill-Tree-Rework" weiter unten.
- **`SkillCard`** zeigt die neuen Zustände: „Ausgeschlossen" mit rotem Schloss
  und dem Gegen-Skill im Klartext (endgültig, darum Negativ-Farbe) sowie
  „Läuft …" mit Fortschrittsbalken und Restzeit (`UiFormat.duration`).

Tests: `SkillManagerTest` (Katalog, Äste und Reihenfolge, Ketten über
Ast-Grenzen, die Weiche, die Projekte, das Raster des echten Baums; dazu die
reinen Helfer `blocked_by`, `depth_of`, `progress_from_remaining`,
`branch_rank`, `layout_slots`). `SkillResearchTest` fährt die echte
`World.tscn`: Kette von unten nach oben kaufen, abgebuchte Kosten und gesetzte
Multiplikatoren, die Weiche stellen und die Gegenseite gegen `purchase()`
verteidigen, ein Projekt starten und es über einen zurückdatierten Spielstand
fertig werden lassen. `GameUiTest` deckt Rasterplätze, Überlappungsfreiheit,
Kanten, Zoom-Klemmung und die beiden neuen Kartenzustände ab.

Verifikationsscreenshot: `Docs/Screenshots/HT-143/skill_tree_1280x720.png`.

Kosten, Effekt-Werte und Laufzeiten waren zu diesem Zeitpunkt Platzhalter. Der
Balancing-Pass dazu steht im nächsten Abschnitt (HT-166).

### Skill-Tree-Rework: Kategorien, Übersicht & Sog (Epic HT-E41)

Der Skill-Tree ist laut Game-DNA der Grund weiterzuspielen – und war der
unübersichtlichste Bildschirm im Spiel: 15 Karten in vier untereinander
gestapelten Ast-Blöcken, sechs davon auf denselben Kennwert, alles auf einer
Fläche deutlich größer als der Bildschirm, mitten hineingezoomt. Der Rework
setzt an drei Stellen an: **was drinsteht** (HT-164/HT-165), **was es kostet**
(HT-166) und **wie man es sieht** (HT-160 bis HT-163).

#### Effekt-Katalog (HT-165)

**`SkillEffects`** (`Scripts/Progression/SkillEffects.gd`, `extends RefCounted`)
– die **einzige** Liste der bekannten `SkillData.effect_type`-Schlüssel. Der
Schlüssel bleibt ein freier `StringName` (ein neuer Effekt soll ohne Änderung an
der Resource-Klasse dazukommen), genau deshalb braucht es die Gegenliste: der
`SkillLedger` prüft beim Anwenden gegen `is_known()` und **warnt** bei einem
Tippfehler, statt still wirkungslos zu bleiben. Je Eintrag stehen dort
`label` (der Kennwert im Klartext), `kind` (wie der Wert zu schreiben ist:
`KIND_PERCENT`, `KIND_FLAT`, `KIND_POINTS`, `KIND_FLAG`), `target` (braucht der
Effekt einen Gebäudetyp?) und `where` (wo er ausgewertet wird – nur Doku).

Zweiter Konsument ist `UiFormat.skill_effect()`: der kurze Wirkungs-Satzteil auf
der Karte („+18 % Einkommen", „−15 % Ausbaukosten", „+1 Wohnraum je
Wohngebäude") entsteht aus `label` und `kind`. Ein neuer Effekt wird damit an
**einer** Stelle beschrieben und ist überall lesbar.

**`SkillData.effect_target`** (neu) nennt den Gebäudetyp, auf den ein Effekt
zielt (`&"office"` beim Verbund-Bonus, `&"school"` bei „kostet keine
Staatskapazität"). Fehlt er, wo er gebraucht wird, warnt der Ledger.

#### Eine Quelle der Modifikatoren (HT-165)

Der `SkillLedger` hält die Summen, die Fach-Manager **fragen** ihn – nicht
umgekehrt, und keiner von ihnen läuft selbst über gekaufte Skills:

- `effect_total(type, target = &"")` – Summe der `effect_value` über alle
  wirksamen Skills. Nichts gekauft → 0.0.
- `effect_multiplier(type, target)` – dieselbe Summe als `1.0 + Summe`.
- `has_effect(type, target)` – für Effekte, deren Wirkung im Vorhandensein
  steckt (`KIND_FLAG`; ihr Wert steht als 1.0 in den Daten).
- `effect_targets(type)` / `range_bonus_by_building()` – die Gebäudetypen, für
  die ein zielgerichteter Effekt gerade aktiv ist.
- Signal `effect_changed(effect_type)` – feuert beim Wirksamwerden und beim
  Laden eines Spielstands; der leere Schlüssel heißt „alles neu bewerten".

Die drei ältesten Effekte (`income_multiplier`, `knowledge_multiplier`,
`growth_multiplier`, HT-42) behalten zusätzlich ihren Push-Weg
(`set_income_multiplier()` & Co.); der Wert im Fach-Manager ist dort ein
Zwischenspeicher derselben Summe.

Die Fach-Manager verbinden sich **aufgeschoben** (`_connect_skills.call_deferred()`):
`SkillManager` steht in der Autoload-Reihenfolge hinter ihnen und existiert im
`_ready()` noch nicht. Ohne den Autoload (Unit-Tests ohne Szene) rechnen sie mit
den Listenwerten weiter.

#### Was die neuen Effekte tun und wo sie ausgewertet werden

| `effect_type` | Wirkung | Auswertung |
| --- | --- | --- |
| `build_cost_multiplier` | Baukosten | `BuildingCosts.build_cost` |
| `upgrade_cost_multiplier` | Ausbaukosten | `BuildingCosts.upgrade_cost` |
| `first_upgrade_discount` | Rabatt auf Stufe 1 → 2 | `BuildingCosts.upgrade_cost` |
| `demolish_refund_bonus` | Abriss-Erstattung | `BuildingCosts.refund_ratio` |
| `capacity_free_building` | Gebäudetyp ohne Kapazitätskosten | `BuildingCosts.capacity_cost` |
| `unlock_level_bonus` | frühere Freischaltung | `BuildingCosts.unlock_level` |
| `tax_tolerance_bonus` | steuerfreie Spanne | `PopulationRegister.tax_happiness_malus` |
| `growth_happiness_tolerance` | Zuzug trotz Unzufriedenheit | `PopulationRegister.happiness_growth_factor` |
| `housing_bonus_per_house` | Wohnraum je Wohngebäude | `PopulationRegister.sum_population_capacity` |
| `overcrowding_growth` | Zuzug über die Kapazität hinaus | `PopulationRegister.grow_toward` |
| `synergy_range_bonus` | Wirkungsweite eines Gebäudetyps | `SynergyCatalog.collect_adjacent_type_pairs` |
| `cluster_income_bonus` | Einkommen im Verbund | `EconomyLedger.cluster_bonus_income` |
| `income_per_state_level` | Einkommen je Staatsstufe | `EconomyLedger.state_level_income_factor` |
| `offline_yield_multiplier` | Offline-Ertrag | `OfflineProgress.efficiency_with_bonus` |
| `research_time_multiplier` | Forschungszeit | `SkillLedger.research_duration` |
| `research_slots` | gleichzeitige Projekte | `SkillLedger.research_slots` |
| `research_refund` | Geld zurück nach einem Projekt | `SkillLedger._complete_research` |
| `knowledge_from_population` | Wissen je Einwohner | `ProgressionCore.civic_knowledge` |
| `state_capacity_multiplier` | Staatskapazität | `ProgressionCore._recompute_state_capacity` |
| `level_threshold_multiplier` | Staatslevel-Schwellen | `ProgressionCore.level_requirements_met` |

Drei Entscheidungen dahinter sind erwähnenswert:

- **`BuildingCosts`** (`Scripts/Buildings/BuildingCosts.gd`) ist neu und die
  **einzige** Stelle, an der Listenpreis und Skill-Effekt zusammenkommen.
  `BuildingData` liefert weiter den Listenpreis; was der Spieler zahlt, fragen
  Baukatalog, Gebäude-Panel, Kontextmenü und `BuildController`
  einheitlich hier ab. Vorher hätte jeder Aufrufer denselben Abzug selbst
  rechnen müssen – genau das verlangt HT-165 ausdrücklich nicht. Ohne
  `SkillManager` (Unit-Test) liefert die Klasse die Listenpreise unverändert.
- **Der Verbund-Bonus ist keine Wege-Rechnung.** `cluster_bonus_income()` zählt
  je Gebäude die **verschiedenen** Nachbarn desselben Typs; ab zwei (also drei
  Gebäude zusammen) gibt es den Aufschlag. Das ist eine Anordnungs-Regel im
  Sinne der Game-DNA: bündeln oder verteilen ist eine Entscheidung, kein
  kürzester Weg.
- **Überbelegung hat einen Deckel im Spiel, nicht im Skill.**
  `overcrowding_growth` entscheidet **ob** über die Wohnkapazität hinaus
  zugezogen wird, `PopulationRegister.OVERCROWDING_CAPACITY_LIMIT` (1.25)
  entscheidet **wie weit**. `grow_toward()` bekommt dafür die bequeme Grenze und
  die Obergrenze getrennt und bremst dazwischen auf den Anteil aus dem Skill.

#### Der Katalog: 35 Skills in fünf Ästen (HT-164)

Aus 15 Skills werden 35, aus vier Ästen fünf – neu ist **Bau**. Wichtiger als
die Zahl ist die Art: es gibt jetzt Skills, die eine **Regel ändern, einen Preis
kippen oder eine Reichweite vergrößern**, nicht nur eine Prozentzahl erhöhen.

| Ast | Skills | Tiefen |
| --- | --- | --- |
| Wissen | Grundlagenforschung, Wissenschaftliche Methode, Volksbildung, Angewandte Forschung, Öffentliche Bibliotheken, Forschungsinstitut, Parallelforschung, Patentamt | 0–4 |
| Wirtschaft | Handelsabkommen, Logistiknetz, Steuerreform, Nachtschicht, Schwerindustrie, Ökologische Wende, Bürostadt, Börsenplatz, Kreislaufwirtschaft, Staatsbeteiligungen | 0–3 |
| Bevölkerung | Willkommenskultur, Gesundheitsreform, Offene Türen, Dachgeschossausbau, Mobile Sprechstunden, Stadtplanung, Wohngemeinschaften, Einwanderungsbehörde | 0–3 |
| Staat | Verwaltungsreform, Bildungsgesetz, Dezentralisierung, Sondergenehmigungen, Verfassungsreform | 0–4 |
| Bau | Normbauteile, Modulbauweise, Wertstoffhof, Anschubförderung | 0–2 |

Kein Ast wird tiefer als fünf Stufen (Vorgabe: höchstens sechs) – geprüft in
`SkillManagerTest`.

**Fünf Weichen** (`excludes`), und jede ist eine echte Entscheidung: beide Seiten
hängen an derselben Voraussetzung und wirken auf **verschiedene** Kennwerte.

| Weiche | die eine Seite | die andere Seite |
| --- | --- | --- |
| Volksbildung ⟷ Angewandte Forschung | Wissen aus der Bevölkerung | kürzere Forschungszeit |
| Steuerreform ⟷ Nachtschicht | steuerfreie Spanne | Offline-Ertrag |
| Offene Türen ⟷ Dachgeschossausbau | Zuzug trotz Unzufriedenheit | mehr Wohnraum |
| Bildungsgesetz ⟷ Dezentralisierung | Schulen ohne Kapazitätskosten | niedrigere Level-Schwellen |
| Schwerindustrie ⟷ Ökologische Wende | Einkommen | Zuzug |

Die Weiche im Bevölkerungs- und im Staats-Ast sperrt jeweils auch, was dahinter
liegt (Wohngemeinschaften bzw. Sondergenehmigungen) – genau das macht sie zur
Entscheidung und nicht zur Reihenfolge.

#### Kostenkurve & Balancing (HT-166)

Vorher stand in dieser Doku zu allen Skills „Kein Balancing-Anspruch – Kosten,
Effekt-Werte und Laufzeiten sind Platzhalter". Mit 35 Skills überblickt das
niemand mehr im Kopf. Jetzt gilt **eine Regel statt 35 Einzelmeinungen**: Preis
und Laufzeit hängen allein an der **Tiefe** im Baum (`SkillLedger.depth_of`).
Wer einen Skill hinzufügt, wählt eine Tiefe – keinen Preis.

```
Wissen  = round10(COST_KNOWLEDGE_BASE × COST_KNOWLEDGE_GROWTH ^ Tiefe)   (40 × 2,4^t)
Geld    = round10(Wissen × COST_MONEY_PER_KNOWLEDGE), erst ab Tiefe 1     (× 6)
Laufzeit= min(180 + 120 × (Tiefe − 3), 420) Sekunden, erst ab Tiefe 3
```

| Tiefe | Wissen | Geld | Laufzeit |
| --- | --- | --- | --- |
| 0 | 40 | – | – |
| 1 | 100 | 600 | – |
| 2 | 230 | 1380 | – |
| 3 | 550 | 3300 | 180 s |
| 4 | 1330 | 7980 | 300 s |

Die erste Stufe kostet bewusst **kein Geld**: früh ist Geld das knappere Gut und
gehört in Gebäude. Laufzeiten beginnen erst ab Tiefe 3 – davor soll der Spieler
im Fluss kaufen können – und sind bei 420 s gedeckelt, damit keine Sitzung leer
läuft. `SkillBalanceTest` hält jede `.tres` gegen genau diese Tabelle; eine
Abweichung ist ein Testfehler, keine Geschmacksfrage.

**Die Wissensrate des Staates, der Kurve gegenübergestellt.** Gerechnet mit
denselben Helfern wie im `ProgressionManager`
(`sum_knowledge × population_knowledge_factor × knowledge_multiplier`):

| Ausbaustufe | Staat | Wissen/min | Erster offener Skill |
| --- | --- | --- | --- |
| früh | 2 Schulen (Stufe 1), 100 Einwohner, keine Skills | 17,5 | Tiefe 0 (40) nach **2,3 min** |
| mittel | 4 Schulen (Stufe 2), 350 Einwohner, +20 % | 75,4 | Tiefe 2 (230) nach 3,1 min |
| spät | 6 Schulen (Stufe 3), 900 Einwohner, +63 % | 220,9 | Tiefe 4 (1330) nach **6,0 min** |

Die Raten sind seit HT-188 um ein Fünftel höher: die Schule wirft je Stufe 6
statt 5 Wissen ab (siehe „Balancing der sechs Startgebäude"). Der Rahmen des
Tests (2–5 min bzw. höchstens 30 min) hält weiter.

Der erste Skill fällt damit nach etwa drei Minuten frühem Spiel, die tiefste
Stufe bleibt ein Fernziel, das ein ausgebauter Staat innerhalb einer Sitzung
erreicht. Beide Zahlen prüft `SkillBalanceTest` gegen einen Rahmen (2–5 min bzw.
höchstens 30 min); ändert sich die Wissens-Ökonomie, fällt der Test und diese
Tabelle ist nachzuziehen.

**Keine Scheinwahl:** zwei Skills mit derselben Voraussetzung und demselben
Preis müssen auf verschiedene Kennwerte wirken – sonst wäre einer streng besser
und die Entscheidung eine Rechenaufgabe. Auch das prüft `SkillBalanceTest`.

#### Empfehlung: „Was jetzt?" (HT-163)

Die Regel steht im Manager, nicht in der UI – sie ist eine Spielaussage und ohne
Szene testbar:

- `SkillLedger.recommendation()` liefert `{id, affordable, missing_knowledge,
  missing_money}`. Unter allen Skills, deren Voraussetzungen erfüllt sind,
  gewinnt der **günstigste aus dem Ast, dessen Kennwert dem Staat gerade am
  meisten fehlt**. Bezahlbare haben Vorrang; ist gar nichts bezahlbar, nennt die
  Auskunft trotzdem das nächstliegende Ziel samt Fehlbetrag.
- `weakest_branch(rates, references)` (rein) vergleicht nicht absolut – Geld,
  Wissen und Einwohner pro Minute sind keine vergleichbaren Zahlen –, sondern
  jeden Kennwert als **Anteil seines Richtwerts** (`RECOMMENDATION_REFERENCE`:
  120 Geld/min, 30 Wissen/min, 6 Einwohner/min). Der kleinste Anteil gewinnt.
- `cheapest_skill(candidates, preferred_branch)` (rein) entscheidet: erst der
  bevorzugte Ast, dann Wissenskosten, dann Geldkosten, zuletzt die id – damit
  gleichwertige Karten bei jedem Aufruf dieselbe Antwort geben.

#### Forschungsplätze und Erstattung (HT-164 × HT-142)

- `research_slots()` = Sockel (1) plus gekaufte Plätze. Ist kein Platz frei,
  meldet `get_status()` den neuen Zustand **`BUSY`** – „gleich", nicht
  „gesperrt", und die Karte sagt das auch so.
- `research_duration(data)` drückt die Laufzeit um `research_time_multiplier`,
  nie unter `RESEARCH_TIME_FACTOR_MIN` (25 %) der Grundlaufzeit. Ohne die Grenze
  könnte eine Kette aus Tempo-Skills die Forschungsprojekte entwerten.
- `research_refund` zahlt beim Abschluss einen Anteil der Geldkosten zurück. Der
  Effekt wird **vor** der Erstattung angewandt, damit der Skill, der die
  Erstattung einführt, schon für sein eigenes Projekt gilt.

Tests: `SkillEffectsTest` fährt die echte `World.tscn` und prüft je Effekt
**Wirkung und Rücknahme** – Kennwert messen, den Skill über
`restore_purchased()` wirksam machen, erneut messen, zurücksetzen, ein drittes
Mal messen. Der dritte Wert muss wieder der erste sein; ein Effekt, der beim
Laden eines anderen Spielstands hängen bleibt, verfälscht sonst jede Zahl
danach. Zusätzlich: jeder Katalog-Eintrag wird von mindestens einem Skill
benutzt (sonst sammelt sich toter Code) und nach `restore_purchased([])` steht
**kein** Effekt mehr. `SkillBalanceTest` prüft Kostenkurve, Erreichbarkeit und
Scheinwahl-Freiheit ohne Szene.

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
- **`BuildCatalogUI`** – gesperrte Gebäude (`unlock_level > state_level`)
  erscheinen als Schloss-Karte „Ab Level N" und bleiben sichtbar (der Spieler
  soll sehen, worauf er hinarbeitet); ein Aufstieg (`state_level_changed`)
  schaltet sie sofort frei. Seit HT-195 stehen sie zusätzlich in einer eigenen,
  mit „Ab Level N" beschrifteten Gruppe. **`BuildController`** blockt zusätzlich das Platzieren eines
  gesperrten Typs (`PLACEMENT_LOCKED`, Hinweis in der Platzier-Leiste).
- **`DebugOverlay`** – Zeile „Staatslevel" (war schon da, jetzt bewegt sie sich).
  Im Spiel steht das Staatslevel im HUD (HT-62).

Kein Balancing-Anspruch: alle Level-Bedingungen und `unlock_level`-Werte sind
Platzhalter in den `.tres`.

## Säule „Langzeitprogression & Wettbewerb"

### LeaderboardManager: lokale Bestwerte (HT-86, Epic HT-E23)

Die Game-DNA nennt Leaderboards (Bevölkerung, Wirtschaft, Wissen, Staatslevel,
Overall) als Langzeitmotivation. Erster Schritt: lokale Bestwerte, die einen
Neustart überleben – noch ohne Online-/Cloud-Anbindung.

- **`LeaderboardManager`** (Autoload, `Scripts/Progression/LeaderboardManager.gd`,
  `class_name LeaderboardLedger`) – reine Datenhaltung, kein Schreibzugriff auf
  den `GameState`. Klassenname bewusst abweichend vom Autoload-Namen (Muster wie
  `GameState`/`GameManager`, `EconomyLedger`/`EconomyManager`).
  - **Kategorien** (datengetrieben als Liste, `CATEGORIES`): `POPULATION`,
    `MONEY`, `KNOWLEDGE`, `STATE_LEVEL`, `OVERALL` (StringName-Konstanten,
    gleiches Muster wie `BuildingData.id`). `OVERALL` bekommt seinen Wert erst
    mit HT-87 (Overall-Score-Formel).
  - **`get_best(category)`** – Bestwert, **`get_current(category)`** – aktueller
    Wert direkt aus dem `GameState` gelesen (kein eigener Cache, damit er nie
    abdriftet).
  - **Aktualisierung** ausschließlich über die vorhandenen
    `GameManager`-Signale (`population_changed`, `money_changed`,
    `knowledge_changed`, `state_level_changed`) – bei jeder Änderung prüft
    `_record()` gegen den Bestwert und feuert `new_record(category, value)` nur
    bei einer echten Verbesserung (Andockpunkt fürs UI-Feedback, HT-88).
  - Ein Bestwert **steigt nur, er fällt nie** – auch nicht bei „Neues Spiel"
    (`SaveManager.new_game()`, HT-E20): das ist der ganze Sinn eines
    Leaderboards. `new_game()` löscht zwar die Save-Datei, die Bestwerte bleiben
    aber im Speicher dieses Autoloads stehen und landen beim nächsten
    `save_game()` (Auto-Save/Beenden) wieder in einer neuen Datei.
  - Reine, seiteneffektfreie Helfer (in `LeaderboardTest.gd` getestet):
    `is_new_record(best, value)`, `updated_best(best, value)`.
- **`SaveManager`** – fünfter Payload-Schlüssel `leaderboard` neben `version`/
  `game`/`skills`/`buildings` (`build_payload()`). `capture_bests()` /
  `restore_bests()` auf dem `LeaderboardLedger` spiegeln das Muster von
  `SkillLedger.restore_purchased()`: `restore_bests()` löst bewusst **keine**
  `new_record`-Signale aus – ein geladener Spielstand ist kein neues Ereignis
  für den Spieler. In `SaveRoundTripTest.gd` mitgeprüft: der Bestwert übersteht
  sowohl das Laden als auch „Neues Spiel".

Kein Balancing-Anspruch – reine Infrastruktur für HT-87/HT-88.

### Overall-Score-Formel (HT-87, Epic HT-E23)

- **`LeaderboardLedger.overall_score(population, money, knowledge, state_level,
  weights)`** – reiner, seiteneffektfreier Helfer (in `LeaderboardTest.gd`
  getestet): gewichtete Summe der vier Fortschrittswerte. `weights` ist ein
  `Dictionary` mit denselben Kategorie-ids wie `CATEGORIES`; ein fehlender
  Eintrag zählt als Gewicht 0.
- **`DEFAULT_WEIGHTS`** – die Gewichte an einer Stelle konfigurierbar
  (`POPULATION` 10, `MONEY` 1, `KNOWLEDGE` 5, `STATE_LEVEL` 500). Staatslevel ist
  eine kleine ganze Zahl (aktuell 1–6) und bekäme sonst gegenüber vier- bis
  fünfstelligem Geld keinerlei Gewicht in der Summe – der hohe Faktor gleicht
  die Größenordnung grob aus. Kein Balancing-Anspruch, reine Platzhalter.
- **`LeaderboardLedger`** nutzt den Helfer jetzt für die Kategorie `OVERALL`:
  `get_current(OVERALL)` rechnet ihn aus den vier aktuellen `GameState`-Werten,
  und dieselben vier Signale, die `POPULATION`/`MONEY`/`KNOWLEDGE`/
  `STATE_LEVEL` aktualisieren, stoßen zusätzlich `_record(OVERALL, …)` an.

### Erfolge & Meilensteine (Epic HT-E37)

Dauerhafte Auszeichnungen mit spürbaren Belohnungen: Zusatzziele neben den
Leaderboards, die den Fortschritt markieren. Ein Erfolg ist immer **eine**
Bedingung mit **einer** Schwelle („erreiche X von Y") – das reicht für
Meilensteine und hält die Daten lesbar; verkettete Bedingungen sind Sache der
`LevelData` (Staatslevel, HT-E15).

- **`AchievementData`** (`Scripts/Progression/AchievementData.gd`,
  `extends Resource`, HT-144) – reine Datenbeschreibung, keine Logik (Muster wie
  `BuildingData`/`SkillData`/`SynergyRuleData`). Felder: `id`, `display_name`,
  `description`, `icon`, `sort_order`, `condition` + `target` + `threshold`
  (Bedingung), `reward_type` + `reward_value` (Belohnung), `hidden`.
  - `condition` und `reward_type` sind freie `StringName`-Schlüssel (Muster wie
    `SkillData.effect_type`), damit neue Bedingungs- und Belohnungsarten ohne
    Änderung an der Resource-Klasse dazukommen. Welche der Manager kennt, steht
    dort als Konstanten.
- **`AchievementManager`** (Autoload, `Scripts/Progression/AchievementManager.gd`,
  `class_name AchievementLedger`, HT-145) – lädt alle `.tres` aus
  `Data/Achievements/` (Muster wie `SynergyCatalog`), sortiert nach `sort_order`
  und prüft bei jeder Änderung von Bevölkerung, Geld, Wissen, Staatslevel und
  bei `GridManager.cell_changed` nach. **Kein Timer** – Erfolge sind Ereignisse,
  keine Rate.
  - Bedingungen: `&"population"`, `&"money"`, `&"knowledge"`, `&"state_level"`,
    `&"buildings"` (Gesamtzahl) und `&"building_type"` (Anzahl eines Typs, dann
    zählt `target`). Eine unbekannte Bedingung misst 0 – der Erfolg ist also nie
    erfüllt, statt zu krachen; beim Laden gibt es dafür eine Warnung.
  - Belohnungen: `&"knowledge"` und `&"money"`, gebucht **über die reguläre API**
    der Fach-Manager (`ProgressionManager.earn_knowledge()`,
    `EconomyManager.earn()`). Dieser Manager schreibt selbst nichts in den
    `GameState`. Ein leerer `reward_type` bedeutet „nur die Auszeichnung".
    Weitere Arten (z. B. Verfassungspunkte) lassen sich ergänzen, sobald es die
    Ressource gibt.
  - **Kein Doppel-Auslösen:** `unlock(id)` setzt die Freischaltung, **bevor** es
    die Belohnung bucht, und ein zweiter Aufruf für dieselbe id tut nichts. Der
    Schutz sitzt im Manager, nicht bei den Aufrufern – auch ein direkter Aufruf
    ist damit sicher. Weil eine Belohnung selbst wieder eine Bedingung erfüllen
    kann, ruft sich die Prüfung rekursiv auf; sie endet, weil jede
    Freischaltung sich zuerst markiert.
  - Signal `achievement_unlocked(id)`; `is_unlocked(id)`, `unlocked_count()`,
    `progress_of(id)`, `collect_stats()`, `check_all()`.
  - `collect_stats()` sammelt den Zustand **einmal** pro Prüfrunde ein – sonst
    würde jede Geldänderung einmal pro Erfolg über alle Gebäude iterieren.
  - **Meta-Save:** `capture_state()` / `restore_state(ids)` halten die
    Freischaltungen; wie die Leaderboard-Bestwerte (HT-86) überleben sie auch
    `SaveManager.new_game()` – eine Neugründung kostet keine Auszeichnung. Der
    Fortschritt **zu** einem offenen Erfolg wird bewusst nicht gespeichert, er
    ergibt sich jederzeit frisch aus dem Zustand. `restore_state()` bucht keine
    Belohnung und feuert kein Signal (kein Toast beim Laden, gleiches Muster wie
    `LeaderboardLedger.restore_bests()`).
  - **Reihenfolge beim Laden:** `SaveManager.load_game()` stellt die Erfolge
    **vor** `_apply_game_state()` wieder her. Andernfalls würde ein längst
    freigeschalteter Erfolg beim Laden in einem frischen Prozess erneut
    auslösen und seine Belohnung ein zweites Mal buchen.
- **`Data/Achievements/*.tres`** – 7 Erfolge als Startpool: zwei
  Bevölkerungs-Meilensteine (25/250), Geld (10000), Wissen (500), drei Schulen,
  Staatslevel 3 und ein **versteckter** (40 bebaute Zellen).
- **`AchievementPanel`** (`Scenes/UI/AchievementPanel.tscn` +
  `Scripts/UI/AchievementPanel.gd`, HT-146) – Modal wie Steuer- und
  Leaderboard-Panel (Ebene 20), erreichbar über einen vierten HUD-Button
  (`Hud.achievements_pressed`). Eine Zeile je Erfolg mit Icon, Name,
  Beschreibung, Fortschrittsbalken und „aktuell / Ziel"; erreichte in
  Akzentfarbe mit „Erreicht" und der Belohnung statt der Aufgabe. In der
  Kopfzeile „freigeschaltet / gesamt". Die Liste scrollt
  (`LIST_MAX_HEIGHT`), damit der Pool wachsen kann. Schließt über das Kreuz,
  einen Tipp daneben oder Escape.
  - **Versteckte Erfolge** zeigen vor der Freischaltung Schloss-Icon,
    Platzhaltertext und **keinen** Fortschritt – sie sollen überraschen, nicht
    abgearbeitet werden.
- **`Toast.show_achievement(display_name, reward)`** – Freischaltung in der
  Ereignis-Form (dieselbe größere Karte wie der Staatslevel-Aufstieg, HT-71).
- **Neues Icon** `achievement.svg` (Medaille, HT-61-Stil): HUD-Button,
  Panel-Header, Toast und als Fallback für Erfolge ohne eigenes Icon.
- **`project.godot`** – Autoload `AchievementManager` nach `LeaderboardManager`.

Tests: `AchievementTest` (reiner Evaluator gegen selbst gebaute Daten; der
geladene Pool auf Vollzähligkeit, bekannte Bedingungen und echte Schwellen; der
Doppel-Auslöse-Schutz und der Meta-Save-Roundtrip). `GameUiTest` deckt das Panel
ab (Fortschritt einer offenen Zeile, anonyme Darstellung des versteckten
Erfolgs, Freischalt-Pfad mit Zähler, Zeile und Toast). `SaveRoundTripTest`
prüft an der echten `World.tscn`, dass eine Freischaltung Laden **und**
Neugründung übersteht und die Belohnung dabei nicht erneut gebucht wird.

Verifikationsscreenshot: `Docs/Screenshots/HT-146/achievement_panel_1280x720.png`.

Kein Balancing-Anspruch: Schwellen und Belohnungen der 7 Erfolge sind
Platzhalter in den `.tres`.

### Prestige / Neugründung & Meta-Progression (Epic HT-E31)

Passend zur Game-DNA „es gibt keine einzige Win-Condition": der Spieler kann
seinen Staat **freiwillig aufgeben** und bekommt dafür **Verfassungspunkte**, die
einen spielstand-übergreifenden Perk-Baum speisen. Damit ist die Kern-Schleife
endlos – ein Neuanfang ist stärker als der vorige.

- **`MetaManager`** (Autoload, `Scripts/Progression/MetaManager.gd`,
  `class_name MetaLedger`, HT-121) – der Fortschritt, der **über einen Staat
  hinausreicht**: Punkte, gekaufte Perks, Zahl der Neugründungen und der Streak
  (HT-127).
  - **Eigene Ablage:** `user://meta.json`, lesbares JSON, atomar über
    `user://meta.json.tmp` geschrieben (dasselbe Muster wie Spielstand und
    Einstellungen). Sie liegt bewusst **neben** dem Spielstand und wird von
    `SaveManager.new_game()` nicht angefasst – genau das ist der Sinn der
    Währung: sie überlebt die Neugründung, die sie erzeugt hat.
  - API: `get_points()`, `can_afford_meta(amount)`, `earn_meta(amount)`,
    `spend_meta(amount)`, Signal `points_changed(value)`. Geschrieben wird sofort
    bei jeder Änderung (`_persist()`), nicht erst beim nächsten Autosave. Ein
    frei stehender Ledger (Unit-Test) fasst die Datei bewusst nicht an.
  - Heißt `has_meta_file()` und nicht `has_meta()`: so hieße schon
    `Object.has_meta()`, und ein Überschreiben davon wäre ein Fehler.
- **Umrechnung Score → Punkte** (HT-122) – rein und statisch, damit sie ohne
  Autoloads prüfbar bleibt: `constitution_gain(snapshot)` misst den
  **aktuellen** Overall-Score (HT-87, nicht den Bestwert – umgerechnet wird der
  Staat, den man gerade aufgibt) und liest ihn über `gain_for_score()` aus einer
  **ausgeschriebenen Tabelle** `GAIN_TABLE` ab. Bewusst keine Wurzel-Formel: hier
  steht direkt, was ein Lauf einbringt, und jede Zeile lässt sich einzeln
  anfassen. Jenseits der letzten Zeile kommt je `SCORE_PER_EXTRA_POINT` ein Punkt
  dazu, damit ein sehr weit getriebener Staat nicht an einer Obergrenze hängt.
  Die Funktion ist monoton steigend (in `MetaTest` über die ganze Spanne
  geprüft). Fehlt der Overall-Score im Schnappschuss, rechnet ihn
  `LeaderboardLedger.overall_score()` aus den Einzelwerten.
- **Meta-Perks** (HT-123) – `MetaPerkData` (`Scripts/Progression/MetaPerkData.gd`)
  als `.tres` in `Data/MetaPerks/`: `cost` in Punkten, `requires` für Ketten und
  `effects: Array[EffectData]` – **dieselbe** Effekt-Resource, die auch ein
  Großprojekt trägt (HT-132). Es gibt einen Effekt-Katalog (`SkillEffects`) und
  eine Buchhaltung (`EffectTotals`), egal aus welcher Quelle ein Modifikator
  kommt.
  - Der `MetaManager` ist damit die **dritte Quelle** in `StateEffects.SOURCES`
    (neben `SkillManager` und `WonderManager`): gekaufte Perks wirken sofort wie
    ein Skill, nur über die Neugründung hinweg.
  - Zwei neue Effekt-Typen im Katalog: `start_money` und `start_knowledge`
    (`KIND_FLAT`). Sie wirken **nicht laufend**, sondern werden einmalig beim
    Start eines frischen Staates gebucht – `MetaLedger.apply_start_bonuses()`,
    aufgerufen von `SaveLedger.new_game()` (nach dem Reset, sonst zöge
    `reset_state()` das Geld wieder auf den Startwert) und vom
    `BuildController`, wenn es keinen Spielstand zu laden gibt.
  - 7 Perks als Platzhalter-Balancing: Gründungskapital → Staatsreserve
    (Startgeld), Staatsarchiv → Gelehrter Staat (Startwissen, Wissens-Multiplikator),
    Handelstradition (Einkommen), Offener Staat (Zuzug), Verfassungsordnung
    (Staatskapazität).
- **Neugründungs-Flow** (HT-124) – im Pause-Menü unter den Hauptaktionen: eine
  Zeile mit dem Punktestand, „Staat neu gründen" und „Verfassung & Perks".
  `found_new_state()` rechnet den Gewinn **vor** dem Reset aus dem alten Zustand,
  schreibt ihn gut und ruft dann `SaveManager.new_game()` – die Gutschrift
  passiert damit genau einmal, ein zweiter Aufruf brächte nichts mehr (der Score
  steht wieder auf Startniveau).
  - Zweistufig wie „Neues Spiel" (HT-80): das Bestätigungs-Blatt nennt den
    Gewinn und den Stand danach, sagt was bleibt (Punkte, Perks, Erfolge,
    Bestwerte) und was nicht (Gebäude, Geld, Wissen, Skills). Ein Staat, der noch
    keinen Punkt einbringt, bekommt das gesagt, statt einen Gewinn vorzugaukeln.
    Abbrechen ändert nichts.
  - Danach ein Abschluss-Blatt mit dem Erhaltenen und dem direkten Weg in den
    Perk-Baum.

### Auftragskarten & Streak (Epic HT-E32)

Rotierende Kurzaufträge geben jeder Sitzung ein Ziel, ein Streak-Zähler belohnt
regelmäßiges Spielen. Die Bedingungen greifen quer über alle fünf Säulen.

- **`MissionData`** (`Scripts/Progression/MissionData.gd`, HT-125) als `.tres` in
  `Data/Missions/`: `period` (täglich/wöchentlich), `condition` + `target` +
  `threshold`, `hold_seconds` und die Belohnung (`reward_type` /
  `reward_value`).
  - Die Bedingung nutzt bewusst **dieselbe Sprache wie Erfolge und
    Großprojekte** (`AchievementLedger.CONDITION_*`) – dieselbe Frage
    („erreiche X von Y") soll nicht dreimal beantwortet werden. Dafür ist der
    Katalog um `happiness` und `income_per_minute` gewachsen; beide stehen damit
    auch Erfolgen und Wonder-Freischaltungen offen, und `collect_stats()` misst
    sie mit.
  - Neu ist allein die **Ausdauer**: `hold_seconds > 0` verlangt, dass die
    Bedingung am Stück hält („halte die Zufriedenheit fünf Minuten über 75").
    Der reine Evaluator (`is_holding`, `is_met`, `progress_ratio`) trennt dafür
    zwei Abschnitte: bis zur Schwelle zeigt der Balken den Weg dorthin, danach
    füllt ihn die gehaltene Zeit.
  - 11 Aufträge als Platzhalter-Balancing (7 täglich, 4 wöchentlich).
- **`MissionManager`** (Autoload, `Scripts/Progression/MissionManager.gd`,
  `class_name MissionLedger`, HT-126) – Rotation, Fortschritt, Ausschüttung.
  - **Deterministische Auswahl je Datum:** `day_key(unix)` / `week_key(unix)`
    machen aus einem Zeitpunkt eine fortlaufende Zahl,
    `pick_for_period(ids, slots, seed_value)` zieht daraus mit einer gesetzten
    `RandomNumberGenerator`-Seed. Derselbe Tag ergibt immer dieselben Aufträge –
    ein Neustart würfelt nichts neu, ein unliebsamer Auftrag lässt sich nicht
    wegstarten. `pool_ids()` liefert die Auswahlgrundlage **sortiert**, damit sie
    nicht an der Lese-Reihenfolge des Dateisystems hängt.
  - Ein Tageswechsel räumt nur die Tages-Aufträge ab; der Wochen-Auftrag
    überlebt ihn (sonst wäre er in einem Tag zu schaffen oder gar nicht).
  - **Takt:** ein `Timer` (`TICK_SECONDS`, 1 s, `process_mode = ALWAYS`) prüft
    die Rotation und schreibt über `check_all(elapsed)` die Haltedauern fort;
    reißt eine Bedingung, fängt die Ausdauer bei null an.
  - **Abholen statt automatisch buchen:** ein erfüllter Auftrag feuert
    `mission_completed(id)` und legt die Belohnung bereit; erst `claim(id)` bucht
    sie über die reguläre API des Fach-Managers (Geld, Wissen oder
    Verfassungspunkte). So ist der Gewinn ein sichtbarer Moment und läuft nicht
    nebenbei durch.
  - **Zustand im Spielstand**, nicht im Meta-Save: aktive Aufträge, Haltedauern,
    erfüllt/abgeholt und das Datum beschreiben **diesen** Staat
    (`capture_state()` / `restore_state()`, Payload-Schlüssel `missions`). Ein
    leeres Dictionary (Neustart, älterer Spielstand) zieht frisch für heute; ein
    Spielstand von gestern rotiert beim Laden sofort.
- **Streak** (HT-127) – gezählt werden **Tage mit mindestens einem erfüllten
  Auftrag**, nicht Aufträge. Der reine Helfer
  `MetaLedger.streak_after(prev, last_day, today)` kennt drei Fälle: derselbe Tag
  ändert nichts, der Folgetag zählt hoch, eine Lücke (oder ein Tag in der
  Vergangenheit bei verstellter Uhr) setzt auf 1 zurück. Der Streak liegt im
  **Meta-Save** und überlebt damit die Neugründung.
  - Die Staffel ist eine ausgeschriebene Tabelle `MissionLedger.STREAK_TIERS`
    (1/3/7/14/30 Tage → ×1,0 bis ×2,0); `reward_with_streak()` hebt die Belohnung
    beim Abholen an und rundet sie auf eine ganze Zahl.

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
  Nachbarschafts-Abfrage (HT-47/#63), Synergie-Regeln als Daten (HT-48/#64), ihre
  Anwendung auf die Zufriedenheit (HT-49/#65) und – seit HT-91/#116 – auf die
  Produktivität sind fertig. Der freie `effect`-Schlüssel trägt weitere Ziele
  ohne Enum-Änderung.
- **Wirtschaft (HT-E6 / HT-E8 / HT-E10 / HT-91):** umgesetzt – siehe Abschnitt
  „Säule Wirtschaft" inkl. Steuereinnahmen, einstellbarem Steuersatz, der
  Einkommens-Skalierung über den Job-Deckungsgrad und dem
  Nachbarschafts-Synergie-Faktor. Offen bleibt die Modulation über die
  Zufriedenheit.
- **Bevölkerung (HT-E7 / HT-E8 / HT-E9 / HT-E10 / HT-89):** umgesetzt – siehe
  Abschnitt „Säule Bevölkerung" inkl. Steuer-Bremse, Zufriedenheits- und
  Wissens-Modulator auf den Zuzug und der Arbeitskräfte-Ableitung (`workforce`).
- **Zufriedenheit (HT-E9):** umgesetzt – siehe Abschnitt „Zufriedenheit (HT-E9)".
- **Wissen (HT-E11 / HT-90):** umgesetzt – siehe Abschnitt „Säule Wissen" inkl.
  Bevölkerungs-/Bildungsfaktor auf `knowledge_per_minute`.
- **Core-Loop-Modulatoren (HT-E24):** umgesetzt – die drei offenen Kanten des
  Core-Loops sind zu: Wissen → Zuzug (HT-89), Bevölkerung → Wissensrate (HT-90),
  Nachbarschaft → Einkommen (HT-91). Alle drei als reine, getestete Helfer mit
  benannten Balancing-Konstanten.
- **Achievements & Meilensteine (HT-E37):** umgesetzt – siehe Abschnitt
  „Erfolge & Meilensteine" unter der Säule „Langzeitprogression & Wettbewerb".
  Datengetriebene Bedingungen, Belohnungen über die Fach-Manager, Meta-Save und
  Panel plus Toast stehen.
- **Offline-Fortschritt (HT-E25):** umgesetzt – siehe Abschnitt
  „Offline-Fortschritt & Rückkehr-Bericht" unter „Spielstand & Pause".
  Zeitstempel im Spielstand, Hochrechnung der drei Raten mit Deckel und
  Wirkungsgrad, „Während du weg warst"-Modal und das Balancing gebündelt in
  `OfflineProgress`.
- **Upgrades (HT-E16):** umgesetzt – siehe Abschnitt „Gebäude-Upgrades (HT-E16)"
  unter der Säule „Bauen". Upgrade-Aktion (Taste U), datengetriebene
  Stat-Skalierung über die `get_*`-Getter, sichtbarer Modell-/Größenwechsel und
  das Anstoß-Signal `GridManager.building_changed` stehen. Das Rathaus-Upgrade
  hebt jetzt `state_capacity_max` und den Staatslevel-Sockel (HT-E15).
- **Rathaus (HT-E17):** umgesetzt – siehe Abschnitt „Rathaus (HT-E17)" unter der
  Säule „Bauen". Einzigartiges 2×2-Startgebäude mit Modell, liefert die
  Staatskapazität, ausbaubar über HT-E16.
- **Skill-Tree (HT-E12 / HT-E36):** umgesetzt – siehe „Skill-Tree (HT-E12)" und
  „Skill-Tree-Ausbau: Äste & exklusive Pfade (Epic HT-E36)". Aus den drei
  Einstiegs-Skills ist ein Baum mit 15 Skills in vier Ästen geworden, samt
  exklusiver Weiche, Forschungsprojekten mit Laufzeit und einem echten
  Baum-Layout mit gezeichneten Kanten.
- **Datengetriebene Gebäude-Level-Tabellen (HT-E19):** umgesetzt – siehe
  Abschnitt „Datengetriebene Gebäude-Level-Tabellen (HT-E19)" unter der Säule
  „Bauen". `BuildingLevelData` + `BuildingData.levels` lösen die
  Wachstumsformel ab (die bleibt Fallback). Offen: die Roh-Basisfelder auf
  `BuildingData` ließen sich langfristig entfernen, sobald der Fallback nicht
  mehr gebraucht wird.
- **Spielstand & Pause (HT-E20):** umgesetzt – siehe Abschnitt „Spielstand &
  Pause (HT-E20)". Escape-Menü, JSON-Spielstand (`GameState` + Gebäude + Skills)
  und Auto-Load beim Start stehen. Offen: Auto-Speichern beim Fenster-Schließen,
  ein „Neues Spiel"-Weg (aktuell `SaveManager.delete_save()`), mehrere
  Speicherplätze.

## Spiel-UI

### UI-Kit: Design-Tokens, Theme & Komponenten (HT-E18 / HT-59–HT-61)

Das Fundament der Spieler-UI (Epic HT-E18).

**Style-Guide seit dem UI-Rework: iOS-Look.** Keine Menübänder, keine Kästen um
Kästen – die Bedienelemente schweben **einzeln** über der Welt. Was sie trägt,
ist eine milchige, dunkle Glasfläche mit Haarlinie und weichem Schatten; darauf
steht weißer Text in der **System-Schrift des Geräts** (iOS/macOS: SF Pro,
Windows: Segoe UI, Android: Roboto). Deckende Flächen gibt es nur noch für
Sheets und Modals, also für das, was den Blick bewusst auf sich zieht. Farbe
kommt nur dort vor, wo sie eine Aussage hat (Akzent, Warnung, Fehler), Bewegung
nur als kurzes Ein-/Ausblenden. Weiterhin gilt: viel Freiraum, klare Hierarchie,
einheitliche Radien/Abstände, keine Emojis, Touch-Größen.

- **`Scripts/UI/UiTokens.gd`** (`class_name UiTokens`, HT-59) – die **einzige
  Quelle der Wahrheit** für das UI-Aussehen. Reine Konstanten (nie
  instanziiert): fünf Kernfarben (`COLOR_BG`, `COLOR_SURFACE`,
  `COLOR_SURFACE_ALT`, `COLOR_TEXT`, `COLOR_TEXT_MUTED`), ein `COLOR_ACCENT`
  (+ `_PRESSED` / `COLOR_ON_ACCENT`) für die jeweils primäre Aktion, dazu
  `COLOR_POSITIVE/NEGATIVE/WARNING` und `COLOR_BORDER`. Die Werte folgen der
  dunklen iOS-Systempalette (fast schwarze Flächen, reinweißer Text, Grün/Rot/
  Orange als Status).
  - **Glas** – `COLOR_GLASS` / `COLOR_GLASS_STRONG` (durchscheinende Fläche für
    alles Schwebende), `COLOR_HAIRLINE` (die Kante, die sie vom Hintergrund
    abhebt) sowie `COLOR_SHADOW` / `SHADOW_SIZE` / `SHADOW_OFFSET`. Der
    Schatten **ersetzt das frühere Menüband**: die Elemente heben sich davon ab,
    ohne dass eine Leiste sie zusammenfassen müsste.
  - **Schrift** – `FONT_FAMILY` (Kandidatenliste der System-Schriften),
    `FONT_WEIGHT_REGULAR/SEMIBOLD` und der Helfer `system_font(weight)`, den
    sowohl der Theme-Generator als auch code-gebautes UI benutzen. Der Wechsel
    zwischen den beiden Schnitten trägt die Hierarchie – nicht Farbe, nicht
    Großbuchstaben.
  - Weiter: die Spacing-Skala `SPACE_XS…XXL` (4/8/12/16/24/32),
    `RADIUS_SM/MD/LG/XL/PILL` (8/14/22/30/voll – deutlich runder als vorher, auf
    dem Handy weist die runde Ecke ein Element als antippbar aus), die
    Font-Größen `FONT_XS/SM/MD/LG/XL` (12/15/17/24/34), `TOUCH_MIN = 48` und
    `ANIM_FAST/MED`. Statische Helfer `core_palette()` / `spacing_scale()` nur
    für Tests. Code-gebautes UI (HUD, BuildCatalogUI, Panels) liest diese Konstanten
    direkt.
- **`Tools/BuildTheme.gd`** (`SceneTree`-Skript, HT-59) – erzeugt das Theme
  **aus** den `UiTokens` und speichert es nach `Data/UI/MainTheme.tres`. Das
  Theme wird also nicht von Hand gepflegt; nach einer Token-Änderung
  `Godot --headless --script res://Tools/BuildTheme.gd` neu ausführen, damit
  `.tscn`-Szenen (über das Theme) und Code (über die Konstanten) übereinstimmen.
- **`Data/UI/MainTheme.tres`** (HT-59) – generiertes Default-Theme, in
  `project.godot` als `gui/theme/custom` gesetzt und damit projektweit aktiv
  (auch für `DebugOverlay` / `SkillTree` / `BuildCatalogUI`). Definiert
  `Panel`/`PanelContainer`, `Label`, `Button` (vier Zustände, leerer Fokus,
  Icon-Farbe folgt der Schrift), `ProgressBar`, `HSeparator`/`VSeparator`,
  schlanke Scrollbars sowie die Typ-Variationen. Zwei Bausteine erzeugen sie:
  `_glass()` für alles Schwebende (durchscheinend, Haarlinie, Schatten) und
  `_flat()` für deckende Flächen.
  - Buttons: `PrimaryButton` (gefüllte Akzentfläche mit Schatten, höchstens
    einer je sichtbarem Bereich), `SecondaryButton` (getönte Fläche – die
    zweite Wahl, nicht mehr ein nackter Umriss), `DangerButton` (Negativ-Fläche,
    nur als **Bestätigung**), `DangerTextButton` (roter Text auf ruhiger Fläche
    für den **Einstieg** in eine zerstörende Aktion), `IconButton` (runder
    Glas-Knopf wie im iOS-Kontrollzentrum), `BuildCard` (schwebende Glas-Kachel,
    gedrückt = Akzent-Rahmen), `SegmentButton` (eine Stufe im Segmented
    Control – ohne eigenen Rahmen, sie läuft in der `SegmentTrack`-Schiene).
  - Flächen: `StatChip` (Glas-Pille für eine Kennzahl), `HudPanel` (schwebende
    Glas-Pille), `GlassPanel` (dieselbe Fläche mit eckigeren Ecken, für
    mehrzeilig Schwebendes: Benachrichtigungen, Kontextmenü), `SheetPanel`
    (Dialogfläche – die einzige deckende Fläche der Spiel-UI), `CardPanel`
    (Karte innerhalb eines Sheets), `SegmentTrack` (die vertiefte Schiene eines
    Segmented Control), `OverlayBackdrop` (abdunkelnde Fläche hinter einem
    Modal).
  - Schrift: `MutedLabel`, `TitleLabel`, `ValueLabel` (große Kennzahl),
    `AccentLabel`. Titel, Zahlen und Buttons stehen im halbfetten Schnitt.
- **`Assets/Icons/*.svg`** (HT-61, erweitert in HT-64/69/70/88) – 24 monochrome
  Line-Icons, einheitlich 24×24 und im selben Strichstil. Weiß gezeichnet und
  damit über die Theme-Icon-Farbe bzw. `modulate` einfärbbar:
  - Ressourcen/Zustände: `money`, `population`, `knowledge`, `happiness`,
    `state_capacity`, `state_level`, `jobs`.
  - Aktionen/Navigation: `upgrade`, `demolish`, `lock`, `menu`, `close`,
    `check`, `tax`, `skills`, `chevron_up`, `chevron_down`, `leaderboard`.
  - Gebäudetypen: `house`, `office`, `factory`, `hospital`, `school`,
    `town_hall` – der Dateiname ist die `BuildingData.id`, und jede `.tres`
    verweist über das Feld `icon` darauf (HT-64).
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

### Grundlagen des code-gebauten UI (HT-E18)

Die Spiel-UI wird im Code aufgebaut (Muster wie `DebugOverlay`), nicht im
Szenen-Editor: nur so liest sie die `UiTokens` direkt, statt Zahlen und Farben in
`.tscn`-Dateien zu duplizieren. Jede UI-Szene ist deshalb eine Ein-Knoten-Szene,
die nur ihr Skript trägt. Drei Dateien tragen alles Wiederkehrende:

- **`Scripts/UI/UiTokens.gd`** – wie es aussieht (Farben, Abstände, Radien,
  Schriftgrößen, `TOUCH_MIN`).
- **`Scripts/UI/UiFormat.gd`** (`class_name UiFormat`, HT-62) – wie Werte
  geschrieben werden. Rein und seiteneffektfrei: `compact_number` (unter
  `COMPACT_FROM = 10000` die volle Zahl, darüber `12.4k` / `124k` / `2.5M` –
  früh im Spiel ist der Unterschied zwischen 900 und 950 eine Information),
  `compact_signed`, `compact_rate` (unter 10 mit einer Nachkommastelle),
  `rate_per_minute`, `ratio`, `percent`, `multiplier`, `skill_effect`
  (`effect_type` + Wert → „+10 % Wissen").
- **`Scripts/UI/UiBuild.gd`** (`class_name UiBuild`, HT-E18) – wie Knoten
  entstehen: `icon`, `label`, `wrapped_label`, `hbox`/`vbox`, `spacer`, `chip`,
  `primary_button` / `secondary_button` / `danger_button` / `icon_button`,
  `divider`, `panel`, `stat_row` (+ `stat_row_value`), `overlay_root` und
  `screen_margin`. Ohne diese Sammlung würde jede UI-Datei dieselben zehn Zeilen
  wiederholen und dabei über kurz oder lang von den Tokens abweichen.

**Ebenen (CanvasLayer):** HUD und Baukatalog 10, Platzier-Leiste und
Gebäude-Panel 11, Steuer-Panel und Leaderboard-Panel 20 (unabhängige Modals, nie
beide gleichzeitig offen), Skill-Tree 50, Meldungen 100, DebugOverlay 128.
Wurzel jeder UI ist ein klick-transparenter `Control` – Klicks fallen bis zum
`BuildController` durch, nur die tatsächlichen Flächen fangen sie ab.

### Safe-Area-Handling (HT-84, Epic HT-E22)

**`Scripts/UI/SafeAreaContainer.gd`** (`class_name SafeAreaContainer`) – ein
`MarginContainer`, dessen vier Ränder sich aus dem festen `base_margin` (dem
üblichen Sicherheitsabstand aus den `UiTokens`) plus dem zusammensetzen, was
die Safe-Area des Geräts zusätzlich verlangt (Notch, Kamera-Ausschnitt,
abgerundete Ecken). `UiBuild.screen_margin()` baut seither diesen Container
statt eines einfachen `MarginContainer` – HUD, Baukatalog, Platzier-Leiste,
Gebäude-Panel und Skill-Tree bekommen ihn dadurch automatisch, ohne selbst
etwas zu wissen. `Toast` hat keinen `MarginContainer` (seine Karte hängt an
einem festen Offset) und zieht `SafeAreaContainer.get_insets()` stattdessen
direkt in `_apply_safe_area()` heran.

- `DisplayServer.get_display_safe_area()` liefert echte Daten nur auf Android
  und iOS; auf jeder anderen Plattform (auch Desktop) fällt die Engine auf
  `screen_get_usable_rect()` zurück – Bildschirm- statt Fenster-Koordinaten,
  auf Windows sogar fälschlich um die Taskleiste verkleinert (godot#99809).
  `get_insets()` prüft deshalb `OS.get_name()` und liefert außerhalb von
  Android/iOS immer `Vector4i.ZERO` – der geforderte Fallback ohne
  zusätzlichen Rand.
- Die Safe-Area kommt in physischen Fenster-Pixeln, unabhängig vom
  Content-Scaling (godot#74835). `get_insets()` rechnet sie über
  `Window.get_stretch_transform()` in dieselben Control-Koordinaten um, in
  denen `UiBuild` baut – bleibt damit korrekt, sobald HT-85 eine
  Referenzauflösung setzt.
- Reagiert auf `size_changed` des Fensters (Orientierungswechsel); `base_margin`
  lässt sich auch zur Laufzeit ändern und zieht die Ränder sofort nach.

### Referenzauflösung & Content-Scaling (HT-85, Epic HT-E22)

**`project.godot` (`[display]`)** – die Skalierungsstrategie ist jetzt bewusst
und vollständig gesetzt, nicht mehr nur teilweise (Stretch-Modus stand schon,
die Referenzgröße fehlte):

- `window/size/viewport_width/height = 1280×720` – die **Referenzauflösung**
  (16:9, Landschaft). Alle `UiTokens`-Maße (`TOUCH_MIN = 48`, Schriftgrößen,
  Abstände) sind auf diese logische Canvas-Größe abgestimmt; auf einem echten
  Gerät skaliert `canvas_items` sie gleichmäßig hoch/runter.
- `window/stretch/mode = "canvas_items"` – skaliert nur die 2D-/UI-Ebene
  (`CanvasLayer`s) gleichmäßig; die 3D-Welt rendert weiter in der vollen
  Fenster-Auflösung und bleibt scharf. Kein `viewport`-Modus, da der sonst auch
  die 3D-Renderauflösung an die Referenzgröße koppeln würde.
- `window/stretch/aspect = "expand"` – bei abweichendem Seitenverhältnis wird
  **nie** beschnitten oder verzerrt: Die Engine benutzt für beide Achsen densel-
  ben Skalierungsfaktor (das Minimum aus Breite- und Höhen-Verhältnis) und lässt
  die Achse mit dem größeren Verhältnis über die Referenzgröße hinaus wachsen.
  Konkret gegenüber der 1280×720-Referenz:
  - **breiter als 16:9** (19.5:9, 20:9, …) → die Höhe bleibt exakt bei 720
    logischen Pixeln, die Breite wächst (mehr sichtbare Fläche links/rechts).
  - **schmaler als 16:9** (4:3, Tablet) → die Breite bleibt exakt bei 1280, die
    Höhe wächst (mehr sichtbare Fläche oben/unten).

  Weil jede UI-Fläche in diesem Projekt über Anchors/`MarginContainer`
  (`SafeAreaContainer`, HT-84) an den Bildschirmrändern hängt statt an
  festen Pixelkoordinaten, bedeutet „mehr sichtbare Fläche" für sie einfach
  mehr Leerraum zwischen den Rand-Elementen – nie eine Überlappung. Ein Crop
  (der HUD und Baukatalog zusammenschieben könnte) ist mit `expand`
  strukturell ausgeschlossen.
- `window/handheld/orientation = "landscape"` – explizit gesperrt (deckt sich
  mit dem Default, jetzt aber dokumentierte Absicht statt Zufall): die
  RTS-Kamera (Pan/Zoom, HT-E3), Baukatalog und Platzier-Leiste sind für
  Querformat entworfen; Hochformat-Layouts sind kein Ziel dieser Epic.

Geprüft (Godot 4.7.2, `--resolution` mit den vier Ziel-Seitenverhältnissen,
Screenshots in `Docs/Screenshots/HT-85/`): 16:9 (1280×720, Referenz),
19.5:9 (1560×720), 20:9 (1600×720), 4:3 (1280×960, Tablet). HUD (oben) und
unterer Rand (Platzier-Leiste/Gebäude-Panel, HT-E18) bleiben bei
allen vier vollständig sichtbar und unverzerrt, ohne Überlappung – wie oben
hergeleitet wächst nur der Leerraum dazwischen.

Kein Balancing-Anspruch: 1280×720 ist die gängige mobile Landschafts-Referenz
(vergleichbare Basis wie die bisherige Engine-Vorgabe von 1152×648), kein
Messwert eines Zielgeräts.

### Zusammenbau: `GameUi` (HT-E18)

**`Scenes/UI/GameUi.tscn`** + **`Scripts/UI/GameUi.gd`** (`class_name GameUi`) –
ein `Node` in `World.tscn`, der HUD, Baukatalog, Platzier-Leiste, Gebäude-Panel
und Steuer-Panel enthält und mit dem `BuildController` verbindet
(`build_controller_path`). Die Panels kennen einander dadurch nicht: sie
melden Wünsche per Signal, die `GameUi` verteilt sie.

Ihr wichtigster Job ist der untere Bildschirmrand – dort liegen zwei Zustände
übereinander, und höchstens einer ist sichtbar:

| Zustand | sichtbar |
| --- | --- |
| Grundzustand | nichts – die Auswahl kommt aus der Schublade rechts (HT-E48) |
| Gebäudetyp gewählt | Platzier-Leiste (HT-65) |
| Gebäude ausgewählt | Gebäude-Panel (HT-66/67/68) |

Seit HT-197 verdrahtet die `GameUi` außerdem
`BuildCatalogUI.building_selected → BuildController.start_placement`: der
Controller weiß dadurch nicht, aus welcher UI die Auswahl kommt.

### Ressourcen-HUD & Raten (HT-62 / HT-63)

- **`Scenes/UI/Hud.tscn`** + **`Scripts/UI/Hud.gd`** (`class_name GameHud`) –
  Kopfzeile. Links groß und kontrastreich die Kernressourcen **Geld** und
  **Bevölkerung** (`pop / cap`), rechts klein und gedämpft **Staatslevel**,
  **Wissen**, **Zufriedenheit** und **Staatskapazität** (`used / max`), darunter
  die Einstiege in Steuer-Panel, Skill-Tree, Bestenliste und Erfolge (Signale
  `tax_pressed` / `skills_pressed` / `leaderboard_pressed` /
  `achievements_pressed`). Alle Kacheln sind `KitStatChip`s.
  - Seit dem UI-Rework steht **kein Balken** mehr hinter den Werten: jede
    Kennzahl ist eine eigene schwebende Glas-Pille, jede Aktion ein runder
    Glas-Knopf. Der Blick auf den Staat bleibt frei, und die Kopfzeile wirkt wie
    die Statusleiste einer App statt wie eine Werkzeugleiste.
  - Farbe wird nur für echte Zustandsaussagen eingesetzt: Zufriedenheit unter
    `HAPPINESS_STAGNATION_THRESHOLD` negativ, unter `HAPPINESS_GROWTH_REFERENCE`
    Warnung; Staatskapazität ab `CAPACITY_WARN_RATIO` (90 %) Warnung, voll
    negativ; Wohnraum voll → Warnung. Die Schwellen kommen aus den
    Balancing-Konstanten der Fach-Manager, nicht aus eigenen Zahlen.
  - Das HUD schreibt nichts. Es hängt an `money_changed`, `population_changed`,
    `housing_capacity_changed`, `knowledge_changed`, `happiness_changed`,
    `state_capacity_*_changed` und `state_level_changed`; `refresh()` liest beim
    Start einmal alles frisch.
- **`KitStatChip`** wurde dafür um `prominent` (große Schrift + volle Textfarbe
  statt kleiner, gedämpfter) und `set_value_color()` / `clear_value_color()`
  erweitert.
- **`Scenes/UI/RateStrip.tscn`** + **`Scripts/UI/RateStrip.gd`** (HT-63) –
  einzeilige, gedämpfte Leiste unter den Kernressourcen: Gesamteinkommen pro
  Minute (`EconomyLedger.get_total_income_per_minute()`, also Gebäude **plus**
  Steuern) und Zuzug pro Minute
  (`PopulationRegister.get_growth_rate_per_minute()`). Ein Tipp auf die Fläche
  klappt die Werte ein (`set_collapsed`); ein eigener Umschalt-Button wäre ein
  Element ohne Mehrwert, die ganze Leiste ist die Schaltfläche und hält
  `TOUCH_MIN` ein.

### Bau-Karten (HT-64 / HT-193)

- **`Scenes/UI/BuildCard.tscn`** + **`Scripts/UI/BuildCard.gd`**
  (`class_name BuildCard`, `extends Button`) – 54×88-Kachel mit einer kleinen
  **3D-Ansicht des Gebäudes**, Name und Baukosten. Umschalt-Button: gedrückt =
  aktive Auswahl (Akzent-Rahmen aus der Theme-Variation). Drei weitere Zustände:
  **gesperrt** (`set_locked`, Schloss + Stufenzahl, nicht wählbar; der ganze Satz
  steht im Tooltip, „ab wann" sagt die Gruppen-Überschrift der Schublade; die Ansicht
  wird nur abgedunkelt, nicht eingefärbt), **zu teuer** (`set_affordable`, Kosten
  in der Negativ-Farbe – die Karte bleibt wählbar, man darf für ein Gebäude
  sparen) und **unentdeckt** (HT-193, siehe unten).
- **`Scripts/UI/BuildingThumbnail.gd`** (`class_name BuildingThumbnail`, rein
  statisch) – rendert das Stufe-1-Modell **einmalig** in eine `ImageTexture`:
  `SubViewport` mit eigener `World3D`, fester orthogonaler Dreiviertel-Kamera,
  neutralem Licht, transparentem Hintergrund, `UPDATE_ONCE`; danach wird der
  Viewport freigegeben und das Ergebnis im statischen Cache gehalten
  (`cache_key(id, silhouette)`). Zur Laufzeit kostet die Karte damit nicht mehr
  als das frühere SVG (HT-170).
  - **Normierung:** Bounding-Box über `Building.merged_aabb`, Kamera-Größe über
    die längste Kante plus `FRAME_PADDING`. Ein flaches Haus und ein hohes
    Bürogebäude sitzen dadurch gleich gut, keins berührt den Rand – die Leiste
    wirkt wie ein Satz, nicht wie fünf Screenshots.
  - **Silhouette:** derselbe Durchgang mit unbeleuchtetem schwarzem
    `material_override`. Garantiert der echte Umriss, keine zweite Grafik.
  - Ohne Renderer (`--headless`, Tests) meldet `can_render()` `false`, es wird
    gar kein Viewport aufgemacht und die Karte bleibt bei ihrem flachen Icon.
    Gebäudetypen ohne Modell-Szene bekommen ihr Ersatz-Mesh gerendert – dasselbe,
    das auch in der Welt stünde.
- **Entdeckt-Zustand** (HT-193): Solange ein Gebäudetyp in **diesem Staat** noch
  nie platziert wurde, zeigt die Karte nur die schwarze Silhouette. Freigeschaltet
  wird nicht vom Staatslevel, sondern vom **ersten tatsächlichen Bau**:
  Freischaltung durch Staatslevel sagt „du darfst", Freischaltung durch
  Platzieren sagt „du hast". Aus dem Baukatalog wird damit eine Sammlung, die
  sich beim Spielen füllt. Ein Abriss nimmt die Freischaltung nicht zurück;
  gesperrt und unentdeckt können gleichzeitig gelten und sind gleichzeitig
  lesbar. Der Moment wird kurz überblendet (`reveal()`, über die Einstellung
  „reduzierte Bewegung" abschaltbar).
  - Zustand: `GameState.is_building_discovered(id)` /
    `discover_building(id)` (meldet nur den ersten Bau über
    `building_discovered`) / `get_discovered_buildings()` /
    `set_discovered_buildings(ids)`. Er liegt im **Spielstand**, nicht in den
    Einstellungen – es ist der Fortschritt *dieses* Staates – und wird von
    `reset_state()` geleert.
  - Gemeldet wird er vom `BuildController` (`confirm_placement`, sowie das
    Rathaus in `_place_initial_town_hall`); gelesen von der Bau-Karte und der
    Platzier-Vorschau (HT-150).
  - Screenshot: `Docs/Screenshots/HT-193/build_bar_mixed_1280x720.png`
    (entdeckte und unentdeckte Karten nebeneinander).
### Baukatalog-Schublade (Epic HT-E48)

**`Scenes/UI/BuildCatalog.tscn`** + **`Scripts/UI/BuildCatalog.gd`**
(`class_name BuildCatalogUI`, `extends CanvasLayer`, Ebene 10). Sie hat die
waagerechte Bau-Leiste (HT-64) **ersatzlos abgelöst**: eine Reihe gleich großer
Karten funktioniert bei sechs Gebäuden, ab einem Dutzend sieht man darin weder,
wo man steht, noch was als Nächstes kommt.

- **Rahmen (HT-194)** – die Schublade hängt an der rechten Kante über die volle
  Höhe und ist `drawer_width(verfügbare Breite)` breit: ein Zehntel
  (`WIDTH_RATIO`), aber nie schmaler als `MIN_WIDTH` (eine Zeile Karten plus
  Innenabstand plus Scrollleiste). Ein runder Glas-Knopf (`CatalogToggle`,
  `TOUCH_MIN`) sitzt an ihrer linken Kante, senkrecht mittig, und wandert mit;
  sein Icon wechselt zwischen `menu` und `close`. Sie **startet eingeklappt**
  (wie der Skill-Tree, HT-70) und braucht deshalb kein Spielstand-Feld. Escape
  oder ein Tipp neben die Schublade schließen sie wieder – bewusst über
  `_unhandled_input` statt über eine Abdeck-Fläche, die sonst genau die
  HUD-Knöpfe unklickbar machte, denen HT-196 gerade Platz verschafft.
- **Bewegung** – `_apply_slide(0…1)` ist die **einzige** Stelle, die die
  Schublade bewegt; eine Tween darauf (`SLIDE_SECONDS`, über „reduzierte
  Bewegung"/HT-180 abschaltbar) treibt Schublade, Knopf **und** das Signal
  `inset_changed(pixels)`. Es gibt damit keine zweite Animation, die daneben
  laufen könnte.
- **Inhalt (HT-195)** – **jeder** Typ mit `player_buildable == true`, auch der
  noch gesperrte, in einer `ButtonGroup`. Gruppiert wird nach der **wirksamen**
  Freischalt-Stufe (`BuildingCosts.unlock_level`, also inklusive Skill-Boni),
  aufsteigend; innerhalb einer Stufe gilt die Registry-Reihenfolge
  (`sort_order`). Je Gruppe ein `GridContainer` mit `COLUMNS` (2) Karten
  nebeneinander, bevor eine neue Zeile beginnt – die Liste wird dadurch halb so
  hoch, ohne dass die Spalte breiter wird; die Karte ist entsprechend schmal
  (`BuildCard.CARD_SIZE`, 54×88), und `MIN_WIDTH` rechnet die Spaltenbreite aus
  ihr zurück. Der Innenabstand der Schublade ist per Stylebox-Override auf
  `DRAWER_PADDING` (`SPACE_SM`) zurückgenommen: der Sheet-Standard `SPACE_XL`
  kostete hier zweimal 24 Pixel, die den Karten fehlten. Zwischen zwei Stufen
  liegt `GROUP_SPACING` (`SPACE_XXL`), zwischen zwei Karten-Zeilen
  `CARD_SPACING` (`SPACE_MD`) und waagerecht `COLUMN_SPACING` (`SPACE_XS`) –
  die große Lücke ist die Gruppierung. Jede Gruppe ab der zweiten trägt „Ab Level N"
  (`group_label_text`); weil sie über der ganzen Gruppe steht, trägt die
  gesperrte Karte darunter nur noch Schloss und Stufenzahl. Die Start-Gruppe
  braucht keine Beschriftung. Senkt ein Skill eine Freischalt-Stufe, wandert die
  Karte über `_rebuild_groups()` in ihre neue Gruppe, statt nur ihr Schloss zu
  verlieren.
- **Nachziehen** – `state_level_changed` (Sperren + Gruppen), `money_changed`
  (Kosten-Farbe), `building_discovered` (Freischalt-Überblendung der betroffenen
  Karte) und `SkillManager.skill_purchased` (Kosten und Freischalt-Stufen ändern
  sich ohne Level- oder Geldänderung). `refresh_discovery()` zieht alle Karten
  nach, wenn der Spielstand erst nach dem Aufbau geladen ist (die `GameUi` ruft
  es aufgeschoben).
- **Auswahl (HT-197)** – `allow_unpress` auf der `ButtonGroup`: ein zweiter Tipp
  auf die aktive Karte hebt die Auswahl auf, deshalb trägt `building_selected`
  auch `null`. `clear_selection()` setzt die Karten zurück, ohne das Signal zu
  feuern (sonst liefe die Verdrahtung im Kreis). Beim Start des Platzier-Modus
  klappt die `GameUi` die Schublade ein – gebaut wird auf der vollen Fläche.
- **Platz schaffen (HT-196)** – `inset_changed(pixels)` meldet, wie viele Pixel
  des rechten Randes gerade verdeckt sind (0, wenn zu; sonst Schublade **plus**
  Sicherheitsabstand bis zur Bildschirmkante). Die `GameUi` reicht das an
  `GameHud.set_right_inset()`: ein Platzhalter (`RightInset`) am Ende der
  Kopfzeilen-Reihe schiebt die Sekundärwerte und die vier Einstiege nach links,
  Geld, Bevölkerung und die Raten-Anzeige stehen links und bleiben unberührt.
  Die Kamera bleibt bewusst außen vor: sie rückte früher seitlich mit, damit der
  Staat unter der Schublade hervorwanderte, das ließ die Perspektive beim
  Ausklappen aber spürbar „rutschen" – seither steht sie fest, die Schublade
  legt sich einfach über das Bild.
- Screenshots: `Docs/Screenshots/HT-E48/closed.png` und `open.png`.

### Platzier-Leiste (HT-65)

**`Scenes/UI/PlacementBar.tscn`** + **`Scripts/UI/PlacementBar.gd`** – zeigt das
aktive Gebäude (Icon, Name, Kosten, Kapazitätsbedarf), eine Hinweiszeile und die
beiden Aktionen „Abbrechen" / „Bauen". Der Bestätigen-Schritt ist für Touch
nötig: ohne Maus gibt es kein Hover, also wählt der erste Tipp die Zelle und der
zweite baut.

**Lage und Größe (HT-E48):** Die Leiste steht **links unten** und ist bewusst
klein (`MIN_WIDTH = 250`, Innenabstand `PADDING_H`/`PADDING_V` statt des
Sheet-Standards, Kopfzeile in *einer* Zeile aus Icon, Name, Kosten und
Kapazitätsbedarf, Beschriftungen auf `FONT_MD`/`FONT_SM`/`FONT_XS` heruntergesetzt,
Wirkungs-Chips `IMPACT_CHIP_MIN_WIDTH = 52`). Vorher stand sie mittig und 460
Pixel breit und nahm damit fast ein Drittel des Baufelds ein – ausgerechnet die
Fläche, auf der der Spieler in diesem Moment eine Zelle sucht. Unten am Rand
bleibt sie für den Daumen erreichbar, und der Baukatalog rechts bleibt frei.
Hinweis- und Synergie-Zeile brechen um (`AUTOWRAP_WORD_SMART`), statt die Leiste
breiter zu ziehen; das Namens-Label füllt die Kopfzeile selbst (`SIZE_EXPAND_FILL`)
– mit `clip_text` meldet ein Label sonst fast keine Mindestbreite, und ein
`spacer` daneben nähme ihm den ganzen Platz.
Screenshot: `Docs/Screenshots/HT-E48/placement.png`.

Die Leiste enthält **keine** Bau-Regeln – sie übersetzt nur den Schlüssel aus
`BuildController.get_placement_status()` in einen Satz und sperrt „Bauen"
außerhalb von `PLACEMENT_OK`. Der Spieler sieht den Fehlschlag damit, **bevor**
er tippt; die Toasts (HT-71) bleiben die Rückfallebene für den Fall, dass er es
trotzdem versucht. Die Farbe der Hinweiszeile kommt aus
`PlacementGhost.color_for_status()` – dieselbe Quelle wie der Rahmen auf der
Zelle.

Seit Epic HT-E39 stehen dort zwei weitere Dinge (Details in „Bau-Vorschau &
Platzier-Komfort"):

- **Wirkungs-Vorschau** (HT-154): eine Reihe Chips mit Einkommen pro Minute,
  Wohnraum bzw. Jobs und Zufriedenheit – Zahlen mit Icons statt Sätzen, auf einem
  schmalen Bildschirm der Unterschied zwischen „passt" und „passt nicht". Chips
  ohne Aussage (ein Haus hat keine Jobs) blenden sich aus, statt eine 0 zu
  zeigen; auf einer belegten Zelle verschwindet die ganze Zeile. Darunter weist
  `synergy_text()` (statisch, getestet) den Nachbarschafts-Anteil als solchen aus
  („+3 Zufriedenheit (Nachbarschaft)") – positiv in der Positiv-, negativ in der
  Negativfarbe. Gespeist über `placement_impact_changed`, also nur bei
  Zellwechsel.
- **Schnellbau-Schalter** (HT-152): `CheckButton` „Direkt bauen" in Touch-Größe.
  `set_quick_build()` setzt ihn ohne erneutes Signal, damit die zwei
  Bedienstellen (Leiste und Pause-Menü) sich nicht gegenseitig aufschaukeln;
  `quick_build_toggled` meldet die Absicht an die `GameUi`, die den
  `BuildController` setzt **und** die Einstellung ablegt.

### Gebäude-Panel (HT-66 / HT-67 / HT-68)

**`Scenes/UI/BuildingPanel.tscn`** + **`Scripts/UI/BuildingPanel.gd`** – öffnet
sich bei der Auswahl eines Gebäudes (`BuildController.selection_changed`).

- Steht wie die Platzier-Leiste (`PlacementBar`) links unten, im selben engen
  Sheet-Zuschnitt (`MIN_WIDTH`, `PADDING_H`/`PADDING_V`, `ICON_SIZE`): welches
  Gebäude auch angetippt wird, sein Fenster erscheint immer am selben Fleck,
  statt mittig und groß.
- Kopf mit Icon, Name und Schließen-Kreuz; darunter die Ausbaustufe als Segmente
  (gefüllt = erreicht, ab `MAX_SEGMENTS` nur noch als Text) plus „Stufe n / max".
- Kennwerte aus den `get_*`-Gettern der `BuildingData` (also inklusive
  Level-Skalierung, HT-E16): Einkommen, Arbeitsplätze, Wohnraum, Wissen,
  Zufriedenheit, gelieferte Staatskapazität (Rathaus, über
  `ProgressionCore.capacity_for_level`) und Kapazitätsbedarf. **Nur Zeilen mit
  einem Wert ungleich 0** – eine Nullzeile ist nur Rauschen.
- **Ausbau-Vorschau** (HT-210): hinter jedem Kennwert, den der nächste Ausbau
  ändert, steht zusätzlich sein künftiger Wert („8 → 12"). Grün, wenn der Ausbau
  ihn verbessert, orange beim steigenden Kapazitätsbedarf – der einzige
  Kennwert, bei dem „mehr" schlechter ist. Zeilen ohne Veränderung bleiben ohne
  Pfeil („12 → 12" wäre nur Rauschen), und auf der Höchststufe verschwindet die
  Vorschau ganz. Ohne sie nennt der Ausbau-Knopf nur einen Preis, und der
  Spieler müsste ausbauen, um zu sehen, wofür.
  - Die Werte kommen aus den `*_at(building_level)`-Gettern der `BuildingData`
    (`income_at`, `jobs_at`, `population_capacity_at`, `knowledge_at`,
    `happiness_at`, `state_capacity_cost_at`, `state_capacity_supply_at`) und
    aus `BuildingCosts.capacity_cost_at()`. Die alten `get_*`-Getter rufen nur
    noch diese auf. So muss das Panel `level` nicht kurz hochsetzen, um an die
    Antwort zu kommen – dieselbe Überlegung wie bei `model_scene_for()`.
- **Ausbauen** (HT-67): `PrimaryButton` mit Preis
  (`get_next_upgrade_cost()`); die Zeile darunter sagt, warum er gesperrt ist
  („Nicht genug Geld.", „Nicht genug Staatskapazität (+n).") bzw. was der Ausbau
  danach kostet (`capacity_cost_delta_for_next_level()`). Auf `max_level` steht
  dort „Höchste Stufe".
- **Abreißen** (HT-68): `SecondaryButton` mit zweitem Schritt – die Bestätigung
  nennt die Erstattung (`get_cost() * refund_ratio`, vom `BuildController`
  gesetzt) und wird über einen `DangerButton` ausgelöst. Bei
  `demolishable == false` (Rathaus) steht statt des Buttons der Grund.
- Das Panel führt selbst nichts aus: es meldet `upgrade_requested` /
  `demolish_requested` / `close_requested`, die `GameUi` ruft den
  `BuildController`. So gibt es genau einen Ausbau- und einen Abriss-Pfad – egal
  ob über Tastatur (U / Entf) oder Panel. Aktualisiert sich bei
  `GridManager.building_changed`, `money_changed` und `state_capacity_*_changed`.

### Steuer-Panel (HT-69)

**`Scenes/UI/TaxPanel.tscn`** + **`Scripts/UI/TaxPanel.gd`** – Modal mit
abdunkelnder Fläche (Tipp daneben schließt). Ein Segmented Control über
`GameState.TAX_RATE_STEPS` setzt den Satz: die Stufen laufen seit dem UI-Rework
in einer vertieften `SegmentTrack`-Schiene wie auf dem Handy – die Schiene fasst
sie zusammen, die gewählte Stufe ist die helle Pille darin, kein Kasten je Stufe.
Darunter stehen die beiden Wirkungen:
aktuelle Steuereinnahmen pro Minute und der Zuzugs-Faktor
(`PopulationRegister.tax_growth_factor`) als „×1.15 (Bonus)" / „×0.55 (Bremse)".
Damit ist der Zielkonflikt aus HT-E8 sichtbar, statt nur in den
Balancing-Konstanten zu stehen.

- **`EconomyLedger.set_tax_rate(rate)`** (neu) setzt den Satz direkt und rastet
  über den reinen Helfer **`snap_tax_rate(rate, steps)`** auf die nächstgelegene
  Stufe ein – auch dieser Weg erzeugt damit nur die vorgesehenen Sätze.
- Die Steuer-Buttons im `DebugOverlay` sind entfallen.

### Skill-Tree-UI (HT-70)

**`Scenes/UI/SkillTree.tscn`** + **`Scripts/UI/SkillTree.gd`**
(`class_name SkillTreeUI`, Autoload) – löst die Liste aus HT-43 ab: ein
Vollbild-Overlay auf eigener Fläche (`SheetPanel`) mit Kopfzeile (Wissens- und
Geldstand). Öffnen über den HUD-Button oder F4, schließen über Kreuz, Escape
oder einen Tipp daneben. Startet **geschlossen**.

Seit HT-143 kein `HFlowContainer` mehr, sondern ein **Baum-Layout** mit
gezeichneten Kanten, Pan und Zoom – Details im Abschnitt „Skill-Tree-Ausbau"
unter der Säule „Wissen".

**Kopfzeile ab HT-E41** (von oben nach unten): Titel mit Wissens- und
Geldstand, „Einpassen" und Schließen · die Reiter je Ast · eine Zeile mit den
drei Filtern **und** der Empfehlung. Filter und Empfehlung teilen sich bewusst
eine Zeile: jede Kopfzeile geht dem Baum verloren, und auf 720 Pixel Höhe
entscheidet eine gesparte Zeile zwischen Übersicht und Ausschnitt.

**Reiter je Ast (HT-160).** „Alle" ist die Gesamtsicht, daneben steht je Ast ein
eigener, kleiner Baum. Welche Reiter es gibt, sagen die **Daten**
(`SkillLedger.get_branches()` aus `SkillData.branch`) – ein neuer Ast in
`Data/Skills/` bekommt seinen Reiter ohne Codeänderung. Jeder Reiter zeigt
„gekauft / gesamt" und einen Punkt, wenn dort gerade etwas bezahlbar ist; der
aktive Reiter trägt die Ast-Farbe (`UiTokens.branch_color`), Reiter mit
bezahlbaren Karten die Akzentfarbe. Label und Icon eines Astes stehen im
`SkillLedger` (`BRANCH_LABELS`, `BRANCH_ICONS`) – sie beschreiben dieselbe
Identität wie die Reihenfolge; die Farbe liegt bei den Tokens, weil Farbe im
ganzen Spiel von dort kommt.

Eine Voraussetzung aus einem **anderen** Ast wird im Einzel-Reiter nicht zur
abgeschnittenen Linie: `SkillTreeEdges.KIND_EXTERNAL` zeichnet einen kurzen
Stummel mit Punkt am Kartenrand, in der Farbe des Astes, aus dem sie kommt.

**Navigation (HT-161).** Der `ScrollContainer` ist weg – er kann weder auf den
Finger zoomen noch frei ziehen. Stattdessen: `TreeViewport` (ein zuschneidendes
`Control`) mit `TreeCanvas` darin; Position und Skalierung der Canvas **sind**
Pan und Zoom.

| Geste | Wirkung |
| --- | --- |
| Ziehen (Maus oder ein Finger) | Baum verschieben |
| Mausrad | Zoom auf den Mauszeiger |
| Pinch (zwei Finger) | Zoom auf die Fingermitte, dieselbe Rechnung wie die Weltkamera (`CameraRig.pinch_zoom_ratio`, HT-82) |
| Doppeltipp / „Einpassen" | ganzen Baum einpassen |

Beim Öffnen wird **eingepasst** statt mitten im Baum zu starten. `MIN_ZOOM`
liegt bei 0,25 (vorher 0,4). Die Karten lassen Gesten durch
(`MOUSE_FILTER_PASS`), nur ihr Kaufen-Knopf fängt einen Tipp ab – deshalb
funktioniert Ziehen auch über den Karten.

Unter `COMPACT_ZOOM` (0,55) schalten die Karten auf **Icon, Name und Ast-Farbe**
um, und das Raster wird auf `COMPACT_ROW_HEIGHT` flach. Das ist keine reine
Sparmaßnahme: erst dadurch passen 35 Karten überhaupt als Ganzes auf den
Bildschirm. `fit_to_view()` versucht deshalb zuerst die volle Darstellung und
wechselt nur, wenn deren Zoom ohnehin unter der Schwelle läge – der Zoom der
Übersicht wird dann unter der Schwelle **gedeckelt**
(`COMPACT_ZOOM_MARGIN`). Ohne diesen Deckel schwänge das Einpassen hin und her:
die Übersicht ist flacher, ließe rechnerisch einen größeren Zoom zu, und der
schaltete sofort wieder die volle Darstellung ein, die nicht passt.

**Filter und Empfehlung (HT-163).** Drei Filter (`Alles` / `Nur verfügbar` /
`Nur bezahlbar`) wirken **innerhalb** des gewählten Reiters. Ausgefilterte Karten
werden ausgeblendet, ihre Rasterplätze bleiben – so springt der Baum beim
Filterwechsel nicht durcheinander; eingepasst wird auf die **sichtbaren** Karten,
„nur bezahlbar" zoomt also von selbst auf das, was zur Wahl steht. Kanten werden
nur zwischen sichtbaren Karten gezogen.

Die Empfehlungs-Zeile nennt den Vorschlag aus `SkillLedger.recommendation()` und
springt mit „Hinspringen" hin – liegt er in einem anderen Ast, wird erst dessen
Reiter aktiv. Ist nichts bezahlbar, sagt die Zeile woran es liegt und wie weit es
noch ist („es fehlen 120 Wissen und 400 Geld"). Sie ist Hilfe, kein Zwang: das
Kreuz blendet sie dauerhaft aus.

Reiter, Filter und der ausgeblendete Hinweis liegen in den `Settings`
(`KEY_SKILL_TAB`, `KEY_SKILL_FILTER`, `KEY_SKILL_HINT_HIDDEN`) – sie gehören zum
Spieler, nicht zum Staat, und überleben „Neues Spiel".

> **Stolperstein:** Die Reiter sind Toggle-Buttons. `button_pressed = x` feuert
> in Godot `pressed` mit – der Reiter klickte sich beim Nachziehen selbst an,
> und ein Reiterwechsel machte den vorigen sofort wieder aktiv. Deshalb steht im
> Nachziehen `set_pressed_no_signal()`.

Verifikationsscreenshots: `Docs/Screenshots/HT-161/skill_tree_alle_1280x720.png`
(alle 35 Karten eingepasst) und `skill_tree_reiter_wissen_1280x720.png` (ein
Kategorie-Reiter).

**`Scenes/UI/SkillCard.tscn`** + **`Scripts/UI/SkillCard.gd`**
(`class_name SkillCard`) – die Karte beantwortet drei Fragen in einer Sekunde:
**was bringt mir das, was kostet es, kann ich es jetzt?** Danach ist sie gebaut
(HT-162): Ast-Farbe als linke Kante plus Ast-Icon, die Wirkung im Klartext aus
`SkillData.description` (nicht aus einer Tabelle im UI-Code), darunter der kurze
Kennwert-Satzteil aus `UiFormat.skill_effect()`, die Kosten als Kacheln, eine
Hinweiszeile und der Kaufen-Button.

| Zustand | Darstellung |
| --- | --- |
| gekauft | Haken, Akzent-Rahmen, Button aus |
| läuft (HT-142) | Akzent-Rahmen, Fortschrittsbalken + „Läuft noch …", Button „Läuft …" |
| bezahlbar | kräftiger Akzent-Rahmen – die einzige Karte mit offener Aktion |
| zu teuer | Kosten rot **und** „Es fehlen 120 Wissen und 400 Geld." |
| gesperrt | Schloss + „Benötigt: …" mit den **noch offenen** Voraussetzungen |
| wartet (HT-164) | alles erfüllt, aber alle Forschungsplätze belegt |
| ausgeschlossen (HT-141) | rotes Schloss + „Ausgeschlossen durch: …" |

Alles, was erklärt, warum hier gerade nichts geht, steht in **derselben** Zeile –
der Blick sucht sie dann nur an einer Stelle. Die Karte ist mindestens
`UiTokens.TOUCH_MIN` hoch; `set_compact()` reduziert sie für die Übersicht auf
Kopfzeile und Ast-Farbe.

> **Stolperstein:** Ein `StyleBoxFlat`-Rahmen trägt nur **eine** Farbe, und die
> braucht der Zustand. Die Ast-Kante wird deshalb in `_draw()` gezeichnet,
> zwischen den runden Ecken eingerückt. Und der Theme-Stil wird **einmal**
> gemerkt: ab dem ersten `add_theme_stylebox_override()` käme nur noch die eigene
> Kopie zurück, der Rahmen würde sich bei jedem Zustandswechsel aufaddieren.

Der Kauf läuft über `SkillManager.purchase(id)`; die Karten zeichnen sich bei
`skill_purchased`, `research_started`, `money_changed` und `knowledge_changed`
neu – und für den Fortschrittsbalken zusätzlich in einem langsamen Timer-Takt,
solange wirklich ein Projekt läuft (eine laufende Zeit feuert kein Signal).

### Benachrichtigungs-Zentrum (HT-71)

**`Toast`** (Autoload, `class_name ToastLayer`) – **eine** Karte am oberen
Bildschirmrand, mittig zwischen den beiden HUD-Ecken.

Der frühere Aufbau (Stapel aus bis zu drei Pillen unten mittig plus eine zweite
Ereignis-Karte oben) hat mitten im Bild gestanden. Zusammen mit den
Bestwert-Meldungen – Geld und Einwohner steigen ja ständig, also war fast jeder
Tick ein neuer Rekord – lagen dauerhaft drei Meldungen über dem Staat. Das
Modell dahinter ist jetzt das eines Handy-Sperrbildschirms:

- Es ist immer nur **eine Haupt-Benachrichtigung** zu sehen: die neueste.
- Ältere verschwinden nicht, sie stapeln sich dahinter (`MAX_ENTRIES = 5`, die
  älteste fällt heraus). Wie viele es sind, sagt die Zähler-Pille rechts („+2").
- Zeigt der Spieler auf die Karte (**Hover**) oder tippt sie an (**Touch**,
  `set_expanded`), klappt sie auf und listet alle gehaltenen Meldungen im
  Klartext – Icon, Titel, Wert.
- Ohne Nachschub blendet die Karte nach ihrer Standzeit aus und **vergisst**
  ihren Inhalt; der Verlauf ist der Stapel des Augenblicks, kein Archiv. Solange
  der Zeiger auf ihr steht oder sie aufgeklappt ist, bleibt sie stehen – eine
  **angetippte** Karte klappt nach `PINNED_SECONDS = 8` s von selbst wieder zu,
  sonst bliebe sie auf dem Handy (wo es kein „Zeiger weg" gibt) für immer im
  Bild.

Zwei Gewichtungen teilen sich dieselbe Fläche:

- **Meldung** – `show_message(text)` (Hinweis ohne Icon, Bau-Regeln,
  Speichern-Rückmeldung) und `show_notice(icon, titel, zusatz)` (Hinweis mit
  Icon und Wert, z. B. ein neuer Bestwert). Standzeit `DISPLAY_SECONDS = 3` s.
- **Ereignis** – Akzent-Rahmen, Akzent-Icon, `EVENT_SECONDS = 5` s:
  - `show_level_up(level, name)` – Staatslevel-Aufstieg (HT-E15).
  - `show_achievement(name, reward)` – freigeschalteter Erfolg (HT-146).
  - `show_research_done(name, effect)` – fertiges Forschungsprojekt (HT-142).

Animiert werden nur Deckkraft und ein kurzer Weg von oben. Die Ebene ist 100:
über der Spiel-UI, unter dem DebugOverlay. `process_mode = ALWAYS`, damit
Meldungen auch im pausierten Spiel noch ein- und ausblenden (das Pause-Menü
meldet dort sein Speichern); die Standzeit läuft deshalb über
`Time.get_ticks_msec()` statt über `delta`.

Für Tests und Debug: `get_message_count()`, `get_main_title()`, `get_titles()`,
`is_expanded()` / `set_expanded()`.

### Leaderboard-UI (HT-88, Epic HT-E23)

**`Scenes/UI/Leaderboard.tscn`** + **`Scripts/UI/Leaderboard.gd`**
(`class_name LeaderboardPanel`) – Modal wie das Steuer-Panel (HT-69, gleiche
Ebene 20): abdunkelnde Fläche + zentrierte `SheetPanel`-Karte, ein Tipp daneben
oder das Kreuz schließen.

- Eine `stat_row` je Kategorie aus `LeaderboardLedger.CATEGORIES` zeigt
  „aktueller Wert / Bestwert" (`UiFormat.ratio`, dieselbe Schreibweise wie
  Bevölkerung/Wohnraum im HUD). Beschriftung und Icon je Kategorie stehen als
  reine Präsentations-Dictionaries (`_LABELS`/`_ICONS`) im Panel selbst – der
  `LeaderboardLedger` bleibt UI-frei.
- Reagiert auf `LeaderboardLedger.new_record`: die betroffene Zeile blitzt kurz
  in der Akzentfarbe auf (`_flash`, dieselbe sparsame Animationsdauer wie das
  Ein-/Ausblenden der Benachrichtigungen) – auch, während das Panel geschlossen
  ist.
- **Gemeldet** (HT-71) wird aber längst nicht jeder Rekord. Geld, Einwohner und
  Wissen steigen im Normalbetrieb ununterbrochen, also ist praktisch jeder Tick
  ein neuer Bestwert; vor dem UI-Rework stand deshalb dauerhaft eine
  Benachrichtigung im Bild. Drei Regeln bremsen das:
  - Eine Meldung gibt es nur beim Erreichen einer neuen **Meldestufe**
    (`LeaderboardLedger.milestone_tier()` / `is_reportable()`, Reihe
    1–2–5 × 10^n: …, 100, 200, 500, 1000, …). Aus „jeder Tick" wird damit eine
    Handvoll Meldungen je Größenordnung.
  - Das **Staatslevel** meldet sich gar nicht (`REPORTED_CATEGORIES`) – sein
    Aufstieg ist schon ein eigenes Ereignis (`Toast.show_level_up`, HT-E15).
  - Beim Start gilt der bereits erreichte Bestwert als gemeldet: der Spieler
    soll erfahren, dass er sich **verbessert** hat, nicht, dass er dort schon
    stand. Das Vorbelegen ist aufgeschoben (`call_deferred`, gleiches Muster wie
    der Offline-Bericht in der `GameUi`) – die gespeicherten Bestwerte und der
    Offline-Ertrag stehen erst fest, wenn der `BuildController` den Spielstand
    geladen hat; bis dahin meldet sich nichts.

  Die Meldestufen sind reine Helfer im `LeaderboardLedger` (seiteneffektfrei,
  in `LeaderboardTest` geprüft); ob und wie gemeldet wird, entscheidet das Panel
  – der Ledger bleibt UI-frei.
- Neuer Icon `leaderboard.svg` (Pokal, HT-61-Stil): im Panel-Header, in der
  Overall-Zeile und auf dem neuen HUD-Button.
- Erreichbar über einen dritten Button im HUD (`Hud.leaderboard_pressed`, HT-62)
  neben Steuern/Skills; die `GameUi` verdrahtet ihn wie
  `tax_pressed`/`skills_pressed` (`_hud.leaderboard_pressed.connect(_leaderboard_panel.toggle)`).

Kein Balancing-Anspruch – reine Präsentation der HT-86/HT-87-Werte.

### Auftragskarten-Panel (HT-128, Epic HT-E32)

**`Scenes/UI/MissionPanel.tscn`** + **`Scripts/UI/MissionPanel.gd`** – Modal wie
Erfolge-, Steuer- und Leaderboard-Panel (Ebene 20, abdunkelnde Fläche, Tipp
daneben / Kreuz / Escape schließen), erreichbar über einen eigenen HUD-Knopf
(`missions_pressed`, Icon `check`).

- Eine Karte je laufendem Auftrag, Tages- vor Wochen-Aufträgen (die
  Wochen-Karte trägt „Woche:" im Titel). Jede zeigt Icon, Name, den Stand gegen
  das Ziel (`Bedingung · aktuell / Ziel`, bei Ausdauer stattdessen „noch 2:30"),
  die Belohnung und den Fortschrittsbalken.
- Ein erfüllter Auftrag tauscht den Balken gegen den **Abhol-Knopf**; nach dem
  Abholen steht dort „Abgeholt". Die Karten werden bei jeder Rotation neu gebaut
  (es sind eine Handvoll), die Werte dagegen nur nachgezogen – sie ändern sich
  im Sekundentakt.
- In der Kopfzeile der **Streak** mit seinem Belohnungs-Faktor („Streak 5 Tage ·
  ×1,25"). Er ist der Grund, morgen wiederzukommen, und steht deshalb an der
  auffälligsten Stelle; ohne Streak steht dort der Hinweis, statt einer Lücke.

### Meta-Perk-Panel (HT-123/HT-124, Epic HT-E31)

**`Scenes/UI/MetaPerkPanel.tscn`** + **`Scripts/UI/MetaPerkPanel.gd`**
(`class_name MetaPerkPanelUI`) – der Baum, in dem die Verfassungspunkte
ausgegeben werden.

- **Autoload wie der Skill-Tree**, nicht Teil der `GameUi`: der Einstieg liegt
  im Pause-Menü, und das ist selbst ein Autoload – ein Panel in der Welt-Szene
  käme dort nicht heran. Ebene 90 (über dem Pause-Menü, unter den Toasts),
  `process_mode = ALWAYS`, damit es im angehaltenen Spiel bedienbar bleibt.
- Eine Zeile je Perk in `sort_order`-Reihenfolge: Icon, Name, Wirkung
  (`MetaPerkData.effect_text()`, geschrieben wie derselbe Effekt auf einer
  Skill-Karte), Preis und Kauf-Knopf. Gekaufte Perks stehen in Akzentfarbe und
  ohne Knopf.
- Ein **gesperrter** Perk nennt auf dem Knopf, was ihm fehlt („Braucht:
  Gründungskapital") statt nur „Freischalten" – der Baum soll lesbar sein, bevor
  man ihn sich leisten kann. Zu teuer heißt: Knopf sichtbar, aber `disabled`.

### Spiel-Feedback & Moment-Design (Epic HT-E38)

Eine quer liegende Schicht über den vorhandenen Systemen: sie ändert **keine
einzige Spielregel**, sondern macht sichtbar, was ohnehin schon passiert. Drei
Stufen, nach Rang geordnet.

#### Zahl-Tick im HUD (HT-147)

Eine Kennzahl, die von 1200 auf 700 springt, liest sich wie ein Fehler; eine,
die dorthin zählt, liest sich wie die Folge der eigenen Handlung. Der
`KitStatChip` hat dafür einen zweiten, **zahlenden** Eingang bekommen:

- `set_number(value, formatter)` kennt den Vorgängerwert und interpoliert.
  `formatter` macht aus dem laufenden Zwischenwert den Text – die Schreibweise
  bleibt damit beim Aufrufer (`UiFormat`), und auch zusammengesetzte Anzeigen
  wie „12 / 64" ticken (animiert wird die erste Zahl, die zweite steckt in der
  Closure). `set_value(text)` bleibt für alles, was keine Zahl ist, und bricht
  einen laufenden Tick ab.
- **Gegen Dauerlast** entscheiden zwei benannte Schwellen, ob ein Schritt
  überhaupt eine Animation wert ist: `TICK_MIN_DELTA` (absolut) **und**
  `TICK_MIN_RATIO` (Anteil am bisherigen Wert). Der sekündliche Wissens-Tick
  fällt darunter und wird direkt geschrieben; ein Hausbau fällt darüber.
- Ab `FLASH_MIN_RATIO` gilt der Sprung als groß: er läuft länger (`ANIM_MED`
  statt `ANIM_FAST`) und das Wert-Label blitzt kurz in der Richtungsfarbe auf
  (grün hoch, rot runter). Der Flash läuft über `modulate` des Labels und
  **nicht** über die Schriftfarbe – `set_value_color()` sagt einen *Zustand* aus
  (Kapazität fast voll, Zufriedenheit im Stagnationsbereich) und darf davon
  nicht überschrieben werden.
- Beide Schwellen-Entscheidungen sind statische, seiteneffektfreie Helfer
  (`is_tick_worthy`, `is_flash_step`) und ohne Szene prüfbar.
- `settle()` bringt einen laufenden Tick sofort ans Ziel – für jede Stelle, an
  der der Wert *jetzt* stimmen muss und niemand zusehen kann, wie er dorthin
  zählt.

Im HUD (`Hud.gd`) laufen Geld, Bevölkerung, Wissen, Zufriedenheit und
Staatskapazität über den Zahl-Eingang. Das **Staatslevel bewusst nicht**: es
springt um genau eine Stufe, ein Tick von 4 auf 5 wäre keine Bewegung, sondern
ein Zucken – den Moment trägt dort die Zelebrierung (HT-149).

#### Synergie-Floater beim Platzieren (HT-148)

Der Unterschied zur Benachrichtigung ist der **Ort**: ein Toast sagt „irgendwo
ist etwas passiert", ein Floater sagt „**hier** ist etwas passiert". Wer eine
Fabrik neben ein Krankenhaus setzt, soll das Minus an der Zelle sehen, auf die
er gerade getippt hat.

- **`Scenes/UI/FloatingText.tscn`** + **`Scripts/UI/FloatingText.gd`**
  (`class_name FloatingTextLayer`, Ebene 12 – über HUD und Panels, unter
  Modals). Hängt als Kind in der `GameUi`. `show_at_world(position, lines)`
  bekommt fertige Zeilen (`{text, color}`) und stellt sie dar; welche Zahl eine
  Zeile wert ist, entscheidet der Aufrufer. Die Bildschirmlage wird jeden Frame
  neu projiziert, damit der Floater bei Kamerafahrt an seiner Zelle bleibt.
  `MAX_FLOATERS` deckelt den Schnellbau-Fall.
- Der `BuildController` liest die Nachbarschafts-Wirkung in
  `confirm_placement()` **vor** der Belegung ab (danach ist die Zelle nicht mehr
  frei und `get_placement_impact()` liefert nichts mehr) und meldet sie über das
  Signal `synergy_applied(world_position, happiness, income)` – genau einmal je
  Bau und nur bei einem Beitrag über `SYNERGY_EPSILON`. Die Regel bleibt damit
  im Controller, die Formulierung in der UI.
- Die `GameUi` macht daraus bis zu zwei Zeilen: Zufriedenheit zuerst, weil sie
  im Puzzle die **Ursache** ist – das Einkommen ist ihre Folge. Jede Zeile trägt
  ihre eigene Farbe (`COLOR_POSITIVE`/`COLOR_NEGATIVE`), denn eine Fabrik kann
  die Nachbarn unglücklich machen und trotzdem Geld bringen; genau dieser
  Zielkonflikt ist die Aussage.

#### Meilenstein-Zelebrierung (HT-149)

**`Scenes/UI/Celebration.tscn`** + **`Scripts/UI/Celebration.gd`**
(`class_name CelebrationLayer`), als Autoload `Celebration` registriert – jedes
Fach-System kann einen Meilenstein melden, ohne die UI zu kennen.

Der Rang unterscheidet sie vom Toast: die Karte sagt, **was** passiert ist (Name
der Stufe, Erfolg, Bonus), die Zelebrierung sagt nur, **dass** etwas Großes
passiert ist – und zwar bevor man den Text gelesen hat. Deshalb liegt sie auf
Ebene 90, unter dem Benachrichtigungs-Zentrum (100): die Karte bleibt lesbar.

- Ein Lichtsaum (radialer Verlauf, in der Mitte vollständig durchsichtig – es
  leuchtet *um* den Staat herum, nicht über ihm) plus ein einmaliger
  Funkenschwarm vom unteren Rand (`CPUParticles2D`, kein Shader fürs Handy).
- Alles, was den Rang eines Moments ausmacht – Farbe, Helligkeit, Dauer,
  Funkenzahl – steht in der Tabelle `KINDS`. Ein neuer Meilenstein braucht dort
  eine Zeile und sonst nichts. Die Farben kommen aus den `UiTokens` und ordnen
  jeden Moment sichtbar seiner Säule zu: Staatslevel im Akzent, Großprojekt im
  Lila des Staats-Astes, Bevölkerung im Türkis des Bevölkerungs-Astes.
- **Blockiert nichts:** nimmt keine Eingaben an, verbraucht keine Events, das
  Spiel läuft weiter. Jede Berührung räumt einen laufenden Effekt sofort weg.
  Bei „reduzierter Bewegung" (HT-153) bleibt nur ein kurzer, schwacher Saum.

Drei Auslöser:

- **Staatslevel** (`ProgressionManager`): einmal je Aufstieg, auch wenn mehrere
  Stufen auf einen Schlag fallen – gefeiert wird der Aufstieg, nicht jede
  Zwischenstufe.
- **Großprojekt fertig** (`WonderManager`): bei **jeder** Fertigstellung, nicht
  nur der ersten. Es gibt nur eine Handvoll, jedes kostet viele Minuten Bauzeit,
  keines ist eine Randnotiz. Ein aus dem Spielstand wiederhergestellter Bau
  feiert nicht (`_restoring`, gleiches Muster wie bei den Erfolgen).
- **Bevölkerungsschwelle** (`PopulationManager`): die Liste
  `CELEBRATION_THRESHOLDS` (50, 100, 250, 500, 1000, 2500, 5000, 10000) ist die
  einzige Stelle, an der darüber entschieden wird. Die Abstände wachsen
  bewusst mit – im frühen Spiel ist jede Verdopplung ein Ereignis, später wäre
  sie eine Belästigung.

  Gefeiert wird nur **gewachsene** Bevölkerung: der Auslöser hängt an
  `_write_population()` (Zuzugs-Tick und Offline-Zuzug), nicht an
  `population_changed`. Ein von außen gesetzter Stand – Spielstand laden,
  Debug-Werkzeug – bringt seine Schwellen mit, statt sie zu erreichen, und wird
  in `_sync_exact_population()` still übernommen. Der Wert darf dabei auch
  **sinken**, sonst hätte ein neues Spiel nach einem großen Staat keine
  Meilensteine mehr. Ein Offline-Zuzug über mehrere Schwellen erzeugt genau
  einen Moment: den für die höchste erreichte.

## Einstellungen (HT-153)

Der Spielstand beschreibt **den Staat** und wird von „Neues Spiel" gelöscht; die
Einstellungen beschreiben **den Spieler** und überleben jeden Neustart. Läge der
Schnellbau-Schalter im Spielstand, stünde er nach jedem „Neues Spiel" wieder auf
Aus – das wäre eine Bevormundung, keine Einstellung. Deshalb eine zweite Ablage.

- **`Settings`** (Autoload, `Scripts/Core/Settings.gd`,
  `class_name SettingsStore`) – flaches, lesbares JSON in
  `user://settings.json`, atomar geschrieben (Zwischendatei + Rename, wie beim
  Spielstand). `process_mode = ALWAYS`, damit die Schalter im pausierten
  Pause-Menü reagieren.
- Schlüssel als Konstanten statt loser Strings: `KEY_QUICK_BUILD` (HT-152),
  `KEY_REDUCE_MOTION` (HT-180) sowie `KEY_SKILL_TAB`, `KEY_SKILL_FILTER` und
  `KEY_SKILL_HINT_HIDDEN` (HT-160/HT-163: wo der Spieler im Skill-Tree zuletzt
  war und ob er die Empfehlung weggeklickt hat). Dazu seit Epic HT-E44 die vier
  Lautstärken `KEY_VOLUME_MASTER` / `_MUSIC` / `_SFX` / `_UI` (HT-177,
  gespeichert **linear 0..1** – so, wie der Regler steht; die Umrechnung nach
  Dezibel gehört dem `AudioDirector`) und `KEY_HAPTICS` (HT-180, Voreinstellung
  **an**). Epic HT-E50 legt zwei dazu: `KEY_VOLUME_AMBIENCE` (HT-207, fünfter
  Regler fürs Klangbett) und `KEY_WORLD_SOUNDS` (HT-208, Schalter für die
  räumlichen Gebäude-Geräusche, Voreinstellung **an**). Eine neue Einstellung
  dazuzunehmen heißt nach wie vor: eine Zeile in `defaults()`.
- `SettingsStore.motion_reduced()` ist die **eine** Antwort auf „reduzierte
  Bewegung“ (HT-180). Vorher hatte jede Animationsstelle ihre eigene Kopie
  derselben zwei Zeilen – sechs Gelegenheiten, sie auseinanderlaufen zu lassen.
- API: `get_value` / `get_bool` / `set_value` (schreibt sofort und meldet
  `changed(key, value)`) / `get_all` / `reset_to_defaults` / `load_settings` /
  `save`.
- Reine Helfer (getestet): `defaults()`, `merge_with_defaults(stored)`,
  `encode` / `decode`. **Erweiterbar ohne Formatbruch:** Gelesenes wird über die
  Voreinstellungen gelegt – fehlende Schlüssel bekommen ihren Standard,
  unbekannte (aus einer neueren Version) bleiben erhalten. Eine fehlende oder
  kaputte Datei ist kein Fehlerfall, sondern schlicht „noch nichts eingestellt".
- **Eine Quelle der Wahrheit, zwei Bedienstellen:** der Schnellbau-Schalter sitzt
  in der `PlacementBar` **und** im Pause-Menü. Beide schreiben nach `Settings`;
  der `BuildController` hängt an `changed` und zieht nach.

## Klang & Haptik (Epic HT-E44)

Vor diesem Epic war das Spiel vollständig stumm. Ton ist der billigste große
Sprung im Spielgefühl: ein Bau ohne Geräusch fühlt sich an wie ein Klick auf
einen Knopf, ein Bau mit Geräusch wie eine Handlung.

### Woher der Ton kommt

Das Repo bringt **keine Audiodateien** mit und soll auch keine mitbringen:
`.gitattributes` steht auf `* text=auto`, Binärdaten gehören hier nicht hinein,
und jede fremde Datei zöge eine Lizenzfrage nach sich. Stattdessen wird jeder
Klang zur Laufzeit gerechnet – `ToneForge` (`Scripts/Core/Audio/ToneForge.gd`)
erzeugt aus einem Rezept-`Dictionary` einen `AudioStreamWAV`.

Das ist keine Notlösung, sondern hat drei handfeste Vorteile: die Lizenzlage ist
trivial (Eigenerzeugung), eine Schleife lässt sich **mathematisch** nahtlos
machen statt in einem Editor „gut genug" geschnitten, und das Ergebnis ist im
Headless-Test nachrechenbar – Rahmenzahl, Format, Spitzenpegel, Schleifenstoß.

**Datei-Vorrang als Hintertür:** zu jeder id sucht der `AudioDirector` zuerst
`res://Audio/SFX/<id>.wav` bzw. `.ogg`. Gibt es die Datei, gewinnt sie. Ein
später gekaufter Klangsatz ist damit ein reiner Datei-Drop ohne Code-Änderung;
Bus, Pegel, Streuung und Vibration aus der `.tres` gelten weiter.

### Arbeitsteilung

| Wer | weiß | weiß nicht |
|---|---|---|
| `AudioManager` (`class_name AudioDirector`) | **wie** etwas klingt: Bus, Pegel, Stimmen, Entprellung, Musik-Mischung | kein einziges Spielereignis |
| `AudioCues` (`class_name AudioCueBoard`) | **wann** etwas klingt: die vollständige Liste der Ereignisse | keine Klangparameter |
| UI und Welt | nichts von beidem – sie melden sich einmal an | |

Das ist der Grund, warum in der UI keine `play_sfx`-Aufrufe verstreut liegen.
Wer einen Klang sucht, sucht in einer Datei; wer einen hinzufügt, fügt eine
Zeile hinzu.

### Busse und Lautstärke (HT-177)

`Master → Music / SFX / UI`, erzeugt von `Tools/BuildAudioBuses.gd` nach
`Data/Audio/DefaultBusLayout.tres` (dasselbe Muster wie `Tools/BuildTheme.gd`:
ein `.tres` mit Effekt-Unterressourcen ist im Diff unlesbar). Auf dem Musik-Bus
hängt ein `AudioEffectLowPassFilter` – der Schalter für den Menü-Kontext.

Vier Busse statt einem, damit der Spieler die Musik leiser drehen kann, ohne die
Rückmeldung auf seine eigenen Aktionen zu verlieren. Die Regler stehen im
Pause-Menü in einer eigenen Ansicht (`_show_settings()`); sie schreiben nach
`Settings` und kennen den `AudioServer` nicht. Fehlt das Bus-Layout, legt
`_ensure_buses()` die Busse zur Laufzeit selbst an – die Lautstärke-Regelung
darf an einer verlegten Datei nicht scheitern.

**Vier Mechaniken, die sonst jede Aufrufstelle einzeln lösen müsste:**

- **Doppelklang.** Zwei Ereignisse derselben id im selben Frame ergeben einen
  Klang, nicht zwei (`should_play`) – sonst klänge jeder Mehrfeld-Bau doppelt so
  laut wie ein normaler. Für Ereignisse, die über viele Frames rattern können
  (Wischen über die Bau-Leiste), gibt es zusätzlich `retrigger_seconds`.
- **Stimmen.** Ein fester Pool aus 12 `AudioStreamPlayer`; ist keine Stimme
  frei, wird die älteste gestohlen (`pick_voice`). Dazu ein harter Deckel von 3
  gleichzeitigen Stimmen je id – das ist die eigentliche Übersteuerungs-Bremse,
  wenn jemand zwanzig Häuser in einer Sekunde setzt.
- **Fehlende Klänge.** Eine unbekannte id ist eine Warnung und Stille, nie ein
  Absturz.
- **Ladevorgang.** `set_suspended(true/false)` klammert `load_game()` und
  `new_game()`. Ohne das feuerte ein Spielstand mit vierzig Gebäuden vierzig
  Fertigstellungs-Klänge in denselben Frame.

### Das Klang-Set (HT-178)

Zwölf `SoundData` in `Data/Audio/SFX/`. Datengetrieben wie alles im Projekt:
einen Klang lauter zu drehen oder tiefer zu stimmen ist eine Änderung an einer
`.tres`, kein Umbau.

| id | Ereignis | Signal-Quelle | Bus |
|---|---|---|---|
| `build_place` | Gebäude gesetzt | `BuildController.building_placed` | SFX |
| `build_done` | Neubau fertig | `BuildController.construction_finished(false)` | SFX |
| `upgrade_done` | Ausbau fertig | `BuildController.construction_finished(true)` | SFX |
| `demolish` | Abriss | `BuildController.building_demolished` | SFX |
| `skill_bought` | Skill gekauft | `SkillManager.skill_purchased` | UI |
| `research_done` | Forschung fertig | `SkillManager.research_completed` | UI |
| `level_up` | Staatslevel-Aufstieg | `ProgressionManager.state_level_up` | SFX |
| `achievement` | Auszeichnung | `AchievementManager.achievement_unlocked` | UI |
| `blocked` | blockierte Aktion | `BuildController.action_blocked` | UI |
| `menu_open` / `menu_close` | Panel auf/zu | `visibility_changed` der 9 Panels | UI |
| `card_tap` | Bau-Karte angetippt | `BuildCatalog.building_selected` | UI |

**Erfolg gegen Fehler** ist die halbe Miete des Tickets und deshalb bewusst
gebaut: Erfolg klingt **aufwärts, konsonant, hell**; der Fehler **abwärts,
kleine Sekunde, gedämpft und 4 dB leiser**. Kein Buzzer – das Ticket verlangt
ausdrücklich „ohne unangenehm zu sein".

**Gemeinsame Lautheit und ein Format** sind Eigenschaften des Generators, nicht
Handarbeit: `ToneForge` liefert ausschließlich 22050 Hz, mono, 16 Bit und
normiert jedes Ergebnis auf denselben Spitzenpegel; die Feinabstimmung läuft
danach über `gain_db` je `.tres`. `MAX_SFX_SECONDS = 1.2` ist die harte
Obergrenze, im Test geprüft.

**Fünf Signale mussten dafür angelegt werden** – ohne sie gäbe es keine
„bestehende Signal-Stelle", an die die Klänge andocken könnten:
`building_placed`, `building_demolished`, `action_blocked` und das
weitergereichte `construction_finished` im `BuildController`, dazu
`research_completed` im `SkillManager`. Außerdem trägt
`Building.construction_finished` jetzt ein `was_upgrade` – vorher war ein
fertiger Neubau von einem fertigen Ausbau nicht zu unterscheiden, weil
`pending_level` beim Emit schon zurückgesetzt ist.

### Musik mit Intensitätsstufen (HT-179)

**Kein Stück, das gewechselt wird, sondern ein Stapel.** Drei Schichten gleicher
Länge, gleichen Tempos und gleicher Tonart laufen gleichzeitig und synchron; die
Intensität ist ihre Lautstärke. Damit ist ein Schnitt **strukturell unmöglich** –
es gibt nie einen Sprung in der Wiedergabeposition, und ein Wechsel mitten im
Takt klingt trotzdem richtig. Zwischen zwei getrennten Stücken wäre ein sauberer
Wechsel Glückssache.

| Schicht | Inhalt | hörbar ab | im Menü |
|---|---|---|---|
| `pad` | ruhige Fläche, Grundakkorde | Staatslevel 1 | bleibt |
| `pulse` | Achtel-Arpeggio | Staatslevel 3 | geht |
| `lift` | Gegenstimme oben | Staatslevel 6 | geht |

Die Schwellen stehen als `min_state_level` in den `.tres`, nicht im Code – wann
sich der Staat „größer anhören" soll, ist Balancing.

Gekoppelt an `GameManager.state_level_changed` und bewusst **nicht** an
`state_level_up`: Ersteres feuert auch beim Laden, sodass ein Staat auf Stufe 8
sofort nach Stufe 8 klingt. Der Menü-Kontext (`set_music_context`) lässt nur
`pad` stehen, nimmt 6 dB weg und fährt den Tiefpass von 20 kHz auf 900 Hz:
dieselbe Fläche, aber hinter Glas. HT-172 (Startbildschirm) findet damit eine
fertige Schnittstelle vor.

**Die Musik setzt einige Sekunden nach dem Spielstart ein, und das ist Absicht.**
Eine Minute Klang zu rechnen kostet gemessene ~7 Sekunden; auf dem Hauptfaden
wäre das ein eingefrorener Start. Die Synthese läuft deshalb auf einem
`WorkerThreadPool`-Faden, der Stapel wird eingehängt, sobald er fertig ist, und
blendet dann über 2,5 s auf. Ein Spiel, das nach fünf Sekunden zu klingen
beginnt, fällt niemandem auf; eines, das fünf Sekunden steht, jedem.

Musik ganz aus (`volume_music = 0`) mutet den Musik-Bus. Die Klangeffekte hängen
an SFX/UI und bleiben unberührt.

### Haptik (HT-180)

`Scripts/Core/Haptics.gd`, rein statisch und **kein Autoload**: es gibt keinen
Zustand zu halten, und ein weiteres Autoload in einer 24 Einträge langen Liste
wäre Ballast.

Ausgelöst wird die Vibration **nicht** über einen zweiten Satz Signale, sondern
über `SoundData.haptic_ms`: wer den Klang bekommt, bekommt auch den Impuls. So
steht die Liste der Ereignisse, die sich „anfühlen" sollen, genau einmal im
Projekt, und die Entprellung aus HT-177 schützt automatisch beides.

| Ereignis | Dauer |
|---|---|
| Gebäude gesetzt | `MS_LIGHT` 10 ms |
| Ausbau fertig | `MS_MEDIUM` 22 ms |
| blockierte Aktion | `MS_ERROR` 45 ms |
| Staatslevel-Aufstieg | `MS_TRIUMPH` 60 ms |

Der Fehler ist **länger als jeder Erfolg** – der Daumen erkennt den Unterschied
schneller, als das Auge den Toast liest. Auf dem Desktop erreicht `pulse()` die
Engine-Funktion gar nicht erst (`OS.has_feature("mobile")` wird vorher gefragt):
das ist der Unterschied zwischen „wirkungslos" und „wirkungslos ohne Warnungen".

### Reduzierte Bewegung (HT-180)

Die Sammelstelle für alle, denen Bewegung zu viel wird. Der Schalter liegt in
`Settings`, die Antwort gibt `SettingsStore.motion_reduced()`, und ausgewertet
wird sie in: Bau-Karten-Freischaltung (`BuildCard`), Schublade (`BuildCatalog`),
Zelebrierungen (`Celebration`, HT-149 – auch die Funken bleiben aus),
Zahlen-Ticks (`KitStatChip`), aufsteigende Zahlen (`FloatingText`), der
Ausbau-Animation (`Building._play_upgrade_pop`), dem Toast (`Toast._animate`)
und der Kamerafahrt (`CameraRig.focus_on` springt statt zu fahren).

`focus_on()` ist zugleich der Aufhänger für **HT-173**: eine Kamerafahrt ist die
Bewegung, die Betroffenen am meisten zusetzt, und sie darf deshalb nicht an fünf
Stellen einzeln gebaut werden. Wer die Kamera irgendwohin haben will, ruft das –
dann gilt die Einstellung automatisch mit. Dasselbe gilt für **HT-181**
(Bau-Animation), das dem Muster in `_play_upgrade_pop` folgen soll.

Bewusst **nicht** abgeschaltet wird die Eingabe-Glättung der Kamera
(`_update_pan` / `_update_rotation` / `_update_zoom`): das ist Eingabelatenz,
keine „Bewegung" – sie abzuschalten macht die Steuerung schlechter, nicht
zugänglicher.

### Lizenzlage

Alle Klänge und Musikschichten entstehen aus `ToneForge`. Es gibt **keine
fremden Audiodateien und keine Drittlizenz**. Wird später eine Datei nach
`Audio/` gelegt, ist sie vorher in `Audio/CREDITS.md` mit Quelle, Lizenz und
Datum einzutragen – erst dann greift der Datei-Vorrang. (Die Datei hieß bis
HT-201 `Audio/LIZENZEN.md`; sie führt jetzt zusätzlich die Herkunft der selbst
erzeugten Dateien.)

## Klangwelt (Epic HT-E50)

HT-E44 hat die Klangschicht **gebaut**: Direktor, Busse, Regler, ein Kern-Set,
drei Musikschichten. Dieses Epic macht daraus einen Zustand, den man beim
Spielen merkt – **keine Interaktion ist mehr stumm, und der Staat klingt auch
dann lebendig, wenn man nichts tut.**

Die Arbeitsteilung aus HT-E44 bleibt unangetastet und trägt alles Neue:
`AudioDirector` weiß *wie* etwas klingt, `AudioCueBoard` *wann*, die UI weiß von
beidem nichts.

### Was dazugekommen ist

Bis hierher kannte der Direktor genau eine Art Klang: den kurzen, der auf eine
Handlung antwortet. Dazu kamen drei Dinge, die alle daran hängen, dass ein Klang
auch **laufen** kann – und ein viertes, das mit der Zeit zu tun hat:

| | was | wo |
|---|---|---|
| **Klangbett** (HT-207) | zweiter Stapel neben der Musik, eigener Bus, eigener Regler; gemischt nach der **Einwohnerzahl** statt nach dem Staatslevel | `AudioDirector`, `Data/Audio/Ambience/` |
| **Angeheftete Schleifen** (HT-202, HT-208) | Baustelle und Gebäude-Stimmen klingen aus einer Richtung; der `AudioStreamPlayer3D` hängt am Gebäude | `Building`, `Data/Audio/Loops/` |
| **Gebäude-Stimmen** (HT-206) | jeder Typ klingt beim Antippen nach sich selbst | `BuildingData.sound_id`, `Data/Audio/Buildings/` |
| **Momente** (HT-203) | Level, Achievement, Weltwunder fallen in denselben Frame – sie werden gestaffelt, nicht übereinandergelegt | `AudioDirector.play_moment()` |

### Die Klangbibliothek (HT-201)

`Tools/GenerateAudio.gd` erzeugt aus denselben Rezepten, die das Spiel zur
Laufzeit rechnet, echte `.wav`-Dateien:

```
Godot --headless --script res://Tools/GenerateAudio.gd
```

- **Vier Ordner**, dieselben, die der Datei-Vorrang absucht: `Audio/SFX/`,
  `Audio/Buildings/`, `Audio/Ambience/`, `Audio/Music/`.
- **Deterministisch.** Jedes Rezept trägt einen festen `seed`; zwei Läufe ergeben
  Byte für Byte dieselben Dateien (nachgemessen).
- **Einheitliches Format.** Mono, 16 Bit, `ToneForge.EXPORT_RATE` (44,1 kHz), auf
  denselben Spitzenpegel normiert. Die Abtastrate ist ein **Parameter** und keine
  zweite Konstante: zur Laufzeit bleibt es bei `MIX_RATE` (22 kHz), weil dort die
  Rechenzeit beim Spielstart zählt, in einer Datei aber nicht.
- **`Audio/CREDITS.md`** wird mitgeschrieben und listet jede Datei mit Herkunft,
  Länge und Art. Der erzeugte Teil steht zwischen zwei Markierungen; die Prosa
  drumherum bleibt von Hand gepflegt.

**Die `.wav` stehen in `.gitignore`.** Sie sind Ergebnis, nicht Quelle – dieselbe
Entscheidung wie beim Theme (`Tools/BuildTheme.gd`) und beim Bus-Layout. Konkret:
29 MB Binärdaten in einem Repo, dessen `.gitattributes` auf `* text=auto eol=lf`
steht, wären eine zweite Wahrheit neben den Rezepten – und die erste, die
ausschert. Ohne Dateien rechnet das Spiel wie bisher selbst; wer die Dateien
haben will (zum Anhören, zum Nachbearbeiten, für einen Export ohne
Synthese-Kosten), lässt das Werkzeug einmal laufen.

### Bau-Klänge (HT-202)

Setzen, blockiert, fertig und Abriss standen schon aus HT-E44. Neu ist die
**Baustelle**: eine leise Dauerschleife (`loop_construction`) im
`Construction`-Knoten des Gebäudes. Sie endet mit der Fertigstellung von selbst,
weil `_clear_construction()` diesen Knoten abräumt – es gibt keine zweite Stelle,
an der jemand vergessen könnte, sie zu stoppen. Mehr als
`BuildTimes.BUILDER_COUNT` davon kann es nie gleichzeitig geben; das ist ihr
Budget, und es steht schon in den Spielregeln.

Sie hängt am Gebäude und nicht am Controller, weil sie aus einer **Richtung**
kommen soll. Ihr Start ist versetzt (`AudioDirector.loop_offset`), damit drei
Baustellen nebeneinander nicht im Gleichschritt hämmern.

### Fortschritt: die Stufe ist hörbar (HT-203)

`upgrade_done` bekommt einen Halbton-Versatz, der linear mit der erreichten
Stufe steigt (`AudioCueBoard.step_semitones`, bis
`UPGRADE_TOP_SEMITONES = 7` – eine Quinte auf der Maximalstufe). Linear und
nicht in Tonleiter-Schritten, weil die Stufenzahl je Gebäudetyp verschieden ist:
so endet jeder Typ am selben Punkt, und genau das ist die Aussage („das war die
letzte Stufe").

Dafür trägt `BuildController.construction_finished` jetzt zusätzlich das
Gebäude – die Stufe steht nur dort.

Neue Ereignisse: `record` (neuer Bestwert, leiser als ein Achievement),
`wonder_start` und `wonder_done`. `WonderLedger` hat dazu ein
`wonder_started`-Signal bekommen; der `BuildController` meldet ein gesetztes
Großprojekt dorthin, damit „was mit einem Weltwunder passiert" in **einer** Datei
nachlesbar bleibt.

**Die Staffelung.** Ein Ausbau hebt die Kennwerte, die Kennwerte heben das
Staatslevel, das Staatslevel schaltet ein Achievement frei – alles drei im selben
Frame. `play_moment()` gibt jedem seinen Platz,
`MOMENT_SPACING_SECONDS = 0.45` hinter dem vorigen; was länger als
`MOMENT_MAX_WAIT_SECONDS = 1.6` anstünde, entfällt. So spät ordnet es niemand
mehr dem auslösenden Ereignis zu, und eine Warteschlange, die sich abarbeitet,
während der Spieler schon weiterbaut, wäre schlimmer als ein fehlender Klang.

### Wissen (HT-204)

`research_start` ist neu; der verwehrte Kauf hängt an einem neuen Signal
`SkillLedger.purchase_blocked` und gibt **denselben** `blocked`-Klang wie eine
blockierte Platzierung. Das Ticket verlangt es ausdrücklich: der Spieler soll ein
Nein am Klang erkennen, egal wo im Spiel. Als Signal und nicht als `false` an der
Aufrufstelle, weil `purchase()` von mehreren Stellen gerufen wird und die erste,
die den Klang vergisst, das Versprechen kaputt macht.

### Die UI-Klangschicht (HT-205)

Der Kern des Tickets war: *„kein manuelles Verbinden pro Knopf."* Ein Godot-Theme
beschreibt Aussehen und kann kein Signal verdrahten – also hängt sich
`AudioCueBoard` an `SceneTree.node_added` und verkabelt **jeden** Knopf und
**jeden** Regler, den es gibt oder je geben wird (`_arm_control`). Der Preis ist
ein Aufruf je erzeugtem Knoten, bestehend aus zwei Typ-Prüfungen und einem
`return`.

Drei Regeln, und alle drei stehen im Ticket:

- **Umschalter klingen leiser.** `toggle_mode` trennt sie sauber von
  Aktionsknöpfen: die Reiter und Filter im Skill-Baum sind Umschalter, die
  Aktionsknöpfe nicht. → `ui_toggle` statt `ui_tap`.
- **Gesperrte Knöpfe geben den Fehl-Klang.** Ein `disabled` Button feuert kein
  `pressed` – die Prüfung hängt deshalb an `gui_input`, das ein `Control` auch
  dann noch als Signal ausgibt, wenn der Knopf selbst nicht mehr reagiert.
- **Regler klingen beim Loslassen** (`drag_ended`), nicht bei jedem Pixel.

**Der Kniff mit dem aufgeschobenen Klick.** Ein Knopf, der ein Panel öffnet, hat
seinen eigenen Klang; ein Klick davor wäre ein Doppelschlag. Der Knopf-Klang wird
deshalb `call_deferred` ausgelöst – und jeder *spezifischere* Klang im selben
Frame (`menu_open`, `card_tap`, `blocked`, …) löscht ihn, bevor er an der Reihe
ist. Die Regel steht in `AudioCueBoard._play()` und braucht kein Wissen darüber,
was ein einzelner Knopf tut.

Dazu zwei sehr leise Neuzugänge, damit auch der Tipp ins Leere etwas ergibt:
`ui_blip` (leere Zelle, `BuildController.empty_cell_tapped`) und `ui_deselect`.
Der Toast meldet sich über ein neues `notice_shown` – **nur** die leise Sorte;
ein Staatslevel oder ein Erfolg hat längst seinen großen Klang.

### Jeder Gebäudetyp hat seine Stimme (HT-206)

`BuildingData.sound_id` ist **Daten, kein Code**. Aus der einen Kennung folgen
zwei Klänge:

| Kennung | Stimme (`building_*`) | Welt-Schleife (`loop_*`) |
|---|---|---|
| `house` | häusliches Klopfen, warm | Wohnhaus |
| `office` | Tastatur und ein Telefonklick | Tastaturen |
| `school` | Pausenhof, zwei Rufe | Pausenhof |
| `factory` | Maschinentakt und Zischen | Maschinen |
| `hospital` | gedämpftes Piepen | gedämpftes Piepen |
| `town_hall` | Papier und Stimmen | Stimmen und Papier |
| `park` | Blätter und ein Vogel | Park |
| `library` | Seitenblättern | stiller Raum |
| `exchange` | Ticker und Gemurmel | Börse |

Eine leere Kennung ist ausdrücklich erlaubt und gibt `building_default` – **ohne
Warnung**: ein neues Gebäude soll spielbar sein, bevor jemand einen Klang dafür
erfunden hat.

Genau **ein** Klang je Auswahl, weil `selection_changed` der einzige Weg ist, auf
dem eine Auswahl zustande kommt (Tipp in der Welt wie Kontextmenü gehen durch
`select_building_at`). Die Sperrzeit gegen das Stakkato beim schnellen
Hin- und Herklicken steht als `retrigger_seconds` in der `.tres` – sie ist eine
Eigenschaft des Klangs, keine des Ereignisses. Eine höhere Ausbaustufe klingt
**tiefer** (`VOICE_TOP_SEMITONES = -2.5`): „größer" klingt voller, nicht
piepsiger. Ein Gebäude im Bau schweigt – dort läuft die Baustelle.

### Das Klangbett (HT-207)

Ein zweiter Stapel neben der Musik, auf einem eigenen Bus `Ambience` mit eigenem
Regler. Drei Schichten, gemischt nach der Einwohnerzahl
(`AudioDirector.layers_for_population`, rein und statisch – dieselbe Bauart wie
`layers_for_level`):

| Schicht | ab Einwohnern | im Pause-Menü | Länge |
|---|---|---|---|
| `wind` | 0 | bleibt | 23 s |
| `birds` | 0 | bleibt | 29 s |
| `city` | 60 | geht | 19 s |

**Die Längen sind absichtlich verschieden und teilerfremd.** Gleich lange
Schichten wiederholen sich gemeinsam und werden dadurch als Schleife erkennbar;
so treffen sich Wind und Vögel erst nach elf Minuten wieder. Die Vogelrufe
stehen im Rezept an unregelmäßigen Zeitpunkten (`delay` je Schicht) statt im
festen Takt.

Im Pause-Menü bleibt die Natur und wird um `AMBIENCE_MENU_DUCK_DB = -9` leiser –
das Ticket verlangt „verstummt nicht komplett". Und: **bei ganz
heruntergeregeltem Regler laufen keine Streams weiter.** Ein gemuteter Bus wäre
nicht zu hören, würde aber weiter gemischt; auf dem Handy ist genau das der
Unterschied, den man in der Laufzeit merkt.

### Räumliche Gebäude-Geräusche (HT-208)

Der Direktor kennt **kein** `Building`: er bekommt über `register_world_loop()`
einen Knoten und eine Schleifen-id. Damit bleibt die Abhängigkeit in der
Richtung, in der sie im ganzen Projekt läuft – die Welt meldet sich beim Kern an.

**Wo steht der Zuhörer?** Nicht bei der Kamera. Die sitzt auf einem Ausleger von
acht bis knapp dreißig Einheiten über dem Staat; gemessen an ihr wäre jedes
Gebäude immer weit weg, und eine Hörweite von wenigen Zellen ließe sich gar nicht
ausdrücken. Gehört wird deshalb vom **Rig-Ursprung** – dem Punkt auf dem Boden,
auf den die Kamera schaut. Der `CameraRig` hängt dort einen `AudioListener3D` auf
und meldet Position und Zoom-Anteil je Frame.

Die Regeln:

- **Hartes Budget** `WORLD_LOOP_BUDGET = 6`. Wird es überschritten, gewinnen die
  nächstgelegenen – wer weiter weg ist, wäre ohnehin kaum zu hören.
- **Herausgezoomt verstummt alles** (`WORLD_LOOP_ZOOM_LIMIT = 0.55` des
  Zoom-Bereichs). Dann sieht man den Staat und nicht mehr das Viertel; fünfzig
  Gebäude gleichzeitig wären keine Landschaft, sondern Rauschen. Das Klangbett
  bleibt.
- **Gleiche Klänge dämpfen sich** (`WORLD_LOOP_CROWD_DB = -2.5` je weiterem) und
  starten versetzt (`loop_offset`, goldener Schnitt als Schrittweite –
  deterministisch, damit derselbe Staat zweimal gleich klingt). Zehn Fabriken
  nebeneinander bleiben ein Viertel und werden keine Wand.
- **Die Auswahl läuft im Takt** von `WORLD_LOOP_INTERVAL = 0.5 s`, nicht je
  Frame; Ein- und Ausblenden über `WORLD_LOOP_FADE_SECONDS = 0.8`, sonst wäre
  jeder Kameraschwenk eine Folge von Schaltgeräuschen.
- **Abschaltbar** über `KEY_WORLD_SOUNDS` – der Schalter, den jemand mit einem
  schwachen Gerät als Erstes umlegen soll.

Eine Schleife ist Sekunden lang; sie in dem Frame zu rechnen, in dem ein Gebäude
in Hörweite kommt, wäre ein Ruckler genau beim Kameraschwenk. `request_loop()`
liefert deshalb beim ersten Verlangen `null` und stößt einen Arbeitsfaden an –
beim nächsten Takt liegt der Stream da.

### Die Mischung (HT-209)

`AudioDirector.MIX_ORDER` ist die Aussage, `SettingsStore.defaults()` die
Umsetzung, `Tests/AudioCoverageTest.gd` die Prüfung:

```
SFX      0.90   Welt-Klänge – am lautesten: sie antworten auf eine Handlung
UI       0.55   Oberfläche  – deutlich darunter: begleitet nur das Tippen
Musik    0.50   läuft dauernd
Ambience 0.40   am leisesten: darf nie eine Handlung überdecken
```

Alles, was dauernd läuft, steht unter dem, was auf eine Handlung antwortet.

### Startzeit des Hintergrunds

Gemessen (Desktop, ohne erzeugte Dateien): das Klangbett steht nach rund fünf
Sekunden, die Musik einige Sekunden später. Beide entstehen auf Arbeitsfäden –
die Bildrate ist davon nicht berührt, es dauert nur, bis sie einsetzen. Das
Klangbett wird **zuerst** angestoßen: eine Landschaft ohne Musik ist eine
Landschaft, Musik über einer stummen Fläche ist ein Menü.

Wer die Wartezeit ganz loswerden will, lässt `Tools/GenerateAudio.gd` laufen –
mit vorhandenen Dateien entfällt jede Synthese.

### Was der Deckungs-Test prüft (HT-209)

`Tests/AudioCoverageTest.gd` hält den Anspruch des Epics fest, damit er nicht
beim nächsten Feature still verfällt:

1. **Deckung** – jede Kennung aus den vier Tafeln in `AudioCues` hat eine
   Definition und eine Beschreibung.
2. **Keine Waisen** – jede Definition unter `Data/Audio/` wird von einer Kennung
   benutzt. Eine Datei, die niemand mehr auslöst, findet man ohne diese Prüfung
   nie wieder.
3. **Gebäude** – jeder Typ hat eine Stimme; jede vergebene Kennung hat auch eine
   Welt-Schleife.
4. **Schleifen** – nahtlos (Sprung am Stoß unter 2 %) und mit ausdrücklicher
   Länge.
5. **Klangbett** – wächst mit der Einwohnerzahl, Menü ist eine echte Teilmenge,
   keine zwei Schichten sind gleich lang.
6. **Welt-Schleifen** – Budget, Zoom-Grenze, Dämpfung, Versatz, Entfernung auf
   dem Boden.
7. **Momente, Stufen, Mischung, Stille, Dichte** – die reinen Regeln.
8. **Das Protokoll der Kern-Schleife** wird ausgeschrieben: zu jeder Station
   steht da, welcher Klang kommt. Ob es *gut* klingt, entscheidet weiterhin ein
   Durchgang mit Kopfhörern – aber niemand muss dabei raten, was er hätte hören
   sollen.

## Spielstand & Pause (HT-E20)

Escape hält das Spiel an und zeigt ein Menü mit **Weiter**,
**Einstellungen** (HT-153/HT-177/HT-180: seit Epic HT-E44 eine eigene Ansicht,
seit HT-E50 mit fünf Lautstärke-Reglern – Gesamt, Musik, Effekte, Oberfläche,
Umgebung – und den Schaltern „Direkt bauen", „Reduzierte Bewegung", „Vibration"
und „Gebäude-Geräusche" – neun Bedienelemente hätten die Hauptansicht gesprengt,
in der die eine wichtige Aktion „Weiter" heißt),
**Jetzt speichern**, **Speichern & Beenden**, **Staat neu gründen** samt
**Verfassung & Perks** (HT-124, siehe Epic HT-E31) und **Neues Spiel**. Der
Spielstand liegt als lesbares
JSON, wird in festem Takt automatisch geschrieben und beim nächsten Start
automatisch geladen – das Spiel läuft dann echt weiter.

Drei getrennte Ablagen unter `user://`, weil sie verschiedenen Dingen gehören:
`savegame.json` beschreibt **den Staat** und wird von „Neues Spiel" gelöscht,
`settings.json` **den Spieler** (HT-153) und `meta.json` seinen
**staats­übergreifenden Fortschritt** (HT-121: Verfassungspunkte, Perks,
Streak). Alle drei werden nach demselben Muster atomar geschrieben.

- **`SaveManager`** (Autoload, `Scripts/Core/SaveManager.gd`,
  `class_name SaveLedger`) – Serialisierung, kennt die Szene nicht.
  - Ablage: `user://savegame.json` (bewusst kein Binärformat – Werte lassen sich
    zur Not von Hand nachschauen). `SAVE_VERSION` als Migrations-Anker.
  - **Atomares Schreiben:** erst vollständig nach `user://savegame.json.tmp`, dann
    per `DirAccess.rename` an die eigentliche Stelle. Ein Absturz mitten im
    Speichern trifft nur die Zwischendatei, der letzte gültige Stand bleibt heil.
  - Gespeichert: die nicht abgeleiteten `GameState`-Werte (Geld, Bevölkerung,
    Zufriedenheit, Wissen, Staatslevel, Steuersatz), jedes Gebäude (Typ-id,
    Ursprungszelle, Ausbaustufe), die gekauften Skill-ids, die
    Leaderboard-Bestwerte, seit HT-92 `saved_at_unix` (Speicherzeitpunkt in
    UTC, Grundlage des Offline-Fortschritts), seit HT-142 die laufenden
    Forschungsprojekte (id → Fertigstellungs-Zeitpunkt), seit HT-145 die
    freigeschalteten Erfolge, seit HT-193 die **entdeckten Gebäudetypen**
    (`discovered`, jeder Typ der in diesem Staat schon einmal gebaut wurde) und
    seit HT-126 die **laufenden Aufträge** (`missions`: Datum, gezogene Aufträge,
    Haltedauern, erfüllt/abgeholt – siehe Epic HT-E32).
    Alles Abgeleitete
    (Einkommensrate, Kapazitäten, Wohnraum …) leiten die Fach-Manager nach dem
    Laden über `GridManager.cell_changed` von selbst wieder ab. Dazu gehört seit
    Epic HT-E29 auch die **Größe des Staatsgebiets**: sie hängt an der
    Rathaus-Stufe und steht deshalb nicht im Spielstand – nur die Reihenfolge
    ist wichtig (erst die Fläche, dann die Gebäude darauf, HT-116).
  - `SAVE_VERSION = 2` seit Epic HT-E29: das Grid ist gewachsen, und weil es um
    den Ursprung zentriert ist, rückt `migrate_building_cells()` die Gebäude
    älterer Spielstände um die halbe Differenz nach innen.
  - API: `has_save()`, `save_game()`, `load_game()`, `new_game()`,
    `delete_save()`, `register_world(world)`.
  - **Auto-Save:** `_ready()` startet einen `Timer`
    (`AUTOSAVE_INTERVAL_SECONDS`, Standard 60 s); zusätzlich speichert
    `_notification()` bei `NOTIFICATION_WM_CLOSE_REQUEST` (Fenster zu),
    `NOTIFICATION_APPLICATION_PAUSED` (Mobile-Hintergrund) und
    `NOTIFICATION_WM_GO_BACK_REQUEST` (Android-Zurück). `process_mode = ALWAYS`,
    damit der Takt im Pause-Menü weiterläuft. Ein `_loading`-Flag verhindert, dass
    Auto-Save oder Beenden-Signal mitten im Laden/Neustart schreiben; ohne
    registrierte Welt (`_world == null`) passiert ohnehin nichts.
  - Lade-Reihenfolge: erst die Erfolge (`_apply_achievements`, HT-145), dann die
    Ressourcen (`_apply_game_state`), dann die Skills (`_apply_skills`), dann der
    Gebäude-Aufbau, danach `state_level` **und** `population` hart gesetzt,
    zuletzt der Offline-Fortschritt (HT-E25).
    - Erfolge zuerst: der `AchievementManager` prüft bei jeder Ressourcen-
      Änderung nach. Stünde die Wiederherstellung später, würde ein längst
      freigeschalteter Erfolg beim Laden in einem frischen Prozess erneut
      auslösen und seine Belohnung ein zweites Mal buchen.
    - `state_level`: der Aufbau kann es über die Rathaus-Stufe nur anheben, ein
      erreichtes Level bleibt aber erhalten (HT-51).
    - `population`: der Wiederaufbau leert das Grid einmal komplett, die
      Wohnkapazität fällt dabei auf 0 – und der PopulationManager hält die
      Invariante `population <= housing_capacity`, quartiert die eben geladenen
      Einwohner also aus. Nach dem Aufbau steht der Wohnraum wieder, darum wird
      der gespeicherte Stand ein zweites Mal gesetzt.
    - `_apply_discovered()` erst **nach** dem Gebäude-Aufbau (HT-193): ein
      Spielstand ohne das Feld leitet den Zustand aus den bereits stehenden
      Gebäuden ab – wer ein Haus gebaut hat, bekommt durch das Update keine
      Silhouette zurück –, und die stehen erst dann.
    - Offline-Ertrag ganz am Ende, weil er die frisch abgeleiteten Raten braucht.
  - **`new_game()`** (HT-80) – setzt auch die entdeckten Gebäudetypen zurück
    (über `reset_state()`), die **Einstellungen** aber ausdrücklich nicht:
    `delete_save()` + `GameState.reset_state()` +
    `_apply_skills([])` (Multiplikatoren zurück auf 1.0) +
    `_apply_wonders({})` + `_apply_missions({})` (der Auftrags-Fortschritt gehört
    dem aufgegebenen Staat; die Auswahl des Tages bleibt, sie hängt am Datum) +
    `BuildController.reset_to_new_game()`. Danach ist der Zustand identisch zu
    einem echten Erststart ohne Spielstand.
    Zum Schluss `MetaLedger.apply_start_bonuses()`: die Startboni der gekauften
    Meta-Perks (HT-123) gehören zu einem frischen Staat, und sie werden **nach**
    dem Reset gebucht, weil `reset_state()` das Geld sonst wieder auf den
    Startwert zöge. Der Meta-Fortschritt selbst (`user://meta.json`) wird nicht
    angefasst – er überlebt die Neugründung, die ihn erzeugt hat.
  - Reine, seiteneffektfreie Helfer (in `SaveManagerTest`): `build_payload`,
    `encode_payload` / `decode_payload` (JSON, verträgt kaputte Eingaben),
    `building_entry`, `entry_origin`.
- **`BuildController`** – meldet sich über `register_world(self)` an. Im `_ready`:
  gibt es einen Spielstand, ruft es `SaveManager.load_game()`, sonst
  `_place_initial_town_hall()`. Neue Methoden für den SaveManager:
  - `capture_buildings()` – serialisierbare Liste aller Gebäude
    (`_origin_cell_of()` liefert die kleinste belegte Zelle).
  - `rebuild_from_save(entries)` – über `_clear_all_buildings()` (räumt
    Auswahl/Platzier-Modus und alle Gebäude ab, `reset_grid`) und baut sie neu
    auf; Rathaus als 2×2 (`_footprint_for`), Level vor dem `add_child` gesetzt.
  - `reset_to_new_game()` – `_clear_all_buildings()` + `_place_initial_town_hall()`.
- **`SkillManager.restore_purchased(ids)`** – setzt die gekauften Skills ohne
  Ressourcenabzug/Voraussetzungsprüfung und baut `_effect_totals` samt der
  Ziel-Multiplikatoren komplett neu auf (kein Doppeln bei erneutem Laden). Eine
  leere Liste setzt alles auf „nichts gekauft, Multiplikatoren 1.0".
- **`PauseMenu`** (Autoload, `Scenes/UI/PauseMenu.tscn` +
  `Scripts/UI/PauseMenu.gd`, `class_name PauseMenuUI`, `extends CanvasLayer`) –
  Vollbild-Overlay, code-gebaut aus `UiBuild`/`UiTokens` (Style-Guide gilt
  automatisch). `process_mode = ALWAYS`, damit Escape und die Buttons im
  pausierten Baum weiter reagieren. `open()` setzt `get_tree().paused = true`,
  `resume()` hebt beides auf. Escape auf ein offenes Skill-Tree hat Vorrang.
  Ebene 80 (über Skill-Tree, unter Toasts).
  - Aktionen: **Weiter** (`resume`), **Jetzt speichern** (`SaveManager.save_game()`,
    Menü bleibt offen, Toast als Rückmeldung), **Speichern & Beenden**
    (`save_game()` + `get_tree().quit()`), **Neues Spiel** (`danger_button`).
  - **Neues Spiel** ist zweistufig: der erste Klick zeigt in derselben Fläche
    einen Warnhinweis mit **Abbrechen** / **Spielstand löschen & neu starten**;
    erst dieser zweite Klick ruft `SaveManager.new_game()`. Escape wirkt in der
    Bestätigung wie „Abbrechen".
  - **Staat neu gründen** (HT-124) geht denselben zweistufigen Weg, zeigt aber
    zusätzlich den Punkte-Gewinn und den Stand danach; ausgeführt wird
    `MetaLedger.found_new_state()`. Darüber steht der aktuelle Punktestand, und
    daneben führt **Verfassung & Perks** ins `MetaPerkPanel` – siehe Epic
    HT-E31.
- **`project.godot`** – Autoloads `SaveManager`, `PauseMenu`, `MetaManager`,
  `MissionManager`, `MetaPerkPanel`.

Tests: `SaveManagerTest` (reine Serialisierung, dazu Formatversion und
Zell-Migration aus Epic HT-E29) und `SaveRoundTripTest`
(speichern → Zustand verändern → laden gegen die echte `World.tscn`: Grid,
Gebäude-Level, Ressourcen, Einkommensrate, gekaufte Skills und das mit dem
Rathaus gewachsene Staatsgebiet; dazu der Neustart –
inklusive der Zusagen aus Epic HT-E31/HT-E32: die Verfassungspunkte überleben
„Neues Spiel", der Auftrags-Fortschritt fängt von vorne an, und eine
Neugründung schreibt genau den vorher gezeigten Gewinn genau einmal gut).
`SaveRoundTripTest` sichert den Meta-Fortschritt des Spielers zu Beginn und legt
ihn am Ende zurück – ein Testlauf darf keinen echten Fortschritt kosten.

Kein Balancing-Anspruch – reines Infrastruktur-Feature.

### Offline-Fortschritt & Rückkehr-Bericht (Epic HT-E25)

Das Spiel läuft über zeitbasierte Ticks und speichert automatisch – also lässt
sich der Fortschritt für die Zeit nachrechnen, in der es geschlossen war. Ziel
ist ein Wiederkehr-Anreiz, **ohne** dass eine Pause bestraft wird: wer
zurückkommt, findet Fortschritt vor, wer durchspielt, bleibt trotzdem im Vorteil
(Wirkungsgrad < 1).

Bewusst **keine Simulation**: Events, Level-Aufstiege und Skill-Käufe werden
nicht nachgeholt, nur die drei laufenden Raten hochgerechnet.

- **`OfflineProgress`** (`Scripts/Core/OfflineProgress.gd`, `extends RefCounted`,
  kein Autoload) – Balancing **und** reine Rechnung an einer Stelle (HT-95,
  Muster wie `UiFormat`). Die drei Werte lassen sich anpassen, ohne dass
  irgendeine Logik mitgeändert werden muss:
  - **`OFFLINE_SECONDS_CAP`** (8 h) – Obergrenze der angerechneten Abwesenheit.
    Eine Woche Pause soll keinen Staat verschenken, eine Nacht soll sich lohnen.
    Wirkt zugleich als Schutz gegen eine grob verstellte Systemuhr.
  - **`OFFLINE_EFFICIENCY`** (0.5) – der Staat läuft ohne Aufsicht mit halber
    Kraft weiter.
  - **`OFFLINE_REPORT_MIN_SECONDS`** (60 s) – erst ab hier erscheint der
    Bericht. Darunter bleibt der Start still, der Ertrag wird trotzdem gebucht.
  - Reine Helfer (in `SaveManagerTest` getestet): `offline_seconds(saved_at, now,
    cap)` (kein Zeitstempel → 0, zurückgestellte Uhr → 0, über dem Cap →
    geklemmt), `offline_gain(rate_per_minute, seconds, efficiency)` (nie
    negativ), `should_report(seconds, money, population, knowledge)`.
- **`SaveManager`** (HT-92/HT-93):
  - `saved_at_unix` im Spielstand, bei jedem Speichern aus
    `Time.get_unix_time_from_system()`. `payload_saved_at(payload)` liest ihn
    verträglich (Zahl, Text oder gar nicht → 0), darum bleibt ein Spielstand von
    **vor** HT-92 lesbar und liefert einfach 0 Sekunden Abwesenheit –
    `SAVE_VERSION` musste nicht hoch.
  - `get_last_offline_seconds()` und `get_last_offline_report()` (Kopie von
    `{seconds, money, population, knowledge}`). Beide sind nach `new_game()`
    wieder leer.
  - `_apply_offline_progress(seconds)` bucht den Ertrag **über die reguläre API**
    der Fach-Manager, damit alle bestehenden Invarianten gelten:
    `EconomyManager.earn()`, `ProgressionManager.earn_knowledge()` und
    `PopulationManager.apply_offline_growth()`.
- **`PopulationManager.apply_offline_growth(seconds, efficiency)`** – holt den
  Zuzug in einem Schritt nach und liefert die dazugekommenen Einwohner. Nutzt
  dieselbe Rate und denselben `grow_toward()`-Helfer wie der Tick, nur mit
  `seconds` statt dem Tick-Intervall. Dadurch gelten automatisch **alle**
  Modulatoren (Steuer HT-E8, Zufriedenheit HT-E9, Wissen HT-89) und der Zuzug
  stoppt exakt an der Wohnkapazität – kein Überlauf.
- **`PopulationManager._sync_exact_population()`** – zieht den intern gehaltenen
  `_population_exact` an einen von außen gesetzten Stand nach (Spielstand laden,
  Debug-Werkzeug). Eigene Schreibvorgänge setzen immer genau
  `floori(_population_exact)`; weicht der Stand davon ab, kam er von außen. Ohne
  diesen Abgleich rechnete der Zuzug vom internen Altstand weiter und machte die
  geladene Bevölkerung beim nächsten Schritt wieder kaputt.
- **`OfflineReport`** (`Scenes/UI/OfflineReport.tscn` +
  `Scripts/UI/OfflineReport.gd`, `class_name OfflineReportPanel`, HT-94) – Modal
  im Stil von Steuer- und Leaderboard-Panel, code-gebaut aus `UiBuild`/`UiTokens`:
  Titel „Während du weg warst", die Dauer als Wert rechts und eine `stat_row` je
  Ressource (`UiFormat.compact_signed`, Positiv-Farbe). Ebene **30** – über HUD
  und Panels (10/11), unter Skill-Tree (50), Pause-Menü (80) und Toasts (100):
  eine Startmeldung darf sich nicht über eine bewusst geöffnete Fläche legen.
  - `maybe_show(report)` prüft die Schwelle selbst (`should_report`) und meldet
    zurück, ob es aufgegangen ist – der Aufrufer muss das Balancing nicht kennen.
  - Schließt über **Weiter** (`primary_button` in `TOUCH_MIN`-Höhe), einen Tipp
    auf die abdunkelnde Fläche oder **Escape** (`set_input_as_handled()`, damit
    derselbe Druck nicht zusätzlich das Pause-Menü aufmacht).
- **`GameUi.show_offline_report()`** – fragt den `SaveManager` und übergibt dem
  Modal. Der Aufruf ist in `_ready()` per `call_deferred()` aufgeschoben, weil der
  `BuildController` den Spielstand in seinem **eigenen** `_ready()` lädt und die
  Knoten-Reihenfolge das sonst entscheiden würde.
- **`UiFormat.duration(seconds)`** – grobe Dauer: „45 s", „12 min", „3 h 12 min",
  „2 d 5 h". Die kleinste Einheit fällt weg, sobald eine größere da ist.

Tests: `OfflineProgressTest` fährt die echte `World.tscn` samt Autoloads, baut
einen kleinen Staat, speichert, **datiert den Spielstand von Hand zurück** und
lädt ihn wieder – nur so lässt sich eine Abwesenheit prüfen, ohne im Test
wirklich zu warten. Geprüft werden die erkannte Zeit, der Ertrag je Ressource,
der Stopp an der Wohnkapazität, die Kette bis ins Modal und die Deckelung eines
100 Tage alten Spielstands. Die Schwellenlogik und das Öffnen/Schließen des
Modals deckt zusätzlich `GameUiTest` ab.

Verifikationsscreenshot: `Docs/Screenshots/HT-94/offline_report_1280x720.png`
(echter Spielstart mit einem um 3 h 12 min zurückdatierten Spielstand).

## Kanten & Bugs: unfertige Stellen (Epic HT-E46)

Einzeln kleine Dinge, zusammen der Unterschied zwischen „Prototyp" und „Spiel":
ein Bau-Versuch, der wortlos abprallt; Altlasten, die beim Lesen des Projekts
jedes Mal Fragen aufwerfen; und ein Startbalancing, das laut eigener Doku aus
Platzhaltern bestand – und in der Messung auch so lief.

### Der Grund steht an der Zelle (HT-186)

`get_placement_status()` liefert den Grund, seit HT-151 trägt ihn die Vorschau
als Farbe und seit HT-65 die Platzier-Leiste als Satz. Die Leiste steht aber
unten links, und der Blick des Spielers ist in diesem Moment in der Bildmitte –
auf der Zelle, die er gerade angetippt hat. Ergebnis: Es passiert scheinbar
nichts.

- **`BuildController.placement_rejected(world_position, status, detail)`** – neues
  Signal neben `action_blocked`. Der Unterschied ist der Ort: `action_blocked`
  sagt „das ging nicht" und trägt den Klang, `placement_rejected` sagt zusätzlich
  **wo** und **wie viel fehlt**.
  - `detail` trägt nur Zahlen und Namen, nie Sätze (`rejection_detail()`):
    `blocker` (Name des Gebäudes im Weg), `level`, `unlock_text`, `missing`
    (Fehlbetrag an Geld bzw. Staatskapazität), `builders`, `building`.
  - Ausgelöst wird es auf **beiden** Wegen: vom Tipp auf eine gesperrte Zelle
    (auch im Schnellbau, wo es vorher gar keine Rückmeldung gab) und vom
    Bestätigen-Schritt (`_notify_placement_blocked`).
  - `WORLD_TEXT_LIFT` (1,6) ist die Höhe, in der Text an einer Zelle steht –
    dieselbe wie für die Synergie-Zahl (HT-148). Über der Zelle statt auf ihr:
    der Hinweis verdeckt nie das Feld, um das es geht.
- **Höchstens ein Hinweis.** Zwei Sperren greifen ineinander:
  - `REJECT_REPEAT_SECONDS` (0,8 s) im Controller – derselbe Grund auf derselben
    Zelle gilt so lange als beantwortet. Die Frist liegt unter der Standzeit des
    Hinweises; nach dem Verblassen wird wieder geantwortet.
  - Das **Fach** in der Text-Schicht (`FloatingTextLayer.show_at_world(..., slot)`):
    ein neuer Floater mit demselben, nicht leeren Fach löst den vorigen ab. Ohne
    Fach stapeln sich Floater weiter wie bisher – zwei Synergie-Zahlen an zwei
    Zellen sind ja zwei Aussagen und nicht dieselbe zweimal.
- **`Building.flash_blocked()`** – das Gebäude im Weg leuchtet kurz auf (0,45 s).
  Gearbeitet wird über `material_overlay` und nicht über die Materialien des
  Modells: ein importiertes GLB bringt seine eigenen mit, oft mehrere und oft
  geteilt, und ein abgebrochener Effekt hinterließe darauf dauerhafte Spuren. Ein
  Overlay legt sich nur darüber und lässt sich rückstandsfrei abnehmen.
  „Reduzierte Bewegung" betrifft den Effekt nicht – er bewegt nichts, er blendet.
- **`GameUi.rejection_text(status, detail)`** – die Formulierung, statisch und
  ohne Szenenbaum prüfbar (Muster wie `PlacementBar.synergy_text`). Die Farbe
  kommt aus `PlacementGhost.color_for_status()`: Vorschau, Leiste und Hinweis
  sagen damit garantiert dasselbe.

  | Zustand | Hinweis an der Zelle |
  | --- | --- |
  | `occupied` | „Belegt: Haus" – plus das Aufleuchten des Gebäudes |
  | `locked_land` | „Hier endet der Staat – Rathaus ausbauen" |
  | `locked` | „Erst ab Staatslevel 3" bzw. „Noch gesperrt: …" (Großprojekt) |
  | `built` | „Großer Park steht schon" |
  | `no_money` | „Es fehlen 250 Geld" |
  | `no_capacity` | „Es fehlen 7 Staatskapazität" |
  | `no_builder` | „Alle 3 Bauarbeiter sind beschäftigt" |

- **Der Toast bleibt nur für den Fall ohne Zelle.** „Zuerst ein freies Feld
  antippen" hat keinen Ort, an dem es stehen könnte. Genau eine der beiden
  Antworten kommt – zwei Formulierungen desselben Neins wären eine zu viel.
- **Klang:** der Tipp auf eine gesperrte Zelle meldet bewusst **kein**
  `action_blocked`. Er hat den Bau nie ausgelöst; ein Fehlklang bei jedem Suchen
  wäre eine Strafe fürs Ausprobieren. Der Bestätigen-Schritt klingt weiter.

### Projekt-Hygiene (HT-187)

- `Scripts/Econemy` (Schreibfehler) und `Scripts/Save` gibt es nicht mehr – der
  `SaveManager` liegt in `Scripts/Core`, die Wirtschaft in `Scripts/Economy`.
- `citybuildkarte2.glb` und `citybuildkarte3.glb` lagen unreferenziert in
  `Scenes/Buildings/`. Sie sind keine Gebäude, sondern genau die beiden
  Plattformen, die den Ausbaustufen des Staatsgebiets fehlten: sie liegen jetzt
  in `Scenes/World/` neben `citybuildkarte.glb` und sind in `Stage2.tres` /
  `Stage3.tres` als `map_scene` eingetragen (siehe „Bauland-Expansion").
- `hauslvl1-1.glb` war ein zweites, ungenutztes Modell für die Haus-Stufe 1 –
  ein Modell-Varianten-System gibt es nicht (die Standort-Vielfalt aus HT-159
  streut Drehung, Größe und Versatz, nicht das Modell). Entfernt; die
  Git-Historie hält es fest.
- Die sechs `.gitkeep` in `Assets/`, `Data/Buildings/`, `Data/Levels/`,
  `Data/Skills/`, `Scenes/` und `Scripts/` standen in längst gefüllten Ordnern.
- Der **Platzhalter-Würfel** ist weiterhin nur Notfall-Darstellung im Code:
  `BuildingRegistryTest._test_models_complete` schlägt fehl, sobald ein
  Gebäudetyp für irgendeine Stufe kein Modell auflöst. Wo ein Modell fehlt,
  steht das einer vorigen Stufe – Rathaus 7–10 und Büro 5–6; beides ist in der
  `.tres` als Kommentar vermerkt, statt stillschweigend dazustehen.
- Kein `.uid` und kein `.import` ohne zugehörige Datei, und keine Quelldatei
  ohne `.import` (geprüft über den ganzen Baum).

### Balancing der sechs Startgebäude (HT-188)

Bis hierher stand in dieser Doku zu den Gebäudewerten „grobe Platzhalter". Wie
grob, zeigt eine Nachrechnung der Formeln aus `EconomyManager`,
`PopulationManager` und `ProgressionManager` für einen vernünftig spielenden
Anfänger:

| Messwert | vorher | nachher |
| --- | --- | --- |
| 2. Gebäude | 0:30 | 0:30 |
| 5. Gebäude | 1:00 | 1:00 |
| 10. Gebäude | 13:38 | **5:31** |
| 15. Gebäude | nie | **7:42** |
| 20. Gebäude | nie | **10:51** |
| Staatslevel 2 | nie | **4:19** |
| Staatslevel 3 | nie | **10:38** |
| längste Wartezeit ohne mögliche Handlung (erste 10 min) | 130 s | **27 s** |

„Nie" heißt hier: in 25 gerechneten Minuten nicht erreicht. Die ersten anderthalb
Minuten waren ein Kaufrausch, danach stand der Staat still.

**Die Zielkurve.** In den ersten zehn Minuten soll nicht das Geld die Bremse
sein, sondern die Bauarbeiter. Bauen muss sich sofort lohnen, aber es darf nicht
alles auf einmal gehen – und Warten ohne mögliche Handlung ist der schnellste
Weg, jemanden zu verlieren. Daraus folgen die Zielzeiten oben und die Regel:
**der Preis des billigsten Gebäudes darf nie länger als eine Bauzeit (30 s)
außer Reichweite liegen.**

**Warum es vorher nicht lief.** Zwei Ursachen, beide strukturell:

1. **Die Bevölkerung verdiente nichts.** Die Steuer war `Einwohner ×
   Steuersatz`, bei 10 % also 0,1 Geld je Einwohner und Minute. Ein Haus zahlte
   sich damit nie zurück; die Bevölkerung – laut Game-DNA *der* Motor der
   Wirtschaft – war wirtschaftlich eine Randnotiz.
2. **Das Geld-Minimum als Aufstiegsbedingung.** Staatslevel 2 verlangte 400 Geld
   auf der Hand, Level 3 sogar 1200. Das bestraft genau das Verhalten, das das
   Spiel verlangt: wer baut, hat kein Geld auf der Hand. In der Rechnung wurde
   Level 2 dadurch **überhaupt nicht** erreicht.

**Was geändert wurde.**

- **Steuern hängen an der Beschäftigung** (`EconomyManager`, siehe
  „Steuersystem"): ein Einwohner mit Arbeit erwirtschaftet `CITIZEN_OUTPUT` = 30
  pro Minute, der Steuersatz ist der Anteil des Staates. Bei den
  voreingestellten 10 % sind das 3 pro beschäftigtem Einwohner und Minute.
  - `employment_ratio(workforce, jobs)` ist das Gegenstück zu
    `job_coverage_ratio(workforce, jobs)`. Nur Häuser → viele Arbeitskräfte,
    kaum Stellen → kaum Steuern. Nur Betriebe → viele Stellen, kaum
    Arbeitskräfte → kaum Gebäude-Einkommen. Beide Kurven stehen genau dann auf
    1.0, wenn Stellen und Arbeitskräfte sich decken. Das ist die Entscheidung,
    die das Spiel stellen will – und der Grund, warum abwechselnd gebaut wird.
- **Die Aufstiegsbedingungen kommen ohne Geld aus.** `min_money` ist in
  `Level2.tres` und `Level3.tres` auf 0; gefragt ist, was bleibt: Einwohner,
  Gebäude, Wissen.
- **Die sechs Startgebäude, Stufe 1** (Vollbesetzung unterstellt; „Ertrag/min"
  ist Gebäude-Einkommen plus die Steuer der Einwohner, die das Gebäude
  ermöglicht):

  | Gebäude | ab Level | Kosten | Ausbau 1→2 | Einkommen/min | Jobs | Wohnraum | Zufriedenheit | Wissen/min | Kapazität | Ertrag/min | Amortisation |
  | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | Haus | 1 | 80 | 120 | – | – | 8 | +1 | – | 3 | 24 | 3:20 |
  | Büro | 1 | 180 | 270 | 24 | 6 | – | – | – | 5 | 42 | 4:17 |
  | Schule | 2 | 240 | 360 | – | 3 | – | +5 | 6 | 6 | 9 | – |
  | Fabrik | 2 | 320 | 480 | 55 | 14 | – | −6 | – | 12 | 97 | 3:18 |
  | Krankenhaus | 3 | 300 | 450 | – | 4 | – | +10 | – | 8 | 12 | – |
  | Rathaus | – | (steht) | 750 | – | 5 | – | +2 | – | liefert 100 | – | – |

- **Eine Regel statt sechs Meinungen:** die erste Ausbaustufe kostet
  `1,5 × Baukosten`. Schule, Fabrik und Rathaus erfüllten sie schon; Haus
  (200 → 120), Büro (280 → 270) und Krankenhaus (420 → 450) sind nachgezogen.
- **Einkommen und Wissen skalieren wie bisher** mit `+50 %` der Stufe-1-Werte je
  Ausbaustufe – nur von der neuen Grundlage aus: Büro 24/36/48/60/72/84, Fabrik
  55/83/110/138/165/193, Schule 6/9/12/15/18/21 Wissen.
- **Startgeld bleibt bei 1000.** Es reicht für die erste Runde aller drei
  Bauarbeiter plus die zweite – genau der Anschub, nach dem die Steuerkraft der
  ersten Einwohner übernimmt.

**Jedes Gebäude hat ein Fenster.** Kein Bau ist zu jedem Zeitpunkt die richtige
Antwort:

- **Haus** – wenn der Wohnraum voll ist. Der Zuzug stoppt hart an der Kapazität;
  ohne neue Häuser wächst gar nichts mehr. Bestes Verhältnis von Ertrag zu Geld,
  aber nur, solange es Arbeit für die Neuen gibt.
- **Büro** – wenn Arbeitskräfte ohne Stelle dastehen und die Staatskapazität
  knapp ist: 6 Stellen für 5 Kapazität ist der beste Wert im Spiel, und das Büro
  kostet keine Zufriedenheit.
- **Fabrik** – ab Staatslevel 2 der stärkste Ertrag je Geld, aber 12 Kapazität
  und **−6 Zufriedenheit**. Zwei Fabriken fressen den Bonus aus zwei Schulen
  auf; wer nur Fabriken baut, drückt die Zufriedenheit unter 20 und der Zuzug
  steht (`HAPPINESS_STAGNATION_THRESHOLD`). Der Malus ist damit eine echte
  Abwägung und keine Selbstverständlichkeit.
- **Schule** – die Antwort auf zu viele Fabriken (+5) und die einzige Quelle für
  Wissen; ohne sie gibt es weder Staatslevel 3 noch einen Skill.
- **Krankenhaus** – ab Staatslevel 3 der stärkste Zufriedenheits-Bau (+10) und
  damit der Wachstums-Beschleuniger, wenn der Zuzug an der Zufriedenheit hängt.
- **Rathaus-Ausbau** – wenn die Staatskapazität die Bremse ist. 100 Kapazität
  reichen für gut 30 Gebäude; danach ist der Ausbau die einzige Antwort, und er
  bindet 60 Sekunden lang einen Bauarbeiter.

**Der Referenzlauf bis Staatslevel 3** (drei Bauarbeiter, 30 s je Bauschritt,
Steuersatz 10 %, keine Skills):

| Zeit | Ereignis |
| --- | --- |
| 0:00 | 3 Häuser (Startgeld 1000 → 760) |
| 0:30 | 3 Büros – die ersten Einwohner brauchen Arbeit |
| 1:00 | 4. Büro |
| 1:30 – 2:00 | 27 s ohne bezahlbaren Bau: die einzige echte Wartezeit |
| 3:06 | 2 weitere Häuser |
| 4:19 | **Staatslevel 2** (25 Einwohner, 3 Häuser) – Schule und Fabrik offen |
| 5:01 | Schule – Wissen läuft an |
| 5:31 – 7:42 | 5 Häuser, Gebäude 10 bis 15 |
| 8:31 | 1. Fabrik |
| 9:01 – 9:23 | 3 Häuser für die 14 neuen Stellen |
| 10:21 | 2. Fabrik |
| 10:38 | **Staatslevel 3** (70 Einwohner, 40 Wissen, 6 Häuser + Schule) |

**Was bewusst offen bleibt.** Der Ertrag der frühen Minuten ist jetzt rund
sechsmal so hoch wie vorher. Die Geld-Beträge im späteren Spiel – Großprojekte
(6000–12 000), Geldkosten im Skill-Baum, Auftrags- und Erfolgs-Schwellen – sind
noch auf die alte, langsame Wirtschaft geeicht und werden dadurch früher
erreichbar. Das ist ein eigener Balancing-Pass und kein Nebenbei-Fix; er gehört
in ein eigenes Ticket. Ebenso die Ausbaukosten ab Stufe 2: sie sind hier nur für
den ersten Schritt geregelt, weil die ersten zehn Minuten nicht weiter reichen.

## Debug

`DebugOverlay` (Autoload, F3) zeigt den kompletten `GameState` live plus die
Zeilen „Einkommen/min" und „Steuern/min" aus dem `EconomyManager`, die Zeile
„Bevölkerung: pop / cap" aus `PopulationManager.housing_capacity_changed`,
„Zuzug/min" aus `PopulationManager.growth_rate_per_minute_changed` (HT-E9,
seit HT-89 auch vom Wissensstand moduliert), „Synergie (Zufr.)" aus
`PopulationManager.synergy_happiness_changed` (HT-E14) und „Synergie (Prod.)"
aus `EconomyManager.synergy_productivity_changed` (HT-91), die
Zeilen „Jobs" / „Jobabdeckung" aus dem `EconomyManager` und „Arbeitskräfte" aus
`PopulationManager.workforce_changed` (HT-E10), „Wissen/min" aus
`ProgressionManager.knowledge_per_minute_changed` (HT-E11), „Kapazität: used /
max" aus `GameManager.state_capacity_*_changed` (HT-E13) sowie „Bebaut: n / 144"
aus `GridManager.cell_changed` (das Rathaus belegt davon 4, HT-E17).

Seit HT-E18 ist das Overlay ein **reines Entwickler-Werkzeug**: es startet
ausgeblendet (F3 holt es), damit es das HUD nicht überdeckt, und bedient nichts
mehr – die Steuersatz-Buttons sind ins Steuer-Panel gewandert (HT-69).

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
  Rathaus-Kapazität je Stufe, skalierte Getter steigen mit dem Level; HT-E19:
  jede der 6 `.tres` hat eine `levels`-Tabelle mit einem Eintrag je Ausbaustufe,
  `get_cost` = Level-1-`build_cost`, Getter fallen über die Stufen nicht),
  Verhalten bei unbekannter `id`.
- `Tests/BuildingFitTest.gd` – zell-normierte Größe (HT-155) und Standort-
  Vielfalt (HT-159), Epic HT-E40. Prüft die Zusage „ein Gebäude verlässt seine
  Kacheln nie" nicht an der Formel, sondern an der Geometrie: jedes Modell aus
  `Data/Buildings/` wird in jeder Stufe wirklich aufgebaut, durch
  `Building.fit_model()` geschickt und seine Bounding-Box gegen die belegte
  Fläche gemessen (inkl. Sitz auf dem Boden). Dazu die reinen Regeln
  (`fit_scale`: engere Kante entscheidet, Höhe nicht geklemmt, Mehrfeld-Fläche,
  Füllgrad und `model_scale` als Faktoren, leeres Modell), der wachsende Füllgrad
  je Stufe, der Platzhalter-Würfel auf demselben Weg sowie die Streuung:
  Determinismus (gleiche Zelle + id → gleicher Wert), alle vier Drehungen kommen
  im Grid vor, rechteckige Grundrisse drehen nur halb, Größe und Versatz bleiben
  in ihren Grenzen, ein Ausbau dreht das Gebäude nicht, und `allow_variation =
  false` lässt das Rathaus gerade und mittig stehen. Gerendert wird nichts –
  Bounding-Boxen stehen im Mesh, der Test läuft `--headless`.
- `Tests/GridAreaTest.gd` – Mehrfeld-Belegung (HT-E17): `cells_in_area`,
  `area_to_world` (mittiges 2×2 → Weltursprung), `is_area_free` inkl.
  Randüberlauf, `occupy_area` (alle 4 Zellen, alles-oder-nichts),
  `get_all_buildings()`-Entdopplung und `free_area`. Dazu die aktive Fläche
  (HT-112, Epic HT-E29): die mittige Startfläche im größeren Grid, „außerhalb
  ist nie frei" (auch für `occupy` und halb überstehende Bereiche),
  `set_active_area` (mittig, wachsend, aufs Grid geklemmt), `set_zone_active`
  samt Signal nur bei echter Änderung, `active_bounds` als Grundlage des
  Rathaus-Startplatzes und der Weg zurück über `reset_active_cells`.
- `Tests/LandStageTest.gd` – Ausbaustufen des Staatsgebiets (Epic HT-E29):
  Katalog und Reihenfolge der `.tres`, die Passung zum Grid (erste Stufe =
  Startfläche, größte Stufe = Grid), die reinen Regeln `stage_for_level` und
  `area_for_level` inkl. Rändern, das Wachsen der Fläche mit der Rathaus-Stufe
  samt genau einer Meldung – und dass ein wiederhergestellter Spielstand die
  Fläche setzt, ohne zu melden.
- `Tests/SynergyRulesTest.gd` – Nachbarschafts-Synergien (HT-E14/#64/#65 und
  HT-91/#116): Vollzähligkeit und Rollen-Plausibilität der 5 Regeln
  (Schule/Krankenhaus heben die Happiness, Fabrik senkt sie; Schule hebt die
  Produktivität des Büros, die Fabrik senkt die der Klinik), ungeordnete
  Typ-Prüfung (`SynergyRuleData.involves`), die Summen-Rechnung
  (`sum_effect_for_pairs`) inkl. fremdem Paar, falschem `effect_name` und
  Mehrfach-Paaren, die strikte Trennung der Effekt-Töpfe (ein
  Produktivitäts-Paar zählt nicht in die Happiness und umgekehrt), der volle
  Produktivitäts-Pfad Grid → Paare → Summe → `EconomyLedger.synergy_income_factor`
  sowie die Nachbarschafts-Sammlung aus dem Grid
  (`collect_adjacent_type_pairs`) inkl. Entdopplung, wirkungslosem
  Haus-neben-Haus und einem 2×2-Gebäude, das nicht sein eigener Nachbar ist
  (HT-E17).
- `Tests/EconomyManagerTest.gd` – Jobsumme (`sum_jobs`) inkl. Sonderfälle,
  Job-Deckungsgrad (`job_coverage_ratio`), Produktivitätskurve
  (`productivity_factor`), Einkommen pro Gebäude und in Summe
  (`building_income`, `effective_income`) inkl. Unterbesetzung, anteilige
  Tick-Gutschrift (`tick_earnings`), Steuereinnahmen (`tax_income`, seit HT-188
  inkl. Beschäftigungsanteil) samt der Beschäftigungsquote (`employment_ratio`:
  ohne Arbeitskräfte 0, halb so viele Stellen wie Kräfte 0,5, Überangebot 1,0 –
  und die Kernaussage, dass sie zusammen mit `job_coverage_ratio` genau dann
  beide auf 1,0 stehen, wenn Stellen und Arbeitskräfte sich decken) und das
  Durchschalten der Steuersatz-Stufen (`next_tax_rate`) inkl. Rändern und
  krummen Ausgangswerten. Dazu der Nachbarschafts-Synergie-Faktor aufs Einkommen
  (`synergy_income_factor`, HT-91): neutral bei 0 Prozentpunkten, Umrechnung von
  positiven wie negativen Werten und die Klemmung an beiden Enden.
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
  Dazu der Wissens-Faktor auf den Zuzug (`knowledge_growth_factor`, HT-89):
  neutral ohne (und bei negativem) Wissen, halber Bonus am Halbwertspunkt,
  Monotonie und Sättigung unter der Obergrenze.
- `Tests/ProgressionManagerTest.gd` – Wissenssumme (`sum_knowledge`) inkl.
  Sonderfälle, die anteilige Tick-Gutschrift (`tick_knowledge`, HT-E11) und der
  Bevölkerungs-/Bildungsfaktor auf die Wissensrate
  (`population_knowledge_factor`, HT-90: neutral ohne Bevölkerung, halber Bonus
  am Halbwertspunkt, Monotonie und Sättigung) sowie
  die Staatskapazität (HT-E13): Verbrauchssumme (`sum_capacity_cost`),
  Angebotssumme je Level (`sum_capacity_supply`), der geklemmte Level-Zugriff
  (`capacity_for_level`) und die Bau-Sperre (`can_place`) inkl. exakter Grenze
  und fehlender Kapazität. Dazu das Staatslevel (HT-E15): Rathaus-Level als
  Sockel (`town_hall_level`), Gebäudezählung (`count_buildings_by_id`), die
  Bedingungsprüfung (`level_requirements_met`) mit jeder Teil-Bedingung einzeln,
  der stufenweise Aufstieg (`highest_reached_level`) inkl. Lücke und
  `level_data_for`.
- `Tests/SkillManagerTest.gd` – Skill-Katalog und Baum (HT-E12, Epics HT-E36
  und HT-E41). Teil 1 gegen die echten `.tres`: Vollzähligkeit der 35 Skills,
  Rollen-Plausibilität (bekannter `effect_type` aus `SkillEffects`, vorhandene
  Wirkung, `effect_target` wo nötig, Wissenskosten, Name und Beschreibung), Äste
  und die von der Ordner-Reihenfolge **unabhängige** Anzeige-Reihenfolge, je
  genau ein Einstiegs-Skill pro Ast, zusammenhängende Ketten über Ast-Grenzen
  samt Mindesttiefe, alle fünf Weichen (gleiche Voraussetzung, verschiedene
  Kennwerte, Sperre in beide Richtungen, kein Selbst- oder
  Ins-Leere-Ausschluss), die Forschungsprojekte gegen die Laufzeit-Kurve (nur ab
  `RESEARCH_FROM_DEPTH`, gedeckelt), unbekannte `id` und das Raster des echten
  Baums (ein Platz je Skill, Spalte = Tiefe, Weiche gestapelt, Äste ohne
  gemeinsame Zeile, kein Ast tiefer als sechs Stufen). Teil 2 die reinen Helfer:
  `prerequisites_met`, `blocked_by` (beide Richtungen, Selbstsperre,
  unbeteiligte und unbekannte ids), `depth_of` (inkl. mehrerer
  Voraussetzungen und eines Zyklus), `progress_from_remaining`, `branch_rank`.
- `Tests/SkillResearchTest.gd` – Kauf-API, exklusive Äste und
  Forschungsprojekte gegen die echte `World.tscn` (HT-141 + HT-142): eine Kette
  lässt sich nur von unten nach oben kaufen, der Kauf bucht die Kosten ab und
  summiert die Multiplikatoren, die gestellte Weiche sperrt die Gegenseite
  (auch gegen einen direkten `purchase()`) und macht alles dahinter
  unerreichbar, ein Projekt ist sofort bezahlt aber noch nicht wirksam – und
  wird über einen **zurückdatierten Fertigstellungs-Zeitpunkt im Spielstand**
  fertig, was zugleich die Offline-Tauglichkeit prüft. Zuletzt: Weiche und
  Projekt-Effekt überstehen den Spielstand.
- `Tests/SkillEffectsTest.gd` – jeder Skill-Effekt gegen die echte `World.tscn`
  (HT-165): **Wirkung und Rücknahme**. Je Effekt wird der Kennwert gemessen, der
  Skill über `restore_purchased()` wirksam gemacht, erneut gemessen, alles
  zurückgesetzt und ein drittes Mal gemessen – der dritte Wert muss wieder der
  erste sein. Abgedeckt sind die drei alten Multiplikatoren, Bau- und
  Ausbaukosten, Abriss-Erstattung, erste Ausbaustufe, Freischalt-Level,
  Steuertoleranz, Büro-Verbund, Staatslevel-Skalierung, Offline-Bonus,
  Wohnraum-Bonus, Überbelegung, Zuzugs-Toleranz, Krankenhaus-Reichweite,
  Forschungszeit, Forschungsplätze, Wissen aus der Bevölkerung,
  Forschungs-Erstattung, Staatskapazität, kapazitätsfreie Schulen und die
  Level-Schwellen. Dazu zwei Katalog-Prüfungen (jeder benutzte `effect_type` ist
  bekannt, jeder bekannte wird benutzt) und der harte Reset: nach
  `restore_purchased([])` ist **jede** Effekt-Summe null.
- `Tests/SkillBalanceTest.gd` – Balancing des Baums ohne Szene (HT-166): jede
  `.tres` gegen die Kostenkurve je Tiefe (Wissen, Geld, Laufzeit), die Kurve
  selbst (erste Stufe ohne Geldkosten, jede Stufe deutlich teurer, mindestens
  vier genutzte Tiefen), keine Scheinwahl (gleiche Voraussetzung + gleicher
  Preis ⇒ verschiedene Kennwerte) und die Erreichbarkeit: die Wissensrate dreier
  Ausbaustufen (früh / mittel / spät) wird gerechnet und der Kurve
  gegenübergestellt – der erste Skill nach 2–5 Minuten, die tiefste Stufe in
  höchstens 30 Minuten spätem Spiel. Die Raten druckt der Test mit aus; sie sind
  die Tabelle im Abschnitt „Skill-Tree-Rework".
- `Tests/BuildingUpgradeTest.gd` – Gebäude-Upgrades (HT-E16): die lineare
  Level-Kurve (`scaled_by_level`) inkl. Rändern, der wachsende Upgrade-Preis
  (`get_next_upgrade_cost`), die Ausbau-Sperre (`can_upgrade`) bei fehlendem
  Preis und ab `max_level`, die skalierten Getter (Einkommen, Jobs, Wohnraum,
  Wissen, Kapazitätsverbrauch), das bewusst unskalierte `get_happiness`, der
  Kapazitäts-Mehrbedarf des nächsten Levels (`capacity_cost_delta_for_next_level`),
  der Modell-Fallback (`model_scene_for_level`), der Füllgrad der Kachel je
  Stufe (`cell_fill_for` / `cell_fill`, HT-155: Ränder, Monotonie, einstufige
  Gebäude und Klemmung ausserhalb der Tabelle) und die reine Zustandsänderung in
  `Building.upgrade()`
  (Level + `upgraded`-Signal). HT-E19: der Tabellen-Lookup (`levels`), die
  Index-Klemmung an den Rändern, die Upgrade-Preise je Stufe, der
  Kapazitäts-Delta und die Versorgung aus der Tabelle sowie der Formel-Fallback
  bei leerer `levels`-Liste.
- `Tests/GameUiTest.gd` – die Spiel-UI (HT-E18 / HT-62–HT-71, plus HT-88). Zwei Teile:
  reine Helfer ohne Szenenbaum (`UiFormat` in allen Grenzfällen, das Einrasten
  der Steuersatz-Stufen `snap_tax_rate`, die neuen Theme-Variationen, jede neue
  Szene lädt und instanziiert) und die **echte `World.tscn`** mit kompletter
  `GameUi`: HUD-Werte samt Warnfarben, die Bau-Karten (eine je baubarem Typ,
  Rathaus nicht dabei, gesperrte Karte nicht wählbar, Touch-Größe), der komplette
  Platzier-Ablauf (Karte → Modus, belegte/freie Zelle, fehlendes Geld sperrt
  „Bauen", Bestätigen bucht ab und belegt die Zelle, Modus bleibt aktiv,
  Abbrechen räumt auf), das Gebäude-Panel (nur belegte Kennwerte, Ausbau-Button
  je nach Kassenlage, Ausbau über denselben Pfad wie Taste U, Rathaus ohne
  Abriss-Button) sowie Steuer-Panel, der Skill-Tree (Karten-Zustände und Kauf;
  seit HT-143 dazu die Rasterplätze, Überlappungsfreiheit, die Kanten-Fläche,
  die Zoom-Klemmung samt Buttons und die Knoten-Reihenfolge der Zoom-Ebene,
  „Ausgeschlossen durch: …" und der Balken eines laufenden Projekts), das
  Leaderboard-Panel (Zeile
  je Kategorie zeigt aktuellen Wert und Bestwert, ein neuer Bestwert meldet
  sich per Benachrichtigung, HT-88), den Offline-Bericht (bleibt unter der Schwelle und
  ohne Ertrag still, zeigt oberhalb Dauer und alle drei Zuwächse, „Weiter"
  schließt, HT-94), das Erfolge-Panel (Fortschritt einer offenen Zeile,
  anonyme Darstellung des versteckten Erfolgs, Freischalt-Pfad mit Zähler,
  Zeile und Toast, HT-146), das Auftrags-Panel (eine Karte je laufendem Auftrag
  mit Name und Belohnung, Balken bei offenen Aufträgen, der Abhol-Knopf
  erscheint erst beim erfüllten und bucht die Belohnung genau einmal, HT-128 –
  findet sich im heutigen Satz kein Geld-Auftrag, dreht der Test die Rotation
  auf spätere Tage weiter, damit der Abhol-Weg an jedem Kalendertag geprüft
  wird), die Ausbau-Vorschau im Gebäude-Panel (der Pfeil nennt den Wert der
  nächsten Stufe und verschwindet auf der Höchststufe, HT-210), das
  Benachrichtigungs-Zentrum (eine Haupt-Meldung,
  Stapel dahinter, aufgeklappte Liste), die beiden Test-Knöpfe neben der
  Einwohnerzahl (der Bau-Knopf gesperrt ohne Baustelle, frei während eines
  Ausbaus, ein Druck schließt ihn sofort ab und sperrt wieder; der Geld-Knopf
  schreibt genau `CHEAT_MONEY` gut) und dass HUD, Baukatalog,
  Platzier-Leiste, Gebäude-Panel und Skill-Tree ihren Rand über einen
  `SafeAreaContainer` bauen (HT-84). Braucht einen verarbeiteten
  Frame, weil `_ready` in einem `SceneTree`-Skript erst nach `_initialize`
  läuft – deshalb prüft der Test in `_process`.
- `Tests/SaveManagerTest.gd` – Spielstand-Serialisierung (HT-E20): der
  JSON-Roundtrip eines kompletten Spielstands (Werte, Skills, Gebäude, seit
  HT-86 auch die Leaderboard-Bestwerte bleiben erhalten), abweisende Behandlung
  von kaputtem/leerem Text und JSON-Arrays, die sechs Payload-Schlüssel, der
  Gebäude-Eintrag hin und zurück (`building_entry` / `entry_origin`) und
  `entry_origin` an fehlenden/zu kurzen Zell-Werten. Dazu die reine
  Offline-Rechnung (HT-E25): `payload_saved_at` an Zahl/Text/fehlendem Wert,
  `offline_seconds` (zurückgestellte Uhr, Deckelung), `offline_gain` und die
  Berichtsschwelle `should_report`.
- `Tests/OfflineProgressTest.gd` – Offline-Fortschritt gegen die echte
  `World.tscn` samt Autoloads (HT-E25 / HT-92 + HT-93): baut Wohnraum, Büro und
  Schule, speichert, **datiert den Spielstand von Hand zurück** und lädt ihn
  wieder – nur so lässt sich eine Abwesenheit prüfen, ohne im Test zu warten.
  Geprüft werden die erkannte Zeit, dass Geld/Bevölkerung/Wissen um genau den
  gemeldeten Betrag steigen, dass die gespeicherte Bevölkerung den Wiederaufbau
  übersteht und der Zuzug exakt an der Wohnkapazität stoppt, dass ein von außen
  gesetzter Bevölkerungsstand einen Offline-Schritt übersteht
  (`_sync_exact_population`), dass der Bericht bis ins Modal durchkommt und dass
  ein 100 Tage alter Spielstand auf `OFFLINE_SECONDS_CAP` geklemmt wird.
- `Tests/LeaderboardTest.gd` – die reinen Leaderboard-Helfer (HT-86/HT-87,
  Epic HT-E23): `is_new_record` (höherer Wert = Rekord, Gleichstand/niedrigerer
  Wert nicht), `updated_best` (steigt auf den höheren Wert, fällt nie unter den
  Bestwert), die Meldestufen `milestone_tier` / `is_reportable` (Reihe
  1–2–5 × 10^n, ein Schritt innerhalb derselben Stufe meldet sich nicht) und
  `overall_score` (gewichtete Summe, fehlende Gewichte zählen als
  0, ein Staatslevel-Punkt wiegt in `DEFAULT_WEIGHTS` mehr als 100 Geld). Die
  signal-gebundene Verdrahtung und die Persistenz prüft `SaveRoundTripTest.gd`
  an der echten `World.tscn`.
- `Tests/AchievementTest.gd` – Erfolge (HT-E37 / HT-144 + HT-145). Zwei Teile:
  der reine Evaluator gegen selbst gebaute `AchievementData` (`measure` je
  Bedingung inkl. unbekannter, `is_met` an der Schwelle und knapp darunter,
  `progress_ratio` inkl. Klemmung und Schwelle 0, `reward_text` inkl. leerer und
  unbekannter Belohnung) und der geladene `.tres`-Pool über einen eigenen
  `AchievementLedger` (Vollzähligkeit, nur bekannte Bedingungen, echte
  Schwellen, Sortierung nach `sort_order`, steigende Meilenstein-Kette, genau
  ein versteckter Erfolg). Dazu der Doppel-Auslöse-Schutz (zweiter `unlock()`
  tut nichts, Signal kommt genau einmal) und der Meta-Save-Roundtrip
  (`capture_state`/`restore_state`, kein Signal beim Laden, unbekannte ids im
  Spielstand werden ignoriert).
- `Tests/MetaTest.gd` – Meta-Fortschritt (Epic HT-E31 / HT-121–HT-123). Drei
  Teile: die reine Umrechnung Score → Verfassungspunkte (jede Tabellenstufe, der
  Bereich dazwischen, die lineare Fortsetzung jenseits der Tabelle und die
  **Monotonie** über die ganze Spanne in 5.000er-Schritten), der Streak-Helfer
  `streak_after` (erster Tag, Folgetag, derselbe Tag, Lücke, Uhr rückwärts) und
  der geladene `.tres`-Perk-Pool über einen eigenen `MetaLedger`: Vollzähligkeit,
  echte Preise, nur bekannte Effekt-Typen, bekannte Voraussetzungen, dazu der
  Kauf-Pfad (gesperrt ohne Punkte, gesperrt bei offener Voraussetzung, Preis
  wird genau einmal abgebucht, zweiter Kauf tut nichts), die Effekt-Summen und
  der Round-Trip der Ablage inkl. fremdem JSON und leerem Stand.
- `Tests/MissionTest.gd` – Auftragskarten (Epic HT-E32 / HT-125–HT-127). Drei
  Teile: der reine Evaluator gegen selbst gebaute `MissionData` (`measure` je
  Bedingung inkl. der neuen Zufriedenheit und Einkommen/min, die Ausdauer –
  Erreichen allein reicht nicht, volle Haltedauer erfüllt, gerissene Bedingung
  erfüllt trotz Zeit nicht –, der zweigeteilte Fortschritt und die
  Belohnungstexte inkl. Ein-/Mehrzahl des Verfassungspunkts), die reinen Helfer
  des Managers (Tages-/Wochennummer an den Grenzen, die **deterministische
  Auswahl**: gleiche Nummer → gleiche Auswahl, keine Dopplung, nur aus dem Pool,
  andere Tage ziehen anderes, mehr Plätze als Aufträge, keine Plätze; die
  Streak-Staffel fällt nie und bleibt jenseits der letzten Stufe stehen) und der
  geladene `.tres`-Pool über einen eigenen `MissionLedger`: Vollzähligkeit, nur
  bekannte Bedingungen und Belohnungen, genug Aufträge für die Plätze, die
  Rotation (erster Zug, derselbe Tag tauscht nichts, ein neuer Tag zieht neu,
  der Wochen-Auftrag überlebt den Tageswechsel, ein Neustart am selben Tag
  ergibt dieselben Aufträge) und der Spielstand-Round-Trip.
- `Tests/UiKitTest.gd` – UI-Kit (HT-E18 / HT-59–HT-61): Token-Invarianten
  (streng aufsteigende Spacing-/Font-Skala, `TOUCH_MIN >= 44`, fünf
  unterscheidbare Kernfarben), das generierte Theme (lädt, hat Basis-Schriftgröße
  und alle Komponenten-Variationen mit passendem `base_type`, Balken-Styleboxen,
  gesetzte Default-Schrift), der sichtbare
  Vorrang des `PrimaryButton` vor dem `SecondaryButton` (deckendere Fläche,
  Akzentfarbe), dass alles Schwebende auf Glas steht (`StatChip`, `HudPanel`,
  `GlassPanel`, `IconButton`, `BuildCard`: durchscheinend **und** mit Schatten)
  und das `SheetPanel` als Gegenprobe deckend bleibt, die Instanziierbarkeit
  jeder Kit-Szene inkl. Touch-Mindesthöhe
  der Buttons, `KitStatChip.set_value` / `icon_texture` und die Vollzähligkeit
  plus Ladbarkeit des Icon-Satzes.
- `Tests/FeedbackTest.gd` – Feedback-Schicht (Epic HT-E38 / HT-147–HT-149). Zwei
  Teile:
  1. die reinen Schwellen-Entscheidungen: `KitStatChip.is_tick_worthy` und
     `is_flash_step` (Kleinstschritt und kleiner Anteil ticken nicht, ein
     Hausbau tickt **und** blitzt, ein Einkommens-Tick tickt ohne zu blitzen,
     der Flash ist echte Teilmenge des Ticks) sowie
     `PopulationRegister.highest_threshold` (unter der ersten Schwelle 0,
     zwischen zwei Schwellen die kleinere, über der letzten die letzte, Liste
     aufsteigend sortiert).
  2. die beiden neuen Szenen (`FloatingText.tscn`, `Celebration.tscn`) laden und
     instanziieren, und die `CelebrationLayer.KINDS`-Tabelle kennt alle drei
     Meilenstein-Typen mit vollständiger Beschreibung – ein fehlendes Feld fiele
     sonst erst im laufenden Spiel auf.
- `Tests/TouchInputTest.gd` – Touch-Steuerung (HT-E21 / HT-81–HT-83): die reinen
  Helfer `CameraRig.pinch_zoom_ratio` und `BuildController.is_tap`; in der echten
  `World.tscn` synthetische `InputEventScreenTouch`/`Drag` durch den Viewport –
  ein Zwei-Finger-Spreizen rückt die Kamera näher, ein Ein-Finger-Drag über den
  Slop wählt nichts aus. Der Boden-Raycast des Taps ist headless nicht prüfbar
  und wird mit Hinweis übersprungen.
- `Tests/PlacementPreviewTest.gd` – Bau-Vorschau und Platzier-Komfort (Epic
  HT-E39 / HT-150–HT-154, HT-193 und HT-186). Zwei Teile:
  1. reine Helfer: die Einstellungs-Ablage (`defaults`, `merge_with_defaults`
     inkl. unbekanntem Schlüssel aus einer neueren Version, `encode`/`decode`
     inkl. kaputter Eingaben), die Zustandsfarben und -symbole der Vorschau
     (`PlacementGhost.color_for_status` / `icon_for_status`), die
     Schnellbau-Entscheidung (`BuildController.should_build_immediately` – nur
     `PLACEMENT_OK` baut), der Nachbarschafts-Satz
     (`PlacementBar.synergy_text`, positiv wie negativ), der Grund für einen
     abgeprallten Bau-Versuch (`GameUi.rejection_text`: jeder Zustand nennt
     seine Zahl – Staatslevel, Fehlbetrag, Bauarbeiter – und „belegt" den Namen
     dessen, was im Weg steht), die Cache-Schlüssel der
     3D-Ansicht und der Entdeckt-Zustand im `GameState` (Signal genau einmal je
     Typ, Wiederherstellen feiert nichts, `reset_state()` leert die Sammlung)
     sowie im Spielstand (`build_payload` mit `discovered`, Roundtrip,
     Alt-Spielstand ohne das Feld bleibt lesbar).
  2. in der echten `World.tscn`: die Vorschau hängt am `BuildController`, die
     alten Marker gibt es nicht mehr, sie sitzt genau auf der Zielzelle, ist
     außerhalb des Grids unsichtbar, überlebt einen Kartenwechsel und verschwindet
     beim Abbrechen; das Rathaus ist von Beginn an entdeckt, der Platzier-Modus
     allein entdeckt nichts, der erste Bau schaltet Karte und Vorschau frei und
     ein Abriss nimmt das nicht zurück; die Wirkungs-Vorschau liefert auf einer
     belegten Zelle nichts und rechnet neben einem Haus exakt den Beitrag der
     Synergie-Regeln; die Schnellbau-Einstellung erreicht den Controller und
     verwirft dabei keine Zielzelle; und ein abgeprallter Bau-Versuch (HT-186)
     meldet **genau einen** Grund mit dem Namen des Gebäudes im Weg, lässt dieses
     aufleuchten, antwortet auf einen schnellen zweiten Versuch nicht noch einmal
     und nennt bei leerer Kasse genau die fehlenden Baukosten.
  Die 3D-Ansicht selbst ist headless nicht prüfbar (kein Renderer) – geprüft wird,
  dass die Karten dann sauber auf ihr flaches Icon zurückfallen; das Bild steht
  als Screenshot unter `Docs/Screenshots/HT-193/`.
- `Tests/ConstructionTest.gd` – Bauzeit und Bauarbeiter (HT-E33). Zwei Teile:
  die reinen Helfer ohne Szene (die ganze Kurve `BuildTimes.seconds_for_level`
  von 30 s bis 10 min inkl. Klemmung über Stufe 6 und unter Stufe 1, die
  Wonder-Ausnahme in `seconds_for`, `completion_time` mit und ohne Dauer, die
  Bauarbeiter-Zahl sowie die Spielstand-Felder eines laufenden Schritts –
  fertiges Gebäude schreibt nichts, Neubau schreibt `ends_at`, Ausbau zusätzlich
  `pending_level`, kaputte und alte Einträge gelten als „steht") und die echte
  `World.tscn`: ein gesetztes Haus ist eine Baustelle, liefert **nichts** und
  fehlt in `get_active_buildings()`, belegt seine Zellen aber; drei Häuser binden
  alle drei Bauarbeiter und ein vierter Bau prallt mit `PLACEMENT_NO_BUILDER` ab
  (auch gegen ein direktes `confirm_placement()`); die Fertigstellung bringt
  Wohnraum **und** den Bauarbeiter zurück; ein Ausbau ist sofort bezahlt, hebt
  die Stufe aber erst am Ende, lässt das Gebäude währenddessen weiter liefern und
  verträgt keinen zweiten Schritt daneben, und der Zeitraffer-Ausgleich zieht
  seine Restzeit vor; zuletzt übersteht ein laufender Bau den Spielstand mit
  seiner Restzeit. Dazu die reine Zeitraffer-Rechnung
  (`ConstructionLedger.time_scale_bonus`: neutral bei 1×, 15 von 16 Sekunden
  geschenkt bei 16×, negativ bei halber Geschwindigkeit, 0 bei Stillstand).
- `Tests/WonderTest.gd` – Großprojekte (Epic HT-E33 / HT-129–HT-132). Zwei
  Teile: die reinen Helfer ohne Szene (`WonderData.remaining_seconds` /
  `is_complete` inkl. „nie gestartet zählt nicht als fertig", `build_seconds`
  auch negativ, die Freischalt-Bedingung samt Fortschritt und leerer Bedingung,
  `AchievementLedger.measure_condition` inkl. Gebäudetyp und unbekanntem
  Schlüssel, die beiden Textbausteine `unlock_text` / `effect_text` und die
  Buchhaltung `EffectTotals` – Addition, Ziele, Zell-Tabelle, Zurücksetzen) und
  die echte `World.tscn`: die drei `.tres` stehen im Katalog, aber **nicht** in
  der Gebäude-Liste, jedes nutzt nur bekannte Effekt-Typen; ein Wonder wird
  wirklich platziert (2×2 belegt, Baustelle statt Modell, Wirkung noch aus), ein
  zweites Exemplar prallt mit `PLACEMENT_BUILT` ab, ein **zurückdatierter**
  Fertigstellungs-Zeitpunkt macht es fertig (zugleich der Offline-Fall) – erst
  dann wirken beide Effekte und stehen im `ProgressionManager`; zuletzt der
  Spielstand (fertiges Wonder samt Wirkung übersteht Störung und Laden) und die
  Neugründung (Wonder und Wirkung sind weg). `SaveRoundTripTest.gd` prüft
  zusätzlich den **laufenden** Bau: Restzeit und Baustelle stehen nach dem Laden
  wieder da.
- `Tests/SafeAreaTest.gd` – `SafeAreaContainer` (HT-84, Epic HT-E22): ohne
  Safe-Area-Info liefert `get_insets()` `Vector4i.ZERO` (der Desktop-Fallback,
  auch dieser Testlauf, sowie `null`), ohne zusätzliche Insets bleibt es beim
  `base_margin` auf allen vier Seiten, eine spätere `base_margin`-Änderung
  zieht die Ränder sofort nach und der Container hängt an `size_changed` des
  Fensters. Dass HUD, Baukatalog, Platzier-Leiste, Gebäude-Panel und Skill-Tree
  ihn tatsächlich einsetzen, prüft `GameUiTest.gd` an der echten `World.tscn`.

- `Tests/AudioTest.gd` – Klang und Haptik (Epic HT-E44). Braucht **kein
  Audiogerät**; genau dafür sind die Rechenteile der Klangschicht statisch und
  seiteneffektfrei. Geprüft werden die reinen Entscheidungen (Lautstärke-Kurve
  inkl. Stummschwelle und endlicher Untergrenze, Entprellung im selben Frame,
  Stimmenvergabe „freie zuerst, sonst die älteste", beidseitige
  Tonhöhen-Streuung, Intensitätsstufen: auf Stufe 1 klingt etwas, sie wachsen
  monoton, der Menü-Kontext ist eine echte Teilmenge, alle Musikschichten sind
  exakt gleich lang), `ToneForge` (Rahmenzahl, 16 Bit mono, gemeinsame
  Abtastrate, Normierung auf den Zielpegel, Kürzung eines zu langen Klangs,
  leeres Rezept = stumm statt Absturz, Frequenz-Quantisierung) und vor allem der
  **Schleifenstoß**: `loop_mode`/`loop_begin`/`loop_end` und dass der Sprung vom
  letzten zum ersten Sample unter der Hörschwelle liegt – die maschinenprüfbare
  Fassung von „läuft nicht hörbar in eine Wiederholung". Dazu die Vollzähligkeit
  des Katalogs (zu jeder id in `AudioCueBoard.CATALOG` gibt es eine `SoundData`;
  gültiger Bus, Rezept vorhanden, Länge unter der Obergrenze; genau die vier
  Haptik-Ereignisse vibrieren und sonst keines; der Fehlerklang ist leiser und
  fühlt sich länger an als der Erfolg; der Bau-Klang streut), die Haptik-Dauern
  (Fehler länger als jeder Erfolg, `pulse()` läuft ohne Gerät durch) und die
  neuen Einstellungs-Schlüssel samt Voreinstellungen.
- `Tests/AudioCoverageTest.gd` – die **Abnahme** der Klangwelt (Epic HT-E50,
  HT-209). `AudioTest` prüft, ob die Klangschicht richtig rechnet; dieser Test
  prüft, ob sie **vollständig** ist – der Anspruch „keine Interaktion ist mehr
  stumm" verfällt sonst beim nächsten Feature, ohne dass es jemand merkt.
  Geprüft werden: Deckung (jede Kennung aus den vier Tafeln in `AudioCues` hat
  eine Definition und eine Beschreibung), keine verwaisten Definitionen (jede
  `.tres` unter `Data/Audio/` wird auch benutzt), die Gebäude-Zuordnung (jeder
  Typ hat eine Stimme, jede vergebene Kennung auch eine Welt-Schleife), die
  Schleifen (nahtloser Stoß, ausdrückliche Länge), das Klangbett (wächst mit der
  Einwohnerzahl, Menü als echte Teilmenge, keine zwei Schichten gleich lang), die
  Welt-Schleifen (Budget, Zoom-Grenze, Dämpfung, deterministischer Versatz,
  Entfernung auf dem Boden), die Staffelung der Momente, der Stufen-Versatz, die
  Mischungs-Rangfolge gegen `AudioDirector.MIX_ORDER`, vollständige Stille bei
  Reglern auf null und zwanzig schnelle Aktionen im Stimmen-Budget. Zum Schluss
  schreibt er das **Protokoll der Kern-Schleife** aus: zu jeder Station steht
  da, welcher Klang kommt – der Teil der Abnahme, den keine Maschine erledigen
  kann, aber bei dem niemand raten muss.

Ausführen: `Godot --headless --script res://Tests/<Name>.gd`
