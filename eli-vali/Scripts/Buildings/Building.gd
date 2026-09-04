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

## Feuert nach einem erfolgreichen Ausbau (HT-E16). `level` ist die neue Stufe.
signal upgraded(level: int)

## Dauer des kurzen „Pop"-Effekts beim Ausbau in Sekunden.
const UPGRADE_POP_SECONDS: float = 0.28

## Überzeichnung der Darstellung zu Beginn des „Pop"-Effekts (1.18 = +18 %).
const UPGRADE_POP_OVERSHOOT: float = 1.18

## Kantenlänge des Platzhalter-Würfels, wenn eine BuildingData kein Mesh mitbringt.
const FALLBACK_MESH_SIZE: float = 0.8

# Backing-Feld für die `data`-Property (gleiches Muster wie GameState), damit der
# Setter sich nicht selbst aufruft.
var _data: BuildingData = null

@onready var _mesh_instance: MeshInstance3D = $Mesh

# Halter-Knoten (`Node3D`) für das aktuelle Level-Modell. Sitzt immer im
# Building-Ursprung (= Zell- bzw. 2×2-Mittelpunkt) und trägt die Skalierung; das
# eigentliche GLB hängt als Kind darin und wird über seine Bounding-Box mittig
# ausgerichtet. `null`, solange die BuildingData kein Modell mitbringt und
# stattdessen der Platzhalter über `_mesh_instance` dargestellt wird.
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
	return _data.get_cost() if _data != null else 0.0


## Baut das Gebäude eine Stufe aus (HT-E16): erhöht `data.level`, baut die
## Darstellung neu auf (ggf. größeres Modell, größere Skalierung) und spielt
## einen kurzen Effekt. Kosten, Bezahlbarkeit und Kapazität prüft der Aufrufer
## (BuildController); hier passiert nur die reine Zustandsänderung.
func upgrade() -> void:
	if _data == null:
		return
	_data.level += 1
	if is_node_ready():
		_apply_data()
		_play_upgrade_pop()
	upgraded.emit(_data.level)


func _apply_data() -> void:
	_clear_model()

	if _data == null:
		_mesh_instance.mesh = null
		return

	var model_scene := _data.model_scene_for_level()
	if model_scene != null:
		_apply_model(model_scene, _data.model_scale * _data.level_visual_scale())
	else:
		_apply_placeholder_mesh()

	data_assigned.emit(_data)


## Baut die Darstellung aus einer Modell-Szene (z. B. `HausLvl1.glb`) auf.
## Anders als der Platzhalter bekommt das Modell KEIN `material_override` –
## seine mitgebrachten Materialien bleiben erhalten.
##
## Das GLB hängt in einem Halter-Knoten, der im Building-Ursprung sitzt und die
## Skalierung trägt. Das GLB selbst wird über seine Gesamt-Bounding-Box
## ausgerichtet: horizontal mittig, Unterkante auf y = 0. So bleibt ein Gebäude
## beim Modell-Tausch durch ein Upgrade (HT-E16) an derselben Stelle – auch wenn
## die einzelnen Level-Modelle unterschiedliche Pivots mitbringen.
func _apply_model(scene: PackedScene, model_scale: float) -> void:
	_mesh_instance.mesh = null
	_mesh_instance.scale = Vector3.ONE

	_model_instance = Node3D.new()
	_model_instance.name = "Model"
	_model_instance.scale = Vector3.ONE * model_scale
	add_child(_model_instance)

	var content := scene.instantiate() as Node3D
	content.name = "Content"
	_model_instance.add_child(content)
	center_model_content(content)


## Verschiebt `content` so, dass seine zusammengefasste Bounding-Box horizontal
## im Halter-Ursprung zentriert ist und mit der Unterkante auf y = 0 aufsitzt.
## Ohne sichtbare Geometrie (kein `VisualInstance3D`) bleibt es unverändert.
##
## Statisch und öffentlich, weil dieselbe Ausrichtung außerhalb eines gebauten
## Gebäudes gebraucht wird: die Platzier-Vorschau (`PlacementGhost`, HT-150) und
## die Bau-Karten-Ansicht (`BuildingThumbnail`, HT-193) müssen exakt dort und in
## exakt der Größe stehen, wo das Gebäude später steht. `content` muss dafür im
## Baum hängen (die Rechnung nutzt globale Transformationen).
static func center_model_content(content: Node3D) -> void:
	var bounds := merged_aabb(content)
	if bounds.size == Vector3.ZERO:
		return
	var center := bounds.get_center()
	content.position -= Vector3(center.x, bounds.position.y, center.z)


## Das Ersatz-Mesh eines Gebäudetyps ohne Modell-Szene: sein `mesh`, sonst ein
## Würfel. Statisch und öffentlich aus demselben Grund wie
## `center_model_content()` – Vorschau (HT-150) und Bau-Karte (HT-193) sollen
## denselben Klotz zeigen, den das gebaute Gebäude später ist, statt einen
## eigenen Sonderweg zu erfinden.
static func placeholder_mesh(data: BuildingData) -> Mesh:
	if data != null and data.mesh != null:
		return data.mesh
	var box := BoxMesh.new()
	box.size = Vector3.ONE * FALLBACK_MESH_SIZE
	return box


## Zusammengefasste Bounding-Box aller `VisualInstance3D` unter `root`, im
## lokalen Koordinatensystem von `root`. Leere `AABB` (`size == 0`), wenn es
## keine gibt. Statisch – siehe `center_model_content()`.
static func merged_aabb(root: Node3D) -> AABB:
	var to_root := root.global_transform.affine_inverse()
	var merged := AABB()
	var has_any := false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.push_back(child)
		var visual := node as VisualInstance3D
		if visual == null:
			continue
		var box := to_root * (visual.global_transform * visual.get_aabb())
		if has_any:
			merged = merged.merge(box)
		else:
			merged = box
			has_any = true
	return merged


## Kurzer „Pop": die aktive Darstellung startet leicht überzeichnet und federt
## per Tween auf ihre Zielgröße zurück – ein knappes Feedback beim Ausbau
## (HT-E16). Rein kosmetisch, ohne Einfluss auf Kennwerte oder Kollision.
func _play_upgrade_pop() -> void:
	var target: Node3D = _model_instance if _model_instance != null else _mesh_instance
	if target == null:
		return
	var final_scale: Vector3 = target.scale
	target.scale = final_scale * UPGRADE_POP_OVERSHOOT
	var tween := create_tween()
	tween.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", final_scale, UPGRADE_POP_SECONDS)


## Platzhalter-Darstellung: `data.mesh` (oder ein Würfel, falls keins gesetzt
## ist) in `data.mesh_color` eingefärbt. Die Ausbaustufe vergrößert den
## Platzhalter über `level_visual_scale()`, damit ein Upgrade auch ohne
## Level-Modell sichtbar bleibt (HT-E16).
func _apply_placeholder_mesh() -> void:
	var mesh: Mesh = placeholder_mesh(_data)
	_mesh_instance.mesh = mesh

	var material := StandardMaterial3D.new()
	material.albedo_color = _data.mesh_color
	material.roughness = 0.9
	_mesh_instance.material_override = material

	var level_scale: float = _data.level_visual_scale()
	_mesh_instance.scale = Vector3.ONE * level_scale

	# Mesh so anheben, dass seine (mitskalierte) Unterkante auf dem Boden
	# (y = 0) aufsitzt.
	var local_aabb := mesh.get_aabb()
	_mesh_instance.position = Vector3(0.0, -local_aabb.position.y * level_scale, 0.0)


## Entfernt eine zuvor instanziierte Modell-Szene (z. B. bei Neuzuweisung von
## `data` in der Editor-Vorschau).
func _clear_model() -> void:
	if _model_instance != null:
		_model_instance.queue_free()
		_model_instance = null
