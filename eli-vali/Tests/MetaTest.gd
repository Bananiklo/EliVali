extends SceneTree
## Selbsttest des Meta-Fortschritts (Epic HT-E31 / HT-121 bis HT-123).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/MetaTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Drei Teile:
##  1. die reine Umrechnung Score -> Verfassungspunkte (`gain_for_score`,
##     `constitution_gain`) und der Streak-Helfer (`streak_after`) – ohne
##     Katalog und Autoloads.
##  2. der geladene `.tres`-Perk-Pool über einen eigenen `MetaLedger`: dass alle
##     Perks da sind, plausible Preise und bekannte Effekte tragen und dass
##     Kaufen, Voraussetzungen und die Effekt-Buchhaltung stimmen.
##  3. der Round-Trip der Ablage (`capture_state` / `restore_state`).
##
## Die Verdrahtung mit den Autoloads (Startboni beim frischen Staat, Reset über
## `SaveManager.new_game()`) prüft `SaveRoundTripTest`.

var _failures: int = 0


func _initialize() -> void:
	_test_gain_table()
	_test_gain_monotone()
	_test_snapshot_score()
	_test_streak_after()

	var ledger := MetaLedger.new()
	ledger.reload()

	_test_pool_loaded(ledger)
	_test_purchase_rules(ledger)
	_test_effect_totals(ledger)
	_test_state_roundtrip(ledger)

	ledger.free()

	if _failures == 0:
		print("MetaTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("MetaTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- Umrechnung (HT-122) ----------------------------------------------------

func _test_gain_table() -> void:
	_check(MetaLedger.gain_for_score(0.0) == 0, "ohne Score gibt es keine Punkte")
	_check(MetaLedger.gain_for_score(-5.0) == 0, "ein negativer Score gibt keine Punkte")
	_check(
		MetaLedger.gain_for_score(19999.0) == 0,
		"knapp unter der ersten Stufe gibt es noch nichts"
	)
	_check(MetaLedger.gain_for_score(20000.0) == 1, "die erste Stufe gibt genau einen Punkt")
	_check(MetaLedger.gain_for_score(120000.0) == 4, "zwischen zwei Stufen gilt die untere")

	# Jenseits der Tabelle: pro `SCORE_PER_EXTRA_POINT` genau ein Punkt mehr.
	var last: Dictionary = MetaLedger.GAIN_TABLE[MetaLedger.GAIN_TABLE.size() - 1]
	var beyond: float = float(last["score"]) + MetaLedger.SCORE_PER_EXTRA_POINT * 3.0
	_check(
		MetaLedger.gain_for_score(beyond) == int(last["points"]) + 3,
		"jenseits der Tabelle wächst der Gewinn linear weiter"
	)


func _test_gain_monotone() -> void:
	# Die Umrechnung darf nie fallen: ein besserer Staat muss mindestens so viel
	# einbringen wie ein schlechterer.
	var previous: int = 0
	var score: float = 0.0
	while score <= 6000000.0:
		var points: int = MetaLedger.gain_for_score(score)
		if points < previous:
			_check(false, "der Gewinn faellt bei Score %.0f (%d < %d)" % [score, points, previous])
			return
		previous = points
		score += 5000.0
	_check(previous > 0, "ein sehr grosser Score bringt Punkte")


func _test_snapshot_score() -> void:
	_check(
		is_equal_approx(MetaLedger.snapshot_score({"overall": 1234.0}), 1234.0),
		"ein Schnappschuss mit Overall-Score wird direkt genommen"
	)
	# Ohne Overall-Score rechnet die Umrechnung ihn aus den Einzelwerten – mit
	# denselben Gewichten wie das Leaderboard (HT-87).
	var expected: float = LeaderboardLedger.overall_score(
		100.0, 5000.0, 200.0, 3.0, LeaderboardLedger.DEFAULT_WEIGHTS
	)
	var measured: float = MetaLedger.snapshot_score({
		"population": 100.0, "money": 5000.0, "knowledge": 200.0, "state_level": 3.0
	})
	_check(is_equal_approx(measured, expected), "ohne Overall-Score gilt die Leaderboard-Formel")
	_check(MetaLedger.constitution_gain({}) == 0, "ein leerer Schnappschuss gibt keine Punkte")


# --- Streak (HT-127) --------------------------------------------------------

func _test_streak_after() -> void:
	_check(MetaLedger.streak_after(0, 0, 100) == 1, "der erste Tag startet den Streak")
	_check(MetaLedger.streak_after(3, 100, 101) == 4, "der Folgetag zaehlt eine Stufe hoch")
	_check(MetaLedger.streak_after(3, 100, 100) == 3, "derselbe Tag aendert nichts")
	_check(MetaLedger.streak_after(5, 100, 102) == 1, "ein ausgelassener Tag setzt zurueck")
	_check(MetaLedger.streak_after(5, 100, 99) == 1, "ein Tag in der Vergangenheit setzt zurueck")


# --- Perk-Pool (HT-123) -----------------------------------------------------

func _test_pool_loaded(ledger: MetaLedger) -> void:
	_check(ledger.count() > 0, "der Perk-Pool ist nicht leer")

	var seen: Dictionary = {}
	for data in ledger.get_all():
		_check(not seen.has(data.id), "die Perk-id '%s' kommt nur einmal vor" % data.id)
		seen[data.id] = true
		_check(data.cost > 0, "Perk '%s' hat einen Preis" % data.id)
		_check(not data.display_name.is_empty(), "Perk '%s' hat einen Namen" % data.id)
		_check(not data.effects.is_empty(), "Perk '%s' hat mindestens einen Effekt" % data.id)
		for effect in data.effects:
			_check(
				effect != null and SkillEffects.is_known(effect.effect_type),
				"Perk '%s' nennt nur bekannte Effekt-Typen" % data.id
			)
		for required in data.requires:
			_check(
				ledger.has(required),
				"Perk '%s' setzt den bekannten Perk '%s' voraus" % [data.id, required]
			)


## Kaufen: Preis, Voraussetzungen und der Doppelkauf-Schutz.
func _test_purchase_rules(ledger: MetaLedger) -> void:
	var chained := _find_chained_perk(ledger)
	if chained == null:
		_check(false, "es gibt einen Perk mit Voraussetzung (fuer die Ketten-Pruefung)")
		return
	var base_id: StringName = chained.requires[0]
	var base := ledger.get_data(base_id)

	_check(ledger.get_points() == 0, "ein frischer Meta-Stand hat keine Punkte")
	_check(not ledger.can_purchase(base_id), "ohne Punkte laesst sich nichts kaufen")

	ledger.earn_meta(base.cost + chained.cost)
	_check(ledger.get_points() == base.cost + chained.cost, "die Gutschrift kommt an")

	_check(
		not ledger.can_purchase(chained.id),
		"ein Perk mit offener Voraussetzung ist gesperrt"
	)
	_check(ledger.purchase(base_id), "der Grund-Perk laesst sich kaufen")
	_check(ledger.is_purchased(base_id), "der Kauf ist gemerkt")
	_check(not ledger.purchase(base_id), "ein zweiter Kauf desselben Perks tut nichts")
	_check(
		ledger.get_points() == chained.cost,
		"der Kauf hat genau den Preis gekostet (%d)" % ledger.get_points()
	)
	_check(ledger.can_purchase(chained.id), "nach der Voraussetzung ist die Kette frei")
	_check(ledger.purchase(chained.id), "der Folge-Perk laesst sich kaufen")
	_check(ledger.get_points() == 0, "die Punkte sind aufgebraucht")
	_check(not ledger.spend_meta(1), "ohne Punkte laesst sich nichts abbuchen")


## Die Effekte gekaufter Perks landen in der Buchhaltung dieser Quelle.
func _test_effect_totals(ledger: MetaLedger) -> void:
	var totals := ledger.get_effect_totals()
	_check(totals != null and not totals.is_empty(), "gekaufte Perks buchen ihre Effekte ein")

	var expected: Dictionary = {}
	for data in ledger.get_all():
		if not ledger.is_purchased(data.id):
			continue
		for effect in data.effects:
			var key: StringName = effect.effect_type
			expected[key] = float(expected.get(key, 0.0)) + effect.effect_value
	for key in expected:
		_check(
			is_equal_approx(ledger.effect_total(key), float(expected[key])),
			"die Summe von '%s' stimmt" % key
		)


# --- Ablage (HT-121) --------------------------------------------------------

func _test_state_roundtrip(ledger: MetaLedger) -> void:
	ledger.earn_meta(7)
	var before: Dictionary = ledger.capture_state()
	var purchased_before: int = ledger.purchased_count()

	var text: String = MetaLedger.encode_payload(before)
	var parsed: Dictionary = MetaLedger.decode_payload(text)
	_check(not parsed.is_empty(), "der geschriebene Meta-Stand liest sich wieder ein")

	ledger.restore_state(parsed)
	_check(ledger.get_points() == 7, "die Punkte ueberstehen den Round-Trip")
	_check(
		ledger.purchased_count() == purchased_before,
		"die gekauften Perks ueberstehen den Round-Trip"
	)
	_check(
		not ledger.get_effect_totals().is_empty(),
		"die Effekte werden nach dem Laden neu aufgebaut"
	)

	# Eine Datei, die zwar JSON ist, aber kein Objekt: kein Absturz, sondern ein
	# leerer Stand.
	_check(MetaLedger.decode_payload("[1, 2]").is_empty(), "fremdes JSON ergibt nichts")
	ledger.restore_state({})
	_check(ledger.get_points() == 0, "ein leerer Stand faengt bei null an")
	_check(ledger.purchased_count() == 0, "ein leerer Stand hat keine Perks")


## Der erste Perk mit einer Voraussetzung, deren Grund-Perk ebenfalls im Pool
## steht – die Grundlage der Ketten-Prüfung.
func _find_chained_perk(ledger: MetaLedger) -> MetaPerkData:
	for data in ledger.get_all():
		if data.requires.size() == 1 and ledger.has(data.requires[0]):
			return data
	return null
