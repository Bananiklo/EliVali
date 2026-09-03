extends PanelContainer
class_name KitStatChip
## Kompakte Info-Kachel aus dem UI-Kit (HT-60, Epic HT-E18): ein Icon plus ein
## Wert.
##
## Baustein der Ressourcen-Anzeige im HUD (HT-62) und der Kosten-Anzeigen in den
## Panels. Der Wert wird zur Laufzeit über `set_value()` aktualisiert; Icon,
## Startwert und Gewichtung lassen sich im Inspector setzen.
##
## Zwei Gewichtungen (HT-62): `prominent = false` ist die kompakte Sekundär-Info
## (kleine, gedämpfte Schrift), `prominent = true` die Kernressource, die den
## Blick führen soll (große Schrift, volle Textfarbe).

## Icon-Kantenlänge in der kompakten bzw. der prominenten Variante.
const ICON_SIZE_COMPACT: int = 20
const ICON_SIZE_PROMINENT: int = 26

## Monochromes Icon links neben dem Wert (`Assets/Icons/`, HT-61).
@export var icon_texture: Texture2D:
	set(value):
		icon_texture = value
		_sync()

## Angezeigter Wert. Reiner Anzeige-String – die Formatierung (z. B. "12.4k")
## übernimmt der Aufrufer (`UiFormat`).
@export var value_text: String = "0":
	set(value):
		value_text = value
		_sync()

## Kernressource statt Sekundär-Info: größere Schrift, volle Textfarbe.
@export var prominent: bool = false:
	set(value):
		prominent = value
		_sync()

# Farbe des Wertes. `null` (= Standard) folgt der Gewichtung, ein gesetzter Wert
# überschreibt sie (Warnung, Fehler, Akzent).
var _value_color: Color = Color(0, 0, 0, 0)
var _has_value_color: bool = false


func _ready() -> void:
	_sync()


## Aktualisiert den angezeigten Wert.
func set_value(text: String) -> void:
	value_text = text


## Färbt den Wert abweichend ein – für Zustandsaussagen (Kapazität fast voll,
## Zufriedenheit im Stagnationsbereich). Ohne Aufruf folgt die Farbe der
## Gewichtung.
func set_value_color(color: Color) -> void:
	_value_color = color
	_has_value_color = true
	_sync()


## Nimmt eine zuvor gesetzte Sonderfarbe zurück.
func clear_value_color() -> void:
	_has_value_color = false
	_sync()


## Spiegelt Icon, Wert und Gewichtung auf die Kindknoten. No-op, solange die
## Kindknoten noch nicht existieren (z. B. während ein Setter beim Aufbau der
## Szene feuert) – `_ready()` holt die Synchronisation dann nach.
func _sync() -> void:
	var icon_rect := get_node_or_null(^"%Icon") as TextureRect
	var value_label := get_node_or_null(^"%Value") as Label
	if icon_rect == null or value_label == null:
		return

	icon_rect.texture = icon_texture
	value_label.text = value_text

	var icon_size: int = ICON_SIZE_PROMINENT if prominent else ICON_SIZE_COMPACT
	icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)

	var base_color: Color = UiTokens.COLOR_TEXT if prominent else UiTokens.COLOR_TEXT_MUTED
	icon_rect.modulate = base_color
	value_label.add_theme_font_size_override(
		"font_size", UiTokens.FONT_LG if prominent else UiTokens.FONT_SM
	)
	value_label.add_theme_color_override(
		"font_color", _value_color if _has_value_color else base_color
	)
