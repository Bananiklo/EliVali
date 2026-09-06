extends SceneTree
## Einmal-Werkzeug: Bildschirmfotos des Startbildschirms (HT-172).
##
## Ausführen (mit Fenster, headless rendert nichts):
##   Godot --path . --script res://Tools/CaptureMainMenu.gd

const MENU_SCENE: String = "res://Scenes/UI/MainMenu.tscn"
const OUT_DIR: String = "res://Docs/Screenshots/HT-E43"
const BACKUP: String = "user://savegame.capture-backup.json"

var _frames: int = 0
var _menu: Node


func _initialize() -> void:
	# Einen vorhandenen Spielstand beiseitelegen und einen bekannten schreiben,
	# damit die Zustandszeile immer dasselbe zeigt.
	if FileAccess.file_exists(SaveLedger.SAVE_PATH):
		DirAccess.copy_absolute(SaveLedger.SAVE_PATH, BACKUP)

	var payload := SaveLedger.build_payload(
		{"money": 4200.0, "population": 128, "state_level": 3, "knowledge": 260.0},
		[], [], {}, Time.get_unix_time_from_system() - 7500.0
	)
	var file := FileAccess.open(SaveLedger.SAVE_PATH, FileAccess.WRITE)
	file.store_string(SaveLedger.encode_payload(payload))
	file.close()

	_open_menu()


func _open_menu() -> void:
	_menu = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(_menu)


func _process(_delta: float) -> bool:
	_frames += 1

	if _frames == 30:
		_shot("startbildschirm.png")
		quit(0)
		return true

	return false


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
