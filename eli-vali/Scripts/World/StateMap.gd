extends Node3D
class_name StateMap
## Die sichtbare Plattform des Staates (Epic HT-E29 – Säule "Bauen").
##
## Vorher stand die `citybuildkarte.glb` fest in `World.tscn`. Seit das
## Staatsgebiet mit dem Rathaus wächst, hängt die Optik an der Ausbaustufe: diese
## Node hält immer genau **eine** Plattform und tauscht sie, wenn der
## `LandStageManager` eine neue Stufe meldet.
##
## Zwei Fälle, und beide sollen sich nicht anfühlen wie ein Fehler:
##  - Die Stufe bringt eine eigene `map_scene` mit – dann wird sie eingehängt und
##    die vorige verschwindet.
##  - Sie bringt keine mit (die größere Plattform gibt es noch nicht) – dann
##    bleibt die bisherige Plattform stehen und der `StateGround` legt ringsum
##    seine eigene, schlichte Fläche in der neuen Größe darunter. Das neue
##    Bauland ist damit sichtbar und bebaubar, ohne dass die schöne Karte für
##    einen Platzhalter weichen müsste.
##
## In beiden Fällen folgt der `StateGround` der bebaubaren Fläche: sein Collider
## ist die Zieloberfläche aller Bau-Raycasts, und außerhalb des Staatsgebiets
## soll ein Tipp gar nicht erst auf einer Zelle landen.

## Der `StateGround` mit dem Raycast-Collider. Leer = über die Gruppe
## `state_ground` suchen (dieselbe Quelle wie beim `CameraRig`).
@export var ground_path: NodePath

var _stages: LandStageLedger
var _grid: GridState
var _ground: StateGround

# Die eingehängte Plattform, die Szene, aus der sie stammt, und die Kantenlänge,
# die sie wirklich abdeckt. Letztere entscheidet, ob der Boden ringsum aushelfen
# muss – und sie wird **gemessen** und nicht aus der Stufe übernommen, siehe
# `_covered_area()`.
var _platform: Node3D = null
var _platform_scene: PackedScene = null
var _platform_area: int = 0

# Höhenversatz des Ersatzbodens, solange eine Plattform darüber liegt: knapp
# darunter, damit die Kacheln der Plattform gewinnen und es nicht flackert.
const GROUND_DROP: float = 0.02

# Namensanfang des Kachelfelds in den Plattform-`.glb`s ("BuildTiles",
# "BuildTiles_16x16", ...). Genau dieses Feld ist die bebaubare Fläche, an der
# die Plattform ausgerichtet wird.
const TILES_NODE_PREFIX: String = "BuildTiles"


func _ready() -> void:
	_stages = get_node_or_null("/root/LandStageManager") as LandStageLedger
	_grid = get_node_or_null("/root/GridManager") as GridState

	if _stages != null:
		_stages.stage_changed.connect(_on_stage_changed)
	if _grid != null:
		_grid.active_cells_changed.connect(_on_active_cells_changed)

	# Der Boden meldet sich erst in seinem eigenen `_ready()` bei der Gruppe an,
	# und je nach Knoten-Reihenfolge ist das hier noch nicht passiert.
	_refresh.call_deferred()


## Setzt Plattform und Boden auf den aktuellen Stand. Öffentlich, damit sich der
## Aufbau ohne Signalweg anstoßen lässt.
func refresh() -> void:
	_refresh()


func _refresh() -> void:
	_apply_stage(_stages.get_current() if _stages != null else null)
	_resize_ground()


# --- Plattform --------------------------------------------------------------

func _apply_stage(stage: LandStageData) -> void:
	var scene: PackedScene = stage.map_scene if stage != null else null
	# Eine Stufe ohne eigene Plattform lässt die bisherige stehen: sie ist dann
	# zwar zu klein, aber immer noch die bessere Optik (siehe Kopf der Datei).
	if scene == null or (scene == _platform_scene and _platform != null):
		return

	if _platform != null:
		_platform.queue_free()
	_platform_scene = scene
	_platform = scene.instantiate() as Node3D
	_platform.name = "Platform"
	add_child(_platform)
	center_platform(_platform)
	_platform_area = _covered_area(_platform, stage.area_size)


## Wie viele Felder die Plattform wirklich abdeckt – gemessen an ihrem
## Kachelfeld, nicht an `LandStageData.area_size`.
##
## Der Unterschied zählt genau dann, wenn etwas nicht stimmt: eine Karte, die
## kleiner ist als die Stufe behauptet (oder gar keine Kacheln mitbringt), würde
## sonst als volle Abdeckung gelten – und weil der `StateGround` sich dann
## versteckt, stünde der Staat auf gar nichts mehr. Gemessen fällt der Boden in
## dem Fall wieder ein und man sieht wenigstens, wo gebaut werden darf.
static func _covered_area(platform: Node3D, fallback: int) -> int:
	var bounds: AABB = tiles_bounds(platform)
	if bounds.size == Vector3.ZERO:
		return fallback
	return int(roundf(minf(bounds.size.x, bounds.size.z) / GridState.CELL_SIZE))


## Rückt eine eingehängte Plattform so, dass die Mitte ihres Kachelfelds auf dem
## Ursprung ihres Elternknotens liegt – demselben Mittelpunkt, um den auch das
## Grid und jede Ausbaustufe zentriert sind (`GridState.set_active_area()`).
##
## Nötig, weil die Stufen-`.glb`s in Blender **nebeneinander** auf einer Ebene
## modelliert sind: die 16×16-Karte trägt einen Versatz von +32 auf X, die
## 20×20-Karte +70. Ohne Ausgleich landet die neue Plattform beim Rathaus-Upgrade
## weit rechts neben dem Staatsgebiet, und unter den bereits gebauten Häusern ist
## auf einmal nichts mehr. Statt die Zahlen fest einzutragen, wird hier gemessen:
## so passt jede künftige Karte, egal wo sie im Blender-Layout steht (für die
## Startkarte, die schon mittig steht, ist die Rechnung ein Nulldurchgang).
##
## Nur X und Z werden ausgeglichen – die Höhe bleibt, wie sie modelliert ist.
##
## Statisch und öffentlich, damit der Selbsttest (`LandStageTest`) jede Karte aus
## `Data/LandStages/` durch dieselbe Rechnung schicken kann. `platform` muss dafür
## im Baum hängen (die Rechnung nutzt globale Transformationen).
static func center_platform(platform: Node3D) -> void:
	if platform == null:
		return
	var bounds: AABB = tiles_bounds(platform)
	if bounds.size == Vector3.ZERO:
		# Eine Karte ohne benanntes Kachelfeld: dann eben die ganze Plattform.
		bounds = Building.merged_aabb(platform)
	if bounds.size == Vector3.ZERO:
		return
	var center: Vector3 = bounds.get_center()
	platform.position -= Vector3(center.x, 0.0, center.z)


## Bounding-Box des Kachelfelds (`TILES_NODE_PREFIX`) im lokalen System von
## `root` – die bebaubare Fläche der Plattform. Leere `AABB` (`size == 0`), wenn
## die Karte keins mitbringt. Statisch und öffentlich – siehe `center_platform()`.
static func tiles_bounds(root: Node3D) -> AABB:
	var to_root: Transform3D = root.global_transform.affine_inverse()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.push_back(child)
		var visual := node as VisualInstance3D
		if visual == null or not String(visual.name).begins_with(TILES_NODE_PREFIX):
			continue
		return to_root * (visual.global_transform * visual.get_aabb())
	return AABB()


# --- Boden ------------------------------------------------------------------

## Zieht den `StateGround` auf die bebaubare Fläche: sein Collider begrenzt damit
## auch, wo ein Tipp überhaupt eine Zelle trifft. Sichtbar wird er, wenn die
## Plattform das Staatsgebiet nicht (mehr) abdeckt – dann füllt er den Ring
## drumherum und liegt dafür knapp unter der Plattform.
func _resize_ground() -> void:
	if _ground == null:
		_ground = _find_ground()
	if _ground == null or _grid == null:
		return

	var edge: int = _grid.get_active_area_size()
	if edge <= 0:
		return

	_ground.area_size = float(edge) * GridState.CELL_SIZE
	_ground.show_visuals = _platform == null or edge > _platform_area
	_ground.position.y = -GROUND_DROP if _platform != null else 0.0


func _find_ground() -> StateGround:
	var direct := get_node_or_null(ground_path) as StateGround
	if direct != null:
		return direct
	return get_tree().get_first_node_in_group(StateGround.GROUP_NAME) as StateGround


# --- Anlässe ----------------------------------------------------------------

func _on_stage_changed(stage: LandStageData) -> void:
	_apply_stage(stage)
	_resize_ground()


func _on_active_cells_changed() -> void:
	_resize_ground()
