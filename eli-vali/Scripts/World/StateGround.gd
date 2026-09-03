extends StaticBody3D
class_name StateGround
## Leeres, begrenztes Staatsgebiet: flacher Boden mit Collider und sichtbarem Rand.
##
## Der Boden ist die reine Grundlage für Grid und Platzieren – keine Deko. Mesh,
## Kollision und Randmarkierung werden zur Laufzeit aus einem einzigen Wert
## (`area_size`) erzeugt, damit die Fläche datengetrieben konfigurierbar bleibt
## und exakt zur Grid-Größe passt.
##
## Der Collider liegt auf Physik-Layer 1. Spätere Systeme (Platzieren, Hover)
## schießen einen Raycast von oben auf genau diese Maske.
##
## Liefert eine externe Map die Optik (in `World.tscn` die `citybuildkarte.glb`),
## wird `show_visuals` abgeschaltet: Mesh und Randrahmen verschwinden, der
## Raycast-Collider bleibt.

## Kantenlänge des quadratischen Baugebiets in Welt-Einheiten. Entspricht dem
## 12x12-Grid mit Zellen von je einer Einheit.
@export var area_size: float = 10.0:
	set(value):
		area_size = maxf(1.0, value)
		if is_inside_tree():
			_rebuild()

## Sichtbare Breite der Randbalken.
@export var border_width: float = 0.15

## Höhe der Randbalken über dem Boden.
@export var border_height: float = 0.2

## Zeigt Boden-Mesh und Randrahmen an. Aus, wenn eine externe Map (z. B.
## `citybuildkarte.glb`) die Optik liefert und `StateGround` nur noch den
## Raycast-Collider auf Physik-Layer 1 beisteuert.
@export var show_visuals: bool = true:
	set(value):
		show_visuals = value
		if is_inside_tree():
			_apply_visuals()

# Physik-Layer des Bodens. Raycasts fürs Platzieren fragen genau diesen Layer ab.
const GROUND_COLLISION_LAYER := 1

# Gruppenname, über den andere Systeme (z. B. die Kamera-Begrenzung) den Boden
# finden, ohne einen festen Szenenpfad zu kennen.
const GROUP_NAME := "state_ground"

var _mesh_instance: MeshInstance3D
var _collision_shape: CollisionShape3D
var _border: Node3D


func _ready() -> void:
	add_to_group(GROUP_NAME)
	collision_layer = GROUND_COLLISION_LAYER
	collision_mask = 0
	_rebuild()
	_apply_visuals()


## Halbe Kantenlänge des Gebiets. Praktisch fürs Clampen von Positionen auf die
## Staatsgrenze.
func get_area_extent() -> float:
	return area_size * 0.5


## Baut Boden-Mesh, Collider und Randrahmen anhand der aktuellen Gebietsgröße neu.
func _rebuild() -> void:
	_ensure_nodes()

	var plane := PlaneMesh.new()
	plane.size = Vector2(area_size, area_size)

	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.36, 0.40, 0.34)
	ground_material.roughness = 1.0
	plane.material = ground_material
	_mesh_instance.mesh = plane

	var box := BoxShape3D.new()
	# Dünne Platte knapp unter der Oberfläche: Raycasts von oben treffen sicher,
	# ohne dass der Collider spürbar über den Boden hinausragt.
	box.size = Vector3(area_size, 0.1, area_size)
	_collision_shape.shape = box
	_collision_shape.position = Vector3(0.0, -0.05, 0.0)

	_rebuild_border()
	_apply_visuals()


## Blendet Boden-Mesh und Randrahmen je nach `show_visuals` ein oder aus. Der
## Collider bleibt immer aktiv, damit die Bau-Raycasts weiter treffen.
func _apply_visuals() -> void:
	if _mesh_instance != null:
		_mesh_instance.visible = show_visuals
	if _border != null:
		_border.visible = show_visuals


func _ensure_nodes() -> void:
	if _mesh_instance == null:
		_mesh_instance = MeshInstance3D.new()
		_mesh_instance.name = "GroundMesh"
		add_child(_mesh_instance)
	if _collision_shape == null:
		_collision_shape = CollisionShape3D.new()
		_collision_shape.name = "GroundCollision"
		add_child(_collision_shape)
	if _border == null:
		_border = Node3D.new()
		_border.name = "Border"
		add_child(_border)


func _rebuild_border() -> void:
	for child in _border.get_children():
		child.queue_free()

	var half := area_size * 0.5
	var length := area_size + border_width

	var border_material := StandardMaterial3D.new()
	border_material.albedo_color = Color(0.95, 0.85, 0.35)
	border_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Je zwei Balken entlang X und Z bilden den Rahmen des Baugebiets.
	var bars := [
		{"size": Vector3(length, border_height, border_width), "pos": Vector3(0.0, border_height * 0.5, -half)},
		{"size": Vector3(length, border_height, border_width), "pos": Vector3(0.0, border_height * 0.5, half)},
		{"size": Vector3(border_width, border_height, length), "pos": Vector3(-half, border_height * 0.5, 0.0)},
		{"size": Vector3(border_width, border_height, length), "pos": Vector3(half, border_height * 0.5, 0.0)},
	]
	for bar in bars:
		var mesh_instance := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = bar["size"]
		bar_mesh.material = border_material
		mesh_instance.mesh = bar_mesh
		mesh_instance.position = bar["pos"]
		_border.add_child(mesh_instance)
