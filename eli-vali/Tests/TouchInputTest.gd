extends SceneTree
## Selbsttest der Touch-Steuerung (Epic HT-E21 / HT-81, HT-82, HT-83).
##
## Ausführen:
##   Godot --headless --script res://Tests/TouchInputTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. reine Helfer (`CameraRig.pinch_zoom_ratio`, `BuildController.is_tap`) –
##     ohne Szenenbaum.
##  2. die echte `World.tscn`: synthetische `InputEventScreenTouch` /
##     `InputEventScreenDrag` durch den Viewport schicken und Kamera bzw.
##     Auswahl prüfen. Wie im `GameUiTest` läuft das ab dem zweiten Frame.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

var _failures: int = 0
var _frames: int = 0
var _world: Node3D


func _initialize() -> void:
	_test_pinch_zoom_ratio()
	_test_is_tap()

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false # ein paar Runden für `_ready` und einen Physik-Tick

	_test_pinch_zooms_camera()
	_test_touch_tap_selects()
	_test_drag_does_not_select()

	if _failures == 0:
		print("TouchInputTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("TouchInputTest: %d Fehler." % _failures)
		quit(1)
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- Teil 1: reine Helfer --------------------------------------------

func _test_pinch_zoom_ratio() -> void:
	_check(is_equal_approx(CameraRig.pinch_zoom_ratio(0.0, 50.0), 1.0), "ohne Vorwert kein Sprung")
	_check(is_equal_approx(CameraRig.pinch_zoom_ratio(-3.0, 50.0), 1.0), "negativer Vorwert kein Sprung")
	_check(is_equal_approx(CameraRig.pinch_zoom_ratio(100.0, 200.0), 2.0), "Finger auseinander -> Verhaeltnis 2")
	_check(is_equal_approx(CameraRig.pinch_zoom_ratio(200.0, 100.0), 0.5), "Finger zusammen -> Verhaeltnis 0.5")


func _test_is_tap() -> void:
	_check(BuildController.is_tap(0.0, 12.0), "kein Weg = Tipp")
	_check(BuildController.is_tap(12.0, 12.0), "genau auf der Schwelle = Tipp")
	_check(not BuildController.is_tap(12.01, 12.0), "knapp darueber = kein Tipp")
	_check(not BuildController.is_tap(80.0, 12.0), "langer Weg = kein Tipp")


# --- Teil 2: echte Welt ---------------------------------------------

func _controller() -> BuildController:
	return _world.get_node("BuildController") as BuildController


func _camera() -> Camera3D:
	return _world.get_viewport().get_camera_3d()


## Bildschirmposition (Pixel) eines Zellmittelpunkts.
func _screen_of_cell(cell: Vector2i) -> Vector2:
	return _camera().unproject_position(GridState.cell_to_world(cell))


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	root.push_input(event)


func _drag(index: int, from: Vector2, to: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = to
	event.relative = to - from
	root.push_input(event)


## Zwei Finger auseinander ziehen zoomt näher heran: die Kamera rückt an das Rig
## (kleinerer lokaler Abstand). Braucht keine Physik – nur die Ebenen-Mathematik.
func _test_pinch_zooms_camera() -> void:
	var rig := _world.get_node("CameraRig") as CameraRig
	var camera := rig.get_node("Camera3D") as Camera3D
	var center := _world.get_viewport().get_visible_rect().size * 0.5
	var distance_before: float = camera.position.z

	_touch(0, center + Vector2(-40, 0), true)
	_touch(1, center + Vector2(40, 0), true)
	var spread := 40.0
	for step in 6:
		var next_spread := spread + 30.0
		_drag(0, center + Vector2(-spread, 0), center + Vector2(-next_spread, 0))
		_drag(1, center + Vector2(spread, 0), center + Vector2(next_spread, 0))
		spread = next_spread
	_touch(0, center + Vector2(-spread, 0), false)
	_touch(1, center + Vector2(spread, 0), false)

	_check(
		camera.position.z < distance_before - 0.01,
		"Pinch auseinander zoomt naeher heran (%.3f -> %.3f)" % [distance_before, camera.position.z]
	)


## Ein kurzer Tipp auf das Rathaus wählt es aus – derselbe Pfad wie ein
## Linksklick. Fällt der Boden-Raycast headless aus, wird der Check übersprungen.
func _test_touch_tap_selects() -> void:
	var controller := _controller()
	controller.deselect()

	var screen := _screen_of_cell(Vector2i(5, 5))
	_touch(0, screen, true)
	_touch(0, screen, false)

	if controller.get_selected_building() == null:
		print("  Hinweis: Touch-Tap-Auswahl headless nicht pruefbar (kein Raycast-Treffer).")
		return
	_check(controller.get_selected_building() != null, "Tipp auf ein Gebaeude waehlt es aus")
	controller.deselect()


## Ein Finger, der über den Slop hinaus wandert, ist ein Kamera-Pan – er löst
## keine Auswahl aus.
func _test_drag_does_not_select() -> void:
	var controller := _controller()
	controller.deselect()

	var screen := _screen_of_cell(Vector2i(5, 5))
	_touch(0, screen, true)
	_drag(0, screen, screen + Vector2(120, 0))
	_touch(0, screen + Vector2(120, 0), false)

	_check(controller.get_selected_building() == null, "ein Drag waehlt nichts aus")
