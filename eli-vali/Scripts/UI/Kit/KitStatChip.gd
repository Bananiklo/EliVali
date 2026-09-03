extends PanelContainer
class_name KitStatChip
## Kompakte Info-Kachel aus dem UI-Kit (HT-60, Epic HT-E18): ein Icon plus ein
## Wert.
##
## Baustein der Ressourcen-Anzeige im HUD (HT-62 ff.). Der Wert wird zur
## Laufzeit über `set_value()` aktualisiert; Icon und Startwert lassen sich im
## Inspector setzen.

## Monochromes Icon links neben dem Wert (`Assets/Icons/`, HT-61).
@export var icon_texture: Texture2D:
	set(value):
		icon_texture = value
		_sync()

## Angezeigter Wert. Reiner Anzeige-String – die Formatierung (z. B. "12.4k")
## übernimmt der Aufrufer.
@export var value_text: String = "0":
	set(value):
		value_text = value
		_sync()


func _ready() -> void:
	_sync()


## Aktualisiert den angezeigten Wert.
func set_value(text: String) -> void:
	value_text = text


## Spiegelt Icon und Wert auf die Kindknoten. No-op, solange die Kindknoten noch
## nicht existieren (z. B. während ein Setter beim Aufbau der Szene feuert) –
## `_ready()` holt die Synchronisation dann nach.
func _sync() -> void:
	var icon_rect := get_node_or_null(^"%Icon") as TextureRect
	var value_label := get_node_or_null(^"%Value") as Label
	if icon_rect == null or value_label == null:
		return
	icon_rect.texture = icon_texture
	value_label.text = value_text
