extends Node3D
class_name MenuBackdrop
## Der Staat als Hintergrund des Startbildschirms (HT-172, Epic HT-E43).
##
## Ein Startbildschirm mit Standbild wäre ein Ladebalken mit Knöpfen. Hier steht
## stattdessen die Spielwelt selbst dahinter und dreht sich langsam – dieselbe
## Plattform, dieselbe Beleuchtung, nur ohne Spiel.
##
## Bewusst **nicht** die `World.tscn`: die brächte `BuildController` und
## `GameUi` mit und würde damit den Spielstand laden, das Rathaus setzen und die
## Simulation anwerfen, bevor der Spieler „Weiterspielen" überhaupt gewählt hat.
## Dieser Hintergrund ist reine Optik und rührt keinen Zustand an.
##
## Die Drehung ist eine Bewegung ohne Zweck – genau die Sorte, die
## „Reduzierte Bewegung" (HT-153) abschaltet. Dann steht das Bild still.

## Umdrehungen pro Minute, in Grad je Sekunde. Bewusst langsam: die Bewegung
## soll man bemerken, wenn man hinschaut, und nicht, wenn man liest.
@export var degrees_per_second: float = 2.5

## Startwinkel, damit der Blick nicht bei jedem Öffnen aus derselben Ecke kommt
## wirkt – ein fester Wert, aber ein schöner.
@export var start_degrees: float = 25.0

@onready var _pivot: Node3D = $CameraPivot


func _ready() -> void:
	_pivot.rotation_degrees.y = start_degrees


func _process(delta: float) -> void:
	if _reduce_motion():
		return
	_pivot.rotation_degrees.y = fmod(
		_pivot.rotation_degrees.y + degrees_per_second * delta, 360.0
	)


func _reduce_motion() -> bool:
	var settings := get_node_or_null("/root/Settings") as SettingsStore
	return settings != null and settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)
