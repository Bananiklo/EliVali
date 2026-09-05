extends SceneTree
## Selbsttest der Nachbarschafts-Abfrage `GridState.get_neighbours()` (HT-E14).
##
## Ausführen:
##   Godot --headless --script res://Tests/GridNeighboursTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.

var _failures: int = 0

# Dummy-Gebäude für die Tests (reine `Node`-Instanzen, keine `Building`-Szene
# nötig, da `Neighbour.building` ein roher `Node` ist). Wird am Ende in
# `_initialize()` einmalig freigegeben.
var _dummy_buildings: Array[Node] = []


func _initialize() -> void:
	var grid := GridState.new()
	# Hier geht es um die Ränder des **Grids** und nicht um das Bauland: das
	# ganze Grid wird darum freigeschaltet (HT-112), sonst ließe sich in einer
	# Eckzelle gar kein Nachbar mehr aufstellen.
	grid.set_zone_active(
		GridState.cells_in_area(Vector2i.ZERO, Vector2i(GridState.GRID_SIZE, GridState.GRID_SIZE))
	)

	_test_empty_grid_has_no_neighbours(grid)
	_test_center_cell_full_neighbourhood(grid)
	_test_corner_cell_fewer_neighbours(grid)
	_test_edge_cell_partial_neighbourhood(grid)
	_test_mixed_occupied_and_free_neighbours(grid)
	_test_invalid_origin_cell_returns_empty(grid)
	_test_default_mode_matches_eight(grid)

	grid.free()
	for building in _dummy_buildings:
		building.free()

	if _failures == 0:
		print("GridNeighboursTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("GridNeighboursTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Erzeugt einen neuen Dummy-Node und merkt ihn sich zum späteren Aufräumen.
func _make_dummy() -> Node:
	var node := Node.new()
	_dummy_buildings.append(node)
	return node


## Leeres Grid: egal welche Zelle (Ecke/Rand/Mitte) und welcher Modus, es gibt
## nie Nachbarn.
func _test_empty_grid_has_no_neighbours(grid: GridState) -> void:
	grid.reset_grid()
	var cells := [
		Vector2i(0, 0),
		Vector2i(GridState.GRID_SIZE - 1, 0),
		Vector2i(5, 0),
		Vector2i(5, 5),
	]
	for cell in cells:
		_check(
			grid.get_neighbours(cell, GridState.NeighbourMode.FOUR).is_empty(),
			"leeres Grid, FOUR, Zelle %s -> keine Nachbarn" % cell
		)
		_check(
			grid.get_neighbours(cell, GridState.NeighbourMode.EIGHT).is_empty(),
			"leeres Grid, EIGHT, Zelle %s -> keine Nachbarn" % cell
		)


## Zentrale Zelle, vollständig umgeben (inkl. sich selbst): EIGHT liefert alle
## 8 Nachbarn, FOUR nur die 4 Himmelsrichtungen, das eigene Gebäude taucht nie
## im eigenen Nachbarschafts-Ergebnis auf.
func _test_center_cell_full_neighbourhood(grid: GridState) -> void:
	grid.reset_grid()
	var center := Vector2i(5, 5)
	var center_building := _make_dummy()
	grid.occupy(center, center_building)

	var expected_by_offset: Dictionary = {}
	for offset in GridState.NEIGHBOUR_OFFSETS_8:
		var cell: Vector2i = center + offset
		var building := _make_dummy()
		grid.occupy(cell, building)
		expected_by_offset[offset] = building

	var eight := grid.get_neighbours(center, GridState.NeighbourMode.EIGHT)
	_check(eight.size() == 8, "Zentrum EIGHT liefert 8 Nachbarn (ist %d)" % eight.size())
	for neighbour in eight:
		var offset: Vector2i = neighbour.cell - center
		_check(
			expected_by_offset.has(offset) and neighbour.building == expected_by_offset[offset],
			"Zentrum EIGHT Nachbar %s passt zu Offset %s" % [neighbour.cell, offset]
		)
		_check(neighbour.building != center_building, "Zentrum EIGHT enthaelt nicht das eigene Gebaeude")

	var four := grid.get_neighbours(center, GridState.NeighbourMode.FOUR)
	_check(four.size() == 4, "Zentrum FOUR liefert 4 Nachbarn (ist %d)" % four.size())
	for neighbour in four:
		var offset: Vector2i = neighbour.cell - center
		_check(
			offset in GridState.NEIGHBOUR_OFFSETS_4,
			"Zentrum FOUR Nachbar %s ist eine Himmelsrichtung, keine Diagonale" % neighbour.cell
		)
		_check(neighbour.building != center_building, "Zentrum FOUR enthaelt nicht das eigene Gebaeude")


## Eckzelle: nur 3 (EIGHT) bzw. 2 (FOUR) Nachbarzellen existieren überhaupt.
## Symmetrischer Check für die gegenüberliegende Ecke.
func _test_corner_cell_fewer_neighbours(grid: GridState) -> void:
	grid.reset_grid()
	_check_fully_surrounded_corner(grid, Vector2i(0, 0))
	grid.reset_grid()
	_check_fully_surrounded_corner(grid, Vector2i(GridState.GRID_SIZE - 1, GridState.GRID_SIZE - 1))


func _check_fully_surrounded_corner(grid: GridState, corner: Vector2i) -> void:
	for offset in GridState.NEIGHBOUR_OFFSETS_8:
		var cell: Vector2i = corner + offset
		if GridState.is_valid_cell(cell):
			grid.occupy(cell, _make_dummy())

	var eight := grid.get_neighbours(corner, GridState.NeighbourMode.EIGHT)
	_check(eight.size() == 3, "Ecke %s EIGHT liefert 3 Nachbarn (ist %d)" % [corner, eight.size()])

	var four := grid.get_neighbours(corner, GridState.NeighbourMode.FOUR)
	_check(four.size() == 2, "Ecke %s FOUR liefert 2 Nachbarn (ist %d)" % [corner, four.size()])


## Randzelle (kein Eck), vollständig umgeben: EIGHT -> 5 Nachbarn, FOUR -> 3.
func _test_edge_cell_partial_neighbourhood(grid: GridState) -> void:
	grid.reset_grid()
	var edge := Vector2i(5, 0)
	for offset in GridState.NEIGHBOUR_OFFSETS_8:
		var cell: Vector2i = edge + offset
		if GridState.is_valid_cell(cell):
			grid.occupy(cell, _make_dummy())

	var eight := grid.get_neighbours(edge, GridState.NeighbourMode.EIGHT)
	_check(eight.size() == 5, "Rand %s EIGHT liefert 5 Nachbarn (ist %d)" % [edge, eight.size()])

	var four := grid.get_neighbours(edge, GridState.NeighbourMode.FOUR)
	_check(four.size() == 3, "Rand %s FOUR liefert 3 Nachbarn (ist %d)" % [edge, four.size()])


## Nur ein Teil der 8 Umgebungszellen ist belegt (N, E, SW) – das Ergebnis
## enthält genau diese drei, keine weiteren.
func _test_mixed_occupied_and_free_neighbours(grid: GridState) -> void:
	grid.reset_grid()
	var center := Vector2i(6, 6)
	var north_building := _make_dummy()
	var east_building := _make_dummy()
	var southwest_building := _make_dummy()
	grid.occupy(center + Vector2i(0, -1), north_building) # N
	grid.occupy(center + Vector2i(1, 0), east_building) # E
	grid.occupy(center + Vector2i(-1, 1), southwest_building) # SW

	var neighbours := grid.get_neighbours(center, GridState.NeighbourMode.EIGHT)
	_check(neighbours.size() == 3, "gemischte Nachbarschaft liefert genau 3 Nachbarn (ist %d)" % neighbours.size())

	var found_buildings: Array = []
	for neighbour in neighbours:
		found_buildings.append(neighbour.building)
	_check(north_building in found_buildings, "gemischte Nachbarschaft enthaelt N")
	_check(east_building in found_buildings, "gemischte Nachbarschaft enthaelt E")
	_check(southwest_building in found_buildings, "gemischte Nachbarschaft enthaelt SW")


## Ungültige Ursprungszellen (INVALID_CELL und explizit außerhalb) liefern
## immer ein leeres Array, auch wenn das Grid anderswo belegte Zellen hat.
func _test_invalid_origin_cell_returns_empty(grid: GridState) -> void:
	grid.reset_grid()
	grid.occupy(Vector2i(5, 5), _make_dummy())

	_check(
		grid.get_neighbours(GridState.INVALID_CELL, GridState.NeighbourMode.EIGHT).is_empty(),
		"INVALID_CELL als Ursprung -> leeres Array"
	)
	_check(
		grid.get_neighbours(Vector2i(-1, -1), GridState.NeighbourMode.EIGHT).is_empty(),
		"Zelle (-1,-1) als Ursprung -> leeres Array"
	)


## Der Default-Modus (kein `mode`-Argument) entspricht EIGHT.
func _test_default_mode_matches_eight(grid: GridState) -> void:
	grid.reset_grid()
	var center := Vector2i(3, 3)
	for offset in GridState.NEIGHBOUR_OFFSETS_8:
		grid.occupy(center + offset, _make_dummy())

	var default_result := grid.get_neighbours(center)
	var explicit_eight := grid.get_neighbours(center, GridState.NeighbourMode.EIGHT)

	_check(
		default_result.size() == explicit_eight.size(),
		"Default-Modus liefert gleiche Anzahl wie explizites EIGHT (%d vs %d)" % [default_result.size(), explicit_eight.size()]
	)
	for i in default_result.size():
		_check(
			default_result[i].cell == explicit_eight[i].cell and default_result[i].building == explicit_eight[i].building,
			"Default-Modus Eintrag %d entspricht explizitem EIGHT" % i
		)
