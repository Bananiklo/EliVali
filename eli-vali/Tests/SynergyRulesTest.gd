extends SceneTree
## Selbsttest der Nachbarschafts-Synergien (SynergyCatalog, HT-E14/#64/#65).
##
## Ausführen:
##   Godot --headless --script res://Tests/SynergyRulesTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden die geladenen Regeln, die ungeordnete Typ-Prüfung
## (`SynergyRuleData.involves`), die reine Summen-Rechnung
## (`SynergyCatalog.sum_effect_for_pairs`) und die Nachbarschafts-Sammlung aus
## dem Grid (`SynergyCatalog.collect_adjacent_type_pairs`). Die Verdrahtung in die
## Happiness (PopulationManager) hängt an den Autoloads und wird im laufenden
## Spiel geprüft; die reine Happiness-Formel deckt `PopulationManagerTest` ab.

var _failures: int = 0

# Dummy-Gebäude zum Aufräumen am Ende.
var _dummy_buildings: Array[Node] = []


func _initialize() -> void:
	var catalog := SynergyCatalog.new()
	catalog.reload()

	_test_all_rules_present(catalog)
	_test_involves_is_unordered(catalog)
	_test_sum_effect_for_pairs(catalog)
	_test_collect_adjacent_type_pairs(catalog)
	_test_house_neighbours_house_has_no_effect(catalog)
	_test_multi_cell_building_is_not_its_own_neighbour(catalog)

	catalog.free()
	for building in _dummy_buildings:
		building.free()

	if _failures == 0:
		print("SynergyRulesTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SynergyRulesTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Erzeugt ein Dummy-Gebäude mit gesetzter `data.id` (ohne Szene/Tree – der
## Building-Setter baut ohne `is_node_ready()` keine Darstellung auf).
func _make_building(id: StringName) -> Building:
	var data := BuildingData.new()
	data.id = id
	var building := Building.new()
	building.data = data
	_dummy_buildings.append(building)
	return building


## Die drei Test-Regeln werden geladen und sind per id erreichbar.
func _test_all_rules_present(catalog: SynergyCatalog) -> void:
	var expected := [&"house_school", &"house_hospital", &"house_factory"]
	_check(catalog.count() == expected.size(), "genau %d Regeln geladen (ist %d)" % [expected.size(), catalog.count()])
	for id in expected:
		_check(catalog.has(id), "Regel '%s' vorhanden" % id)
		_check(catalog.get_rule(id) != null, "get_rule('%s') liefert Daten" % id)
	_check(catalog.get_rule(&"does_not_exist") == null, "unbekannte id -> null")

	# Vorzeichen passen zur Rolle: Schule/Krankenhaus heben, Fabrik senkt.
	_check(catalog.get_rule(&"house_school").value > 0.0, "Schule neben Wohnen hebt die Happiness")
	_check(catalog.get_rule(&"house_hospital").value > 0.0, "Krankenhaus neben Wohnen hebt die Happiness")
	_check(catalog.get_rule(&"house_factory").value < 0.0, "Fabrik neben Wohnen senkt die Happiness")
	for id in expected:
		_check(catalog.get_rule(id).effect == &"happiness", "Regel '%s' wirkt auf happiness" % id)


## `involves` prüft die beiden Typen ungeordnet und lehnt fremde Typen ab.
func _test_involves_is_unordered(catalog: SynergyCatalog) -> void:
	var rule := catalog.get_rule(&"house_school")
	_check(rule.involves(&"house", &"school"), "involves(house, school) -> true")
	_check(rule.involves(&"school", &"house"), "involves(school, house) -> true (ungeordnet)")
	_check(not rule.involves(&"house", &"factory"), "involves(house, factory) -> false")
	_check(not rule.involves(&"house", &"house"), "involves(house, house) -> false")


## `sum_effect_for_pairs` summiert `value` jeder passenden Regel; Reihenfolge der
## Paar-Typen egal, fremde Paare und ein falscher effect_name zählen 0.
func _test_sum_effect_for_pairs(catalog: SynergyCatalog) -> void:
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"house", &"school"]], &"happiness"), 3.0),
		"Wohnen+Schule -> +3"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"school", &"house"]], &"happiness"), 3.0),
		"Schule+Wohnen -> +3 (ungeordnet)"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"house", &"factory"]], &"happiness"), -5.0),
		"Wohnen+Fabrik -> -5"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"house", &"office"]], &"happiness"), 0.0),
		"Wohnen+Buero -> keine Regel -> 0"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"house", &"school"]], &"productivity"), 0.0),
		"falscher effect_name -> 0"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([], &"happiness"), 0.0),
		"keine Paare -> 0"
	)

	var many := [
		[&"house", &"school"],
		[&"house", &"hospital"],
		[&"house", &"factory"],
		[&"office", &"factory"],
	]
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs(many, &"happiness"), 1.0),
		"3 + 3 - 5 + 0 = 1 ueber mehrere Paare"
	)


## `collect_adjacent_type_pairs` liefert jedes benachbarte Gebäudepaar genau
## einmal. Aufbau: Fabrik – Haus – Schule in einer Reihe, also ist das Haus
## Nachbar von beiden, Fabrik und Schule sind es nicht (Abstand 2).
func _test_collect_adjacent_type_pairs(catalog: SynergyCatalog) -> void:
	var grid := GridState.new()
	grid.occupy(Vector2i(3, 5), _make_building(&"factory"))
	grid.occupy(Vector2i(4, 5), _make_building(&"house"))
	grid.occupy(Vector2i(5, 5), _make_building(&"school"))

	var pairs := SynergyCatalog.collect_adjacent_type_pairs(grid)
	_check(pairs.size() == 2, "genau 2 Nachbarpaare (ist %d)" % pairs.size())
	_check(_has_pair(pairs, &"house", &"factory"), "Paar Haus-Fabrik gesammelt")
	_check(_has_pair(pairs, &"house", &"school"), "Paar Haus-Schule gesammelt")
	_check(not _has_pair(pairs, &"factory", &"school"), "Fabrik-Schule sind nicht benachbart")

	# Über den Katalog ergibt das -5 (Fabrik) + 3 (Schule) = -2.
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs(pairs, &"happiness"), -2.0),
		"Fabrik+Haus+Schule in Reihe -> -5 + 3 = -2"
	)

	grid.free()


## Zwei benachbarte Wohnhäuser lösen keine Regel aus (Paar wird gesammelt, hat
## aber keinen Effekt).
func _test_house_neighbours_house_has_no_effect(catalog: SynergyCatalog) -> void:
	var grid := GridState.new()
	grid.occupy(Vector2i(4, 5), _make_building(&"house"))
	grid.occupy(Vector2i(4, 6), _make_building(&"house"))

	var pairs := SynergyCatalog.collect_adjacent_type_pairs(grid)
	_check(pairs.size() == 1, "ein Nachbarpaar (ist %d)" % pairs.size())
	_check(_has_pair(pairs, &"house", &"house"), "Paar Haus-Haus gesammelt")
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs(pairs, &"happiness"), 0.0),
		"Haus neben Haus -> keine Regel -> 0"
	)

	grid.free()


## Ein 2x2-Gebäude (Rathaus, HT-E17) belegt vier Zellen mit demselben Node und
## darf nicht als sein eigener Nachbar in den Paaren auftauchen.
func _test_multi_cell_building_is_not_its_own_neighbour(catalog: SynergyCatalog) -> void:
	var grid := GridState.new()
	grid.occupy_area(Vector2i(5, 5), Vector2i(2, 2), _make_building(&"town_hall"))

	var pairs := SynergyCatalog.collect_adjacent_type_pairs(grid)
	_check(pairs.is_empty(), "alleinstehendes 2x2-Gebaeude -> keine Paare (ist %d)" % pairs.size())

	# Ein Haus daneben ergibt sehr wohl ein Paar (auch wenn es keine Regel dafuer gibt).
	grid.occupy(Vector2i(4, 5), _make_building(&"house"))
	var with_house := SynergyCatalog.collect_adjacent_type_pairs(grid)
	_check(_has_pair(with_house, &"house", &"town_hall"), "Haus neben dem Rathaus ergibt ein Paar")

	grid.free()


## Enthält `pairs` – in beliebiger Reihenfolge – das Typenpaar (a, b)?
func _has_pair(pairs: Array, a: StringName, b: StringName) -> bool:
	for pair in pairs:
		if (pair[0] == a and pair[1] == b) or (pair[0] == b and pair[1] == a):
			return true
	return false
