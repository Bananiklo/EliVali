extends CanvasLayer
class_name BuildCatalogUI
## Baukatalog als einklappbare Schublade am rechten Rand (Epic HT-E48; Säule
## "Bauen").
##
## Löst die waagerechte Bau-Leiste (HT-64) ab. Die Leiste zeigte jede Karte
## gleich groß nebeneinander – bei sechs Gebäuden geht das, ab einem Dutzend
## nicht mehr: man sieht weder, wo man steht, noch was als Nächstes kommt. Diese
## Schublade beantwortet beides, indem sie den Katalog **senkrecht und
## chronologisch** auslegt: die Karten der Start-Freischaltung oben, darunter mit
## deutlichem Abstand alles ab Staatslevel 2, dann Level 3 und so weiter. Wer
## herunterscrollt, sieht seinen eigenen weiteren Weg.
##
## Drei Teile:
##  - **Rahmen** (HT-194): ein runder Glas-Knopf am linken Rand der Schublade
##    klappt sie aus und wieder ein; ausgeklappt nimmt sie etwa das rechte
##    Zehntel der Bildschirmbreite ein und gleitet dabei herein, statt hart
##    umzuschalten. Sie startet eingeklappt (wie der Skill-Tree, HT-70) und
##    braucht deshalb kein Spielstand-Feld.
##  - **Inhalt** (HT-195): **jeder** Gebäudetyp aus dem `BuildingRegistry`, auch
##    der noch gesperrte – dieselben `BuildCard`-Instanzen wie bisher, mit
##    denselben Zuständen (gesperrt, zu teuer, unentdeckt/HT-193).
##  - **Platz** (HT-196): solange sie offen ist, meldet sie über
##    `inset_changed`, wie viel des rechten Randes sie belegt. Die `GameUi`
##    reicht das an HUD und Kamera weiter – **eine** Bewegung, kein zweites
##    Timing daneben.
##
## Die Auswahl einer Karte startet wie bisher den Platzier-Modus (HT-65, HT-197)
## und klappt die Schublade dabei ein: platziert wird auf der vollen Fläche.
## Welcher `BuildController` das Signal bekommt, weiß die Schublade nicht – das
## verdrahtet die `GameUi`.

## Feuert, wenn der Spieler einen anderen Gebäudetyp wählt oder die Auswahl
## aufhebt (`null`). Gleiche Signatur wie früher in der Bau-Leiste, damit der
## `BuildController` nicht merkt, aus welcher UI die Auswahl kommt.
signal building_selected(data: BuildingData)

## Wie viele Pixel des rechten Bildschirmrandes die Schublade gerade verdeckt
## (0, wenn sie zu ist). Feuert währed des Gleitens mit, damit HUD und Kamera
## (HT-196) synchron ausweichen statt hinterherzuspringen.
signal inset_changed(pixels: float)

## CanvasLayer-Ebene: gleiche Ebene wie das HUD, darüber liegen Platzier-Leiste
## und Gebäude-Panel (11).
const LAYER: int = 10

## Anteil der Bildschirmbreite, den die ausgeklappte Schublade einnimmt.
const WIDTH_RATIO: float = 0.1

## Karten je Zeile. Zwei nebeneinander halbieren die Höhe der Liste, ohne die
## Spalte breiter zu machen – die Karte ist dafür entsprechend schmal
## (`BuildCard.CARD_SIZE`).
const COLUMNS: int = 2

## Luft neben den Karten für die Scrollleiste. Ohne sie schnitte die Leiste in
## die rechte Karte, sobald die Liste länger als der Bildschirm ist.
const SCROLLBAR_ALLOWANCE: int = 12

## Innenabstand der Schublade. Bewusst enger als der Standard-Innenabstand eines
## Sheets (`SPACE_XL`): auf einer Spalte von einem Zehntel Bildschirmbreite
## kostete der zweimal 24 Pixel, die dann den Karten fehlen.
const DRAWER_PADDING: int = UiTokens.SPACE_SM

## Waagerechter Abstand zwischen zwei Karten einer Zeile.
const COLUMN_SPACING: int = UiTokens.SPACE_XS

## Untergrenze der Breite: eine Zeile Karten plus Innenabstand plus
## Scrollleiste. Auf 1280 Pixeln liegt das Zehntel knapp darunter – lieber
## etwas breiter als eine angeschnittene Karte.
const MIN_WIDTH: int = (
	COLUMNS * int(BuildCard.CARD_SIZE.x)
	+ (COLUMNS - 1) * COLUMN_SPACING
	+ 2 * DRAWER_PADDING
	+ SCROLLBAR_ALLOWANCE
)

## Senkrechter Abstand zwischen zwei Karten-Zeilen derselben Freischalt-Stufe.
const CARD_SPACING: int = UiTokens.SPACE_MD

## Abstand zwischen zwei Freischalt-Stufen. Bewusst deutlich größer als
## `CARD_SPACING` – die Lücke ist die Gruppierung (HT-195), nicht die Beschriftung.
const GROUP_SPACING: int = UiTokens.SPACE_XXL

## Dauer des Ein-/Ausklappens. Über „reduzierte Bewegung" (HT-180) abschaltbar.
const SLIDE_SECONDS: float = UiTokens.ANIM_MED

const CARD_SCENE: PackedScene = preload("res://Scenes/UI/BuildCard.tscn")

var _game_state: GameState
var _economy: EconomyLedger

var _area: Control
var _drawer: PanelContainer
var _column: VBoxContainer
var _toggle: KitIconButton

var _cards: Array[BuildCard] = []
var _button_group: ButtonGroup = ButtonGroup.new()
var _selected_data: BuildingData = null

# Freischalt-Stufe, mit der jede Karte gerade einsortiert ist (id -> Level).
# Skills können `unlock_level` senken (HT-165); ändert sich dadurch die
# Zuordnung, wird die Liste neu gruppiert statt nur die Schlösser gelöst.
var _card_levels: Dictionary = {}

# Fortschritt des Ein-/Ausklappens: 0 = ganz eingefahren, 1 = ganz offen.
var _slide: float = 0.0
var _open: bool = false
var _slide_tween: Tween

# Verhindert, dass ein programmgesteuertes Zurücksetzen der Karten (z. B. beim
# Verlassen des Platzier-Modus) wieder ein `building_selected` auslöst.
var _suppress_toggle: bool = false


func _ready() -> void:
	layer = LAYER
	_button_group.allow_unpress = true

	_game_state = get_node("/root/GameManager") as GameState
	_economy = get_node("/root/EconomyManager") as EconomyLedger

	_build_ui()
	_create_cards()

	_game_state.state_level_changed.connect(_on_state_level_changed)
	_game_state.money_changed.connect(_on_money_changed)
	# Erster Bau eines Typs (HT-193): die Karte deckt ihre 3D-Ansicht auf.
	_game_state.building_discovered.connect(_on_building_discovered)

	# Ein Skill kann Gebäude früher freischalten und Baukosten senken (HT-165) –
	# beides ohne Level- oder Geldänderung. Ohne diesen Haken bliebe die Liste
	# nach einem Kauf falsch gruppiert stehen.
	var skills := get_node_or_null("/root/SkillManager") as SkillLedger
	if skills != null:
		skills.skill_purchased.connect(_on_skill_purchased)

	_refresh_locks()
	_refresh_affordability()

	# Die Schublade startet eingeklappt. Aufgeschoben, weil die Breite erst
	# feststeht, wenn der Rand-Container einmal ausgelegt wurde.
	_apply_slide.call_deferred(0.0)


## Zieht den Entdeckt-Zustand aller Karten nach (Spielstand geladen, „Neues
## Spiel"). Öffentlich, weil der Ladevorgang erst nach dem Aufbau der Schublade
## durch sein kann.
func refresh_discovery() -> void:
	for card in _cards:
		card.set_discovered(_game_state.is_building_discovered(card.get_data().id))


## Das aktuell gewählte Gebäude (`null`, wenn keins gewählt ist).
func get_selected_data() -> BuildingData:
	return _selected_data


## Hebt die Auswahl auf, ohne `building_selected` zu feuern. Wird von der
## `GameUi` gerufen, wenn der Platzier-Modus von außen endet (Abbrechen-Button,
## Gebäude-Auswahl in der Welt).
func clear_selection() -> void:
	var pressed: BaseButton = _button_group.get_pressed_button()
	if pressed == null:
		_selected_data = null
		return

	_suppress_toggle = true
	pressed.button_pressed = false
	_suppress_toggle = false
	_selected_data = null


# --- Ein- und Ausklappen (HT-194) ------------------------------------------

## Ist die Schublade gerade ausgeklappt?
func is_open() -> bool:
	return _open


## Klappt die Schublade aus.
func open() -> void:
	_set_open(true)


## Klappt die Schublade ein.
func close() -> void:
	_set_open(false)


## Schaltet zwischen offen und eingeklappt um (Knopf, Escape).
func toggle() -> void:
	_set_open(not _open)


func _set_open(value: bool) -> void:
	if value == _open:
		return
	_open = value
	_toggle.icon_texture = UiBuild.icon_texture(&"close" if _open else &"menu")
	_toggle.tooltip_text = "Baukatalog schließen" if _open else "Baukatalog öffnen"

	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()

	var target: float = 1.0 if _open else 0.0
	if _reduce_motion():
		_apply_slide(target)
		return

	_slide_tween = create_tween()
	_slide_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide_tween.tween_method(_apply_slide, _slide, target, SLIDE_SECONDS)


## Spieler-Einstellung „reduzierte Bewegung" (HT-180). Die Antwort steht seit
## HT-226 an einer Stelle: sechs Kopien derselben zwei Zeilen waren sechs
## Gelegenheiten, sie auseinanderlaufen zu lassen.
func _reduce_motion() -> bool:
	return SettingsStore.motion_reduced()


## Die einzige Stelle, die die Schublade bewegt: sie setzt Schublade und Knopf
## und meldet den belegten Rand. HUD und Kamera (HT-196) hängen an genau dieser
## Meldung – dadurch laufen alle drei auf **einer** Zeitachse.
func _apply_slide(progress: float) -> void:
	_slide = clampf(progress, 0.0, 1.0)

	var width: float = drawer_width(_area.size.x)
	var screen_width: float = get_viewport().get_visible_rect().size.x
	# Zwischen der rechten Kante der sicheren Fläche und dem Bildschirmrand liegt
	# noch der Sicherheitsabstand. Eingefahren muss die Schublade auch den
	# überwinden, sonst bliebe ein Streifen von ihr stehen.
	var edge_gap: float = maxf(0.0, screen_width - (_area.global_position.x + _area.size.x))

	# Was gerade rechts aus dem Bild ragt: bei 0 alles, bei 1 nichts.
	var hidden: float = (width + edge_gap) * (1.0 - _slide)

	_drawer.offset_left = -width + hidden
	_drawer.offset_right = hidden

	_toggle.offset_right = -width + hidden - UiTokens.SPACE_MD
	_toggle.offset_left = _toggle.offset_right - UiTokens.TOUCH_MIN
	_toggle.offset_top = -UiTokens.TOUCH_MIN * 0.5
	_toggle.offset_bottom = UiTokens.TOUCH_MIN * 0.5

	# Gemessen bis zum echten Bildschirmrand, nicht bis zum Rand des
	# Sicherheitsabstands: HUD und Kamera weichen dem aus, was der Spieler sieht –
	# der schmale Streifen zwischen Schublade und Bildschirmkante gehört dazu, er
	# ist neben ihr für nichts mehr zu gebrauchen.
	#
	# Ganz eingefahren belegt die Schublade dagegen **nichts**: dann steht ihre
	# linke Kante zwar am Rand des Sicherheitsabstands, sichtbar ist von ihr aber
	# kein Pixel.
	var covered: float = 0.0
	if not is_zero_approx(_slide):
		covered = maxf(0.0, screen_width - _drawer.global_position.x)
	inset_changed.emit(covered)


## Breite der ausgeklappten Schublade auf einer Fläche von `available` Pixeln.
## Rein und seiteneffektfrei, damit sich „ein Zehntel, aber nie schmaler als eine
## Karte" ohne Szenenbaum prüfen lässt.
static func drawer_width(available: float) -> float:
	return maxf(available * WIDTH_RATIO, float(MIN_WIDTH))


## Escape und ein Tipp neben die Schublade schließen sie wieder – dieselbe Geste
## wie bei Skill-Tree und Panels.
##
## Bewusst hier statt über eine Abdeck-Fläche: eine solche Fläche läge über dem
## HUD und machte genau die Knöpfe unklickbar, denen HT-196 gerade Platz
## verschafft. Was `_unhandled_input` erreicht, hat dagegen **kein** Bedienelement
## angenommen – der Tipp galt also der Welt und damit dem „daneben".
func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return

	var key := event as InputEventKey
	if key != null:
		# Die Schublade hängt in der `GameUi` und damit tiefer im Baum als das
		# Pause-Menü (Autoload) – sie bekommt Escape zuerst und fängt es hier ab.
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		return

	if UiBuild.is_primary_press(event):
		close()
		get_viewport().set_input_as_handled()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := UiBuild.overlay_root()
	add_child(root)

	var margin := UiBuild.screen_margin(UiTokens.SPACE_MD)
	root.add_child(margin)

	# Eigene Fläche innerhalb der Ränder: Schublade und Knopf hängen mit Ankern
	# daran, und ein `MarginContainer` würde sie sonst selbst auslegen.
	_area = Control.new()
	_area.name = "CatalogArea"
	_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_area.resized.connect(_on_area_resized)
	margin.add_child(_area)

	_drawer = UiBuild.panel(&"SheetPanel")
	_drawer.name = "CatalogDrawer"
	_drawer.add_theme_stylebox_override("panel", _drawer_stylebox())
	# Rechte Kante, volle Höhe: die Breite steuert `_apply_slide` über die Offsets.
	_drawer.anchor_left = 1.0
	_drawer.anchor_right = 1.0
	_drawer.anchor_top = 0.0
	_drawer.anchor_bottom = 1.0
	_drawer.offset_top = 0.0
	_drawer.offset_bottom = 0.0
	_area.add_child(_drawer)

	var scroll := ScrollContainer.new()
	scroll.name = "CatalogScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer.add_child(scroll)

	_column = UiBuild.vbox(GROUP_SPACING)
	_column.name = "CatalogColumn"
	_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_column)

	_toggle = UiBuild.icon_button(&"menu")
	_toggle.name = "CatalogToggle"
	_toggle.tooltip_text = "Baukatalog öffnen"
	# Rechter Rand, senkrecht mittig: mit dem Daumen erreichbar, ohne die
	# Kopfzeile oder die Platzier-Leiste zu berühren.
	_toggle.anchor_left = 1.0
	_toggle.anchor_right = 1.0
	_toggle.anchor_top = 0.5
	_toggle.anchor_bottom = 0.5
	_toggle.pressed.connect(toggle)
	_area.add_child(_toggle)


## Die Sheet-Fläche der Schublade mit engerem Innenabstand. Aussehen (Farbe,
## Radius, Haarlinie, Schatten) kommt weiter aus dem Theme – nur die Ränder
## werden hier zurückgenommen, weil ein Sheet-Innenabstand von `SPACE_XL` auf
## einer so schmalen Spalte fast ein Drittel der Breite kostete.
func _drawer_stylebox() -> StyleBox:
	var base := _drawer.get_theme_stylebox("panel")
	if base == null:
		return StyleBoxEmpty.new()
	var box: StyleBox = base.duplicate()
	box.content_margin_left = DRAWER_PADDING
	box.content_margin_right = DRAWER_PADDING
	return box


func _on_area_resized() -> void:
	# Drehen oder Fenstergröße geändert: die Schublade ist ein Anteil der Breite
	# und muss auf den neuen Wert nachziehen.
	_apply_slide(_slide)


func _create_cards() -> void:
	var registry := get_node_or_null("/root/BuildingRegistry") as BuildingCatalog
	if registry == null:
		push_warning("BuildCatalog: Autoload 'BuildingRegistry' fehlt – keine Karten.")
		return

	for data in registry.get_all():
		# Einzigartige Startgebäude (Rathaus, HT-E17) stehen schon und tauchen
		# nicht als baubarer Typ auf.
		if not data.player_buildable:
			continue

		var card: BuildCard = CARD_SCENE.instantiate()
		card.name = "Card_%s" % data.id
		card.button_group = _button_group
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		# Zunächst flach in die Spalte: `setup()` rendert die 3D-Ansicht (HT-193)
		# und braucht dafür einen Platz im Baum. Die Gruppen entstehen direkt
		# danach und hängen die Karten um.
		_column.add_child(card)
		card.setup(data, _game_state.is_building_discovered(data.id))
		card.toggled.connect(_on_card_toggled.bind(card))
		_cards.append(card)

	_rebuild_groups()


# --- Gruppen nach Freischalt-Level (HT-195) --------------------------------

## Sortiert alle Karten nach ihrer **wirksamen** Freischalt-Stufe
## (`BuildingCosts.unlock_level`, also inklusive Skill-Boni) und hängt sie in je
## eine Gruppe pro Stufe. Innerhalb einer Gruppe stehen `COLUMNS` Karten
## nebeneinander, bevor eine neue Zeile beginnt. Die erste Gruppe bleibt
## unbeschriftet – sie ist das, was der Spieler ohnehin bauen darf; jede weitere
## sagt, ab wann sie gilt.
##
## Aufbau je Gruppe: eine Spalte aus (optionaler) Beschriftung und dem Raster.
## Die Beschriftung liegt bewusst **über** dem Raster und nicht darin – als
## Rasterzelle nähme sie den Platz einer Karte ein.
func _rebuild_groups() -> void:
	for card in _cards:
		var parent := card.get_parent()
		if parent != null:
			parent.remove_child(card)

	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()

	# Aufsteigend nach Stufe, innerhalb einer Stufe in Registry-Reihenfolge –
	# `_cards` trägt sie schon (`BuildingCatalog.get_all()` sortiert nach
	# `sort_order`), ein stabiler Schlüssel aus beidem hält sie zusammen.
	var order: Array[int] = []
	for i in _cards.size():
		order.append(i)
	var levels: Array[int] = []
	for card in _cards:
		levels.append(card_unlock_level(card))
	order.sort_custom(func(a: int, b: int) -> bool:
		if levels[a] != levels[b]:
			return levels[a] < levels[b]
		return a < b)

	_card_levels.clear()
	var grid: GridContainer = null
	var group_level: int = -1
	for index in order:
		var card: BuildCard = _cards[index]
		var level: int = levels[index]
		_card_levels[card.get_data().id] = level

		if grid == null or level != group_level:
			group_level = level
			var group := UiBuild.vbox(UiTokens.SPACE_SM)
			group.name = "Group_%d" % level
			group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_column.add_child(group)
			# Die Start-Gruppe braucht keine Beschriftung: dort steht, was jetzt
			# geht. Erst ab der zweiten ist „ab wann" die Information.
			if _column.get_child_count() > 1:
				group.add_child(_group_label(level))
			grid = _card_grid()
			group.add_child(grid)

		grid.add_child(card)


## Das Karten-Raster einer Gruppe: `COLUMNS` Karten je Zeile.
func _card_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.name = "Cards"
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", COLUMN_SPACING)
	grid.add_theme_constant_override("v_separation", CARD_SPACING)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return grid


## Beschriftung einer Gruppe. Kurz gehalten („Ab Level 3" statt „Ab Staatslevel
## 3"): eine Zeile ist auf dieser Breite das Budget. Weil sie über der ganzen
## Gruppe steht, trägt die gesperrte Karte darunter nur noch Schloss und Zahl.
func _group_label(level: int) -> Label:
	var label := UiBuild.label(group_label_text(level), &"MutedLabel")
	label.name = "GroupLabel_%d" % level
	label.add_theme_font_size_override("font_size", UiTokens.FONT_SM)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


## Text der Gruppen-Beschriftung. Statisch, damit sich die Formulierung ohne
## Szenenbaum prüfen lässt.
static func group_label_text(level: int) -> String:
	return "Ab Level %d" % level


## Wirksame Freischalt-Stufe einer Karte – dieselbe Zahl, die auch das Schloss
## setzt (`BuildingCosts`, HT-165). Ohne Karte oder Daten die Startstufe.
static func card_unlock_level(card: BuildCard) -> int:
	if card == null or card.get_data() == null:
		return BuildingCosts.MIN_UNLOCK_LEVEL
	return BuildingCosts.unlock_level(card.get_data())


## Hat sich die Einsortierung einer Karte geändert (Skill senkt `unlock_level`)?
func _grouping_outdated() -> bool:
	for card in _cards:
		if int(_card_levels.get(card.get_data().id, -1)) != card_unlock_level(card):
			return true
	return false


# --- Auswahl ---------------------------------------------------------------

func _on_card_toggled(pressed: bool, card: BuildCard) -> void:
	if _suppress_toggle:
		return

	if pressed:
		_selected_data = card.get_data()
		building_selected.emit(_selected_data)
	elif card.get_data() == _selected_data:
		# Erneuter Tipp auf die aktive Karte: Auswahl aufheben.
		_selected_data = null
		building_selected.emit(null)


# --- Zustände --------------------------------------------------------------

func _on_state_level_changed(_value: int) -> void:
	_refresh_locks()
	_refresh_affordability()


func _on_money_changed(_value: float) -> void:
	_refresh_affordability()


func _on_skill_purchased(_id: StringName) -> void:
	_refresh_locks()
	_refresh_affordability()


## Der Gebäudetyp wurde gerade zum ersten Mal gebaut (HT-193): seine Karte
## blendet von der Silhouette auf die volle Ansicht über.
func _on_building_discovered(id: StringName) -> void:
	for card in _cards:
		if card.get_data().id == id:
			card.reveal()
			return


## Sperrt jede Karte, deren Gebäudetyp das aktuelle Staatslevel übersteigt. Eine
## gerade aktive Karte, die dabei gesperrt wird, verliert ihre Auswahl. Hat ein
## Skill die Freischalt-Stufe verschoben, wandert die Karte zusätzlich in ihre
## neue Gruppe.
func _refresh_locks() -> void:
	if _grouping_outdated():
		_rebuild_groups()

	for card in _cards:
		var data := card.get_data()
		var locked: bool = card_unlock_level(card) > _game_state.state_level
		if locked and data == _selected_data:
			clear_selection()
			building_selected.emit(null)
		card.set_locked(locked)


func _refresh_affordability() -> void:
	for card in _cards:
		card.set_affordable(_economy.can_afford(BuildingCosts.build_cost(card.get_data())))
