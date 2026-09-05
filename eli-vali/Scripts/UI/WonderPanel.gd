extends CanvasLayer
class_name WonderPanel
## Großprojekt-Panel (HT-131, Epic HT-E33 – Säule "Bauen", Präsentation).
##
## Modal wie Steuer-, Leaderboard- und Erfolge-Panel (gleiche Ebene 20):
## abdunkelnde Fläche + zentrierte `SheetPanel`-Karte, ein Tipp daneben, das
## Kreuz oder Escape schließen.
##
## Bewusst **nicht** in der Baukatalog-Schublade (HT-E48): dort steht, was man
## laufend baut. Ein Wonder baut man einmal, es kostet ein Vielfaches und dauert
## Minuten – es ist eine Entscheidung, keine Auswahl. Darum eine eigene Liste,
## in der jede Zeile die drei Fragen beantwortet, die vor dieser Entscheidung
## stehen: was bringt es, was kostet es, und was fehlt mir noch dafür.
##
## Gesperrte Großprojekte bleiben ausdrücklich sichtbar – mit ihrer Bedingung und
## dem Fortschritt dahin. Sie sind das Fern-Ziel; wer sie nicht sieht, arbeitet
## nicht darauf hin.
##
## Die Auswahl startet den ganz normalen Platzier-Modus (HT-65). Welcher
## `BuildController` das Signal bekommt, weiß das Panel nicht – das verdrahtet
## die `GameUi` (gleiches Muster wie die Baukatalog-Schublade).

## Der Spieler will dieses Großprojekt setzen: die `GameUi` startet damit den
## Platzier-Modus.
signal wonder_selected(data: WonderData)

## CanvasLayer-Ebene: wie die anderen Modals – es ist nie mehr als eines offen.
const LAYER: int = 20

## Mindestbreite der Dialogfläche (gleiche Größe wie die anderen Modals).
const MIN_WIDTH: int = 460

## Höhe, ab der die Liste scrollt statt weiter zu wachsen.
const LIST_MAX_HEIGHT: int = 420

## Takt, in dem die Restzeit eines laufenden Baus nachgezogen wird. Läuft nur,
## solange das Panel offen ist – geschlossen gibt es nichts nachzuziehen.
const TICK_SECONDS: float = 1.0

var _wonders: WonderLedger
var _economy: EconomyLedger

var _summary_label: Label
var _rows: VBoxContainer
var _tick: Timer

# id (StringName) -> die veränderlichen Knoten der Zeile, damit `refresh()` nur
# Texte und Werte tauscht, statt die Liste neu zu bauen.
var _row_nodes: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	visible = false

	_wonders = get_node("/root/WonderManager") as WonderLedger
	_economy = get_node_or_null("/root/EconomyManager") as EconomyLedger

	_build_ui()
	_create_rows()

	# Den Baubeginn muss niemand melden: solange das Panel offen ist, zieht der
	# Sekunden-Takt unten die Restzeit ohnehin nach.
	_wonders.wonder_completed.connect(_on_wonder_changed)

	_tick = Timer.new()
	_tick.name = "Tick"
	_tick.wait_time = TICK_SECONDS
	_tick.timeout.connect(refresh)
	add_child(_tick)

	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	close()
	# Sonst würde derselbe Druck durchfallen und das Pause-Menü aufmachen.
	get_viewport().set_input_as_handled()


# --- Öffnen / Schließen -----------------------------------------------------

## Öffnet das Panel.
func open() -> void:
	visible = true
	refresh()
	_tick.start()


## Schließt das Panel.
func close() -> void:
	visible = false
	_tick.stop()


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

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_MAX_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	_rows = UiBuild.vbox(UiTokens.SPACE_LG)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)
	head.add_child(UiBuild.icon(&"wonder", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Großprojekte", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	_summary_label = UiBuild.label("", &"ValueLabel")
	head.add_child(_summary_label)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


func _create_rows() -> void:
	for data in _wonders.get_all():
		_rows.add_child(_build_row(data))


## Eine Zeile: Icon + Name/Wirkung links, Zustand rechts, darunter der
## erklärende Satz und – wo es etwas zu warten gibt – ein Balken.
func _build_row(data: WonderData) -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_XS)
	box.name = "Row_%s" % data.id

	var top := UiBuild.hbox(UiTokens.SPACE_MD)
	box.add_child(top)

	var icon := UiBuild.icon(&"wonder", 24, UiTokens.COLOR_TEXT_MUTED)
	top.add_child(icon)

	var texts := UiBuild.vbox(0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(texts)

	var name_label := UiBuild.label(data.display_name)
	name_label.name = "Name"
	texts.add_child(name_label)

	# Die Wirkung steht fest und ändert sich nie – sie darf beim Aufbau bleiben.
	var effect_label := UiBuild.label(data.effect_text(), &"MutedLabel")
	effect_label.name = "Effect"
	texts.add_child(effect_label)

	var value_label := UiBuild.label("", &"ValueLabel")
	value_label.name = "Value"
	top.add_child(value_label)

	var build_button := UiBuild.primary_button("Bauen")
	build_button.name = "Build"
	build_button.pressed.connect(_on_build_pressed.bind(data))
	top.add_child(build_button)

	var detail_label := UiBuild.label("", &"MutedLabel")
	detail_label.name = "Detail"
	box.add_child(detail_label)

	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, UiTokens.SPACE_XS)
	box.add_child(bar)

	_row_nodes[data.id] = {
		"icon": icon,
		"value": value_label,
		"button": build_button,
		"detail": detail_label,
		"bar": bar,
	}
	return box


# --- Zustand ---------------------------------------------------------------

func _on_wonder_changed(_id: StringName) -> void:
	refresh()


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


## Der Bauen-Button einer Zeile: das Panel schließt und der Platzier-Modus
## beginnt. Ob die Zelle passt, das Geld reicht und die Kapazität da ist,
## entscheidet wie bei jedem anderen Gebäude der `BuildController`.
func _on_build_pressed(data: WonderData) -> void:
	close()
	wonder_selected.emit(data)


## Zieht Kopfzeile und alle Zeilen am aktuellen Stand nach. Läuft auch im
## geschlossenen Zustand mit, damit beim Öffnen nichts nachflackert (gleiches
## Muster wie `AchievementPanel.refresh()`).
func refresh() -> void:
	var all := _wonders.get_all()
	var done: int = 0
	for data in all:
		if _wonders.is_completed(data.id):
			done += 1
	_summary_label.text = UiFormat.ratio(done, all.size())

	for data in all:
		_refresh_row(data)


func _refresh_row(data: WonderData) -> void:
	var nodes: Dictionary = _row_nodes.get(data.id, {})
	if nodes.is_empty():
		return

	var icon := nodes["icon"] as TextureRect
	var value_label := nodes["value"] as Label
	var button := nodes["button"] as Button
	var detail_label := nodes["detail"] as Label
	var bar := nodes["bar"] as ProgressBar

	# Vier Zustände, und in jedem sagt die Zeile genau eine Sache: es steht, es
	# wird gebaut, du kannst es bauen, oder dir fehlt noch etwas dafür.
	if _wonders.is_completed(data.id):
		icon.modulate = UiTokens.COLOR_ACCENT
		value_label.text = "Fertig"
		value_label.add_theme_color_override("font_color", UiTokens.COLOR_ACCENT)
		detail_label.text = "Wirkung aktiv."
		button.visible = false
		bar.visible = false
		return

	if _wonders.is_building(data.id):
		icon.modulate = UiTokens.COLOR_WARNING
		value_label.text = UiFormat.duration(_wonders.remaining_seconds(data.id))
		value_label.add_theme_color_override("font_color", UiTokens.COLOR_WARNING)
		detail_label.text = "Im Bau."
		button.visible = false
		bar.visible = true
		bar.value = _wonders.progress(data.id)
		return

	if not is_available(data, _wonders, _state_level()):
		icon.modulate = UiTokens.COLOR_TEXT_MUTED
		value_label.text = ""
		detail_label.text = "Noch gesperrt: %s." % data.unlock_text()
		button.visible = false
		bar.visible = true
		bar.value = _wonders.unlock_progress(data.id)
		return

	var cost: float = BuildingCosts.build_cost(data)
	var affordable: bool = _economy == null or _economy.can_afford(cost)
	icon.modulate = UiTokens.COLOR_TEXT
	value_label.text = UiFormat.compact_number(cost)
	value_label.add_theme_color_override(
		"font_color", UiTokens.COLOR_TEXT if affordable else UiTokens.COLOR_NEGATIVE
	)
	# Der Preis steht rechts, die Zeit darunter: beides zusammen ist der Einsatz.
	detail_label.text = "Bauzeit %s · %d Staatskapazität" % [
		UiFormat.duration(data.build_seconds()), BuildingCosts.capacity_cost(data)
	]
	# Bewusst auch ohne Geld anwählbar: der Platzier-Modus zeigt dann, was fehlt –
	# ein toter Button würde denselben Grund verschweigen.
	button.visible = true
	bar.visible = false


func _state_level() -> int:
	var state := get_node_or_null("/root/GameManager") as GameState
	return state.state_level if state != null else 1


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Darf dieses Großprojekt jetzt gesetzt werden? Beide Bedingungen zusammen:
## das Mindest-Staatslevel jedes Gebäudetyps (`unlock_level`, mit Skill-Boni) und
## die eigene Bedingung der `WonderData`.
##
## Dieselbe Frage beantwortet der `BuildController` beim Platzieren; hier steht
## sie, weil das Panel sie **vor** dem Platzieren stellt – und beide Antworten
## kommen aus denselben zwei Quellen, nicht aus zwei Regeln.
static func is_available(data: WonderData, wonders: WonderLedger, state_level: int) -> bool:
	if data == null or wonders == null:
		return false
	if BuildingCosts.unlock_level(data) > state_level:
		return false
	return wonders.is_unlocked(data.id)
