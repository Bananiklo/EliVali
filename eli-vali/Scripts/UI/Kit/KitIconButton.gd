extends Button
class_name KitIconButton
## Icon-Button aus dem UI-Kit (HT-60, Epic HT-E18).
##
## Zeigt ausschließlich ein monochromes Icon (`Assets/Icons/`, HT-61), das über
## die Theme-Icon-Farbe eingefärbt wird. Quadratisch und fingertauglich (Größe
## und `theme_type_variation` kommen aus `IconButton.tscn`).

## Das anzuzeigende Icon. Wird auf die eingebaute `icon`-Property gespiegelt,
## damit die Komponente sowohl im Inspector als auch aus Code gesetzt werden
## kann.
@export var icon_texture: Texture2D:
	set(value):
		icon_texture = value
		icon = value


func _ready() -> void:
	icon = icon_texture
