extends SceneTree
## Selbsttest der Mehrfeld-Belegung im Grid (`GridState`, HT-E17 – Sonderfall
## Rathaus).
##
## Ausführen:
##   Godot --headless --script res://Tests/GridAreaTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.

var _failures: int = 0
var _dummies: Array[Node] = []


func _initialize() -> void:
	var grid := GridState.new()

	_test_cells_in_area()
	_test_area_to_world_centres_a_2x2()
	_test_is_area_free(grid)
	_test_occupy_area_fills_all_cells(grid)
	_test_occupy_area_is_all_or_nothing(grid)
	_test_get_all_buildings_dedupes_multi_cell(grid)
	_test_free_area_releases_all_cells(grid)

	grid.free()
	for dummy in _dummies:
		dummy.free()

	if _failures == 0:
		print("GridAreaTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("GridAreaTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _make_dummy() -> Node:
	var node := Node.new()
	_dummies.append(node)
	return node


## `cells_in_area` deckt genau das Rechteck ab.
func _test_cells_in_area() -> void:
	var cells := GridState.cells_in_area(Vector2i(5, 5), Vector2i(2, 2))
	_check(cells.size() == 4, "2x2 -> 4 Zellen (ist %d)" % cells.size())
	for expected in [Vector2i(5, 5), Vector2i(6, 5), Vector2i(5, 6), Vector2i(6, 6)]:
		_check(expected in cells, "2x2 ab (5,5) enthaelt %s" % expected)

	_check(GridState.cells_in_area(Vector2i(0, 0), Vector2i(1, 1)).size() == 1, "1x1 -> 1 Zelle")


## Der Weltmittelpunkt eines mittigen 2x2 ist der Grid-Ursprung.
func _test_area_to_world_centres_a_2x2() -> void:
	var mid := GridState.GRID_SIZE / 2
	var world := GridState.area_to_world(Vector2i(mid - 1, mid - 1), Vector2i(2, 2))
	_check(world.is_equal_approx(Vector3.ZERO), "mittiges 2x2 -> Weltursprung (ist %s)" % world)


## `is_area_free` ist nur wahr, wenn jede Zelle gültig und frei ist.
func _test_is_area_free(grid: GridState) -> void:
	grid.reset_grid()
	_check(grid.is_area_free(Vector2i(5, 5), Vector2i(2, 2)), "leeres Grid -> Bereich frei")
	_check(not grid.is_area_free(Vector2i(-1, 5), Vector2i(2, 2)), "Bereich ragt aus dem Grid -> nicht frei")
	_check(not grid.is_area_free(Vector2i(11, 11), Vector2i(2, 2)), "Bereich ueber den Rand -> nicht frei")

	grid.occupy(Vector2i(6, 6), _make_dummy())
	_check(not grid.is_area_free(Vector2i(5, 5), Vector2i(2, 2)), "eine belegte Zelle im Bereich -> nicht frei")


## `occupy_area` belegt jede Zelle mit demselben Node.
func _test_occupy_area_fills_all_cells(grid: GridState) -> void:
	grid.reset_grid()
	var town_hall := _make_dummy()
	_check(grid.occupy_area(Vector2i(5, 5), Vector2i(2, 2), town_hall), "occupy_area auf freiem Grid -> true")

	for cell in GridState.cells_in_area(Vector2i(5, 5), Vector2i(2, 2)):
		_check(not grid.is_free(cell), "Zelle %s ist belegt" % cell)
		_check(grid.get_building(cell) == town_hall, "Zelle %s zeigt aufs Rathaus" % cell)

	_check(grid.get_occupied_count() == 4, "4 Zellen belegt (ist %d)" % grid.get_occupied_count())


## `occupy_area` ist alles-oder-nichts: kollidiert eine Zelle, wird nichts belegt.
func _test_occupy_area_is_all_or_nothing(grid: GridState) -> void:
	grid.reset_grid()
	var blocker := _make_dummy()
	grid.occupy(Vector2i(6, 6), blocker)

	var town_hall := _make_dummy()
	_check(not grid.occupy_area(Vector2i(5, 5), Vector2i(2, 2), town_hall), "belegte Zelle im Bereich -> false")
	_check(grid.get_building(Vector2i(5, 5)) == null, "(5,5) blieb frei")
	_check(grid.get_building(Vector2i(6, 6)) == blocker, "(6,6) gehoert weiter dem Blocker")
	_check(grid.get_occupied_count() == 1, "nur die eine Blocker-Zelle ist belegt")


## Ein Mehrfeld-Gebäude taucht in `get_all_buildings()` nur einmal auf.
func _test_get_all_buildings_dedupes_multi_cell(grid: GridState) -> void:
	grid.reset_grid()
	var town_hall := _make_dummy()
	grid.occupy_area(Vector2i(5, 5), Vector2i(2, 2), town_hall)
	grid.occupy(Vector2i(0, 0), _make_dummy())

	var buildings := grid.get_all_buildings()
	_check(buildings.size() == 2, "2 Gebaeude trotz 5 belegter Zellen (ist %d)" % buildings.size())
	_check(town_hall in buildings, "das Rathaus ist genau einmal enthalten")


## `free_area` gibt jede Zelle des Bereichs wieder frei.
func _test_free_area_releases_all_cells(grid: GridState) -> void:
	grid.reset_grid()
	var town_hall := _make_dummy()
	grid.occupy_area(Vector2i(5, 5), Vector2i(2, 2), town_hall)
	grid.free_area(Vector2i(5, 5), Vector2i(2, 2))

	for cell in GridState.cells_in_area(Vector2i(5, 5), Vector2i(2, 2)):
		_check(grid.is_free(cell), "Zelle %s wieder frei" % cell)
	_check(grid.get_occupied_count() == 0, "Grid ist leer")
