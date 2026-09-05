extends SceneTree
## Selbsttest der reinen Wirtschafts-Helfer (EconomyLedger, HT-E6/E8/E10).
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
	_test_sum_jobs()
	_test_job_coverage_ratio()
	_test_productivity_factor()
	_test_synergy_income_factor()
	_test_building_income()
	_test_effective_income()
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


func _make_building(income: float, jobs: int = 0) -> Building:
	var data := BuildingData.new()
	data.income = income
	data.jobs = jobs
	var building := Building.new()
	building.data = data
	return building


## Die Jobsumme addiert die jobs-Werte aller Gebäude (HT-E10).
func _test_sum_jobs() -> void:
	var buildings: Array = [_make_building(0.0, 6), _make_building(0.0, 14), _make_building(0.0, 0)]
	_check(EconomyLedger.sum_jobs(buildings) == 20, "Summe 6 + 14 + 0 = 20")
	for building in buildings:
		building.free()

	_check(EconomyLedger.sum_jobs([]) == 0, "leere Liste -> 0")

	var mixed: Array = [Node.new(), Building.new(), _make_building(0.0, 5)]
	_check(EconomyLedger.sum_jobs(mixed) == 5, "nur gueltiges Gebaeude zaehlt")
	for node in mixed:
		node.free()


## Der Deckungsgrad ist workforce/jobs, geklemmt auf 0..1; ohne Jobs voll (HT-E10).
func _test_job_coverage_ratio() -> void:
	_check(is_equal_approx(EconomyLedger.job_coverage_ratio(0, 0), 1.0), "keine Jobs -> voll gedeckt")
	_check(is_equal_approx(EconomyLedger.job_coverage_ratio(10, 20), 0.5), "10 von 20 Jobs -> 50 %")
	_check(is_equal_approx(EconomyLedger.job_coverage_ratio(30, 20), 1.0), "Ueberschuss -> auf 100 % geklemmt")
	_check(is_equal_approx(EconomyLedger.job_coverage_ratio(0, 20), 0.0), "keine Arbeitskraefte -> 0 %")


## Die Produktivitätskurve geht von UNSTAFFED_PRODUCTIVITY (0) bis 1.0 (voll) und
## steigt monoton (HT-E10).
func _test_productivity_factor() -> void:
	_check(
		is_equal_approx(EconomyLedger.productivity_factor(1.0), 1.0),
		"voll besetzt -> Faktor 1.0"
	)
	_check(
		is_equal_approx(EconomyLedger.productivity_factor(0.0), EconomyLedger.UNSTAFFED_PRODUCTIVITY),
		"unbesetzt -> Sockel-Faktor"
	)
	_check(
		EconomyLedger.productivity_factor(0.3) < EconomyLedger.productivity_factor(0.7)
		and EconomyLedger.productivity_factor(0.7) < EconomyLedger.productivity_factor(1.0),
		"Faktor steigt monoton mit dem Deckungsgrad"
	)


## Der Nachbarschafts-Synergie-Faktor aufs Einkommen (HT-91): Prozentpunkte mit
## Vorzeichen, neutral bei 0, an beiden Enden geklemmt.
func _test_synergy_income_factor() -> void:
	_check(
		is_equal_approx(EconomyLedger.synergy_income_factor(0.0), 1.0),
		"keine Synergie -> Faktor 1.0 (neutral)"
	)
	_check(
		is_equal_approx(EconomyLedger.synergy_income_factor(25.0), 1.25),
		"+25 Prozentpunkte -> Faktor 1,25"
	)
	_check(
		is_equal_approx(EconomyLedger.synergy_income_factor(-40.0), 0.6),
		"-40 Prozentpunkte -> Faktor 0,6"
	)
	_check(
		is_equal_approx(
			EconomyLedger.synergy_income_factor(-10_000.0), EconomyLedger.SYNERGY_INCOME_FACTOR_MIN
		),
		"extremer Malus -> nach unten geklemmt"
	)
	_check(
		is_equal_approx(
			EconomyLedger.synergy_income_factor(10_000.0), EconomyLedger.SYNERGY_INCOME_FACTOR_MAX
		),
		"extremer Bonus -> nach oben geklemmt"
	)


## Ein Gebäude mit Jobs wird um die Produktivität skaliert, ein passives (keine
## Jobs) bleibt unverändert (HT-E10).
func _test_building_income() -> void:
	var with_jobs := _make_building(30.0, 14)
	var passive := _make_building(20.0, 0)
	_check(
		is_equal_approx(
			EconomyLedger.building_income(with_jobs.data, 0.5),
			30.0 * EconomyLedger.productivity_factor(0.5)
		),
		"Betrieb mit Jobs wird bei 50 % Deckung anteilig skaliert"
	)
	_check(
		is_equal_approx(EconomyLedger.building_income(with_jobs.data, 1.0), 30.0),
		"Betrieb mit Jobs bei voller Deckung -> volles Einkommen"
	)
	_check(
		is_equal_approx(EconomyLedger.building_income(passive.data, 0.0), 20.0),
		"passives Gebaeude ohne Jobs bleibt unskaliert"
	)
	with_jobs.free()
	passive.free()


## Die effektive Einkommenssumme skaliert Betriebe mit Jobs um den Deckungsgrad;
## bei voller Deckung entspricht sie der rohen Summe (HT-E10).
func _test_effective_income() -> void:
	var buildings: Array = [_make_building(12.0, 6), _make_building(30.0, 14), _make_building(0.0, 0)]
	_check(
		is_equal_approx(EconomyLedger.effective_income(buildings, 1.0), 42.0),
		"volle Deckung -> 12 + 30 + 0 = 42"
	)
	var half: float = 42.0 * EconomyLedger.productivity_factor(0.5)
	_check(
		is_equal_approx(EconomyLedger.effective_income(buildings, 0.5), half),
		"halbe Deckung -> beide Betriebe anteilig gekuerzt"
	)
	_check(
		EconomyLedger.effective_income(buildings, 0.5) < EconomyLedger.effective_income(buildings, 1.0),
		"Unterbesetzung bringt messbar weniger Einkommen"
	)
	for building in buildings:
		building.free()

	_check(is_equal_approx(EconomyLedger.effective_income([], 1.0), 0.0), "leere Liste -> 0")


## Der Tick schreibt die Minutenrate anteilig zum Intervall gut und ist damit
## unabhängig von der Framerate.
func _test_tick_earnings() -> void:
	_check(is_equal_approx(EconomyLedger.tick_earnings(60.0, 1.0), 1.0), "60/min in 1 s -> 1")
	_check(is_equal_approx(EconomyLedger.tick_earnings(120.0, 0.5), 1.0), "120/min in 0,5 s -> 1")
	_check(is_equal_approx(EconomyLedger.tick_earnings(0.0, 1.0), 0.0), "0/min -> 0")


## Steuereinnahmen = population * tax_rate, skalieren mit beiden Größen (HT-E8).
func _test_tax_income() -> void:
	var out: float = EconomyLedger.CITIZEN_OUTPUT
	_check(
		is_equal_approx(EconomyLedger.tax_income(100, 0.10), 10.0 * out),
		"100 Einw. * 10 %% der Wirtschaftsleistung -> %.0f" % (10.0 * out)
	)
	_check(
		is_equal_approx(EconomyLedger.tax_income(80, 0.25), 20.0 * out),
		"80 Einw. * 25 %% -> %.0f" % (20.0 * out)
	)
	_check(is_equal_approx(EconomyLedger.tax_income(0, 0.25), 0.0), "0 Einw. -> 0")
	_check(is_equal_approx(EconomyLedger.tax_income(50, 0.0), 0.0), "Steuersatz 0 -> 0")

	# Beschäftigung (HT-188): ohne Arbeit kein Einkommen, also auch keine Steuer.
	_check(
		is_equal_approx(EconomyLedger.tax_income(100, 0.10, 0.5), 5.0 * out),
		"halbe Beschaeftigung -> halbe Steuer"
	)
	_check(
		is_equal_approx(EconomyLedger.tax_income(100, 0.10, 0.0), 0.0),
		"ohne Beschaeftigung keine Steuer"
	)

	# Die Beschäftigungsquote ist das Gegenstück zum Job-Deckungsgrad: beide sind
	# genau dann 1.0, wenn Stellen und Arbeitskräfte sich decken.
	_check(
		is_equal_approx(EconomyLedger.employment_ratio(0, 10), 0.0),
		"ohne Arbeitskraefte arbeitet niemand"
	)
	_check(
		is_equal_approx(EconomyLedger.employment_ratio(20, 10), 0.5),
		"halb so viele Stellen wie Arbeitskraefte -> 0.5"
	)
	_check(
		is_equal_approx(EconomyLedger.employment_ratio(10, 40), 1.0),
		"mehr Stellen als Arbeitskraefte -> Vollbeschaeftigung"
	)
	_check(
		is_equal_approx(EconomyLedger.employment_ratio(30, 30), 1.0)
		and is_equal_approx(EconomyLedger.job_coverage_ratio(30, 30), 1.0),
		"bei gleich vielen Stellen und Arbeitskraeften sind beide Kurven auf 1.0"
	)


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
