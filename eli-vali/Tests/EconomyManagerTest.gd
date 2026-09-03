extends SceneTree
## Selbsttest der reinen Wirtschafts-Helfer (EconomyLedger, HT-E6).
##
## Ausführen:
##   Godot --headless --script res://Tests/EconomyManagerTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden die seiteneffektfreien statischen Funktionen. Die
## signal-/Timer-gebundene Verdrahtung (Neuberechnung bei Bau/Abriss,
## Einnahmen-Tick) hängt an den Autoloads und wird im laufenden Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_sum_income()
	_test_sum_income_ignores_invalid()
	_test_tick_earnings()
	_test_tax_income()
	_test_next_tax_rate()

	if _failures == 0:
		print("EconomyManagerTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("EconomyManagerTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _make_building(income: float) -> Building:
	var data := BuildingData.new()
	data.income = income
	var building := Building.new()
	building.data = data
	return building


## Die Einkommenssumme addiert die income-Werte aller Gebäude.
func _test_sum_income() -> void:
	var buildings: Array = [_make_building(12.0), _make_building(30.0), _make_building(0.0)]
	_check(is_equal_approx(EconomyLedger.sum_income(buildings), 42.0), "Summe 12 + 30 + 0 = 42")
	for building in buildings:
		building.free()

	_check(is_equal_approx(EconomyLedger.sum_income([]), 0.0), "leere Liste -> 0")


## Knoten ohne BuildingData und Nicht-Gebäude zählen als 0.
func _test_sum_income_ignores_invalid() -> void:
	var buildings: Array = [Node.new(), Building.new(), _make_building(5.0)]
	_check(is_equal_approx(EconomyLedger.sum_income(buildings), 5.0), "nur gueltiges Gebaeude zaehlt")
	for node in buildings:
		node.free()


## Der Tick schreibt die Minutenrate anteilig zum Intervall gut und ist damit
## unabhängig von der Framerate.
func _test_tick_earnings() -> void:
	_check(is_equal_approx(EconomyLedger.tick_earnings(60.0, 1.0), 1.0), "60/min in 1 s -> 1")
	_check(is_equal_approx(EconomyLedger.tick_earnings(120.0, 0.5), 1.0), "120/min in 0,5 s -> 1")
	_check(is_equal_approx(EconomyLedger.tick_earnings(0.0, 1.0), 0.0), "0/min -> 0")


## Steuereinnahmen = population * tax_rate, skalieren mit beiden Größen (HT-E8).
func _test_tax_income() -> void:
	_check(is_equal_approx(EconomyLedger.tax_income(100, 0.10), 10.0), "100 Einw. * 10 % -> 10")
	_check(is_equal_approx(EconomyLedger.tax_income(80, 0.25), 20.0), "80 Einw. * 25 % -> 20")
	_check(is_equal_approx(EconomyLedger.tax_income(0, 0.25), 0.0), "0 Einw. -> 0")
	_check(is_equal_approx(EconomyLedger.tax_income(50, 0.0), 0.0), "Steuersatz 0 -> 0")


## Der Steuersatz springt stufenweise durch TAX_RATE_STEPS und bleibt an den
## Enden stehen; krumme Ausgangswerte docken an der nächstgelegenen Stufe an.
func _test_next_tax_rate() -> void:
	var steps: Array = [0.05, 0.10, 0.15, 0.20, 0.25]
	_check(is_equal_approx(EconomyLedger.next_tax_rate(0.10, steps, 1), 0.15), "10 % + eine Stufe -> 15 %")
	_check(is_equal_approx(EconomyLedger.next_tax_rate(0.10, steps, -1), 0.05), "10 % - eine Stufe -> 5 %")
	_check(is_equal_approx(EconomyLedger.next_tax_rate(0.25, steps, 1), 0.25), "am oberen Ende bleibt 25 %")
	_check(is_equal_approx(EconomyLedger.next_tax_rate(0.05, steps, -1), 0.05), "am unteren Ende bleibt 5 %")
	_check(
		is_equal_approx(EconomyLedger.next_tax_rate(0.12, steps, 1), 0.15),
		"krummer Wert 12 % + eine Stufe -> 15 %"
	)
	_check(is_equal_approx(EconomyLedger.next_tax_rate(0.10, [], 1), 0.10), "leere Stufenliste -> unverändert")
