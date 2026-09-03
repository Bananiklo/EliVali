extends SceneTree
## Selbsttest des SkillManager / der 3 Basis-Skills (HT-E12).
##
## Ausführen:
##   Godot --headless --script res://Tests/SkillManagerTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Getestet werden das Laden des Skill-Katalogs (`reload`, `get_all`,
## `get_data`) und die reine, seiteneffektfreie Voraussetzungs-Prüfung
## (`prerequisites_met`). Die Kauf-API (`can_afford`, `can_purchase`,
## `purchase`) hängt an ProgressionManager/EconomyManager/PopulationManager und
## wird im laufenden Spiel geprüft (gleiches Muster wie die
## Kauf-/Erstattungs-API in EconomyManagerTest/ProgressionManagerTest).

var _failures: int = 0


func _initialize() -> void:
	var ledger := SkillLedger.new()
	ledger.reload()

	_test_all_three_present(ledger)
	_test_values_fit_roles(ledger)
	_test_unknown_id(ledger)

	ledger.free()

	_test_prerequisites_met()

	if _failures == 0:
		print("SkillManagerTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SkillManagerTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Alle 3 erwarteten Einstiegs-Skills werden geladen und sind per id erreichbar.
func _test_all_three_present(ledger: SkillLedger) -> void:
	var expected := [&"research_basics", &"trade_efficiency", &"community_welcome"]
	var all := ledger.get_all()
	_check(all.size() == expected.size(), "genau %d Skills geladen (ist %d)" % [expected.size(), all.size()])
	for id in expected:
		_check(ledger.get_data(id) != null, "get_data('%s') liefert Daten" % id)


## Die Platzhalter-Werte passen zur zugeordneten Säule (je ein Einstiegs-Skill
## für Wissen, Wirtschaft und Bevölkerung, HT-41).
func _test_values_fit_roles(ledger: SkillLedger) -> void:
	var research := ledger.get_data(&"research_basics")
	var trade := ledger.get_data(&"trade_efficiency")
	var welcome := ledger.get_data(&"community_welcome")

	_check(research.effect_type == &"knowledge_multiplier", "Wissens-Skill wirkt auf knowledge_multiplier")
	_check(trade.effect_type == &"income_multiplier", "Wirtschafts-Skill wirkt auf income_multiplier")
	_check(welcome.effect_type == &"growth_multiplier", "Bevoelkerungs-Skill wirkt auf growth_multiplier")

	for id in [&"research_basics", &"trade_efficiency", &"community_welcome"]:
		var data := ledger.get_data(id)
		_check(data.effect_value > 0.0, "'%s' hat einen positiven Effekt" % id)
		_check(data.cost_knowledge > 0.0, "'%s' kostet Wissen" % id)
		_check(data.requires.is_empty(), "'%s' ist ein Einstiegs-Skill ohne Voraussetzung" % id)


## Eine unbekannte id liefert null.
func _test_unknown_id(ledger: SkillLedger) -> void:
	_check(ledger.get_data(&"does_not_exist") == null, "unbekannte id -> null")


## Voraussetzungen sind erst erfüllt, wenn alle requires-ids gekauft sind
## (HT-41: das requires-Feld erlaubt Skill-Ketten).
func _test_prerequisites_met() -> void:
	var empty: Array[StringName] = []
	_check(SkillLedger.prerequisites_met(empty, {}), "keine Voraussetzung -> erfuellt")

	var chain: Array[StringName] = [&"a", &"b"]
	_check(not SkillLedger.prerequisites_met(chain, {}), "nichts gekauft -> nicht erfuellt")
	_check(not SkillLedger.prerequisites_met(chain, {&"a": true}), "nur ein Teil gekauft -> nicht erfuellt")
	_check(SkillLedger.prerequisites_met(chain, {&"a": true, &"b": true}), "alle gekauft -> erfuellt")
