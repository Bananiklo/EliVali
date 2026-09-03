extends CanvasLayer
class_name LeaderboardPanel
## Leaderboard-Panel (HT-88, Epic HT-E23).
##
## Modal wie das Steuer-Panel (HT-69): abdunkelnde Fläche + zentrierte
## `SheetPanel`-Karte, ein Tipp daneben oder das Kreuz schließen. Zeigt je
## Kategorie aus `LeaderboardLedger.CATEGORIES` den aktuellen Wert und den
## Bestwert ("12 / 64", gleiche Schreibweise wie Bevölkerung/Wohnraum im HUD).
##
## Reagiert auf `LeaderboardLedger.new_record` mit einer dezenten Hervorhebung
## der betroffenen Zeile plus einem Toast (HT-71) – auch während das Panel
## geschlossen ist, damit ein Rekord nicht unbemerkt bleibt.

## CanvasLayer-Ebene: über den Panels (11), gleiche Stufe wie das Steuer-Panel
## (20) – beide sind unabhängige Modals, es ist nie mehr als eines offen.
const LAYER: int = 20

## Mindestbreite der Dialogfläche (gleiche Größe wie das Steuer-Panel).
const MIN_WIDTH: int = 460

# Kategorie-id -> Anzeige-Beschriftung und Icon. Reine Präsentation, bewusst
# hier und nicht im `LeaderboardLedger` (der bleibt UI-frei).
const _LABELS: Dictionary = {
	&"population": "Bevölkerung",
	&"money": "Wirtschaft",
	&"knowledge": "Wissen",
	&"state_level": "Staatslevel",
	&"overall": "Overall",
}
const _ICONS: Dictionary = {
	&"population": &"population",
	&"money": &"money",
	&"knowledge": &"knowledge",
	&"state_level": &"state_level",
	&"overall": &"leaderboard",
}

var _game_state: GameState
var _leaderboard: LeaderboardLedger

# Kategorie-id -> Wert-Label der Zeile (für `refresh()` und die Hervorhebung).
var _value_labels: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	visible = false

	_game_state = get_node("/root/GameManager") as GameState
	_leaderboard = get_node("/root/LeaderboardManager") as LeaderboardLedger

	_build_ui()

	_game_state.population_changed.connect(_on_stat_changed)
	_game_state.money_changed.connect(_on_stat_changed)
	_game_state.knowledge_changed.connect(_on_stat_changed)
	_game_state.state_level_changed.connect(_on_stat_changed)
	_leaderboard.new_record.connect(_on_new_record)

	refresh()


## Öffnet das Panel.
func open() -> void:
	visible = true
	refresh()


## Schließt das Panel.
func close() -> void:
	visible = false


## Schaltet zwischen offen und geschlossen um (HUD-Button).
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

	# Abdunkelnde Fläche: fängt jeden Tipp daneben ab und schließt.
	var backdrop := Panel.new()
	backdrop.theme_type_variation = &"OverlayBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(_on_backdrop_input)
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := UiBuild.panel(&"SheetPanel")
	panel.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	center.add_child(panel)

	var content := UiBuild.vbox(UiTokens.SPACE_LG)
	panel.add_child(content)

	content.add_child(_build_header())
	content.add_child(UiBuild.divider())

	var rows := UiBuild.vbox(UiTokens.SPACE_SM)
	content.add_child(rows)
	for category in LeaderboardLedger.CATEGORIES:
		var row := UiBuild.stat_row(_ICONS[category], _LABELS[category], "")
		row.name = "Row_%s" % category
		rows.add_child(row)
		_value_labels[category] = UiBuild.stat_row_value(row)


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)
	head.add_child(UiBuild.icon(&"leaderboard", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Bestenliste", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


# --- Zustand ---------------------------------------------------------------

func _on_stat_changed(_value: Variant) -> void:
	refresh()


## Hebt die betroffene Zeile kurz in der Akzentfarbe hervor und meldet den
## Rekord per Toast – unabhängig davon, ob das Panel gerade offen ist.
func _on_new_record(category: StringName, value: float) -> void:
	refresh()

	var label := _value_labels.get(category) as Label
	if label != null:
		_flash(label)

	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast != null:
		toast.show_message("Neuer Bestwert: %s %s" % [_LABELS.get(category, String(category)), UiFormat.compact_number(value)])


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


## Zieht jede Zeile auf „aktueller Wert / Bestwert" nach. Läuft auch im
## geschlossenen Zustand mit, damit beim Öffnen nichts nachflackert (gleiches
## Muster wie `SkillTreeUI.refresh()`).
func refresh() -> void:
	for category in LeaderboardLedger.CATEGORIES:
		var label := _value_labels.get(category) as Label
		if label == null:
			continue
		label.text = UiFormat.ratio(_leaderboard.get_current(category), _leaderboard.get_best(category))


## Kurzes Aufblitzen in der Akzentfarbe, dann zurück zur normalen Textfarbe –
## dieselbe sparsame Animation wie beim Ein-/Ausblenden der Toasts.
func _flash(label: Label) -> void:
	label.add_theme_color_override("font_color", UiTokens.COLOR_ACCENT)
	var tween := create_tween()
	tween.tween_interval(UiTokens.ANIM_MED)
	tween.tween_callback(func() -> void: label.remove_theme_color_override("font_color"))
