extends CanvasLayer
class_name PlacementBar
## Platzier-Overlay beim Bauen (HT-65, Epic HT-E18).
##
## Sobald im Baukatalog eine Karte gewählt ist, klappt die Schublade ein und
## diese Leiste führt durch den Bau: sie zeigt das aktive Gebäude mit Kosten und
## Kapazitätsbedarf, sagt in einer Zeile, was gerade fehlt, und bietet
## „Abbrechen" und „Bauen".
##
## Sie steht **links unten** und ist bewusst klein gehalten: mittig und in
## Sheet-Größe nahm sie fast ein Drittel des Baufelds ein – ausgerechnet die
## Fläche, auf der der Spieler in diesem Moment eine Zelle sucht. Der Daumen
## erreicht sie unten am Rand trotzdem, und der Baukatalog rechts bleibt frei.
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

## CanvasLayer-Ebene: über HUD und Baukatalog (10), unter Modals (20).
const LAYER: int = 11

## Mindestbreite der Leiste, damit Name, Kosten und Aktionen nebeneinander Platz
## haben. Bewusst knapp: die Leiste steht **während** des Platzierens im Bild und
## nahm vorher fast ein Drittel des Baufelds ein – genau der Fläche, auf der der
## Spieler gerade eine Zelle sucht.
const MIN_WIDTH: int = 250

## Mindestbreite eines Wirkungs-Chips, damit die Zeile beim Zellwechsel nicht
## springt, wenn aus „+8" ein „+12" wird.
const IMPACT_CHIP_MIN_WIDTH: int = 52

## Innenabstand der Leiste – enger als der Sheet-Standard (`SPACE_XL`/`SPACE_LG`),
## der auf dieser kleinen Fläche allein 80 Pixel gekostet hätte.
const PADDING_H: int = UiTokens.SPACE_MD
const PADDING_V: int = UiTokens.SPACE_SM

## Kantenlänge des Gebäude-Icons in der Kopfzeile.
const ICON_SIZE: int = 20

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

	# Links unten statt mittig: der Daumen ist dort, und die Mitte des Baufelds –
	# die Fläche, auf der der Spieler gerade eine Zelle sucht – bleibt frei.
	var panel := UiBuild.panel(&"SheetPanel")
	panel.name = "PlacementSheet"
	panel.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _sheet_stylebox(panel))
	column.add_child(panel)

	var content := UiBuild.vbox(UiTokens.SPACE_SM)
	panel.add_child(content)

	content.add_child(_build_header())
	content.add_child(_build_impact())

	_hint_label = UiBuild.label("", &"MutedLabel")
	_hint_label.name = "Hint"
	_hint_label.add_theme_font_size_override("font_size", UiTokens.FONT_XS)
	# Umbrechen statt die Leiste breiter zu ziehen: „Nicht genug Staatskapazität –
	# Rathaus ausbauen." wäre sonst allein breiter als die ganze Leiste.
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_hint_label)

	content.add_child(_build_quick_build_switch())
	content.add_child(_build_actions())


## Kopfzeile in **einer** Zeile: Icon, Name, dann rechtsbündig Kosten und
## Kapazitätsbedarf. Vorher standen Name und Chips untereinander – eine Zeile
## weniger ist auf einer Leiste, die neben dem Baufeld steht, spürbar.
func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_SM)

	_icon = UiBuild.icon(&"", ICON_SIZE)
	head.add_child(_icon)

	_name_label = UiBuild.label("", &"TitleLabel")
	# Titelschnitt, aber nicht Titelgröße: `TitleLabel` bringt `FONT_LG` mit, und
	# das trägt die Leiste allein 34 Pixel hoch.
	_name_label.add_theme_font_size_override("font_size", UiTokens.FONT_MD)
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Das Label füllt die Zeile selbst, statt von einem `spacer` nach links
	# gedrückt zu werden: mit gekürztem Text meldet ein Label nur noch die Breite
	# der Auslassungspunkte als Mindestgröße – der Platzhalter bekäme alles, der
	# Name nichts (dieselbe Falle wie in der Empfehlungs-Zeile des Skill-Trees).
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_name_label)

	_cost_chip = UiBuild.chip(&"money", "0")
	_capacity_chip = UiBuild.chip(&"state_capacity", "0")
	_cost_chip.tooltip_text = "Baukosten"
	_capacity_chip.tooltip_text = "Verbrauch an Staatskapazität"
	head.add_child(_cost_chip)
	head.add_child(_capacity_chip)

	return head


## Die Sheet-Fläche mit engerem Innenabstand. Aussehen (Farbe, Radius,
## Haarlinie, Schatten) kommt weiter aus dem Theme.
func _sheet_stylebox(panel: PanelContainer) -> StyleBox:
	var base := panel.get_theme_stylebox("panel", &"SheetPanel")
	if base == null:
		return StyleBoxEmpty.new()
	var box: StyleBox = base.duplicate()
	box.content_margin_left = PADDING_H
	box.content_margin_right = PADDING_H
	box.content_margin_top = PADDING_V
	box.content_margin_bottom = PADDING_V
	return box


## Wirkungs-Vorschau (HT-154): Zahlen mit Icons statt Sätzen – auf einem schmalen
## Bildschirm ist das der Unterschied zwischen „passt" und „passt nicht". Chips
## ohne Aussage (ein Haus hat keine Jobs) blenden sich aus, statt eine 0 zu zeigen.
func _build_impact() -> VBoxContainer:
	var column := UiBuild.vbox(UiTokens.SPACE_XS)

	_impact_row = UiBuild.hbox(UiTokens.SPACE_XS)
	column.add_child(_impact_row)

	_income_chip = _add_impact_chip(&"money", "Einkommen pro Minute an dieser Stelle")
	_housing_chip = _add_impact_chip(&"population", "Wohnraum")
	_jobs_chip = _add_impact_chip(&"jobs", "Arbeitsplätze")
	_happiness_chip = _add_impact_chip(&"happiness", "Zufriedenheit")

	_synergy_label = UiBuild.label("", &"MutedLabel")
	_synergy_label.name = "Synergy"
	_synergy_label.add_theme_font_size_override("font_size", UiTokens.FONT_XS)
	_synergy_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_synergy_label)

	return column


func _add_impact_chip(icon_id: StringName, tooltip: String) -> KitStatChip:
	var chip := UiBuild.chip(icon_id, "0")
	chip.tooltip_text = tooltip
	chip.custom_minimum_size = Vector2(IMPACT_CHIP_MIN_WIDTH, 0)
	_impact_row.add_child(chip)
	return chip


## Schalter „Direkt bauen" (HT-152). Ein `CheckButton` in Touch-Größe, direkt
## über den Aktionen: mit dem Daumen erreichbar, und da die Leiste seit HT-E48
## links unten steht, verdeckt sie den Baukatalog rechts ohnehin nicht mehr.
func _build_quick_build_switch() -> HBoxContainer:
	var row := UiBuild.hbox(UiTokens.SPACE_SM)

	_quick_build_button = CheckButton.new()
	_quick_build_button.name = "QuickBuildToggle"
	_quick_build_button.text = "Direkt bauen"
	_quick_build_button.tooltip_text = "Ein Tipp auf ein freies Feld baut sofort – ohne Bestätigen."
	_quick_build_button.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	_quick_build_button.add_theme_font_size_override("font_size", UiTokens.FONT_SM)
	_quick_build_button.focus_mode = Control.FOCUS_NONE
	_quick_build_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_quick_build_button.toggled.connect(_on_quick_build_toggled)
	row.add_child(_quick_build_button)

	return row


func _build_actions() -> HBoxContainer:
	var actions := UiBuild.hbox(UiTokens.SPACE_SM)

	var cancel := UiBuild.secondary_button("Abbrechen", &"close")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.add_theme_font_size_override("font_size", UiTokens.FONT_SM)
	cancel.pressed.connect(func() -> void: cancelled.emit())
	actions.add_child(cancel)

	_confirm_button = UiBuild.primary_button("Bauen", &"check")
	_confirm_button.name = "ConfirmButton"
	_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_button.add_theme_font_size_override("font_size", UiTokens.FONT_SM)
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
		BuildController.PLACEMENT_LOCKED_LAND:
			# Kein „geht nicht", sondern der Weg dorthin (HT-114): das Feld ist
			# frei, es gehört nur noch nicht zum Staat – und das ändert der
			# nächste Rathaus-Ausbau (Epic HT-E29).
			return "Hier endet der Staat – ein größeres Rathaus schafft Platz."
		BuildController.PLACEMENT_LOCKED:
			# Ein Großprojekt (HT-129) hängt nicht nur am Staatslevel, sondern an
			# einer eigenen Bedingung – es soll den Grund nennen, den es hat.
			var wonder := _data as WonderData
			if wonder != null:
				return "Noch gesperrt: %s." % wonder.unlock_text()
			var level: int = BuildingCosts.unlock_level(_data) if _data != null else 0
			return "Erst ab Staatslevel %d verfügbar." % level
		BuildController.PLACEMENT_BUILT:
			return "Dieses Großprojekt steht schon."
		BuildController.PLACEMENT_NO_BUILDER:
			return "Alle Bauarbeiter sind beschäftigt."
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
