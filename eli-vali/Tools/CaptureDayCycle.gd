extends SceneTree
## Einmal-Werkzeug: Bildschirmfotos von Tag und Nacht (HT-183).
##
## Ausführen (mit Fenster, headless rendert nichts):
##   Godot --path . --script res://Tools/CaptureDayCycle.gd
##
## Es baut einen kleinen Staat auf, damit auf den Bildern überhaupt etwas steht,
## stellt die Tageszeit nacheinander auf Mittag und Nacht und legt beide Bilder
## unter `Docs/Screenshots/HT-183/` ab. Ein vorhandener Spielstand wird vorher
## beiseitegelegt und danach zurückgeholt.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"
const OUT_DIR: String = "res://Docs/Screenshots/HT-183"
const BACKUP: String = "user://savegame.capture-backup.json"

## Welche Bilder entstehen, in dieser Reihenfolge: Tageszeit und Dateiname.
const SHOTS: Array[Dictionary] = [
	{"time": 0.5, "file": "tag.png"},
	{"time": 0.0, "file": "nacht.png"},
]

## Frame, in dem die Beispiel-Gebäude gesetzt werden.
const PLACE_FRAME: int = 20

## Ab hier wird gestellt und aufgenommen – die Kamera hat ihre Anflugfahrt dann
## hinter sich.
const FIRST_ACTION_FRAME: int = 45

## Frames zwischen „Tageszeit gestellt" und „Bild gespeichert". Ohne diese
## Wartezeit fotografiert man den Frame **davor**: `root.get_texture()` liefert
## immer das zuletzt gerenderte Bild, nicht das, was gerade eingestellt wurde.
const SETTLE_FRAMES: int = 15

## Gebäudetypen, die für das Bild gesetzt werden – nebeneinander um die Mitte.
const SAMPLE_BUILDINGS: Array[StringName] = [&"house", &"office", &"school", &"factory"]

var _frames: int = 0
var _next_shot: int = 0
# Frame, in dem das aktuell gestellte Bild gespeichert wird; -1 = nichts gestellt.
var _shot_at_frame: int = -1
var _world: Node
var _cycle: DayCycle


func _initialize() -> void:
	if FileAccess.file_exists(SaveLedger.SAVE_PATH):
		DirAccess.copy_absolute(SaveLedger.SAVE_PATH, BACKUP)
		DirAccess.remove_absolute(SaveLedger.SAVE_PATH)

	_world = (load(WORLD_SCENE) as PackedScene).instantiate()
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1

	if _frames == PLACE_FRAME:
		_place_sample_buildings()
		return false
	if _frames < FIRST_ACTION_FRAME:
		return false

	# Ein gestelltes Bild wartet, bis es wirklich gerendert wurde.
	if _shot_at_frame > 0:
		if _frames < _shot_at_frame:
			return false
		_shot(String(SHOTS[_next_shot]["file"]))
		_next_shot += 1
		_shot_at_frame = -1
		if _next_shot >= SHOTS.size():
			quit(0)
			return true
		return false

	if _cycle == null:
		_cycle = get_first_node_in_group(DayCycle.GROUP_NAME) as DayCycle
	if _cycle != null:
		_cycle.set_time_of_day(float(SHOTS[_next_shot]["time"]))
	_shot_at_frame = _frames + SETTLE_FRAMES
	return false


## Stellt ein paar Gebäude um das Rathaus – ohne sie wäre auf dem Nachtbild
## nichts zu sehen, was leuchten könnte.
func _place_sample_buildings() -> void:
	var controller := _world.get_node_or_null("BuildController")
	var registry := root.get_node_or_null("BuildingRegistry") as BuildingCatalog
	var grid := root.get_node_or_null("GridManager") as GridState
	if controller == null or registry == null or grid == null:
		return

	var bounds: Rect2i = grid.active_bounds()
	var slot: int = 0
	for id in SAMPLE_BUILDINGS:
		var data := registry.get_data(id)
		if data == null:
			continue
		for step in 3:
			var cell := Vector2i(bounds.position.x + 2 + slot, bounds.position.y + 2 + step * 2)
			controller.start_placement(data)
			controller.set_target_cell(cell)
			controller.confirm_placement()
		slot += 2
	controller.cancel_placement()


func _shot(file_name: String) -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var image := root.get_texture().get_image()
	image.save_png("%s/%s" % [OUT_DIR, file_name])
	print("gespeichert: %s/%s" % [OUT_DIR, file_name])


func _finalize() -> void:
	DirAccess.remove_absolute(SaveLedger.SAVE_PATH)
	if FileAccess.file_exists(BACKUP):
		DirAccess.copy_absolute(BACKUP, SaveLedger.SAVE_PATH)
		DirAccess.remove_absolute(BACKUP)
