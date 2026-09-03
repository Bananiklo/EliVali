extends SceneTree
## Selbsttest des BuildingRegistry / der 6 Test-Gebäude (HT-E5).
##
## Ausführen:
##   Godot --headless --script res://Tests/BuildingRegistryTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.

var _failures: int = 0


func _initialize() -> void:
	var catalog := BuildingCatalog.new()
	catalog.reload()

	_test_all_six_present(catalog)
	_test_menu_order(catalog)
	_test_values_fit_roles(catalog)
	_test_upgrade_setup(catalog)
	_test_icons(catalog)
	_test_unknown_id(catalog)

	catalog.free()

	if _failures == 0:
		print("BuildingRegistryTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("BuildingRegistryTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Alle 6 erwarteten Gebäudetypen werden geladen und sind per id erreichbar.
func _test_all_six_present(catalog: BuildingCatalog) -> void:
	var expected := [&"house", &"office", &"factory", &"hospital", &"school", &"town_hall"]
	_check(catalog.count() == expected.size(), "genau %d Gebaeude geladen (ist %d)" % [expected.size(), catalog.count()])
	for id in expected:
		_check(catalog.has(id), "Gebaeude '%s' vorhanden" % id)
		_check(catalog.get_data(id) != null, "get_data('%s') liefert Daten" % id)


## get_all() ist nach sort_order aufsteigend sortiert.
func _test_menu_order(catalog: BuildingCatalog) -> void:
	var all := catalog.get_all()
	for i in range(1, all.size()):
		_check(
			all[i - 1].sort_order <= all[i].sort_order,
			"Menue-Reihenfolge bei Index %d (%s vor %s)" % [i, all[i - 1].id, all[i].id]
		)


## Die Platzhalter-Werte passen qualitativ zur Rolle des Gebäudes.
func _test_values_fit_roles(catalog: BuildingCatalog) -> void:
	var house := catalog.get_data(&"house")
	var office := catalog.get_data(&"office")
	var factory := catalog.get_data(&"factory")
	var hospital := catalog.get_data(&"hospital")
	var school := catalog.get_data(&"school")
	var town_hall := catalog.get_data(&"town_hall")

	_check(house.population_capacity > 0, "Haus liefert Wohnraum")
	_check(office.income > 0.0 and office.jobs > 0, "Buero liefert Einkommen und Jobs")
	_check(factory.income > office.income, "Fabrik bringt mehr Einkommen als das Buero")
	_check(factory.jobs > office.jobs, "Fabrik bringt mehr Jobs als das Buero")
	_check(hospital.happiness > 0.0, "Krankenhaus hebt die Zufriedenheit")
	_check(school.happiness > 0.0 and school.knowledge > 0.0, "Schule liefert Zufriedenheit und Wissen")

	# Rathaus (HT-E17): einzigartiges Startgebäude, nicht baubar, nicht abreißbar.
	_check(not town_hall.player_buildable, "Rathaus ist nicht im Bau-Menue")
	_check(not town_hall.demolishable, "Rathaus ist nicht abreissbar")
	for id in [&"house", &"office", &"factory", &"hospital", &"school"]:
		_check(catalog.get_data(id).player_buildable, "'%s' ist baubar" % id)
		_check(catalog.get_data(id).demolishable, "'%s' ist abreissbar" % id)

	# Staatskapazität (HT-E13): das Rathaus liefert je Level, die anderen
	# verbrauchen; die Fabrik zieht am meisten.
	_check(not town_hall.state_capacity_per_level.is_empty(), "Rathaus liefert Staatskapazitaet je Level")
	_check(town_hall.state_capacity_per_level[0] > 0, "Rathaus liefert auf Level 1 Kapazitaet")
	_check(town_hall.state_capacity_cost == 0, "Rathaus verbraucht selbst keine Kapazitaet")
	for id in [&"house", &"office", &"factory", &"hospital", &"school"]:
		_check(catalog.get_data(id).state_capacity_cost > 0, "'%s' verbraucht Staatskapazitaet" % id)
	_check(
		factory.state_capacity_cost > house.state_capacity_cost,
		"Fabrik verbraucht mehr Kapazitaet als das Haus"
	)

	for id in [&"house", &"office", &"factory", &"hospital", &"school", &"town_hall"]:
		var data := catalog.get_data(id)
		_check(data.cost > 0.0, "'%s' hat Baukosten" % id)
		_check(data.upgrade_cost > 0.0, "'%s' hat Upgrade-Kosten" % id)

	# Staatslevel-Freischaltungen (HT-E15): Haus/Büro von Anfang an, mindestens
	# ein Gebäudetyp erst später.
	_check(house.unlock_level <= 1 and office.unlock_level <= 1, "Haus und Buero ab Level 1 baubar")
	_check(
		factory.unlock_level > 1 or school.unlock_level > 1 or hospital.unlock_level > 1,
		"mindestens ein Gebaeude ist erst ab einem hoeheren Staatslevel baubar"
	)


## Upgrade-Aufbau (HT-E16): jedes Gebäude ist ausbaubar, und wo Level-Modelle
## hinterlegt sind, passen sie zu `max_level`.
func _test_upgrade_setup(catalog: BuildingCatalog) -> void:
	for id in [&"house", &"office", &"factory", &"hospital", &"school", &"town_hall"]:
		var data := catalog.get_data(id)
		_check(data.max_level >= 2, "'%s' hat mindestens 2 Ausbaustufen" % id)
		_check(data.can_upgrade(), "'%s' ist ab Level 1 ausbaubar" % id)
		_check(
			data.get_next_upgrade_cost() >= data.upgrade_cost,
			"'%s' Upgrade-Preis waechst mit der Stufe" % id
		)
		if not data.model_scene_per_level.is_empty():
			_check(
				data.model_scene_per_level.size() == data.max_level,
				"'%s' hat ein Level-Modell je Ausbaustufe" % id
			)

	# Das Rathaus liefert Kapazität je Stufe – ein Eintrag pro Level (HT-E13/E16).
	var town_hall := catalog.get_data(&"town_hall")
	_check(
		town_hall.state_capacity_per_level.size() == town_hall.max_level,
		"Rathaus: ein Kapazitaets-Eintrag je Ausbaustufe"
	)

	# Die skalierten Getter steigen mit dem Level (HT-E16).
	var house := catalog.get_data(&"house").duplicate() as BuildingData
	var base_cap := house.get_population_capacity()
	house.level = 2
	_check(house.get_population_capacity() > base_cap, "Haus: Wohnraum steigt mit dem Level")


## Jeder Gebäudetyp bringt ein Menü-Icon mit (HT-64): ohne Icon bliebe die
## Bau-Karte bzw. der Panel-Kopf leer.
func _test_icons(catalog: BuildingCatalog) -> void:
	for data in catalog.get_all():
		_check(data.icon != null, "'%s' hat ein Icon" % data.id)


## Eine unbekannte id liefert null.
func _test_unknown_id(catalog: BuildingCatalog) -> void:
	_check(catalog.get_data(&"does_not_exist") == null, "unbekannte id -> null")
	_check(not catalog.has(&"does_not_exist"), "has(unbekannt) -> false")
