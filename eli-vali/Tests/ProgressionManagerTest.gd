extends SceneTree
## Selbsttest der reinen Wissens-Helfer (ProgressionCore, HT-E11).
##
## Ausführen:
##   Godot --headless --script res://Tests/ProgressionManagerTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden die seiteneffektfreien statischen Funktionen. Die
## signal-/Timer-gebundene Verdrahtung (Neuberechnung bei Bau/Abriss,
## Wissens-Tick) hängt an den Autoloads und wird im laufenden Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_sum_knowledge()
	_test_tick_knowledge()

	if _failures == 0:
		print("ProgressionManagerTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("ProgressionManagerTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _make_building(knowledge: float) -> Building:
	var data := BuildingData.new()
	data.knowledge = knowledge
	var building := Building.new()
	building.data = data
	return building


## Die Wissenssumme addiert die knowledge-Werte aller Gebäude (HT-E11).
func _test_sum_knowledge() -> void:
	var buildings: Array = [_make_building(5.0), _make_building(3.0), _make_building(0.0)]
	_check(is_equal_approx(ProgressionCore.sum_knowledge(buildings), 8.0), "Summe 5 + 3 + 0 = 8")
	for building in buildings:
		building.free()

	_check(is_equal_approx(ProgressionCore.sum_knowledge([]), 0.0), "leere Liste -> 0")

	var mixed: Array = [Node.new(), Building.new(), _make_building(5.0)]
	_check(is_equal_approx(ProgressionCore.sum_knowledge(mixed), 5.0), "nur gueltiges Gebaeude zaehlt")
	for node in mixed:
		node.free()


## Der Tick schreibt die Minutenrate anteilig zum Intervall gut und ist damit
## unabhängig von der Framerate (gleiches Muster wie EconomyLedger.tick_earnings).
func _test_tick_knowledge() -> void:
	_check(is_equal_approx(ProgressionCore.tick_knowledge(60.0, 1.0), 1.0), "60/min in 1 s -> 1")
	_check(is_equal_approx(ProgressionCore.tick_knowledge(300.0, 0.5), 2.5), "300/min in 0,5 s -> 2,5")
	_check(is_equal_approx(ProgressionCore.tick_knowledge(0.0, 1.0), 0.0), "0/min -> 0")
