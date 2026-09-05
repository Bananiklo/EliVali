extends SceneTree
## Selbsttest der Mehrfeld-Belegung im Grid (`GridState`, HT-E17 – Sonderfall
## Rathaus) und der aktiven Zellmenge (HT-112, Epic HT-E29 – Bauland-Expansion).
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

	_test_start_area_is_centred(grid)
	_test_outside_cells_are_never_free(grid)
	_test_set_active_area_grows_centred(grid)
	_test_active_cells_changed_only_on_real_change(grid)
	_test_active_bounds_follows_the_area(grid)
	_test_reset_active_cells_returns_to_start(grid)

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
	_check(not grid.is_area_free(Vector2i(GridState.GRID_SIZE - 1, GridState.GRID_SIZE - 1), Vector2i(2, 2)), "Bereich ueber den Rand -> nicht frei")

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
	grid.occupy(Vector2i(4, 4), _make_dummy())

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


# --- Aktive Fläche (HT-112, Bauland-Expansion) -----------------------------

## Ein frisches Grid ist auf der mittigen Startfläche aktiv – und sonst nirgends.
## Das Grid ist größer als der Staat: es hat Platz für die späteren Ausbaustufen.
func _test_start_area_is_centred(grid: GridState) -> void:
	grid.reset_active_cells()

	var expected: int = GridState.START_AREA_SIZE * GridState.START_AREA_SIZE
	_check(
		grid.get_active_count() == expected,
		"Startflaeche hat %d Zellen (ist %d)" % [expected, grid.get_active_count()]
	)
	_check(
		grid.get_active_area_size() == GridState.START_AREA_SIZE,
		"und die Kantenlaenge der Startflaeche (ist %d)" % grid.get_active_area_size()
	)
	_check(
		GridState.START_AREA_SIZE < GridState.GRID_SIZE,
		"das Grid laesst Platz fuer spaetere Ausbaustufen"
	)

	var margin: int = (GridState.GRID_SIZE - GridState.START_AREA_SIZE) / 2
	_check(GridState.start_origin() == Vector2i(margin, margin), "die Startflaeche liegt mittig")
	_check(grid.is_active_cell(GridState.start_origin()), "ihre Ecke ist aktiv")
	_check(not grid.is_active_cell(Vector2i(0, 0)), "die Grid-Ecke ist es nicht")
	_check(
		not grid.is_active_cell(Vector2i(GridState.GRID_SIZE - 1, GridState.GRID_SIZE - 1)),
		"die gegenueberliegende Grid-Ecke ebenso wenig"
	)
	_check(not grid.is_active_cell(Vector2i(-1, 5)), "eine Zelle ausserhalb des Grids ist nie aktiv")


## Land außerhalb des Staatsgebiets ist nie „frei" – dort wird nicht gebaut,
## auch nicht über `occupy` oder `is_area_free`.
func _test_outside_cells_are_never_free(grid: GridState) -> void:
	grid.reset_active_cells()
	grid.reset_grid()

	var outside := Vector2i(0, 0)
	_check(not grid.is_free(outside), "Zelle ausserhalb des Staates ist nicht frei")
	_check(
		grid.get_cell_state(outside) == GridState.CellState.OCCUPIED,
		"und meldet sich als BELEGT"
	)
	_check(not grid.occupy(outside, _make_dummy()), "occupy ausserhalb -> false")
	_check(grid.get_occupied_count() == 0, "und belegt nichts")

	# Ein Bereich, der halb über den Rand des Staatsgebiets ragt, ist weder frei
	# noch aktiv – genau der Fall, den ein 2x2-Gebäude an der Kante auslöst.
	var edge := GridState.start_origin() - Vector2i(1, 0)
	_check(not grid.is_area_free(edge, Vector2i(2, 2)), "halb ausserhalb -> nicht frei")
	_check(not grid.is_area_active(edge, Vector2i(2, 2)), "und auch nicht aktiv")
	_check(
		grid.is_area_active(GridState.start_origin(), Vector2i(2, 2)),
		"ein Bereich in der Startflaeche ist aktiv"
	)


## `set_active_area` setzt ein mittiges Quadrat – der Weg, auf dem die
## Ausbaustufen das Staatsgebiet vergrößern.
func _test_set_active_area_grows_centred(grid: GridState) -> void:
	grid.reset_active_cells()
	grid.reset_grid()

	var grown: int = GridState.START_AREA_SIZE + 4
	grid.set_active_area(grown)

	_check(grid.get_active_area_size() == grown, "die Kantenlaenge folgt (ist %d)" % grid.get_active_area_size())
	_check(grid.get_active_count() == grown * grown, "und die Zellzahl auch")
	_check(grid.is_active_cell(Vector2i(5, 5)), "die Mitte bleibt aktiv")

	var margin: int = (GridState.GRID_SIZE - grown) / 2
	_check(grid.is_active_cell(Vector2i(margin, margin)), "die neue Ecke ist dazugekommen")
	_check(
		not grid.is_active_cell(Vector2i(margin - 1, margin - 1)),
		"die Zelle davor bleibt draussen"
	)
	_check(grid.is_free(Vector2i(margin, margin)), "auf der neuen Flaeche laesst sich bauen")
	_check(grid.occupy(Vector2i(margin, margin), _make_dummy()), "und zwar wirklich")

	# Über das Grid hinaus wächst nichts.
	grid.set_active_area(GridState.GRID_SIZE + 8)
	_check(
		grid.get_active_count() == GridState.CELL_COUNT,
		"eine zu grosse Flaeche wird aufs Grid geklemmt (ist %d)" % grid.get_active_count()
	)


## `set_zone_active` schaltet einzelne Zellen dazu und meldet nur echte Änderungen.
func _test_active_cells_changed_only_on_real_change(grid: GridState) -> void:
	grid.reset_active_cells()

	var seen: Array[int] = [0]
	var handler := func() -> void: seen[0] += 1
	grid.active_cells_changed.connect(handler)

	var corner: Array[Vector2i] = GridState.cells_in_area(Vector2i(0, 0), Vector2i(2, 2))
	grid.set_zone_active(corner)
	_check(seen[0] == 1, "neue Zellen melden sich einmal (ist %d)" % seen[0])

	grid.set_zone_active(corner)
	_check(seen[0] == 1, "dieselben Zellen noch einmal melden sich nicht")

	grid.set_zone_active([Vector2i(5, 5)] as Array[Vector2i])
	_check(seen[0] == 1, "eine laengst aktive Zelle ebenso wenig")

	var count: int = grid.get_active_count()
	grid.set_zone_active([Vector2i(-1, -1), Vector2i(GridState.GRID_SIZE, 3)] as Array[Vector2i])
	_check(grid.get_active_count() == count, "Zellen ausserhalb des Grids kommen nicht dazu")
	_check(seen[0] == 1, "und melden auch nichts")

	grid.active_cells_changed.disconnect(handler)


## `active_bounds` umschließt die bebaubare Fläche – die Grundlage für
## Kamera-Clamp und Rathaus-Startplatz (HT-115).
func _test_active_bounds_follows_the_area(grid: GridState) -> void:
	grid.reset_active_cells()

	var start := grid.active_bounds()
	var origin := GridState.start_origin()
	_check(
		start == Rect2i(origin, Vector2i(GridState.START_AREA_SIZE, GridState.START_AREA_SIZE)),
		"Start-Grenze ist das mittige Quadrat (ist %s)" % start
	)

	# Das Rathaus steht mittig darin – und weil die Flaeche mittig im Grid liegt,
	# steht es auch im Weltursprung.
	var town_hall := BuildController.start_town_hall_origin(start, Vector2i(2, 2))
	_check(
		GridState.area_to_world(town_hall, Vector2i(2, 2)).is_equal_approx(Vector3.ZERO),
		"das Start-Rathaus steht im Weltursprung (Zelle %s)" % town_hall
	)

	grid.set_zone_active(GridState.cells_in_area(Vector2i(0, 0), Vector2i(GridState.GRID_SIZE, 2)))
	var grown := grid.active_bounds()
	_check(
		grown.position == Vector2i(0, 0) and grown.size.x == GridState.GRID_SIZE,
		"die Grenze waechst mit der neuen Flaeche (ist %s)" % grown
	)


## Der Weg zurück: `reset_active_cells` ist die Neugründung (HT-116).
func _test_reset_active_cells_returns_to_start(grid: GridState) -> void:
	grid.set_active_area(GridState.GRID_SIZE)
	grid.reset_active_cells()

	_check(
		grid.get_active_area_size() == GridState.START_AREA_SIZE,
		"nach dem Reset gilt wieder die Startflaeche"
	)
	_check(not grid.is_active_cell(Vector2i(0, 0)), "die Erweiterung ist wieder draussen")
