extends SceneTree
## Selbsttest der Gebäude-Upgrades (HT-E16): Level-Kurve, Upgrade-Kosten,
## skalierte Kennwert-Getter und die reine Zustandsänderung in `Building.upgrade()`.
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
	_test_level_visual_scale()
	_test_building_upgrade()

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


## Der sichtbare Skalierungsfaktor startet bei 1.0 und wächst je Stufe.
func _test_level_visual_scale() -> void:
	var data := _make_data()
	data.level_visual_scale_step = 0.1
	data.level = 1
	_check(is_equal_approx(data.level_visual_scale(), 1.0), "Level 1 -> 1.0")
	data.level = 3
	_check(is_equal_approx(data.level_visual_scale(), 1.2), "Level 3 -> 1.2")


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
