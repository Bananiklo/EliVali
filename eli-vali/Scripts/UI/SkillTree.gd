extends CanvasLayer
class_name SkillTreeUI
## Skill-Tree als Vollbild-Overlay (Epic HT-E41; Säule "Wissen").
##
## Der Baum ist laut Game-DNA der Grund weiterzuspielen – vorher war er der
## unübersichtlichste Bildschirm im Spiel: 35 Karten auf einer Fläche, deutlich
## größer als der Bildschirm, mitten hineingezoomt. Drei Dinge lösen das:
##
##  - **Reiter je Ast (HT-160)**: „Alle" bleibt die Gesamtsicht, daneben je Ast
##    ein eigener, kleiner Baum. Welche Reiter es gibt, sagen die Daten
##    (`SkillData.branch`) – nicht eine Liste in dieser Datei. Jeder Reiter zeigt
##    „gekauft / gesamt" und einen Punkt, wenn dort etwas bezahlbar ist.
##  - **Navigation (HT-161)**: beim Öffnen wird **eingepasst**, statt mitten im
##    Baum zu starten. Ziehen mit Maus oder Finger bewegt die Fläche direkt
##    (kein Scrollbalken-Gefühl), Mausrad und Pinch zoomen auf den Punkt unter
##    dem Zeiger, ein Doppeltipp oder der Einpassen-Knopf holen die Übersicht
##    zurück. Bei kleinem Zoom reduzieren sich die Karten auf Icon, Name und
##    Ast-Farbe, statt unleserlich zu werden.
##  - **Einstieg (HT-163)**: eine Empfehlungs-Zeile nennt den sinnvollsten Kauf
##    und springt hin; drei Filter blenden auf „nur verfügbar" oder „nur
##    bezahlbar" ein. Die Regel dahinter steht im `SkillLedger`, nicht hier.
##
## Reiter, Filter und ein weggeklickter Hinweis liegen in den `Settings`: sie
## gehören zum Spieler, nicht zum Staat, und sollen einen Neustart überleben.
##
## Aufbau der Zeichenfläche: `_viewport` ist ein zuschneidendes `Control`,
## darin liegt `_canvas` mit Kanten und Karten. Position und Skalierung von
## `_canvas` sind das Pan und der Zoom – bewusst kein `ScrollContainer` mehr, der
## kann weder auf den Finger zoomen noch frei ziehen.
##
## Zu erreichen über den Skills-Button im HUD und weiterhin über F4; Escape,
## das Kreuz oder ein Tipp neben die Fläche schließen wieder.

## Taste zum Ein-/Ausblenden.
const TOGGLE_KEY := KEY_F4

## CanvasLayer-Ebene: über allen Spiel-Panels, unter Toasts (100) und
## DebugOverlay (128).
const LAYER: int = 50

const CARD_SCENE: PackedScene = preload("res://Scenes/UI/SkillCard.tscn")

## Abstände im Baum-Raster (HT-143). Die Spaltenbreite ergibt sich aus
## `SkillCard.CARD_WIDTH`, die Zeilenhöhe aus der höchsten Karte.
const COLUMN_GAP: int = 56
const ROW_GAP: int = 16

## Zoom-Grenzen und Schrittweite der Zoom-Wege (Mausrad, Pinch).
## `MIN_ZOOM` liegt bewusst tief: ein Baum mit 35 Karten muss als Ganzes auf den
## Bildschirm passen, sonst ist die Übersicht keine.
const MIN_ZOOM: float = 0.25
const MAX_ZOOM: float = 1.4
const ZOOM_STEP: float = 0.15

## Unterhalb dieses Zooms schalten die Karten auf Icon + Ast-Farbe um (HT-161).
## Darunter wäre der Fließtext ohnehin nicht mehr zu lesen.
const COMPACT_ZOOM: float = 0.55

## Sicherheitsabstand unter `COMPACT_ZOOM`, auf den ein eingepasster Baum in der
## Übersichts-Darstellung gedeckelt wird. Ohne ihn könnte das Einpassen zwischen
## beiden Darstellungen hin- und herspringen: die Übersicht ist flacher, erlaubt
## also einen größeren Zoom – und der schaltete die Übersicht sofort wieder ab.
const COMPACT_ZOOM_MARGIN: float = 0.02

## Zeilenhöhe des Rasters in der Übersichts-Darstellung. Bewusst eine Konstante
## statt der gemessenen Kartenhöhe: in der Übersicht steht auf einer Karte nur
## noch die Kopfzeile, und der Baum wird dadurch so viel flacher, dass er
## überhaupt erst als Ganzes auf den Bildschirm passt.
const COMPACT_ROW_HEIGHT: float = 56.0

## Luft zwischen eingepasstem Baum und Rand der Zeichenfläche.
const FIT_PADDING: float = 24.0

## Zwei Tipps innerhalb dieser Zeit und dieses Abstands gelten als Doppeltipp
## und passen den Baum ein (HT-161).
const DOUBLE_TAP_SECONDS: float = 0.35
const DOUBLE_TAP_SLOP: float = 24.0

## Takt, in dem die Karten während eines laufenden Forschungsprojekts
## nachgezogen werden (Sekunden, HT-142). Der Balken braucht keine 60 fps.
const RESEARCH_REFRESH_SECONDS: float = 1.0

## Reiter-Schlüssel der Gesamtsicht. Bewusst der leere Ast: so ist „Alle" kein
## Sonderfall in den Daten, sondern schlicht „kein Ast gewählt".
const TAB_ALL: StringName = &""

## Filter über die gezeigten Karten (HT-163). Die Zahlen landen in den
## `Settings`, deshalb sind sie hier festgeschrieben.
enum Filter { ALL, AVAILABLE, AFFORDABLE }

var _game_state: GameState
var _skills: SkillLedger
var _settings: SettingsStore

var _tab_row: HBoxContainer
var _tab_buttons: Dictionary = {}          # branch (StringName) -> Button
var _filter_buttons: Dictionary = {}       # Filter -> Button
var _hint_row: HBoxContainer
var _hint_label: Label
var _hint_jump: Button
var _viewport: Control
var _canvas: Control
var _edges: SkillTreeEdges
var _knowledge_chip: KitStatChip
var _money_chip: KitStatChip
var _cards: Array[SkillCard] = []
var _cards_by_id: Dictionary = {}          # id (StringName) -> SkillCard

var _branch: StringName = TAB_ALL
# Bewusst `int` und nicht `Filter`: der Wert kommt aus den Einstellungen und
# damit aus einer JSON-Zahl - eine Zuweisung von dort auf einen Enum-Typ wäre
# eine Lüge über die Herkunft. Die `Filter`-Konstanten bleiben die Quelle.
var _filter: int = Filter.ALL
var _hint_hidden: bool = false

# Rasterplätze des aktuellen Reiters: id -> Vector2i(spalte, zeile). Gemerkt,
# damit ein Filterwechsel nur die Kanten neu zeichnen muss und nicht das ganze
# Layout - `refresh()` läuft im Sekundentakt mit.
var _slots: Dictionary = {}

# Zoom und Verschiebung der Zeichenfläche. `_pan` ist die Position von `_canvas`
# innerhalb von `_viewport`, in Bildschirm-Pixeln.
var _zoom: float = 1.0
var _pan: Vector2 = Vector2.ZERO

# Zeilenhöhe des Rasters, aus der höchsten Karte abgeleitet (siehe `_layout_cards`).
var _row_height: float = 0.0

# Übersichts-Darstellung: Karten auf Icon + Ast-Farbe reduziert, Raster flacher.
var _compact: bool = false

# Laufende Zeigergeste: gedrückt gehalten und wie weit schon gezogen.
var _dragging: bool = false
# Aktive Berührungen (Finger-Index -> Position) für Pan und Pinch (HT-161).
var _touches: Dictionary = {}
var _pinch_distance: float = 0.0
var _last_tap_time: float = 0.0
var _last_tap_position: Vector2 = Vector2.ZERO

var _research_timer: Timer


func _ready() -> void:
	layer = LAYER
	visible = false

	_game_state = get_node("/root/GameManager") as GameState
	_skills = get_node("/root/SkillManager") as SkillLedger
	_settings = get_node_or_null("/root/Settings") as SettingsStore

	_restore_preferences()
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


## Holt Reiter, Filter und den Zustand der Empfehlungs-Zeile aus den Einstellungen
## (HT-160/HT-163). Ohne `Settings`-Autoload gelten die Voreinstellungen.
func _restore_preferences() -> void:
	if _settings == null:
		return
	_branch = StringName(_settings.get_value(SettingsStore.KEY_SKILL_TAB, ""))
	_filter = clampi(int(_settings.get_value(SettingsStore.KEY_SKILL_FILTER, 0)), 0, Filter.size() - 1)
	_hint_hidden = bool(_settings.get_value(SettingsStore.KEY_SKILL_HINT_HIDDEN, false))


func _remember(key: StringName, value: Variant) -> void:
	if _settings != null:
		_settings.set_value(key, value)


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


## Öffnet den Skill-Tree und passt den Baum ein (HT-161) – der erste Eindruck
## ist die Übersicht, nicht ein Ausschnitt.
func open() -> void:
	visible = true
	_rebuild_view()
	fit_to_view.call_deferred()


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

	var content := UiBuild.vbox(UiTokens.SPACE_MD)
	sheet.add_child(content)

	content.add_child(_build_header())
	content.add_child(_build_tab_row())
	content.add_child(_build_control_row())
	content.add_child(UiBuild.divider())
	content.add_child(_build_viewport())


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

	var fit_button := UiBuild.secondary_button("Einpassen")
	fit_button.name = "FitButton"
	fit_button.tooltip_text = "Den ganzen Baum wieder auf den Bildschirm holen"
	fit_button.pressed.connect(fit_to_view)
	head.add_child(fit_button)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


## Reiter je Ast plus „Alle" (HT-160). Welche Äste es gibt, kommt aus den Daten –
## ein neuer Ast in `Data/Skills/` bekommt hier ohne Codeänderung seinen Reiter.
## Die Zeile scrollt waagerecht, damit sie auf schmalen Geräten nicht umbricht.
func _build_tab_row() -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.name = "TabScroll"
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)

	_tab_row = UiBuild.hbox(UiTokens.SPACE_SM)
	_tab_row.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(_tab_row)

	_add_tab(TAB_ALL, "Alle", &"skills")
	for branch in _skills.get_branches():
		_add_tab(branch, SkillLedger.branch_label(branch), SkillLedger.branch_icon(branch))

	return scroll


func _add_tab(branch: StringName, label: String, icon_id: StringName) -> void:
	var button := UiBuild.secondary_button(label, icon_id)
	button.name = "Tab_%s" % (String(branch) if branch != TAB_ALL else "all")
	button.toggle_mode = true
	button.pressed.connect(_on_tab_pressed.bind(branch))
	_tab_row.add_child(button)
	_tab_buttons[branch] = button


## Filter und Empfehlung (HT-163) in **einer** Zeile: links, wonach gefiltert
## wird, rechts der Vorschlag, was als Nächstes dran wäre.
##
## Bewusst nebeneinander statt untereinander: jede Kopfzeile geht dem Baum
## verloren, und der Baum ist der Grund, warum man hier ist. Auf 720 Pixel Höhe
## macht eine gesparte Zeile den Unterschied zwischen Übersicht und Ausschnitt.
func _build_control_row() -> HBoxContainer:
	var row := UiBuild.hbox(UiTokens.SPACE_SM)

	row.add_child(UiBuild.label("Zeigen:", &"MutedLabel"))
	_add_filter(row, Filter.ALL, "Alles")
	_add_filter(row, Filter.AVAILABLE, "Nur verfügbar")
	_add_filter(row, Filter.AFFORDABLE, "Nur bezahlbar")

	_hint_row = UiBuild.hbox(UiTokens.SPACE_SM)
	_hint_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_hint_row)

	_hint_label = UiBuild.label("")
	# Kürzen statt umbrechen: die Zeile darf nicht wachsen, sonst schrumpft der
	# Baum. Der volle Satz steht im Tooltip.
	#
	# Das Label füllt den Rest der Zeile selbst, statt von einem `spacer` nach
	# rechts geschoben zu werden: mit gekürztem Text meldet ein Label nur noch
	# die Breite der Auslassungspunkte als Mindestgröße – der Platzhalter bekäme
	# alles, das Label nichts.
	_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_label.mouse_filter = Control.MOUSE_FILTER_PASS
	_hint_row.add_child(_hint_label)

	_hint_jump = UiBuild.secondary_button("Hinspringen")
	_hint_jump.pressed.connect(_on_jump_pressed)
	_hint_row.add_child(_hint_jump)

	# Die Empfehlung ist Hilfe, kein Zwang (HT-163): sie lässt sich wegklicken,
	# und das bleibt so.
	var dismiss := UiBuild.icon_button(&"close")
	dismiss.tooltip_text = "Empfehlung ausblenden"
	dismiss.pressed.connect(_on_hint_dismissed)
	_hint_row.add_child(dismiss)

	return row


func _add_filter(row: HBoxContainer, mode: int, label: String) -> void:
	var button := UiBuild.secondary_button(label)
	button.name = "Filter_%d" % mode
	button.toggle_mode = true
	button.pressed.connect(_on_filter_pressed.bind(mode))
	row.add_child(button)
	_filter_buttons[mode] = button


## Die Zeichenfläche: ein zuschneidendes `Control`, darin die verschiebbare und
## skalierbare `_canvas`. Alles Ziehen und Zoomen läuft über `_gui_input` dieses
## Knotens – die Karten lassen Gesten durch (`MOUSE_FILTER_PASS`), nur ihre
## Knöpfe fangen einen Tipp ab.
func _build_viewport() -> Control:
	_viewport = Control.new()
	_viewport.name = "TreeViewport"
	_viewport.clip_contents = true
	_viewport.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_viewport.gui_input.connect(_on_viewport_input)
	_viewport.resized.connect(_on_viewport_resized)

	_canvas = Control.new()
	_canvas.name = "TreeCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_viewport.add_child(_canvas)

	# Die Kanten liegen **unter** den Karten und dürfen keine Klicks abfangen.
	_edges = SkillTreeEdges.new()
	_edges.name = "Edges"
	_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_edges)

	return _viewport


func _create_cards() -> void:
	for data in _skills.get_all():
		var card: SkillCard = CARD_SCENE.instantiate()
		card.name = "Card_%s" % data.id
		_canvas.add_child(card)
		card.setup(data, _skills)
		card.buy_pressed.connect(_on_buy_pressed)
		_cards.append(card)
		_cards_by_id[data.id] = card

	# Aufgeschoben: die Karten kennen ihre Mindesthöhe erst, wenn ihre Labels
	# einmal umgebrochen sind – und daraus folgt die Zeilenhöhe des Rasters.
	_rebuild_view.call_deferred()
	fit_to_view.call_deferred()


# --- Sicht: Reiter, Filter, Layout ------------------------------------------

## Baut die Sicht neu auf: welche Karten gehören in den aktuellen Reiter, welche
## überstehen den Filter, wo liegen sie, welche Kanten gehören dazu. Einziger
## Weg, über den sich die Darstellung ändert – Reiter, Filter, Kauf und
## Kassenlage laufen alle hier zusammen.
func _rebuild_view() -> void:
	if _cards.is_empty():
		return

	for card in _cards:
		card.refresh()
		card.visible = _passes_view(card.get_data())

	_layout_cards()
	_rebuild_edges()
	_refresh_controls()
	_refresh_hint()
	_refresh_resources()


## Gehört ein Skill in die aktuelle Sicht? Ast **und** Filter müssen passen.
## Die Zugehörigkeit kommt allein aus `SkillData.branch` (HT-160).
func _passes_view(data: SkillData) -> bool:
	if _branch != TAB_ALL and data.branch != _branch:
		return false

	match _filter:
		Filter.AVAILABLE:
			return _is_available(data.id)
		Filter.AFFORDABLE:
			return _skills.get_status(data.id) == SkillLedger.Status.PURCHASABLE
		_:
			return true


## „Verfügbar" heißt: die Voraussetzungen sind erfüllt, keine Weiche sperrt ihn,
## und er ist noch offen. Ob das Geld reicht, ist eine andere Frage – dafür gibt
## es den dritten Filter.
func _is_available(id: StringName) -> bool:
	if _skills.is_purchased(id) or _skills.is_blocked(id):
		return false
	return _skills.requirements_met(id)


## Setzt jede sichtbare Karte auf ihren Rasterplatz und lässt die Kanten neu
## zeichnen. Spalte = Tiefe im Baum, Zeile = Bahn – die Rechnung dazu steht als
## reiner Helfer im `SkillLedger` (`layout_slots`) und ist dort ohne Szene
## getestet.
##
## Gerechnet wird immer über die Karten des Reiters, **nicht** über die vom
## Filter übrig gelassenen: sonst spränge der Baum bei jedem Filterwechsel
## durcheinander. Der Filter bestimmt nur, was man sieht – und worauf eingepasst
## wird.
func _layout_cards() -> void:
	_slots = _skills.get_layout_slots_for(_branch_skills())

	# Eine gemeinsame Zeilenhöhe für alle: ein Raster mit unterschiedlich hohen
	# Zeilen wäre kein Raster mehr, und die Kanten träfen die Karten nicht.
	if _compact:
		_row_height = COMPACT_ROW_HEIGHT
	else:
		_row_height = 0.0
		for card in _cards:
			_row_height = maxf(_row_height, card.get_combined_minimum_size().y)

	var columns: int = 0
	var rows: int = 0
	for card in _cards:
		var id: StringName = card.get_data().id
		if not _slots.has(id):
			continue
		var slot: Vector2i = _slots[id]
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


## Die Skills des aktuellen Reiters in Anzeige-Reihenfolge.
func _branch_skills() -> Array[SkillData]:
	return _skills.get_all() if _branch == TAB_ALL else _skills.get_branch(_branch)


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


## Baut die Linien-Segmente: je Voraussetzung eine Kante in der Farbe des
## Zielastes, je Ausschluss eine Klammer links neben den beiden Seiten der Weiche
## (HT-141). Führt eine Voraussetzung aus einem Ast, der im aktuellen Reiter gar
## nicht sichtbar ist, wird daraus ein Stummel mit Punkt am Kartenrand (HT-160) –
## der Hinweis „hier hängt noch etwas dran" statt einer Linie ins Nichts.
##
## Gezeichnet werden nur Kanten zwischen Karten, die der Filter übrig gelassen
## hat: eine Linie zu einer ausgeblendeten Karte wäre irreführend.
func _rebuild_edges() -> void:
	var edges: Array = []

	for data in _branch_skills():
		if not _slots.has(data.id) or not _is_card_visible(data.id):
			continue
		var target: Vector2i = _slots[data.id]

		for required_id in data.requires:
			var required := _skills.get_data(required_id)
			if _slots.has(required_id) and _is_card_visible(required_id):
				edges.append({
					"from": _slot_anchor(_slots[required_id], true),
					"to": _slot_anchor(target, false),
					"kind": SkillTreeEdges.KIND_REQUIRES,
					"color": UiTokens.branch_color(data.branch),
				})
			else:
				edges.append({
					"from": _slot_anchor(target, false),
					"to": _slot_anchor(target, false),
					"kind": SkillTreeEdges.KIND_EXTERNAL,
					"color": UiTokens.branch_color(
						required.branch if required != null else data.branch
					),
				})

		for excluded_id in data.excludes:
			if not _slots.has(excluded_id) or not _is_card_visible(excluded_id):
				continue
			edges.append({
				"from": _slot_anchor(target, false),
				"to": _slot_anchor(_slots[excluded_id], false),
				"kind": SkillTreeEdges.KIND_EXCLUDES,
			})

	_edges.set_edges(edges)


func _is_card_visible(id: StringName) -> bool:
	var card := _cards_by_id.get(id) as SkillCard
	return card != null and card.visible


# --- Reiter und Empfehlung --------------------------------------------------

## Zieht Reiter und Filter-Knöpfe nach: „gekauft / gesamt", die Ast-Farbe für den
## aktiven Reiter und einen Punkt, wenn dort etwas bezahlbar ist (HT-160).
func _refresh_controls() -> void:
	for branch in _tab_buttons:
		var button := _tab_buttons[branch] as Button
		var skills: Array[SkillData] = (
			_skills.get_all() if branch == TAB_ALL else _skills.get_branch(branch)
		)

		var purchased: int = 0
		var affordable: bool = false
		for data in skills:
			if _skills.is_purchased(data.id):
				purchased += 1
			elif _skills.get_status(data.id) == SkillLedger.Status.PURCHASABLE:
				affordable = true

		var label: String = (
			"Alle" if branch == TAB_ALL else SkillLedger.branch_label(branch)
		)
		button.text = "%s  %d/%d%s" % [label, purchased, skills.size(), " •" if affordable else ""]

		var active: bool = branch == _branch
		var color: Color = UiTokens.COLOR_TEXT
		if active:
			color = (
				UiTokens.COLOR_TEXT if branch == TAB_ALL else UiTokens.branch_color(branch)
			)
		elif affordable:
			color = UiTokens.COLOR_ACCENT
		else:
			color = UiTokens.COLOR_TEXT_MUTED
		button.add_theme_color_override("font_color", color)
		# `set_pressed_no_signal`, nicht `button_pressed`: die Zuweisung würde
		# `pressed` mitfeuern, der Reiter würde sich beim Nachziehen selbst
		# anklicken – und ein Reiterwechsel machte den vorigen sofort wieder aktiv.
		button.set_pressed_no_signal(active)

	for mode in _filter_buttons:
		var button := _filter_buttons[mode] as Button
		button.set_pressed_no_signal(mode == _filter)
		button.add_theme_color_override(
			"font_color",
			UiTokens.COLOR_TEXT if mode == _filter else UiTokens.COLOR_TEXT_MUTED
		)


## Die Empfehlungs-Zeile (HT-163). Sie beantwortet eine von zwei Fragen: „was
## kaufe ich jetzt?" oder – wenn nichts bezahlbar ist – „woran hängt es und wie
## weit ist es noch?".
func _refresh_hint() -> void:
	if _hint_hidden:
		_hint_row.visible = false
		return

	var suggestion: Dictionary = _skills.recommendation()
	var id: StringName = StringName(suggestion.get("id", &""))
	if id == &"":
		_hint_row.visible = false
		return

	_hint_row.visible = true
	var data := _skills.get_data(id)
	var name_text: String = data.display_name if data != null else String(id)

	if bool(suggestion.get("affordable", false)):
		_hint_label.text = "Empfohlen: %s" % name_text
		_hint_label.add_theme_color_override("font_color", UiTokens.COLOR_TEXT)
	else:
		_hint_label.text = "Nichts bezahlbar. Als Nächstes: %s – %s" % [
			name_text,
			_shortfall_text(
				float(suggestion.get("missing_knowledge", 0.0)),
				float(suggestion.get("missing_money", 0.0))
			),
		]
		_hint_label.add_theme_color_override("font_color", UiTokens.COLOR_WARNING)

	_hint_label.tooltip_text = _hint_label.text
	_hint_jump.visible = _cards_by_id.has(id)


## „es fehlen 120 Wissen und 400 Geld" – die Zeile sagt **woran** es liegt und
## **wie weit** es noch ist, nicht nur, dass etwas fehlt (HT-163).
func _shortfall_text(missing_knowledge: float, missing_money: float) -> String:
	var parts := PackedStringArray()
	if missing_knowledge > 0.0:
		parts.append("%s Wissen" % UiFormat.compact_number(ceilf(missing_knowledge)))
	if missing_money > 0.0:
		parts.append("%s Geld" % UiFormat.compact_number(ceilf(missing_money)))
	if parts.is_empty():
		return "gleich soweit"
	return "es fehlen %s" % " und ".join(parts)


## Springt zur empfohlenen Karte (HT-163). Liegt sie in einem anderen Ast, wird
## erst dessen Reiter aktiv – sonst zeigte der Sprung ins Leere.
func _on_jump_pressed() -> void:
	var suggestion: Dictionary = _skills.recommendation()
	var id: StringName = StringName(suggestion.get("id", &""))
	var data := _skills.get_data(id)
	if data == null:
		return

	if _branch != TAB_ALL and data.branch != _branch:
		_select_branch(data.branch)
	if _filter == Filter.AFFORDABLE and not bool(suggestion.get("affordable", false)):
		_select_filter(Filter.ALL)


	focus_on(id)


## Rückt eine Karte in die Mitte der Zeichenfläche, ohne den Zoom zu ändern.
func focus_on(id: StringName) -> void:
	var card := _cards_by_id.get(id) as SkillCard
	if card == null or not card.visible:
		return
	var centre: Vector2 = card.position + card.size * 0.5
	_pan = _viewport.size * 0.5 - centre * _zoom
	_apply_transform()


# --- Navigation: Zoom, Pan, Einpassen (HT-161) ------------------------------

## Aktueller Zoom des Baums.
func get_zoom() -> float:
	return _zoom


## Setzt den Zoom, geklemmt auf `[MIN_ZOOM, MAX_ZOOM]`. `focus` ist der Punkt in
## der Zeichenfläche, der stehen bleiben soll (Mausposition, Pinch-Mitte) – ohne
## ihn zoomt der Baum auf seine linke obere Ecke, und der Spieler verliert genau
## das, was er gerade ansieht. Öffentlich, damit Mausrad, Pinch und ein Test
## denselben Weg nehmen.
func set_zoom(value: float, focus: Vector2 = Vector2.INF) -> void:
	var next: float = clampf(value, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(next, _zoom):
		return

	if focus.x == INF:
		focus = _viewport.size * 0.5
	# Punkt unter dem Zeiger vor und nach dem Zoom auf dieselbe Stelle legen.
	var anchor: Vector2 = (focus - _pan) / _zoom
	_zoom = next
	_pan = focus - anchor * _zoom
	_apply_transform()


## Passt den ganzen sichtbaren Baum in die Zeichenfläche ein (HT-161): der Zoom
## wird so gewählt, dass alles hineinpasst, und der Baum mittig gesetzt.
## Grundlage sind die **sichtbaren** Karten – bei „nur bezahlbar" rückt der Blick
## damit von selbst auf das, was zur Wahl steht.
func fit_to_view() -> void:
	var available: Vector2 = _viewport.size - Vector2(FIT_PADDING, FIT_PADDING) * 2.0

	# Erst die volle Darstellung: passt der Baum in einen Zoom, bei dem die
	# Karten ohnehin lesbar bleiben, ist das die Antwort.
	_set_compact(false)
	var zoom: float = fit_zoom(visible_bounds().size, available, MIN_ZOOM, MAX_ZOOM)

	# Sonst die Übersicht. Ihr Zoom wird unter der Umschalt-Schwelle gedeckelt,
	# denn die Übersicht ist flacher und ließe rechnerisch einen **größeren**
	# Zoom zu – der würde sofort wieder die volle Darstellung einschalten, die
	# nicht passt. Der Deckel bricht dieses Hin und Her auf.
	if zoom < COMPACT_ZOOM:
		_set_compact(true)
		zoom = minf(
			fit_zoom(visible_bounds().size, available, MIN_ZOOM, MAX_ZOOM),
			COMPACT_ZOOM - COMPACT_ZOOM_MARGIN
		)

	_zoom = zoom
	var bounds: Rect2 = visible_bounds()
	_pan = (_viewport.size - bounds.size * _zoom) * 0.5 - bounds.position * _zoom
	_apply_transform()


## Umschließendes Rechteck aller sichtbaren Karten in Zeichenflächen-Koordinaten.
## Ohne sichtbare Karte ein Rechteck von der Größe der Zeichenfläche – dann gibt
## es nichts einzupassen, und der Baum soll trotzdem nicht auf 0 zoomen.
func visible_bounds() -> Rect2:
	var bounds := Rect2()
	var found: bool = false
	for card in _cards:
		if not card.visible:
			continue
		var rect := Rect2(card.position, card.size)
		bounds = rect if not found else bounds.merge(rect)
		found = true
	if not found:
		return Rect2(Vector2.ZERO, _viewport.size)
	return bounds


## Schreibt Zoom und Verschiebung auf die Zeichenfläche und schaltet die Karten
## bei kleinem Zoom auf die Übersichts-Darstellung um (HT-161).
func _apply_transform() -> void:
	_set_compact(_zoom < COMPACT_ZOOM)
	_canvas.scale = Vector2(_zoom, _zoom)
	_canvas.position = _pan


## Schaltet zwischen voller und Übersichts-Darstellung um und legt den Baum bei
## einem Wechsel neu aus – die flacheren Karten ergeben ein flacheres Raster.
## Gibt zurück, ob sich etwas geändert hat.
func _set_compact(compact: bool) -> bool:
	if compact == _compact:
		return false
	_compact = compact
	for card in _cards:
		card.set_compact(compact)
	_layout_cards()
	_rebuild_edges()
	return true


func _on_viewport_resized() -> void:
	# Ein Seitenverhältnis-Wechsel (Drehen, anderes Gerät) darf den Baum nicht
	# angeschnitten stehen lassen – deshalb einpassen statt nur nachschieben.
	if visible:
		fit_to_view()


## Maus und Finger auf der Zeichenfläche (HT-161): Ziehen verschiebt, Mausrad und
## Pinch zoomen auf den Punkt darunter, ein Doppeltipp passt ein.
func _on_viewport_input(event: InputEvent) -> void:
	if _handle_mouse(event) or _handle_touch(event):
		_viewport.accept_event()


func _handle_mouse(event: InputEvent) -> bool:
	var button := event as InputEventMouseButton
	if button != null:
		match button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if button.pressed:
					set_zoom(_zoom + ZOOM_STEP, button.position)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				if button.pressed:
					set_zoom(_zoom - ZOOM_STEP, button.position)
				return true
			MOUSE_BUTTON_LEFT:
				_dragging = button.pressed
				if button.pressed and _register_tap(button.position):
					fit_to_view()
				return true
		return false

	var motion := event as InputEventMouseMotion
	if motion != null and _dragging:
		_pan += motion.relative
		_apply_transform()
		return true

	return false


func _handle_touch(event: InputEvent) -> bool:
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed:
			_touches[touch.index] = touch.position
			if _touches.size() == 1 and _register_tap(touch.position):
				fit_to_view()
		else:
			_touches.erase(touch.index)
		# Beim Wechsel zwischen einem und zwei Fingern den Pinch-Abstand neu
		# aufsetzen, sonst springt der Zoom beim Absetzen eines Fingers.
		_pinch_distance = 0.0
		return true

	var drag := event as InputEventScreenDrag
	if drag == null:
		return false

	_touches[drag.index] = drag.position
	if _touches.size() >= 2:
		_pinch()
	else:
		_pan += drag.relative
		_apply_transform()
	return true


## Zwei Finger: der Zoom folgt dem Verhältnis ihrer Abstände, der Bezugspunkt ist
## ihre Mitte. Dieselbe Rechnung wie an der Weltkamera (HT-82,
## `CameraRig.pinch_zoom_ratio`), damit sich beide Gesten gleich anfühlen.
func _pinch() -> void:
	var points: Array = _touches.values()
	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var distance: float = first.distance_to(second)

	if _pinch_distance > 0.0:
		var ratio: float = CameraRig.pinch_zoom_ratio(_pinch_distance, distance)
		set_zoom(_zoom * ratio, (first + second) * 0.5)
	_pinch_distance = distance


## Zählt Tipps und meldet den zweiten innerhalb von `DOUBLE_TAP_SECONDS` als
## Doppeltipp (HT-161). Rein zeitlich, damit Maus und Finger denselben Weg gehen.
func _register_tap(position: Vector2) -> bool:
	var now: float = Time.get_ticks_msec() / 1000.0
	var is_double: bool = (
		now - _last_tap_time <= DOUBLE_TAP_SECONDS
		and position.distance_to(_last_tap_position) <= DOUBLE_TAP_SLOP
	)
	_last_tap_time = 0.0 if is_double else now
	_last_tap_position = position
	return is_double


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Zoom, bei dem `content` vollständig in `available` passt, geklemmt auf
## `[min_zoom, max_zoom]`. Beide Achsen zählen – die engere entscheidet, sonst
## stünde der Baum auf einem 20:9-Gerät seitlich über.
static func fit_zoom(
	content: Vector2, available: Vector2, min_zoom: float, max_zoom: float
) -> float:
	if content.x <= 0.0 or content.y <= 0.0 or available.x <= 0.0 or available.y <= 0.0:
		return clampf(1.0, min_zoom, max_zoom)
	return clampf(minf(available.x / content.x, available.y / content.y), min_zoom, max_zoom)


# --- Zustand ---------------------------------------------------------------

func _on_tab_pressed(branch: StringName) -> void:
	_select_branch(branch)


func _select_branch(branch: StringName) -> void:
	if branch == _branch:
		_refresh_controls()
		return
	_branch = branch
	_remember(SettingsStore.KEY_SKILL_TAB, String(branch))
	_rebuild_view()
	fit_to_view()


func _on_filter_pressed(mode: int) -> void:
	_select_filter(mode)


func _select_filter(mode: int) -> void:
	if mode == _filter:
		_refresh_controls()
		return
	_filter = mode
	_remember(SettingsStore.KEY_SKILL_FILTER, int(mode))
	_rebuild_view()
	fit_to_view()


func _on_hint_dismissed() -> void:
	_hint_hidden = true
	_remember(SettingsStore.KEY_SKILL_HINT_HIDDEN, true)
	_refresh_hint()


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


func _refresh_resources() -> void:
	_knowledge_chip.set_value(UiFormat.compact_number(_game_state.knowledge))
	_money_chip.set_value(UiFormat.compact_number(_game_state.money))


## Zieht Kopfzeile, Reiter, Empfehlung und alle Karten am aktuellen Stand nach.
## Läuft auch im geschlossenen Zustand mit – beim Öffnen soll nichts nachflackern.
##
## Bewusst **ohne** neues Layout: diese Methode hängt am Geld- und Wissens-Tick,
## also am Sekundentakt. Nur wenn ein Kauf oder eine Kassenänderung die Auswahl
## des Filters verschiebt, werden die Kanten neu gezogen.
func refresh() -> void:
	if _cards.is_empty():
		return

	var visibility_changed: bool = false
	for card in _cards:
		card.refresh()
		var wanted: bool = _passes_view(card.get_data())
		if card.visible != wanted:
			card.visible = wanted
			visibility_changed = true

	if visibility_changed:
		_rebuild_edges()

	_refresh_controls()
	_refresh_hint()
	_refresh_resources()
