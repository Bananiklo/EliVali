extends Button
class_name BuildCard
## Gebäude-Karte in der Bau-Leiste (HT-64, Epic HT-E18).
##
## Ersetzt den früheren Text-Button: Icon, Name und Baukosten auf einer Kachel in
## Touch-Größe. Die Karte ist ein Umschalt-Button – der gedrückte Zustand ist die
## aktive Auswahl und wird über die Theme-Variation `BuildCard` mit einem
## Akzent-Rahmen hervorgehoben.
##
## Zwei Zustände über die reine Auswahl hinaus:
##  - **gesperrt** (`unlock_level > state_level`): Schloss statt Kosten, Text
##    „Ab Staatslevel N", nicht wählbar.
##  - **zu teuer**: die Kosten stehen in der Negativ-Farbe. Die Karte bleibt
##    wählbar – der Spieler darf ein Gebäude ansehen und dafür sparen.
##
## Die Karte kennt nur ihre `BuildingData`; ob sie gesperrt oder bezahlbar ist,
## entscheidet die `BuildMenu`.

## Kantenmaße der Kachel. Breiter als hoch wäre für die Beschriftung besser,
## aber schmale Karten bringen mehr Gebäude gleichzeitig auf den Schirm.
const CARD_SIZE: Vector2 = Vector2(104, 104)

## Größe des Gebäude-Icons und der kleinen Fuß-Icons (Münze, Schloss).
const ICON_SIZE: int = 32
const FOOT_ICON_SIZE: int = 14

var _data: BuildingData = null

var _icon_rect: TextureRect
var _name_label: Label
var _foot_icon: TextureRect
var _foot_label: Label


func _ready() -> void:
	_build_ui()


## Bestückt die Karte mit einem Gebäudetyp. Darf vor oder nach dem Einhängen in
## den Baum aufgerufen werden.
func setup(data: BuildingData) -> void:
	_data = data
	_build_ui()

	_icon_rect.texture = data.icon
	_name_label.text = data.display_name
	tooltip_text = data.display_name
	set_locked(false)


## Der dargestellte Gebäudetyp (`null`, solange `setup` nicht lief).
func get_data() -> BuildingData:
	return _data


## Sperrt die Karte, solange das Staatslevel nicht reicht (HT-E15): Schloss statt
## Kosten und kein Zugriff.
func set_locked(locked: bool) -> void:
	if _data == null:
		return

	disabled = locked
	_icon_rect.modulate = UiTokens.COLOR_TEXT_MUTED if locked else UiTokens.COLOR_TEXT
	_name_label.add_theme_color_override(
		"font_color", UiTokens.COLOR_TEXT_MUTED if locked else UiTokens.COLOR_TEXT
	)

	if locked:
		_foot_icon.texture = UiBuild.icon_texture(&"lock")
		_foot_label.text = "Ab Level %d" % _data.unlock_level
		_set_foot_color(UiTokens.COLOR_TEXT_MUTED)
		tooltip_text = "%s – ab Staatslevel %d" % [_data.display_name, _data.unlock_level]
	else:
		_foot_icon.texture = UiBuild.icon_texture(&"money")
		_foot_label.text = UiFormat.compact_number(_data.get_cost())
		_set_foot_color(UiTokens.COLOR_TEXT_MUTED)
		tooltip_text = _data.display_name


## Färbt die Kosten je nach Kassenlage. Nur wirksam, solange die Karte nicht
## gesperrt ist (dort steht statt der Kosten das Schloss).
func set_affordable(affordable: bool) -> void:
	if _data == null or disabled:
		return
	_set_foot_color(UiTokens.COLOR_TEXT_MUTED if affordable else UiTokens.COLOR_NEGATIVE)


func _set_foot_color(color: Color) -> void:
	_foot_icon.modulate = color
	_foot_label.add_theme_color_override("font_color", color)


## Baut die Kachel-Innerei einmalig auf. Ein `Button` ist kein Container, also
## wird der Inhalt über einen bildschirmfüllenden `MarginContainer` eingepasst;
## alle Kinder sind klick-transparent, damit der Button selbst den Tipp bekommt.
func _build_ui() -> void:
	if _name_label != null:
		return

	custom_minimum_size = CARD_SIZE
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	theme_type_variation = &"BuildCard"
	clip_text = true

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTokens.SPACE_SM)
	add_child(margin)

	var column := UiBuild.vbox(UiTokens.SPACE_XS)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(column)

	_icon_rect = UiBuild.icon(&"", ICON_SIZE)
	_icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_icon_rect)

	_name_label = UiBuild.label("", &"MutedLabel")
	_name_label.add_theme_font_size_override("font_size", UiTokens.FONT_SM)
	_name_label.add_theme_color_override("font_color", UiTokens.COLOR_TEXT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.clip_text = true
	column.add_child(_name_label)

	var foot := UiBuild.hbox(UiTokens.SPACE_XS)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(foot)

	_foot_icon = UiBuild.icon(&"money", FOOT_ICON_SIZE, UiTokens.COLOR_TEXT_MUTED)
	foot.add_child(_foot_icon)

	_foot_label = UiBuild.label("", &"MutedLabel")
	foot.add_child(_foot_label)
