extends SceneTree
## Selbsttest der Gebäude-Upgrades (HT-E16 / HT-E19): explizite Level-Tabellen
## (`BuildingData.levels`), Index-Klemmung, Upgrade-Kosten je Stufe, der
## Formel-Fallback bei leerer Tabelle und die reine Zustandsänderung in
## `Building.upgrade()`.
##
## Ausführen:
##   Godot --headless --script res://Tests/BuildingUpgradeTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet wird die seiteneffektfreie Rechen- und Datenlogik. Die
## signal-/Timer-gebundene Verdrahtung (Neuberechnung der Fach-Manager bei
## `GridManager.building_changed`) hängt an den Autoloads und wird im laufenden
## Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_scaled_by_level()
	_test_next_upgrade_cost()
	_test_can_upgrade()
	_test_scaled_getters()
	_test_happiness_unscaled()
	_test_capacity_cost_delta()
	_test_model_scene_fallback()
	_test_cell_fill()
	_test_building_upgrade()
	# HT-E19 – explizite Level-Tabellen.
	_test_levels_table_lookup()
	_test_levels_index_clamp()
	_test_levels_upgrade_cost()
	_test_levels_capacity_delta()
	_test_levels_supply()
	_test_formula_fallback_on_empty_table()

	if _failures == 0:
		print("BuildingUpgradeTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("BuildingUpgradeTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _make_data() -> BuildingData:
	var data := BuildingData.new()
	data.level_stat_growth = 0.5
	data.upgrade_cost_growth = 0.6
	return data


## Die lineare Level-Kurve: Level 1 = Basis, jede weitere Stufe + growth·Basis.
func _test_scaled_by_level() -> void:
	_check(is_equal_approx(BuildingData.scaled_by_level(10.0, 1, 0.5), 10.0), "Level 1 -> Basis")
	_check(is_equal_approx(BuildingData.scaled_by_level(10.0, 2, 0.5), 15.0), "Level 2 -> +50 %")
	_check(is_equal_approx(BuildingData.scaled_by_level(10.0, 3, 0.5), 20.0), "Level 3 -> +100 %")
	_check(is_equal_approx(BuildingData.scaled_by_level(10.0, 0, 0.5), 10.0), "Level < 1 zaehlt wie Level 1")
	_check(is_equal_approx(BuildingData.scaled_by_level(10.0, 5, 0.0), 10.0), "growth 0 -> immer Basis")


## Der Upgrade-Preis wächst mit jeder bereits erreichten Stufe.
func _test_next_upgrade_cost() -> void:
	var data := _make_data()
	data.upgrade_cost = 100.0
	data.level = 1
	_check(is_equal_approx(data.get_next_upgrade_cost(), 100.0), "Level 1 -> 100")
	data.level = 2
	_check(is_equal_approx(data.get_next_upgrade_cost(), 160.0), "Level 2 -> 100 * 1.6 = 160")


## `can_upgrade()` sperrt bei fehlendem Preis und ab `max_level`.
func _test_can_upgrade() -> void:
	var data := _make_data()
	data.upgrade_cost = 100.0
	data.max_level = 3
	data.level = 1
	_check(data.can_upgrade(), "Level 1 von 3, Preis gesetzt -> ausbaubar")
	data.level = 3
	_check(not data.can_upgrade(), "auf max_level -> nicht ausbaubar")
	data.level = 1
	data.upgrade_cost = 0.0
	_check(not data.can_upgrade(), "ohne Upgrade-Preis -> nicht ausbaubar")


## Die laufenden Kennwerte skalieren mit dem Level, ganzzahlige kaufmännisch
## gerundet.
func _test_scaled_getters() -> void:
	var data := _make_data()
	data.income = 30.0
	data.jobs = 6
	data.population_capacity = 8
	data.knowledge = 5.0
	data.state_capacity_cost = 3
	data.level = 1
	_check(is_equal_approx(data.get_income(), 30.0), "Einkommen Level 1")
	_check(data.get_jobs() == 6, "Jobs Level 1")
	data.level = 2
	_check(is_equal_approx(data.get_income(), 45.0), "Einkommen Level 2 (+50 %)")
	_check(data.get_jobs() == 9, "Jobs Level 2 (6 -> 9)")
	_check(data.get_population_capacity() == 12, "Wohnraum Level 2 (8 -> 12)")
	_check(is_equal_approx(data.get_knowledge(), 7.5), "Wissen Level 2 (5 -> 7,5)")
	_check(data.get_state_capacity_cost() == 5, "Kapazitaetsverbrauch Level 2 (3 -> 4,5 -> 5)")


## `happiness` bleibt über alle Stufen gleich (Positions-Puzzle HT-E14).
func _test_happiness_unscaled() -> void:
	var data := _make_data()
	data.happiness = -4.0
	data.level = 3
	_check(is_equal_approx(data.get_happiness(), -4.0), "Happiness bleibt bei -4")


## Der Kapazitäts-Mehrbedarf des nächsten Levels ist die Differenz zum aktuellen,
## nie negativ.
func _test_capacity_cost_delta() -> void:
	var data := _make_data()
	data.state_capacity_cost = 10
	data.level = 1
	_check(data.capacity_cost_delta_for_next_level() == 5, "10 -> 15, Delta 5")
	var free_data := _make_data()
	free_data.state_capacity_cost = 0
	_check(free_data.capacity_cost_delta_for_next_level() == 0, "ohne Verbrauch -> Delta 0")


## Ohne `model_scene_per_level` greift der Fallback auf `model_scene`.
func _test_model_scene_fallback() -> void:
	var data := _make_data()
	_check(data.model_scene_for_level() == null, "kein Modell gesetzt -> null (Platzhalter)")
	_check(data.model_scene_per_level.is_empty(), "Level-Liste ist per Default leer")


## Der Füllgrad der Kachel (HT-155) läuft linear von FILL_MIN auf Stufe 1 bis
## FILL_MAX auf der Maximalstufe – und bleibt an beiden Enden stehen.
func _test_cell_fill() -> void:
	_check(
		is_equal_approx(BuildingData.cell_fill_for(1, 6), BuildingData.FILL_MIN),
		"Stufe 1 von 6 -> FILL_MIN"
	)
	_check(
		is_equal_approx(BuildingData.cell_fill_for(6, 6), BuildingData.FILL_MAX),
		"Stufe 6 von 6 -> FILL_MAX"
	)
	var mid: float = BuildingData.cell_fill_for(3, 5)
	_check(is_equal_approx(mid, 0.9), "Stufe 3 von 5 -> genau die Mitte (0.9)")

	# Monoton: jede Stufe füllt mehr als die vorige, keine schrumpft.
	var previous: float = 0.0
	for level in range(1, 7):
		var fill: float = BuildingData.cell_fill_for(level, 6)
		_check(fill > previous, "Stufe %d fuellt mehr als die vorige" % level)
		previous = fill

	# Ein einstufiges Gebäude kann nicht wachsen – es füllt sofort ganz aus.
	_check(
		is_equal_approx(BuildingData.cell_fill_for(1, 1), BuildingData.FILL_MAX),
		"nur eine Stufe -> FILL_MAX"
	)

	# Ausserhalb der Tabelle wird geklemmt statt extrapoliert: nichts waechst
	# ueber die Kachel hinaus, auch nicht bei kaputten Daten.
	_check(
		is_equal_approx(BuildingData.cell_fill_for(99, 6), BuildingData.FILL_MAX),
		"Stufe ueber der Maximalstufe -> FILL_MAX"
	)
	_check(
		is_equal_approx(BuildingData.cell_fill_for(0, 6), BuildingData.FILL_MIN),
		"Stufe unter 1 -> FILL_MIN"
	)

	# Und dasselbe ueber die Instanz, inklusive Maximalstufe aus der Tabelle.
	var data := _make_table_data()
	data.level = 1
	_check(is_equal_approx(data.cell_fill(), BuildingData.FILL_MIN), "Instanz Stufe 1 -> FILL_MIN")
	data.level = data.effective_max_level()
	_check(is_equal_approx(data.cell_fill(), BuildingData.FILL_MAX), "Instanz Maximalstufe -> FILL_MAX")


## --- HT-E19: explizite Level-Tabellen ----------------------------------------

## BuildingData mit einer expliziten 3-Stufen-Tabelle (Preis UND Wirkung je
## Stufe direkt gesetzt, keine Formel).
func _make_table_data() -> BuildingData:
	var data := BuildingData.new()

	var l1 := BuildingLevelData.new()
	l1.build_cost = 100.0
	l1.income = 10.0
	l1.jobs = 4
	l1.population_capacity = 8
	l1.state_capacity_cost = 3

	var l2 := BuildingLevelData.new()
	l2.upgrade_cost = 150.0
	l2.income = 16.0
	l2.jobs = 6
	l2.population_capacity = 12
	l2.state_capacity_cost = 5

	var l3 := BuildingLevelData.new()
	l3.upgrade_cost = 240.0
	l3.income = 22.0
	l3.jobs = 8
	l3.population_capacity = 16
	l3.state_capacity_cost = 6

	data.levels = [l1, l2, l3]
	return data


## Die Getter lesen Preis und Wirkung aus dem zum Level passenden Tabelleneintrag.
func _test_levels_table_lookup() -> void:
	var data := _make_table_data()
	data.level = 1
	_check(is_equal_approx(data.get_cost(), 100.0), "get_cost = build_cost der Level-1-Zeile")
	_check(is_equal_approx(data.get_income(), 10.0), "Einkommen aus der Tabelle (Level 1)")
	_check(data.get_jobs() == 4, "Jobs aus der Tabelle (Level 1)")
	_check(data.effective_max_level() == 3, "effective_max_level = Tabellenlaenge")
	data.level = 2
	_check(is_equal_approx(data.get_income(), 16.0), "Einkommen aus der Tabelle (Level 2)")
	_check(data.get_population_capacity() == 12, "Wohnraum aus der Tabelle (Level 2)")
	_check(data.get_state_capacity_cost() == 5, "Kapazitaetsbedarf aus der Tabelle (Level 2)")


## Levels außerhalb der Tabelle werden auf den ersten bzw. letzten Eintrag geklemmt.
func _test_levels_index_clamp() -> void:
	var data := _make_table_data()
	data.level = 99
	_check(is_equal_approx(data.get_income(), 22.0), "Level ueber Tabellenende -> letzter Eintrag")
	data.level = 0
	_check(is_equal_approx(data.get_income(), 10.0), "Level unter 1 -> erster Eintrag")


## `get_next_upgrade_cost()` ist der `upgrade_cost` der jeweils nächsten Zeile;
## `can_upgrade()` endet an der Tabellenlänge.
func _test_levels_upgrade_cost() -> void:
	var data := _make_table_data()
	data.level = 1
	_check(is_equal_approx(data.get_next_upgrade_cost(), 150.0), "Upgrade 1->2 = levels[1].upgrade_cost")
	_check(data.can_upgrade(), "Level 1 von 3 -> ausbaubar")
	data.level = 2
	_check(is_equal_approx(data.get_next_upgrade_cost(), 240.0), "Upgrade 2->3 = levels[2].upgrade_cost")
	data.level = 3
	_check(not data.can_upgrade(), "auf Tabellen-Maximum -> nicht ausbaubar")


## Der Kapazitäts-Mehrbedarf des nächsten Levels kommt ebenfalls aus der Tabelle.
func _test_levels_capacity_delta() -> void:
	var data := _make_table_data()
	data.level = 1
	_check(data.capacity_cost_delta_for_next_level() == 2, "3 -> 5 aus der Tabelle, Delta 2")


## Versorgung je Stufe (`state_capacity_supply`) und Versorgungsbau-Erkennung.
func _test_levels_supply() -> void:
	var data := _make_table_data()
	_check(not data.is_supply_building(), "ohne supply -> kein Versorgungsbau")
	data.levels[0].state_capacity_supply = 100
	data.levels[1].state_capacity_supply = 250
	data.levels[2].state_capacity_supply = 500
	_check(data.is_supply_building(), "supply > 0 -> Versorgungsbau")
	data.level = 2
	_check(data.get_state_capacity_supply() == 250, "Versorgung aus der Tabelle (Level 2)")


## Ohne Tabelle rechnet weiterhin die HT-E16-Wachstumsformel (Rückwärtskompatibilität).
func _test_formula_fallback_on_empty_table() -> void:
	var data := _make_data()
	data.income = 30.0
	data.upgrade_cost = 100.0
	data.level = 2
	_check(data.levels.is_empty(), "keine Tabelle gesetzt")
	_check(is_equal_approx(data.get_income(), 45.0), "Fallback-Formel: Einkommen Level 2 (+50 %)")
	_check(is_equal_approx(data.get_next_upgrade_cost(), 160.0), "Fallback-Formel: Upgrade-Preis Level 2")


## `Building.upgrade()` erhöht das Level und meldet die neue Stufe per Signal.
func _test_building_upgrade() -> void:
	var data := _make_data()
	data.upgrade_cost = 100.0
	data.max_level = 3
	var building := Building.new()
	building.data = data

	var reported: Array = []
	building.upgraded.connect(func(level: int) -> void: reported.append(level))

	building.upgrade()
	_check(building.data.level == 2, "Level nach einem Ausbau -> 2")
	_check(reported.size() == 1 and reported[0] == 2, "upgraded-Signal meldet Level 2")

	building.free()
