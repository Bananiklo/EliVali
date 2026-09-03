extends Control
## Demo-/Prüfscreen des UI-Kits (HT-60, Epic HT-E18).
##
## Zeigt jede Kit-Komponente einmal auf dunklem Grund, damit sich der Look als
## Ganzes beurteilen lässt. In Godot per F6 auf `KitDemo.tscn` starten – kein
## Teil des Spiels, nur Referenz.

const PANEL: PackedScene = preload("res://Scenes/UI/Kit/Panel.tscn")
const PRIMARY_BUTTON: PackedScene = preload("res://Scenes/UI/Kit/PrimaryButton.tscn")
const SECONDARY_BUTTON: PackedScene = preload("res://Scenes/UI/Kit/SecondaryButton.tscn")
const ICON_BUTTON: PackedScene = preload("res://Scenes/UI/Kit/IconButton.tscn")
const STAT_CHIP: PackedScene = preload("res://Scenes/UI/Kit/StatChip.tscn")
const DIVIDER: PackedScene = preload("res://Scenes/UI/Kit/Divider.tscn")

const _ICON_DIR: String = "res://Assets/Icons/"
const _ALL_ICONS: Array[String] = [
	"money", "population", "knowledge", "happiness", "state_capacity",
	"state_level", "jobs", "upgrade", "demolish", "lock", "menu", "close",
	"check", "tax", "skills", "chevron_up", "chevron_down",
	"house", "office", "factory", "hospital", "school", "town_hall",
]

## Breite, ab der die Icon-Reihe umbricht (der Satz passt nicht mehr in eine Zeile).
const _ICON_ROW_WIDTH: int = 560


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var background := ColorRect.new()
	background.color = UiTokens.COLOR_BG
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PANEL.instantiate()
	center.add_child(panel)
	var content: VBoxContainer = panel.get_node("%Content")

	var title := Label.new()
	title.theme_type_variation = &"TitleLabel"
	title.text = "UI-Kit"
	content.add_child(title)

	content.add_child(_chip_row())
	content.add_child(DIVIDER.instantiate())
	content.add_child(_button_row())
	content.add_child(DIVIDER.instantiate())
	content.add_child(_icon_button_row())


func _chip_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTokens.SPACE_SM)
	for entry in [["money", "1.2k"], ["population", "348"], ["knowledge", "76"]]:
		var chip: KitStatChip = STAT_CHIP.instantiate()
		chip.icon_texture = _icon(entry[0])
		chip.value_text = entry[1]
		row.add_child(chip)
	return row


func _button_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UiTokens.SPACE_SM)

	var primary: Button = PRIMARY_BUTTON.instantiate()
	primary.text = "Ausbauen"
	row.add_child(primary)

	var secondary: Button = SECONDARY_BUTTON.instantiate()
	secondary.text = "Abbrechen"
	row.add_child(secondary)

	var disabled: Button = PRIMARY_BUTTON.instantiate()
	disabled.text = "Gesperrt"
	disabled.disabled = true
	row.add_child(disabled)

	return row


func _icon_button_row() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.custom_minimum_size = Vector2(_ICON_ROW_WIDTH, 0)
	row.add_theme_constant_override("h_separation", UiTokens.SPACE_SM)
	row.add_theme_constant_override("v_separation", UiTokens.SPACE_SM)
	for id in _ALL_ICONS:
		var button: KitIconButton = ICON_BUTTON.instantiate()
		button.icon_texture = _icon(id)
		row.add_child(button)
	return row


func _icon(id: String) -> Texture2D:
	return load(_ICON_DIR + id + ".svg") as Texture2D
