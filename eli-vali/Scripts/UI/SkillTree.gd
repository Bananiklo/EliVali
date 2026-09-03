extends CanvasLayer
class_name SkillTreeUI
## Skill-Tree als Vollbild-Overlay (HT-70, Epic HT-E18; Säule "Wissen").
##
## Löst die provisorische Liste aus HT-43 ab: eine abgedunkelte Vollbildfläche
## mit einer Karte je Skill (`SkillCard`), im Kopf der aktuelle Wissens- und
## Geldstand. Die Karten fließen in so viele Spalten, wie auf den Bildschirm
## passen – auf dem Handy eine, auf dem Desktop mehrere.
##
## Zu erreichen über den Skills-Button im HUD und weiterhin über F4; Escape,
## das Kreuz oder ein Tipp neben die Karten schließen wieder.
##
## Der Overlay startet geschlossen. Er ist ein Ziel, das der Spieler ansteuert –
## kein Fenster, das ihm die Sicht auf den Staat verstellt.

## Taste zum Ein-/Ausblenden.
const TOGGLE_KEY := KEY_F4

## CanvasLayer-Ebene: über allen Spiel-Panels, unter Toasts (100) und
## DebugOverlay (128).
const LAYER: int = 50

const CARD_SCENE: PackedScene = preload("res://Scenes/UI/SkillCard.tscn")

var _game_state: GameState
var _skills: SkillLedger

var _card_container: HFlowContainer
var _knowledge_chip: KitStatChip
var _money_chip: KitStatChip
var _cards: Array[SkillCard] = []


func _ready() -> void:
	layer = LAYER
	visible = false

	_game_state = get_node("/root/GameManager") as GameState
	_skills = get_node("/root/SkillManager") as SkillLedger

	_build_ui()
	_create_cards()

	_skills.skill_purchased.connect(_on_skill_purchased)
	_game_state.money_changed.connect(_on_resources_changed)
	_game_state.knowledge_changed.connect(_on_resources_changed)

	refresh()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == TOGGLE_KEY:
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


## Öffnet den Skill-Tree.
func open() -> void:
	visible = true
	refresh()


## Schließt den Skill-Tree.
func close() -> void:
	visible = false


## Schaltet zwischen offen und geschlossen um (HUD-Button, F4).
func toggle() -> void:
	if visible:
		close()
	else:
		open()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var backdrop := Panel.new()
	backdrop.theme_type_variation = &"OverlayBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(_on_backdrop_input)
	root.add_child(backdrop)

	var margin := UiBuild.screen_margin(UiTokens.SPACE_XL)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	root.add_child(margin)

	# Eigene Fläche statt loser Karten auf der abgedunkelten Welt: sonst
	# vermischen sich Überschrift und HUD, das darunter durchscheint.
	var sheet := UiBuild.panel(&"SheetPanel")
	margin.add_child(sheet)

	var content := UiBuild.vbox(UiTokens.SPACE_LG)
	sheet.add_child(content)

	content.add_child(_build_header())
	content.add_child(UiBuild.divider())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	_card_container = HFlowContainer.new()
	_card_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_container.add_theme_constant_override("h_separation", UiTokens.SPACE_MD)
	_card_container.add_theme_constant_override("v_separation", UiTokens.SPACE_MD)
	scroll.add_child(_card_container)


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)

	head.add_child(UiBuild.icon(&"skills", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Wissen & Skills", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	_knowledge_chip = UiBuild.chip(&"knowledge", "0")
	_knowledge_chip.tooltip_text = "Verfügbares Wissen"
	_money_chip = UiBuild.chip(&"money", "0")
	_money_chip.tooltip_text = "Verfügbares Geld"
	head.add_child(_knowledge_chip)
	head.add_child(_money_chip)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


func _create_cards() -> void:
	for data in _skills.get_all():
		var card: SkillCard = CARD_SCENE.instantiate()
		card.name = "Card_%s" % data.id
		_card_container.add_child(card)
		card.setup(data, _skills)
		card.buy_pressed.connect(_on_buy_pressed)
		_cards.append(card)


# --- Zustand ---------------------------------------------------------------

func _on_buy_pressed(id: StringName) -> void:
	_skills.purchase(id)


func _on_skill_purchased(_id: StringName) -> void:
	refresh()


func _on_resources_changed(_value: float) -> void:
	refresh()


func _on_backdrop_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		close()


## Zieht Kopfzeile und alle Karten am aktuellen Stand nach. Läuft auch im
## geschlossenen Zustand mit – die Karten sind wenige, und beim Öffnen soll
## nichts nachflackern.
func refresh() -> void:
	_knowledge_chip.set_value(UiFormat.compact_number(_game_state.knowledge))
	_money_chip.set_value(UiFormat.compact_number(_game_state.money))
	for card in _cards:
		card.refresh()
