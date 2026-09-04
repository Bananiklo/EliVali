extends SceneTree
## Selbsttest der reinen Helfer des ProgressionCore: Wissen (HT-E11),
## Staatskapazität (HT-E13) und Staatslevel (HT-E15).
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
	_test_population_knowledge_factor()
	_test_sum_capacity_cost()
	_test_sum_capacity_supply()
	_test_capacity_for_level()
	_test_can_place()
	_test_town_hall_level()
	_test_count_buildings_by_id()
	_test_level_requirements_met()
	_test_highest_reached_level()
	_test_level_data_for()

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


## Gebäude mit id und Level (HT-E15).
func _make_typed_building(id: StringName, level: int = 1, per_level := PackedInt32Array()) -> Building:
	var data := BuildingData.new()
	data.id = id
	data.level = level
	data.state_capacity_per_level = per_level
	var building := Building.new()
	building.data = data
	return building


## LevelData mit Bedingungen (HT-E15).
func _make_level(level: int, pop: int = 0, money: float = 0.0, knowledge: float = 0.0, required := {}) -> LevelData:
	var data := LevelData.new()
	data.level = level
	data.min_population = pop
	data.min_money = money
	data.min_knowledge = knowledge
	data.required_buildings = required
	return data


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


## Der Bevölkerungs-/Bildungsfaktor auf die Wissensrate (HT-90): neutral ohne
## Bevölkerung, halber Bonus am Halbwertspunkt, monoton steigend und gesättigt.
func _test_population_knowledge_factor() -> void:
	_check(
		is_equal_approx(ProgressionCore.population_knowledge_factor(0), 1.0),
		"keine Bevoelkerung -> Faktor 1.0 (neutraler Default)"
	)

	var half_point: int = int(ProgressionCore.KNOWLEDGE_POPULATION_HALF_POINT)
	var half_bonus: float = 1.0 + (ProgressionCore.KNOWLEDGE_POPULATION_FACTOR_MAX - 1.0) * 0.5
	_check(
		is_equal_approx(ProgressionCore.population_knowledge_factor(half_point), half_bonus),
		"am Halbwertspunkt -> exakt der halbe Bonus"
	)

	_check(
		ProgressionCore.population_knowledge_factor(20) > 1.0,
		"etwas Bevoelkerung -> Faktor ueber 1 (mehr Wissen pro Minute)"
	)
	_check(
		ProgressionCore.population_knowledge_factor(20)
		< ProgressionCore.population_knowledge_factor(400),
		"Faktor steigt monoton mit der Bevoelkerung"
	)
	_check(
		ProgressionCore.population_knowledge_factor(1_000_000)
		< ProgressionCore.KNOWLEDGE_POPULATION_FACTOR_MAX,
		"sehr grosse Bevoelkerung -> Faktor bleibt unter der Obergrenze (saettigt)"
	)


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

	_check(ProgressionCore.sum_capacity_supply([]) == 0, "leere Liste -> 0 (ohne Rathaus keine Kapazitaet)")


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


## Das Rathaus-Level ist das `level` des Versorgungsbaus (nicht-leeres
## per_level); ohne einen solchen -> 0, mehrere -> das höchste (HT-E15).
func _test_town_hall_level() -> void:
	var caps := PackedInt32Array([100, 250, 500])
	var th := _make_typed_building(&"town_hall", 2, caps)
	var house := _make_typed_building(&"house", 1)
	_check(ProgressionCore.town_hall_level([house, th]) == 2, "Rathaus Level 2 -> 2")
	_check(ProgressionCore.town_hall_level([house]) == 0, "ohne Rathaus -> 0")
	_check(ProgressionCore.town_hall_level([]) == 0, "leere Liste -> 0")

	var th_low := _make_typed_building(&"town_hall", 1, caps)
	_check(ProgressionCore.town_hall_level([th_low, th]) == 2, "mehrere -> hoechstes Level")

	for b in [th, house, th_low]:
		b.free()


## Die Gebäudezählung gruppiert nach id (HT-E15).
func _test_count_buildings_by_id() -> void:
	var buildings: Array = [
		_make_typed_building(&"house"),
		_make_typed_building(&"house"),
		_make_typed_building(&"school"),
		Node.new(),
	]
	var counts := ProgressionCore.count_buildings_by_id(buildings)
	_check(int(counts.get(&"house", 0)) == 2, "2 Haeuser gezaehlt")
	_check(int(counts.get(&"school", 0)) == 1, "1 Schule gezaehlt")
	_check(int(counts.get(&"factory", 0)) == 0, "keine Fabrik -> 0")
	for b in buildings:
		b.free()

	_check(ProgressionCore.count_buildings_by_id([]).is_empty(), "leere Liste -> leeres Dictionary")


## Alle Bedingungen einer LevelData werden geprüft; jede kann für sich scheitern.
func _test_level_requirements_met() -> void:
	var ld := _make_level(2, 25, 400.0, 10.0, { &"house": 3 })
	var full := { &"house": 3, &"school": 1 }

	_check(
		ProgressionCore.level_requirements_met(ld, 25, 400.0, 10.0, full),
		"alle Bedingungen exakt erfuellt -> true"
	)
	_check(
		not ProgressionCore.level_requirements_met(ld, 24, 400.0, 10.0, full),
		"Bevoelkerung zu niedrig -> false"
	)
	_check(
		not ProgressionCore.level_requirements_met(ld, 25, 399.0, 10.0, full),
		"Geld zu niedrig -> false"
	)
	_check(
		not ProgressionCore.level_requirements_met(ld, 25, 400.0, 9.0, full),
		"Wissen zu niedrig -> false"
	)
	_check(
		not ProgressionCore.level_requirements_met(ld, 25, 400.0, 10.0, { &"house": 2 }),
		"zu wenige Haeuser -> false"
	)
	_check(
		ProgressionCore.level_requirements_met(_make_level(2), 0, 0.0, 0.0, {}),
		"LevelData ohne Bedingungen -> immer true"
	)


## Der Aufstieg klettert Stufe für Stufe und stoppt an einer nicht erfüllten
## oder fehlenden Stufe (HT-E15).
func _test_highest_reached_level() -> void:
	var levels := [
		_make_level(2, 25, 0.0, 0.0, {}),
		_make_level(3, 70, 0.0, 0.0, {}),
	]

	_check(
		ProgressionCore.highest_reached_level(1, levels, 10, 0.0, 0.0, {}) == 1,
		"nichts erfuellt -> bleibt auf dem Sockel"
	)
	_check(
		ProgressionCore.highest_reached_level(1, levels, 30, 0.0, 0.0, {}) == 2,
		"Level-2-Bedingung erfuellt -> 2"
	)
	_check(
		ProgressionCore.highest_reached_level(1, levels, 100, 0.0, 0.0, {}) == 3,
		"Level 2 und 3 erfuellt -> 3 (Stufe fuer Stufe)"
	)
	_check(
		ProgressionCore.highest_reached_level(2, levels, 100, 0.0, 0.0, {}) == 3,
		"Sockel schon 2, Level 3 erfuellt -> 3"
	)
	_check(
		ProgressionCore.highest_reached_level(1, [_make_level(3, 0, 0.0, 0.0, {})], 999, 0.0, 0.0, {}) == 1,
		"Luecke (kein Level 2) stoppt den Aufstieg"
	)


## `level_data_for` findet die Stufe oder liefert null.
func _test_level_data_for() -> void:
	var levels := [_make_level(2), _make_level(3)]
	_check(ProgressionCore.level_data_for(levels, 3).level == 3, "Level 3 gefunden")
	_check(ProgressionCore.level_data_for(levels, 5) == null, "unbekanntes Level -> null")
