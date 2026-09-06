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
# für die sie gebaut ist. Letztere entscheidet, ob der Boden ringsum aushelfen
# muss.
var _platform: Node3D = null
var _platform_scene: PackedScene = null
var _platform_area: int = 0

# Höhenversatz des Ersatzbodens, solange eine Plattform darüber liegt: knapp
# darunter, damit die Kacheln der Plattform gewinnen und es nicht flackert.
const GROUND_DROP: float = 0.02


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
	_apply_stage(_stages.visible_stage() if _stages != null else null)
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
	_platform_area = stage.area_size
	_platform = scene.instantiate() as Node3D
	_platform.name = "Platform"
	add_child(_platform)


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

func _on_stage_changed(_stage: LandStageData) -> void:
	# Nicht die gemeldete Stufe, sondern die sichtbare: ohne geltende Stufe bleibt
	# die Startplattform stehen (siehe `LandStageLedger.visible_stage`).
	_apply_stage(_stages.visible_stage())
	_resize_ground()


func _on_active_cells_changed() -> void:
	_resize_ground()
