extends PanelContainer
class_name RateStrip
## Raten-Anzeige unter dem HUD (HT-63, Epic HT-E18).
##
## Zeigt die beiden Kennzahlen, die das Tempo des Staates beschreiben:
## Gesamteinkommen pro Minute (Gebäude + Steuern) und Zuzug pro Minute. Bewusst
## sekundär gehalten – kleine, gedämpfte Schrift, keine eigene Farbe, keine
## Animation. Wer sie nicht braucht, soll über sie hinwegsehen können.
##
## Die Leiste ist einzeilig und lässt sich per Tipp auf die Fläche einklappen;
## eingeklappt bleibt nur das Wort „Raten" stehen. Ein eigener Umschalt-Button
## wäre ein weiteres Element ohne echten Mehrwert – die ganze Leiste ist die
## Schaltfläche, und sie hält die Touch-Mindesthöhe ein.

## Icon-Kantenlänge der beiden Raten-Symbole.
const ICON_SIZE: int = 16

var _economy: EconomyLedger
var _population: PopulationRegister

var _values: HBoxContainer
var _collapsed_label: Label
var _chevron: TextureRect
var _income_label: Label
var _growth_label: Label

var _collapsed: bool = false


func _ready() -> void:
	theme_type_variation = &"HudPanel"
	custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Einkommen und Zuzug pro Minute"

	_economy = get_node("/root/EconomyManager") as EconomyLedger
	_population = get_node("/root/PopulationManager") as PopulationRegister

	_build_ui()

	_economy.income_per_minute_changed.connect(_on_income_changed)
	_economy.tax_income_per_minute_changed.connect(_on_income_changed)
	_population.growth_rate_per_minute_changed.connect(_on_growth_changed)

	refresh()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var row := UiBuild.hbox(UiTokens.SPACE_MD)
	add_child(row)

	_values = UiBuild.hbox(UiTokens.SPACE_LG)
	row.add_child(_values)

	_income_label = _add_rate(&"money", "Einkommen")
	_growth_label = _add_rate(&"population", "Zuzug")

	_collapsed_label = UiBuild.label("Raten", &"MutedLabel")
	_collapsed_label.visible = false
	row.add_child(_collapsed_label)

	_chevron = UiBuild.icon(&"chevron_up", ICON_SIZE, UiTokens.COLOR_TEXT_MUTED)
	row.add_child(_chevron)


## Eine Raten-Gruppe „Icon + Wert" mit Tooltip als Beschriftung. Der Text selbst
## bleibt ohne Wort, damit die Leiste einzeilig und schmal bleibt.
func _add_rate(icon_id: StringName, caption: String) -> Label:
	var group := UiBuild.hbox(UiTokens.SPACE_XS)
	group.tooltip_text = caption
	group.add_child(UiBuild.icon(icon_id, ICON_SIZE, UiTokens.COLOR_TEXT_MUTED))

	var value := UiBuild.label("+0/min", &"MutedLabel")
	group.add_child(value)

	_values.add_child(group)
	return value


# --- Ein-/Ausklappen -------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		set_collapsed(not _collapsed)
		accept_event()


## Klappt die Werte ein oder aus.
func set_collapsed(value: bool) -> void:
	_collapsed = value
	_values.visible = not value
	_collapsed_label.visible = value
	_chevron.texture = UiBuild.icon_texture(&"chevron_down" if value else &"chevron_up")


## Sind die Werte gerade eingeklappt?
func is_collapsed() -> bool:
	return _collapsed


# --- Werte -----------------------------------------------------------------

## Liest beide Raten einmal frisch aus den Fach-Managern.
func refresh() -> void:
	_on_income_changed(0.0)
	_on_growth_changed(_population.get_growth_rate_per_minute())


## Gebäude-Einkommen und Steuern haben je ein eigenes Signal, angezeigt wird die
## Summe – der Spieler plant mit dem, was am Ende ankommt.
func _on_income_changed(_value: float) -> void:
	_income_label.text = UiFormat.rate_per_minute(_economy.get_total_income_per_minute())


func _on_growth_changed(value: float) -> void:
	_growth_label.text = UiFormat.rate_per_minute(value)
