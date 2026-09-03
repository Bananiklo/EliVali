extends CanvasLayer
class_name SkillTreeUI
## Provisorische Skill-Tree-Übersicht (HT-43, Säule "Progression").
##
## Zeigt alle Skills aus dem `SkillManager` mit Status (gesperrt / kaufbar /
## gekauft), Kosten und einem Kaufen-Button. Mit einer Taste ein-/ausblendbar
## (gleiches Muster wie `DebugOverlay`). Die Liste zeichnet sich nach jedem
## Kauf sowie bei jeder Geld-/Wissensänderung neu, damit ein Button in dem
## Moment aktiv wird, in dem die Ressourcen reichen.

## Taste zum Ein-/Ausblenden des Skill-Trees.
const TOGGLE_KEY := KEY_F4

const _STATUS_LABEL := {
	SkillLedger.Status.LOCKED: "Gesperrt",
	SkillLedger.Status.PURCHASABLE: "Kaufbar",
	SkillLedger.Status.PURCHASED: "Gekauft",
}

@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _skills: SkillLedger = get_node("/root/SkillManager")

var _vbox: VBoxContainer
# id (StringName) -> {"info": Label, "button": Button}
var _rows: Dictionary = {}


func _ready() -> void:
	# Anders als der Debug-Overlay (F3) ist der Skill-Tree ein reguläres
	# Gameplay-Feature und startet daher sichtbar; F4 blendet ihn bei Bedarf aus.
	visible = true
	_build_ui()

	_skills.skill_purchased.connect(_on_state_changed)
	_game_state.money_changed.connect(_on_state_changed)
	_game_state.knowledge_changed.connect(_on_state_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == TOGGLE_KEY:
			visible = not visible
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.position = Vector2(-380, 8)
	panel.custom_minimum_size = Vector2(360, 0)
	add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	panel.add_child(margin)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 6)
	margin.add_child(_vbox)

	var title := Label.new()
	title.text = "Skill-Tree (%s zum Ein-/Ausblenden)" % OS.get_keycode_string(TOGGLE_KEY)
	_vbox.add_child(title)

	for data in _skills.get_all():
		_add_row(data)


func _add_row(data: SkillData) -> void:
	var row := HBoxContainer.new()
	_vbox.add_child(row)

	var info := Label.new()
	info.custom_minimum_size = Vector2(280, 0)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD
	row.add_child(info)

	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_on_buy_pressed.bind(data.id))
	row.add_child(button)

	_rows[data.id] = {"info": info, "button": button}
	_update_row(data.id)


func _on_buy_pressed(id: StringName) -> void:
	_skills.purchase(id)


func _on_state_changed(_value: Variant) -> void:
	for id in _rows.keys():
		_update_row(id)


func _update_row(id: StringName) -> void:
	var data := _skills.get_data(id)
	var row: Dictionary = _rows.get(id, {})
	if data == null or row.is_empty():
		return

	var status: SkillLedger.Status = _skills.get_status(id)

	var info: Label = row["info"]
	info.text = "%s\n%s\nKosten: %.0f Wissen, %.0f Geld — %s" % [
		data.display_name,
		data.description,
		data.cost_knowledge,
		data.cost_money,
		_STATUS_LABEL[status],
	]

	var button: Button = row["button"]
	button.text = "Gekauft" if status == SkillLedger.Status.PURCHASED else "Kaufen"
	button.disabled = status != SkillLedger.Status.PURCHASABLE
