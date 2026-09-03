extends Node3D
class_name Building
## Generisches Gebäude für die Szene. Statt pro Gebäudetyp eine eigene Szene zu
## bauen, referenziert diese eine Szene eine `BuildingData`-Resource und bezieht
## Darstellung und Kennwerte daraus.
##
## Der BuildController instanziiert `Building.tscn`, weist `data` zu und stellt
## das Gebäude ins Grid. Andere Systeme (Wirtschaft, Bevölkerung) hängen sich an
## `data_assigned` und lesen die Kennwerte aus `data`.

## Feuert, sobald `data` gesetzt und die Darstellung aufgebaut ist.
signal data_assigned(data: BuildingData)

## Kantenlänge des Platzhalter-Würfels, wenn eine BuildingData kein Mesh mitbringt.
const FALLBACK_MESH_SIZE: float = 0.8

# Backing-Feld für die `data`-Property (gleiches Muster wie GameState), damit der
# Setter sich nicht selbst aufruft.
var _data: BuildingData = null

@onready var _mesh_instance: MeshInstance3D = $Mesh

# Instanz von `data.model_scene` (z. B. HausLvl1.glb). `null`, solange die
# BuildingData kein Modell mitbringt und stattdessen der Platzhalter über
# `_mesh_instance` dargestellt wird.
var _model_instance: Node3D = null


## Die zugewiesene Gebäude-Beschreibung. Neuzuweisung baut die Darstellung neu
## auf (praktisch für die Editor-Vorschau und spätere Upgrades).
var data: BuildingData:
	get:
		return _data
	set(value):
		if value == _data:
			return
		_data = value
		if is_node_ready():
			_apply_data()


func _ready() -> void:
	_apply_data()


## Baukosten dieses Gebäudes (0, wenn keine Daten gesetzt sind). Der
## BuildController nutzt den Wert für die Abriss-Erstattung.
func get_cost() -> float:
	return _data.cost if _data != null else 0.0


func _apply_data() -> void:
	_clear_model()

	if _data == null:
		_mesh_instance.mesh = null
		return

	if _data.model_scene != null:
		_apply_model(_data.model_scene, _data.model_scale)
	else:
		_apply_placeholder_mesh()

	data_assigned.emit(_data)


## Baut die Darstellung aus einer Modell-Szene (z. B. `HausLvl1.glb`) auf.
## Anders als der Platzhalter bekommt das Modell KEIN `material_override` –
## seine mitgebrachten Materialien bleiben erhalten. Die Modelle sitzen mit
## ihrer Unterkante bereits bei y = 0, daher genügt eine reine Skalierung.
func _apply_model(scene: PackedScene, model_scale: float) -> void:
	_mesh_instance.mesh = null

	_model_instance = scene.instantiate() as Node3D
	_model_instance.name = "Model"
	_model_instance.position = Vector3.ZERO
	_model_instance.scale = Vector3.ONE * model_scale
	add_child(_model_instance)


## Platzhalter-Darstellung: `data.mesh` (oder ein Würfel, falls keins gesetzt
## ist) in `data.mesh_color` eingefärbt.
func _apply_placeholder_mesh() -> void:
	var mesh: Mesh = _data.mesh
	if mesh == null:
		var box := BoxMesh.new()
		box.size = Vector3.ONE * FALLBACK_MESH_SIZE
		mesh = box

	_mesh_instance.mesh = mesh

	var material := StandardMaterial3D.new()
	material.albedo_color = _data.mesh_color
	material.roughness = 0.9
	_mesh_instance.material_override = material

	# Mesh so anheben, dass seine Unterkante auf dem Boden (y = 0) aufsitzt.
	var local_aabb := mesh.get_aabb()
	_mesh_instance.position = Vector3(0.0, -local_aabb.position.y, 0.0)


## Entfernt eine zuvor instanziierte Modell-Szene (z. B. bei Neuzuweisung von
## `data` in der Editor-Vorschau).
func _clear_model() -> void:
	if _model_instance != null:
		_model_instance.queue_free()
		_model_instance = null
