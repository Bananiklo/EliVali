extends CanvasLayer
class_name BuildMenu
## Einfache Bau-Leiste am unteren Bildschirmrand (Säule "Bauen").
##
## Erzeugt pro Gebäudetyp aus dem `BuildingRegistry` einen Umschalt-Button. Die
## Auswahl bestimmt das aktive Gebäude fürs Platzieren; der `BuildController`
## hängt sich an `building_selected`. Die Leiste hält selbst keinen Bau-Zustand
## außer der aktuellen Auswahl.

## Feuert, wenn der Spieler einen anderen Gebäudetyp wählt.
signal building_selected(data: BuildingData)

# Meta-Schlüssel, unter dem die BuildingData am Button hängt.
const _META_DATA: StringName = &"building_data"

@onready var _button_row: HBoxContainer = %ButtonRow

var _selected_data: BuildingData = null
var _button_group: ButtonGroup = ButtonGroup.new()


func _ready() -> void:
	var registry := get_node_or_null("/root/BuildingRegistry") as BuildingCatalog
	if registry == null:
		push_warning("BuildMenu: Autoload 'BuildingRegistry' fehlt – keine Buttons.")
		return

	for data in registry.get_all():
		# Einzigartige Startgebäude (Rathaus, HT-E17) stehen schon und tauchen
		# nicht als baubarer Typ auf.
		if data.player_buildable:
			_add_button(data)

	# Erstes Gebäude vorauswählen, damit sofort gebaut werden kann.
	var buttons := _button_group.get_buttons()
	if not buttons.is_empty():
		buttons[0].button_pressed = true
		_select(buttons[0].get_meta(_META_DATA))


## Das aktuell gewählte Gebäude (oder `null`, solange keins geladen wurde).
func get_selected_data() -> BuildingData:
	return _selected_data


func _add_button(data: BuildingData) -> void:
	var button := Button.new()
	button.text = data.display_name
	button.toggle_mode = true
	button.button_group = _button_group
	button.focus_mode = Control.FOCUS_NONE
	button.set_meta(_META_DATA, data)
	button.pressed.connect(_select.bind(data))
	_button_row.add_child(button)


func _select(data: BuildingData) -> void:
	if data == _selected_data:
		return
	_selected_data = data
	building_selected.emit(data)
