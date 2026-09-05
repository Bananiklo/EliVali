extends SceneTree
## Selbsttest der Nachbarschafts-Synergien (SynergyCatalog, HT-E14/#64/#65).
##
## Ausführen:
##   Godot --headless --script res://Tests/SynergyRulesTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden die geladenen Regeln, die ungeordnete Typ-Prüfung
## (`SynergyRuleData.involves`), die reine Summen-Rechnung
## (`SynergyCatalog.sum_effect_for_pairs`), die Nachbarschafts-Sammlung aus dem
## Grid (`SynergyCatalog.collect_adjacent_type_pairs`) und der Produktivitäts-Pfad
## bis in den Einkommens-Faktor (`EconomyLedger.synergy_income_factor`, HT-91).
## Die Verdrahtung in Happiness und Einkommen (Population-/EconomyManager) hängt
## an den Autoloads und wird im laufenden Spiel geprüft; die reine
## Happiness-Formel deckt `PopulationManagerTest` ab.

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
	_test_productivity_effect_is_separate_from_happiness(catalog)
	_test_productivity_pairs_feed_the_income_factor(catalog)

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


## Alle Test-Regeln werden geladen und sind per id erreichbar – die
## Happiness-Regeln (HT-E14/#64) und die Produktivitäts-Regeln (HT-91).
func _test_all_rules_present(catalog: SynergyCatalog) -> void:
	var happiness_rules := [&"house_school", &"house_hospital", &"house_factory"]
	var productivity_rules := [&"office_school", &"factory_hospital"]
	var expected: Array = happiness_rules + productivity_rules

	_check(catalog.count() == expected.size(), "genau %d Regeln geladen (ist %d)" % [expected.size(), catalog.count()])
	for id in expected:
		_check(catalog.has(id), "Regel '%s' vorhanden" % id)
		_check(catalog.get_rule(id) != null, "get_rule('%s') liefert Daten" % id)
	_check(catalog.get_rule(&"does_not_exist") == null, "unbekannte id -> null")

	# Vorzeichen passen zur Rolle: Schule/Krankenhaus heben, Fabrik senkt.
	_check(catalog.get_rule(&"house_school").value > 0.0, "Schule neben Wohnen hebt die Happiness")
	_check(catalog.get_rule(&"house_hospital").value > 0.0, "Krankenhaus neben Wohnen hebt die Happiness")
	_check(catalog.get_rule(&"house_factory").value < 0.0, "Fabrik neben Wohnen senkt die Happiness")
	for id in happiness_rules:
		_check(catalog.get_rule(id).effect == &"happiness", "Regel '%s' wirkt auf happiness" % id)

	# Produktivität (HT-91): Bildung neben Büro hebt, Emissionen neben Klinik senken.
	_check(
		catalog.get_rule(&"office_school").value > 0.0,
		"Schule neben Buero hebt die Produktivitaet"
	)
	_check(
		catalog.get_rule(&"factory_hospital").value < 0.0,
		"Fabrik neben Krankenhaus senkt die Produktivitaet"
	)
	for id in productivity_rules:
		_check(catalog.get_rule(id).effect == &"productivity", "Regel '%s' wirkt auf productivity" % id)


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
	_open_whole_grid(grid)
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
	_open_whole_grid(grid)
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
	_open_whole_grid(grid)
	grid.occupy_area(Vector2i(5, 5), Vector2i(2, 2), _make_building(&"town_hall"))

	var pairs := SynergyCatalog.collect_adjacent_type_pairs(grid)
	_check(pairs.is_empty(), "alleinstehendes 2x2-Gebaeude -> keine Paare (ist %d)" % pairs.size())

	# Ein Haus daneben ergibt sehr wohl ein Paar (auch wenn es keine Regel dafuer gibt).
	grid.occupy(Vector2i(4, 5), _make_building(&"house"))
	var with_house := SynergyCatalog.collect_adjacent_type_pairs(grid)
	_check(_has_pair(with_house, &"house", &"town_hall"), "Haus neben dem Rathaus ergibt ein Paar")

	grid.free()


## Die beiden Effekt-Töpfe sind streng getrennt (HT-91): ein Produktivitäts-Paar
## zählt nicht in die Happiness und umgekehrt. Sonst würde ein Bau-Bonus doppelt
## wirken.
func _test_productivity_effect_is_separate_from_happiness(catalog: SynergyCatalog) -> void:
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"office", &"school"]], &"productivity"), 8.0),
		"Buero+Schule -> +8 Produktivitaet"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"school", &"office"]], &"productivity"), 8.0),
		"Schule+Buero -> +8 (ungeordnet)"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"office", &"school"]], &"happiness"), 0.0),
		"Buero+Schule -> keine Happiness-Regel -> 0"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"factory", &"hospital"]], &"productivity"), -6.0),
		"Fabrik+Krankenhaus -> -6 Produktivitaet"
	)
	_check(
		is_equal_approx(catalog.sum_effect_for_pairs([[&"house", &"factory"]], &"productivity"), 0.0),
		"Wohnen+Fabrik wirkt nur auf happiness, nicht auf productivity"
	)


## Der komplette neue Pfad (HT-91): Grid -> Nachbarpaare -> Produktivitäts-Summe
## -> Einkommens-Faktor. Aufbau: Schule – Büro – Fabrik in einer Reihe, also ist
## das Büro Nachbar von beiden, Schule und Fabrik sind es nicht (Abstand 2).
func _test_productivity_pairs_feed_the_income_factor(catalog: SynergyCatalog) -> void:
	var grid := GridState.new()
	_open_whole_grid(grid)
	grid.occupy(Vector2i(3, 7), _make_building(&"school"))
	grid.occupy(Vector2i(4, 7), _make_building(&"office"))
	grid.occupy(Vector2i(5, 7), _make_building(&"factory"))

	var pairs := SynergyCatalog.collect_adjacent_type_pairs(grid)
	# Nur Büro+Schule hat eine Produktivitäts-Regel (+8); Büro+Fabrik hat keine.
	var sum: float = catalog.sum_effect_for_pairs(pairs, &"productivity")
	_check(is_equal_approx(sum, 8.0), "Schule+Buero+Fabrik in Reihe -> +8 Produktivitaet")
	_check(
		is_equal_approx(EconomyLedger.synergy_income_factor(sum), 1.08),
		"+8 Prozentpunkte -> Einkommens-Faktor 1,08"
	)

	# Das Krankenhaus ans Büro und die Fabrik ist plötzlich der schlechte Nachbar.
	grid.occupy(Vector2i(5, 8), _make_building(&"hospital"))
	var with_hospital := SynergyCatalog.collect_adjacent_type_pairs(grid)
	var mixed_sum: float = catalog.sum_effect_for_pairs(with_hospital, &"productivity")
	_check(is_equal_approx(mixed_sum, 2.0), "+8 (Buero+Schule) - 6 (Fabrik+Klinik) = +2")
	_check(
		EconomyLedger.synergy_income_factor(mixed_sum)
		< EconomyLedger.synergy_income_factor(sum),
		"schlechte Nachbarschaft senkt den Einkommens-Faktor"
	)

	grid.free()


## Enthält `pairs` – in beliebiger Reihenfolge – das Typenpaar (a, b)?
func _has_pair(pairs: Array, a: StringName, b: StringName) -> bool:
	for pair in pairs:
		if (pair[0] == a and pair[1] == b) or (pair[0] == b and pair[1] == a):
			return true
	return false


## Diese Prüfungen gelten den Synergie-Regeln und nicht dem Staatsgebiet: das
## ganze Grid wird darum bebaubar gemacht (HT-112), damit die Test-Gebäude auf
## ihren gewohnten Zellen stehen können.
func _open_whole_grid(grid: GridState) -> void:
	grid.set_active_area(GridState.GRID_SIZE)
