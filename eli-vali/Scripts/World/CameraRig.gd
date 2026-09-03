extends Node3D
class_name CameraRig
## RTS-Kamera für die Staatsansicht.
##
## Das Rig (dieser Node3D) ist der Zielpunkt und wird über die Fläche bewegt –
## per WASD/Pfeiltasten und Bildschirmrand (Edge-Scroll). Die Kamera hängt als
## Kind in fester Neigung darüber; Zoom skaliert nur ihren lokalen Abstand.
##
## Pan wird auf die Staatsgrenze geclampt, Zoom auf Min/Max – so verlässt die
## Ansicht das Baugebiet nie. Alle Kennwerte sind `@export`, damit sich das
## Kamera-Gefühl ohne Code-Änderung einstellen lässt.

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

## Glättung des Zooms (höher = schneller am Ziel).
@export var zoom_smoothing: float = 12.0

## Halbe Kantenlänge des begrenzenden Gebiets. Wird beim Start automatisch vom
## `StateGround` übernommen (halbe `area_size`, bei der aktuellen Map 6.0).
@export var area_extent: float = 6.0

var _camera: Camera3D
var _zoom: float = 1.0
var _target_zoom: float = 1.0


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
	elif event is InputEventMagnifyGesture:
		# Touch-/Trackpad-Pinch: factor > 1 heißt "aufziehen" = näher heranzoomen.
		_set_target_zoom(_target_zoom / event.factor)


func _set_target_zoom(value: float) -> void:
	_target_zoom = clampf(value, min_zoom, max_zoom)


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
	var result := Vector2.ZERO

	# Nur scrollen, wenn der Mauszeiger tatsächlich im Fenster liegt.
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > size.x or mouse.y > size.y:
		return result

	if mouse.x <= edge_scroll_margin:
		result.x -= 1.0
	elif mouse.x >= size.x - edge_scroll_margin:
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


func _clamp_to_area() -> void:
	var pos := global_position
	pos.x = clampf(pos.x, -area_extent, area_extent)
	pos.z = clampf(pos.z, -area_extent, area_extent)
	global_position = pos
