extends CanvasLayer
class_name BuildMenu
## Einfache Bau-Leiste am unteren Bildschirmrand (Säule "Bauen").
##
## Erzeugt pro Gebäudetyp aus dem `BuildingRegistry` einen Umschalt-Button. Die
## Auswahl bestimmt das aktive Gebäude fürs Platzieren; der `BuildController`
## hängt sich an `building_selected`. Die Leiste hält selbst keinen Bau-Zustand
## außer der aktuellen Auswahl.
##
## Gebäude mit `BuildingData.unlock_level > GameManager.state_level` (HT-E15)
## erscheinen als deaktivierter Button mit „(Lvl N)"-Hinweis; ein Staatslevel-
## Aufstieg schaltet sie sofort frei.

## Feuert, wenn der Spieler einen anderen Gebäudetyp wählt.
signal building_selected(data: BuildingData)

# Meta-Schlüssel, unter denen BuildingData bzw. der Button am jeweils anderen hängen.
const _META_DATA: StringName = &"building_data"

@onready var _button_row: HBoxContainer = %ButtonRow

var _selected_data: BuildingData = null
var _button_group: ButtonGroup = ButtonGroup.new()

# Der GameState-Singleton (Autoload-Name "GameManager"), für das Staatslevel.
@onready var _game_state: GameState = get_node("/root/GameManager")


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

	# Ein Staatslevel-Aufstieg (HT-E15) schaltet gesperrte Gebäude frei.
	_game_state.state_level_changed.connect(_on_state_level_changed)
	_refresh_locks()

	# Erstes freigeschaltetes Gebäude vorauswählen, damit sofort gebaut werden kann.
	for button in _button_group.get_buttons():
		if not button.disabled:
			button.button_pressed = true
			_select(button.get_meta(_META_DATA))
			break


## Das aktuell gewählte Gebäude (oder `null`, solange keins geladen wurde).
func get_selected_data() -> BuildingData:
	return _selected_data


func _add_button(data: BuildingData) -> void:
	var button := Button.new()
	button.toggle_mode = true
	button.button_group = _button_group
	button.focus_mode = Control.FOCUS_NONE
	button.set_meta(_META_DATA, data)
	button.pressed.connect(_select.bind(data))
	_button_row.add_child(button)


## Aktualisiert Beschriftung und Sperre jedes Buttons am aktuellen Staatslevel.
func _refresh_locks() -> void:
	for button in _button_group.get_buttons():
		var data: BuildingData = button.get_meta(_META_DATA)
		var locked := data.unlock_level > _game_state.state_level
		button.disabled = locked
		button.text = "%s (Lvl %d)" % [data.display_name, data.unlock_level] if locked else data.display_name


func _on_state_level_changed(_value: int) -> void:
	_refresh_locks()


func _select(data: BuildingData) -> void:
	if data == _selected_data:
		return
	_selected_data = data
	building_selected.emit(data)
