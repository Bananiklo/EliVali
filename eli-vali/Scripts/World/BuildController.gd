extends Node3D
class_name BuildController
## Maus-Interaktion fürs Bauen: Hover-Highlight, Platzieren, Auswählen, Abreißen.
##
## Der Controller schießt jeden Frame einen Raycast von der Kamera durch die
## Maus auf den Boden-Collider und bestimmt daraus die Grid-Zelle:
##  - markiert sie mit einem Highlight (grün = frei, rot = belegt),
##  - Linksklick auf eine freie Zelle setzt das im Bau-Menü aktive Gebäude,
##    sofern Geld (HT-E6) und freie Staatskapazität (HT-E13) reichen,
##  - Linksklick auf eine belegte Zelle wählt das Gebäude aus (gelbe Markierung),
##  - Rechtsklick hebt die Auswahl auf,
##  - Aktion `build_demolish` reißt das ausgewählte Gebäude ab und gibt die
##    Zelle wieder frei; ein Anteil der Baukosten (`refund_ratio`) wird
##    erstattet.
##
## Alle Grid-Daten liegen im GridManager; dieser Controller ändert nur die
## Szene und ruft die GridManager-API auf.

## Generische Gebäude-Szene (`Building.tscn`), die auf eine freie Zelle gesetzt
## und mit der aktiven `BuildingData` bestückt wird.
@export var building_scene: PackedScene

## Bau-Leiste, deren Auswahl das aktive Gebäude bestimmt. Ohne Menü wird nichts
## platziert.
@export var build_menu_path: NodePath

## Anteil der Baukosten, der beim Abreißen erstattet wird (0 = keine Erstattung).
@export_range(0.0, 1.0, 0.01) var refund_ratio: float = 0.0

## Physik-Maske für den Boden-Raycast (der Boden liegt auf Layer 1).
@export_flags_3d_physics var ground_mask: int = 1

## Farbe des Highlights über einer freien bzw. belegten Zelle und der Auswahl.
@export var color_free: Color = Color(0.3, 0.9, 0.4, 0.4)
@export var color_occupied: Color = Color(0.95, 0.35, 0.3, 0.4)
@export var color_selection: Color = Color(0.98, 0.82, 0.2, 0.85)

# Höhenversatz der Marker über dem Boden gegen Z-Fighting. Die Auswahl liegt
# minimal höher als das Hover-Highlight.
const HOVER_LIFT: float = 0.02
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

# Gebäudetyp, der beim nächsten Linksklick platziert wird. Kommt aus dem
# Bau-Menü; `null`, solange nichts gewählt ist.
var _active_data: BuildingData = null

var _hover_marker: MeshInstance3D
var _hover_material: StandardMaterial3D
var _selection_marker: MeshInstance3D


func _ready() -> void:
	_grid = get_node("/root/GridManager") as GridState
	_economy = get_node("/root/EconomyManager") as EconomyLedger
	_progression = get_node("/root/ProgressionManager") as ProgressionCore
	_registry = get_node("/root/BuildingRegistry") as BuildingCatalog
	_game_state = get_node("/root/GameManager") as GameState
	_toast = get_node_or_null("/root/Toast") as ToastLayer

	_hover_material = _make_marker_material(color_free)
	_hover_marker = _make_marker_mesh(_hover_material)
	_hover_marker.name = "HoverMarker"
	_hover_marker.visible = false
	add_child(_hover_marker)

	_selection_marker = _make_marker_mesh(_make_marker_material(color_selection), SELECTION_SIZE)
	_selection_marker.name = "SelectionMarker"
	_selection_marker.visible = false
	add_child(_selection_marker)

	var build_menu := get_node_or_null(build_menu_path) as BuildMenu
	if build_menu != null:
		build_menu.building_selected.connect(_on_building_selected)
		_active_data = build_menu.get_selected_data()
	else:
		push_warning("BuildController: build_menu_path zeigt auf kein BuildMenu – Platzieren deaktiviert.")

	_place_initial_town_hall()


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


func _process(_delta: float) -> void:
	_update_hover()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("build_demolish"):
		_demolish_selected()
		return

	if event.is_action_pressed("build_upgrade"):
		_upgrade_selected()
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_on_primary_click()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_deselect()


## Aktuell unter der Maus liegende Zelle (`INVALID_CELL`, wenn keine).
func get_hover_cell() -> Vector2i:
	return _hover_cell


# --- Hover --------------------------------------------------------------

func _update_hover() -> void:
	_hover_cell = _raycast_cell()

	if _hover_cell == GridState.INVALID_CELL:
		_hover_marker.visible = false
		return

	_hover_marker.visible = true
	_hover_marker.global_position = GridState.cell_to_world(_hover_cell) + Vector3.UP * HOVER_LIFT
	_hover_material.albedo_color = color_free if _grid.is_free(_hover_cell) else color_occupied


## Raycast Kamera -> Boden, Trefferpunkt -> Zelle. `INVALID_CELL` bei Fehlschlag.
func _raycast_cell() -> Vector2i:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return GridState.INVALID_CELL

	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var to := from + camera.project_ray_normal(mouse) * 1000.0

	var query := PhysicsRayQueryParameters3D.create(from, to, ground_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return GridState.INVALID_CELL
	return GridState.world_to_cell(hit["position"])


# --- Platzieren / Auswählen -------------------------------------------

func _on_primary_click() -> void:
	if _hover_cell == GridState.INVALID_CELL:
		return
	if _grid.is_free(_hover_cell):
		_place_building(_hover_cell)
	else:
		_select_building(_hover_cell)


func _place_building(cell: Vector2i) -> void:
	if not _grid.is_free(cell):
		return
	if building_scene == null:
		push_warning("BuildController: building_scene ist nicht gesetzt.")
		return
	if _active_data == null:
		return
	if _active_data.unlock_level > _game_state.state_level:
		_notify_locked(_active_data)
		return
	if not _economy.can_afford(_active_data.cost):
		_notify_too_expensive(_active_data)
		return
	if not _progression.has_capacity_for(_active_data.state_capacity_cost):
		_notify_no_capacity(_active_data)
		return

	var building := building_scene.instantiate() as Building
	# Jede Instanz bekommt eine eigene Kopie, damit spätere Pro-Gebäude-Zustände
	# (Level, Upgrades – HT-E16) nicht die geteilte Katalog-Resource verändern.
	building.data = _active_data.duplicate()
	_buildings_root.add_child(building)
	building.global_position = GridState.cell_to_world(cell)
	if not _grid.occupy(cell, building):
		building.queue_free()
		return
	# Erst nach erfolgreicher Belegung abbuchen; die Prüfung oben stellt sicher,
	# dass das Geld reicht.
	_economy.spend(_active_data.cost)


## Zeigt dem Spieler, dass der aktive Gebäudetyp gerade nicht bezahlbar ist.
func _notify_too_expensive(data: BuildingData) -> void:
	if _toast != null:
		_toast.show_message("Nicht genug Geld für %s (%.0f)" % [data.display_name, data.cost])


## Zeigt dem Spieler, dass die freie Staatskapazität für den aktiven Gebäudetyp
## nicht reicht (HT-46/#62) – Hinweis: das Rathaus upgraden (HT-E16).
func _notify_no_capacity(data: BuildingData) -> void:
	if _toast != null:
		_toast.show_message("Nicht genug Staatskapazität für %s (%d)" % [data.display_name, data.state_capacity_cost])


## Zeigt dem Spieler, dass der aktive Gebäudetyp erst ab einem höheren
## Staatslevel baubar ist (HT-52/#68).
func _notify_locked(data: BuildingData) -> void:
	if _toast != null:
		_toast.show_message("%s braucht Staatslevel %d" % [data.display_name, data.unlock_level])


func _on_building_selected(data: BuildingData) -> void:
	_active_data = data


func _select_building(cell: Vector2i) -> void:
	var building := _grid.get_building(cell) as Node3D
	if building == null:
		return
	_selected_building = building
	_selected_cell = cell
	_selection_marker.visible = true
	_selection_marker.global_position = GridState.cell_to_world(cell) + Vector3.UP * SELECTION_LIFT
	_notify_selected(building as Building)


## Kurzer Hinweis, was mit dem ausgewählten Gebäude möglich ist: aktuelle Stufe
## und – falls ausbaubar – der Preis fürs nächste Upgrade (HT-E16).
func _notify_selected(building: Building) -> void:
	if _toast == null or building == null or building.data == null:
		return
	var data := building.data
	if data.can_upgrade():
		_toast.show_message("%s – Stufe %d/%d · Ausbau: %.0f (U)" % [
			data.display_name, data.level, data.max_level, data.get_next_upgrade_cost()
		])
	else:
		_toast.show_message("%s – Stufe %d/%d (höchste Stufe)" % [
			data.display_name, data.level, data.max_level
		])


func _deselect() -> void:
	_selected_building = null
	_selected_cell = GridState.INVALID_CELL
	_selection_marker.visible = false


# --- Abreißen ---------------------------------------------------------

func _demolish_selected() -> void:
	if _selected_building == null or not GridState.is_valid_cell(_selected_cell):
		return

	# Einzigartige Gebäude (Rathaus, HT-E17) lassen sich nicht abreißen, nur
	# ausbauen (HT-E16).
	var building := _selected_building as Building
	if building != null and building.data != null and not building.data.demolishable:
		if _toast != null:
			_toast.show_message("%s kann nicht abgerissen werden" % building.data.display_name)
		return

	var refund := _building_cost(_selected_building) * refund_ratio
	_economy.earn(refund)

	_grid.free_cell(_selected_cell)
	_selected_building.queue_free()
	_deselect()


# --- Ausbauen (HT-E16) ----------------------------------------------------

## Baut das ausgewählte Gebäude eine Stufe aus (Aktion `build_upgrade`, Taste U):
## prüft die höchste Stufe, das Geld (`get_next_upgrade_cost`) und den
## zusätzlichen Staatskapazitäts-Bedarf, bucht dann ab und stößt über
## `GridManager.notify_building_changed()` die Neuberechnung aller Fach-Manager
## an. Das Rathaus (nicht abreißbar) ist ausdrücklich ausbaubar – so wächst der
## Staatslevel-Sockel (HT-E15).
func _upgrade_selected() -> void:
	if _selected_building == null or not GridState.is_valid_cell(_selected_cell):
		return

	var building := _selected_building as Building
	if building == null or building.data == null:
		return

	var data := building.data
	if not data.can_upgrade():
		if _toast != null:
			_toast.show_message("%s ist auf der höchsten Stufe (%d)" % [data.display_name, data.max_level])
		return

	var price := data.get_next_upgrade_cost()
	if not _economy.can_afford(price):
		if _toast != null:
			_toast.show_message("Nicht genug Geld für den Ausbau von %s (%.0f)" % [data.display_name, price])
		return

	var extra_capacity := data.capacity_cost_delta_for_next_level()
	if extra_capacity > 0 and not _progression.has_capacity_for(extra_capacity):
		if _toast != null:
			_toast.show_message("Nicht genug Staatskapazität für den Ausbau von %s (+%d)" % [data.display_name, extra_capacity])
		return

	_economy.spend(price)
	building.upgrade()
	_grid.notify_building_changed(_selected_cell)

	if _toast != null:
		_toast.show_message("%s auf Stufe %d ausgebaut" % [data.display_name, data.level])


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
