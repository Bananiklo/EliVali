extends PanelContainer
class_name SkillCard
## Karte eines Skills im Skill-Tree (HT-70, Epic HT-E18).
##
## Zeigt einen Skill vollständig: Name, Beschreibung, Wirkung, Voraussetzungen,
## Kosten und den Kaufen-Button. Die vier Zustände sind auf einen Blick
## unterscheidbar:
##  - **gekauft**: Haken, Akzent-Rahmen, Button aus.
##  - **gesperrt**: Schloss und die fehlende Voraussetzung im Klartext.
##  - **zu teuer**: die Kosten, die gerade nicht reichen, stehen rot.
##  - **kaufbar**: Button aktiv – die einzige Karte mit einer offenen Aktion.
##
## Die Karte fragt ihren Zustand beim `SkillManager` ab und meldet nur den
## Kaufwunsch zurück; gekauft wird im Manager.

## Der Spieler will diesen Skill kaufen.
signal buy_pressed(id: StringName)

## Feste Kartenbreite – der Fließ-Container setzt daraus so viele Spalten, wie
## auf den Bildschirm passen.
const CARD_WIDTH: int = 320

## Innenbreite für den umbrechenden Beschreibungstext.
const TEXT_WIDTH: int = 272

## Kantenlänge des Status-Icons (Haken / Schloss).
const STATUS_ICON_SIZE: int = 20

var _data: SkillData = null
var _skills: SkillLedger = null
var _progression: ProgressionCore = null
var _economy: EconomyLedger = null

var _name_label: Label
var _status_icon: TextureRect
var _description_label: Label
var _effect_label: Label
var _requires_label: Label
var _knowledge_chip: KitStatChip
var _money_chip: KitStatChip
var _buy_button: Button


## Bestückt die Karte. `skills` bleibt als Quelle für Status und
## Voraussetzungs-Namen gespeichert.
func setup(data: SkillData, skills: SkillLedger) -> void:
	_data = data
	_skills = skills
	_progression = get_node_or_null("/root/ProgressionManager") as ProgressionCore
	_economy = get_node_or_null("/root/EconomyManager") as EconomyLedger

	_build_ui()

	_name_label.text = data.display_name
	_description_label.text = data.description
	_effect_label.text = UiFormat.skill_effect(data.effect_type, data.effect_value)
	_effect_label.visible = not _effect_label.text.is_empty()
	_knowledge_chip.set_value(UiFormat.compact_number(data.cost_knowledge))
	_knowledge_chip.visible = data.cost_knowledge > 0.0
	_money_chip.set_value(UiFormat.compact_number(data.cost_money))
	_money_chip.visible = data.cost_money > 0.0

	refresh()


## Der dargestellte Skill (`null`, solange `setup` nicht lief).
func get_data() -> SkillData:
	return _data


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	if _name_label != null:
		return

	theme_type_variation = &"CardPanel"
	custom_minimum_size = Vector2(CARD_WIDTH, 0)

	var content := UiBuild.vbox(UiTokens.SPACE_SM)
	add_child(content)

	var head := UiBuild.hbox(UiTokens.SPACE_SM)
	content.add_child(head)

	_name_label = UiBuild.label("")
	head.add_child(_name_label)
	head.add_child(UiBuild.spacer())

	_status_icon = UiBuild.icon(&"", STATUS_ICON_SIZE, UiTokens.COLOR_TEXT_MUTED)
	head.add_child(_status_icon)

	_description_label = UiBuild.wrapped_label("", TEXT_WIDTH)
	content.add_child(_description_label)

	_effect_label = UiBuild.label("", &"AccentLabel")
	content.add_child(_effect_label)

	_requires_label = UiBuild.wrapped_label("", TEXT_WIDTH)
	content.add_child(_requires_label)

	var costs := UiBuild.hbox(UiTokens.SPACE_SM)
	content.add_child(costs)

	_knowledge_chip = UiBuild.chip(&"knowledge", "0")
	_knowledge_chip.tooltip_text = "Kosten in Wissen"
	_money_chip = UiBuild.chip(&"money", "0")
	_money_chip.tooltip_text = "Kosten in Geld"
	costs.add_child(_knowledge_chip)
	costs.add_child(_money_chip)

	# Drückt den Button ans untere Ende: die Karten einer Reihe sind gleich hoch,
	# ihre Texte aber unterschiedlich lang – so stehen die Aktionen auf einer Linie.
	content.add_child(UiBuild.spacer(true))

	_buy_button = UiBuild.primary_button("Kaufen")
	_buy_button.name = "BuyButton"
	_buy_button.pressed.connect(_on_buy_pressed)
	content.add_child(_buy_button)


func _on_buy_pressed() -> void:
	if _data != null:
		buy_pressed.emit(_data.id)


# --- Zustand ---------------------------------------------------------------

## Liest Status, Voraussetzungen und Kassenlage neu und stellt die Karte darauf
## ein. Wird nach jedem Kauf und bei jeder Geld-/Wissensänderung gerufen.
func refresh() -> void:
	if _data == null or _skills == null:
		return

	var purchased: bool = _skills.is_purchased(_data.id)
	var requirements_met: bool = _skills.requirements_met(_data.id)

	_refresh_requires(requirements_met, purchased)
	_refresh_costs(purchased)

	if purchased:
		_apply_state(&"check", UiTokens.COLOR_ACCENT, "Gekauft", true)
		_set_accent_border(true)
		return

	_set_accent_border(false)

	if not requirements_met:
		_apply_state(&"lock", UiTokens.COLOR_TEXT_MUTED, "Gesperrt", true)
		return

	_apply_state(&"", UiTokens.COLOR_TEXT_MUTED, "Kaufen", not _skills.can_purchase(_data.id))


func _apply_state(icon_id: StringName, icon_color: Color, button_text: String, disabled: bool) -> void:
	_status_icon.texture = UiBuild.icon_texture(icon_id)
	_status_icon.modulate = icon_color
	_buy_button.text = button_text
	_buy_button.disabled = disabled


## „Benötigt: …" – nur solange die Voraussetzung wirklich fehlt.
func _refresh_requires(requirements_met: bool, purchased: bool) -> void:
	if requirements_met or purchased or _data.requires.is_empty():
		_requires_label.visible = false
		return

	var names: PackedStringArray = PackedStringArray()
	for required_id in _data.requires:
		var required := _skills.get_data(required_id)
		names.append(required.display_name if required != null else String(required_id))

	_requires_label.text = "Benötigt: %s" % ", ".join(names)
	_requires_label.add_theme_color_override("font_color", UiTokens.COLOR_WARNING)
	_requires_label.visible = true


## Kosten, die gerade nicht gedeckt sind, stehen in der Negativ-Farbe – so sieht
## der Spieler, woran es hängt, ohne den Button anzutippen.
func _refresh_costs(purchased: bool) -> void:
	var knowledge_ok: bool = (
		purchased
		or _progression == null
		or _progression.can_afford_knowledge(_data.cost_knowledge)
	)
	var money_ok: bool = purchased or _economy == null or _economy.can_afford(_data.cost_money)

	if knowledge_ok:
		_knowledge_chip.clear_value_color()
	else:
		_knowledge_chip.set_value_color(UiTokens.COLOR_NEGATIVE)

	if money_ok:
		_money_chip.clear_value_color()
	else:
		_money_chip.set_value_color(UiTokens.COLOR_NEGATIVE)


## Gekaufte Skills bekommen den Akzent-Rahmen der Karten-Variation. Der Stil wird
## aus dem Theme kopiert, damit Radius und Innenabstand nicht auseinanderlaufen.
func _set_accent_border(active: bool) -> void:
	if not active:
		remove_theme_stylebox_override(&"panel")
		return

	var base := get_theme_stylebox(&"panel") as StyleBoxFlat
	if base == null:
		return
	var style: StyleBoxFlat = base.duplicate()
	style.border_color = UiTokens.COLOR_ACCENT
	add_theme_stylebox_override(&"panel", style)
