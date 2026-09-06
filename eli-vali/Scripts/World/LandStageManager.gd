extends Node
class_name LandStageLedger
## Ausbaustufen des Staatsgebiets (Epic HT-E29 – Säulen "Bauen" und "Progression").
##
## Als Autoload trägt dieser Knoten den Namen `LandStageManager`; die Klasse heißt
## bewusst anders (`LandStageLedger`), gleiches Muster wie GameState/GameManager
## und WonderLedger/WonderManager.
##
## Er beantwortet zwei Fragen und sonst keine:
##  1. **Wie groß ist der Staat gerade?** – aus der Stufe des Rathauses und den
##     `LandStageData` aus `Data/LandStages/` folgt eine Kantenlänge; die
##     überträgt er als aktive Fläche an den `GridManager`.
##  2. **Ist er gerade gewachsen?** – dann meldet `stage_reached` die neue Stufe.
##     Wer daraus einen Moment macht (Meldung, Karte tauschen), entscheidet
##     anderswo: die `GameUi` zeigt ihn, die `StateMap` tauscht die Plattform.
##
## Der Zustand ist vollständig **abgeleitet**: die Ausbaustufe steht nirgends
## gespeichert, sie folgt aus dem Rathaus. Deshalb braucht der Spielstand kein
## eigenes Feld – er muss die Fläche nur **vor** dem Wiederaufbau setzen, damit
## die geladenen Gebäude Platz finden (`apply_for_town_hall_level`).
##
## Ein einmal erreichtes Gebiet schrumpft nicht wieder: das Rathaus lässt sich
## nicht abreißen, und ein Rückbau ist nicht vorgesehen. Sollte die Stufe doch
## einmal fallen, folgt die Fläche – aber Gebäude verschwinden dadurch nicht,
## sie stünden dann nur auf gesperrtem Land.

## Der Staat hat eine neue Ausbaustufe erreicht (auch beim ersten Setzen nicht,
## sondern nur bei einem echten Aufstieg im laufenden Spiel).
signal stage_reached(stage: LandStageData)

## Die geltende Ausbaustufe hat gewechselt – auch beim Laden und beim Neustart.
## Die `StateMap` hängt sich hier ein und tauscht die Plattform.
signal stage_changed(stage: LandStageData)

## Ordner mit den Stufen-Ressourcen.
const STAGES_DIR: String = "res://Data/LandStages"

# Alle Stufen, aufsteigend nach `required_town_hall_level`.
var _stages: Array[LandStageData] = []

# Die aktuell geltende Stufe (`null`, solange keine erfüllt ist).
var _current: LandStageData = null

# True, solange ein Spielstand eingespielt wird: ein wiederhergestelltes Gebiet
# ist kein Ereignis für den Spieler (gleiches Muster wie `AchievementLedger`).
var _restoring: bool = false


func _ready() -> void:
	reload()

	var grid := _grid()
	if grid != null:
		# Die Rathaus-Stufe ändert sich nur über das Grid: gebaut, abgerissen
		# oder ausgebaut. Beides ist ein Anlass nachzurechnen.
		grid.cell_changed.connect(_on_cell_changed)
		grid.building_changed.connect(_on_building_changed)

	refresh()


# --- Katalog ----------------------------------------------------------------

## Lädt den Stufen-Ordner neu ein. Öffentlich, damit Tests den Katalog ohne
## Autoload-Umgebung befüllen können (gleiches Muster wie `BuildingCatalog`).
func reload() -> void:
	_stages.clear()

	var dir := DirAccess.open(STAGES_DIR)
	if dir == null:
		push_warning("LandStageLedger: Ordner '%s' nicht gefunden." % STAGES_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [STAGES_DIR, resource_name])

	_stages.sort_custom(func(a: LandStageData, b: LandStageData) -> bool:
		return a.required_town_hall_level < b.required_town_hall_level)


func _load_entry(path: String) -> void:
	var stage := load(path) as LandStageData
	if stage == null:
		push_warning("LandStageLedger: '%s' ist keine LandStageData – übersprungen." % path)
		return
	_stages.append(stage)


## Alle Ausbaustufen, aufsteigend nach Rathaus-Stufe.
func get_all() -> Array[LandStageData]:
	return _stages.duplicate()


## Die gerade geltende Stufe (`null`, solange keine erfüllt ist).
func get_current() -> LandStageData:
	return _current


## Die Stufe, deren Plattform zu sehen sein soll: die geltende, sonst die erste.
##
## Ohne Rathaus gilt keine Stufe – das ist im Spiel nur ein Augenblick beim
## Aufbauen, im Startbildschirm (HT-172) aber der Normalfall: dort steht gar
## kein Staat. Die Karte soll deswegen nicht leer bleiben.
func visible_stage() -> LandStageData:
	if _current != null:
		return _current
	return _stages[0] if not _stages.is_empty() else null


## Die Rathaus-Stufe, ab der es das nächste Mal mehr Platz gibt – 0, wenn die
## letzte Stufe erreicht ist. Grundlage für einen Ausblick im UI.
func next_town_hall_level() -> int:
	var reached: int = _current.required_town_hall_level if _current != null else 0
	for stage in _stages:
		if stage.required_town_hall_level > reached:
			return stage.required_town_hall_level
	return 0


# --- Anwenden ---------------------------------------------------------------

## Rechnet die Fläche aus dem Rathaus im Grid neu aus. Anlass ist jede Änderung
## am Grid; der Aufruf ist billig, solange sich nichts ändert.
func refresh() -> void:
	apply_for_town_hall_level(_town_hall_level())


## Setzt die Fläche für eine **gegebene** Rathaus-Stufe. Der `SaveManager` ruft
## das vor dem Wiederaufbau mit der Stufe aus dem Spielstand auf: erst muss das
## Gebiet stehen, dann finden die geladenen Gebäude darin Platz (HT-116).
func apply_for_town_hall_level(town_hall_level: int) -> void:
	var grid := _grid()
	if grid == null:
		return

	var stage: LandStageData = LandStageData.stage_for_level(_stages, town_hall_level)
	var size: int = LandStageData.area_for_level(
		_stages, town_hall_level, GridState.START_AREA_SIZE
	)

	var grew: bool = _current != null and stage != null \
		and stage.required_town_hall_level > _current.required_town_hall_level
	var changed: bool = stage != _current or grid.get_active_area_size() != size

	_current = stage
	grid.set_active_area(size)

	if not changed:
		return
	stage_changed.emit(stage)
	# Ein Aufstieg im laufenden Spiel ist ein Moment; das Wiederherstellen eines
	# Spielstands ist keiner.
	if grew and not _restoring:
		stage_reached.emit(stage)


## Spielt eine Stufe ohne Meldung ein (Laden, Neugründung).
func restore_for_town_hall_level(town_hall_level: int) -> void:
	_restoring = true
	apply_for_town_hall_level(town_hall_level)
	_restoring = false


# --- Anlässe ----------------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	refresh()


func _on_building_changed(_cell: Vector2i) -> void:
	refresh()


## Die Stufe des Regierungssitzes im Grid. Dieselbe Frage, die auch das
## Staatslevel stellt – und dieselbe Antwort (`ProgressionCore.town_hall_level`),
## damit es dafür nicht zwei Auslegungen gibt.
func _town_hall_level() -> int:
	var grid := _grid()
	if grid == null:
		return 0
	return ProgressionCore.town_hall_level(grid.get_all_buildings())


func _grid() -> GridState:
	return get_node_or_null("/root/GridManager") as GridState
