extends CanvasLayer
class_name TaxPanel
## Steuer-Panel (HT-69, Epic HT-E18).
##
## Hebt den Steuersatz aus dem DebugOverlay in eine echte Spieler-UI: ein
## Segmented Control über die Stufen aus `GameState.TAX_RATE_STEPS` – und
## darunter das, was die Entscheidung erst zu einer macht: die aktuellen
## Steuereinnahmen pro Minute und der Faktor, mit dem der Satz den Zuzug bremst
## oder beschleunigt.
##
## Der Zielkonflikt „mehr Geld gegen langsameres Wachstum" (HT-E8) ist damit
## sichtbar, statt nur in den Balancing-Konstanten zu stehen.
##
## Modal: eine abdunkelnde Fläche fängt alles ab, was daneben getippt wird, und
## schließt das Panel.

## CanvasLayer-Ebene: über den Panels (11), unter Skill-Tree (50) und Toasts.
const LAYER: int = 20

## Mindestbreite der Dialogfläche.
const MIN_WIDTH: int = 460

## Breite der Hinweiszeile am Fuß (bestimmt den Zeilenumbruch).
const HINT_WIDTH: int = 420

var _game_state: GameState
var _economy: EconomyLedger

var _segment_group: ButtonGroup = ButtonGroup.new()
var _segments: Array[Button] = []
var _tax_income_label: Label
var _growth_label: Label

# Verhindert, dass das Nachziehen der Segmente (nach `tax_rate_changed`) selbst
# wieder einen Steuersatz setzt.
var _suppress_toggle: bool = false


func _ready() -> void:
	layer = LAYER
	visible = false

	_game_state = get_node("/root/GameManager") as GameState
	_economy = get_node("/root/EconomyManager") as EconomyLedger

	_build_ui()

	_game_state.tax_rate_changed.connect(_on_tax_rate_changed)
	_economy.tax_income_per_minute_changed.connect(_on_tax_income_changed)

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
	content.add_child(_build_segments())
	content.add_child(UiBuild.divider())
	content.add_child(_build_effects())
	content.add_child(UiBuild.wrapped_label(
		"Höhere Steuern bringen sofort mehr Geld, senken aber die Zufriedenheit "
		+ "und damit den Zuzug. Niedrige Steuern beschleunigen das Wachstum.",
		HINT_WIDTH
	))


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)
	head.add_child(UiBuild.icon(&"tax", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Steuern", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


## Segmented Control über die konfigurierten Stufen. Jede Stufe ist ein
## Umschalt-Button in derselben Gruppe – gedrückt heißt gewählt.
func _build_segments() -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_SM)
	box.add_child(UiBuild.label("Steuersatz", &"MutedLabel"))

	# Die Stufen laufen in einer vertieften Schiene, wie das Segmented Control
	# auf dem Handy: die Schiene fasst sie zusammen, die gewählte Stufe ist die
	# helle Pille darin – kein Kasten je Stufe.
	var track := UiBuild.panel(&"SegmentTrack")
	box.add_child(track)

	var row := UiBuild.hbox(UiTokens.SPACE_XS)
	track.add_child(row)

	for rate in GameState.TAX_RATE_STEPS:
		var button := Button.new()
		button.text = UiFormat.percent(rate)
		button.theme_type_variation = &"SegmentButton"
		button.toggle_mode = true
		button.button_group = _segment_group
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.name = "Segment_%d" % _segments.size()
		button.toggled.connect(_on_segment_toggled.bind(rate))
		row.add_child(button)
		_segments.append(button)

	return box


func _build_effects() -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_SM)

	var income_row := UiBuild.stat_row(&"money", "Steuereinnahmen", "", UiTokens.COLOR_POSITIVE)
	_tax_income_label = UiBuild.stat_row_value(income_row)
	box.add_child(income_row)

	var growth_row := UiBuild.stat_row(&"population", "Zuzug", "")
	_growth_label = UiBuild.stat_row_value(growth_row)
	box.add_child(growth_row)

	return box


# --- Bedienung -------------------------------------------------------------

func _on_segment_toggled(pressed: bool, rate: float) -> void:
	if pressed and not _suppress_toggle:
		_economy.set_tax_rate(rate)


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


func _on_tax_rate_changed(_value: float) -> void:
	refresh()


func _on_tax_income_changed(_value: float) -> void:
	refresh()


# --- Anzeige ---------------------------------------------------------------

## Zieht Segment-Auswahl und beide Wirkungszeilen an den aktuellen Steuersatz
## nach.
func refresh() -> void:
	var rate: float = _game_state.tax_rate
	_sync_segments(rate)

	_tax_income_label.text = UiFormat.rate_per_minute(_economy.tax_income_per_minute)

	var factor: float = PopulationRegister.tax_growth_factor(rate)
	_growth_label.text = "%s %s" % [UiFormat.multiplier(factor), _growth_word(factor)]
	_growth_label.add_theme_color_override("font_color", _growth_color(factor))


func _sync_segments(rate: float) -> void:
	_suppress_toggle = true
	for i in _segments.size():
		_segments[i].button_pressed = is_equal_approx(GameState.TAX_RATE_STEPS[i], rate)
	_suppress_toggle = false


func _growth_word(factor: float) -> String:
	if is_equal_approx(factor, 1.0):
		return "(neutral)"
	return "(Bonus)" if factor > 1.0 else "(Bremse)"


func _growth_color(factor: float) -> Color:
	if is_equal_approx(factor, 1.0):
		return UiTokens.COLOR_TEXT
	return UiTokens.COLOR_POSITIVE if factor > 1.0 else UiTokens.COLOR_WARNING
