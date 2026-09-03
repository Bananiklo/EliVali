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

## Kantenlänge des quadratischen Grids in Zellen.
const GRID_SIZE: int = 10

## Kantenlänge einer Zelle in Welt-Einheiten. Passt zur Bodenfläche in
## `StateGround` (area_size = GRID_SIZE * CELL_SIZE).
const CELL_SIZE: float = 1.0

## Rückgabewert für eine Zelle außerhalb des Grids.
const INVALID_CELL: Vector2i = Vector2i(-1, -1)

## Gesamtzahl der Zellen.
const CELL_COUNT: int = GRID_SIZE * GRID_SIZE

## Zustand einer Zelle.
enum CellState { FREE, OCCUPIED }

## Feuert bei jeder Zustandsänderung einer Zelle (Belegen oder Freigeben).
signal cell_changed(cell: Vector2i, state: CellState)

# cell (Vector2i) -> platziertes Gebäude (Node). Fehlt der Schlüssel, ist die
# Zelle frei. Der Zellzustand ist damit immer aus den Daten ableitbar.
var _occupants: Dictionary = {}


## Setzt das komplette Grid zurück (z. B. für einen Neustart). Entfernt die
## Gebäude NICHT aus der Szene – dafür ist der Aufrufer zuständig.
func reset_grid() -> void:
	var previously_occupied: Array = _occupants.keys()
	_occupants.clear()
	for cell in previously_occupied:
		cell_changed.emit(cell, CellState.FREE)


## Prüft, ob eine Zelle innerhalb des Grids liegt.
func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < GRID_SIZE and cell.y >= 0 and cell.y < GRID_SIZE


## Ist die Zelle gültig und unbelegt?
func is_free(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and not _occupants.has(cell)


## Zustand einer Zelle. Ungültige Zellen gelten als BELEGT, damit dort nie
## gebaut wird.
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


## Das in einer Zelle platzierte Gebäude oder `null`.
func get_building(cell: Vector2i) -> Node:
	return _occupants.get(cell)


## Sucht die Zelle zu einem Gebäude. `INVALID_CELL`, wenn nicht gefunden.
func get_building_cell(building: Node) -> Vector2i:
	for cell in _occupants:
		if _occupants[cell] == building:
			return cell
	return INVALID_CELL


## Anzahl belegter Zellen. Basis für die spätere Staatskapazität (HT-E13).
func get_occupied_count() -> int:
	return _occupants.size()
