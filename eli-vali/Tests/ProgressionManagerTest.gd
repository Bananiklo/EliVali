extends SceneTree
## Selbsttest der reinen Helfer des ProgressionCore: Wissen (HT-E11) und
## Staatskapazität (HT-E13).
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
	_test_sum_capacity_cost()
	_test_sum_capacity_supply()
	_test_capacity_for_level()
	_test_can_place()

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


## Gebäude mit Staatskapazitäts-Werten (HT-E13): Verbrauch, Angebot je Level, Level.
func _make_capacity_building(cost: int, per_level: PackedInt32Array, level: int = 1) -> Building:
	var data := BuildingData.new()
	data.state_capacity_cost = cost
	data.state_capacity_per_level = per_level
	data.level = level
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


## Der Verbrauch ist die Summe der state_capacity_cost aller Gebäude (HT-45/#61).
func _test_sum_capacity_cost() -> void:
	var empty := PackedInt32Array()
	var buildings: Array = [
		_make_capacity_building(3, empty),
		_make_capacity_building(12, empty),
		_make_capacity_building(0, PackedInt32Array([100])),
	]
	_check(ProgressionCore.sum_capacity_cost(buildings) == 15, "Summe 3 + 12 + 0 = 15")
	for building in buildings:
		building.free()

	_check(ProgressionCore.sum_capacity_cost([]) == 0, "leere Liste -> 0")

	var mixed: Array = [Node.new(), Building.new(), _make_capacity_building(5, empty)]
	_check(ProgressionCore.sum_capacity_cost(mixed) == 5, "nur gueltiges Gebaeude zaehlt")
	for node in mixed:
		node.free()


## Das Angebot summiert je Versorgungsbau den zum Level passenden Eintrag,
## Verbraucher (leere Liste) liefern 0 (HT-46/#62).
func _test_sum_capacity_supply() -> void:
	var caps := PackedInt32Array([100, 250, 500])
	var buildings: Array = [
		_make_capacity_building(0, caps, 1),
		_make_capacity_building(0, caps, 2),
		_make_capacity_building(3, PackedInt32Array()),
	]
	_check(ProgressionCore.sum_capacity_supply(buildings) == 350, "Level 1 (100) + Level 2 (250) + Verbraucher (0) = 350")
	for building in buildings:
		building.free()

	_check(ProgressionCore.sum_capacity_supply([]) == 0, "leere Liste -> 0 (ohne Regierung keine Kapazitaet)")


## Der Level-Eintrag ist 1-basiert und wird auf die Listengrenzen geklemmt.
func _test_capacity_for_level() -> void:
	var caps := PackedInt32Array([100, 250, 500])
	_check(ProgressionCore.capacity_for_level(caps, 1) == 100, "Level 1 -> 100")
	_check(ProgressionCore.capacity_for_level(caps, 2) == 250, "Level 2 -> 250")
	_check(ProgressionCore.capacity_for_level(caps, 3) == 500, "Level 3 -> 500")
	_check(ProgressionCore.capacity_for_level(caps, 9) == 500, "Level ueber der Liste -> hoechster Eintrag")
	_check(ProgressionCore.capacity_for_level(caps, 0) == 100, "Level unter 1 -> erster Eintrag")
	_check(ProgressionCore.capacity_for_level(PackedInt32Array(), 1) == 0, "leere Liste -> 0")


## Ein Bau passt, solange used + Verbrauch die max-Kapazität nicht übersteigt.
func _test_can_place() -> void:
	_check(ProgressionCore.can_place(0, 100, 3), "0 + 3 <= 100 -> passt")
	_check(ProgressionCore.can_place(97, 100, 3), "97 + 3 = 100 -> passt exakt")
	_check(not ProgressionCore.can_place(98, 100, 3), "98 + 3 = 101 > 100 -> gesperrt")
	_check(not ProgressionCore.can_place(0, 0, 3), "ohne Kapazitaet (max 0) -> gesperrt")
	_check(ProgressionCore.can_place(0, 0, 0), "kostenloser Bau passt auch ohne Kapazitaet")
