extends CanvasLayer
class_name SkillTreeUI
## Skill-Tree als Vollbild-Overlay (HT-70, Epic HT-E18; Säule "Wissen").
##
## Löst die provisorische Liste aus HT-43 ab: eine abgedunkelte Vollbildfläche
## mit einer Karte je Skill (`SkillCard`), im Kopf der aktuelle Wissens- und
## Geldstand.
##
## Ab HT-143 ein echtes **Baum-Layout** statt eines Fließ-Containers: Spalte =
## Tiefe im Baum, Zeile = Bahn innerhalb des Astes, dazwischen gezeichnete
## Voraussetzungs- und Ausschluss-Kanten (`SkillTreeEdges`). Die Rasterrechnung
## selbst steckt als reiner Helfer im `SkillLedger` (`layout_slots`) und ist dort
## ohne Szene getestet – hier liegt nur das Setzen und Zeichnen.
##
## Der Baum ist größer als der Bildschirm, deshalb: **Pan** über den
## `ScrollContainer` (zieht auf dem Handy mit dem Finger mit), **Zoom** über zwei
## Buttons in Touch-Größe im Kopf und zusätzlich Strg + Mausrad am Desktop.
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

## Abstände im Baum-Raster (HT-143). Die Spaltenbreite ergibt sich aus
## `SkillCard.CARD_WIDTH`, die Zeilenhöhe aus der höchsten Karte.
const COLUMN_GAP: int = 48
const ROW_GAP: int = 16

## Zoom-Grenzen und Schrittweite der beiden Zoom-Buttons (HT-143).
const MIN_ZOOM: float = 0.4
const MAX_ZOOM: float = 1.4
const ZOOM_STEP: float = 0.15

## Takt, in dem die Karten während eines laufenden Forschungsprojekts
## nachgezogen werden (Sekunden, HT-142). Der Balken braucht keine 60 fps.
const RESEARCH_REFRESH_SECONDS: float = 1.0

var _game_state: GameState
var _skills: SkillLedger

var _scroll: ScrollContainer
var _sizer: Control
var _zoom_root: Control
var _canvas: Control
var _edges: SkillTreeEdges
var _knowledge_chip: KitStatChip
var _money_chip: KitStatChip
var _cards: Array[SkillCard] = []

# Aktueller Zoom des Baums; 1.0 = Karten in ihrer normalen Größe.
var _zoom: float = 1.0

# Zeilenhöhe des Rasters, aus der höchsten Karte abgeleitet (siehe `_layout_cards`).
var _row_height: float = 0.0

var _research_timer: Timer


func _ready() -> void:
	layer = LAYER
	visible = false

	_game_state = get_node("/root/GameManager") as GameState
	_skills = get_node("/root/SkillManager") as SkillLedger

	_build_ui()
	_create_cards()

	_skills.skill_purchased.connect(_on_skill_purchased)
	_skills.research_started.connect(_on_skill_purchased)
	_game_state.money_changed.connect(_on_resources_changed)
	_game_state.knowledge_changed.connect(_on_resources_changed)

	# Ein laufendes Forschungsprojekt (HT-142) ändert nichts, was ein Signal
	# feuert – der Balken braucht daher einen eigenen, langsamen Takt.
	_research_timer = Timer.new()
	_research_timer.name = "ResearchRefresh"
	_research_timer.wait_time = RESEARCH_REFRESH_SECONDS
	_research_timer.autostart = true
	add_child(_research_timer)
	_research_timer.timeout.connect(_on_research_refresh)

	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _handle_wheel_zoom(event):
		return

	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == TOGGLE_KEY:
		toggle()
		get_viewport().set_input_as_handled()
	elif visible and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


## Strg + Mausrad zoomt den Baum (HT-143) – der Desktop-Weg neben den Buttons.
## Ohne Strg bleibt das Rad beim Scrollen, sonst käme man nicht mehr durch den
## Baum. Gibt zurück, ob das Ereignis verbraucht wurde.
func _handle_wheel_zoom(event: InputEvent) -> bool:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or not button.ctrl_pressed:
		return false

	if button.button_index == MOUSE_BUTTON_WHEEL_UP:
		set_zoom(_zoom + ZOOM_STEP)
	elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		set_zoom(_zoom - ZOOM_STEP)
	else:
		return false

	get_viewport().set_input_as_handled()
	return true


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

	# Beide Achsen scrollbar: der Baum ist ab HT-140 breiter **und** höher als der
	# Bildschirm. Godots ScrollContainer zieht mit dem Finger von selbst mit, das
	# deckt das Pan auf dem Handy ab (HT-143).
	_scroll = ScrollContainer.new()
	_scroll.name = "TreeScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_scroll)

	# Drei Ebenen, und die Reihenfolge ist wichtig:
	#  - `_sizer` hängt direkt im ScrollContainer und meldet über seine
	#    Mindestgröße, wie groß der Scrollbereich ist (Baumgröße × Zoom).
	#  - `_zoom_root` wird skaliert. Es liegt bewusst **nicht** direkt im
	#    Container: ein `Container` setzt Rotation und Skalierung seiner direkten
	#    Kinder bei jedem Layout-Durchlauf zurück, der Zoom wäre also sofort
	#    wieder weg. `_sizer` ist ein einfaches `Control` und lässt ihn stehen.
	#  - `_canvas` trägt Kanten und Karten in ihrer normalen Größe.
	_sizer = Control.new()
	_sizer.name = "TreeSizer"
	_scroll.add_child(_sizer)

	_zoom_root = Control.new()
	_zoom_root.name = "ZoomRoot"
	_sizer.add_child(_zoom_root)

	_canvas = Control.new()
	_canvas.name = "TreeCanvas"
	_zoom_root.add_child(_canvas)

	# Die Kanten liegen **unter** den Karten und dürfen keine Klicks abfangen.
	_edges = SkillTreeEdges.new()
	_edges.name = "Edges"
	_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edges.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(_edges)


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

	# Zoom-Buttons in Touch-Größe (HT-143): das Pan macht der ScrollContainer mit
	# dem Finger von selbst, fürs Zoomen braucht es eine antippbare Fläche.
	var zoom_out := UiBuild.icon_button(&"chevron_down")
	zoom_out.name = "ZoomOutButton"
	zoom_out.tooltip_text = "Baum verkleinern"
	zoom_out.pressed.connect(func() -> void: set_zoom(_zoom - ZOOM_STEP))
	head.add_child(zoom_out)

	var zoom_in := UiBuild.icon_button(&"chevron_up")
	zoom_in.name = "ZoomInButton"
	zoom_in.tooltip_text = "Baum vergrößern"
	zoom_in.pressed.connect(func() -> void: set_zoom(_zoom + ZOOM_STEP))
	head.add_child(zoom_in)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


func _create_cards() -> void:
	for data in _skills.get_all():
		var card: SkillCard = CARD_SCENE.instantiate()
		card.name = "Card_%s" % data.id
		_canvas.add_child(card)
		card.setup(data, _skills)
		card.buy_pressed.connect(_on_buy_pressed)
		_cards.append(card)

	# Aufgeschoben: die Karten kennen ihre Mindesthöhe erst, wenn ihre Labels
	# einmal umgebrochen sind – und daraus folgt die Zeilenhöhe des Rasters.
	_layout_cards.call_deferred()


# --- Baum-Layout (HT-143) ---------------------------------------------------

## Setzt jede Karte auf ihren Rasterplatz, spannt die Zeichenfläche darauf auf
## und lässt die Kanten neu zeichnen. Spalte = Tiefe im Baum, Zeile = Bahn
## innerhalb des Astes – die Rechnung dazu steht als reiner Helfer im
## `SkillLedger` (`layout_slots`) und ist dort ohne Szene getestet.
func _layout_cards() -> void:
	if _cards.is_empty():
		return

	var slots: Dictionary = _skills.get_layout_slots()

	# Eine gemeinsame Zeilenhöhe für alle: ein Raster mit unterschiedlich hohen
	# Zeilen wäre kein Raster mehr, und die Kanten träfen die Karten nicht.
	_row_height = 0.0
	for card in _cards:
		_row_height = maxf(_row_height, card.get_combined_minimum_size().y)

	var columns: int = 0
	var rows: int = 0
	for card in _cards:
		var slot: Vector2i = slots.get(card.get_data().id, Vector2i.ZERO)
		card.position = _slot_origin(slot)
		card.size = Vector2(SkillCard.CARD_WIDTH, _row_height)
		columns = maxi(columns, slot.x + 1)
		rows = maxi(rows, slot.y + 1)

	var canvas_size := Vector2(
		columns * SkillCard.CARD_WIDTH + maxi(columns - 1, 0) * COLUMN_GAP,
		rows * _row_height + maxi(rows - 1, 0) * ROW_GAP
	)
	_canvas.custom_minimum_size = canvas_size
	_canvas.size = canvas_size
	_edges.size = canvas_size

	_rebuild_edges(slots)
	_apply_zoom()


## Linke obere Ecke eines Rasterplatzes.
func _slot_origin(slot: Vector2i) -> Vector2:
	return Vector2(
		slot.x * (SkillCard.CARD_WIDTH + COLUMN_GAP),
		slot.y * (_row_height + ROW_GAP)
	)


## Anschlusspunkt an der rechten bzw. linken Kante eines Rasterplatzes, auf
## halber Höhe – dort setzen die Kanten an.
func _slot_anchor(slot: Vector2i, at_right: bool) -> Vector2:
	var origin := _slot_origin(slot)
	return Vector2(
		origin.x + (SkillCard.CARD_WIDTH if at_right else 0.0),
		origin.y + _row_height * 0.5
	)


## Baut die Linien-Segmente: je Voraussetzung eine Kante von der rechten Kante
## des Vorgängers zur linken des Nachfolgers, je Ausschluss eine Klammer links
## neben den beiden Seiten der Weiche (HT-141).
func _rebuild_edges(slots: Dictionary) -> void:
	var edges: Array = []

	for data in _skills.get_all():
		if not slots.has(data.id):
			continue
		var target: Vector2i = slots[data.id]

		for required_id in data.requires:
			if not slots.has(required_id):
				continue
			edges.append({
				"from": _slot_anchor(slots[required_id], true),
				"to": _slot_anchor(target, false),
				"kind": SkillTreeEdges.KIND_REQUIRES,
			})

		for excluded_id in data.excludes:
			if not slots.has(excluded_id):
				continue
			edges.append({
				"from": _slot_anchor(target, false),
				"to": _slot_anchor(slots[excluded_id], false),
				"kind": SkillTreeEdges.KIND_EXCLUDES,
			})

	_edges.set_edges(edges)


# --- Zoom (HT-143) ----------------------------------------------------------

## Aktueller Zoom des Baums.
func get_zoom() -> float:
	return _zoom


## Setzt den Zoom, geklemmt auf `[MIN_ZOOM, MAX_ZOOM]`. Öffentlich, damit die
## Zoom-Buttons, das Mausrad und ein Test denselben Weg nehmen.
func set_zoom(value: float) -> void:
	_zoom = clampf(value, MIN_ZOOM, MAX_ZOOM)
	_apply_zoom()


## Skaliert die Zoom-Ebene und zieht die Größe des Scrollbereichs mit – ohne das
## zweite würde der Scrollbereich nicht zum sichtbaren Bild passen.
func _apply_zoom() -> void:
	_zoom_root.scale = Vector2(_zoom, _zoom)
	_zoom_root.size = _canvas.size
	_sizer.custom_minimum_size = _canvas.size * _zoom


# --- Zustand ---------------------------------------------------------------

func _on_buy_pressed(id: StringName) -> void:
	_skills.purchase(id)


func _on_skill_purchased(_id: StringName) -> void:
	refresh()


func _on_resources_changed(_value: float) -> void:
	refresh()


## Zieht nur nach, wenn wirklich etwas läuft – sonst würde der Baum jede Sekunde
## grundlos neu gezeichnet.
func _on_research_refresh() -> void:
	for card in _cards:
		if _skills.is_researching(card.get_data().id):
			refresh()
			return


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


## Zieht Kopfzeile und alle Karten am aktuellen Stand nach. Läuft auch im
## geschlossenen Zustand mit – die Karten sind wenige, und beim Öffnen soll
## nichts nachflackern.
func refresh() -> void:
	_knowledge_chip.set_value(UiFormat.compact_number(_game_state.knowledge))
	_money_chip.set_value(UiFormat.compact_number(_game_state.money))
	for card in _cards:
		card.refresh()
