extends SceneTree
## Selbsttest der Auftragskarten (Epic HT-E32 / HT-125 bis HT-127).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/MissionTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Drei Teile:
##  1. der reine Evaluator (`measure`, `is_holding`, `is_met`, `progress_ratio`,
##     `reward_label`) gegen selbst gebaute `MissionData` – ohne Pool und
##     Autoloads.
##  2. die reinen Helfer des Managers: Tages-/Wochennummer, die deterministische
##     Auswahl und die Streak-Staffel.
##  3. der geladene `.tres`-Pool über einen eigenen `MissionLedger`: dass alle
##     Aufträge da sind, bekannte Bedingungen und Belohnungen tragen, dass die
##     Rotation zum Tageswechsel greift und dass der Spielstand-Round-Trip hält.
##
## Die signal-gebundene Verdrahtung (Takt, Belohnungsbuchung über die
## Fach-Manager, Streak über den `MetaManager`) hängt an den Autoloads und wird
## in `GameUiTest` bzw. im laufenden Spiel geprüft.

var _failures: int = 0


func _initialize() -> void:
	_test_measure()
	_test_hold()
	_test_progress_ratio()
	_test_reward_label()

	_test_day_and_week_keys()
	_test_pick_is_deterministic()
	_test_streak_multiplier()

	var ledger := MissionLedger.new()
	ledger.reload()

	_test_pool_loaded(ledger)
	_test_rotation(ledger)
	_test_save_roundtrip(ledger)

	ledger.free()

	if _failures == 0:
		print("MissionTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("MissionTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Auftrag von Hand – ohne `.tres`, damit die Prüfung nicht am Balancing hängt.
func _make(
	condition: StringName,
	threshold: float,
	hold_seconds: float = 0.0,
	target: StringName = &""
) -> MissionData:
	var data := MissionData.new()
	data.id = &"test"
	data.display_name = "Test"
	data.condition = condition
	data.target = target
	data.threshold = threshold
	data.hold_seconds = hold_seconds
	return data


# --- Reiner Evaluator (HT-125) ----------------------------------------------

func _test_measure() -> void:
	var stats: Dictionary = {
		AchievementLedger.CONDITION_POPULATION: 120.0,
		AchievementLedger.CONDITION_HAPPINESS: 78.0,
		AchievementLedger.CONDITION_INCOME_PER_MINUTE: 450.0,
		AchievementLedger.STAT_BUILDING_COUNTS: {&"school": 2},
	}
	_check(
		is_equal_approx(MissionData.measure(_make(&"population", 100.0), stats), 120.0),
		"die Bevoelkerung wird gemessen"
	)
	_check(
		is_equal_approx(MissionData.measure(_make(&"happiness", 75.0), stats), 78.0),
		"die Zufriedenheit wird gemessen (neue Bedingung HT-125)"
	)
	_check(
		is_equal_approx(
			MissionData.measure(_make(&"income_per_minute", 400.0), stats), 450.0
		),
		"das Einkommen je Minute wird gemessen (neue Bedingung HT-125)"
	)
	_check(
		is_equal_approx(
			MissionData.measure(_make(&"building_type", 3.0, 0.0, &"school"), stats), 2.0
		),
		"die Anzahl eines Gebaeudetyps wird gemessen"
	)
	_check(
		is_equal_approx(MissionData.measure(_make(&"gibt_es_nicht", 1.0), stats), 0.0),
		"eine unbekannte Bedingung misst 0"
	)


func _test_hold() -> void:
	var stats: Dictionary = {AchievementLedger.CONDITION_HAPPINESS: 80.0}
	var instant := _make(&"happiness", 75.0)
	var endurance := _make(&"happiness", 75.0, 300.0)

	_check(MissionData.is_met(instant, stats), "ohne Ausdauer reicht das Erreichen")
	_check(
		not MissionData.is_met(endurance, stats, 100.0),
		"mit Ausdauer reicht das Erreichen allein nicht"
	)
	_check(
		MissionData.is_met(endurance, stats, 300.0),
		"mit voller Haltedauer ist der Auftrag erfuellt"
	)

	var low: Dictionary = {AchievementLedger.CONDITION_HAPPINESS: 60.0}
	_check(not MissionData.is_holding(endurance, low), "unter der Schwelle haelt nichts")
	_check(
		not MissionData.is_met(endurance, low, 999.0),
		"eine gerissene Bedingung ist trotz Zeit nicht erfuellt"
	)


func _test_progress_ratio() -> void:
	var stats: Dictionary = {AchievementLedger.CONDITION_POPULATION: 50.0}
	var data := _make(&"population", 100.0)
	_check(
		is_equal_approx(MissionData.progress_ratio(data, stats), 0.5),
		"der Fortschritt ist der halbe Weg"
	)
	_check(
		is_equal_approx(MissionData.progress_ratio(_make(&"population", 0.0), stats), 1.0),
		"eine Schwelle von 0 gilt als voll"
	)

	# Ausdauer: bis zur Schwelle zeigt der Balken den Weg dorthin und bleibt
	# unter 1, danach zaehlt allein die gehaltene Zeit.
	var endurance := _make(&"population", 100.0, 60.0)
	_check(
		MissionData.progress_ratio(endurance, stats, 0.0) < 1.0,
		"vor der Schwelle ist ein Ausdauer-Auftrag nie voll"
	)
	var reached: Dictionary = {AchievementLedger.CONDITION_POPULATION: 100.0}
	_check(
		is_equal_approx(MissionData.progress_ratio(endurance, reached, 30.0), 0.5),
		"ab der Schwelle zaehlt die halbe Haltedauer als halber Fortschritt"
	)


func _test_reward_label() -> void:
	_check(
		MissionData.reward_label(&"money", 2500.0).contains("Geld"),
		"eine Geld-Belohnung wird benannt"
	)
	_check(
		MissionData.reward_label(&"constitution", 1.0) == "+1 Verfassungspunkt",
		"ein Verfassungspunkt steht in der Einzahl"
	)
	_check(
		MissionData.reward_label(&"constitution", 2.0) == "+2 Verfassungspunkte",
		"mehrere Verfassungspunkte stehen in der Mehrzahl"
	)
	_check(MissionData.reward_label(&"money", 0.0).is_empty(), "ohne Betrag steht nichts da")


# --- Reine Helfer des Managers (HT-126/HT-127) ------------------------------

func _test_day_and_week_keys() -> void:
	var day: int = MissionLedger.day_key(0.0)
	_check(day == 0, "die Epoche ist Tag 0")
	_check(
		MissionLedger.day_key(float(MissionLedger.SECONDS_PER_DAY)) == day + 1,
		"ein Tag spaeter ist genau ein Tag weiter"
	)
	_check(
		MissionLedger.day_key(float(MissionLedger.SECONDS_PER_DAY) - 1.0) == day,
		"eine Sekunde vor Mitternacht ist noch derselbe Tag"
	)
	_check(
		MissionLedger.week_key(float(MissionLedger.SECONDS_PER_DAY) * 6.0) == 0,
		"der sechste Tag liegt noch in Woche 0"
	)
	_check(
		MissionLedger.week_key(float(MissionLedger.SECONDS_PER_DAY) * 7.0) == 1,
		"der siebte Tag beginnt Woche 1"
	)


func _test_pick_is_deterministic() -> void:
	var pool: Array[StringName] = [&"a", &"b", &"c", &"d", &"e"]

	var first := MissionLedger.pick_for_period(pool, 3, 4242)
	var again := MissionLedger.pick_for_period(pool, 3, 4242)
	_check(first == again, "dieselbe Tagesnummer ergibt dieselbe Auswahl")
	_check(first.size() == 3, "es werden genau so viele Auftraege gezogen wie Plaetze da sind")

	var unique: Dictionary = {}
	for id in first:
		_check(not unique.has(id), "kein Auftrag wird doppelt gezogen")
		unique[id] = true
		_check(pool.has(id), "es wird nur aus dem Pool gezogen")

	# Ein anderer Tag soll (fast immer) etwas anderes bringen – sonst waere die
	# Rotation keine.
	var other_day_differs: bool = false
	for seed_value in range(1, 20):
		if MissionLedger.pick_for_period(pool, 3, seed_value) != first:
			other_day_differs = true
			break
	_check(other_day_differs, "andere Tage ziehen andere Auftraege")

	_check(
		MissionLedger.pick_for_period(pool, 99, 1).size() == pool.size(),
		"mehr Plaetze als Auftraege ziehen hoechstens den ganzen Pool"
	)
	_check(
		MissionLedger.pick_for_period(pool, 0, 1).is_empty(),
		"ohne Plaetze wird nichts gezogen"
	)


func _test_streak_multiplier() -> void:
	_check(
		is_equal_approx(MissionLedger.streak_multiplier(0), 1.0),
		"ohne Streak zahlt eine Belohnung einfach"
	)
	var previous: float = 0.0
	for tier in MissionLedger.STREAK_TIERS:
		var factor: float = MissionLedger.streak_multiplier(int(tier["days"]))
		_check(
			factor >= previous,
			"die Streak-Staffel faellt nie (Stufe %d)" % int(tier["days"])
		)
		_check(
			is_equal_approx(factor, float(tier["multiplier"])),
			"die Stufe %d zahlt ihren Faktor" % int(tier["days"])
		)
		previous = factor

	var top: Dictionary = MissionLedger.STREAK_TIERS[MissionLedger.STREAK_TIERS.size() - 1]
	_check(
		is_equal_approx(
			MissionLedger.streak_multiplier(int(top["days"]) + 50), float(top["multiplier"])
		),
		"jenseits der letzten Stufe bleibt der Faktor stehen"
	)
	_check(
		is_equal_approx(MissionLedger.reward_with_streak(1000.0, 7), 1250.0),
		"die Belohnung waechst mit dem Streak"
	)


# --- Geladener Pool (HT-125/HT-126) -----------------------------------------

func _test_pool_loaded(ledger: MissionLedger) -> void:
	_check(ledger.count() > 0, "der Auftrags-Pool ist nicht leer")

	var seen: Dictionary = {}
	for data in ledger.get_all():
		_check(not seen.has(data.id), "die Auftrags-id '%s' kommt nur einmal vor" % data.id)
		seen[data.id] = true
		_check(not data.display_name.is_empty(), "Auftrag '%s' hat einen Namen" % data.id)
		_check(data.threshold > 0.0, "Auftrag '%s' hat eine Schwelle" % data.id)
		_check(
			AchievementLedger.CONDITIONS.has(data.condition),
			"Auftrag '%s' nennt eine bekannte Bedingung" % data.id
		)
		_check(
			MissionLedger.REWARDS.has(data.reward_type),
			"Auftrag '%s' nennt eine bekannte Belohnung" % data.id
		)
		_check(data.reward_value > 0.0, "Auftrag '%s' zahlt etwas aus" % data.id)
		_check(
			not data.condition_text().is_empty(),
			"Auftrag '%s' laesst sich als Satz schreiben" % data.id
		)

	_check(
		ledger.pool_ids(MissionData.PERIOD_DAILY).size() >= MissionLedger.DAILY_SLOTS,
		"es gibt mindestens so viele Tages-Auftraege wie Plaetze"
	)
	_check(
		ledger.pool_ids(MissionData.PERIOD_WEEKLY).size() >= MissionLedger.WEEKLY_SLOTS,
		"es gibt mindestens so viele Wochen-Auftraege wie Plaetze"
	)


func _test_rotation(ledger: MissionLedger) -> void:
	var day: float = float(MissionLedger.SECONDS_PER_DAY)

	_check(ledger.refresh_rotation(day * 100.0), "der erste Aufruf zieht Auftraege")
	var first: Array[StringName] = ledger.get_active()
	_check(
		first.size() == MissionLedger.DAILY_SLOTS + MissionLedger.WEEKLY_SLOTS,
		"es laufen genau so viele Auftraege wie Plaetze da sind (%d)" % first.size()
	)
	_check(
		not ledger.refresh_rotation(day * 100.0 + 5.0),
		"derselbe Tag tauscht nichts aus"
	)
	_check(ledger.get_active() == first, "dieselbe Auswahl bleibt stehen")

	# Ein Tageswechsel innerhalb derselben Woche: die Tages-Auftraege wechseln,
	# der Wochen-Auftrag bleibt.
	var weekly_before: Array[StringName] = []
	for id in first:
		var data := ledger.get_data(id)
		if data != null and data.is_weekly():
			weekly_before.append(id)

	_check(ledger.refresh_rotation(day * 101.0), "ein neuer Tag zieht neu")
	var weekly_after: Array[StringName] = []
	for id in ledger.get_active():
		var data := ledger.get_data(id)
		if data != null and data.is_weekly():
			weekly_after.append(id)
	_check(
		weekly_after == weekly_before,
		"der Wochen-Auftrag ueberlebt den Tageswechsel"
	)

	# Und ein Neustart am selben Tag darf nichts neu wuerfeln.
	var restarted := MissionLedger.new()
	restarted.reload()
	restarted.refresh_rotation(day * 101.0)
	_check(
		restarted.get_active() == ledger.get_active(),
		"ein Neustart am selben Tag ergibt dieselben Auftraege"
	)
	restarted.free()


func _test_save_roundtrip(ledger: MissionLedger) -> void:
	# Für heute ziehen: `restore_state()` prüft am Ende das Datum, ein Spielstand
	# von einem anderen Tag würde also (richtigerweise) sofort rotieren.
	ledger.refresh_rotation(Time.get_unix_time_from_system())
	var active: Array[StringName] = ledger.get_active()
	_check(not active.is_empty(), "es laufen Auftraege, die sich sichern lassen")

	var payload: Dictionary = ledger.capture_state()
	_check(
		int(payload[MissionLedger.SAVE_DAY]) == ledger.get_day(),
		"der Tag steht im Spielstand"
	)

	# Der Spielstand geht als JSON durch – Schluessel und Werte muessen das
	# ueberstehen (StringNames werden zu Strings).
	var text: String = JSON.stringify(payload)
	var parsed: Variant = JSON.parse_string(text)
	_check(parsed is Dictionary, "der Auftrags-Zustand ist JSON-tauglich")

	ledger.restore_state(parsed as Dictionary)
	_check(ledger.get_active() == active, "die laufenden Auftraege ueberstehen den Round-Trip")
	_check(ledger.get_day() == int(payload[MissionLedger.SAVE_DAY]), "der Tag kommt zurueck")

	# Ein leerer Zustand (Neustart, alter Spielstand) zieht frisch fuer heute.
	ledger.restore_state({})
	_check(
		ledger.get_active().size() == MissionLedger.DAILY_SLOTS + MissionLedger.WEEKLY_SLOTS,
		"ein leerer Zustand zieht frische Auftraege"
	)
	_check(
		ledger.get_day() == MissionLedger.day_key(Time.get_unix_time_from_system()),
		"der frische Zustand gilt fuer heute"
	)
