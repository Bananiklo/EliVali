extends SceneTree
## Selbsttest der reinen Bevölkerungs-Helfer (PopulationRegister, HT-E7).
##
## Ausführen:
##   Godot --headless --script res://Tests/PopulationManagerTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden die seiteneffektfreien statischen Funktionen. Die
## signal-/Timer-gebundene Verdrahtung (Neuberechnung bei Bau/Abriss,
## Zuzugs-Tick, Kapazitäts-Clamp) hängt an den Autoloads und wird im laufenden
## Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_sum_population_capacity()
	_test_sum_population_capacity_ignores_invalid()
	_test_grow_toward()
	_test_grow_toward_stops_at_capacity()
	_test_tax_growth_factor()

	if _failures == 0:
		print("PopulationManagerTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("PopulationManagerTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _make_building(population_capacity: int) -> Building:
	var data := BuildingData.new()
	data.population_capacity = population_capacity
	var building := Building.new()
	building.data = data
	return building


## Die Kapazitätssumme addiert die population_capacity-Werte aller Gebäude.
func _test_sum_population_capacity() -> void:
	var buildings: Array = [_make_building(8), _make_building(8), _make_building(0)]
	_check(PopulationRegister.sum_population_capacity(buildings) == 16, "Summe 8 + 8 + 0 = 16")
	for building in buildings:
		building.free()

	_check(PopulationRegister.sum_population_capacity([]) == 0, "leere Liste -> 0")


## Knoten ohne BuildingData und Nicht-Gebäude zählen als 0.
func _test_sum_population_capacity_ignores_invalid() -> void:
	var buildings: Array = [Node.new(), Building.new(), _make_building(5)]
	_check(
		PopulationRegister.sum_population_capacity(buildings) == 5,
		"nur gueltiges Gebaeude zaehlt"
	)
	for node in buildings:
		node.free()


## Der Zuzug wächst anteilig zum Intervall und ist damit framerate-unabhängig.
func _test_grow_toward() -> void:
	_check(
		is_equal_approx(PopulationRegister.grow_toward(0.0, 8.0, 60.0, 1.0), 1.0),
		"60/min in 1 s -> +1"
	)
	_check(
		is_equal_approx(PopulationRegister.grow_toward(0.0, 8.0, 120.0, 0.5), 1.0),
		"120/min in 0,5 s -> +1"
	)
	_check(
		is_equal_approx(PopulationRegister.grow_toward(0.0, 8.0, 0.0, 1.0), 0.0),
		"Rate 0 -> kein Zuzug"
	)


## Das Wachstum stoppt exakt an der Kapazitätsgrenze und ohne Wohnraum bei 0.
func _test_grow_toward_stops_at_capacity() -> void:
	_check(
		is_equal_approx(PopulationRegister.grow_toward(7.5, 8.0, 60.0, 1.0), 8.0),
		"Schritt wird auf die Kapazitaet geclampt (nicht 8,5)"
	)
	_check(
		is_equal_approx(PopulationRegister.grow_toward(8.0, 8.0, 60.0, 1.0), 8.0),
		"an der Grenze kein weiteres Wachstum"
	)
	_check(
		is_equal_approx(PopulationRegister.grow_toward(0.0, 0.0, 60.0, 1.0), 0.0),
		"ohne Wohnraum kein Zuzug"
	)


## Der Steuersatz moduliert die Zuzugsrate: hohe Steuer bremst, niedrige
## beschleunigt, beim Referenzsatz ist der Faktor 1.0 (HT-E8).
func _test_tax_growth_factor() -> void:
	_check(
		is_equal_approx(PopulationRegister.tax_growth_factor(PopulationRegister.TAX_GROWTH_REFERENCE_RATE), 1.0),
		"Referenzsatz -> Faktor 1.0"
	)
	_check(PopulationRegister.tax_growth_factor(0.05) > 1.0, "5 % -> Faktor > 1 (schnellerer Zuzug)")
	_check(PopulationRegister.tax_growth_factor(0.25) < 1.0, "25 % -> Faktor < 1 (langsamerer Zuzug)")
	_check(
		PopulationRegister.tax_growth_factor(0.05) > PopulationRegister.tax_growth_factor(0.25),
		"5 % waechst spuerbar schneller als 25 %"
	)
	_check(
		PopulationRegister.tax_growth_factor(1.0) >= PopulationRegister.TAX_GROWTH_FACTOR_MIN,
		"extremer Steuersatz -> Faktor nach unten geklemmt"
	)
	_check(
		PopulationRegister.tax_growth_factor(0.0) <= PopulationRegister.TAX_GROWTH_FACTOR_MAX,
		"Steuersatz 0 -> Faktor nach oben geklemmt"
	)
