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
## Desktop bleibt das Verhalten identisch, nur mit zusätzlicher Vorschau unter dem
## Zeiger.
##
## Für den Aufbau von zehn Häusern sind das zwanzig Tipps. Der Schalter „Direkt
## bauen" (HT-152) macht daraus einen Tipp pro Gebäude; „Bauen" wird dann zu
## „Fertig", weil es nichts mehr zu bestätigen gibt. Die Einstellung gehört dem
## Spieler und liegt im `Settings`-Autoload (HT-153) – dieselbe Quelle, die auch
## das Pause-Menü bedient.
##
## Und weil die Anordnung über den Erfolg entscheidet, steht in der Leiste, was
## das Gebäude an **dieser** Zelle einbringt (HT-154): Einkommen, Wohnraum bzw.
## Jobs und Zufriedenheit, jeweils mit dem Beitrag der Nachbarschaft. Der
## `BuildController` rechnet, die Leiste zeigt.
##
## Die Leiste enthält keine Bau-Regeln – welcher Zustand gerade gilt, entscheidet
## der `BuildController` und schickt ihn als Schlüssel herüber.

## Der Spieler bestätigt den Bau an der markierten Zelle.
signal confirmed()

## Der Spieler verlässt den Platzier-Modus.
signal cancelled()

## Der Spieler hat den Schnellbau umgeschaltet (HT-152). Die `GameUi` reicht das
## an den `BuildController` weiter und legt es in den Einstellungen ab.
signal quick_build_toggled(enabled: bool)

## CanvasLayer-Ebene: über HUD und Bau-Leiste (10), unter Modals (20).
const LAYER: int = 11

## Mindestbreite der Leiste, damit Name, Kosten und Aktionen nebeneinander Platz
## haben.
const MIN_WIDTH: int = 460

## Mindestbreite eines Wirkungs-Chips, damit die Zeile beim Zellwechsel nicht
## springt, wenn aus „+8" ein „+12" wird.
const IMPACT_CHIP_MIN_WIDTH: int = 74

var _data: BuildingData = null
# Schnellbau aktiv? Entscheidet über Beschriftung und Wirkung des großen Buttons.
var _quick_build: bool = false

var _icon: TextureRect
var _name_label: Label
var _cost_chip: KitStatChip
var _capacity_chip: KitStatChip
var _hint_label: Label
var _confirm_button: Button
var _quick_build_button: CheckButton

# Wirkungs-Vorschau (HT-154): Zeile aus Icon-Chips plus eine Zeile für den
# Nachbarschafts-Anteil.
var _impact_row: HBoxContainer
var _income_chip: KitStatChip
var _housing_chip: KitStatChip
var _jobs_chip: KitStatChip
var _happiness_chip: KitStatChip
var _synergy_label: Label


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
	content.add_child(_build_impact())

	_hint_label = UiBuild.label("", &"MutedLabel")
	_hint_label.name = "Hint"
	content.add_child(_hint_label)

	content.add_child(_build_quick_build_switch())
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


## Wirkungs-Vorschau (HT-154): Zahlen mit Icons statt Sätzen – auf einem schmalen
## Bildschirm ist das der Unterschied zwischen „passt" und „passt nicht". Chips
## ohne Aussage (ein Haus hat keine Jobs) blenden sich aus, statt eine 0 zu zeigen.
func _build_impact() -> VBoxContainer:
	var column := UiBuild.vbox(UiTokens.SPACE_XS)

	_impact_row = UiBuild.hbox(UiTokens.SPACE_SM)
	column.add_child(_impact_row)

	_income_chip = _add_impact_chip(&"money", "Einkommen pro Minute an dieser Stelle")
	_housing_chip = _add_impact_chip(&"population", "Wohnraum")
	_jobs_chip = _add_impact_chip(&"jobs", "Arbeitsplätze")
	_happiness_chip = _add_impact_chip(&"happiness", "Zufriedenheit")

	_synergy_label = UiBuild.label("", &"MutedLabel")
	_synergy_label.name = "Synergy"
	_synergy_label.add_theme_font_size_override("font_size", UiTokens.FONT_SM)
	column.add_child(_synergy_label)

	return column


func _add_impact_chip(icon_id: StringName, tooltip: String) -> KitStatChip:
	var chip := UiBuild.chip(icon_id, "0")
	chip.tooltip_text = tooltip
	chip.custom_minimum_size = Vector2(IMPACT_CHIP_MIN_WIDTH, 0)
	_impact_row.add_child(chip)
	return chip


## Schalter „Direkt bauen" (HT-152). Ein `CheckButton` in Touch-Größe, direkt
## über den Aktionen: mit dem Daumen erreichbar, ohne die Bau-Karten zu verdecken
## (die Platzier-Leiste tritt ohnehin an ihre Stelle).
func _build_quick_build_switch() -> HBoxContainer:
	var row := UiBuild.hbox(UiTokens.SPACE_SM)

	_quick_build_button = CheckButton.new()
	_quick_build_button.name = "QuickBuildToggle"
	_quick_build_button.text = "Direkt bauen"
	_quick_build_button.tooltip_text = "Ein Tipp auf ein freies Feld baut sofort – ohne Bestätigen."
	_quick_build_button.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	_quick_build_button.focus_mode = Control.FOCUS_NONE
	_quick_build_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_build_button.toggled.connect(_on_quick_build_toggled)
	row.add_child(_quick_build_button)

	return row


func _build_actions() -> HBoxContainer:
	var actions := UiBuild.hbox(UiTokens.SPACE_MD)

	var cancel := UiBuild.secondary_button("Abbrechen", &"close")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func() -> void: cancelled.emit())
	actions.add_child(cancel)

	_confirm_button = UiBuild.primary_button("Bauen", &"check")
	_confirm_button.name = "ConfirmButton"
	_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_button.pressed.connect(_on_confirm_pressed)
	actions.add_child(_confirm_button)

	return actions


## Im Schnellbau gibt es nichts zu bestätigen – der große Button heißt dann
## „Fertig" und beendet den Platzier-Modus.
func _on_confirm_pressed() -> void:
	if _quick_build:
		cancelled.emit()
	else:
		confirmed.emit()


func _on_quick_build_toggled(enabled: bool) -> void:
	set_quick_build(enabled)
	quick_build_toggled.emit(enabled)


# --- Anzeige ---------------------------------------------------------------

## Öffnet die Leiste für einen Gebäudetyp.
func show_for(data: BuildingData) -> void:
	_data = data
	if data == null:
		close()
		return

	_icon.texture = data.icon
	_name_label.text = data.display_name
	_cost_chip.set_value(UiFormat.compact_number(BuildingCosts.build_cost(data)))
	var capacity: int = BuildingCosts.capacity_cost(data)
	_capacity_chip.set_value(str(capacity))
	_capacity_chip.visible = capacity > 0
	set_status(BuildController.PLACEMENT_NO_TARGET)
	set_impact(BuildController.empty_impact())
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
	# „Fertig" ist immer klickbar – nur „Bauen" hängt am Zustand.
	_confirm_button.disabled = not _quick_build and status != BuildController.PLACEMENT_OK
	_hint_label.text = _status_text(status)
	_hint_label.add_theme_color_override("font_color", _status_color(status))


## Übernimmt den Schnellbau-Zustand (HT-152) – aus den Einstellungen beim Öffnen
## oder vom Pause-Menü. Setzt den Schalter ohne erneutes Signal, damit die beiden
## Bedienstellen sich nicht gegenseitig aufschaukeln.
func set_quick_build(enabled: bool) -> void:
	_quick_build = enabled
	if _quick_build_button != null and _quick_build_button.button_pressed != enabled:
		_quick_build_button.set_pressed_no_signal(enabled)
	_confirm_button.text = "Fertig" if enabled else "Bauen"
	_confirm_button.icon = UiBuild.icon_texture(&"close" if enabled else &"check")
	if enabled:
		_confirm_button.disabled = false


## Ist der Schnellbau gerade eingeschaltet?
func is_quick_build() -> bool:
	return _quick_build


## Zeigt, was ein Bau an der gewählten Zelle einbringt (HT-154). Der Aufbau des
## Dictionarys steht in `BuildController.empty_impact()`.
##
## Ohne gültige Zelle verschwindet die Zeile ganz: eine Reihe Nullen würde
## behaupten, das Gebäude bringe nichts – dabei ist nur noch nichts gewählt.
func set_impact(impact: Dictionary) -> void:
	if _impact_row == null:
		return

	var valid: bool = bool(impact.get("valid", false))
	_impact_row.visible = valid
	_synergy_label.visible = valid
	if not valid:
		return

	var income: float = float(impact.get("income", 0.0))
	_income_chip.set_value(UiFormat.rate_per_minute(income))
	_income_chip.visible = not is_zero_approx(income)

	var housing: int = int(impact.get("housing", 0))
	_housing_chip.set_value(UiFormat.compact_signed(housing))
	_housing_chip.visible = housing != 0

	var jobs: int = int(impact.get("jobs", 0))
	_jobs_chip.set_value(UiFormat.compact_signed(jobs))
	_jobs_chip.visible = jobs != 0

	# Der eigene Beitrag plus der der Nachbarschaft – der Spieler entscheidet über
	# die Summe, nicht über einen der beiden Teile.
	var happiness: float = float(impact.get("happiness", 0.0)) + float(impact.get("synergy_happiness", 0.0))
	_happiness_chip.set_value(UiFormat.compact_signed(happiness))
	_happiness_chip.visible = not is_zero_approx(happiness)

	_synergy_label.text = synergy_text(
		float(impact.get("synergy_happiness", 0.0)), float(impact.get("synergy_income", 0.0))
	)
	_synergy_label.visible = not _synergy_label.text.is_empty()
	_synergy_label.add_theme_color_override("font_color", _synergy_color(impact))


## Der Nachbarschafts-Anteil als eigene Zeile – ein negativer Beitrag (Fabrik
## neben Wohngebiet) steht genauso deutlich da wie ein positiver. Leerer Text,
## wenn die Nachbarschaft an dieser Zelle nichts ausmacht. Statisch und
## seiteneffektfrei, damit die Formulierung ohne Szenenbaum prüfbar bleibt.
static func synergy_text(happiness: float, income: float) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if not is_zero_approx(happiness):
		parts.append("%s Zufriedenheit" % UiFormat.compact_signed(happiness))
	if not is_zero_approx(income):
		parts.append("%s Einkommen" % UiFormat.rate_per_minute(income))
	if parts.is_empty():
		return ""
	return "%s (Nachbarschaft)" % ", ".join(parts)


func _synergy_color(impact: Dictionary) -> Color:
	var sum: float = float(impact.get("synergy_happiness", 0.0)) + float(impact.get("synergy_income", 0.0))
	if sum > 0.0:
		return UiTokens.COLOR_POSITIVE
	if sum < 0.0:
		return UiTokens.COLOR_NEGATIVE
	return UiTokens.COLOR_TEXT_MUTED


func _status_text(status: StringName) -> String:
	match status:
		BuildController.PLACEMENT_OK:
			return "Feld gewählt – bereit zum Bauen."
		BuildController.PLACEMENT_OCCUPIED:
			return "Dieses Feld ist schon belegt."
		BuildController.PLACEMENT_LOCKED:
			var level: int = BuildingCosts.unlock_level(_data) if _data != null else 0
			return "Erst ab Staatslevel %d verfügbar." % level
		BuildController.PLACEMENT_NO_MONEY:
			return "Nicht genug Geld."
		BuildController.PLACEMENT_NO_CAPACITY:
			return "Nicht genug Staatskapazität – Rathaus ausbauen."
		_:
			return "Freies Feld antippen."


## Dieselbe Farbe wie die Vorschau in der Welt (HT-151): der Hinweis unten und
## der Rahmen auf der Zelle sollen nicht verschiedene Dinge behaupten.
func _status_color(status: StringName) -> Color:
	return PlacementGhost.color_for_status(status)
