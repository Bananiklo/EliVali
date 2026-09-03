extends Node3D
class_name CameraRig
## RTS-Kamera für die Staatsansicht.
##
## Das Rig (dieser Node3D) ist der Zielpunkt und wird über die Fläche bewegt –
## per WASD/Pfeiltasten und Bildschirmrand (Edge-Scroll). Die Kamera hängt als
## Kind in fester Neigung darüber.
##
## Alle Kennwerte sind `@export`, damit sich das Kamera-Gefühl ohne
## Code-Änderung einstellen lässt.

## Pan-Geschwindigkeit in Welt-Einheiten pro Sekunde.
@export var pan_speed: float = 12.0

## Breite des randsensitiven Streifens fürs Edge-Scrolling in Pixeln.
@export var edge_scroll_margin: float = 16.0

## Edge-Scrolling an/aus (im Fenstermodus gelegentlich störend).
@export var edge_scroll_enabled: bool = true

## Neigung der Kamera in Grad – negativ blickt nach unten.
@export var camera_pitch_deg: float = -50.0

## Höhe und Abstand der Kamera über dem Rig.
@export var camera_height: float = 11.0
@export var camera_distance: float = 9.0

var _camera: Camera3D


func _ready() -> void:
	_camera = $Camera3D
	_camera.rotation_degrees = Vector3(camera_pitch_deg, 0.0, 0.0)
	_camera.position = Vector3(0.0, camera_height, camera_distance)


func _process(delta: float) -> void:
	_update_pan(delta)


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
	var motion := Vector3(direction.x, 0.0, direction.y) * pan_speed * delta
	global_position += motion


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
