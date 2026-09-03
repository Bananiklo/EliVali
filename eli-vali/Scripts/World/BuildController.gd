extends Node3D
class_name BuildController
## Bau-Interaktion in der Welt: Platzier-Modus, Auswahl, Ausbau, Abriss.
##
## Der Controller ist die **einzige Stelle mit Bau-Regeln**. Die UI (HT-E18)
## stellt nur Fragen und meldet Wünsche: sie startet den Platzier-Modus, fragt
## über `get_placement_status()` nach, was gerade fehlt, und ruft
## `confirm_placement()`, `upgrade_selected()` oder `demolish_selected()`. So
## gibt es für Tastatur und Panel-Button denselben Pfad.
##
## Ablauf des Bauens (HT-65): Karte in der Bau-Leiste wählen → Platzier-Modus →
## eine Zelle antippen (Zielmarkierung) → bestätigen. Der ausdrückliche zweite
## Schritt ist für Touch nötig, wo es kein Hover gibt; nach dem Bauen bleibt der
## Modus aktiv, damit sich mehrere Gebäude hintereinander setzen lassen.
##
## Außerhalb des Platzier-Modus wählt ein Tipp auf ein Gebäude dieses aus
## (Gebäude-Panel, HT-66); ein Tipp auf freien Boden hebt die Auswahl auf.
##
## Alle Grid-Daten liegen im GridManager; dieser Controller ändert nur die Szene
## und ruft die GridManager-API auf.

## Der Platzier-Modus beginnt (`data`) oder endet (`null`).
signal placement_changed(data: BuildingData)

## Der Platzier-Zustand hat sich geändert – einer der `PLACEMENT_*`-Schlüssel.
signal placement_status_changed(status: StringName)

## Ein Gebäude wurde ausgewählt (`null` = Auswahl aufgehoben).
signal selection_changed(building: Building)

## Long-Press auf ein Gebäude (HT-83, Touch-Äquivalent zum Rechtsklick-Menü):
## die `GameUi` öffnet an `screen_position` das Kontextmenü (Ausbauen/Abreißen).
signal context_requested(building: Building, screen_position: Vector2)

# --- Platzier-Zustände -----------------------------------------------------
# Reine Schlüssel ohne Text: der Controller kennt die Regel, die UI die
# Formulierung (`PlacementBar`).

## Bauen ist möglich.
const PLACEMENT_OK: StringName = &"ok"
## Es ist noch keine (gültige) Zelle gewählt.
const PLACEMENT_NO_TARGET: StringName = &"no_target"
## Die gewählte Zelle ist belegt.
const PLACEMENT_OCCUPIED: StringName = &"occupied"
## Der Gebäudetyp braucht ein höheres Staatslevel (HT-E15).
const PLACEMENT_LOCKED: StringName = &"locked"
## Das Geld reicht nicht (HT-E6).
const PLACEMENT_NO_MONEY: StringName = &"no_money"
## Die freie Staatskapazität reicht nicht (HT-E13).
const PLACEMENT_NO_CAPACITY: StringName = &"no_capacity"

## Generische Gebäude-Szene (`Building.tscn`), die auf eine freie Zelle gesetzt
## und mit der aktiven `BuildingData` bestückt wird.
@export var building_scene: PackedScene

## Bau-Leiste, deren Auswahl den Platzier-Modus startet. Ohne Menü lässt sich
## nichts platzieren.
@export var build_menu_path: NodePath

## Anteil der Baukosten, der beim Abreißen erstattet wird (0 = keine Erstattung).
@export_range(0.0, 1.0, 0.01) var refund_ratio: float = 0.0

## Physik-Maske für den Boden-Raycast (der Boden liegt auf Layer 1).
@export_flags_3d_physics var ground_mask: int = 1

## Touch (HT-83): So lange muss ein Finger ruhig liegen bleiben, damit aus dem
## Tipp ein Long-Press (Kontextmenü) wird.
@export var long_press_seconds: float = 0.45

## Touch (HT-83): Bewegt sich der Finger weiter als das, ist die Geste ein
## Kamera-Pan – kein Tipp, kein Long-Press.
@export var tap_slop_px: float = 12.0

## Farben der Kachel-Markierungen. Voreinstellung aus den UI-Tokens (HT-E18),
## damit Welt und Oberfläche dieselbe Sprache sprechen: grün = frei,
## rot = belegt, Akzent = gewähltes Ziel, Warnfarbe = ausgewähltes Gebäude.
@export var color_free: Color = Color(UiTokens.COLOR_POSITIVE, 0.40)
@export var color_occupied: Color = Color(UiTokens.COLOR_NEGATIVE, 0.40)
@export var color_target: Color = Color(UiTokens.COLOR_ACCENT, 0.70)
@export var color_selection: Color = Color(UiTokens.COLOR_WARNING, 0.85)

# Höhenversatz der Marker über dem Boden gegen Z-Fighting. Ziel- und
# Auswahlmarkierung liegen minimal höher als das Hover-Highlight.
const HOVER_LIFT: float = 0.02
const TARGET_LIFT: float = 0.025
const SELECTION_LIFT: float = 0.03

# Die Auswahl-Markierung ist etwas größer als eine Zelle, damit sie als
# gelber Rand um das ausgewählte Gebäude sichtbar bleibt.
const SELECTION_SIZE: float = 1.25

# Das Rathaus (HT-E17): einzigartiges Startgebäude, 2×2, mittig im Grid. Bewusst
# als Sonderfall hier verdrahtet, nicht als generisches Footprint-System.
const TOWN_HALL_ID: StringName = &"town_hall"
const TOWN_HALL_SIZE: Vector2i = Vector2i(2, 2)

@onready var _buildings_root: Node3D = %Buildings

var _grid: GridState
var _economy: EconomyLedger
var _progression: ProgressionCore
var _registry: BuildingCatalog
var _game_state: GameState
var _toast: ToastLayer
var _hover_cell: Vector2i = GridState.INVALID_CELL

var _selected_building: Node3D = null
var _selected_cell: Vector2i = GridState.INVALID_CELL

# Gebäudetyp im Platzier-Modus; `null`, solange keiner gewählt ist.
var _placement_data: BuildingData = null
# Zelle, auf der das Gebäude beim Bestätigen landet.
var _target_cell: Vector2i = GridState.INVALID_CELL
# Zuletzt gemeldeter Platzier-Zustand, damit das Signal nur bei echten
# Änderungen feuert.
var _last_status: StringName = PLACEMENT_NO_TARGET

var _hover_marker: MeshInstance3D
var _hover_material: StandardMaterial3D
var _target_marker: MeshInstance3D
var _selection_marker: MeshInstance3D

# --- Touch-Gesten (HT-83) ------------------------------------------------
# Der Zeiger ist gerade ein Finger, keine Maus: dann kein Hover-Highlight
# (auf Touch gibt es kein Hover, das Platzier-Overlay trägt die Bestätigung).
var _pointer_is_touch: bool = false
# Läuft gerade eine Ein-Finger-Geste, die noch Tipp oder Long-Press werden kann?
var _touch_active: bool = false
# Index des verfolgten Fingers (der erste; ein zweiter macht daraus einen Pinch).
var _touch_index: int = -1
var _touch_start_position: Vector2 = Vector2.ZERO
# Finger hat den Slop überschritten → die Geste gehört der Kamera.
var _touch_moved: bool = false
# Long-Press-Timer hat schon gefeuert → das Loslassen ist kein Tipp mehr.
var _long_press_fired: bool = false
var _long_press_timer: Timer


func _ready() -> void:
	_grid = get_node("/root/GridManager") as GridState
	_economy = get_node("/root/EconomyManager") as EconomyLedger
	_progression = get_node("/root/ProgressionManager") as ProgressionCore
	_registry = get_node("/root/BuildingRegistry") as BuildingCatalog
	_game_state = get_node("/root/GameManager") as GameState
	_toast = get_node_or_null("/root/Toast") as ToastLayer

	_build_markers()

	_long_press_timer = Timer.new()
	_long_press_timer.one_shot = true
	_long_press_timer.timeout.connect(_on_long_press_timeout)
	add_child(_long_press_timer)

	var build_menu := get_node_or_null(build_menu_path) as BuildMenu
	if build_menu != null:
		build_menu.building_selected.connect(_on_building_selected)
	else:
		push_warning("BuildController: build_menu_path zeigt auf kein BuildMenu – Platzieren deaktiviert.")

	# Was den Bau blockieren kann, ändert sich auch ohne Zutun des Spielers
	# (Einnahmen-Tick, Kapazität durch einen Abriss, Level-Aufstieg). Der
	# Platzier-Zustand muss dann nachziehen.
	_game_state.money_changed.connect(_on_placement_condition_changed)
	_game_state.state_capacity_used_changed.connect(_on_placement_condition_changed)
	_game_state.state_capacity_max_changed.connect(_on_placement_condition_changed)
	_game_state.state_level_changed.connect(_on_placement_condition_changed)

	# Spielstand (HT-E20): gibt es einen, baut ihn der SaveManager über die
	# Rückrufe unten wieder auf – sonst startet ein frisches Spiel mit dem
	# Rathaus in der Mitte.
	var save := get_node_or_null("/root/SaveManager") as SaveLedger
	if save != null:
		save.register_world(self)
	if save != null and save.has_save():
		save.load_game()
	else:
		_place_initial_town_hall()


func _build_markers() -> void:
	_hover_material = _make_marker_material(color_free)
	_hover_marker = _make_marker_mesh(_hover_material)
	_hover_marker.name = "HoverMarker"
	_hover_marker.visible = false
	add_child(_hover_marker)

	_target_marker = _make_marker_mesh(_make_marker_material(color_target))
	_target_marker.name = "TargetMarker"
	_target_marker.visible = false
	add_child(_target_marker)

	_selection_marker = _make_marker_mesh(_make_marker_material(color_selection), SELECTION_SIZE)
	_selection_marker.name = "SelectionMarker"
	_selection_marker.visible = false
	add_child(_selection_marker)


# --- Rathaus (HT-E17) ------------------------------------------------------

## Stellt das einzigartige Rathaus beim Spielstart mittig ins Grid (2×2). Ohne
## Baukosten und ohne Kapazitätsprüfung – es ist die Quelle der Staatskapazität.
func _place_initial_town_hall() -> void:
	if building_scene == null:
		push_warning("BuildController: building_scene fehlt – kein Rathaus.")
		return

	var data := _registry.get_data(TOWN_HALL_ID)
	if data == null:
		push_warning("BuildController: kein Gebäudetyp '%s' – kein Rathaus." % TOWN_HALL_ID)
		return

	var origin := Vector2i(GridState.GRID_SIZE / 2, GridState.GRID_SIZE / 2) - TOWN_HALL_SIZE / 2

	var town_hall := building_scene.instantiate() as Building
	# Eigene Kopie wie beim normalen Platzieren (Level/Upgrades, HT-E16).
	town_hall.data = data.duplicate()
	_buildings_root.add_child(town_hall)
	town_hall.global_position = GridState.area_to_world(origin, TOWN_HALL_SIZE)

	if not _grid.occupy_area(origin, TOWN_HALL_SIZE, town_hall):
		push_warning("BuildController: Rathaus-Bereich %s nicht frei." % origin)
		town_hall.queue_free()


# --- Spielstand (HT-E20) ---------------------------------------------------
# Der SaveManager kennt die Szene nicht: er ruft `capture_buildings()` zum
# Sichern und `rebuild_from_save()` zum Laden. Das eigentliche Erzeugen und
# Einhängen der Gebäude-Knoten passiert nur hier.

## Grundriss eines Gebäudetyps in Zellen. Bewusst als Sonderfall (nur das
## Rathaus ist 2×2), passend zu `_place_initial_town_hall()`.
func _footprint_for(id: StringName) -> Vector2i:
	return TOWN_HALL_SIZE if id == TOWN_HALL_ID else Vector2i.ONE


## Serialisierbare Liste aller platzierten Gebäude: Typ-id, Ursprungszelle
## (kleinste Ecke) und Ausbaustufe.
func capture_buildings() -> Array:
	var entries: Array = []
	for node in _grid.get_all_buildings():
		var building := node as Building
		if building == null or building.data == null:
			continue
		entries.append(SaveLedger.building_entry(
			building.data.id, _origin_cell_of(node), building.data.level
		))
	return entries


## Kleinste belegte Zelle eines (ggf. mehrfeldigen) Gebäudes.
func _origin_cell_of(building: Node) -> Vector2i:
	var origin := Vector2i(GridState.GRID_SIZE, GridState.GRID_SIZE)
	for cell in _grid.get_occupied_cells():
		if _grid.get_building(cell) == building:
			origin.x = mini(origin.x, cell.x)
			origin.y = mini(origin.y, cell.y)
	return origin


## Entfernt alle Gebäude und baut sie aus den Spielstand-Einträgen neu auf.
## Jede Belegung stößt über `GridManager.cell_changed` die Neuberechnung der
## Fach-Manager an – Einkommensrate, Kapazität & Co. stellen sich damit von
## selbst wieder ein.
func rebuild_from_save(entries: Array) -> void:
	_clear_all_buildings()
	for entry in entries:
		_spawn_saved_building(entry)


## Setzt die Welt auf einen echten Erststart zurück (HT-80): alle Gebäude weg,
## Grid leer, das Start-Rathaus neu in der Mitte. Der SaveManager ruft das aus
## `new_game()` auf, nachdem er Ressourcen und Skills zurückgesetzt hat.
func reset_to_new_game() -> void:
	_clear_all_buildings()
	_place_initial_town_hall()


## Räumt Auswahl, Platzier-Modus und alle Gebäude-Knoten ab und leert das Grid.
func _clear_all_buildings() -> void:
	deselect()
	cancel_placement()

	for node in _grid.get_all_buildings():
		node.queue_free()
	_grid.reset_grid()


func _spawn_saved_building(entry: Dictionary) -> void:
	if building_scene == null:
		return

	var id := StringName(entry.get("id", ""))
	var data := _registry.get_data(id)
	if data == null:
		push_warning("BuildController: Spielstand kennt Gebäude '%s' nicht – übersprungen." % id)
		return

	var origin := SaveLedger.entry_origin(entry)
	var size := _footprint_for(id)

	var building := building_scene.instantiate() as Building
	var saved_data := data.duplicate()
	saved_data.level = maxi(1, int(entry.get("level", 1)))
	building.data = saved_data
	_buildings_root.add_child(building)
	building.global_position = GridState.area_to_world(origin, size)

	var placed := _grid.occupy_area(origin, size, building) if size != Vector2i.ONE \
		else _grid.occupy(origin, building)
	if not placed:
		push_warning("BuildController: Spielstand-Gebäude '%s' bei %s passt nicht – übersprungen." % [id, origin])
		building.queue_free()


func _process(_delta: float) -> void:
	_update_hover()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("build_demolish"):
		demolish_selected()
		return

	if event.is_action_pressed("build_upgrade"):
		upgrade_selected()
		return

	var touch := event as InputEventScreenTouch
	if touch != null:
		_handle_touch(touch)
		return

	var drag := event as InputEventScreenDrag
	if drag != null:
		_handle_touch_drag(drag)
		return

	if event is InputEventMouseMotion or event is InputEventMouseButton:
		# Zurück an der Maus (Editor/Desktop): Hover wieder erlauben.
		_pointer_is_touch = false

	var click := event as InputEventMouseButton
	if click != null and click.pressed:
		if click.button_index == MOUSE_BUTTON_LEFT:
			_on_primary_click(click.position)
			get_viewport().set_input_as_handled()
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			_on_secondary_click()


# --- Touch-Gesten (HT-83) ------------------------------------------------
# Maus-Emulation aus Touch ist projektweit abgeschaltet (`project.godot`),
# darum behandelt der Controller Finger explizit: kurzer Tipp = wählen /
# bestätigen (derselbe Pfad wie ein Linksklick), langer Druck = Kontextmenü,
# Bewegung über den Slop = die Geste gehört der Kamera (Pan/Pinch).

func _handle_touch(touch: InputEventScreenTouch) -> void:
	_pointer_is_touch = true

	if touch.pressed:
		if _touch_active:
			# Zweiter Finger: das wird ein Kamera-Pinch, kein Tipp.
			_cancel_touch_gesture()
			return
		_touch_active = true
		_touch_index = touch.index
		_touch_start_position = touch.position
		_touch_moved = false
		_long_press_fired = false
		_long_press_timer.start(long_press_seconds)
		return

	# Losgelassen.
	if not _touch_active or touch.index != _touch_index:
		return
	_long_press_timer.stop()
	var was_moved := _touch_moved
	var long_fired := _long_press_fired
	_touch_active = false
	_touch_index = -1
	if not was_moved and not long_fired:
		_on_primary_click(_touch_start_position)


func _handle_touch_drag(drag: InputEventScreenDrag) -> void:
	if not _touch_active or drag.index != _touch_index:
		return
	if is_tap(_touch_start_position.distance_to(drag.position), tap_slop_px):
		return
	# Der Finger ist gewandert – die Kamera pannt, der Controller hält still.
	_touch_moved = true
	_long_press_timer.stop()


func _cancel_touch_gesture() -> void:
	_touch_active = false
	_touch_index = -1
	_long_press_fired = false
	_long_press_timer.stop()


func _on_long_press_timeout() -> void:
	if not _touch_active or _touch_moved:
		return
	_long_press_fired = true
	_on_long_press(_touch_start_position)


## Langer Druck auf ein gebautes Gebäude: es auswählen und die `GameUi` bitten,
## das Kontextmenü am Finger zu öffnen. Im Platzier-Modus und auf freiem Boden
## bleibt der Long-Press ohne Wirkung.
func _on_long_press(screen_position: Vector2) -> void:
	if _placement_data != null:
		return
	var cell := _cell_at(screen_position)
	if cell == GridState.INVALID_CELL:
		return
	var building := _grid.get_building(cell) as Building
	if building == null:
		return
	select_building_at(cell)
	context_requested.emit(building, screen_position)


## Ob eine Berührung als Tipp zählt: der Finger ist unter `slop_px` geblieben
## (sonst ist es ein Kamera-Pan). Rein, seiteneffektfrei (getestet).
static func is_tap(travel_px: float, slop_px: float) -> bool:
	return travel_px <= slop_px


## Aktuell unter der Maus liegende Zelle (`INVALID_CELL`, wenn keine).
func get_hover_cell() -> Vector2i:
	return _hover_cell


# --- Hover --------------------------------------------------------------

## Das Hover-Highlight zeigt frei/belegt und ist nur im Platzier-Modus sinnvoll –
## außerhalb wäre es Rauschen (und auf Touch gibt es ohnehin kein Hover).
func _update_hover() -> void:
	# Auf Touch gibt es kein Hover – der Zeiger ist ein Finger, die Maus-Position
	# steht still. Das Platzier-Overlay (HT-65) trägt dort die Bestätigung.
	if _pointer_is_touch:
		_hover_marker.visible = false
		return

	_hover_cell = _cell_at(get_viewport().get_mouse_position())

	if _placement_data == null or _hover_cell == GridState.INVALID_CELL:
		_hover_marker.visible = false
		return

	_hover_marker.visible = true
	_hover_marker.global_position = GridState.cell_to_world(_hover_cell) + Vector3.UP * HOVER_LIFT
	_hover_material.albedo_color = color_free if _grid.is_free(_hover_cell) else color_occupied


## Raycast Kamera -> Boden für einen Bildschirmpunkt, Trefferpunkt -> Zelle.
## `INVALID_CELL` bei Fehlschlag.
##
## Klicks rechnen ihre **eigene** Position um statt die Hover-Zelle des letzten
## Frames zu nehmen: auf Touch springt der Finger zwischen zwei Frames, und ein
## Bau auf der falschen Zelle wäre nicht mehr zu erklären.
func _cell_at(screen_position: Vector2) -> Vector2i:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return GridState.INVALID_CELL

	var from := camera.project_ray_origin(screen_position)
	var to := from + camera.project_ray_normal(screen_position) * 1000.0

	var query := PhysicsRayQueryParameters3D.create(from, to, ground_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return GridState.INVALID_CELL
	return GridState.world_to_cell(hit["position"])


# --- Klicks ---------------------------------------------------------------

func _on_primary_click(screen_position: Vector2) -> void:
	_hover_cell = _cell_at(screen_position)
	if _hover_cell == GridState.INVALID_CELL:
		return

	if _placement_data != null:
		set_target_cell(_hover_cell)
		return

	if _grid.is_free(_hover_cell):
		deselect()
	else:
		select_building_at(_hover_cell)


## Rechtsklick ist der Rückwärtsgang: erst den Platzier-Modus verlassen, sonst
## die Auswahl aufheben.
func _on_secondary_click() -> void:
	if _placement_data != null:
		cancel_placement()
	else:
		deselect()


# --- Platzier-Modus (HT-65) -----------------------------------------------

## Startet den Platzier-Modus für einen Gebäudetyp. `null` beendet ihn.
func start_placement(data: BuildingData) -> void:
	if data == null:
		cancel_placement()
		return

	deselect()
	_placement_data = data
	_set_target(GridState.INVALID_CELL)
	placement_changed.emit(data)
	_update_placement_status()


## Beendet den Platzier-Modus (Abbrechen-Button, Rechtsklick, Auswahl eines
## Gebäudes in der Welt).
func cancel_placement() -> void:
	if _placement_data == null:
		return
	_placement_data = null
	_set_target(GridState.INVALID_CELL)
	_hover_marker.visible = false
	placement_changed.emit(null)
	_update_placement_status()


## Der Gebäudetyp im Platzier-Modus (`null`, wenn keiner aktiv ist).
func get_placement_data() -> BuildingData:
	return _placement_data


## Wählt die Zelle, auf der beim Bestätigen gebaut wird.
func set_target_cell(cell: Vector2i) -> void:
	if _placement_data == null:
		return
	_set_target(cell)
	_update_placement_status()


## Die aktuell markierte Zielzelle.
func get_target_cell() -> Vector2i:
	return _target_cell


## Was dem Bau an der markierten Zelle gerade im Weg steht – oder `PLACEMENT_OK`.
## Die Reihenfolge der Prüfungen entspricht der Reihenfolge, in der der Spieler
## sie beheben würde: erst eine Zelle, dann die Freischaltung, dann die
## Ressourcen.
func get_placement_status() -> StringName:
	if _placement_data == null or not GridState.is_valid_cell(_target_cell):
		return PLACEMENT_NO_TARGET
	if not _grid.is_free(_target_cell):
		return PLACEMENT_OCCUPIED
	if _placement_data.unlock_level > _game_state.state_level:
		return PLACEMENT_LOCKED
	if not _economy.can_afford(_placement_data.get_cost()):
		return PLACEMENT_NO_MONEY
	if not _progression.has_capacity_for(_placement_data.get_state_capacity_cost()):
		return PLACEMENT_NO_CAPACITY
	return PLACEMENT_OK


## Baut das aktive Gebäude auf der markierten Zelle. Liefert `true` bei Erfolg;
## sonst erklärt ein Toast, was fehlt. Der Platzier-Modus bleibt danach aktiv,
## nur die Zielmarkierung wird zurückgesetzt – so lassen sich mehrere Gebäude
## hintereinander setzen.
func confirm_placement() -> bool:
	if building_scene == null:
		push_warning("BuildController: building_scene ist nicht gesetzt – nichts zu platzieren.")
		return false

	var status: StringName = get_placement_status()
	if status != PLACEMENT_OK:
		_notify_placement_blocked(status)
		return false

	var cell: Vector2i = _target_cell
	var building := building_scene.instantiate() as Building
	# Jede Instanz bekommt eine eigene Kopie, damit Pro-Gebäude-Zustände
	# (Level, Upgrades – HT-E16) nicht die geteilte Katalog-Resource verändern.
	building.data = _placement_data.duplicate()
	_buildings_root.add_child(building)
	building.global_position = GridState.cell_to_world(cell)

	if not _grid.occupy(cell, building):
		building.queue_free()
		return false

	# Erst nach erfolgreicher Belegung abbuchen; die Prüfung oben stellt sicher,
	# dass das Geld reicht.
	_economy.spend(_placement_data.get_cost())
	_set_target(GridState.INVALID_CELL)
	_update_placement_status()
	return true


func _set_target(cell: Vector2i) -> void:
	_target_cell = cell
	var valid: bool = GridState.is_valid_cell(cell)
	_target_marker.visible = valid
	if valid:
		_target_marker.global_position = GridState.cell_to_world(cell) + Vector3.UP * TARGET_LIFT


func _update_placement_status() -> void:
	var status: StringName = get_placement_status()
	if status == _last_status:
		return
	_last_status = status
	placement_status_changed.emit(status)


func _on_placement_condition_changed(_value: Variant) -> void:
	if _placement_data != null:
		_update_placement_status()


func _on_building_selected(data: BuildingData) -> void:
	start_placement(data)


## Toast für den Fall, dass der Spieler trotz gesperrtem Button baut (Tastatur,
## Doppeltipp im selben Frame). Der Regelfall ist der Hinweis in der
## Platzier-Leiste – der Toast ist die Rückfallebene.
func _notify_placement_blocked(status: StringName) -> void:
	if _toast == null or _placement_data == null:
		return
	var name_text: String = _placement_data.display_name
	match status:
		PLACEMENT_OCCUPIED:
			_toast.show_message("Dieses Feld ist schon belegt")
		PLACEMENT_LOCKED:
			_toast.show_message("%s braucht Staatslevel %d" % [name_text, _placement_data.unlock_level])
		PLACEMENT_NO_MONEY:
			_toast.show_message("Nicht genug Geld für %s (%.0f)" % [name_text, _placement_data.get_cost()])
		PLACEMENT_NO_CAPACITY:
			_toast.show_message(
				"Nicht genug Staatskapazität für %s (%d)"
				% [name_text, _placement_data.get_state_capacity_cost()]
			)
		_:
			_toast.show_message("Zuerst ein freies Feld antippen")


# --- Auswahl --------------------------------------------------------------

## Wählt das Gebäude auf `cell` aus (Tipp in der Welt). Eine leere oder
## ungültige Zelle lässt die Auswahl unverändert.
func select_building_at(cell: Vector2i) -> void:
	var building := _grid.get_building(cell) as Building
	if building == null:
		return
	_selected_building = building
	_selected_cell = cell
	_selection_marker.visible = true
	_selection_marker.global_position = GridState.cell_to_world(cell) + Vector3.UP * SELECTION_LIFT
	selection_changed.emit(building)


## Hebt die Auswahl auf. Feuert nur, wenn vorher etwas ausgewählt war.
func deselect() -> void:
	if _selected_building == null:
		return
	_selected_building = null
	_selected_cell = GridState.INVALID_CELL
	_selection_marker.visible = false
	selection_changed.emit(null)


## Das ausgewählte Gebäude (`null`, wenn keins ausgewählt ist).
func get_selected_building() -> Building:
	return _selected_building as Building


# --- Abreißen (HT-68) -----------------------------------------------------

## Reißt das ausgewählte Gebäude ab und erstattet `refund_ratio` der Baukosten.
## Einzigartige Gebäude (Rathaus, HT-E17) prallen mit Hinweis ab.
func demolish_selected() -> bool:
	if _selected_building == null or not GridState.is_valid_cell(_selected_cell):
		return false

	var building := _selected_building as Building
	if building != null and building.data != null and not building.data.demolishable:
		if _toast != null:
			_toast.show_message("%s kann nicht abgerissen werden" % building.data.display_name)
		return false

	var refund := _building_cost(_selected_building) * refund_ratio
	_economy.earn(refund)

	_grid.free_cell(_selected_cell)
	_selected_building.queue_free()
	deselect()
	return true


# --- Ausbauen (HT-E16 / HT-67) --------------------------------------------

## Baut das ausgewählte Gebäude eine Stufe aus: prüft die höchste Stufe, das Geld
## (`get_next_upgrade_cost`) und den zusätzlichen Staatskapazitäts-Bedarf, bucht
## dann ab und stößt über `GridManager.notify_building_changed()` die
## Neuberechnung aller Fach-Manager an. Das Rathaus (nicht abreißbar) ist
## ausdrücklich ausbaubar – so wächst der Staatslevel-Sockel (HT-E15).
##
## Derselbe Pfad für die Taste U und den Ausbauen-Button im Gebäude-Panel.
func upgrade_selected() -> bool:
	if _selected_building == null or not GridState.is_valid_cell(_selected_cell):
		return false

	var building := _selected_building as Building
	if building == null or building.data == null:
		return false

	var data := building.data
	if not data.can_upgrade():
		_notify("%s ist auf der höchsten Stufe (%d)" % [data.display_name, data.effective_max_level()])
		return false

	var price := data.get_next_upgrade_cost()
	if not _economy.can_afford(price):
		_notify("Nicht genug Geld für den Ausbau von %s (%.0f)" % [data.display_name, price])
		return false

	var extra_capacity := data.capacity_cost_delta_for_next_level()
	if extra_capacity > 0 and not _progression.has_capacity_for(extra_capacity):
		_notify("Nicht genug Staatskapazität für den Ausbau von %s (+%d)" % [data.display_name, extra_capacity])
		return false

	_economy.spend(price)
	building.upgrade()
	_grid.notify_building_changed(_selected_cell)
	_notify("%s auf Stufe %d ausgebaut" % [data.display_name, data.level])
	return true


func _notify(message: String) -> void:
	if _toast != null:
		_toast.show_message(message)


## Baukosten eines Gebäudes (aus seiner `BuildingData`). Grundlage für die
## Abriss-Erstattung über den `EconomyManager` (HT-E6).
func _building_cost(building: Node) -> float:
	if building is Building:
		return (building as Building).get_cost()
	return 0.0


# --- Marker-Aufbau ----------------------------------------------------

func _make_marker_mesh(material: StandardMaterial3D, size: float = GridState.CELL_SIZE) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size, size)
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


func _make_marker_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
