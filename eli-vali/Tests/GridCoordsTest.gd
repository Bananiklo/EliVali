extends SceneTree
## Minimaler Selbsttest der reinen Grid-Koordinaten-Funktionen (GridState).
##
## Ausführen:
##   Godot --headless --script res://Tests/GridCoordsTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.

var _failures: int = 0


func _initialize() -> void:
	_test_roundtrip_all_cells()
	_test_out_of_bounds()
	_test_cell_centers()
	_test_edges()

	if _failures == 0:
		print("GridCoordsTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("GridCoordsTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Hin- und Rückwandlung muss für jede gültige Zelle konsistent sein.
func _test_roundtrip_all_cells() -> void:
	for x in GridState.GRID_SIZE:
		for y in GridState.GRID_SIZE:
			var cell := Vector2i(x, y)
			var back := GridState.world_to_cell(GridState.cell_to_world(cell))
			_check(back == cell, "Roundtrip %s -> %s" % [cell, back])


## Positionen außerhalb des Grids liefern INVALID_CELL.
func _test_out_of_bounds() -> void:
	var half := GridState.half_extent()
	var outside := [
		Vector3(half + 0.01, 0.0, 0.0),
		Vector3(-half - 0.01, 0.0, 0.0),
		Vector3(0.0, 0.0, half + 5.0),
		Vector3(-100.0, 0.0, -100.0),
	]
	for position in outside:
		_check(
			GridState.world_to_cell(position) == GridState.INVALID_CELL,
			"Ausserhalb %s -> INVALID_CELL" % position
		)


## cell_to_world liefert den Zellmittelpunkt.
func _test_cell_centers() -> void:
	var half := GridState.half_extent()
	_check(
		GridState.cell_to_world(Vector2i(0, 0)).is_equal_approx(Vector3(-half + 0.5, 0.0, -half + 0.5)),
		"Mittelpunkt (0,0)"
	)
	var last := GridState.GRID_SIZE - 1
	_check(
		GridState.cell_to_world(Vector2i(last, last)).is_equal_approx(Vector3(half - 0.5, 0.0, half - 0.5)),
		"Mittelpunkt (%d,%d)" % [last, last]
	)


## Die linke/obere Grenze gehört noch zu Zelle 0, die rechte/untere nicht mehr.
func _test_edges() -> void:
	var half := GridState.half_extent()
	_check(GridState.world_to_cell(Vector3(-half, 0.0, -half)) == Vector2i(0, 0), "Untere Ecke inklusiv")
	_check(GridState.world_to_cell(Vector3(half, 0.0, half)) == GridState.INVALID_CELL, "Obere Ecke exklusiv")
