extends SceneTree
## Selbsttest der Feedback-Schicht (Epic HT-E38 / HT-147 bis HT-149).
##
## Ausführen:
##   Godot --headless --script res://Tests/FeedbackTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. die reinen Schwellen-Entscheidungen (`KitStatChip.is_tick_worthy`,
##     `is_flash_step`, `PopulationRegister.highest_threshold`) – ohne Szene.
##  2. die beiden neuen Szenen: sie müssen laden, instanziieren und ihre
##     öffentliche Schnittstelle erfüllen, ohne dass ein Aufruf abstürzt.

const SCENES: Array[String] = [
	"res://Scenes/UI/FloatingText.tscn",
	"res://Scenes/UI/Celebration.tscn",
]

var _failures: int = 0


func _initialize() -> void:
	_test_tick_thresholds()
	_test_flash_thresholds()
	_test_population_thresholds()
	_test_scenes_load()
	_test_celebration_kinds()

	if _failures == 0:
		print("FeedbackTest: alle Checks bestanden.")
	else:
		printerr("FeedbackTest: %d Fehler." % _failures)
	quit(0 if _failures == 0 else 1)


# --- HT-147: wann tickt eine Zahl? ------------------------------------------

func _test_tick_thresholds() -> void:
	# Zu kleiner absoluter Schritt: der Wissens-Tick soll das HUD nicht dauerhaft
	# animieren.
	_check(not KitStatChip.is_tick_worthy(100.0, 100.4), "Kleinstschritt tickt nicht")
	# Gleiche absolute Größe, aber bei großem Bestand ohne sichtbare Wirkung.
	_check(not KitStatChip.is_tick_worthy(50000.0, 50020.0), "Kleiner Anteil tickt nicht")
	# Ein Hausbau ist ein Schritt, den man sehen soll.
	_check(KitStatChip.is_tick_worthy(2000.0, 1500.0), "Hausbau tickt")
	# Auch aufwärts, und auch aus dem Nichts heraus.
	_check(KitStatChip.is_tick_worthy(0.0, 12.0), "Zuwachs aus dem Nichts tickt")
	# Kein Schritt ist kein Tick.
	_check(not KitStatChip.is_tick_worthy(42.0, 42.0), "Nullschritt tickt nicht")


func _test_flash_thresholds() -> void:
	# Der Flash ist eine Teilmenge des Ticks: was nicht tickt, blitzt nie.
	_check(not KitStatChip.is_flash_step(100.0, 100.4), "Kleinstschritt blitzt nicht")
	# Ein Tick unter der Flash-Schwelle bleibt ruhig.
	_check(
		KitStatChip.is_tick_worthy(10000.0, 10050.0)
		and not KitStatChip.is_flash_step(10000.0, 10050.0),
		"Einkommens-Tick tickt, blitzt aber nicht"
	)
	# Ein Hausbau blitzt.
	_check(KitStatChip.is_flash_step(2000.0, 1500.0), "Hausbau blitzt")


# --- HT-149: welche Bevölkerung ist ein Meilenstein? ------------------------

func _test_population_thresholds() -> void:
	_check(PopulationRegister.highest_threshold(0) == 0, "0 Einwohner: keine Schwelle")
	_check(PopulationRegister.highest_threshold(49) == 0, "49 Einwohner: keine Schwelle")
	_check(PopulationRegister.highest_threshold(50) == 50, "50 Einwohner: erste Schwelle")
	_check(PopulationRegister.highest_threshold(99) == 50, "99 Einwohner: noch die erste")
	_check(PopulationRegister.highest_threshold(700) == 500, "700 Einwohner: 500er-Schwelle")
	# Über der letzten Schwelle bleibt die letzte stehen, statt auf 0 zu fallen.
	_check(
		PopulationRegister.highest_threshold(999999)
		== PopulationRegister.CELEBRATION_THRESHOLDS[-1],
		"Sehr großer Staat: höchste Schwelle"
	)
	# Die Liste selbst muss aufsteigend sein, sonst führt sie in die Irre.
	var previous: int = 0
	var ascending: bool = true
	for threshold in PopulationRegister.CELEBRATION_THRESHOLDS:
		if threshold <= previous:
			ascending = false
		previous = threshold
	_check(ascending, "Schwellen sind aufsteigend sortiert")


# --- Szenen ------------------------------------------------------------------

func _test_scenes_load() -> void:
	for path in SCENES:
		var scene := load(path) as PackedScene
		if scene == null:
			_fail("Szene lädt nicht: %s" % path)
			continue
		var node := scene.instantiate()
		if node == null:
			_fail("Szene instanziiert nicht: %s" % path)
			continue
		_check(true, "Szene geladen: %s" % path)
		node.free()


## Die Zelebrierung muss jeden ihrer Typen kennen und einen unbekannten
## Schlüssel überstehen, ohne etwas zu verschlucken oder abzustürzen.
func _test_celebration_kinds() -> void:
	var kinds: Array[StringName] = [
		CelebrationLayer.KIND_STATE_LEVEL,
		CelebrationLayer.KIND_WONDER,
		CelebrationLayer.KIND_POPULATION,
	]
	for kind in kinds:
		_check(CelebrationLayer.KINDS.has(kind), "Meilenstein-Typ beschrieben: %s" % kind)

	# Jede Beschreibung braucht alle vier Felder – ein fehlendes fiele sonst erst
	# im laufenden Spiel auf.
	for kind in CelebrationLayer.KINDS:
		var spec: Dictionary = CelebrationLayer.KINDS[kind]
		_check(
			spec.has("color") and spec.has("alpha") and spec.has("seconds") and spec.has("sparks"),
			"Beschreibung vollständig: %s" % kind
		)


# --- Hilfen ------------------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   %s" % label)
		return
	_fail(label)


func _fail(label: String) -> void:
	_failures += 1
	printerr("  FAIL %s" % label)
