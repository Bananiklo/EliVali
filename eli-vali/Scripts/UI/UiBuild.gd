extends RefCounted
class_name UiBuild
## Bau-Helfer für code-gebautes UI (HT-E18).
##
## Dritte Säule der UI-Grundlagen neben `UiTokens` (Aussehen) und `UiFormat`
## (Text): hier stehen die immer gleichen Handgriffe, mit denen HUD, Bau-Leiste
## und Panels ihre Knoten erzeugen. Ohne diese Sammlung würde jede UI-Datei
## dieselben zehn Zeilen für „Icon links, Label rechts" wiederholen – und dabei
## über kurz oder lang von den Tokens abweichen.
##
## Alle Funktionen sind statisch und liefern frische, noch nicht eingehängte
## Knoten zurück. Reine Konstruktion, keine Spiellogik.

## Ordner des monochromen Icon-Satzes (HT-61).
const ICON_DIR: String = "res://Assets/Icons/"

const STAT_CHIP_SCENE: PackedScene = preload("res://Scenes/UI/Kit/StatChip.tscn")
const PRIMARY_BUTTON_SCENE: PackedScene = preload("res://Scenes/UI/Kit/PrimaryButton.tscn")
const SECONDARY_BUTTON_SCENE: PackedScene = preload("res://Scenes/UI/Kit/SecondaryButton.tscn")
const ICON_BUTTON_SCENE: PackedScene = preload("res://Scenes/UI/Kit/IconButton.tscn")
const DIVIDER_SCENE: PackedScene = preload("res://Scenes/UI/Kit/Divider.tscn")

## Schrittweite der Regler-Zeile (HT-177). 5 % sind fein genug zum Einstellen
## und grob genug, dass ein Daumen einen Wert wieder trifft.
const SLIDER_STEP: float = 0.05

## Feste Breite der Beschriftung einer Regler-Zeile, damit vier Regler
## untereinander eine Spalte bilden statt zu treppen.
const SLIDER_CAPTION_WIDTH: int = 120

## Feste Breite der Prozent-Anzeige – sonst wackelt der Schieber, sobald aus
## „5 %" ein „100 %" wird.
const SLIDER_VALUE_WIDTH: int = 52


## Icon-Textur aus dem Satz. Ein leerer Schlüssel liefert bewusst `null` (Platz
## für ein später gesetztes Icon), ein unbekannter zusätzlich eine Warnung – die
## UI bleibt in beiden Fällen ohne Icon benutzbar.
static func icon_texture(id: StringName) -> Texture2D:
	if id.is_empty():
		return null
	var path: String = ICON_DIR + String(id) + ".svg"
	if not ResourceLoader.exists(path):
		push_warning("UiBuild: Icon '%s' fehlt (%s)." % [id, path])
		return null
	return load(path) as Texture2D


## Icon als `TextureRect` in Token-Größe und -Farbe. Klick-transparent, weil
## Icons Beiwerk sind und nie selbst die Interaktion tragen.
static func icon(id: StringName, size: int = 20, color: Color = UiTokens.COLOR_TEXT) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = icon_texture(id)
	rect.custom_minimum_size = Vector2(size, size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.modulate = color
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Label mit optionaler Theme-Variation (`&"MutedLabel"`, `&"TitleLabel"`,
## `&"ValueLabel"`, `&"AccentLabel"`).
static func label(text: String, variation: StringName = &"") -> Label:
	var node := Label.new()
	node.text = text
	if not variation.is_empty():
		node.theme_type_variation = variation
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Mehrzeiliger, umbrechender Fließtext mit fester Maximalbreite.
static func wrapped_label(text: String, max_width: int, variation: StringName = &"MutedLabel") -> Label:
	var node := label(text, variation)
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.custom_minimum_size = Vector2(max_width, 0)
	return node


## Waagerechte Reihe mit Token-Abstand.
static func hbox(separation: int = UiTokens.SPACE_SM) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## Senkrechte Spalte mit Token-Abstand.
static func vbox(separation: int = UiTokens.SPACE_SM) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return box


## Dehnbarer Platzhalter, der zwei Gruppen auseinanderdrückt – waagerecht in
## einer Reihe, mit `vertical = true` senkrecht in einer Spalte (z. B. um Buttons
## unterschiedlich hoher Karten auf eine Linie zu bringen).
static func spacer(vertical: bool = false) -> Control:
	var node := Control.new()
	if vertical:
		node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	else:
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Info-Kachel aus dem Kit (Icon + Wert).
static func chip(icon_id: StringName, value: String, prominent: bool = false) -> KitStatChip:
	var node: KitStatChip = STAT_CHIP_SCENE.instantiate()
	node.icon_texture = icon_texture(icon_id)
	node.value_text = value
	node.prominent = prominent
	return node


## Primäre Aktion eines Screens (gefüllte Akzentfläche). Höchstens eine je
## sichtbarem Bereich.
static func primary_button(text: String, icon_id: StringName = &"") -> Button:
	return _button(PRIMARY_BUTTON_SCENE, text, icon_id)


## Zurückgenommene Nebenaktion (nur Umriss).
static func secondary_button(text: String, icon_id: StringName = &"") -> Button:
	return _button(SECONDARY_BUTTON_SCENE, text, icon_id)


## Zerstörende Bestätigung (Negativ-Fläche). Nur als zweiter Schritt.
static func danger_button(text: String, icon_id: StringName = &"") -> Button:
	var node := _button(SECONDARY_BUTTON_SCENE, text, icon_id)
	node.theme_type_variation = &"DangerButton"
	return node


## Einstieg in eine zerstörende Aktion: rote Schrift auf ruhiger Fläche. Der
## erste Schritt darf warnen, aber noch nicht dominieren – die volle rote Fläche
## (`danger_button`) gehört an die Bestätigung.
static func danger_text_button(text: String, icon_id: StringName = &"") -> Button:
	var node := _button(SECONDARY_BUTTON_SCENE, text, icon_id)
	node.theme_type_variation = &"DangerTextButton"
	return node


## Quadratischer Icon-Button in Touch-Größe.
static func icon_button(icon_id: StringName) -> KitIconButton:
	var node: KitIconButton = ICON_BUTTON_SCENE.instantiate()
	node.icon_texture = icon_texture(icon_id)
	return node


## Feine Trennlinie aus dem Kit.
static func divider() -> HSeparator:
	return DIVIDER_SCENE.instantiate()


## Bildschirmfüllender, klick-transparenter Wurzel-Knoten einer CanvasLayer-UI.
## Klicks fallen dadurch bis zum BuildController durch; nur die eigentlichen
## Flächen (Panels, Buttons) fangen sie ab.
static func overlay_root() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return root


## Bildschirmfüllender `MarginContainer` mit einheitlichem Sicherheitsabstand zum
## Bildschirmrand – auf dessen sicherer Seite, siehe `SafeAreaContainer` (HT-84).
static func screen_margin(margin: int = UiTokens.SPACE_LG) -> MarginContainer:
	var node := SafeAreaContainer.new()
	node.set_anchors_preset(Control.PRESET_FULL_RECT)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.base_margin = margin
	return node


## Panel in einer der Theme-Varianten (`&"HudPanel"`, `&"SheetPanel"`,
## `&"CardPanel"`).
static func panel(variation: StringName) -> PanelContainer:
	var node := PanelContainer.new()
	node.theme_type_variation = variation
	return node


## Zeile „Icon + Beschriftung … Wert" für Stat-Listen in den Panels. Das
## Wert-Label heißt `Value` und ist über `stat_row_value()` wieder erreichbar.
static func stat_row(icon_id: StringName, caption: String, value: String, value_color: Color = UiTokens.COLOR_TEXT) -> HBoxContainer:
	var row := hbox(UiTokens.SPACE_SM)
	row.add_child(icon(icon_id, 18, UiTokens.COLOR_TEXT_MUTED))
	row.add_child(label(caption, &"MutedLabel"))
	row.add_child(spacer())
	var value_label := label(value)
	value_label.name = "Value"
	value_label.add_theme_color_override("font_color", value_color)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value_label)
	return row


## Das Wert-Label einer mit `stat_row()` gebauten Zeile – für Zeilen, deren Wert
## sich später ändert.
static func stat_row_value(row: Control) -> Label:
	return row.get_node_or_null(^"Value") as Label


## Regler-Zeile „Beschriftung – Schieber – Wert" für einen Anteil 0..1
## (Lautstärke, HT-177).
##
## Warum eine eigene Zeile und kein nackter `HSlider`? Weil ein Schieber ohne
## Zahl auf dem Handy nicht ablesbar ist: der Daumen verdeckt genau die Stelle,
## an der der Griff steht. Das Prozent-Label rechts ist deshalb Teil des
## Bedienelements, nicht Zierde – es heißt `Value` wie in [method stat_row] und
## zieht bei jeder Bewegung sofort nach.
##
## `on_changed` bekommt den neuen Wert (`float`) und schreibt ihn üblicherweise
## nach `Settings`; die Zeile selbst kennt weder Einstellungen noch Mischer.
static func slider_row(caption: String, value: float, on_changed: Callable) -> HBoxContainer:
	var row := hbox(UiTokens.SPACE_MD)
	# Die Zeile trägt ein Bedienelement, muss Eingaben also durchlassen – die
	# Voreinstellung von `hbox()` ist `IGNORE`, weil Reihen sonst nur tragen.
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)

	var caption_label := label(caption, &"MutedLabel")
	caption_label.custom_minimum_size = Vector2(SLIDER_CAPTION_WIDTH, 0)
	row.add_child(caption_label)

	var value_label := label(UiFormat.percent(value))
	value_label.name = "Value"
	value_label.custom_minimum_size = Vector2(SLIDER_VALUE_WIDTH, 0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = SLIDER_STEP
	slider.value = clampf(value, 0.0, 1.0)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	# Wie bei den `CheckButton`s: kein Fokusrahmen. Bedient wird mit dem Finger,
	# und ein hängengebliebener Fokus fängt sonst die nächste Pfeiltaste ab.
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(new_value: float) -> void:
		value_label.text = UiFormat.percent(new_value)
		on_changed.call(new_value)
	)
	row.add_child(slider)
	row.add_child(value_label)

	return row


## Ein "primärer Druck" auf eine Fläche: Linksklick **oder** Finger-Tipp. Seit
## HT-83 ist die Maus-Emulation aus Touch projektweit aus, darum reicht ein
## reiner `InputEventMouseButton`-Test in `_gui_input`/Backdrop-Handlern nicht
## mehr. `pressed`-Flanke, kein Loslassen.
static func is_primary_press(event: InputEvent) -> bool:
	var click := event as InputEventMouseButton
	if click != null:
		return click.pressed and click.button_index == MOUSE_BUTTON_LEFT
	var touch := event as InputEventScreenTouch
	return touch != null and touch.pressed


static func _button(scene: PackedScene, text: String, icon_id: StringName) -> Button:
	var node: Button = scene.instantiate()
	node.text = text
	if not icon_id.is_empty():
		node.icon = icon_texture(icon_id)
		node.add_theme_constant_override("h_separation", UiTokens.SPACE_SM)
	return node
