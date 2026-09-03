extends CanvasLayer
class_name PlacementBar
## Platzier-Overlay beim Bauen (HT-65, Epic HT-E18).
##
## Sobald in der Bau-Leiste eine Karte gewählt ist, tritt diese Leiste an ihre
## Stelle und führt durch den Bau: sie zeigt das aktive Gebäude mit Kosten und
## Kapazitätsbedarf, sagt in einer Zeile, was gerade fehlt, und bietet
## „Abbrechen" und „Bauen".
##
## Der ausdrückliche Bestätigen-Schritt ist für Touch gedacht: ohne Maus gibt es
## kein Hover, also wählt der erste Tipp die Zelle und der zweite baut. Auf dem
## Desktop bleibt das Verhalten identisch, nur mit zusätzlichem Hover-Highlight.
##
## Die Leiste enthält keine Bau-Regeln – welcher Zustand gerade gilt, entscheidet
## der `BuildController` und schickt ihn als Schlüssel herüber.

## Der Spieler bestätigt den Bau an der markierten Zelle.
signal confirmed()

## Der Spieler verlässt den Platzier-Modus.
signal cancelled()

## CanvasLayer-Ebene: über HUD und Bau-Leiste (10), unter Modals (20).
const LAYER: int = 11

## Mindestbreite der Leiste, damit Name, Kosten und Aktionen nebeneinander Platz
## haben.
const MIN_WIDTH: int = 460

var _data: BuildingData = null

var _icon: TextureRect
var _name_label: Label
var _cost_chip: KitStatChip
var _capacity_chip: KitStatChip
var _hint_label: Label
var _confirm_button: Button


func _ready() -> void:
	layer = LAYER
	visible = false
	_build_ui()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := UiBuild.overlay_root()
	add_child(root)

	var margin := UiBuild.screen_margin(UiTokens.SPACE_MD)
	root.add_child(margin)

	var column := UiBuild.vbox()
	column.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(column)

	var panel := UiBuild.panel(&"SheetPanel")
	panel.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(panel)

	var content := UiBuild.vbox(UiTokens.SPACE_MD)
	panel.add_child(content)

	content.add_child(_build_header())

	_hint_label = UiBuild.label("", &"MutedLabel")
	_hint_label.name = "Hint"
	content.add_child(_hint_label)

	content.add_child(_build_actions())


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)

	_icon = UiBuild.icon(&"", 28)
	head.add_child(_icon)

	var texts := UiBuild.vbox(UiTokens.SPACE_XS)
	head.add_child(texts)

	_name_label = UiBuild.label("", &"TitleLabel")
	texts.add_child(_name_label)

	var chips := UiBuild.hbox(UiTokens.SPACE_SM)
	texts.add_child(chips)

	_cost_chip = UiBuild.chip(&"money", "0")
	_capacity_chip = UiBuild.chip(&"state_capacity", "0")
	_cost_chip.tooltip_text = "Baukosten"
	_capacity_chip.tooltip_text = "Verbrauch an Staatskapazität"
	chips.add_child(_cost_chip)
	chips.add_child(_capacity_chip)

	return head


func _build_actions() -> HBoxContainer:
	var actions := UiBuild.hbox(UiTokens.SPACE_MD)

	var cancel := UiBuild.secondary_button("Abbrechen", &"close")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func() -> void: cancelled.emit())
	actions.add_child(cancel)

	_confirm_button = UiBuild.primary_button("Bauen", &"check")
	_confirm_button.name = "ConfirmButton"
	_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_button.pressed.connect(func() -> void: confirmed.emit())
	actions.add_child(_confirm_button)

	return actions


# --- Anzeige ---------------------------------------------------------------

## Öffnet die Leiste für einen Gebäudetyp.
func show_for(data: BuildingData) -> void:
	_data = data
	if data == null:
		close()
		return

	_icon.texture = data.icon
	_name_label.text = data.display_name
	_cost_chip.set_value(UiFormat.compact_number(data.get_cost()))
	_capacity_chip.set_value(str(data.get_state_capacity_cost()))
	_capacity_chip.visible = data.get_state_capacity_cost() > 0
	set_status(BuildController.PLACEMENT_NO_TARGET)
	visible = true


## Schließt die Leiste.
func close() -> void:
	visible = false
	_data = null


## Der gerade angezeigte Gebäudetyp (`null`, wenn die Leiste zu ist).
func get_data() -> BuildingData:
	return _data


## Übernimmt den Platzier-Zustand des `BuildController`: die Hinweiszeile sagt,
## was fehlt, und „Bauen" ist nur im Zustand `ok` klickbar. Der Spieler soll den
## Fehlschlag sehen, bevor er tippt – Toasts bleiben für das, was er trotzdem
## versucht.
func set_status(status: StringName) -> void:
	_confirm_button.disabled = status != BuildController.PLACEMENT_OK
	_hint_label.text = _status_text(status)
	_hint_label.add_theme_color_override("font_color", _status_color(status))


func _status_text(status: StringName) -> String:
	match status:
		BuildController.PLACEMENT_OK:
			return "Feld gewählt – bereit zum Bauen."
		BuildController.PLACEMENT_OCCUPIED:
			return "Dieses Feld ist schon belegt."
		BuildController.PLACEMENT_LOCKED:
			var level: int = _data.unlock_level if _data != null else 0
			return "Erst ab Staatslevel %d verfügbar." % level
		BuildController.PLACEMENT_NO_MONEY:
			return "Nicht genug Geld."
		BuildController.PLACEMENT_NO_CAPACITY:
			return "Nicht genug Staatskapazität – Rathaus ausbauen."
		_:
			return "Freies Feld antippen."


func _status_color(status: StringName) -> Color:
	if status == BuildController.PLACEMENT_OK or status == BuildController.PLACEMENT_NO_TARGET:
		return UiTokens.COLOR_TEXT_MUTED
	return UiTokens.COLOR_WARNING
