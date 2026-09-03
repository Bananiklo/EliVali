extends SceneTree
## Selbsttest der reinen Spielstand-Logik (HT-E20): JSON-Kodierung, das
## Zusammensetzen des Spielstand-Dictionaries und die Gebäude-Einträge.
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/SaveManagerTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Geprüft wird die seiteneffektfreie Serialisierung. Das Erzeugen/Entfernen der
## Gebäude-Knoten und das Anwenden auf die Fach-Manager hängen an den Autoloads
## und werden im laufenden Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_encode_decode_roundtrip()
	_test_decode_rejects_garbage()
	_test_build_payload_shape()
	_test_building_entry_roundtrip()
	_test_entry_origin_tolerates_broken_input()

	if _failures == 0:
		print("SaveManagerTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SaveManagerTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Ein Spielstand übersteht die Runde Dictionary -> JSON -> Dictionary unverändert.
func _test_encode_decode_roundtrip() -> void:
	var game := {"money": 1234.5, "population": 42, "state_level": 3, "tax_rate": 0.15}
	var skills := ["income_1", "growth_1"]
	var buildings := [
		SaveLedger.building_entry(&"house", Vector2i(3, 4), 2),
		SaveLedger.building_entry(&"town_hall", Vector2i(5, 5), 1),
	]
	var leaderboard := {"population": 42.0, "money": 1234.5}
	var payload := SaveLedger.build_payload(game, skills, buildings, leaderboard)

	var restored := SaveLedger.decode_payload(SaveLedger.encode_payload(payload))

	_check(not restored.is_empty(), "JSON-Runde liefert ein Dictionary")
	_check(int(restored["version"]) == SaveLedger.SAVE_VERSION, "Version bleibt erhalten")
	_check(is_equal_approx(float(restored["game"]["money"]), 1234.5), "Geld bleibt erhalten")
	_check(int(restored["game"]["population"]) == 42, "Bevoelkerung bleibt erhalten")
	_check(restored["skills"].size() == 2, "beide Skills bleiben erhalten")
	_check(restored["buildings"].size() == 2, "beide Gebaeude bleiben erhalten")
	_check(String(restored["buildings"][0]["id"]) == "house", "Gebaeude-id bleibt erhalten")
	_check(SaveLedger.entry_origin(restored["buildings"][0]) == Vector2i(3, 4), "Ursprungszelle bleibt erhalten")
	_check(int(restored["buildings"][0]["level"]) == 2, "Ausbaustufe bleibt erhalten")
	_check(is_equal_approx(float(restored["leaderboard"]["money"]), 1234.5), "Leaderboard-Bestwert bleibt erhalten")


## Kaputter oder leerer Text liefert ein leeres Dictionary, keinen Absturz.
func _test_decode_rejects_garbage() -> void:
	_check(SaveLedger.decode_payload("").is_empty(), "leerer Text -> leeres Dictionary")
	_check(SaveLedger.decode_payload("kein json {{").is_empty(), "kaputter Text -> leeres Dictionary")
	_check(SaveLedger.decode_payload("[1, 2, 3]").is_empty(), "JSON-Array (kein Objekt) -> leeres Dictionary")


## `build_payload` liefert genau die fünf erwarteten Schlüssel.
func _test_build_payload_shape() -> void:
	var payload := SaveLedger.build_payload({}, [], [], {})
	for key in ["version", "game", "skills", "buildings", "leaderboard"]:
		_check(payload.has(key), "Spielstand hat den Schluessel '%s'" % key)


## Ein Gebäude-Eintrag lässt sich wieder in id / Zelle / Stufe zerlegen.
func _test_building_entry_roundtrip() -> void:
	var entry := SaveLedger.building_entry(&"office", Vector2i(7, 1), 4)
	_check(String(entry["id"]) == "office", "id im Eintrag")
	_check(SaveLedger.entry_origin(entry) == Vector2i(7, 1), "Zelle im Eintrag")
	_check(int(entry["level"]) == 4, "Stufe im Eintrag")


## `entry_origin` darf an fehlenden oder zu kurzen Zell-Werten nicht scheitern.
func _test_entry_origin_tolerates_broken_input() -> void:
	_check(SaveLedger.entry_origin({}) == Vector2i.ZERO, "fehlende Zelle -> (0, 0)")
	_check(SaveLedger.entry_origin({"cell": [9]}) == Vector2i.ZERO, "zu kurze Zelle -> (0, 0)")
