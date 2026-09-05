extends Node
class_name GridState
## Zentrales Datengrid für das State-Building (Säule "Bauen").
##
## Als Autoload trägt dieser Knoten den Namen `GridManager`. Die Klasse heißt
## bewusst anders (`GridState`), damit andere Systeme den Singleton typisiert
## über `get_node("/root/GridManager") as GridState` ansprechen können, ohne beim
## Parsen von der Autoload-Reihenfolge abzuhängen.
##
## Der GridManager hält ausschließlich Zellzustände (frei / belegt inkl.
## Referenz auf das platzierte Gebäude) und meldet Änderungen per Signal. Er
## instanziiert oder zerstört selbst nichts – das übernimmt der BuildController.
##
## Seit der Bauland-Expansion (HT-112, Epic HT-E29) trägt jede Zelle einen
## zweiten, davon unabhängigen Zustand: **aktiv oder gesperrt**. Das Grid ist so
## groß wie das **größte** Staatsgebiet, das es je geben kann; bebaubar ist davon
## immer nur ein mittiges Quadrat. Zu Beginn ist das die ganze Startplattform
## (`START_AREA_SIZE`), später ein größeres – wann, entscheidet die Ausbaustufe
## des Rathauses (`LandStageData`). „Frei" heißt darum ab jetzt „aktiv **und**
## unbelegt" – wer nur wissen will, ob dort etwas steht, fragt `get_building()`.

## Kantenlänge des quadratischen Grids in Zellen: die **Obergrenze**, nicht die
## Startgröße. Sie muss zur größten Plattform aus `Data/LandStages/` passen; die
## Zellkoordinaten hängen daran, eine Änderung verschiebt also bestehende
## Spielstände (siehe `SaveLedger.SAVE_VERSION`).
const GRID_SIZE: int = 20

## Kantenlänge des mittigen Start-Baulands in Zellen (HT-112) – die
## Startplattform (`citybuildkarte.glb`, -6 bis +6). Zugleich die Rückfallebene,
## wenn es keine Ausbaustufen gibt: ein Grid ohne `LandStageManager` (Tests,
## Werkzeuge) steht damit genau auf der Startfläche.
const START_AREA_SIZE: int = 12

## Kantenlänge einer Zelle in Welt-Einheiten. Passt zur Bodenfläche in
## `StateGround` (area_size = GRID_SIZE * CELL_SIZE).
const CELL_SIZE: float = 1.0

## Rückgabewert für eine Zelle außerhalb des Grids.
const INVALID_CELL: Vector2i = Vector2i(-1, -1)

## Gesamtzahl der Zellen.
const CELL_COUNT: int = GRID_SIZE * GRID_SIZE

## Zustand einer Zelle.
enum CellState { FREE, OCCUPIED }

## Modus für `get_neighbours()`: 4er-Nachbarschaft (Himmelsrichtungen) oder
## 8er-Nachbarschaft (inkl. Diagonalen).
enum NeighbourMode { FOUR, EIGHT }

## Projektweiter Standard für `get_neighbours()`. Einzige Stelle, die für einen
## globalen Wechsel zwischen 4- und 8-Nachbarschaft angepasst werden muss.
const DEFAULT_NEIGHBOUR_MODE: NeighbourMode = NeighbourMode.EIGHT

## Versätze der 4er-Nachbarschaft (Himmelsrichtungen), im Uhrzeigersinn ab Norden.
const NEIGHBOUR_OFFSETS_4: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)
] # N, E, S, W

## Versätze der 8er-Nachbarschaft (inkl. Diagonalen), im Uhrzeigersinn ab Norden.
const NEIGHBOUR_OFFSETS_8: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)
] # N, NE, E, SE, S, SW, W, NW — im Uhrzeigersinn ab Norden

## Ergebnis-Eintrag von `get_neighbours()` — reine Werteklasse, keine Effektlogik.
class Neighbour extends RefCounted:
	var cell: Vector2i
	var building: Node

	func _init(p_cell: Vector2i, p_building: Node) -> void:
		cell = p_cell
		building = p_building

## Feuert bei jeder Zustandsänderung einer Zelle (Belegen oder Freigeben).
signal cell_changed(cell: Vector2i, state: CellState)

## Feuert, wenn ein bereits platziertes Gebäude seine Kennwerte ändert (Upgrade,
## HT-E16), ohne dass sich die Belegung ändert. Die Fach-Manager rechnen
## daraufhin ihre Summen neu, genau wie bei `cell_changed`.
signal building_changed(cell: Vector2i)

## Die bebaubare Fläche hat sich geändert (HT-112): eine Bauland-Zone ist
## dazugekommen oder der Start-Zustand wurde wiederhergestellt. Kamera-Clamp und
## Overlay hängen sich hier ein, statt die Zonen selbst zu beobachten.
signal active_cells_changed()

# cell (Vector2i) -> platziertes Gebäude (Node). Fehlt der Schlüssel, ist die
# Zelle frei. Der Zellzustand ist damit immer aus den Daten ableitbar.
var _occupants: Dictionary = {}

# cell (Vector2i) -> true für jede bebaubare Zelle (HT-112). Ein Dictionary und
# kein Rechteck: freigeschaltete Zonen müssen zusammen keine rechteckige Fläche
# ergeben, und die Frage „ist diese Zelle aktiv?" fällt beim Bauen ständig an.
var _active: Dictionary = {}


## Die aktive Fläche steht schon **vor** dem Baum bereit: Tests erzeugen den
## Manager direkt über `GridState.new()`, und auch dort muss ohne weiteres Zutun
## das Start-Bauland gelten (in `_ready()` gesetzt käme es dort nie an).
func _init() -> void:
	reset_active_cells()


## Setzt das komplette Grid zurück (z. B. für einen Neustart). Entfernt die
## Gebäude NICHT aus der Szene – dafür ist der Aufrufer zuständig.
##
## Die freigeschaltete Fläche bleibt dabei bewusst stehen: beim Laden eines
## Spielstands sind die Zonen vor dem Wiederaufbau schon aktiviert (HT-116), und
## ein Reset hier würde die geladenen Gebäude auf gesperrtem Land landen lassen.
## Für den Weg zurück aufs Start-Set gibt es `reset_active_cells()`.
func reset_grid() -> void:
	var previously_occupied: Array = _occupants.keys()
	_occupants.clear()
	for cell in previously_occupied:
		cell_changed.emit(cell, CellState.FREE)


# --- Koordinaten-Helper (reine, statische Funktionen – unit-testbar) --------

## Halbe Kantenlänge des Grids in Welt-Einheiten. Das Grid ist um den Ursprung
## zentriert, Zelle (0,0) liegt in der Ecke bei (-half, -half).
static func half_extent() -> float:
	return GRID_SIZE * CELL_SIZE * 0.5


## Prüft, ob eine Zelle innerhalb des Grids liegt.
static func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_SIZE and cell.y >= 0 and cell.y < GRID_SIZE


## Wandelt eine Weltposition in die zugehörige Zelle um. Positionen außerhalb
## des Grids liefern `INVALID_CELL`.
static func world_to_cell(world_position: Vector3) -> Vector2i:
	var origin: float = half_extent()
	var cell := Vector2i(
		floori((world_position.x + origin) / CELL_SIZE),
		floori((world_position.z + origin) / CELL_SIZE)
	)
	return cell if is_valid_cell(cell) else INVALID_CELL


## Liefert den Welt-Mittelpunkt einer Zelle (y = 0). Aufrufer sollten vorher
## `is_valid_cell` prüfen; für ungültige Zellen ist das Ergebnis nur der
## rechnerisch fortgesetzte Punkt.
static func cell_to_world(cell: Vector2i) -> Vector3:
	var origin: float = half_extent()
	return Vector3(
		-origin + (cell.x + 0.5) * CELL_SIZE,
		0.0,
		-origin + (cell.y + 0.5) * CELL_SIZE
	)


## Welt-Mittelpunkt eines rechteckigen Zellbereichs (`origin` = kleinste Ecke,
## `size` = Kantenlänge in Zellen). Für ein 2×2 ab (5,5) im 12er-Grid ist das
## der Weltursprung. Basis für die Platzierung von Mehrfeld-Gebäuden (HT-E17).
static func area_to_world(origin: Vector2i, size: Vector2i) -> Vector3:
	var far: Vector2i = origin + size - Vector2i.ONE
	return (cell_to_world(origin) + cell_to_world(far)) * 0.5


# --- Aktive Fläche (Bauland-Expansion, HT-112) ------------------------------
# Zweiter, von der Belegung unabhängiger Zellzustand: aktiv = Staatsgebiet,
# gesperrt = Land außerhalb. Woran das Wachstum hängt, weiß dieser Manager
# nicht – er kennt nur die Fläche, die ihm der `LandStageManager` überträgt.

## Kleinste Zelle des Start-Baulands – das Quadrat liegt mittig im Grid.
static func start_origin() -> Vector2i:
	return Vector2i(GRID_SIZE - START_AREA_SIZE, GRID_SIZE - START_AREA_SIZE) / 2


## Die Zellen des Start-Baulands (mittiges `START_AREA_SIZE`-Quadrat).
static func start_cells() -> Array[Vector2i]:
	return cells_in_area(start_origin(), Vector2i(START_AREA_SIZE, START_AREA_SIZE))


## Setzt die bebaubare Fläche aufs Start-Bauland zurück (Neugründung, HT-116).
## Belegte Zellen bleiben unberührt – die räumt der Aufrufer über `reset_grid()`.
func reset_active_cells() -> void:
	set_active_area(START_AREA_SIZE)


## Setzt die bebaubare Fläche auf ein mittiges Quadrat dieser Kantenlänge – der
## Weg, auf dem die Ausbaustufen (HT-113) das Staatsgebiet setzen. Ersetzt die
## bisherige Fläche vollständig und meldet nur eine echte Änderung.
func set_active_area(size: int) -> void:
	var edge: int = clampi(size, 0, GRID_SIZE)
	if edge == get_active_area_size() and _active.size() == edge * edge:
		return

	_active.clear()
	var origin := Vector2i(GRID_SIZE - edge, GRID_SIZE - edge) / 2
	for cell in cells_in_area(origin, Vector2i(edge, edge)):
		_active[cell] = true
	active_cells_changed.emit()


## Kantenlänge der aktuell bebaubaren Fläche in Zellen (0 ohne aktive Zelle).
func get_active_area_size() -> int:
	return active_bounds().size.x


## Ist die Zelle gültig und freigeschaltet?
func is_active_cell(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and _active.has(cell)


## Schaltet die Zellen einer Bauland-Zone frei. Ungültige und bereits aktive
## Zellen werden übersprungen; `active_cells_changed` feuert höchstens einmal je
## Aufruf und nur, wenn wirklich Fläche dazugekommen ist.
func set_zone_active(cells: Array[Vector2i]) -> void:
	var changed: bool = false
	for cell in cells:
		if not is_valid_cell(cell) or _active.has(cell):
			continue
		_active[cell] = true
		changed = true
	if changed:
		active_cells_changed.emit()


## Alle bebaubaren Zellen (Kopie, Reihenfolge nicht garantiert).
func get_active_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in _active:
		cells.append(cell)
	return cells


## Anzahl bebaubarer Zellen – Grundlage für „x von y Feldern" im Freischalt-Dialog.
func get_active_count() -> int:
	return _active.size()


## Sind alle Zellen des Bereichs freigeschaltet? Die Frage vor dem Bauen eines
## Mehrfeld-Gebäudes: ein 2×2 darf nicht halb auf gesperrtem Land stehen.
func is_area_active(origin: Vector2i, size: Vector2i) -> bool:
	for cell in cells_in_area(origin, size):
		if not is_active_cell(cell):
			return false
	return true


## Umschließendes Rechteck der aktiven Fläche in Zellen. Grundlage für den
## Kamera-Clamp (HT-115) und den Rathaus-Startplatz: beide sollen der wirklich
## bebaubaren Fläche folgen und nicht dem 12×12-Rahmen. Ohne aktive Zelle ein
## leeres Rechteck.
func active_bounds() -> Rect2i:
	if _active.is_empty():
		return Rect2i()
	var lowest := Vector2i(GRID_SIZE, GRID_SIZE)
	var highest := Vector2i(-1, -1)
	for cell in _active:
		lowest.x = mini(lowest.x, cell.x)
		lowest.y = mini(lowest.y, cell.y)
		highest.x = maxi(highest.x, cell.x)
		highest.y = maxi(highest.y, cell.y)
	return Rect2i(lowest, highest - lowest + Vector2i.ONE)


## Ist die Zelle bebaubar, also freigeschaltet und unbelegt? Gesperrtes Bauland
## ist nie frei – sonst ließe sich außerhalb des Staates bauen (HT-112).
func is_free(cell: Vector2i) -> bool:
	return is_active_cell(cell) and not _occupants.has(cell)


## Zustand einer Zelle. Ungültige und gesperrte Zellen gelten als BELEGT, damit
## dort nie gebaut wird.
func get_cell_state(cell: Vector2i) -> CellState:
	return CellState.FREE if is_free(cell) else CellState.OCCUPIED


## Belegt eine freie Zelle mit einem Gebäude. Gibt `false` zurück, wenn die
## Zelle ungültig oder bereits belegt ist.
func occupy(cell: Vector2i, building: Node) -> bool:
	if not is_free(cell):
		return false
	_occupants[cell] = building
	cell_changed.emit(cell, CellState.OCCUPIED)
	return true


## Gibt eine Zelle wieder frei. Entfernt das Gebäude NICHT aus der Szene.
## (Im Ticket "free(cell)" – hier umbenannt, weil `free` `Object.free()`
## überschreiben würde.)
func free_cell(cell: Vector2i) -> void:
	if not _occupants.has(cell):
		return
	_occupants.erase(cell)
	cell_changed.emit(cell, CellState.FREE)


# --- Mehrfeld-Belegung (HT-E17, Sonderfall Rathaus) -------------------------
# Ein Mehrfeld-Gebäude steht mit demselben Node in mehreren `_occupants`-Zellen.
# Bewusst kein generisches Footprint-System: nur das Rathaus nutzt das aktuell.

## Zellen eines rechteckigen Bereichs (`origin` = kleinste Ecke, `size` =
## Kantenlänge in Zellen).
static func cells_in_area(origin: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for dx in size.x:
		for dy in size.y:
			cells.append(origin + Vector2i(dx, dy))
	return cells


## Sind alle Zellen des Bereichs gültig und unbelegt?
func is_area_free(origin: Vector2i, size: Vector2i) -> bool:
	for cell in cells_in_area(origin, size):
		if not is_free(cell):
			return false
	return true


## Belegt einen ganzen Bereich mit einem Gebäude. Alles-oder-nichts: ist eine
## Zelle ungültig oder belegt, wird nichts belegt und `false` zurückgegeben.
## `cell_changed` feuert für jede belegte Zelle.
func occupy_area(origin: Vector2i, size: Vector2i, building: Node) -> bool:
	if not is_area_free(origin, size):
		return false
	for cell in cells_in_area(origin, size):
		_occupants[cell] = building
		cell_changed.emit(cell, CellState.OCCUPIED)
	return true


## Gibt einen ganzen Bereich wieder frei. Entfernt das Gebäude NICHT aus der
## Szene. Zellen des Bereichs, die nicht belegt sind, werden übersprungen.
func free_area(origin: Vector2i, size: Vector2i) -> void:
	for cell in cells_in_area(origin, size):
		free_cell(cell)


## Meldet, dass das Gebäude in `cell` seine Kennwerte geändert hat (Upgrade,
## HT-E16). Ändert den Zellzustand NICHT – es ist nur ein Anstoß für die
## Fach-Manager, ihre Summen neu abzuleiten. Unbelegte Zellen werden ignoriert.
func notify_building_changed(cell: Vector2i) -> void:
	if not _occupants.has(cell):
		return
	building_changed.emit(cell)


## Das in einer Zelle platzierte Gebäude oder `null`.
func get_building(cell: Vector2i) -> Node:
	return _occupants.get(cell)


## Sucht die Zelle zu einem Gebäude. `INVALID_CELL`, wenn nicht gefunden.
func get_building_cell(building: Node) -> Vector2i:
	for cell in _occupants:
		if _occupants[cell] == building:
			return cell
	return INVALID_CELL


## Liefert die belegten Nachbarzellen von `cell` (HT-E14, Positions-/Synergie-
## Abfrage). Reine Datenabfrage ohne Effekt- oder Synergielogik – die zählt
## hier nicht dazu, das übernehmen spätere Systeme.
##
## Unbelegte oder außerhalb des Grids liegende Nachbarn tauchen im Ergebnis gar
## nicht erst auf (nicht einmal mit `building == null`). Über `mode` lässt sich
## zwischen 4er- (`NeighbourMode.FOUR`) und 8er-Nachbarschaft
## (`NeighbourMode.EIGHT`, Default über `DEFAULT_NEIGHBOUR_MODE`) wählen. Ist
## `cell` selbst ungültig, liefert die Methode ein leeres Array.
##
## `Neighbour.building` ist bewusst ein roher `Node` – dieser Manager kennt
## `Building`/`BuildingData` nicht. Aufrufer, die an die Gebäudedaten wollen,
## casten selbst: `(neighbour.building as Building).data.id`.
func get_neighbours(cell: Vector2i, mode: NeighbourMode = DEFAULT_NEIGHBOUR_MODE) -> Array[Neighbour]:
	var neighbours: Array[Neighbour] = []
	if not is_valid_cell(cell):
		return neighbours

	var offsets: Array[Vector2i] = NEIGHBOUR_OFFSETS_8 if mode == NeighbourMode.EIGHT else NEIGHBOUR_OFFSETS_4
	for offset in offsets:
		var candidate: Vector2i = cell + offset
		if not is_valid_cell(candidate):
			continue
		var building: Node = get_building(candidate)
		if building == null:
			continue
		neighbours.append(Neighbour.new(candidate, building))

	return neighbours


## Anzahl belegter Zellen. Basis für die spätere Staatskapazität (HT-E13).
func get_occupied_count() -> int:
	return _occupants.size()


## Alle aktuell belegten Zellen (Kopie – der Aufrufer darf die Liste frei
## umsortieren oder filtern). Die Reihenfolge ist nicht garantiert. Basis für
## Systeme, die pro Zelle über die Nachbarschaft iterieren
## (Synergie-Auswertung, HT-E14).
func get_occupied_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for cell in _occupants:
		cells.append(cell)
	return cells


## Alle aktuell platzierten Gebäude (Kopie – der Aufrufer darf die Liste frei
## umsortieren oder filtern). Die Reihenfolge ist nicht garantiert. Basis für
## Systeme, die über alle Gebäude iterieren (Wirtschaft: Einkommenssumme, HT-E6).
##
## Mehrfeld-Gebäude (Rathaus, HT-E17) stehen in mehreren Zellen, tauchen hier
## aber nur **einmal** auf – sonst würden Kapazitäts-, Happiness- und
## Job-Summen sie mehrfach zählen.
func get_all_buildings() -> Array[Node]:
	var buildings: Array[Node] = []
	for building in _occupants.values():
		if building not in buildings:
			buildings.append(building)
	return buildings


## Alle Gebäude, die tatsächlich **liefern** (Epic HT-E33): dieselbe Liste ohne
## die frischen Baustellen. Seit es Bauzeiten gibt, sind das zwei verschiedene
## Fragen – „was steht hier?" (Zellen, Staatskapazität, Abriss) und „was bringt
## der Staat gerade ein?" (Einkommen, Jobs, Wohnraum, Wissen, Nachbarschaft).
##
## Ein laufender **Ausbau** ist dabei aktiv: das Gebäude steht ja und liefert
## seine bisherige Stufe weiter. Die Regel dazu steht im Gebäude selbst
## (`Building.is_operational()`), hier wird nur danach gefiltert.
func get_active_buildings() -> Array[Node]:
	var buildings: Array[Node] = []
	for node in get_all_buildings():
		var building := node as Building
		if building == null or building.is_operational():
			buildings.append(node)
	return buildings
