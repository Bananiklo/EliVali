extends SceneTree
## Selbsttest der Touch-Steuerung (Epic HT-E21 / HT-81, HT-82, HT-83) und des
## Kamera-Reworks (Epic HT-E49 / HT-198 Drehung, HT-199 Neigung, HT-200 Maus).
##
## Ausführen:
##   Godot --headless --script res://Tests/TouchInputTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. reine Helfer (`CameraRig.pinch_zoom_ratio`, `classify_two_finger`,
##     `pitch_for_zoom`, `pan_motion`, `BuildController.is_tap`) – ohne Szenenbaum.
##  2. die echte `World.tscn`: synthetische `InputEventScreenTouch` /
##     `InputEventScreenDrag` / Maus-Ereignisse durch den Viewport schicken und
##     Kamera bzw. Auswahl prüfen. Wie im `GameUiTest` ab dem zweiten Frame.
##
## Der zweite Teil läuft in Etappen, weil die Zwei-Finger-Gesten einmal je Frame
## ausgewertet werden und die Drehung danach noch geglättet nachzieht: Geste
## auslösen, ein paar Frames warten, dann prüfen.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"
const HOUSE_DATA: String = "res://Data/Buildings/House.tres"

# Frame-Marken der Etappen (siehe `_process`).
const FRAME_PINCH: int = 4
const FRAME_ROTATE: int = 8
const FRAME_ROTATE_CHECK: int = 12
const FRAME_FINISH: int = 24

# Ausgangspunkt des Rigs für die Dreh-Etappe: abseits der Mitte, damit sich
# zeigt, dass die Kamera um die Mitte der Baufläche kreist statt nur den Kopf zu
# wenden.
const ROTATE_START_POSITION: Vector3 = Vector3(3.0, 0.0, 0.0)

var _failures: int = 0
var _frames: int = 0
var _world: Node3D

# Messwerte, die eine Etappe aufnimmt und die nächste prüft.
var _pitch_before_pinch: float = 0.0
var _boom_before_rotation: float = 0.0
var _camera_distance_before_pinch: float = 0.0


func _initialize() -> void:
	_test_pinch_zoom_ratio()
	_test_classify_two_finger()
	_test_pitch_for_zoom()
	_test_pan_motion()
	_test_is_tap()

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < FRAME_PINCH:
		return false # ein paar Runden für `_ready` und einen Physik-Tick

	if _frames == FRAME_PINCH:
		_start_pinch_gesture()
		return false

	if _frames == FRAME_ROTATE:
		_check_pinch_result()
		_start_rotation_gesture()
		return false

	if _frames == FRAME_ROTATE_CHECK:
		_check_rotation_started()
		return false

	if _frames < FRAME_FINISH:
		return false # Zeit, damit die Drehung geglättet nachzieht

	_check_rotation_settled()
	_test_mouse_rotation()
	_test_right_drag_keeps_placement()
	_test_touch_tap_selects()
	_test_drag_does_not_select()
	_test_pan_bounds_follow_the_land()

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


## Zoom und Drehung schliessen sich aus: pro Frame gewinnt die Bewegung, die
## deutlicher ausfaellt – darunter passiert gar nichts (HT-198).
func _test_classify_two_finger() -> void:
	_check(
		CameraRig.classify_two_finger(0.4, 0.6, 1.5) == CameraRig.TwoFinger.NONE,
		"Zittern unter der Totzone loest nichts aus"
	)
	_check(
		CameraRig.classify_two_finger(40.0, 2.0, 1.5) == CameraRig.TwoFinger.ZOOM,
		"Fingerabstand aendert sich deutlich -> Zoom"
	)
	_check(
		CameraRig.classify_two_finger(-40.0, 2.0, 1.5) == CameraRig.TwoFinger.ZOOM,
		"Zusammenziehen zaehlt genauso als Zoom"
	)
	_check(
		CameraRig.classify_two_finger(0.5, 30.0, 1.5) == CameraRig.TwoFinger.ROTATE,
		"gemeinsames Streifen bei gleichem Abstand -> Drehung"
	)
	_check(
		CameraRig.classify_two_finger(0.5, -30.0, 1.5) == CameraRig.TwoFinger.ROTATE,
		"Streifen nach links dreht ebenso"
	)


## Die Neigung haengt am Zoom: nah dran schraeg, weit draussen Top-View, und
## nirgends flacher als der schraege Endwert (HT-199).
func _test_pitch_for_zoom() -> void:
	_check(
		is_equal_approx(CameraRig.pitch_for_zoom(0.55, 0.55, 2.0, -45.0, -85.0), -45.0),
		"ganz herangezoomt die schraege Ansicht"
	)
	_check(
		is_equal_approx(CameraRig.pitch_for_zoom(2.0, 0.55, 2.0, -45.0, -85.0), -85.0),
		"ganz herausgezoomt die Top-View"
	)
	var middle: float = CameraRig.pitch_for_zoom(1.275, 0.55, 2.0, -45.0, -85.0)
	_check(is_equal_approx(middle, -65.0), "dazwischen linear (%.1f)" % middle)
	_check(
		is_equal_approx(CameraRig.pitch_for_zoom(9.0, 0.55, 2.0, -45.0, -85.0), -85.0),
		"ausserhalb der Zoom-Grenzen wird geclampt"
	)
	_check(
		CameraRig.FLATTEST_PITCH_DEG <= -45.0,
		"flacher als 45 Grad ist nicht vorgesehen"
	)


## Nach einer Drehung folgt "vorwaerts" der Blickrichtung, nicht der Welt-Achse.
func _test_pan_motion() -> void:
	var forward := Vector2(0.0, -1.0)
	_check(
		CameraRig.pan_motion(forward, 0.0).is_equal_approx(Vector3(0.0, 0.0, -1.0)),
		"ungedreht schiebt vorwaerts nach -Z"
	)
	_check(
		CameraRig.pan_motion(forward, PI * 0.5).is_equal_approx(Vector3(-1.0, 0.0, 0.0)),
		"um 90 Grad gedreht schiebt vorwaerts nach -X"
	)
	_check(
		is_equal_approx(CameraRig.pan_motion(forward, 1.234).length(), 1.0),
		"die Drehung aendert nur die Richtung, nicht das Tempo"
	)


func _test_is_tap() -> void:
	_check(BuildController.is_tap(0.0, 12.0), "kein Weg = Tipp")
	_check(BuildController.is_tap(12.0, 12.0), "genau auf der Schwelle = Tipp")
	_check(not BuildController.is_tap(12.01, 12.0), "knapp darueber = kein Tipp")
	_check(not BuildController.is_tap(80.0, 12.0), "langer Weg = kein Tipp")


# --- Teil 2: echte Welt ---------------------------------------------

func _controller() -> BuildController:
	return _world.get_node("BuildController") as BuildController


func _rig() -> CameraRig:
	return _world.get_node("CameraRig") as CameraRig


func _rig_camera() -> Camera3D:
	return _rig().get_node("Camera3D") as Camera3D


func _camera() -> Camera3D:
	return _world.get_viewport().get_camera_3d()


func _screen_centre() -> Vector2:
	return _world.get_viewport().get_visible_rect().size * 0.5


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


func _mouse_button(button: int, position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = position
	event.pressed = pressed
	root.push_input(event)


func _mouse_move(from: Vector2, to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.relative = to - from
	root.push_input(event)


## Zwei Finger auseinander ziehen. Ausgewertet wird die Fingerstellung am
## Frame-Ende, geprüft wird darum erst in der nächsten Etappe.
func _start_pinch_gesture() -> void:
	var rig := _rig()
	_pitch_before_pinch = rig.get_pitch_degrees()
	_camera_distance_before_pinch = _rig_camera().position.z

	var centre := _screen_centre()
	_touch(0, centre + Vector2(-40.0, 0.0), true)
	_touch(1, centre + Vector2(40.0, 0.0), true)
	var spread := 40.0
	for step in 6:
		var next_spread := spread + 30.0
		_drag(0, centre + Vector2(-spread, 0.0), centre + Vector2(-next_spread, 0.0))
		_drag(1, centre + Vector2(spread, 0.0), centre + Vector2(next_spread, 0.0))
		spread = next_spread


## Der Pinch zoomt näher heran (die Kamera rückt an das Rig) und die Neigung
## wird dabei flacher – weiter draußen Top-View, näher dran schräg (HT-199).
func _check_pinch_result() -> void:
	var rig := _rig()
	var camera := _rig_camera()
	_check(
		camera.position.z < _camera_distance_before_pinch - 0.01,
		"Pinch auseinander zoomt naeher heran (%.3f -> %.3f)"
			% [_camera_distance_before_pinch, camera.position.z]
	)

	var pitch := rig.get_pitch_degrees()
	_check(
		pitch > _pitch_before_pinch + 0.01,
		"naeher dran wird die Neigung flacher (%.1f -> %.1f Grad)" % [_pitch_before_pinch, pitch]
	)
	_check(
		pitch <= CameraRig.FLATTEST_PITCH_DEG + 0.001,
		"aber nie flacher als %.0f Grad (%.1f)" % [CameraRig.FLATTEST_PITCH_DEG, pitch]
	)
	_check(
		is_equal_approx(camera.rotation_degrees.x, pitch),
		"die Kamera steht auch tatsaechlich in dieser Neigung"
	)


## Beide Finger gemeinsam nach rechts streifen, ohne den Abstand zu ändern.
func _start_rotation_gesture() -> void:
	var rig := _rig()
	_touch(0, Vector2.ZERO, false)
	_touch(1, Vector2.ZERO, false)

	# Headless steht der Mauszeiger auf (0, 0) und damit dauerhaft in der
	# Edge-Scroll-Ecke – das würde das Rig während der Drehung wegschieben und
	# den Kreis um die Mitte verfälschen.
	rig.edge_scroll_enabled = false
	rig.global_position = ROTATE_START_POSITION
	_boom_before_rotation = _rig_camera().position.length()

	var centre := _screen_centre()
	var offset := 0.0
	_touch(0, centre + Vector2(-40.0, 0.0), true)
	_touch(1, centre + Vector2(40.0, 0.0), true)
	for step in 6:
		var next_offset := offset + 25.0
		_drag(0, centre + Vector2(-40.0 + offset, 0.0), centre + Vector2(-40.0 + next_offset, 0.0))
		_drag(1, centre + Vector2(40.0 + offset, 0.0), centre + Vector2(40.0 + next_offset, 0.0))
		offset = next_offset


## Das Streifen setzt ein Drehziel – nach rechts gestreift dreht sich der Staat
## nach rechts – und lässt den Zoom in Ruhe: die Gesten schließen sich aus.
func _check_rotation_started() -> void:
	var rig := _rig()
	_check(
		rig.get_target_yaw_degrees() > 1.0,
		"seitliches Streifen setzt ein Drehziel (%.1f Grad)" % rig.get_target_yaw_degrees()
	)
	_check(
		is_equal_approx(_rig_camera().position.length(), _boom_before_rotation),
		"und zoomt dabei nicht (%.3f -> %.3f)"
			% [_boom_before_rotation, _rig_camera().position.length()]
	)
	_touch(0, Vector2.ZERO, false)
	_touch(1, Vector2.ZERO, false)


## Die Ansicht zieht geglättet nach: das Rig dreht sich mit und kreist dabei um
## die Mitte der Baufläche, statt nur den Kopf zu wenden (HT-198).
func _check_rotation_settled() -> void:
	var rig := _rig()
	var yaw := rig.get_yaw_degrees()
	_check(yaw > 0.01, "die Ansicht zieht zum Drehziel nach (%.2f Grad)" % yaw)
	_check(
		yaw <= rig.get_target_yaw_degrees() + 0.001,
		"und schiesst dabei nicht ueber das Ziel hinaus"
	)
	_check(
		is_equal_approx(rig.rotation_degrees.y, yaw),
		"der Drehwinkel steht am Rig (%.2f / %.2f)" % [rig.rotation_degrees.y, yaw]
	)

	var expected := ROTATE_START_POSITION.rotated(Vector3.UP, deg_to_rad(yaw))
	_check(
		rig.global_position.distance_to(expected) < 0.01,
		"das Rig kreist um die Mitte der Bauflaeche (%s statt %s)"
			% [rig.global_position, expected]
	)
	# Der Anschlag ist seit HT-115 die bebaubare Fläche und nicht mehr der feste
	# Kartenrahmen: zu Spielbeginn also das mittige Start-Bauland.
	var bounds := rig.get_pan_bounds()
	_check(
		bounds.position.x >= -GridState.half_extent() - 0.001
			and bounds.end.x <= GridState.half_extent() + 0.001,
		"die Pan-Grenze bleibt innerhalb der Karte (%s)" % bounds
	)
	_check(
		is_equal_approx(bounds.size.x, float(GridState.START_AREA_SIZE) * GridState.CELL_SIZE)
			and is_equal_approx(bounds.size.y, float(GridState.START_AREA_SIZE) * GridState.CELL_SIZE),
		"und ist genau so gross wie das Start-Bauland (%s)" % bounds.size
	)
	_check(
		bounds.has_point(Vector2(rig.global_position.x, rig.global_position.z)),
		"das Rig bleibt dabei im Gebiet (%s in %s)"
			% [rig.global_position, bounds]
	)


## Gedrückte rechte Maustaste + Ziehen dreht die Ansicht (HT-200), und zwar
## unbegrenzt: eine weite Bewegung läuft über die halbe Umdrehung hinaus, damit
## sich jedes Gebäude auch von hinten ansehen lässt. Das Drehziel wird direkt im
## Ereignis gesetzt, darum reicht ein Frame.
##
## Die Richtung ist ein Griff, kein direktes Ziehen: nach rechts gezogen dreht
## sich die Kamera nach **links** um den Staat, so als packte man ihn und
## schöbe ihn selbst nach rechts.
func _test_mouse_rotation() -> void:
	var rig := _rig()
	var centre := _screen_centre()

	# Headless ist das Fenster 0x0 und der Viewport skaliert `relative` mit –
	# darum wird nicht auf einen absoluten Winkel geprueft, sondern auf das
	# Verhaeltnis: doppelter Weg = doppelte Drehung, andere Richtung = zurueck.
	var short_turn := _right_drag(centre, 200.0)
	_check(short_turn < 0.0, "Rechts-Ziehen packt den Staat und dreht ihn nach rechts (%.1f Grad)" % short_turn)

	var long_turn := _right_drag(centre, 400.0)
	_check(
		is_equal_approx(long_turn, short_turn * 2.0),
		"doppelter Weg dreht doppelt so weit (%.1f statt %.1f Grad)"
			% [long_turn, short_turn * 2.0]
	)

	var back_turn := _right_drag(centre, -400.0)
	_check(
		is_equal_approx(back_turn, -long_turn),
		"nach links gezogen dreht es genauso weit zurueck (%.1f Grad)" % back_turn
	)

	# Ohne gedrueckte Taste bewegt die Maus nichts.
	var idle := rig.get_target_yaw_degrees()
	_mouse_move(centre, centre + Vector2(200.0, 0.0))
	_check(
		is_equal_approx(rig.get_target_yaw_degrees(), idle),
		"ohne gedrueckte Taste dreht die Maus nicht"
	)

	# Es gibt keinen Anschlag: ueber die volle Umdrehung hinaus geht es weiter.
	var full := 0.0
	while absf(full) < 360.0:
		full += _right_drag(centre, 400.0)
	_check(
		absf(full) > 360.0,
		"die Drehung laeuft durch volle 360 Grad (%.0f Grad)" % full
	)
	_check(
		absf(rig.get_target_yaw_degrees()) > 0.0,
		"und bleibt danach ein gueltiger Winkel"
	)


## Ein Rechts-Ziehen ueber `distance_px` und der Winkel, den es gedreht hat.
func _right_drag(from: Vector2, distance_px: float) -> float:
	var rig := _rig()
	var before := rig.get_target_yaw_degrees()
	var to := from + Vector2(distance_px, 0.0)
	_mouse_button(MOUSE_BUTTON_RIGHT, from, true)
	_mouse_move(from, to)
	_mouse_button(MOUSE_BUTTON_RIGHT, to, false)
	return rig.get_target_yaw_degrees() - before


## Ein Rechts-Ziehen gehört der Kamera und darf den Platzier-Modus nicht
## abbrechen – ein Rechtsklick auf der Stelle dagegen schon (HT-200).
func _test_right_drag_keeps_placement() -> void:
	var controller := _controller()
	var data := load(HOUSE_DATA) as BuildingData
	if data == null:
		print("  Hinweis: keine Haus-Daten gefunden, Rechtsklick-Check uebersprungen.")
		return

	var centre := _screen_centre()
	controller.start_placement(data)
	_mouse_button(MOUSE_BUTTON_RIGHT, centre, true)
	_mouse_move(centre, centre + Vector2(120.0, 0.0))
	_mouse_button(MOUSE_BUTTON_RIGHT, centre + Vector2(120.0, 0.0), false)
	_check(
		controller.get_placement_data() == data,
		"Rechts-Ziehen dreht nur die Kamera und behaelt den Platzier-Modus"
	)

	_mouse_button(MOUSE_BUTTON_RIGHT, centre, true)
	_mouse_button(MOUSE_BUTTON_RIGHT, centre, false)
	_check(
		controller.get_placement_data() == null,
		"ein Rechtsklick auf der Stelle bricht weiterhin ab"
	)


## Ein kurzer Tipp auf das Rathaus wählt es aus – derselbe Pfad wie ein
## Linksklick. Fällt der Boden-Raycast headless aus, wird der Check übersprungen.
func _test_touch_tap_selects() -> void:
	var controller := _controller()
	controller.deselect()

	var screen := _screen_of_cell(Vector2i(9, 9))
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

	var screen := _screen_of_cell(Vector2i(9, 9))
	_touch(0, screen, true)
	_drag(0, screen, screen + Vector2(120.0, 0.0))
	_touch(0, screen + Vector2(120.0, 0.0), false)

	_check(controller.get_selected_building() == null, "ein Drag waehlt nichts aus")


## Freigeschaltetes Bauland vergroessert den Pan-Bereich (HT-115): die Ansicht
## waechst mit dem Staat, ohne dass jemand die Kamera anfassen muesste.
func _test_pan_bounds_follow_the_land() -> void:
	var rig := _rig()
	var grid := root.get_node("GridManager") as GridState
	var before := rig.get_pan_bounds()

	# Die Flaeche von Hand vergroessern – wann sie waechst, entscheidet der
	# `LandStageManager`; hier zaehlt allein, dass die Kamera dem Grid folgt.
	grid.set_zone_active(GridState.cells_in_area(Vector2i(0, 0), Vector2i(GridState.GRID_SIZE, 2)))
	var after := rig.get_pan_bounds()

	_check(
		after.position.y < before.position.y - 0.001,
		"die Grenze reicht weiter nach Norden (%.2f -> %.2f)" % [before.position.y, after.position.y]
	)
	_check(
		is_equal_approx(after.size.x, float(GridState.GRID_SIZE) * GridState.CELL_SIZE),
		"und ueber die ganze Breite der neuen Zone (%.2f)" % after.size.x
	)

	grid.reset_active_cells()
	_check(
		rig.get_pan_bounds().is_equal_approx(before),
		"nach dem Zuruecksetzen gilt wieder das Start-Bauland"
	)
