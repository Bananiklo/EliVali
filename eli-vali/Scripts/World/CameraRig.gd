extends Node3D
class_name CameraRig
## RTS-Kamera für die Staatsansicht.
##
## Das Rig (dieser Node3D) ist der Zielpunkt und wird über die Fläche bewegt –
## per WASD/Pfeiltasten und Bildschirmrand (Edge-Scroll) auf dem Desktop, per
## Ein-Finger-Drag auf Touch (HT-81). Die Kamera hängt als Kind in fester
## Neigung darüber; Zoom skaliert nur ihren lokalen Abstand – per Mausrad,
## macOS-Magnify-Gesture oder Zwei-Finger-Pinch (HT-82).
##
## Pan wird auf die Staatsgrenze geclampt, Zoom auf Min/Max – so verlässt die
## Ansicht das Baugebiet nie. Alle Kennwerte sind `@export`, damit sich das
## Kamera-Gefühl ohne Code-Änderung einstellen lässt.
##
## Touch-Pan und -Pinch sind ground-locked: der Weltpunkt unter dem Finger (bzw.
## unter dem Pinch-Mittelpunkt) bleibt dort. Dadurch stimmt die Empfindlichkeit
## bei jedem Zoom automatisch; `touch_pan_sensitivity` / `touch_zoom_sensitivity`
## skalieren nur zusätzlich.

## Pan-Geschwindigkeit in Welt-Einheiten pro Sekunde (bei Zoom-Faktor 1).
@export var pan_speed: float = 12.0

## Breite des randsensitiven Streifens fürs Edge-Scrolling in Pixeln.
@export var edge_scroll_margin: float = 16.0

## Edge-Scrolling an/aus (im Fenstermodus gelegentlich störend).
@export var edge_scroll_enabled: bool = true

## Neigung der Kamera in Grad – negativ blickt nach unten.
@export var camera_pitch_deg: float = -50.0

## Höhe und Abstand der Kamera bei Zoom-Faktor 1.
@export var camera_height: float = 11.0
@export var camera_distance: float = 9.0

## Zoom-Grenzen als Faktor auf Höhe/Abstand (kleiner = näher dran).
@export var min_zoom: float = 0.55
@export var max_zoom: float = 2.0

## Zoom-Änderung pro Mausrad-Tick.
@export var zoom_step: float = 0.12

## Empfindlichkeit des Ein-Finger-Pan (HT-81). 1.0 = Karte folgt dem Finger 1:1;
## kleiner = träger, größer = flotter.
@export var touch_pan_sensitivity: float = 1.0

## Empfindlichkeit des Pinch-Zoom (HT-82) als Exponent auf das Abstandsverhältnis
## der zwei Finger. 1.0 = direkt, <1 = ruhiger, >1 = aggressiver.
@export var touch_zoom_sensitivity: float = 1.0

## Glättung des Zooms (höher = schneller am Ziel).
@export var zoom_smoothing: float = 12.0

## Halbe Kantenlänge des begrenzenden Gebiets. Wird beim Start automatisch vom
## `StateGround` übernommen (halbe `area_size`, bei der aktuellen Map 6.0).
@export var area_extent: float = 6.0

var _camera: Camera3D
var _zoom: float = 1.0
var _target_zoom: float = 1.0

# Breite des rechten Bildschirmstreifens, der von einer UI verdeckt ist
# (Baukatalog-Schublade, HT-196). Solange sie größer als 0 ist, gilt nur der
# Rest als Spielfläche.
var _right_inset: float = 0.0

# Aktive Berührungspunkte (Finger-Index → letzte Bildschirmposition). Pan (ein
# Eintrag) und Pinch-Zoom (zwei Einträge) teilen sich diesen Zustand.
var _touch_points: Dictionary = {}
# Fingerabstand des vorigen Pinch-Frames; 0, solange kein Pinch läuft.
var _pinch_last_distance: float = 0.0


func _ready() -> void:
	_camera = $Camera3D
	_camera.rotation_degrees = Vector3(camera_pitch_deg, 0.0, 0.0)

	_target_zoom = clampf(_target_zoom, min_zoom, max_zoom)
	_zoom = _target_zoom
	_apply_zoom()

	# Gebietsgrenze vom Boden übernehmen, falls vorhanden (Gruppe siehe StateGround).
	var ground := get_tree().get_first_node_in_group("state_ground")
	if ground != null and ground.has_method("get_area_extent"):
		area_extent = ground.get_area_extent()

	_clamp_to_area()


func _process(delta: float) -> void:
	_update_pan(delta)
	_update_zoom(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_target_zoom(_target_zoom - zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_target_zoom(_target_zoom + zoom_step)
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


# --- Sichtbare Spielfläche (HT-196) ---------------------------------------

## Meldet, dass die rechten `pixels` des Bildschirms von einer UI verdeckt sind
## (der ausgeklappte Baukatalog, HT-E48). Die Kamera rückt daraufhin so weit zur
## Seite, dass der Ausschnitt, der vorher mittig im Bild stand, mittig in der
## **freien** Fläche steht – der Staat wandert also unter der Schublade hervor,
## statt hinter ihr zu verschwinden.
##
## Bewusst nur ein Versatz der Kamera und kein zweiter Viewport: die Grenze der
## Staatsfläche, Pan, Zoom und alle Raycasts bleiben unverändert, es verschiebt
## sich allein, wo der Ausschnitt im Bild liegt.
func set_view_inset(pixels: float) -> void:
	_right_inset = maxf(0.0, pixels)
	_apply_view_offset()


## Der rechte Rand der Spielfläche in Bildschirmpixeln – alles rechts davon ist
## verdeckt. Auch das Edge-Scrolling hält sich daran, sonst schöbe schon der Weg
## zum Katalog-Knopf die Kamera weiter.
func playable_width() -> float:
	return maxf(1.0, get_viewport().get_visible_rect().size.x - _right_inset)


## Verschiebt die Kamera seitlich um genau den Weg, den ein Bodenpunkt zwischen
## Bildmitte und Mitte der freien Fläche zurücklegt.
##
## Der Versatz ist eine reine Verschiebung der Kamera und verschiebt damit **alle**
## Bodenpunkte um denselben Betrag – die Differenz zweier Bodenpunkte ist deshalb
## unabhängig davon, wie weit die Kamera gerade schon versetzt ist. Sie lässt sich
## also aus der Kamera in ihrer aktuellen Lage ausrechnen, ohne sie vorher
## zurückzustellen. Weil Weltmaß je Bildschirmpixel am Zoom hängt, wird der
## Versatz bei jeder Zoom-Änderung neu bestimmt (siehe `_apply_zoom`).
func _apply_view_offset() -> void:
	if _camera == null:
		return

	if is_zero_approx(_right_inset):
		_camera.position.x = 0.0
		return

	var screen: Vector2 = get_viewport().get_visible_rect().size
	var full_centre := Vector2(screen.x * 0.5, screen.y * 0.5)
	var free_centre := Vector2(playable_width() * 0.5, screen.y * 0.5)

	var at_full: Variant = _ground_point(full_centre)
	var at_free: Variant = _ground_point(free_centre)
	if at_full == null or at_free == null:
		return
	# Zuweisung, nicht Aufaddieren: die Differenz ist der **volle** nötige Versatz,
	# egal wie weit die Kamera gerade schon versetzt ist.
	_camera.position.x = (at_full - at_free).x


# --- Touch: Pan (HT-81) & Pinch-Zoom (HT-82) -----------------------------

## Führt Buch über die aktiven Finger. Beim Wechsel der Fingerzahl wird der
## Pinch-Bezug zurückgesetzt, sonst springt der Zoom, wenn ein zweiter Finger
## dazukommt oder abgehoben wird.
func _track_touch(touch: InputEventScreenTouch) -> void:
	if touch.pressed:
		_touch_points[touch.index] = touch.position
	else:
		_touch_points.erase(touch.index)
	_pinch_last_distance = 0.0


func _handle_touch_drag(drag: InputEventScreenDrag) -> void:
	_touch_points[drag.index] = drag.position

	if _touch_points.size() == 1:
		_pan_from_touch(drag)
	elif _touch_points.size() >= 2:
		_pinch_from_touch()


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


## Zwei-Finger-Pinch zoomt stufenlos zwischen `min_zoom` und `max_zoom`. Der
## Punkt unter dem Pinch-Mittelpunkt bleibt stabil, indem das Rig um die
## Verschiebung dieses Bodenpunkts nachgezogen wird. Der Pinch umgeht die
## Zoom-Glättung, damit er direkt am Finger klebt.
func _pinch_from_touch() -> void:
	var points: Array = _touch_points.values()
	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var distance: float = first.distance_to(second)
	var midpoint: Vector2 = (first + second) * 0.5

	if _pinch_last_distance > 0.0 and distance > 0.0:
		var ratio: float = pinch_zoom_ratio(_pinch_last_distance, distance)
		var before: Variant = _ground_point(midpoint)
		# Finger auseinander (ratio > 1) → näher heran → kleinerer Zoom-Faktor.
		_target_zoom = clampf(_target_zoom / pow(ratio, touch_zoom_sensitivity), min_zoom, max_zoom)
		_zoom = _target_zoom
		_apply_zoom()
		if before != null:
			var after: Variant = _ground_point(midpoint)
			if after != null:
				var shift: Vector3 = before - after
				shift.y = 0.0
				global_position += shift
				_clamp_to_area()

	_pinch_last_distance = distance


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


func _update_pan(delta: float) -> void:
	var direction := Vector2.ZERO
	direction.x = Input.get_axis("camera_pan_left", "camera_pan_right")
	direction.y = Input.get_axis("camera_pan_forward", "camera_pan_back")

	if edge_scroll_enabled and get_window().has_focus():
		direction += _edge_scroll_direction()

	if direction == Vector2.ZERO:
		return

	direction = direction.limit_length(1.0)
	# Bewegung in der XZ-Ebene; "forward" (W / oberer Rand) schiebt nach -Z.
	# Näher gezoomt (_zoom klein) wird langsamer gepannt, damit es fein bleibt.
	var motion := Vector3(direction.x, 0.0, direction.y) * pan_speed * _zoom * delta
	global_position += motion
	_clamp_to_area()


func _edge_scroll_direction() -> Vector2:
	var viewport := get_viewport()
	var mouse := viewport.get_mouse_position()
	var size := viewport.get_visible_rect().size
	# Der rechte Rand der Spielfläche, nicht der des Fensters: über einer offenen
	# Schublade (HT-196) soll die Kamera nicht davonlaufen.
	var right_edge: float = playable_width()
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


func _update_zoom(delta: float) -> void:
	if is_equal_approx(_zoom, _target_zoom):
		return
	var weight := clampf(zoom_smoothing * delta, 0.0, 1.0)
	_zoom = lerpf(_zoom, _target_zoom, weight)
	if absf(_zoom - _target_zoom) < 0.001:
		_zoom = _target_zoom
	_apply_zoom()


func _apply_zoom() -> void:
	_camera.position = Vector3(0.0, camera_height * _zoom, camera_distance * _zoom)
	# Wie viele Weltmeter ein Bildschirmpixel breit ist, hängt am Zoom – der
	# Seitenversatz für die verdeckte Fläche (HT-196) muss also mitwandern.
	_apply_view_offset()


func _clamp_to_area() -> void:
	var pos := global_position
	pos.x = clampf(pos.x, -area_extent, area_extent)
	pos.z = clampf(pos.z, -area_extent, area_extent)
	global_position = pos
