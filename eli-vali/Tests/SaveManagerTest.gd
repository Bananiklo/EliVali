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
	_test_cell_migration()
	_test_town_hall_level_in()
	_test_payload_saved_at()
	_test_offline_seconds()
	_test_offline_gain()
	_test_should_report()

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
	var payload := SaveLedger.build_payload(game, skills, buildings, leaderboard, 1_700_000_000.0)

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
	_check(
		is_equal_approx(SaveLedger.payload_saved_at(restored), 1_700_000_000.0),
		"Speicherzeitpunkt uebersteht die JSON-Runde (HT-92)"
	)


## Kaputter oder leerer Text liefert ein leeres Dictionary, keinen Absturz.
func _test_decode_rejects_garbage() -> void:
	_check(SaveLedger.decode_payload("").is_empty(), "leerer Text -> leeres Dictionary")
	_check(SaveLedger.decode_payload("kein json {{").is_empty(), "kaputter Text -> leeres Dictionary")
	_check(SaveLedger.decode_payload("[1, 2, 3]").is_empty(), "JSON-Array (kein Objekt) -> leeres Dictionary")


## `build_payload` liefert alle erwarteten Schlüssel.
func _test_build_payload_shape() -> void:
	var payload := SaveLedger.build_payload({}, [], [], {}, 0.0)
	for key in [
		"version", "game", "skills", "buildings", "leaderboard", "saved_at_unix", "wonders"
	]:
		_check(payload.has(key), "Spielstand hat den Schluessel '%s'" % key)
	# Die Groesse des Staatsgebiets steht bewusst **nicht** im Spielstand: sie
	# folgt aus der Rathaus-Stufe (Epic HT-E29).
	_check(not payload.has("land_zones"), "das Staatsgebiet ist kein eigenes Feld")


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


## Die Formatversion und die Zell-Migration ins gewachsene Grid (Epic HT-E29).
func _test_cell_migration() -> void:
	_check(SaveLedger.payload_version({}) == 1, "ohne Feld gilt Version 1")
	_check(SaveLedger.payload_version({"version": 2}) == 2, "die gespeicherte Version zaehlt")
	_check(SaveLedger.payload_version({"version": "kaputt"}) == 1, "kaputte Version -> 1")

	var entries: Array = [SaveLedger.building_entry(&"house", Vector2i(0, 0), 1)]
	var offset: int = (GridState.GRID_SIZE - SaveLedger.LEGACY_GRID_SIZE) / 2

	var current := SaveLedger.migrate_building_cells(entries, SaveLedger.SAVE_VERSION)
	_check(
		SaveLedger.entry_origin(current[0]) == Vector2i(0, 0),
		"ein aktueller Spielstand wird nicht verschoben"
	)

	var migrated := SaveLedger.migrate_building_cells(entries, 1)
	_check(
		SaveLedger.entry_origin(migrated[0]) == Vector2i(offset, offset),
		"ein alter Spielstand rueckt um %d Zellen nach innen (ist %s)"
			% [offset, SaveLedger.entry_origin(migrated[0])]
	)
	_check(
		SaveLedger.entry_origin(entries[0]) == Vector2i(0, 0),
		"und die Vorlage bleibt dabei unveraendert"
	)
	# Die Mitte des alten Grids muss die Mitte des neuen bleiben, sonst stuende
	# der geladene Staat nicht mehr an derselben Stelle in der Welt.
	var middle: Array = [SaveLedger.building_entry(
		&"town_hall", Vector2i(SaveLedger.LEGACY_GRID_SIZE / 2, SaveLedger.LEGACY_GRID_SIZE / 2), 1
	)]
	_check(
		SaveLedger.entry_origin(SaveLedger.migrate_building_cells(middle, 1)[0])
			== Vector2i(GridState.GRID_SIZE / 2, GridState.GRID_SIZE / 2),
		"die Mitte bleibt die Mitte"
	)


## `town_hall_level_in` liest die Rathaus-Stufe aus den Gebäude-Einträgen – die
## Grundlage dafür, dass das Staatsgebiet vor den Gebäuden steht (HT-116).
func _test_town_hall_level_in() -> void:
	var registry := BuildingCatalog.new()
	registry.reload()

	var entries: Array = [
		SaveLedger.building_entry(&"house", Vector2i(3, 3), 4),
		SaveLedger.building_entry(&"town_hall", Vector2i(5, 5), 3),
	]
	_check(SaveLedger.town_hall_level_in(entries, registry) == 3, "die Rathaus-Stufe zaehlt")
	_check(
		SaveLedger.town_hall_level_in([SaveLedger.building_entry(&"house", Vector2i(1, 1), 6)], registry) == 0,
		"ohne Regierungssitz ist die Stufe 0"
	)
	_check(SaveLedger.town_hall_level_in([], registry) == 0, "ohne Gebaeude ebenso")
	_check(SaveLedger.town_hall_level_in(entries, null) == 0, "ohne Katalog ebenso")

	registry.free()


# --- Offline-Fortschritt (HT-E25) -------------------------------------------

## Der Speicherzeitpunkt wird aus dem Spielstand gelesen; ein alter Spielstand
## ohne den Schlüssel (und jeder Unsinn darin) liefert 0 statt eines Fehlers.
func _test_payload_saved_at() -> void:
	_check(
		is_equal_approx(SaveLedger.payload_saved_at({"saved_at_unix": 1234.5}), 1234.5),
		"Zeitstempel als Zahl"
	)
	_check(
		is_equal_approx(SaveLedger.payload_saved_at({"saved_at_unix": 1234}), 1234.0),
		"Zeitstempel als ganze Zahl"
	)
	_check(
		is_equal_approx(SaveLedger.payload_saved_at({"saved_at_unix": "1234.5"}), 1234.5),
		"Zeitstempel als Text"
	)
	_check(
		is_equal_approx(SaveLedger.payload_saved_at({}), 0.0),
		"Spielstand vor HT-92 (kein Schluessel) -> 0"
	)
	_check(
		is_equal_approx(SaveLedger.payload_saved_at({"saved_at_unix": "gestern"}), 0.0),
		"unbrauchbarer Zeitstempel -> 0"
	)


## Die angerechnete Abwesenheit: normale Differenz, kein Zeitstempel,
## zurückgestellte Uhr und die Deckelung.
func _test_offline_seconds() -> void:
	_check(
		is_equal_approx(OfflineProgress.offline_seconds(1000.0, 1600.0, 3600.0), 600.0),
		"10 Minuten weg -> 600 s"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_seconds(0.0, 1600.0, 3600.0), 0.0),
		"kein Zeitstempel -> 0 (neuer oder alter Spielstand)"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_seconds(2000.0, 1000.0, 3600.0), 0.0),
		"Uhr zurueckgestellt -> 0, nie ein Malus"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_seconds(0.0, 999999.0, 3600.0), 0.0),
		"ohne Zeitstempel auch bei riesiger Differenz 0"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_seconds(1000.0, 999999.0, 3600.0), 3600.0),
		"lange Abwesenheit wird auf den Cap geklemmt"
	)
	_check(
		is_equal_approx(
			OfflineProgress.offline_seconds(1.0, 1_000_000_000.0, OfflineProgress.OFFLINE_SECONDS_CAP),
			OfflineProgress.OFFLINE_SECONDS_CAP
		),
		"auch eine grob verstellte Uhr bleibt beim Cap"
	)


## Der Ertrag ist Rate × Zeit × Wirkungsgrad und nie negativ.
func _test_offline_gain() -> void:
	_check(
		is_equal_approx(OfflineProgress.offline_gain(60.0, 3600.0, 1.0), 3600.0),
		"60/min ueber 1 h bei vollem Wirkungsgrad -> 3600"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_gain(60.0, 3600.0, 0.5), 1800.0),
		"halber Wirkungsgrad halbiert den Ertrag"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_gain(0.0, 3600.0, 0.5), 0.0),
		"ohne Rate kein Ertrag"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_gain(60.0, 0.0, 0.5), 0.0),
		"ohne Zeit kein Ertrag"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_gain(-60.0, 3600.0, 0.5), 0.0),
		"negative Rate kostet nichts"
	)
	_check(
		is_equal_approx(OfflineProgress.offline_gain(60.0, 3600.0, 0.0), 0.0),
		"Wirkungsgrad 0 -> kein Ertrag"
	)


## Der Bericht erscheint nur ab der Schwelle und nur, wenn etwas dazukam.
func _test_should_report() -> void:
	var over: float = OfflineProgress.OFFLINE_REPORT_MIN_SECONDS + 1.0
	var under: float = OfflineProgress.OFFLINE_REPORT_MIN_SECONDS - 1.0

	_check(OfflineProgress.should_report(over, 120.0, 3, 5.0), "lange weg mit Ertrag -> Bericht")
	_check(
		OfflineProgress.should_report(OfflineProgress.OFFLINE_REPORT_MIN_SECONDS, 1.0, 0, 0.0),
		"exakt an der Schwelle -> Bericht"
	)
	_check(
		not OfflineProgress.should_report(under, 120.0, 3, 5.0),
		"kurze Pause -> kein Bericht, auch mit Ertrag"
	)
	_check(
		not OfflineProgress.should_report(over, 0.0, 0, 0.0),
		"lange weg, aber leerer Staat -> kein leeres Modal"
	)
	_check(
		OfflineProgress.should_report(over, 0.0, 1, 0.0),
		"ein einziger Einwohner reicht als Ertrag"
	)
	_check(
		OfflineProgress.should_report(over, 0.0, 0, 0.5),
		"auch reiner Wissenszuwachs ist einen Bericht wert"
	)
