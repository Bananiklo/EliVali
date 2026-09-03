extends Node3D
class_name BuildController
## Maus-Interaktion fürs Bauen – Hover-Highlight und Platzieren.
##
## Der Controller schießt jeden Frame einen Raycast von der Kamera durch die
## Maus auf den Boden-Collider, bestimmt daraus die Grid-Zelle und markiert sie
## mit einem Highlight-Mesh (grün = frei, rot = belegt). Linksklick auf eine
## freie Zelle setzt ein Platzhalter-Gebäude und meldet die Zelle im
## GridManager als belegt.
##
## Alle Grid-Daten liegen im GridManager; dieser Controller ändert nur die
## Szene und ruft die GridManager-API auf.

## Platzhalter-Szene, die auf eine freie Zelle gesetzt wird.
@export var building_scene: PackedScene

## Physik-Maske für den Boden-Raycast (der Boden liegt auf Layer 1).
@export_flags_3d_physics var ground_mask: int = 1

## Farbe des Highlights über einer freien bzw. belegten Zelle.
@export var color_free: Color = Color(0.3, 0.9, 0.4, 0.4)
@export var color_occupied: Color = Color(0.95, 0.35, 0.3, 0.4)

# Kleiner Höhenversatz, damit die Marker nicht mit dem Boden z-fighten.
const HOVER_LIFT: float = 0.02

@onready var _buildings_root: Node3D = %Buildings

var _grid: GridState
var _hover_cell: Vector2i = GridState.INVALID_CELL

var _hover_marker: MeshInstance3D
var _hover_material: StandardMaterial3D


func _ready() -> void:
	_grid = get_node("/root/GridManager") as GridState
	_hover_material = _make_marker_material(color_free)
	_hover_marker = _make_marker_mesh(_hover_material)
	_hover_marker.name = "HoverMarker"
	_hover_marker.visible = false
	add_child(_hover_marker)


func _process(_delta: float) -> void:
	_update_hover()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_on_primary_click()
		get_viewport().set_input_as_handled()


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


# --- Platzieren --------------------------------------------------------

func _on_primary_click() -> void:
	if _hover_cell == GridState.INVALID_CELL:
		return
	if _grid.is_free(_hover_cell):
		_place_building(_hover_cell)


func _place_building(cell: Vector2i) -> void:
	if not _grid.is_free(cell):
		return
	if building_scene == null:
		push_warning("BuildController: building_scene ist nicht gesetzt.")
		return

	var building := building_scene.instantiate() as Node3D
	_buildings_root.add_child(building)
	building.global_position = GridState.cell_to_world(cell)
	_grid.occupy(cell, building)


# --- Marker-Aufbau ----------------------------------------------------

func _make_marker_mesh(material: StandardMaterial3D) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(GridState.CELL_SIZE, GridState.CELL_SIZE)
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
