extends Node3D
class_name CameraRig
## RTS-Kamera für die Staatsansicht.
##
## Das Rig (dieser Node3D) ist der Zielpunkt und wird über die Fläche bewegt –
## per WASD/Pfeiltasten und Bildschirmrand (Edge-Scroll) auf dem Desktop, per
## Ein-Finger-Drag auf Touch (HT-81). Es trägt außerdem die Drehung der Ansicht
## (Yaw, HT-198/HT-200): gedrückte rechte Maustaste + Ziehen, Q/E oder ein
## seitliches Zwei-Finger-Streifen drehen den Blick um die Mitte der Baufläche,
## wo das Rathaus steht.
##
## Die Drehung ist **unbegrenzt**: sie läuft durch volle 360° und lässt jedes
## Gebäude auch von hinten sehen. Es gibt bewusst keinen Anschlag – nur eine
## Rückfaltung nach vollen Umdrehungen, damit der Winkel nicht davonläuft.
##
## Die Kamera hängt als Kind darüber, auf einem Ausleger fester Länge
## (`camera_boom_length`), der mit dem Zoom skaliert – per Mausrad,
## macOS-Magnify-Gesture oder Zwei-Finger-Pinch (HT-82). Ihre Neigung ist kein
## fester Wert mehr, sondern hängt am Zoom (HT-199): weit draußen blickt sie fast
## senkrecht von oben, nah dran schräg – aber nie flacher als
## `FLATTEST_PITCH_DEG`, die Kamera bleibt immer in der Luft.
##
## Pan wird auf die Staatsgrenze geclampt, Zoom auf Min/Max – so verlässt die
## Ansicht das Baugebiet nie. Alle Kennwerte sind `@export`, damit sich das
## Kamera-Gefühl ohne Code-Änderung einstellen lässt.
##
## Die Ansicht bleibt außerdem für jede UI fix: eine geöffnete Baukatalog-
## Schublade oder ein anderes Overlay legt sich über das Bild, ohne dass die
## Kamera zur Seite ausweicht – wer die Perspektive kennt, soll sie nicht unter
## sich wegrutschen sehen.
##
## Touch-Pan und -Pinch sind ground-locked: der Weltpunkt unter dem Finger (bzw.
## unter dem Pinch-Mittelpunkt) bleibt dort. Dadurch stimmt die Empfindlichkeit
## bei jedem Zoom automatisch; `touch_pan_sensitivity` / `touch_zoom_sensitivity`
## skalieren nur zusätzlich.

## Welche der beiden Zwei-Finger-Gesten ein Frame ist. Sie schließen sich
## gegenseitig aus – ein Frame zoomt oder dreht, nie beides (HT-198).
enum TwoFinger { NONE, ZOOM, ROTATE }

## Mitte der Baufläche und damit Drehpunkt der Kamera: die Fläche reicht von
## -`area_extent` bis +`area_extent`, ihre Mitte ist der Weltursprung – dort
## steht das Rathaus.
const AREA_CENTRE: Vector3 = Vector3.ZERO

## Senkrecht von oben – die steilste mögliche Neigung.
const STEEPEST_PITCH_DEG: float = -90.0

## Flachste zulässige Neigung (HT-199). Die Kamera bleibt immer in der Luft;
## eine ebenerdige oder horizontnahe Sicht ist bewusst nicht vorgesehen, darum
## begrenzt dieser Wert beide Neigungs-Kennwerte.
const FLATTEST_PITCH_DEG: float = -45.0

## Pan-Geschwindigkeit in Welt-Einheiten pro Sekunde (bei Zoom-Faktor 1).
@export var pan_speed: float = 12.0

## Breite des randsensitiven Streifens fürs Edge-Scrolling in Pixeln.
@export var edge_scroll_margin: float = 16.0

## Edge-Scrolling an/aus (im Fenstermodus gelegentlich störend).
@export var edge_scroll_enabled: bool = true

## Neigung bei ganz herangezoomter Ansicht (`min_zoom`) – die schräge Sicht.
@export_range(-90.0, -45.0, 0.5) var camera_pitch_near_deg: float = -45.0

## Neigung bei ganz herausgezoomter Ansicht (`max_zoom`) – die Top-View.
@export_range(-90.0, -45.0, 0.5) var camera_pitch_far_deg: float = -85.0

## Abstand der Kamera vom Rig bei Zoom-Faktor 1. Wie viel davon Höhe und wie
## viel waagerechter Abstand ist, entscheidet die Neigung – darum ein Ausleger
## statt getrennter Höhe/Abstand.
@export var camera_boom_length: float = 14.2

## Zoom-Grenzen als Faktor auf die Auslegerlänge (kleiner = näher dran).
@export var min_zoom: float = 0.55
@export var max_zoom: float = 2.0

## Zoom-Änderung pro Mausrad-Tick.
@export var zoom_step: float = 0.12

## Dreh-Geschwindigkeit der Tastatur-Steuerung (Q/E) in Grad pro Sekunde.
@export var rotate_speed_deg: float = 90.0

## Empfindlichkeit des Ein-Finger-Pan (HT-81). 1.0 = Karte folgt dem Finger 1:1;
## kleiner = träger, größer = flotter.
@export var touch_pan_sensitivity: float = 1.0

## Empfindlichkeit des Pinch-Zoom (HT-82) als Exponent auf das Abstandsverhältnis
## der zwei Finger. 1.0 = direkt, <1 = ruhiger, >1 = aggressiver.
@export var touch_zoom_sensitivity: float = 1.0

## Empfindlichkeit der Zwei-Finger-Drehung (HT-198) in **Grad je Pixel**, den der
## Mittelpunkt zwischen den Fingern seitlich wandert.
@export var touch_rotate_sensitivity: float = 0.35

## Empfindlichkeit der Drehung mit gedrückter rechter Maustaste (HT-200) in
## **Grad je Pixel** Mausbewegung. Getrennt vom Touch-Wert, weil sich Maus und
## Finger unterschiedlich anfühlen: eine Bildschirmbreite ≈ eine halbe Umdrehung.
@export var mouse_rotate_sensitivity: float = 0.25

## Totzone in Pixeln, unter der ein Zwei-Finger-Frame weder als Zoom noch als
## Drehung zählt – gegen Zittern beim Aufsetzen der Finger.
@export var two_finger_deadzone_px: float = 1.5

## Glättung des Zooms (höher = schneller am Ziel).
@export var zoom_smoothing: float = 12.0

## Dauer der Anflugfahrt beim ersten Blick auf einen neuen Staat (HT-173).
## 0 schaltet sie ab.
@export var intro_seconds: float = 2.0

## Zoom, aus dem die Fahrt startet – die Übersicht. Wird auf `min_zoom`/`max_zoom`
## geklemmt.
@export var intro_zoom: float = 2.0

## Wie weit die Fahrt hinter der Zielposition beginnt (Welt-Einheiten auf Z).
## Zusammen mit dem Zoom ergibt das den Anflug von hinten oben.
@export var intro_offset: float = 6.0

## Glättung der Drehung (höher = schneller am Ziel). Analog zu `zoom_smoothing`,
## damit sich beide Gesten gleich anfühlen.
@export var rotate_smoothing: float = 12.0

## Halbe Kantenlänge des begrenzenden Gebiets. Wird beim Start automatisch vom
## `StateGround` übernommen (halbe `area_size`, bei der aktuellen Map 6.0).
##
## Seit der Bauland-Expansion (HT-115) ist das nur noch die **Rückfallebene**:
## gibt es einen `GridManager`, folgt der Pan-Clamp der wirklich bebaubaren
## Fläche (`get_pan_bounds()`) und nicht mehr dem festen Rahmen der Karte.
@export var area_extent: float = 6.0

var _camera: Camera3D
var _zoom: float = 1.0
var _target_zoom: float = 1.0

# Anflugfahrt beim ersten Blick (HT-173): läuft sie gerade, und womit.
var _intro_active: bool = false
var _intro_tween: Tween = null

# Grid für den Pan-Clamp (HT-115); `null` in Szenen ohne Autoloads.
var _grid: GridState = null

# Erlaubter Bereich des Zielpunkts in der XZ-Ebene, aus der aktiven Fläche
# abgeleitet. Wird bei jeder Freischaltung neu gesetzt.
var _pan_bounds: Rect2 = Rect2()

# Drehung um die Mitte der Baufläche im Bogenmaß. `_yaw` zieht geglättet zum
# `_target_yaw` nach; beide wandern immer gemeinsam (siehe `_update_rotation`).
var _yaw: float = 0.0
var _target_yaw: float = 0.0

# Rechte Maustaste wird gehalten – jede Mausbewegung dreht dann die Ansicht.
var _mouse_rotating: bool = false

# Aktive Berührungspunkte (Finger-Index → letzte Bildschirmposition). Pan (ein
# Eintrag) und die Zwei-Finger-Gesten (zwei Einträge) teilen sich diesen Zustand.
var _touch_points: Dictionary = {}
# Fingerabstand und Mittelpunkt des vorigen Zwei-Finger-Frames. Der Abstand ist
# 0, solange keine Zwei-Finger-Geste läuft.
var _two_finger_last_distance: float = 0.0
var _two_finger_last_midpoint: Vector2 = Vector2.ZERO


func _ready() -> void:
	_camera = $Camera3D

	_target_zoom = clampf(_target_zoom, min_zoom, max_zoom)
	_zoom = _target_zoom
	_apply_camera_transform()

	# Gebietsgrenze vom Boden übernehmen, falls vorhanden (Gruppe siehe StateGround).
	var ground := get_tree().get_first_node_in_group("state_ground")
	if ground != null and ground.has_method("get_area_extent"):
		area_extent = ground.get_area_extent()

	# Der eigentliche Anschlag ist die bebaubare Fläche (HT-115): der Staat
	# beginnt kleiner als die Karte und wächst über freigeschaltete Bauland-Zonen.
	# Die Ansicht wächst mit – dass sich die Grenze bewegt, ist Teil des
	# Fortschritts.
	_grid = get_node_or_null("/root/GridManager") as GridState
	if _grid != null:
		_grid.active_cells_changed.connect(_on_active_cells_changed)
	_refresh_pan_bounds()

	_clamp_to_area()

	# Erster Blick auf einen frischen Staat (HT-173): der Startbildschirm hat das
	# angemeldet, hier wird es abgeholt – einmal, und nur für ein neues Spiel.
	var game_state := get_node_or_null("/root/GameManager") as GameState
	if game_state != null and game_state.pending_intro:
		game_state.pending_intro = false
		play_intro()


func _process(delta: float) -> void:
	# Während der Anflugfahrt (HT-173) gehört die Kamera der Fahrt: Pan, Zoom und
	# Drehung ziehen erst wieder nach, wenn sie durch oder abgebrochen ist.
	if _intro_active:
		return
	_update_two_finger()
	_update_rotation(delta)
	_update_pan(delta)
	_update_zoom(delta)


func _unhandled_input(event: InputEvent) -> void:
	# Die Anflugfahrt (HT-173) endet, sobald der Spieler etwas tut – eine bloße
	# Mausbewegung zählt nicht, die passiert auch ohne Absicht.
	if _intro_active and _is_deliberate_input(event):
		finish_intro()

	var button := event as InputEventMouseButton
	if button != null:
		if button.button_index == MOUSE_BUTTON_RIGHT:
			# Gedrückt halten und ziehen dreht die Ansicht (HT-200). Der
			# `BuildController` bricht beim Loslassen nur ab, wenn der Zeiger
			# stehengeblieben ist – Drehen kostet also keine Platzierung.
			_mouse_rotating = button.pressed
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_target_zoom(_target_zoom - zoom_step)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_target_zoom(_target_zoom + zoom_step)
		return

	var motion := event as InputEventMouseMotion
	if motion != null:
		if _mouse_rotating:
			# Umgekehrtes Vorzeichen zur Zwei-Finger-Drehung (HT-198): die rechte
			# Maustaste "packt" die Welt wie ein Zeigefinger auf einem Globus – nach
			# rechts gezogen schiebt sich der Staat unter dem Zeiger nach rechts, die
			# Kamera dreht sich also nach links um ihn herum, statt der Bewegung zu
			# folgen.
			_rotate_by_pointer(-motion.relative.x, mouse_rotate_sensitivity)
		return

	if event is InputEventMagnifyGesture:
		# Trackpad-Pinch (macOS): factor > 1 heißt "aufziehen" = näher heranzoomen.
		_set_target_zoom(_target_zoom / event.factor)
		return

	var touch := event as InputEventScreenTouch
	if touch != null:
		_track_touch(touch)
		return

	var drag := event as InputEventScreenDrag
	if drag != null:
		_handle_touch_drag(drag)


func _set_target_zoom(value: float) -> void:
	_target_zoom = clampf(value, min_zoom, max_zoom)


## Aktueller, geglätteter Drehwinkel der Ansicht in Grad.
func get_yaw_degrees() -> float:
	return rad_to_deg(_yaw)


## Angesteuerter Drehwinkel in Grad; die Ansicht zieht geglättet nach.
func get_target_yaw_degrees() -> float:
	return rad_to_deg(_target_yaw)


## Aktuelle Neigung der Kamera in Grad (negativ blickt nach unten).
func get_pitch_degrees() -> float:
	return pitch_for_zoom(_zoom, min_zoom, max_zoom, _near_pitch_deg(), _far_pitch_deg())


# --- Touch: Pan (HT-81), Pinch-Zoom (HT-82) & Drehung (HT-198) -----------

## Führt Buch über die aktiven Finger. Beim Wechsel der Fingerzahl wird der
## Bezug der Zwei-Finger-Geste neu gesetzt, sonst springt Zoom oder Drehung,
## wenn ein zweiter Finger dazukommt oder abgehoben wird.
func _track_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_touch_points[touch.index] = touch.position
	else:
		_touch_points.erase(touch.index)
	_reset_two_finger_reference()


## Setzt Abstand und Mittelpunkt der Zwei-Finger-Geste auf die aktuelle
## Fingerstellung. Mit weniger als zwei Fingern gibt es keinen Bezug (Abstand 0),
## und die nächste Auswertung beginnt wieder bei null.
func _reset_two_finger_reference() -> void:
	if _touch_points.size() < 2:
		_two_finger_last_distance = 0.0
		_two_finger_last_midpoint = Vector2.ZERO
		return
	var points: Array = _touch_points.values()
	_two_finger_last_distance = points[0].distance_to(points[1])
	_two_finger_last_midpoint = (points[0] + points[1]) * 0.5


func _handle_touch_drag(drag: InputEventScreenDrag) -> void:
	_touch_points[drag.index] = drag.position

	# Ein Finger pannt sofort am Ereignis – ground-locked ist das exakt.
	# Zwei Finger werden dagegen einmal pro Frame ausgewertet
	# (`_update_two_finger`): Godot liefert je Finger ein eigenes Ereignis, und
	# für sich betrachtet sähe jedes gemeinsame Streifen wie ein Pinch aus
	# (ein Finger nähert sich dem anderen). Erst die Stellung beider Finger am
	# Frame-Ende sagt, welche Geste gemeint war.
	if _touch_points.size() == 1:
		_pan_from_touch(drag)


## Ein-Finger-Drag zieht die Karte: der Bodenpunkt unter der vorigen
## Fingerposition wandert unter die neue. `touch_pan_sensitivity` skaliert nur
## zusätzlich. Der Clamp auf die Staatsgrenze bleibt.
func _pan_from_touch(drag: InputEventScreenDrag) -> void:
	var before: Variant = _ground_point(drag.position - drag.relative)
	var after: Variant = _ground_point(drag.position)
	if before == null or after == null:
		return
	var delta: Vector3 = (before - after) * touch_pan_sensitivity
	delta.y = 0.0
	global_position += delta
	_clamp_to_area()


## Wertet die Stellung beider Finger einmal je Frame aus und verteilt sie auf
## genau eine der beiden Gesten: Pinch zoomt (HT-82), gemeinsames seitliches
## Streifen dreht (HT-198).
##
## Der Bezugswert wird nur fortgeschrieben, wenn tatsächlich eine Geste
## ausgelöst hat. Bleibt der Frame unter der Totzone, summiert sich die Bewegung
## dadurch über mehrere Frames auf – sonst ginge langsames Drehen verloren.
func _update_two_finger() -> void:
	if _touch_points.size() < 2 or _two_finger_last_distance <= 0.0:
		return

	var points: Array = _touch_points.values()
	var distance: float = points[0].distance_to(points[1])
	if distance <= 0.0:
		return
	var midpoint: Vector2 = (points[0] + points[1]) * 0.5

	var slide: float = midpoint.x - _two_finger_last_midpoint.x
	var spread: float = distance - _two_finger_last_distance
	var gesture: TwoFinger = classify_two_finger(spread, slide, two_finger_deadzone_px)
	if gesture == TwoFinger.NONE:
		return

	if gesture == TwoFinger.ZOOM:
		_zoom_from_pinch(distance, midpoint)
	else:
		_rotate_by_pointer(slide, touch_rotate_sensitivity)

	_two_finger_last_distance = distance
	_two_finger_last_midpoint = midpoint


## Zwei-Finger-Pinch zoomt stufenlos zwischen `min_zoom` und `max_zoom`. Der
## Punkt unter dem Pinch-Mittelpunkt bleibt stabil, indem das Rig um die
## Verschiebung dieses Bodenpunkts nachgezogen wird. Der Pinch umgeht die
## Zoom-Glättung, damit er direkt am Finger klebt.
func _zoom_from_pinch(distance: float, midpoint: Vector2) -> void:
	var ratio: float = pinch_zoom_ratio(_two_finger_last_distance, distance)
	var before: Variant = _ground_point(midpoint)
	# Finger auseinander (ratio > 1) → näher heran → kleinerer Zoom-Faktor.
	_target_zoom = clampf(_target_zoom / pow(ratio, touch_zoom_sensitivity), min_zoom, max_zoom)
	_zoom = _target_zoom
	_apply_camera_transform()
	if before == null:
		return
	var after: Variant = _ground_point(midpoint)
	if after == null:
		return
	var shift: Vector3 = before - after
	shift.y = 0.0
	global_position += shift
	_clamp_to_area()


## Dreht die Ansicht um den seitlichen Weg eines Zeigers – zwei Finger (HT-198)
## oder die gedrückte rechte Maustaste (HT-200), je mit eigener Empfindlichkeit
## **und eigenem Vorzeichen** (siehe Aufrufer): Zwei-Finger-Wischen dreht direkt
## mit der Bewegung, die rechte Maustaste dagegen wie ein Griff, der die Welt
## packt. Gesetzt wird nur das Ziel, `_update_rotation` zieht geglättet nach. Es
## gibt keinen Anschlag – die Ansicht läuft durch 360°.
func _rotate_by_pointer(slide_px: float, sensitivity: float) -> void:
	_target_yaw += deg_to_rad(slide_px * sensitivity)


## Schnittpunkt des Kamerastrahls durch einen Bildschirmpunkt mit der Bodenebene
## y = 0. `null`, wenn der Strahl waagerecht läuft oder nach oben zeigt.
func _ground_point(screen_position: Vector2) -> Variant:
	if _camera == null:
		return null
	var origin := _camera.project_ray_origin(screen_position)
	var direction := _camera.project_ray_normal(screen_position)
	if absf(direction.y) < 0.00001:
		return null
	var distance := -origin.y / direction.y
	if distance < 0.0:
		return null
	return origin + direction * distance


## Verhältnis zweier Pinch-Abstände (aktuell / vorher). Ohne gültigen Vorwert
## 1.0 – kein Sprung im ersten Pinch-Frame. Rein, seiteneffektfrei (getestet).
static func pinch_zoom_ratio(previous_distance: float, current_distance: float) -> float:
	if previous_distance <= 0.0:
		return 1.0
	return current_distance / previous_distance


## Ordnet einen Zwei-Finger-Frame genau einer Geste zu (HT-198): Ändert sich der
## Fingerabstand (`spread_delta`) stärker, als der Mittelpunkt seitlich wandert
## (`slide_delta`), ist es ein Pinch und damit Zoom; wandern beide Finger
## stattdessen gemeinsam zur Seite, ist es eine Drehung. Unterhalb der Totzone
## passiert nichts, beides zugleich gibt es nie. Rein, seiteneffektfrei (getestet).
static func classify_two_finger(
	spread_delta: float, slide_delta: float, deadzone_px: float
) -> TwoFinger:
	var spread: float = absf(spread_delta)
	var slide: float = absf(slide_delta)
	if spread < deadzone_px and slide < deadzone_px:
		return TwoFinger.NONE
	if spread >= slide:
		return TwoFinger.ZOOM
	return TwoFinger.ROTATE


## Neigung in Grad für einen Zoom-Faktor (HT-199): ganz herangezoomt die schräge
## Ansicht (`near_deg`), ganz herausgezoomt die Top-View (`far_deg`), dazwischen
## linear. Rein, seiteneffektfrei (getestet).
static func pitch_for_zoom(
	zoom: float, zoom_min: float, zoom_max: float, near_deg: float, far_deg: float
) -> float:
	if zoom_max <= zoom_min:
		return near_deg
	var weight: float = clampf((zoom - zoom_min) / (zoom_max - zoom_min), 0.0, 1.0)
	return lerpf(near_deg, far_deg, weight)


## Pan-Richtung in der XZ-Ebene für eine Eingaberichtung (x = rechts,
## y = vorwärts als -1) und den aktuellen Drehwinkel (HT-198): "vorwärts" zeigt
## immer von der Kamera weg statt stur nach -Z, sonst fühlte sich W nach einer
## 90°-Drehung falsch an. Rein, seiteneffektfrei (getestet).
static func pan_motion(direction: Vector2, yaw: float) -> Vector3:
	return Vector3(direction.x, 0.0, direction.y).rotated(Vector3.UP, yaw)


func _update_pan(delta: float) -> void:
	var direction := Vector2.ZERO
	direction.x = Input.get_axis("camera_pan_left", "camera_pan_right")
	direction.y = Input.get_axis("camera_pan_forward", "camera_pan_back")

	if edge_scroll_enabled and get_window().has_focus():
		direction += _edge_scroll_direction()

	if direction == Vector2.ZERO:
		return

	direction = direction.limit_length(1.0)
	# Bewegung in der XZ-Ebene, gedreht mit der Blickrichtung (`pan_motion`).
	# Näher gezoomt (_zoom klein) wird langsamer gepannt, damit es fein bleibt.
	global_position += pan_motion(direction, _yaw) * pan_speed * _zoom * delta
	_clamp_to_area()


func _edge_scroll_direction() -> Vector2:
	var viewport := get_viewport()
	var mouse := viewport.get_mouse_position()
	var size := viewport.get_visible_rect().size
	var right_edge: float = size.x
	var result := Vector2.ZERO

	# Nur scrollen, wenn der Mauszeiger tatsächlich im Fenster liegt.
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > size.x or mouse.y > size.y:
		return result

	if mouse.x <= edge_scroll_margin:
		result.x -= 1.0
	elif mouse.x >= right_edge - edge_scroll_margin and mouse.x <= right_edge:
		result.x += 1.0
	if mouse.y <= edge_scroll_margin:
		result.y -= 1.0
	elif mouse.y >= size.y - edge_scroll_margin:
		result.y += 1.0

	return result


## Tastatur-Äquivalent zur Dreh-Geste (Q/E) und Glättung der Drehung. Wie beim
## Zoom setzt jede Eingabe nur das Ziel; die Ansicht zieht mit `rotate_smoothing`
## stufenlos nach, damit es keine Sprünge gibt.
func _update_rotation(delta: float) -> void:
	# Fängt ein Panel das Loslassen der rechten Maustaste ab, käme das Ereignis
	# hier nie an und die Ansicht bliebe an der Maus kleben – darum gilt der
	# tatsächliche Tastenzustand.
	if _mouse_rotating and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_mouse_rotating = false

	var axis: float = Input.get_axis("camera_rotate_left", "camera_rotate_right")
	if not is_zero_approx(axis):
		_target_yaw += deg_to_rad(rotate_speed_deg) * axis * delta

	if is_equal_approx(_yaw, _target_yaw):
		return

	var weight := clampf(rotate_smoothing * delta, 0.0, 1.0)
	var next := lerpf(_yaw, _target_yaw, weight)
	if absf(next - _target_yaw) < 0.0001:
		next = _target_yaw
	_apply_yaw(next - _yaw)

	# Nach vollen Umdrehungen beide Winkel gemeinsam zurückfalten, damit sie über
	# eine lange Sitzung nicht davonlaufen. Ihre Differenz – und damit die
	# Glättung – bleibt dabei unverändert.
	if absf(_yaw) > TAU:
		var turns: float = floorf(_yaw / TAU) * TAU
		_yaw -= turns
		_target_yaw -= turns
		rotation.y = _yaw


## Dreht die Ansicht um `delta_yaw` (Bogenmaß) um die Mitte der Baufläche: nicht
## nur der Blickwinkel kippt, auch der Zielpunkt kreist um `AREA_CENTRE` mit. So
## dreht sich der ganze Staat unter der Kamera weg, statt dass die Kamera nur an
## Ort und Stelle den Kopf wendet.
##
## Der Clamp bleibt danach zuständig: an der Staatsgrenze schiebt er den
## Zielpunkt ins Quadrat zurück, die Kamera verlässt das Gebiet also bei jedem
## Drehwinkel nicht.
func _apply_yaw(delta_yaw: float) -> void:
	if is_zero_approx(delta_yaw):
		return
	_yaw += delta_yaw
	rotation.y = _yaw
	var offset: Vector3 = global_position - AREA_CENTRE
	global_position = AREA_CENTRE + offset.rotated(Vector3.UP, delta_yaw)
	_clamp_to_area()


func _update_zoom(delta: float) -> void:
	if is_equal_approx(_zoom, _target_zoom):
		return
	var weight := clampf(zoom_smoothing * delta, 0.0, 1.0)
	_zoom = lerpf(_zoom, _target_zoom, weight)
	if absf(_zoom - _target_zoom) < 0.001:
		_zoom = _target_zoom
	_apply_camera_transform()


## Setzt Neigung und Lage der Kamera aus dem aktuellen Zoom. Beides hängt
## zusammen: die Kamera sitzt auf einem Ausleger der Länge
## `camera_boom_length * _zoom`, und die Neigung entscheidet, wie viel davon
## Höhe und wie viel waagerechter Abstand ist. Weil die Neigung am geglätteten
## `_zoom` hängt, ist auch ihr Übergang geglättet (HT-199).
func _apply_camera_transform() -> void:
	if _camera == null:
		return

	var pitch_deg: float = pitch_for_zoom(
		_zoom, min_zoom, max_zoom, _near_pitch_deg(), _far_pitch_deg()
	)
	_camera.rotation_degrees = Vector3(pitch_deg, 0.0, 0.0)

	var pitch := deg_to_rad(pitch_deg)
	var boom: float = camera_boom_length * _zoom
	_camera.position = Vector3(0.0, -sin(pitch) * boom, cos(pitch) * boom)


## Die beiden Neigungs-Kennwerte, hart auf den erlaubten Bereich begrenzt: nie
## steiler als senkrecht, nie flacher als `FLATTEST_PITCH_DEG`. Der Bereich ist
## eine Design-Vorgabe aus HT-199, kein einstellbarer Wert.
func _near_pitch_deg() -> float:
	return clampf(camera_pitch_near_deg, STEEPEST_PITCH_DEG, FLATTEST_PITCH_DEG)


func _far_pitch_deg() -> float:
	return clampf(camera_pitch_far_deg, STEEPEST_PITCH_DEG, FLATTEST_PITCH_DEG)


func _clamp_to_area() -> void:
	var pos := global_position
	pos.x = clampf(pos.x, _pan_bounds.position.x, _pan_bounds.end.x)
	pos.z = clampf(pos.z, _pan_bounds.position.y, _pan_bounds.end.y)
	global_position = pos


# --- Anflugfahrt beim ersten Blick (HT-173) ---------------------------------
# Ein neues Spiel begann bisher mit einem Sprung: Bild an, Rathaus da. Zwei
# Sekunden Anflug geben dem Ort Maßstab und sagen wortlos „das hier ist deine
# Fläche". Danach steht die Kamera exakt dort, wo sie ohne Fahrt gestanden hätte
# – die Fahrt ist ein Vorspann, keine andere Ausgangslage.

## Fährt einmal aus der Übersicht auf den Staat. Ohne Wirkung, wenn schon eine
## Fahrt läuft oder „Reduzierte Bewegung" (HT-153) an ist: wer Bewegung
## abbestellt hat, bekommt sofort die fertige Ansicht.
func play_intro() -> void:
	if _intro_active or intro_seconds <= 0.0 or _reduce_motion():
		return

	var target_zoom: float = _target_zoom
	var target_position: Vector3 = global_position

	_intro_active = true
	_zoom = clampf(intro_zoom, min_zoom, max_zoom)
	_target_zoom = target_zoom
	global_position = target_position + Vector3(0.0, 0.0, intro_offset)
	_clamp_to_area()
	_apply_camera_transform()

	_intro_tween = create_tween().set_parallel(true)
	_intro_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_intro_tween.tween_method(_set_intro_zoom, _zoom, target_zoom, intro_seconds)
	_intro_tween.tween_property(self, "global_position", target_position, intro_seconds)
	_intro_tween.chain().tween_callback(finish_intro)


## Beendet die Fahrt sofort und setzt Kamera und Zoom auf ihr Ziel. Genau das
## macht auch jede Eingabe während der Fahrt – der Spieler bekommt die Kontrolle
## im selben Moment, in dem er sie verlangt.
func finish_intro() -> void:
	if not _intro_active:
		return
	_intro_active = false

	if _intro_tween != null and _intro_tween.is_valid():
		_intro_tween.kill()
	_intro_tween = null

	_zoom = _target_zoom
	_clamp_to_area()
	_apply_camera_transform()


## Läuft die Fahrt gerade? Öffentlich, damit sie sich prüfen lässt.
func is_intro_active() -> bool:
	return _intro_active


func _set_intro_zoom(value: float) -> void:
	_zoom = value
	_apply_camera_transform()


## Ist das eine Eingabe, mit der jemand die Kontrolle verlangt? Statisch und
## seiteneffektfrei, damit die Abgrenzung ohne Szenenbaum prüfbar bleibt: Taste,
## Klick, Finger und Gesten ja – eine wandernde Maus nicht.
static func _is_deliberate_input(event: InputEvent) -> bool:
	return (
		event is InputEventKey
		or event is InputEventMouseButton
		or event is InputEventScreenTouch
		or event is InputEventScreenDrag
		or event is InputEventMagnifyGesture
		or event is InputEventJoypadButton
	)


func _reduce_motion() -> bool:
	var settings := get_node_or_null("/root/Settings") as SettingsStore
	return settings != null and settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)


# --- Pan-Grenze (HT-115) ----------------------------------------------------

## Der erlaubte Bereich des Zielpunkts in der XZ-Ebene (x/y des `Rect2` sind
## Welt-x/z). Öffentlich, damit sich der Anschlag prüfen lässt, ohne die Kamera
## an ihn heranzufahren.
func get_pan_bounds() -> Rect2:
	return _pan_bounds


## Leitet die Grenze aus der bebaubaren Fläche ab. Ohne Grid bleibt es beim
## quadratischen Rahmen aus `area_extent` – so bleibt eine Szene ohne Autoloads
## (Kit-Demo, Werkzeuge) bedienbar.
func _refresh_pan_bounds() -> void:
	var bounds: Rect2i = _grid.active_bounds() if _grid != null else Rect2i()
	if bounds.size == Vector2i.ZERO:
		_pan_bounds = Rect2(
			-area_extent, -area_extent, area_extent * 2.0, area_extent * 2.0
		)
		return

	# Von der Mitte der Eckzellen auf ihre Außenkanten: die Ansicht darf bis an
	# den Rand des Baulands, nicht nur bis zur letzten Zellmitte.
	var half: float = GridState.CELL_SIZE * 0.5
	var lowest: Vector3 = GridState.cell_to_world(bounds.position)
	var highest: Vector3 = GridState.cell_to_world(bounds.end - Vector2i.ONE)
	_pan_bounds = Rect2(
		Vector2(lowest.x - half, lowest.z - half),
		Vector2(highest.x - lowest.x + GridState.CELL_SIZE, highest.z - lowest.z + GridState.CELL_SIZE)
	)


func _on_active_cells_changed() -> void:
	_refresh_pan_bounds()
	_clamp_to_area()
