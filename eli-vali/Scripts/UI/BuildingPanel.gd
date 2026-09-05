extends CanvasLayer
class_name BuildingPanel
## Gebäude-Panel für ein ausgewähltes Gebäude (HT-66/67/68, Epic HT-E18).
##
## Öffnet sich, sobald in der Welt ein Gebäude angetippt wird, und zeigt alles,
## was zu diesem einen Gebäude gehört: Name, Ausbaustufe als Segmente, die
## aktuell wirksamen Kennwerte (über die `get_*`-Getter der `BuildingData`, also
## inklusive Level-Skalierung) und die beiden Aktionen Ausbauen (HT-67) und
## Abreißen (HT-68).
##
## Hinter jedem Kennwert, den der nächste Ausbau ändert, steht zusätzlich sein
## künftiger Wert („12 → 18"): grün, wenn der Ausbau ihn verbessert, orange beim
## steigenden Kapazitätsbedarf. Ohne diese Vorschau nennt der Ausbau-Knopf nur
## einen Preis, und der Spieler müsste ausbauen, um zu sehen, wofür.
##
## Gezeigt werden nur Zeilen mit einem Wert ungleich 0 – ein Haus hat kein
## Einkommen, und eine Nullzeile ist nur Rauschen.
##
## Steht wie die Platzier-Leiste (`PlacementBar`) links unten und im selben
## engen Sheet-Zuschnitt: welches Gebäude auch angetippt wird, sein Fenster
## erscheint immer am selben Fleck statt mittig und groß.
##
## Das Panel führt selbst keine Aktion aus: es meldet den Wunsch per Signal, und
## die `GameUi` schickt ihn an den `BuildController`, der die Regeln kennt
## (Geld, Kapazität, Höchststufe). So gibt es genau einen Ausbau- und einen
## Abriss-Pfad – egal ob über Tastatur (U / Entf) oder über dieses Panel.

## Der Spieler will das Gebäude ausbauen.
signal upgrade_requested()

## Der Spieler hat den Abriss bestätigt.
signal demolish_requested()

## Der Spieler schließt das Panel (Kreuz).
signal close_requested()

## CanvasLayer-Ebene: über HUD und Bau-Leiste (10), unter Modals (20).
const LAYER: int = 11

## Mindestbreite des Panels. Klein gehalten wie die Platzier-Leiste
## (`PlacementBar.MIN_WIDTH`), deren Platz links unten dieses Panel jetzt teilt.
const MIN_WIDTH: int = 280

## Innenabstand des Panels – enger als der Sheet-Standard (`SPACE_XL`), dieselbe
## Verengung wie bei der Platzier-Leiste, damit sich beide Fenster gleich anfühlen.
const PADDING_H: int = UiTokens.SPACE_MD
const PADDING_V: int = UiTokens.SPACE_SM

## Kantenlänge des Gebäude-Icons in der Kopfzeile – wie in der Platzier-Leiste.
const ICON_SIZE: int = 20

## Maße eines Stufen-Segments in der Kopfzeile.
const SEGMENT_SIZE: Vector2 = Vector2(18, 6)

## Zeichen zwischen dem heutigen Wert und dem der nächsten Ausbaustufe. Bewusst
## ein Pfeil und kein Wort: die Zeile ist schmal, und „12 → 18" liest sich ohne
## Erklärung.
const PREVIEW_ARROW: String = "→"

## Ab so vielen Stufen wird auf Segmente verzichtet (nur noch „3 / 12") – eine
## Reihe aus zwanzig Strichen liest niemand mehr.
const MAX_SEGMENTS: int = 10

var _economy: EconomyLedger
var _progression: ProgressionCore
var _grid: GridState
var _game_state: GameState

var _building: Building = null
var _refund_ratio: float = 0.0

var _icon: TextureRect
var _name_label: Label
var _segment_row: HBoxContainer
var _level_label: Label
var _construction_box: VBoxContainer
var _construction_label: Label
var _construction_value: Label
var _construction_bar: ProgressBar
var _construction_tick: Timer
var _stats: VBoxContainer
var _actions: VBoxContainer
var _upgrade_button: Button
var _upgrade_hint: Label
var _demolish_button: Button
var _demolish_locked_hint: Label
var _confirm_box: VBoxContainer
var _refund_label: Label


func _ready() -> void:
	layer = LAYER
	visible = false

	_economy = get_node("/root/EconomyManager") as EconomyLedger
	_progression = get_node("/root/ProgressionManager") as ProgressionCore
	_grid = get_node("/root/GridManager") as GridState
	_game_state = get_node("/root/GameManager") as GameState

	_build_ui()

	# Nach einem Ausbau ändert sich die Zellbelegung nicht, wohl aber das
	# Gebäude – dafür gibt es `building_changed` (HT-E16).
	_grid.building_changed.connect(_on_building_changed)
	# Sekunden-Takt für die Restzeit der Bau-Anzeige (HT-E33). Läuft nur, solange
	# das Panel offen ist.
	_construction_tick = Timer.new()
	_construction_tick.name = "ConstructionTick"
	_construction_tick.wait_time = 1.0
	_construction_tick.timeout.connect(_refresh_construction)
	add_child(_construction_tick)

	_game_state.money_changed.connect(_on_resources_changed)
	_game_state.state_capacity_used_changed.connect(_on_resources_changed)
	_game_state.state_capacity_max_changed.connect(_on_resources_changed)


## Anteil der Baukosten, den ein Abriss erstattet. Kommt vom `BuildController`,
## damit Panel und Tastatur-Abriss denselben Wert nennen.
func set_refund_ratio(value: float) -> void:
	_refund_ratio = value


## Öffnet das Panel für ein Gebäude in der Welt.
func show_for(building: Building) -> void:
	if building == null or building.data == null:
		close()
		return
	_building = building
	_show_confirm(false)
	visible = true
	# Die Restzeit läuft weiter, auch wenn sich sonst nichts ändert – ein Panel,
	# das nur auf den Einkommens-Tick wartet, stünde bei leerer Kasse still.
	_construction_tick.start()
	refresh()


## Schließt das Panel.
func close() -> void:
	visible = false
	_building = null
	_construction_tick.stop()


## Das gerade gezeigte Gebäude (`null`, wenn das Panel zu ist).
func get_building() -> Building:
	return _building


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := UiBuild.overlay_root()
	add_child(root)

	var margin := UiBuild.screen_margin(UiTokens.SPACE_MD)
	root.add_child(margin)

	var column := UiBuild.vbox()
	column.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(column)

	# Links unten statt mittig-groß: derselbe Platz wie die Platzier-Leiste
	# (`PlacementBar`), damit ein Gebäude beim Anklicken am selben Fleck sein
	# Fenster bekommt, egal ob es gerade platziert oder schon gebaut ist.
	var panel := UiBuild.panel(&"SheetPanel")
	panel.name = "BuildingSheet"
	panel.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_stylebox_override("panel", _sheet_stylebox(panel))
	column.add_child(panel)

	var content := UiBuild.vbox(UiTokens.SPACE_MD)
	panel.add_child(content)

	content.add_child(_build_header())
	content.add_child(_build_level_row())
	content.add_child(_build_construction_row())
	content.add_child(UiBuild.divider())

	_stats = UiBuild.vbox(UiTokens.SPACE_SM)
	_stats.name = "Stats"
	content.add_child(_stats)

	content.add_child(UiBuild.divider())
	content.add_child(_build_actions())
	content.add_child(_build_confirm())


## Die Sheet-Fläche mit engerem Innenabstand, dieselbe Verengung wie bei der
## Platzier-Leiste (`PlacementBar._sheet_stylebox`).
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


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_SM)

	_icon = UiBuild.icon(&"", ICON_SIZE)
	head.add_child(_icon)

	_name_label = UiBuild.label("", &"TitleLabel")
	# Titelschnitt, aber nicht Titelgröße – wie in der Platzier-Leiste, damit die
	# Kopfzeile auf der schmalen Fläche nicht so viel Höhe kostet.
	_name_label.add_theme_font_size_override("font_size", UiTokens.FONT_MD)
	head.add_child(_name_label)

	head.add_child(UiBuild.spacer())

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(func() -> void: close_requested.emit())
	head.add_child(close_button)

	return head


func _build_level_row() -> HBoxContainer:
	var row := UiBuild.hbox(UiTokens.SPACE_SM)
	row.add_child(UiBuild.label("Stufe", &"MutedLabel"))

	_segment_row = UiBuild.hbox(UiTokens.SPACE_XS)
	row.add_child(_segment_row)

	row.add_child(UiBuild.spacer())

	_level_label = UiBuild.label("", &"MutedLabel")
	row.add_child(_level_label)

	return row


## Bau-Anzeige (HT-E33): eine eigene Zeile direkt unter der Stufe, weil sie
## dasselbe beschreibt – wo das Gebäude gerade steht. Sichtbar nur, solange
## wirklich gebaut wird; sonst bliebe eine leere Fläche im Panel stehen.
func _build_construction_row() -> VBoxContainer:
	_construction_box = UiBuild.vbox(UiTokens.SPACE_XS)
	_construction_box.name = "Construction"
	_construction_box.visible = false

	var row := UiBuild.hbox(UiTokens.SPACE_SM)
	row.add_child(UiBuild.icon(&"builder", 16, UiTokens.COLOR_TEXT_MUTED))

	_construction_label = UiBuild.label("", &"MutedLabel")
	row.add_child(_construction_label)
	row.add_child(UiBuild.spacer())

	_construction_value = UiBuild.label("", &"ValueLabel")
	_construction_value.name = "Remaining"
	_construction_value.add_theme_color_override("font_color", UiTokens.COLOR_ACCENT)
	row.add_child(_construction_value)

	_construction_box.add_child(row)

	_construction_bar = ProgressBar.new()
	_construction_bar.name = "Progress"
	_construction_bar.min_value = 0.0
	_construction_bar.max_value = 1.0
	_construction_bar.show_percentage = false
	_construction_bar.custom_minimum_size = Vector2(0, UiTokens.SPACE_XS)
	_construction_box.add_child(_construction_bar)

	return _construction_box


func _build_actions() -> VBoxContainer:
	_actions = UiBuild.vbox(UiTokens.SPACE_SM)

	_upgrade_button = UiBuild.primary_button("Ausbauen", &"upgrade")
	_upgrade_button.name = "UpgradeButton"
	_upgrade_button.pressed.connect(func() -> void: upgrade_requested.emit())
	_actions.add_child(_upgrade_button)

	_upgrade_hint = UiBuild.label("", &"MutedLabel")
	_actions.add_child(_upgrade_hint)

	_demolish_button = UiBuild.secondary_button("Abreißen", &"demolish")
	_demolish_button.name = "DemolishButton"
	_demolish_button.pressed.connect(_on_demolish_pressed)
	_actions.add_child(_demolish_button)

	_demolish_locked_hint = UiBuild.label("", &"MutedLabel")
	_actions.add_child(_demolish_locked_hint)

	return _actions


## Zweiter Schritt des Abrisses (HT-68): Abreißen ist unwiderruflich, also fragt
## das Panel nach – und nennt dabei die Erstattung, damit die Entscheidung auf
## einer Zahl beruht.
func _build_confirm() -> VBoxContainer:
	_confirm_box = UiBuild.vbox(UiTokens.SPACE_SM)
	_confirm_box.visible = false

	_refund_label = UiBuild.label("", &"MutedLabel")
	_confirm_box.add_child(_refund_label)

	var row := UiBuild.hbox(UiTokens.SPACE_MD)
	_confirm_box.add_child(row)

	var cancel := UiBuild.secondary_button("Abbrechen")
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(_show_confirm.bind(false))
	row.add_child(cancel)

	var confirm := UiBuild.danger_button("Abreißen", &"demolish")
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm.pressed.connect(func() -> void: demolish_requested.emit())
	row.add_child(confirm)

	return _confirm_box


# --- Inhalt ----------------------------------------------------------------

## Zeichnet Kopf, Stufen, Kennwerte und Aktionen aus dem aktuellen Zustand neu.
func refresh() -> void:
	if not visible or _building == null or _building.data == null:
		return

	var data := _building.data
	_icon.texture = data.icon
	_name_label.text = data.display_name

	_refresh_level(data)
	_refresh_construction()
	_refresh_stats(data)
	_refresh_upgrade(data)
	_refresh_demolish(data)


func _refresh_level(data: BuildingData) -> void:
	var max_level: int = data.effective_max_level()
	_level_label.text = "%d / %d" % [data.level, max_level]

	_clear(_segment_row)

	if max_level > MAX_SEGMENTS:
		return
	for step in max_level:
		_segment_row.add_child(_make_segment(step < data.level))


func _make_segment(filled: bool) -> Panel:
	var segment := Panel.new()
	segment.custom_minimum_size = SEGMENT_SIZE
	segment.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	segment.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = UiTokens.COLOR_ACCENT if filled else UiTokens.COLOR_SURFACE_ALT
	var radius: int = int(SEGMENT_SIZE.y / 2.0)
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	segment.add_theme_stylebox_override("panel", style)

	return segment


## Nur Kennwerte, die dieses Gebäude tatsächlich liefert. Alle Werte kommen aus
## den `get_*`-Gettern und tragen damit die Ausbaustufe schon in sich (HT-E16).
##
## Lässt sich das Gebäude noch ausbauen, steht hinter jedem Wert, der sich dabei
## ändert, zusätzlich der Wert der **nächsten** Stufe („12 → 18"). Ohne diese
## Vorschau ist „Ausbauen · 400" eine Preisangabe ohne Gegenwert – der Spieler
## müsste ausbauen, um zu sehen, wofür.
func _refresh_stats(data: BuildingData) -> void:
	_clear(_stats)

	# Die Stufe, gegen die verglichen wird. Ohne möglichen Ausbau ist es die
	# aktuelle, und dann fällt jede Vorschau von selbst weg (kein Unterschied).
	var next_level: int = data.level + 1 if data.can_upgrade() else data.level

	var income: float = data.get_income()
	if not is_zero_approx(income):
		_add_stat(
			&"money", "Einkommen", UiFormat.rate_per_minute(income), UiTokens.COLOR_POSITIVE,
			_preview_rate(income, data.income_at(next_level))
		)

	var jobs: int = data.get_jobs()
	if jobs != 0:
		_add_stat(
			&"jobs", "Arbeitsplätze", str(jobs), UiTokens.COLOR_TEXT,
			_preview_int(jobs, data.jobs_at(next_level))
		)

	var housing: int = data.get_population_capacity()
	if housing != 0:
		_add_stat(
			&"population", "Wohnraum", str(housing), UiTokens.COLOR_TEXT,
			_preview_int(housing, data.population_capacity_at(next_level))
		)

	var knowledge: float = data.get_knowledge()
	if not is_zero_approx(knowledge):
		_add_stat(
			&"knowledge", "Wissen", UiFormat.rate_per_minute(knowledge), UiTokens.COLOR_POSITIVE,
			_preview_rate(knowledge, data.knowledge_at(next_level))
		)

	var happiness: float = data.get_happiness()
	if not is_zero_approx(happiness):
		_add_stat(
			&"happiness", "Zufriedenheit", UiFormat.compact_signed(happiness),
			UiTokens.COLOR_POSITIVE if happiness > 0.0 else UiTokens.COLOR_NEGATIVE,
			_preview_signed(happiness, data.happiness_at(next_level))
		)

	# Versorgungsbauten (Rathaus) liefern Kapazität, alle anderen verbrauchen sie.
	var supply: int = data.get_state_capacity_supply()
	if supply > 0:
		_add_stat(
			&"state_capacity", "Staatskapazität", "+%d" % supply, UiTokens.COLOR_POSITIVE,
			_preview_int(supply, data.state_capacity_supply_at(next_level), "+%d")
		)

	var capacity_cost: int = BuildingCosts.capacity_cost(data)
	if capacity_cost != 0:
		# Der einzige Kennwert, bei dem „mehr" schlechter ist: ein Ausbau macht
		# das Gebäude hungriger, und genau das soll man vorher sehen.
		_add_stat(
			&"state_capacity", "Kapazitätsbedarf", str(capacity_cost), UiTokens.COLOR_TEXT,
			_preview_int(
				capacity_cost, BuildingCosts.capacity_cost_at(data, next_level), "%d", false
			)
		)

	# Die Grundfläche steht nur da, wenn sie überhaupt etwas aussagt (HT-156):
	# bei 1×1 wäre sie eine Selbstverständlichkeit, bei 2×2 der Grund, warum das
	# Gebäude woanders nicht hinpasst. Sie steht bewusst bei den Kennwerten und
	# nicht bei der Stufe – ein Ausbau ändert sie nie.
	var footprint: Vector2i = data.get_footprint()
	if footprint != Vector2i.ONE:
		_add_stat(&"", "Grundfläche", "%d × %d" % [footprint.x, footprint.y])


## Eine Kennwert-Zeile, optional mit der Ausbau-Vorschau hinter dem Wert.
## `preview` ist das Ergebnis eines der `_preview_*`-Helfer (leer = keine
## Vorschau, weil der Ausbau an diesem Kennwert nichts ändert).
func _add_stat(
	icon_id: StringName,
	caption: String,
	value: String,
	color: Color = UiTokens.COLOR_TEXT,
	preview: Dictionary = {}
) -> void:
	var row := UiBuild.stat_row(icon_id, caption, value, color)
	if not preview.is_empty():
		var next_label := UiBuild.label(String(preview["text"]))
		next_label.name = "Next"
		next_label.add_theme_color_override("font_color", preview["color"])
		row.add_child(next_label)
	_stats.add_child(row)


# --- Ausbau-Vorschau (HT-E16) ----------------------------------------------
# Drei Helfer statt einem, weil jeder Kennwert seine eigene Schreibweise hat
# (Rate, ganze Zahl, vorzeichenbehaftete Punkte). Alle liefern dasselbe: den
# Text der nächsten Stufe samt Farbe – oder nichts, wenn der Ausbau an diesem
# Kennwert nichts ändert. Eine Zeile „12 → 12" wäre nur Rauschen.

## Vorschau einer Rate ("12 /min" -> "→ 18 /min").
func _preview_rate(current: float, next: float) -> Dictionary:
	if is_equal_approx(current, next):
		return {}
	return _preview(UiFormat.rate_per_minute(next), next > current)


## Vorschau einer ganzen Zahl. `format` schreibt sie so, wie der Wert davor
## steht (z. B. "+%d" bei der gelieferten Staatskapazität); `higher_is_better`
## entscheidet über die Farbe – beim Kapazitätsbedarf ist mehr schlechter.
func _preview_int(
	current: int, next: int, format: String = "%d", higher_is_better: bool = true
) -> Dictionary:
	if next == current:
		return {}
	return _preview(format % next, (next > current) == higher_is_better)


## Vorschau eines vorzeichenbehafteten Wertes (Zufriedenheit).
func _preview_signed(current: float, next: float) -> Dictionary:
	if is_equal_approx(current, next):
		return {}
	return _preview(UiFormat.compact_signed(next), next > current)


## Der Vorschau-Eintrag: Pfeil plus Wert, grün wenn der Ausbau ihn verbessert,
## orange wenn er ihn verschlechtert.
func _preview(text: String, better: bool) -> Dictionary:
	return {
		"text": "%s %s" % [PREVIEW_ARROW, text],
		"color": UiTokens.COLOR_POSITIVE if better else UiTokens.COLOR_WARNING,
	}


## Leert einen Container sofort. `queue_free()` allein reicht nicht: die Knoten
## blieben bis zum Frame-Ende Kinder und würden neben den neuen Zeilen stehen –
## bei jedem Einnahmen-Tick einmal.
func _clear(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


## Ausbau-Aktion (HT-67). Der Button nennt immer den Preis; warum er gesperrt
## ist, steht in der Zeile darunter – so muss der Spieler nicht raten.
## Die Bau-Zeile: was gerade passiert, wie lange noch, und wie weit es ist. Beim
## Neubau steht das Gebäude noch gar nicht – dann sagt die Zeile das auch.
func _refresh_construction() -> void:
	if _building == null or not _building.is_under_construction():
		_construction_box.visible = false
		return

	_construction_box.visible = true
	_construction_label.text = (
		"Wird gebaut" if _building.is_new_build()
		else "Ausbau auf Stufe %d" % _building.pending_level
	)
	_construction_value.text = UiFormat.duration(_building.construction_remaining_seconds())
	# Der Balken läuft weich mit (`_process`), die Restzeit im Sekundentakt – ihr
	# Text ändert sich ohnehin nur einmal je Sekunde.
	_construction_bar.value = _building.construction_progress()


## Nur der Fortschrittsbalken, und nur solange gebaut wird: ein Sprung je Sekunde
## sähe auf einer 30-Sekunden-Strecke wie Ruckeln aus.
func _process(_delta: float) -> void:
	if not visible or _building == null or not _building.is_under_construction():
		return
	_construction_bar.value = _building.construction_progress()


func _refresh_upgrade(data: BuildingData) -> void:
	# An einem Gebäude wird immer nur ein Schritt gebaut (HT-E33) – solange einer
	# läuft, sagt der Button das, und die Bau-Zeile darüber trägt die Restzeit.
	if _building != null and _building.is_under_construction():
		_upgrade_button.text = "Im Bau"
		_upgrade_button.disabled = true
		_set_hint(_upgrade_hint, "", UiTokens.COLOR_TEXT_MUTED)
		return

	if not data.can_upgrade():
		_upgrade_button.text = "Höchste Stufe"
		_upgrade_button.disabled = true
		_set_hint(_upgrade_hint, "Stufe %d von %d erreicht." % [data.level, data.effective_max_level()], UiTokens.COLOR_TEXT_MUTED)
		return

	var price: float = BuildingCosts.upgrade_cost(data)
	var extra_capacity: int = data.capacity_cost_delta_for_next_level()
	_upgrade_button.text = "Ausbauen · %s" % UiFormat.compact_number(price)

	if not _economy.can_afford(price):
		_upgrade_button.disabled = true
		_set_hint(_upgrade_hint, "Nicht genug Geld.", UiTokens.COLOR_WARNING)
		return

	if extra_capacity > 0 and not _progression.has_capacity_for(extra_capacity):
		_upgrade_button.disabled = true
		_set_hint(_upgrade_hint, "Nicht genug Staatskapazität (+%d)." % extra_capacity, UiTokens.COLOR_WARNING)
		return

	_upgrade_button.disabled = false
	if extra_capacity > 0:
		_set_hint(_upgrade_hint, "Braucht danach +%d Staatskapazität." % extra_capacity, UiTokens.COLOR_TEXT_MUTED)
	else:
		_set_hint(_upgrade_hint, "", UiTokens.COLOR_TEXT_MUTED)


## Abriss-Aktion (HT-68). Einzigartige Gebäude (Rathaus, HT-E17) bekommen statt
## des Buttons den Grund zu sehen.
func _refresh_demolish(data: BuildingData) -> void:
	_demolish_button.visible = data.demolishable
	_demolish_locked_hint.visible = not data.demolishable
	if not data.demolishable:
		_set_hint(
			_demolish_locked_hint,
			"%s kann nicht abgerissen werden." % data.display_name,
			UiTokens.COLOR_TEXT_MUTED
		)


## Hinweiszeile setzen. Ohne Text verschwindet die Zeile ganz, damit keine leere
## Lücke zwischen den Buttons stehen bleibt.
func _set_hint(label: Label, text: String, color: Color) -> void:
	label.text = text
	label.visible = not text.is_empty()
	label.add_theme_color_override("font_color", color)


func _on_demolish_pressed() -> void:
	if _building == null:
		return
	var refund: float = BuildingCosts.build_cost(_building.data) * BuildingCosts.refund_ratio(_refund_ratio)
	if refund > 0.0:
		_refund_label.text = "Wirklich abreißen? Erstattung: %s" % UiFormat.compact_number(refund)
	else:
		_refund_label.text = "Wirklich abreißen? Es gibt keine Erstattung."
	_show_confirm(true)


func _show_confirm(active: bool) -> void:
	_actions.visible = not active
	_confirm_box.visible = active


func _on_building_changed(_cell: Vector2i) -> void:
	refresh()


func _on_resources_changed(_value: Variant) -> void:
	refresh()
