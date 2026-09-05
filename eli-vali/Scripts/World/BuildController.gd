extends Node3D
class_name BuildController
## Bau-Interaktion in der Welt: Platzier-Modus, Auswahl, Ausbau, Abriss.
##
## Der Controller ist die **einzige Stelle mit Bau-Regeln**. Die UI (HT-E18)
## stellt nur Fragen und meldet Wünsche: sie startet den Platzier-Modus, fragt
## über `get_placement_status()` nach, was gerade fehlt, und ruft
## `confirm_placement()`, `upgrade_selected()` oder `demolish_selected()`. So
## gibt es für Tastatur und Panel-Button denselben Pfad.
##
## Ablauf des Bauens (HT-65): Karte im Baukatalog wählen → Platzier-Modus →
## eine Zelle antippen (Zielmarkierung) → bestätigen. Der ausdrückliche zweite
## Schritt ist für Touch nötig, wo es kein Hover gibt; nach dem Bauen bleibt der
## Modus aktiv, damit sich mehrere Gebäude hintereinander setzen lassen.
##
## Schnellbau (HT-152): wer weiß, was er tut, schaltet die Bestätigung ab – dann
## baut ein Tipp auf eine gültige Zelle sofort. Auf einer ungültigen Zelle
## passiert weiterhin nichts außer der Begründung; ein Fehlkauf durch einen
## danebengegangenen Tipp bleibt unmöglich. Die Einstellung gehört dem Spieler
## und liegt im `Settings`-Autoload (HT-153), nicht im Spielstand.
##
## Statt einer flachen eingefärbten Kachel steht seit HT-150 die **Vorschau** auf
## der Zelle: das Modell des gewählten Gebäudes in exakt der Größe und Position,
## die es nach dem Bau hätte. Sie trägt auch den Platzier-Zustand (HT-151) und
## ersetzt damit die früheren Hover- und Ziel-Markierungen. Die Regeln bleiben
## hier – die Vorschau (`PlacementGhost`) stellt nur dar, was sie bekommt.
##
## Außerhalb des Platzier-Modus wählt ein Tipp auf ein Gebäude dieses aus
## (Gebäude-Panel, HT-66); ein Tipp auf freien Boden hebt die Auswahl auf.
##
## Alle Grid-Daten liegen im GridManager; dieser Controller ändert nur die Szene
## und ruft die GridManager-API auf.

## Der Platzier-Modus beginnt (`data`) oder endet (`null`).
signal placement_changed(data: BuildingData)

## Der Platzier-Zustand hat sich geändert – einer der `PLACEMENT_*`-Schlüssel.
signal placement_status_changed(status: StringName)

## Die Zielzelle hat gewechselt und damit auch die Wirkung, die ein Bau *hier*
## hätte (HT-154). Der Aufbau des Dictionarys steht in `empty_impact()`. Feuert
## bewusst nur bei Zellwechsel, nicht je Frame – die Nachbarschafts-Rechnung
## soll beim Ziehen nicht spürbar werden.
signal placement_impact_changed(impact: Dictionary)

## Der eben gesetzte Bau hat durch seine Nachbarschaft tatsächlich etwas
## verändert (HT-148). `world_position` ist die Mitte der belegten Fläche, damit
## die UI die Zahl **dort** zeigen kann, wo gebaut wurde. Feuert nur bei einem
## Beitrag ungleich null und höchstens einmal je Bau; die Formulierung der Zahl
## ist Sache der UI.
signal synergy_applied(world_position: Vector3, happiness: float, income: float)

## Ein Gebäude ist gesetzt worden (HT-224). Der Moment des **Setzens**, nicht
## der Fertigstellung: die kommt später über `construction_finished`. Bis hierher
## meldete der Controller nur `synergy_applied`, und das feuert nur, wenn die
## Nachbarschaft tatsächlich etwas beiträgt – ein Bau auf freiem Feld war für
## alles außerhalb dieser Datei unsichtbar.
signal building_placed(data: BuildingData, cell: Vector2i)

## Ein Gebäude ist abgerissen worden (HT-224). `data` ist die Kopie, die zu
## diesem Gebäude gehörte – der Knoten selbst ist gleich weg.
signal building_demolished(data: BuildingData, cell: Vector2i)

## Ein Bauschritt an einem Gebäude dieses Controllers ist fertig (HT-224);
## `was_upgrade` trennt Ausbau von Neubau, und `building` sagt, **welches** –
## der Klang eines fertigen Ausbaus steigt mit der erreichten Stufe (HT-203),
## und die steht nur am Gebäude selbst.
##
## Weitergereicht statt direkt am `Building` abgegriffen: sonst müsste jeder
## Zuhörer sich an jedes einzelne Gebäude hängen – auch an die, die es beim
## Verbinden noch gar nicht gibt.
signal construction_finished(was_upgrade: bool, building: Building)

## Ein Bau-Versuch auf einer **konkreten Zelle** ist abgeprallt (HT-186).
##
## Der Unterschied zu `action_blocked` ist der Ort: `action_blocked` sagt „das
## ging nicht" und trägt den Klang, dieses Signal sagt zusätzlich **wo** und
## **wie viel fehlt**. Die `GameUi` setzt daraus den Hinweis an der Zelle –
## dorthin schaut der Spieler in diesem Moment, nicht an den unteren
## Bildschirmrand.
##
## `detail` trägt nur Zahlen und Namen, keine Sätze: welche Formulierung ein
## Grund bekommt, entscheidet weiter die UI. Der Aufbau steht in
## `rejection_detail()`.
signal placement_rejected(world_position: Vector3, status: StringName, detail: Dictionary)

## Eine Aktion des Spielers hat nicht stattgefunden (HT-224). `reason` ist einer
## der `PLACEMENT_*`- oder `BLOCKED_*`-Schlüssel.
##
## Der Grund steht schon in den Toasts – aber als Satz, nicht als Schlüssel, und
## nur für die Fälle des Platzierens. Damit „höchste Stufe", „kein Bauarbeiter"
## und „nicht abreißbar" nicht stumm bleiben, gibt es dieses Signal zusätzlich
## zum Text: `_notify()` bleibt so ein reiner Toast-Helfer und muss nicht raten,
## was eine Meldung bedeutet.
signal action_blocked(reason: StringName)

## Ein Gebäude wurde ausgewählt (`null` = Auswahl aufgehoben).
signal selection_changed(building: Building)

## Ein Tipp ist ins Leere gegangen: freie Zelle, kein Platzier-Modus, nichts
## ausgewählt (HT-205).
##
## Ohne dieses Signal wäre genau **der** Tipp der einzige im Spiel, der gar
## nichts auslöst – und das Epic verspricht, dass keine Interaktion mehr stumm
## ist. Es feuert bewusst nicht, wenn der Tipp eine Auswahl aufhebt: dann sagt
## `selection_changed` schon Bescheid, und zwei Klänge für einen Finger sind
## einer zu viel.
signal empty_cell_tapped(cell: Vector2i)

## Long-Press auf ein Gebäude (HT-83, Touch-Äquivalent zum Rechtsklick-Menü):
## die `GameUi` öffnet an `screen_position` das Kontextmenü (Ausbauen/Abreißen).
signal context_requested(building: Building, screen_position: Vector2)

# --- Platzier-Zustände -----------------------------------------------------
# Reine Schlüssel ohne Text: der Controller kennt die Regel, die UI die
# Formulierung (`PlacementBar`).

## Bauen ist möglich.
const PLACEMENT_OK: StringName = &"ok"
## Es ist noch keine (gültige) Zelle gewählt.
const PLACEMENT_NO_TARGET: StringName = &"no_target"
## Die gewählte Zelle ist belegt.
const PLACEMENT_OCCUPIED: StringName = &"occupied"
## Die gewählte Fläche ragt über das Staatsgebiet hinaus (HT-114). Ein eigener
## Zustand und kein „belegt": dort steht nichts, es gehört nur noch nicht zum
## Staat. Das Gebiet wächst mit dem Rathaus (Epic HT-E29) – der Zustand ist also
## ein Hinweis auf den nächsten Ausbau und keine Absage.
const PLACEMENT_LOCKED_LAND: StringName = &"locked_land"
## Der Gebäudetyp braucht ein höheres Staatslevel (HT-E15).
const PLACEMENT_LOCKED: StringName = &"locked"
## Das Geld reicht nicht (HT-E6).
const PLACEMENT_NO_MONEY: StringName = &"no_money"
## Die freie Staatskapazität reicht nicht (HT-E13).
const PLACEMENT_NO_CAPACITY: StringName = &"no_capacity"
## Dieses Großprojekt steht schon im Staat (HT-129): einzigartig heißt einmal.
const PLACEMENT_BUILT: StringName = &"built"
## Alle Bauarbeiter sind beschäftigt (HT-E33): erst muss ein Bau fertig werden.
const PLACEMENT_NO_BUILDER: StringName = &"no_builder"

# --- Blockade-Gründe außerhalb des Platzierens (HT-224) ----------------------
# Ausbauen und Abreißen scheitern an anderen Dingen als das Setzen. Eigene
# Schlüssel statt der `PLACEMENT_*`, wo sich die Bedeutung unterscheidet – nur
# `no_money`, `no_capacity` und `no_builder` heißen in beiden Fällen dasselbe
# und werden deshalb wiederverwendet.

## Es ist gar nichts ausgewählt (Taste ohne Auswahl).
const BLOCKED_NO_SELECTION: StringName = &"no_selection"
## Das Gebäude steht schon auf seiner höchsten Stufe (HT-E16).
const BLOCKED_MAX_LEVEL: StringName = &"max_level"
## An diesem Gebäude läuft bereits ein Bauschritt (HT-E33).
const BLOCKED_UNDER_CONSTRUCTION: StringName = &"under_construction"
## Dieser Gebäudetyp lässt sich nicht abreißen (Rathaus, HT-E17).
const BLOCKED_NOT_DEMOLISHABLE: StringName = &"not_demolishable"

## Generische Gebäude-Szene (`Building.tscn`), die auf eine freie Zelle gesetzt
## und mit der aktiven `BuildingData` bestückt wird.
@export var building_scene: PackedScene

## Anteil der Baukosten, der beim Abreißen erstattet wird (0 = keine Erstattung).
@export_range(0.0, 1.0, 0.01) var refund_ratio: float = 0.0

## Physik-Maske für den Boden-Raycast (der Boden liegt auf Layer 1).
@export_flags_3d_physics var ground_mask: int = 1

## Touch (HT-83): So lange muss ein Finger ruhig liegen bleiben, damit aus dem
## Tipp ein Long-Press (Kontextmenü) wird.
@export var long_press_seconds: float = 0.45

## Touch (HT-83): Bewegt sich der Finger weiter als das, ist die Geste ein
## Kamera-Pan – kein Tipp, kein Long-Press.
@export var tap_slop_px: float = 12.0

## Farbe der Auswahl-Markierung um ein gebautes Gebäude. Voreinstellung aus den
## UI-Tokens (HT-E18), damit Welt und Oberfläche dieselbe Sprache sprechen.
## Frei/belegt/Ziel trägt seit HT-150/HT-151 die Vorschau selbst.
@export var color_selection: Color = Color(UiTokens.COLOR_WARNING, 0.85)

# Höhenversatz der Auswahl-Markierung über dem Boden gegen Z-Fighting.
const SELECTION_LIFT: float = 0.03

## Ab diesem Betrag gilt ein Nachbarschafts-Beitrag als vorhanden (HT-148).
## Fließkomma-Reste aus der Synergie-Rechnung sind keine Meldung wert.
const SYNERGY_EPSILON: float = 0.01

## Höhe über dem Boden, in der Text an einer Zelle steht – die Synergie-Zahl
## nach einem Bau (HT-148) und der Grund nach einem Fehlversuch (HT-186). Etwa
## Gebäudehöhe: darunter läge er hinter dem Bau, um den es geht, und über der
## Zelle statt auf ihr verdeckt er sie nicht.
##
## Eine Höhe für beides, weil beides dieselbe Sorte Aussage ist: „hier, an dieser
## Zelle". Zwei Höhen sähen aus wie zwei Systeme.
const WORLD_TEXT_LIFT: float = 1.6

## So lange gilt ein abgeprallter Bau-Versuch auf **derselben** Zelle mit
## **demselben** Grund als schon beantwortet (HT-186). Ohne diese Sperre ließe
## jeder Tipp eines ungeduldigen Fingers den Hinweis neu anlaufen. Die Frist
## liegt unter seiner Standzeit – ein Versuch nach dem Verblassen wird also
## wieder beantwortet.
const REJECT_REPEAT_SECONDS: float = 0.8

# Die Auswahl-Markierung ist etwas größer als eine Zelle, damit sie als
# gelber Rand um das ausgewählte Gebäude sichtbar bleibt.
const SELECTION_SIZE: float = 1.25

# Das Rathaus (HT-E17): einzigartiges Startgebäude, mittig im Grid. Nur *welches*
# Gebäude das ist, steht noch hier – wie groß es ist, ist seit HT-156 eine
# Eigenschaft seiner Daten (`BuildingData.footprint`) wie bei jedem anderen Bau.
const TOWN_HALL_ID: StringName = &"town_hall"

@onready var _buildings_root: Node3D = %Buildings

var _grid: GridState
var _economy: EconomyLedger
var _progression: ProgressionCore
var _registry: BuildingCatalog
var _game_state: GameState
var _wonders: WonderLedger
var _construction: ConstructionLedger
var _toast: ToastLayer
var _hover_cell: Vector2i = GridState.INVALID_CELL

var _selected_building: Node3D = null
var _selected_cell: Vector2i = GridState.INVALID_CELL

# Gebäudetyp im Platzier-Modus; `null`, solange keiner gewählt ist.
var _placement_data: BuildingData = null
# Zelle, auf der das Gebäude beim Bestätigen landet.
var _target_cell: Vector2i = GridState.INVALID_CELL
# Zuletzt gemeldeter Platzier-Zustand, damit das Signal nur bei echten
# Änderungen feuert.
var _last_status: StringName = PLACEMENT_NO_TARGET

# Der zuletzt beantwortete Fehlversuch (HT-186): Zelle, Grund und Zeitpunkt in
# Ticks. Zusammen die Sperre gegen die Hinweis-Kaskade (`REJECT_REPEAT_SECONDS`).
var _last_reject_cell: Vector2i = GridState.INVALID_CELL
var _last_reject_status: StringName = &""
var _last_reject_msec: int = 0

var _selection_marker: MeshInstance3D

# Vorschau des zu bauenden Gebäudes (HT-150/HT-151). Ersetzt die früheren
# Hover- und Ziel-Quads: sie zeigt Umriss, Größe und Zustand an einer Stelle.
var _ghost: PlacementGhost

# Schnellbau (HT-152): ein Tipp auf eine gültige Zelle baut sofort. Kommt aus
# den Einstellungen (HT-153) und wird dort auch wieder abgelegt.
var _quick_build: bool = false

# --- Touch-Gesten (HT-83) ------------------------------------------------
# Der Zeiger ist gerade ein Finger, keine Maus: dann kein Hover-Highlight
# (auf Touch gibt es kein Hover, das Platzier-Overlay trägt die Bestätigung).
var _pointer_is_touch: bool = false
# Läuft gerade eine Ein-Finger-Geste, die noch Tipp oder Long-Press werden kann?
var _touch_active: bool = false
# Index des verfolgten Fingers (der erste; ein zweiter macht daraus einen Pinch).
var _touch_index: int = -1
var _touch_start_position: Vector2 = Vector2.ZERO
# Finger hat den Slop überschritten → die Geste gehört der Kamera.
var _touch_moved: bool = false
# Long-Press-Timer hat schon gefeuert → das Loslassen ist kein Tipp mehr.
var _long_press_fired: bool = false
var _long_press_timer: Timer

# --- Rechte Maustaste (HT-200) -------------------------------------------
# Gedrückt gehalten und gezogen gehört die Geste der Kamera, nicht dem Abbruch –
# dieselbe Buchführung wie beim Finger, nur für den Rechtsklick.
var _secondary_down: bool = false
var _secondary_start_position: Vector2 = Vector2.ZERO
var _secondary_moved: bool = false


func _ready() -> void:
	_grid = get_node("/root/GridManager") as GridState
	_economy = get_node("/root/EconomyManager") as EconomyLedger
	_progression = get_node("/root/ProgressionManager") as ProgressionCore
	_registry = get_node("/root/BuildingRegistry") as BuildingCatalog
	_game_state = get_node("/root/GameManager") as GameState
	_toast = get_node_or_null("/root/Toast") as ToastLayer
	_wonders = get_node_or_null("/root/WonderManager") as WonderLedger
	_construction = get_node_or_null("/root/ConstructionManager") as ConstructionLedger

	_build_markers()

	# Schnellbau aus den Einstellungen (HT-153): der Schalter gehört dem Spieler
	# und steht beim Start so, wie er ihn verlassen hat.
	var settings := get_node_or_null("/root/Settings") as SettingsStore
	if settings != null:
		_quick_build = settings.get_bool(SettingsStore.KEY_QUICK_BUILD)
		settings.changed.connect(_on_setting_changed)

	_long_press_timer = Timer.new()
	_long_press_timer.one_shot = true
	_long_press_timer.timeout.connect(_on_long_press_timeout)
	add_child(_long_press_timer)

	# Woher die Auswahl eines Gebäudetyps kommt, weiß der Controller seit HT-197
	# nicht mehr: die `GameUi` hängt `start_placement` an das Signal der
	# Baukatalog-Schublade. Eine zweite Bau-UI bräuchte hier also keine Zeile.

	# Was den Bau blockieren kann, ändert sich auch ohne Zutun des Spielers
	# (Einnahmen-Tick, Kapazität durch einen Abriss, Level-Aufstieg). Der
	# Platzier-Zustand muss dann nachziehen.
	_game_state.money_changed.connect(_on_placement_condition_changed)
	_game_state.state_capacity_used_changed.connect(_on_placement_condition_changed)
	_game_state.state_capacity_max_changed.connect(_on_placement_condition_changed)
	_game_state.state_level_changed.connect(_on_placement_condition_changed)

	# Klang (HT-224): die Welt meldet sich einmal an und weiß danach nichts mehr
	# davon – welches Ereignis wie klingt, steht in `AudioCues`. Bewusst **vor**
	# dem Laden: der Ladevorgang klammert sich selbst in `set_suspended()`, und
	# so ist die Verdrahtung fertig, bevor der erste echte Bau passiert.
	var cues := get_node_or_null("/root/AudioCues") as AudioCueBoard
	if cues != null:
		cues.register_world(self)

	# Spielstand (HT-E20): gibt es einen, baut ihn der SaveManager über die
	# Rückrufe unten wieder auf – sonst startet ein frisches Spiel mit dem
	# Rathaus in der Mitte.
	var save := get_node_or_null("/root/SaveManager") as SaveLedger
	if save != null:
		save.register_world(self)
	if save != null and save.has_save():
		save.load_game()
	else:
		_place_initial_town_hall()
		# Erststart ohne Spielstand: die Startboni der gekauften Meta-Perks
		# (HT-123) gehören auch hierher – bei einer Neugründung bucht sie
		# `SaveLedger.new_game()`.
		var meta := get_node_or_null("/root/MetaManager") as MetaLedger
		if meta != null:
			meta.apply_start_bonuses()


func _build_markers() -> void:
	_selection_marker = _make_marker_mesh(_make_marker_material(color_selection), SELECTION_SIZE)
	_selection_marker.name = "SelectionMarker"
	_selection_marker.visible = false
	add_child(_selection_marker)

	_ghost = PlacementGhost.new()
	_ghost.name = "PlacementGhost"
	add_child(_ghost)


# --- Rathaus (HT-E17) ------------------------------------------------------

## Stellt das einzigartige Rathaus beim Spielstart mittig ins Start-Bauland. Ohne
## Baukosten und ohne Kapazitätsprüfung – es ist die Quelle der Staatskapazität.
## Wie viele Zellen es belegt, sagen seine Daten (HT-156).
##
## Die Mitte kommt seit HT-115 aus der **aktiven** Fläche und nicht mehr aus der
## Grid-Größe: seit der Bauland-Expansion ist das Grid größer als der Staat, und
## das Rathaus stünde sonst auf gesperrtem Land.
func _place_initial_town_hall() -> void:
	if building_scene == null:
		push_warning("BuildController: building_scene fehlt – kein Rathaus.")
		return

	var data := _registry.get_data(TOWN_HALL_ID)
	if data == null:
		push_warning("BuildController: kein Gebäudetyp '%s' – kein Rathaus." % TOWN_HALL_ID)
		return

	var size := data.get_footprint()
	var origin := start_town_hall_origin(_grid.active_bounds(), size)

	# Eigene Kopie wie beim normalen Platzieren (Level/Upgrades, HT-E16).
	var town_hall := _spawn_building(data.duplicate(), origin, size)

	if not _grid.occupy_area(origin, size, town_hall):
		push_warning("BuildController: Rathaus-Bereich %s nicht frei." % origin)
		town_hall.queue_free()
		return

	# Das Rathaus steht von Beginn an im Staat - es ist damit auch von Beginn an
	# entdeckt (HT-193), sonst waere die einzige Silhouette ein Gebaeude, das der
	# Spieler laengst vor sich sieht.
	_game_state.discover_building(TOWN_HALL_ID)


## Ursprungszelle des Start-Rathauses in einer bebaubaren Fläche (HT-115): so
## mittig wie es geht, bei ungerader Restbreite eine Zelle nach links/oben.
## Statisch und seiteneffektfrei, damit die Rechnung ohne Szenenbaum prüfbar
## bleibt.
static func start_town_hall_origin(bounds: Rect2i, size: Vector2i) -> Vector2i:
	return bounds.position + (bounds.size - size) / 2


# --- Spielstand (HT-E20) ---------------------------------------------------
# Der SaveManager kennt die Szene nicht: er ruft `capture_buildings()` zum
# Sichern und `rebuild_from_save()` zum Laden. Das eigentliche Erzeugen und
# Einhängen der Gebäude-Knoten passiert nur hier.

## Hängt ein Gebäude an seinen Platz in der Welt: eigene Datenkopie, Position im
## Mittelpunkt der belegten Zellen und die Ursprungszelle, aus der die
## Standort-Streuung folgt (HT-159). Belegt das Grid **nicht** – das entscheidet
## der Aufrufer, der die Regeln kennt.
##
## Ein Weg für alle drei Anlässe (Spielstart, Bau, Spielstand), damit ein
## geladenes Gebäude garantiert genauso dasteht wie das gerade gebaute.
func _spawn_building(
	data: BuildingData,
	origin: Vector2i,
	size: Vector2i,
	ends_at: float = 0.0,
	pending_level: int = 0
) -> Building:
	var building := building_scene.instantiate() as Building
	building.data = data
	# Vor dem Einhängen: `Building._ready()` baut die Darstellung auf und braucht
	# die Zelle schon für Drehung und Versatz – und einen laufenden Bauschritt
	# (HT-E33) schon, um statt des Modells die Baustelle zu zeigen.
	building.origin_cell = origin
	building.begin_construction(ends_at, pending_level)
	building.construction_finished.connect(_on_construction_finished.bind(building))
	_buildings_root.add_child(building)
	building.global_position = GridState.area_to_world(origin, size)
	return building


## Serialisierbare Liste aller platzierten Gebäude: Typ-id, Ursprungszelle
## (kleinste Ecke) und Ausbaustufe.
func capture_buildings() -> Array:
	var entries: Array = []
	for node in _grid.get_all_buildings():
		var building := node as Building
		if building == null or building.data == null:
			continue
		entries.append(SaveLedger.building_entry(
			building.data.id,
			_origin_cell_of(node),
			building.data.level,
			building.construction_ends_at,
			building.pending_level
		))
	return entries


## Grundfläche eines gebauten Gebäudes aus seinen Daten (HT-156). 1×1, wenn das
## Gebäude keine Daten mitbringt – dann ist ohnehin nichts zu belegen.
func _footprint_of(building: Node) -> Vector2i:
	var node := building as Building
	if node == null or node.data == null:
		return Vector2i.ONE
	return node.data.get_footprint()


## Kleinste belegte Zelle eines (ggf. mehrfeldigen) Gebäudes.
func _origin_cell_of(building: Node) -> Vector2i:
	var origin := Vector2i(GridState.GRID_SIZE, GridState.GRID_SIZE)
	for cell in _grid.get_occupied_cells():
		if _grid.get_building(cell) == building:
			origin.x = mini(origin.x, cell.x)
			origin.y = mini(origin.y, cell.y)
	return origin


## Entfernt alle Gebäude und baut sie aus den Spielstand-Einträgen neu auf.
## Jede Belegung stößt über `GridManager.cell_changed` die Neuberechnung der
## Fach-Manager an – Einkommensrate, Kapazität & Co. stellen sich damit von
## selbst wieder ein.
func rebuild_from_save(entries: Array) -> void:
	_clear_all_buildings()
	for entry in entries:
		_spawn_saved_building(entry)


## Setzt die Welt auf einen echten Erststart zurück (HT-80): alle Gebäude weg,
## Grid leer, das Start-Rathaus neu in der Mitte. Der SaveManager ruft das aus
## `new_game()` auf, nachdem er Ressourcen und Skills zurückgesetzt hat.
func reset_to_new_game() -> void:
	_clear_all_buildings()
	_place_initial_town_hall()


## Räumt Auswahl, Platzier-Modus und alle Gebäude-Knoten ab und leert das Grid.
func _clear_all_buildings() -> void:
	deselect()
	cancel_placement()

	for node in _grid.get_all_buildings():
		node.queue_free()
	_grid.reset_grid()


func _spawn_saved_building(entry: Dictionary) -> void:
	if building_scene == null:
		return

	var id := StringName(entry.get("id", ""))
	var data := _registry.get_data(id)
	if data == null:
		push_warning("BuildController: Spielstand kennt Gebäude '%s' nicht – übersprungen." % id)
		return

	var origin := SaveLedger.entry_origin(entry)
	# Die Grundfläche steht nicht im Spielstand, sondern in den Daten (HT-156):
	# ein Gebäude belegt nach dem Laden dieselben Zellen wie beim Speichern,
	# solange sein Typ dieselbe Grundfläche hat.
	var size := data.get_footprint()

	var saved_data := data.duplicate()
	saved_data.level = maxi(1, int(entry.get("level", 1)))

	# Ein Bauschritt, der beim Speichern noch lief, läuft weiter (HT-E33): der
	# Fertigstellungs-Zeitpunkt ist absolut, die Restzeit stimmt also auch nach
	# einer Pause. War er in der Zwischenzeit fällig, schließt das Gebäude ihn
	# beim Betreten des Baums selbst ab – genau so wird ein Bau offline fertig.
	var building := _spawn_building(
		saved_data,
		origin,
		size,
		SaveLedger.entry_construction_ends_at(entry),
		SaveLedger.entry_pending_level(entry)
	)

	if not _grid.occupy_area(origin, size, building):
		push_warning("BuildController: Spielstand-Gebäude '%s' bei %s passt nicht – übersprungen." % [id, origin])
		building.queue_free()


func _process(_delta: float) -> void:
	_update_hover()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("build_demolish"):
		demolish_selected()
		return

	if event.is_action_pressed("build_upgrade"):
		upgrade_selected()
		return

	var touch := event as InputEventScreenTouch
	if touch != null:
		_handle_touch(touch)
		return

	var drag := event as InputEventScreenDrag
	if drag != null:
		_handle_touch_drag(drag)
		return

	if event is InputEventMouseMotion or event is InputEventMouseButton:
		# Zurück an der Maus (Editor/Desktop): Hover wieder erlauben.
		_pointer_is_touch = false

	var click := event as InputEventMouseButton
	if click != null:
		if click.button_index == MOUSE_BUTTON_LEFT and click.pressed:
			_on_primary_click(click.position)
			get_viewport().set_input_as_handled()
		elif click.button_index == MOUSE_BUTTON_RIGHT:
			_handle_secondary_button(click)
		return

	var move := event as InputEventMouseMotion
	if move != null and _secondary_down:
		if not is_tap(_secondary_start_position.distance_to(move.position), tap_slop_px):
			_secondary_moved = true


## Rechte Maustaste: gedrückt gehalten und gezogen dreht sie die Kamera
## (`CameraRig`, HT-200). Der Controller bricht darum erst beim Loslassen ab –
## und nur, wenn der Zeiger stehengeblieben ist. Dieselbe Unterscheidung wie
## Tipp gegen Kamera-Pan beim Finger, nur für den Rechtsklick.
func _handle_secondary_button(click: InputEventMouseButton) -> void:
	if click.pressed:
		_secondary_down = true
		_secondary_start_position = click.position
		_secondary_moved = false
		return

	var was_moved := _secondary_moved
	_secondary_down = false
	_secondary_moved = false
	if not was_moved:
		_on_secondary_click()


# --- Touch-Gesten (HT-83) ------------------------------------------------
# Maus-Emulation aus Touch ist projektweit abgeschaltet (`project.godot`),
# darum behandelt der Controller Finger explizit: kurzer Tipp = wählen /
# bestätigen (derselbe Pfad wie ein Linksklick), langer Druck = Kontextmenü,
# Bewegung über den Slop = die Geste gehört der Kamera (Pan/Pinch).

func _handle_touch(touch: InputEventScreenTouch) -> void:
	_pointer_is_touch = true

	if touch.pressed:
		if _touch_active:
			# Zweiter Finger: das wird ein Kamera-Pinch, kein Tipp.
			_cancel_touch_gesture()
			return
		_touch_active = true
		_touch_index = touch.index
		_touch_start_position = touch.position
		_touch_moved = false
		_long_press_fired = false
		_long_press_timer.start(long_press_seconds)
		return

	# Losgelassen.
	if not _touch_active or touch.index != _touch_index:
		return
	_long_press_timer.stop()
	var was_moved := _touch_moved
	var long_fired := _long_press_fired
	_touch_active = false
	_touch_index = -1
	if not was_moved and not long_fired:
		_on_primary_click(_touch_start_position)


func _handle_touch_drag(drag: InputEventScreenDrag) -> void:
	if not _touch_active or drag.index != _touch_index:
		return
	if is_tap(_touch_start_position.distance_to(drag.position), tap_slop_px):
		return
	# Der Finger ist gewandert – die Kamera pannt, der Controller hält still.
	_touch_moved = true
	_long_press_timer.stop()


func _cancel_touch_gesture() -> void:
	_touch_active = false
	_touch_index = -1
	_long_press_fired = false
	_long_press_timer.stop()


func _on_long_press_timeout() -> void:
	if not _touch_active or _touch_moved:
		return
	_long_press_fired = true
	_on_long_press(_touch_start_position)


## Langer Druck auf ein gebautes Gebäude: es auswählen und die `GameUi` bitten,
## das Kontextmenü am Finger zu öffnen. Im Platzier-Modus und auf freiem Boden
## bleibt der Long-Press ohne Wirkung.
func _on_long_press(screen_position: Vector2) -> void:
	if _placement_data != null:
		return
	var cell := _cell_at(screen_position)
	if cell == GridState.INVALID_CELL:
		return
	var building := _grid.get_building(cell) as Building
	if building == null:
		return
	select_building_at(cell)
	context_requested.emit(building, screen_position)


## Ob eine Berührung als Tipp zählt: der Finger ist unter `slop_px` geblieben
## (sonst ist es ein Kamera-Pan). Rein, seiteneffektfrei (getestet).
static func is_tap(travel_px: float, slop_px: float) -> bool:
	return travel_px <= slop_px


## Aktuell unter der Maus liegende Zelle (`INVALID_CELL`, wenn keine).
func get_hover_cell() -> Vector2i:
	return _hover_cell


# --- Hover --------------------------------------------------------------

## Ohne gewählte Zielzelle folgt die Vorschau (HT-150) der Maus – sie zeigt schon
## beim Überfahren, wie groß das Gebäude ist und ob es hier ginge. Außerhalb des
## Platzier-Modus gibt es nichts vorzuschauen.
func _update_hover() -> void:
	# Auf Touch gibt es kein Hover – der Zeiger ist ein Finger, die Maus-Position
	# steht still. Dort steht die Vorschau erst auf der angetippten Zelle.
	if _pointer_is_touch or _placement_data == null:
		return

	var previous: Vector2i = _hover_cell
	_hover_cell = _cell_at(get_viewport().get_mouse_position())

	# Eine gewählte Zielzelle hat Vorrang: die Vorschau bleibt dort stehen, wo
	# gebaut würde, statt unter dem Mauszeiger wegzuwandern.
	if GridState.is_valid_cell(_target_cell):
		return

	if _hover_cell == GridState.INVALID_CELL:
		_ghost.hide_ghost()
		return

	_ghost.set_cell(_hover_cell)
	# Der Zustand hängt an der Zelle – ohne Ziel heißt das: an der Hover-Zelle.
	if _hover_cell != previous:
		_update_placement_status()
		placement_impact_changed.emit(get_placement_impact())


## Raycast Kamera -> Boden für einen Bildschirmpunkt, Trefferpunkt -> Zelle.
## `INVALID_CELL` bei Fehlschlag.
##
## Klicks rechnen ihre **eigene** Position um statt die Hover-Zelle des letzten
## Frames zu nehmen: auf Touch springt der Finger zwischen zwei Frames, und ein
## Bau auf der falschen Zelle wäre nicht mehr zu erklären.
func _cell_at(screen_position: Vector2) -> Vector2i:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return GridState.INVALID_CELL

	var from := camera.project_ray_origin(screen_position)
	var to := from + camera.project_ray_normal(screen_position) * 1000.0

	var query := PhysicsRayQueryParameters3D.create(from, to, ground_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return GridState.INVALID_CELL
	return GridState.world_to_cell(hit["position"])


# --- Klicks ---------------------------------------------------------------

func _on_primary_click(screen_position: Vector2) -> void:
	_hover_cell = _cell_at(screen_position)
	if _hover_cell == GridState.INVALID_CELL:
		return

	if _placement_data != null:
		set_target_cell(_hover_cell)
		# Schnellbau (HT-152): eine gültige Zelle wird sofort bebaut. Eine
		# ungültige bleibt folgenlos – die Vorschau steht rot da und die
		# Platzier-Leiste sagt, was fehlt. Ein Fehlkauf durch einen
		# danebengegangenen Tipp bleibt damit unmöglich.
		var status: StringName = get_placement_status()
		if should_build_immediately(_quick_build, status):
			confirm_placement()
		elif status != PLACEMENT_OK:
			# Der Tipp auf eine gesperrte Zelle ist ein Bau-Versuch, auch ohne
			# Bestätigen-Schritt (HT-186): er bekommt seinen Grund dort, wo der
			# Finger gerade war, statt still zu bleiben.
			_reject_at_cell(_hover_cell, status)
		return

	if _grid.is_free(_hover_cell):
		if _selected_building == null:
			empty_cell_tapped.emit(_hover_cell)
		deselect()
	else:
		select_building_at(_hover_cell)


## Rechtsklick ist der Rückwärtsgang: erst den Platzier-Modus verlassen, sonst
## die Auswahl aufheben.
func _on_secondary_click() -> void:
	if _placement_data != null:
		cancel_placement()
	else:
		deselect()


# --- Platzier-Modus (HT-65) -----------------------------------------------

## Startet den Platzier-Modus für einen Gebäudetyp. `null` beendet ihn.
func start_placement(data: BuildingData) -> void:
	if data == null:
		cancel_placement()
		return

	deselect()
	_placement_data = data
	_ghost.set_building(data, _game_state.is_building_discovered(data.id), data.get_footprint())
	_set_target(GridState.INVALID_CELL)
	placement_changed.emit(data)
	_update_placement_status()


## Beendet den Platzier-Modus (Abbrechen-Button, Rechtsklick, Auswahl eines
## Gebäudes in der Welt).
func cancel_placement() -> void:
	if _placement_data == null:
		return
	_placement_data = null
	_set_target(GridState.INVALID_CELL)
	_ghost.clear()
	placement_changed.emit(null)
	_update_placement_status()


## Der Gebäudetyp im Platzier-Modus (`null`, wenn keiner aktiv ist).
func get_placement_data() -> BuildingData:
	return _placement_data


## Wählt die Zelle, auf der beim Bestätigen gebaut wird.
func set_target_cell(cell: Vector2i) -> void:
	if _placement_data == null:
		return
	_set_target(cell)
	_update_placement_status()


## Die aktuell markierte Zielzelle.
func get_target_cell() -> Vector2i:
	return _target_cell


## Was dem Bau an der markierten Zelle gerade im Weg steht – oder `PLACEMENT_OK`.
## Die Reihenfolge der Prüfungen entspricht der Reihenfolge, in der der Spieler
## sie beheben würde: erst eine Zelle, dann die Freischaltung, dann die
## Ressourcen.
func get_placement_status() -> StringName:
	return get_status_for_cell(_target_cell)


## Derselbe Regelsatz für eine **beliebige** Zelle. Die Vorschau (HT-150) fragt
## damit schon beim Überfahren, ob es hier ginge – ohne dass ein Hover die
## gewählte Zielzelle überschreiben müsste.
func get_status_for_cell(cell: Vector2i) -> StringName:
	if _placement_data == null or not GridState.is_valid_cell(cell):
		return PLACEMENT_NO_TARGET
	# Die Zielzelle ist die kleinste Ecke: geprüft wird der ganze Grundriss
	# (HT-156), sonst ließe sich ein 2×2 halb über den Rand setzen.
	#
	# Der Rand des Staatsgebiets (HT-114) zuerst: das ist ein anderer Grund als
	# „belegt" und er soll auch so benannt werden – er löst sich nicht durch eine
	# Nachbarzelle, sondern durch den nächsten Rathaus-Ausbau.
	if not _grid.is_area_active(cell, _placement_data.get_footprint()):
		return PLACEMENT_LOCKED_LAND
	if not _grid.is_area_free(cell, _placement_data.get_footprint()):
		return PLACEMENT_OCCUPIED
	# Großprojekte (HT-129) haben zwei zusätzliche Nein: es steht schon eines,
	# oder ihre Bedingung ist noch nicht erfüllt. Beides vor dem Geld – der
	# Spieler soll nicht erst sparen, um dann abzuprallen.
	var wonder := _placement_data as WonderData
	if wonder != null and _wonders != null:
		if wonder.unique and _wonders.is_placed(wonder.id):
			return PLACEMENT_BUILT
		if not _wonders.is_unlocked(wonder.id):
			return PLACEMENT_LOCKED
	if BuildingCosts.unlock_level(_placement_data) > _game_state.state_level:
		return PLACEMENT_LOCKED
	if not _economy.can_afford(BuildingCosts.build_cost(_placement_data)):
		return PLACEMENT_NO_MONEY
	if not _progression.has_capacity_for(BuildingCosts.capacity_cost(_placement_data)):
		return PLACEMENT_NO_CAPACITY
	# Zuletzt die Bauarbeiter (HT-E33): das ist der Grund, der sich am schnellsten
	# von selbst erledigt – er soll nicht die anderen verdecken.
	if _construction != null and not _construction.has_free_builder():
		return PLACEMENT_NO_BUILDER
	return PLACEMENT_OK


## Baut das aktive Gebäude auf der markierten Zelle. Liefert `true` bei Erfolg;
## sonst erklärt ein Toast, was fehlt. Der Platzier-Modus bleibt danach aktiv,
## nur die Zielmarkierung wird zurückgesetzt – so lassen sich mehrere Gebäude
## hintereinander setzen.
func confirm_placement() -> bool:
	if building_scene == null:
		push_warning("BuildController: building_scene ist nicht gesetzt – nichts zu platzieren.")
		return false

	var status: StringName = get_placement_status()
	if status != PLACEMENT_OK:
		_notify_placement_blocked(status)
		return false

	var cell: Vector2i = _target_cell
	var size: Vector2i = _placement_data.get_footprint()

	# Die Nachbarschafts-Wirkung **vor** der Belegung ablesen (HT-148): danach
	# ist die Zelle nicht mehr frei und `get_placement_impact()` liefert nichts
	# mehr. Gezeigt wird sie erst, wenn der Bau wirklich zustande gekommen ist.
	var impact: Dictionary = get_placement_impact()

	# Jede Instanz bekommt eine eigene Kopie, damit Pro-Gebäude-Zustände
	# (Level, Upgrades – HT-E16) nicht die geteilte Katalog-Resource verändern.
	# Sie startet gleich als Baustelle: gebaut wird seit HT-E33 nichts mehr
	# sofort, und wie lange Stufe 1 dauert, sagt `BuildTimes`.
	var ends_at: float = BuildTimes.completion_time(
		_placement_data, 1, Time.get_unix_time_from_system()
	)
	var building := _spawn_building(_placement_data.duplicate(), cell, size, ends_at)

	if not _grid.occupy_area(cell, size, building):
		building.queue_free()
		return false

	# Erst nach erfolgreicher Belegung abbuchen; die Prüfung oben stellt sicher,
	# dass das Geld reicht.
	_economy.spend(BuildingCosts.build_cost(_placement_data))

	if ends_at > 0.0:
		# Ein Bauarbeiter ist jetzt gebunden.
		_refresh_builders()
	else:
		# Ein Gebäudetyp ohne Bauzeit steht sofort – derselbe Abschluss-Weg,
		# nur ohne Warten. `false`, weil ein Neubau nie ein Ausbau ist.
		_on_construction_finished(false, building)

	# Der **erste** Bau eines Typs deckt seine Ansicht dauerhaft auf (HT-193) –
	# nicht das Erreichen des Staatslevels, nicht das Auswählen der Karte. Ein
	# späterer Abriss nimmt das nicht zurück.
	if _game_state.discover_building(_placement_data.id):
		_ghost.set_building(_placement_data, true, _placement_data.get_footprint())

	# Ein Großprojekt hat einen eigenen Anfang (HT-203): es ist kein Haus, das
	# man hinstellt, sondern ein Vorhaben, das beginnt. Gemeldet wird das dort,
	# wo auch seine Fertigstellung gemeldet wird – im `WonderLedger`.
	var started_wonder := building.data as WonderData
	if started_wonder != null and _wonders != null:
		_wonders.start(started_wonder.id)

	_announce_synergy(cell, size, impact)
	building_placed.emit(building.data, cell)

	_set_target(GridState.INVALID_CELL)
	_update_placement_status()
	return true


## Meldet den Nachbarschafts-Beitrag des eben gesetzten Baus, sofern es einen
## gibt (HT-148). Genau ein Signal je Bau – die UI muss nicht entscheiden, ob
## sie etwas doppelt zeigt.
func _announce_synergy(cell: Vector2i, size: Vector2i, impact: Dictionary) -> void:
	if not bool(impact.get("valid", false)):
		return

	var happiness: float = float(impact.get("synergy_happiness", 0.0))
	var income: float = float(impact.get("synergy_income", 0.0))
	if absf(happiness) < SYNERGY_EPSILON and absf(income) < SYNERGY_EPSILON:
		return

	var anchor: Vector3 = GridState.area_to_world(cell, size)
	synergy_applied.emit(anchor + Vector3.UP * WORLD_TEXT_LIFT, happiness, income)


# --- Bauzeit & Bauarbeiter (Epic HT-E33) ------------------------------------
# Der Controller führt keine Uhr: die gehört dem Gebäude, das gebaut wird
# (`Building.begin_construction`). Hier steht nur, was **um** einen Bauschritt
# herum passiert – wer ihn bezahlt, wer ihn blockiert und was danach neu
# gerechnet werden muss.

## Ein Bauschritt ist fertig: die Fach-Manager rechnen neu (ein Ausbau hat gerade
## erst seine Stufe bekommen), der Bauarbeiter ist wieder frei, und ein
## Großprojekt wird jetzt – und keine Sekunde früher – wirksam.
func _on_construction_finished(was_upgrade: bool, building: Building) -> void:
	# `is_instance_valid`, nicht nur `null`: ein Gebäude aus dem Spielstand, das
	# nicht ins Grid gepasst hat, ist beim aufgeschobenen Abschluss schon
	# abgeräumt.
	if not is_instance_valid(building):
		return

	var cell: Vector2i = _grid.get_building_cell(building)
	if GridState.is_valid_cell(cell):
		_grid.notify_building_changed(cell)

	_refresh_builders()

	var wonder := building.data as WonderData
	if wonder != null and _wonders != null:
		_wonders.complete(wonder.id)

	construction_finished.emit(was_upgrade, building)


## Sagt dem `ConstructionManager`, dass sich die Zahl der belegten Bauarbeiter
## geändert haben könnte. Nötig, weil eine Fertigstellung nichts am Grid ändert –
## Bauen und Abreißen merkt er selbst.
func _refresh_builders() -> void:
	if _construction != null:
		_construction.refresh()


# --- Schnellbau (HT-152) ---------------------------------------------------

## Schaltet den Schnellbau um: ein Tipp auf eine gültige Zelle baut dann sofort.
##
## Verwirft bewusst **nichts** – eine schon gewählte Zielzelle bleibt stehen,
## damit ein Umschalten mitten im Platzieren nicht von vorne anfangen lässt.
## Die Ablage der Einstellung ist nicht Sache des Controllers: wer umschaltet
## (Platzier-Leiste, Pause-Menü), schreibt sie in `Settings` – von dort kommt sie
## über `changed` auch hier wieder an.
func set_quick_build(enabled: bool) -> void:
	_quick_build = enabled


## Ist der Schnellbau gerade aktiv?
func is_quick_build() -> bool:
	return _quick_build


## Soll ein Tipp sofort bauen? Nur mit eingeschaltetem Schnellbau UND einem
## Zustand, der den Bau erlaubt – jeder andere Zustand bleibt folgenlos, damit
## ein danebengegangener Tipp nichts kostet. Rein und seiteneffektfrei (getestet).
static func should_build_immediately(quick_build: bool, status: StringName) -> bool:
	return quick_build and status == PLACEMENT_OK


func _on_setting_changed(key: StringName, value: Variant) -> void:
	if key == SettingsStore.KEY_QUICK_BUILD:
		_quick_build = bool(value)


# --- Wirkungs-Vorschau (HT-154) --------------------------------------------
# Die Game-DNA sagt: die Anordnung entscheidet, nicht der kurze Weg. Genau diese
# Entscheidung konnte der Spieler bisher nicht treffen – er sah die Wirkung einer
# Position erst, *nachdem* er gebaut hatte. Diese Rechnung beantwortet vorher:
# was bringt dieses Gebäude an genau dieser Zelle, Nachbarschaft eingerechnet?
#
# Sie dupliziert keine Formel: Einkommen kommt aus `EconomyLedger`, die
# Nachbarschafts-Paare aus dem `SynergyCatalog`, die Kennwerte je Stufe aus der
# `BuildingData`. Neu ist hier nur, dass all das auf eine **hypothetische**
# Zelle angewendet wird.

## Aufbau des Wirkungs-Dictionarys – zugleich das Ergebnis, wenn es nichts zu
## zeigen gibt (kein Platzier-Modus, keine gültige Zelle). `valid` sagt der UI,
## ob die Zahlen etwas bedeuten; die `synergy_*`-Anteile stehen zusätzlich einzeln
## da, damit sich der Nachbarschafts-Beitrag als solcher ausweisen lässt.
static func empty_impact() -> Dictionary:
	return {
		"valid": false,
		"income": 0.0,
		"synergy_income": 0.0,
		"jobs": 0,
		"housing": 0,
		"happiness": 0.0,
		"synergy_happiness": 0.0,
	}


## Was das aktive Gebäude an der aktuellen Zelle (Ziel, sonst Hover) einbringt.
## `income` ist die Minutenrate inklusive Job-Deckung und Synergie-Faktor,
## `synergy_income` der Anteil daran, den erst die Nachbarschaft dieser Zelle
## ausmacht (kann negativ sein – Fabrik neben Krankenhaus).
func get_placement_impact() -> Dictionary:
	var impact: Dictionary = empty_impact()
	if _placement_data == null:
		return impact

	var cell: Vector2i = _target_cell if GridState.is_valid_cell(_target_cell) else _hover_cell
	if not _grid.is_free(cell):
		return impact

	var pairs: Array = SynergyCatalog.pairs_for_candidate(_grid, cell, _placement_data.id)
	var synergy := get_node_or_null("/root/SynergyRegistry") as SynergyCatalog
	var happiness_bonus: float = 0.0
	var productivity_bonus: float = 0.0
	if synergy != null:
		happiness_bonus = synergy.sum_effect_for_pairs(pairs, &"happiness")
		productivity_bonus = synergy.sum_effect_for_pairs(pairs, &"productivity")

	# Dasselbe Gebäude einmal ohne und einmal mit dem Synergie-Beitrag *dieser*
	# Zelle – die Differenz ist der Nachbarschafts-Anteil am Einkommen.
	var base: float = (
		EconomyLedger.building_income(_placement_data, _economy.job_coverage)
		* _economy.income_multiplier
	)
	var without: float = base * EconomyLedger.synergy_income_factor(_economy.synergy_productivity_sum)
	var with_neighbours: float = base * EconomyLedger.synergy_income_factor(
		_economy.synergy_productivity_sum + productivity_bonus
	)

	impact["valid"] = true
	impact["income"] = with_neighbours
	impact["synergy_income"] = with_neighbours - without
	impact["jobs"] = _placement_data.get_jobs()
	impact["housing"] = _placement_data.get_population_capacity()
	impact["happiness"] = _placement_data.get_happiness()
	impact["synergy_happiness"] = happiness_bonus
	return impact


func _set_target(cell: Vector2i) -> void:
	var changed: bool = cell != _target_cell
	_target_cell = cell
	if GridState.is_valid_cell(cell):
		_ghost.set_cell(cell)
	elif GridState.is_valid_cell(_hover_cell) and not _pointer_is_touch:
		# Ziel weg, Maus noch über dem Grid: die Vorschau geht zurück an den
		# Zeiger, statt für einen Frame zu verschwinden.
		_ghost.set_cell(_hover_cell)
	else:
		# Ohne Maus zieht die Vorschau keinem Zeiger hinterher – nach einem Bau
		# (oder am Ende des Modus) stünde sie sonst auf der eben belegten Zelle.
		_ghost.hide_ghost()

	# Die Wirkungs-Vorschau (HT-154) hängt an der Zelle, nicht am Frame: nur ein
	# echter Zellwechsel stößt die Nachbarschafts-Rechnung an.
	if changed:
		placement_impact_changed.emit(get_placement_impact())


## Ermittelt den Zustand und verteilt ihn: an die Vorschau in der Welt und – nur
## bei echter Änderung – als Signal an die Platzier-Leiste.
##
## Ohne gewählte Zielzelle zählt die Hover-Zelle: sonst stünde die Vorschau schon
## unter dem Zeiger, hätte aber noch keine Aussage.
func _update_placement_status() -> void:
	var cell: Vector2i = _target_cell if GridState.is_valid_cell(_target_cell) else _hover_cell
	var status: StringName = get_status_for_cell(cell)
	if _ghost != null:
		_ghost.set_status(status)
	if status == _last_status:
		return
	_last_status = status
	placement_status_changed.emit(status)


func _on_placement_condition_changed(_value: Variant) -> void:
	if _placement_data != null:
		_update_placement_status()


## Antwort auf einen Bau-Versuch, der nicht durchgeht (Bestätigen-Button,
## Tastatur, Doppeltipp im selben Frame).
##
## Seit HT-186 steht der Grund **an der Zelle**, sobald es eine gibt: dorthin
## schaut der Spieler. Der Toast ist der Fall ohne Zelle geblieben – „zuerst ein
## freies Feld antippen" hat keinen Ort, an dem es stehen könnte. Genau eine der
## beiden Antworten kommt; zwei Formulierungen desselben Neins wären eine zu viel.
##
## Die Meldung nach außen (`action_blocked`) steht **vor** den Rückgaben: sie
## gilt auch dann, wenn es gerade keinen Text gibt. Ein Fehlversuch ohne
## sichtbaren Text soll trotzdem hörbar sein.
func _notify_placement_blocked(status: StringName) -> void:
	action_blocked.emit(status)
	if _placement_data == null:
		return

	var cell: Vector2i = _target_cell if GridState.is_valid_cell(_target_cell) else _hover_cell
	if GridState.is_valid_cell(cell) and status != PLACEMENT_NO_TARGET:
		# Über dieselbe Sperre wie ein Tipp: zweimal „Bauen" in derselben Sekunde
		# ist derselbe Wunsch und bekommt eine Antwort, nicht zwei.
		_reject_at_cell(cell, status)
		return

	# Ohne Zelle bleibt genau ein Grund übrig: es ist noch keine gewählt. Alle
	# anderen `PLACEMENT_*` setzen eine gültige Zelle voraus – `get_status_for_cell`
	# beantwortet eine ungültige immer mit `PLACEMENT_NO_TARGET`.
	if _toast != null:
		_toast.show_message("Zuerst ein freies Feld antippen")


# --- Grund an der Zelle (HT-186) --------------------------------------------
# Der Grund steht seit HT-151 als Farbe auf der Vorschau und seit HT-65 als Satz
# in der Platzier-Leiste. Beides bleibt – aber die Leiste steht unten links, und
# der Blick des Spielers ist in diesem Moment in der Bildmitte, auf der Zelle,
# die er gerade angetippt hat. Dort steht ab jetzt auch der Klartext.

## Beantwortet einen Fehlversuch auf `cell`, sofern er nicht gerade schon
## beantwortet wurde (`REJECT_REPEAT_SECONDS`). Anders als
## `_notify_placement_blocked` meldet das **kein** `action_blocked`: der Tipp auf
## eine gesperrte Zelle ist ein Wunsch, keine abgewiesene Aktion – er hat den
## Bau nie ausgelöst, und ein Fehlklang bei jedem Suchen wäre eine Strafe fürs
## Ausprobieren.
func _reject_at_cell(cell: Vector2i, status: StringName) -> void:
	var now: int = Time.get_ticks_msec()
	if (
		cell == _last_reject_cell
		and status == _last_reject_status
		and now < _last_reject_msec + int(REJECT_REPEAT_SECONDS * 1000.0)
	):
		return
	_emit_rejection(cell, status)


## Schickt den Grund an die UI und lässt das Gebäude, das im Weg steht, kurz
## aufleuchten. Merkt sich den Versuch für die Wiederholungs-Sperre.
func _emit_rejection(cell: Vector2i, status: StringName) -> void:
	_last_reject_cell = cell
	_last_reject_status = status
	_last_reject_msec = Time.get_ticks_msec()

	if status == PLACEMENT_OCCUPIED:
		var blocker := _blocking_building(cell)
		if blocker != null:
			blocker.flash_blocked()

	var size: Vector2i = _placement_data.get_footprint() if _placement_data != null else Vector2i.ONE
	var anchor: Vector3 = GridState.area_to_world(cell, size) + Vector3.UP * WORLD_TEXT_LIFT
	placement_rejected.emit(anchor, status, rejection_detail(cell, status))


## Das Gebäude, das dem Bau auf `cell` im Weg steht. Gesucht wird über den ganzen
## Grundriss (HT-156): bei einem 2×2 kann die Ecke frei sein und trotzdem ein
## Nachbarfeld belegt – gemeint ist dann das Gebäude auf diesem Nachbarfeld.
func _blocking_building(cell: Vector2i) -> Building:
	var size: Vector2i = _placement_data.get_footprint() if _placement_data != null else Vector2i.ONE
	for area_cell in GridState.cells_in_area(cell, size):
		var building := _grid.get_building(area_cell) as Building
		if building != null:
			return building
	return null


## Die Zahlen und Namen hinter einem Fehlversuch – alles, was die UI braucht, um
## einen Satz daraus zu machen, und nichts davon ein Satz.
##
## Öffentlich und ohne Seiteneffekte, damit sich die Zuordnung ohne Szenenbaum
## prüfen lässt; die Schlüssel fehlen, wo sie zum Grund nichts beitragen – die UI
## fragt sie mit Vorgabewert ab.
func rejection_detail(cell: Vector2i, status: StringName) -> Dictionary:
	var detail: Dictionary = {}
	if _placement_data == null:
		return detail

	match status:
		PLACEMENT_BUILT:
			detail["building"] = _placement_data.display_name
		PLACEMENT_OCCUPIED:
			var blocker := _blocking_building(cell)
			if blocker != null and blocker.data != null:
				detail["blocker"] = blocker.data.display_name
		PLACEMENT_LOCKED:
			var wonder := _placement_data as WonderData
			if wonder != null:
				detail["unlock_text"] = wonder.unlock_text()
			else:
				detail["level"] = BuildingCosts.unlock_level(_placement_data)
		PLACEMENT_NO_MONEY:
			detail["missing"] = maxf(
				BuildingCosts.build_cost(_placement_data) - _game_state.money, 0.0
			)
		PLACEMENT_NO_CAPACITY:
			detail["missing"] = maxi(
				BuildingCosts.capacity_cost(_placement_data) - _progression.free_capacity(), 0
			)
		PLACEMENT_NO_BUILDER:
			detail["builders"] = BuildTimes.BUILDER_COUNT

	return detail


# --- Auswahl --------------------------------------------------------------

## Wählt das Gebäude auf `cell` aus (Tipp in der Welt). Eine leere oder
## ungültige Zelle lässt die Auswahl unverändert.
##
## Gemerkt wird die **Ursprungszelle** des Gebäudes, nicht die angetippte: bei
## einem Mehrfeld-Gebäude (HT-156) trifft der Finger irgendeine seiner Zellen,
## abgerissen und markiert wird aber immer der ganze Grundriss.
func select_building_at(cell: Vector2i) -> void:
	var building := _grid.get_building(cell) as Building
	if building == null:
		return
	var size := _footprint_of(building)
	_selected_building = building
	_selected_cell = _origin_cell_of(building)
	_selection_marker.visible = true
	_selection_marker.scale = Vector3(float(size.x), 1.0, float(size.y))
	_selection_marker.global_position = (
		GridState.area_to_world(_selected_cell, size) + Vector3.UP * SELECTION_LIFT
	)
	selection_changed.emit(building)


## Hebt die Auswahl auf. Feuert nur, wenn vorher etwas ausgewählt war.
func deselect() -> void:
	if _selected_building == null:
		return
	_selected_building = null
	_selected_cell = GridState.INVALID_CELL
	_selection_marker.visible = false
	selection_changed.emit(null)


## Das ausgewählte Gebäude (`null`, wenn keins ausgewählt ist).
func get_selected_building() -> Building:
	return _selected_building as Building


# --- Abreißen (HT-68) -----------------------------------------------------

## Reißt das ausgewählte Gebäude ab und erstattet `refund_ratio` der Baukosten –
## zuzüglich der Skill-Boni, die `BuildingCosts.refund_ratio()` daraufschlägt
## (HT-165). Einzigartige Gebäude (Rathaus, HT-E17) prallen mit Hinweis ab.
func demolish_selected() -> bool:
	if _selected_building == null or not GridState.is_valid_cell(_selected_cell):
		action_blocked.emit(BLOCKED_NO_SELECTION)
		return false

	var building := _selected_building as Building
	if building != null and building.data != null and not building.data.demolishable:
		if _toast != null:
			_toast.show_message("%s kann nicht abgerissen werden" % building.data.display_name)
		action_blocked.emit(BLOCKED_NOT_DEMOLISHABLE)
		return false

	var refund := _building_cost(_selected_building) * BuildingCosts.refund_ratio(refund_ratio)
	_economy.earn(refund)

	# Ein abgerissenes Großprojekt ist keines mehr: Bauzeit und Wirkung gehen mit
	# (HT-132). Die Wonder-`.tres` sind `demolishable = false`, hier kommt also
	# gerade keines an – die Zeile steht, damit ein späteres abreißbares
	# Großprojekt keine hängengebliebene Wirkung hinterlässt.
	if _wonders != null and building != null and building.data is WonderData:
		_wonders.remove(building.data.id)

	# Vor dem Abräumen festhalten: `deselect()` und `queue_free()` nehmen gleich
	# beides mit, die Meldung braucht es aber noch.
	var demolished_data: BuildingData = building.data if building != null else null
	var demolished_cell: Vector2i = _selected_cell

	# `_selected_cell` ist die Ursprungszelle – ein Mehrfeld-Gebäude gibt damit
	# alle seine Zellen frei, nicht nur die angetippte (HT-156).
	_grid.free_area(_selected_cell, _footprint_of(_selected_building))
	_selected_building.queue_free()
	deselect()
	# Ein abgerissener Bau gibt seinen Bauarbeiter zurück (HT-E33).
	_refresh_builders()
	building_demolished.emit(demolished_data, demolished_cell)
	return true


# --- Ausbauen (HT-E16 / HT-67) --------------------------------------------

## Baut das ausgewählte Gebäude eine Stufe aus: prüft die höchste Stufe, das Geld
## (`get_next_upgrade_cost`) und den zusätzlichen Staatskapazitäts-Bedarf, bucht
## dann ab und stößt über `GridManager.notify_building_changed()` die
## Neuberechnung aller Fach-Manager an. Das Rathaus (nicht abreißbar) ist
## ausdrücklich ausbaubar – so wächst der Staatslevel-Sockel (HT-E15).
##
## Derselbe Pfad für die Taste U und den Ausbauen-Button im Gebäude-Panel.
func upgrade_selected() -> bool:
	if _selected_building == null or not GridState.is_valid_cell(_selected_cell):
		action_blocked.emit(BLOCKED_NO_SELECTION)
		return false

	var building := _selected_building as Building
	if building == null or building.data == null:
		action_blocked.emit(BLOCKED_NO_SELECTION)
		return false

	var data := building.data
	if not data.can_upgrade():
		_notify("%s ist auf der höchsten Stufe (%d)" % [data.display_name, data.effective_max_level()])
		action_blocked.emit(BLOCKED_MAX_LEVEL)
		return false

	# An einem Gebäude wird immer nur ein Schritt gebaut (HT-E33) – sonst ließe
	# sich eine ganze Ausbaureihe in einer Sekunde bezahlen.
	if building.is_under_construction():
		_notify("An %s wird schon gebaut" % data.display_name)
		action_blocked.emit(BLOCKED_UNDER_CONSTRUCTION)
		return false

	if _construction != null and not _construction.has_free_builder():
		_notify("Alle Bauarbeiter sind beschäftigt")
		action_blocked.emit(PLACEMENT_NO_BUILDER)
		return false

	var price := BuildingCosts.upgrade_cost(data)
	if not _economy.can_afford(price):
		_notify("Nicht genug Geld für den Ausbau von %s (%.0f)" % [data.display_name, price])
		action_blocked.emit(PLACEMENT_NO_MONEY)
		return false

	var extra_capacity := data.capacity_cost_delta_for_next_level()
	if extra_capacity > 0 and not _progression.has_capacity_for(extra_capacity):
		_notify("Nicht genug Staatskapazität für den Ausbau von %s (+%d)" % [data.display_name, extra_capacity])
		action_blocked.emit(PLACEMENT_NO_CAPACITY)
		return false

	_economy.spend(price)

	# Bezahlt ist sofort, wirksam erst nach der Bauzeit: die Stufe steigt am Ende
	# des Schritts (`Building.finish_construction`), nicht jetzt. Bis dahin steht
	# das Gebäude weiter da und liefert seine bisherige Stufe.
	var seconds: float = BuildTimes.seconds_for(data, data.level + 1)
	if seconds <= 0.0:
		building.upgrade()
		_grid.notify_building_changed(_selected_cell)
		_notify("%s auf Stufe %d ausgebaut" % [data.display_name, data.level])
		return true

	building.begin_construction(Time.get_unix_time_from_system() + seconds, data.level + 1)
	_refresh_builders()
	_notify(
		"%s wird auf Stufe %d ausgebaut (%s)"
			% [data.display_name, data.level + 1, UiFormat.duration(seconds)]
	)
	return true


func _notify(message: String) -> void:
	if _toast != null:
		_toast.show_message(message)


## Baukosten eines Gebäudes (aus seiner `BuildingData`, mit den aktiven
## Skill-Effekten). Grundlage für die Abriss-Erstattung über den
## `EconomyManager` (HT-E6).
func _building_cost(building: Node) -> float:
	var node := building as Building
	if node == null:
		return 0.0
	return BuildingCosts.build_cost(node.data)


# --- Marker-Aufbau ----------------------------------------------------

func _make_marker_mesh(material: StandardMaterial3D, size: float = GridState.CELL_SIZE) -> MeshInstance3D:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(size, size)
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


func _make_marker_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material
