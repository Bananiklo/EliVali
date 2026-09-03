extends SceneTree
## Selbsttest der reinen Leaderboard-Helfer (LeaderboardLedger, HT-86/HT-87,
## Epic HT-E23). Deckt auch die Overall-Score-Gewichtsformel (HT-87) ab.
##
## Ausführen:
##   Godot --headless --script res://Tests/LeaderboardTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden die seiteneffektfreien statischen Funktionen. Die
## signal-gebundene Verdrahtung (Bestwert-Aktualisierung bei GameManager-Signalen,
## Persistenz über SaveManager) hängt am Autoload und wird im laufenden Spiel
## geprüft (SaveRoundTripTest).

var _failures: int = 0


func _initialize() -> void:
	_test_is_new_record()
	_test_updated_best()
	_test_overall_score()

	if _failures == 0:
		print("LeaderboardTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("LeaderboardTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Ein höherer Wert ist ein neuer Rekord; Gleichstand und ein niedrigerer Wert
## sind es nicht.
func _test_is_new_record() -> void:
	_check(LeaderboardLedger.is_new_record(10.0, 11.0), "11 > 10 ist ein neuer Rekord")
	_check(not LeaderboardLedger.is_new_record(10.0, 10.0), "Gleichstand ist kein neuer Rekord")
	_check(not LeaderboardLedger.is_new_record(10.0, 9.0), "ein niedrigerer Wert ist kein neuer Rekord")
	_check(LeaderboardLedger.is_new_record(0.0, 0.1), "auch ein kleiner Fortschritt ab 0 zählt")
	_check(not LeaderboardLedger.is_new_record(0.0, 0.0), "0 gegen 0 ist kein neuer Rekord")


## Der neue Bestwert ist das Maximum – er fällt nie, auch nicht bei einem
## niedrigeren `value`.
func _test_updated_best() -> void:
	_check(is_equal_approx(LeaderboardLedger.updated_best(10.0, 15.0), 15.0), "steigt auf den höheren Wert")
	_check(is_equal_approx(LeaderboardLedger.updated_best(10.0, 3.0), 10.0), "fällt nicht unter den Bestwert")
	_check(is_equal_approx(LeaderboardLedger.updated_best(10.0, 10.0), 10.0), "bleibt bei Gleichstand stehen")
	_check(is_equal_approx(LeaderboardLedger.updated_best(0.0, 5.0), 5.0), "steigt vom Startwert 0")


## Die gewichtete Summe rechnet jeden Wert mit seinem Gewicht ein; ein
## fehlender Eintrag im `weights`-Dictionary zählt als 0.
func _test_overall_score() -> void:
	var weights: Dictionary = LeaderboardLedger.DEFAULT_WEIGHTS
	var expected: float = 10.0 * 10.0 + 500.0 * 1.0 + 20.0 * 5.0 + 3.0 * 500.0
	_check(
		is_equal_approx(LeaderboardLedger.overall_score(10.0, 500.0, 20.0, 3.0, weights), expected),
		"Overall-Score gewichtet Bevoelkerung/Geld/Wissen/Staatslevel (erwartet %.1f)" % expected
	)
	_check(
		is_equal_approx(LeaderboardLedger.overall_score(0.0, 0.0, 0.0, 0.0, weights), 0.0),
		"alle Werte 0 -> Score 0"
	)
	_check(
		is_equal_approx(LeaderboardLedger.overall_score(10.0, 500.0, 20.0, 3.0, {}), 0.0),
		"leere Gewichte -> Score 0, egal welche Werte"
	)
	# Staatslevel wiegt in den Standard-Gewichten am schwersten – es ist eine
	# kleine ganze Zahl, die sonst gegenüber vierstelligem Geld untergeht.
	var low_level: float = LeaderboardLedger.overall_score(0.0, 0.0, 0.0, 1.0, weights)
	var high_money: float = LeaderboardLedger.overall_score(0.0, 100.0, 0.0, 0.0, weights)
	_check(low_level > high_money, "ein Staatslevel-Punkt wiegt mehr als 100 Geld (%.1f vs %.1f)" % [low_level, high_money])
