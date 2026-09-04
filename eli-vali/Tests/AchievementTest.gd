extends SceneTree
## Selbsttest der Erfolge (Epic HT-E37 / HT-144 + HT-145).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/AchievementTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. der reine Evaluator (`measure`, `is_met`, `progress_ratio`, `reward_text`)
##     gegen selbst gebaute `AchievementData` – ohne Katalog und Autoloads.
##  2. der geladene `.tres`-Pool über einen eigenen `AchievementLedger`: dass
##     alle Erfolge da sind, plausible Bedingungen/Belohnungen tragen und dass
##     Freischalten, der Doppel-Auslöse-Schutz und der Meta-Save funktionieren.
##
## Die signal-gebundene Verdrahtung (Prüfung bei jeder Änderung, Belohnung über
## die Fach-Manager) hängt an den Autoloads und wird in `GameUiTest` bzw. im
## laufenden Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_measure()
	_test_is_met()
	_test_progress_ratio()
	_test_reward_text()

	var ledger := AchievementLedger.new()
	ledger.reload()

	_test_pool_loaded(ledger)
	_test_unlock_is_idempotent(ledger)
	_test_meta_save_roundtrip(ledger)

	ledger.free()

	if _failures == 0:
		print("AchievementTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("AchievementTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Erfolg von Hand – ohne `.tres`, damit die Prüfung nicht am Balancing hängt.
func _make(
	condition: StringName,
	threshold: float,
	target: StringName = &"",
	reward_type: StringName = &"",
	reward_value: float = 0.0
) -> AchievementData:
	var data := AchievementData.new()
	data.id = &"test"
	data.condition = condition
	data.threshold = threshold
	data.target = target
	data.reward_type = reward_type
	data.reward_value = reward_value
	return data


## Ein Zustand, wie ihn `collect_stats()` liefert.
func _stats(
	population: float, money: float, knowledge: float, state_level: float,
	buildings: float, counts: Dictionary = {}
) -> Dictionary:
	return {
		AchievementLedger.CONDITION_POPULATION: population,
		AchievementLedger.CONDITION_MONEY: money,
		AchievementLedger.CONDITION_KNOWLEDGE: knowledge,
		AchievementLedger.CONDITION_STATE_LEVEL: state_level,
		AchievementLedger.CONDITION_BUILDINGS: buildings,
		AchievementLedger.STAT_BUILDING_COUNTS: counts,
	}


# --- Teil 1: reiner Evaluator ------------------------------------------------

## `measure` liest je Bedingung den richtigen Wert; eine unbekannte misst 0.
func _test_measure() -> void:
	var stats := _stats(42.0, 1500.0, 80.0, 3.0, 7.0, {&"school": 2, &"house": 4})

	_check(
		is_equal_approx(
			AchievementLedger.measure(_make(AchievementLedger.CONDITION_POPULATION, 0.0), stats), 42.0
		),
		"Bedingung 'population' misst die Bevoelkerung"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure(_make(AchievementLedger.CONDITION_MONEY, 0.0), stats), 1500.0
		),
		"Bedingung 'money' misst das Geld"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure(_make(AchievementLedger.CONDITION_KNOWLEDGE, 0.0), stats), 80.0
		),
		"Bedingung 'knowledge' misst das Wissen"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure(_make(AchievementLedger.CONDITION_STATE_LEVEL, 0.0), stats), 3.0
		),
		"Bedingung 'state_level' misst das Staatslevel"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure(_make(AchievementLedger.CONDITION_BUILDINGS, 0.0), stats), 7.0
		),
		"Bedingung 'buildings' misst die Gebaeudezahl"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure(
				_make(AchievementLedger.CONDITION_BUILDING_TYPE, 0.0, &"school"), stats
			),
			2.0
		),
		"Bedingung 'building_type' misst die Gebaeude eines Typs"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure(
				_make(AchievementLedger.CONDITION_BUILDING_TYPE, 0.0, &"factory"), stats
			),
			0.0
		),
		"ein nicht gebauter Typ misst 0"
	)
	_check(
		is_equal_approx(AchievementLedger.measure(_make(&"gibt_es_nicht", 0.0), stats), 0.0),
		"unbekannte Bedingung misst 0 (statt zu krachen)"
	)


## Die Schwelle gilt als erreicht, sobald der Wert sie trifft.
func _test_is_met() -> void:
	var stats := _stats(25.0, 0.0, 0.0, 1.0, 0.0)
	var achievement := _make(AchievementLedger.CONDITION_POPULATION, 25.0)

	_check(AchievementLedger.is_met(achievement, stats), "exakt an der Schwelle -> erfuellt")
	_check(
		AchievementLedger.is_met(achievement, _stats(26.0, 0.0, 0.0, 1.0, 0.0)),
		"ueber der Schwelle -> erfuellt"
	)
	_check(
		not AchievementLedger.is_met(achievement, _stats(24.0, 0.0, 0.0, 1.0, 0.0)),
		"knapp darunter -> nicht erfuellt"
	)
	_check(
		AchievementLedger.is_met(_make(AchievementLedger.CONDITION_POPULATION, 0.0), stats),
		"Schwelle 0 -> sofort erfuellt (Willkommens-Erfolg ohne Sonderfall)"
	)


## Der Fortschritt ist ein geklemmter Anteil; Schwelle 0 gilt als voll.
func _test_progress_ratio() -> void:
	var achievement := _make(AchievementLedger.CONDITION_POPULATION, 100.0)

	_check(
		is_equal_approx(
			AchievementLedger.progress_ratio(achievement, _stats(0.0, 0.0, 0.0, 1.0, 0.0)), 0.0
		),
		"noch nichts -> 0"
	)
	_check(
		is_equal_approx(
			AchievementLedger.progress_ratio(achievement, _stats(25.0, 0.0, 0.0, 1.0, 0.0)), 0.25
		),
		"ein Viertel -> 0.25"
	)
	_check(
		is_equal_approx(
			AchievementLedger.progress_ratio(achievement, _stats(500.0, 0.0, 0.0, 1.0, 0.0)), 1.0
		),
		"weit darueber -> nach oben auf 1 geklemmt"
	)
	_check(
		is_equal_approx(
			AchievementLedger.progress_ratio(
				_make(AchievementLedger.CONDITION_POPULATION, 0.0),
				_stats(0.0, 0.0, 0.0, 1.0, 0.0)
			),
			1.0
		),
		"Schwelle 0 -> voll (keine Division durch null)"
	)


## Die Belohnung wird lesbar; ohne Belohnung bleibt der Text leer.
func _test_reward_text() -> void:
	_check(
		AchievementLedger.reward_text(
			_make(AchievementLedger.CONDITION_POPULATION, 1.0, &"", AchievementLedger.REWARD_KNOWLEDGE, 50.0)
		) == "+50 Wissen",
		"Wissens-Belohnung als Text"
	)
	_check(
		AchievementLedger.reward_text(
			_make(AchievementLedger.CONDITION_POPULATION, 1.0, &"", AchievementLedger.REWARD_MONEY, 1000.0)
		) == "+1000 Geld",
		"Geld-Belohnung als Text"
	)
	_check(
		AchievementLedger.reward_text(_make(AchievementLedger.CONDITION_POPULATION, 1.0)).is_empty(),
		"ohne Belohnung ein leerer Text"
	)
	_check(
		AchievementLedger.reward_text(
			_make(AchievementLedger.CONDITION_POPULATION, 1.0, &"", &"verfassungspunkte", 5.0)
		).is_empty(),
		"unbekannte Belohnungsart -> leerer Text (kein Absturz)"
	)


# --- Teil 2: geladener Pool -------------------------------------------------

## Alle `.tres` werden geladen, sind per id erreichbar und tragen plausible
## Bedingungen und Belohnungen.
func _test_pool_loaded(ledger: AchievementLedger) -> void:
	var expected := [
		&"first_residents", &"growing_state", &"full_treasury", &"scholars",
		&"school_network", &"recognized", &"dense_city",
	]

	_check(
		ledger.count() == expected.size(),
		"genau %d Erfolge geladen (ist %d)" % [expected.size(), ledger.count()]
	)
	for id in expected:
		_check(ledger.has(id), "Erfolg '%s' vorhanden" % id)
	_check(ledger.get_data(&"gibt_es_nicht") == null, "unbekannte id -> null")

	for data in ledger.get_all():
		_check(
			AchievementLedger.CONDITIONS.has(data.condition),
			"Erfolg '%s' nutzt eine bekannte Bedingung (ist '%s')" % [data.id, data.condition]
		)
		_check(data.threshold > 0.0, "Erfolg '%s' hat eine echte Schwelle" % data.id)
		_check(not data.display_name.is_empty(), "Erfolg '%s' hat einen Anzeigenamen" % data.id)
		_check(not data.description.is_empty(), "Erfolg '%s' hat eine Beschreibung" % data.id)

	# Reihenfolge: aufsteigend nach sort_order.
	var previous: int = -1
	for data in ledger.get_all():
		_check(data.sort_order >= previous, "Erfolge sind nach sort_order sortiert")
		previous = data.sort_order

	# Die Meilenstein-Kette Bevoelkerung steigt in der Schwelle.
	_check(
		ledger.get_data(&"first_residents").threshold < ledger.get_data(&"growing_state").threshold,
		"der zweite Bevoelkerungs-Meilenstein liegt hoeher als der erste"
	)
	# Genau ein versteckter Erfolg im Pool – die Ausnahme, nicht die Regel.
	var hidden: int = 0
	for data in ledger.get_all():
		if data.hidden:
			hidden += 1
	_check(hidden == 1, "genau ein versteckter Erfolg (ist %d)" % hidden)
	_check(ledger.get_data(&"dense_city").hidden, "'dense_city' ist der versteckte")


## `unlock()` schaltet einmal frei und tut beim zweiten Aufruf nichts – der
## Doppel-Auslöse-Schutz sitzt im Manager, nicht bei den Aufrufern.
func _test_unlock_is_idempotent(ledger: AchievementLedger) -> void:
	_check(not ledger.is_unlocked(&"first_residents"), "frischer Ledger hat nichts freigeschaltet")
	_check(ledger.unlocked_count() == 0, "und zaehlt entsprechend 0")

	var unlocked_ids: Array[StringName] = []
	ledger.achievement_unlocked.connect(func(id: StringName) -> void: unlocked_ids.append(id))

	_check(ledger.unlock(&"first_residents"), "erster unlock() meldet Erfolg")
	_check(ledger.is_unlocked(&"first_residents"), "der Erfolg ist freigeschaltet")
	_check(ledger.unlocked_count() == 1, "unlocked_count zaehlt 1")

	_check(not ledger.unlock(&"first_residents"), "zweiter unlock() derselben id tut nichts")
	_check(ledger.unlocked_count() == 1, "und aendert die Zaehlung nicht")
	_check(unlocked_ids.size() == 1, "das Signal kam genau einmal (ist %d)" % unlocked_ids.size())

	_check(not ledger.unlock(&"gibt_es_nicht"), "unbekannte id laesst sich nicht freischalten")

	# Ein freigeschalteter Erfolg steht auf 1.0, auch ohne dass der Wert steht.
	_check(
		is_equal_approx(ledger.progress_of(&"first_residents"), 1.0),
		"freigeschaltet -> Fortschritt 1.0, egal wie der Wert gerade steht"
	)
	_check(
		is_equal_approx(ledger.progress_of(&"gibt_es_nicht"), 0.0),
		"unbekannte id -> Fortschritt 0"
	)


## Der Meta-Save hält die Freischaltungen und bucht beim Laden **keine**
## Belohnung erneut (`restore_state` feuert keine Signale).
func _test_meta_save_roundtrip(ledger: AchievementLedger) -> void:
	ledger.unlock(&"scholars")
	var captured := ledger.capture_state()

	_check(captured.size() == 2, "zwei Freischaltungen im Meta-Save (ist %d)" % captured.size())
	_check(captured.has("first_residents"), "'first_residents' steckt im Meta-Save")
	_check(captured.has("scholars"), "'scholars' steckt im Meta-Save")
	for entry in captured:
		_check(entry is String, "Meta-Save haelt JSON-taugliche Strings")

	var signals: int = 0
	ledger.achievement_unlocked.connect(func(_id: StringName) -> void: signals += 1)

	ledger.restore_state(captured)
	_check(ledger.unlocked_count() == 2, "nach dem Laden wieder zwei Freischaltungen")
	_check(ledger.is_unlocked(&"scholars"), "'scholars' ist wiederhergestellt")
	_check(signals == 0, "das Laden feuert kein Freischalt-Signal (kein Toast, keine Belohnung)")

	ledger.restore_state([])
	_check(ledger.unlocked_count() == 0, "eine leere Liste setzt alles zurueck")

	ledger.restore_state(["first_residents", "gibt_es_nicht"])
	_check(ledger.unlocked_count() == 1, "unbekannte ids im Spielstand werden ignoriert")
