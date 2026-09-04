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
	_test_workforce_from_population()
	_test_grow_toward()
	_test_grow_toward_stops_at_capacity()
	_test_tax_growth_factor()
	_test_sum_building_happiness()
	_test_tax_happiness_malus()
	_test_housing_shortage_malus()
	_test_compute_happiness()
	_test_happiness_growth_factor()
	_test_knowledge_growth_factor()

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


func _make_building(population_capacity: int, happiness: float = 0.0) -> Building:
	var data := BuildingData.new()
	data.population_capacity = population_capacity
	data.happiness = happiness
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


## Die Arbeitskräfte sind ein abgerundeter Anteil der Bevölkerung (HT-E10).
func _test_workforce_from_population() -> void:
	_check(
		PopulationRegister.workforce_from_population(100, 0.6) == 60,
		"100 Einw. * 60 % -> 60 Arbeitskraefte"
	)
	_check(
		PopulationRegister.workforce_from_population(7, 0.6) == 4,
		"krummer Wert wird abgerundet (7 * 0,6 = 4,2 -> 4)"
	)
	_check(
		PopulationRegister.workforce_from_population(0, 0.6) == 0,
		"keine Bevoelkerung -> keine Arbeitskraefte"
	)
	_check(
		PopulationRegister.workforce_from_population(100, 0.0) == 0,
		"Anteil 0 -> keine Arbeitskraefte"
	)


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


## Die Gebäude-Happiness summiert positive wie negative Beiträge (HT-E9).
func _test_sum_building_happiness() -> void:
	var buildings: Array = [_make_building(0, 10.0), _make_building(0, 5.0), _make_building(0, -4.0)]
	_check(
		is_equal_approx(PopulationRegister.sum_building_happiness(buildings), 11.0),
		"Summe 10 + 5 - 4 = 11 (Fabrik-Malus zählt mit)"
	)
	for building in buildings:
		building.free()

	_check(is_equal_approx(PopulationRegister.sum_building_happiness([]), 0.0), "leere Liste -> 0")

	var mixed: Array = [Node.new(), Building.new(), _make_building(0, 6.0)]
	_check(
		is_equal_approx(PopulationRegister.sum_building_happiness(mixed), 6.0),
		"nur gueltiges Gebaeude zaehlt"
	)
	for node in mixed:
		node.free()


## Der Steuer-Malus greift erst oberhalb des Referenzsatzes und skaliert linear.
func _test_tax_happiness_malus() -> void:
	_check(
		is_equal_approx(PopulationRegister.tax_happiness_malus(PopulationRegister.TAX_HAPPINESS_REFERENCE_RATE), 0.0),
		"Referenzsatz -> kein Malus"
	)
	_check(
		is_equal_approx(PopulationRegister.tax_happiness_malus(0.05), 0.0),
		"unter dem Referenzsatz -> kein Malus (kein Bonus)"
	)
	_check(
		is_equal_approx(PopulationRegister.tax_happiness_malus(0.25), 12.0),
		"25 % -> 0,15 * 80 = 12 Punkte Abzug"
	)
	_check(
		PopulationRegister.tax_happiness_malus(0.20) > PopulationRegister.tax_happiness_malus(0.15),
		"hoehere Steuer -> groesserer Malus"
	)


## Der Wohnraummangel-Malus greift ab der Schwellenauslastung und ist bei voller
## Auslastung maximal; ohne Wohnraum gibt es keinen Malus.
func _test_housing_shortage_malus() -> void:
	_check(
		is_equal_approx(PopulationRegister.housing_shortage_malus(0, 0), 0.0),
		"ohne Wohnraum kein Malus"
	)
	_check(
		is_equal_approx(PopulationRegister.housing_shortage_malus(4, 8), 0.0),
		"50 % Auslastung -> unter der Schwelle -> kein Malus"
	)
	_check(
		is_equal_approx(
			PopulationRegister.housing_shortage_malus(8, 8),
			PopulationRegister.HOUSING_SHORTAGE_MAX_MALUS
		),
		"volle Auslastung -> maximaler Malus"
	)
	_check(
		PopulationRegister.housing_shortage_malus(15, 16) > 0.0
		and PopulationRegister.housing_shortage_malus(15, 16) < PopulationRegister.HOUSING_SHORTAGE_MAX_MALUS,
		"knapp unter voll -> Malus zwischen 0 und Maximum"
	)


## Die Happiness ist Sockel + Gebäude + Synergie - Steuer-Malus - Wohnraummangel,
## geklemmt 0-100 (Synergie-Beitrag: HT-E14/#65).
func _test_compute_happiness() -> void:
	_check(
		is_equal_approx(PopulationRegister.compute_happiness(70.0, 15.0, 0.0, 0.0, 0.0), 85.0),
		"70 + 15 = 85"
	)
	_check(
		is_equal_approx(PopulationRegister.compute_happiness(70.0, 0.0, 0.0, 12.0, 15.0), 43.0),
		"70 - 12 - 15 = 43"
	)
	_check(
		is_equal_approx(PopulationRegister.compute_happiness(70.0, 6.0, 9.0, 0.0, 0.0), 85.0),
		"Synergie zaehlt mit: 70 + 6 + 9 = 85"
	)
	_check(
		is_equal_approx(PopulationRegister.compute_happiness(70.0, 1.0, -5.0, 0.0, 0.0), 66.0),
		"negative Synergie (Fabrik neben Wohnen): 70 + 1 - 5 = 66"
	)
	_check(
		is_equal_approx(PopulationRegister.compute_happiness(70.0, 100.0, 0.0, 0.0, 0.0), 100.0),
		"nach oben auf 100 geklemmt"
	)
	_check(
		is_equal_approx(PopulationRegister.compute_happiness(70.0, -50.0, 0.0, 30.0, 30.0), 0.0),
		"nach unten auf 0 geklemmt"
	)


## Der Zufriedenheits-Faktor auf den Zuzug: Stagnation unten, Faktor 1.0 beim
## Referenzwert, Bonus darüber.
func _test_happiness_growth_factor() -> void:
	_check(
		is_equal_approx(PopulationRegister.happiness_growth_factor(PopulationRegister.HAPPINESS_STAGNATION_THRESHOLD), 0.0),
		"an der Stagnationsschwelle -> Faktor 0"
	)
	_check(
		is_equal_approx(PopulationRegister.happiness_growth_factor(10.0), 0.0),
		"sehr niedrige Happiness -> Bevoelkerung stagniert"
	)
	_check(
		is_equal_approx(PopulationRegister.happiness_growth_factor(PopulationRegister.HAPPINESS_GROWTH_REFERENCE), 1.0),
		"Referenzwert -> Faktor 1.0"
	)
	_check(
		is_equal_approx(
			PopulationRegister.happiness_growth_factor(GameState.MAX_HAPPINESS),
			PopulationRegister.HAPPINESS_GROWTH_FACTOR_MAX
		),
		"maximale Happiness -> maximaler Faktor"
	)
	_check(
		PopulationRegister.happiness_growth_factor(30.0) < PopulationRegister.happiness_growth_factor(50.0)
		and PopulationRegister.happiness_growth_factor(50.0) < PopulationRegister.happiness_growth_factor(90.0),
		"Faktor steigt monoton mit der Happiness"
	)


## Der Wissens-Faktor auf den Zuzug (HT-89): neutral ohne Wissen, halber Bonus am
## Halbwertspunkt, monoton steigend und nach oben gesättigt.
func _test_knowledge_growth_factor() -> void:
	_check(
		is_equal_approx(PopulationRegister.knowledge_growth_factor(0.0), 1.0),
		"kein Wissen -> Faktor 1.0 (neutral)"
	)
	_check(
		is_equal_approx(PopulationRegister.knowledge_growth_factor(-50.0), 1.0),
		"negatives Wissen -> Faktor 1.0 (Wissen bremst nie)"
	)

	var half_bonus: float = 1.0 + (PopulationRegister.KNOWLEDGE_GROWTH_FACTOR_MAX - 1.0) * 0.5
	_check(
		is_equal_approx(
			PopulationRegister.knowledge_growth_factor(PopulationRegister.KNOWLEDGE_GROWTH_HALF_POINT),
			half_bonus
		),
		"am Halbwertspunkt -> exakt der halbe Bonus"
	)

	_check(
		PopulationRegister.knowledge_growth_factor(50.0) > 1.0,
		"etwas Wissen -> Faktor ueber 1 (schnellerer Zuzug)"
	)
	_check(
		PopulationRegister.knowledge_growth_factor(50.0)
		< PopulationRegister.knowledge_growth_factor(500.0),
		"Faktor steigt monoton mit dem Wissen"
	)
	_check(
		PopulationRegister.knowledge_growth_factor(1_000_000.0)
		< PopulationRegister.KNOWLEDGE_GROWTH_FACTOR_MAX,
		"sehr viel Wissen -> Faktor bleibt unter der Obergrenze (saettigt)"
	)
