extends SceneTree
## Balancing des Skill-Baums (HT-166, Epic HT-E41).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/SkillBalanceTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Vorher stand in der Doku zu allen Skills: „Kein Balancing-Anspruch – Kosten,
## Effekt-Werte und Laufzeiten sind Platzhalter." Mit 35 Skills überblickt das
## niemand mehr im Kopf. Deshalb gilt jetzt **eine Regel statt 35
## Einzelmeinungen**, und dieser Test hält die Daten dagegen:
##
##  1. **Kostenkurve**: jeder Skill kostet genau das, was seine Tiefe vorgibt
##     (`SkillLedger.cost_knowledge_for_depth()` & Co.). Wer einen Skill
##     hinzufügt, wählt eine Tiefe – keinen Preis.
##  2. **Erreichbarkeit**: die Wissensrate eines Staates wird in drei
##     Ausbaustufen (früh / mittel / spät) gerechnet und der Kurve
##     gegenübergestellt. Die erste Stufe muss nach wenigen Minuten fallen, die
##     letzte ein Fernziel bleiben – und kein Zufall sein.
##  3. **Keine Scheinwahl**: zwei Skills, die an derselben Stelle zur Wahl
##     stehen (gleiche Voraussetzung, gleicher Preis), müssen auf verschiedene
##     Kennwerte wirken. Sonst ist die Entscheidung eine Rechenaufgabe.
##
## Die Zahlen unten sind zugleich die Tabelle in `Docs/Systeme.md`. Ändert sich
## eine, fällt dieser Test – und die Doku ist nachzuziehen.

## Referenz-Staaten für die Wissensrate. Bewusst so klein gehalten, dass sie sich
## nachrechnen lassen: Anzahl Schulen, deren Ausbaustufe, Einwohner und die Summe
## der bis dahin gekauften Wissens-Multiplikatoren.
const STAGES: Array[Dictionary] = [
	{"name": "früh", "schools": 2, "level": 1, "population": 100, "bonus": 0.0},
	{"name": "mittel", "schools": 4, "level": 2, "population": 350, "bonus": 0.20},
	{"name": "spät", "schools": 6, "level": 3, "population": 900, "bonus": 0.63},
]

## Der erste Skill soll nach ungefähr drei Minuten fallen. Der Rahmen ist die
## Aussage, nicht die Kommastelle: darunter wäre der Baum geschenkt, darüber
## wäre die erste Stufe eine Wartezeit ohne Entscheidung.
const FIRST_SKILL_MIN_MINUTES: float = 2.0
const FIRST_SKILL_MAX_MINUTES: float = 5.0

## Die tiefste Stufe ist ein Fernziel – aber eines, das ein ausgebauter Staat in
## einer Sitzung erreicht, nicht in einer Woche.
const LAST_SKILL_MAX_MINUTES: float = 30.0

const SCHOOL_PATH: String = "res://Data/Buildings/School.tres"

var _failures: int = 0


func _initialize() -> void:
	var ledger := SkillLedger.new()
	ledger.reload()

	_test_cost_curve(ledger)
	_test_no_sham_choices(ledger)
	_test_reachability(ledger)

	ledger.free()

	if _failures == 0:
		print("SkillBalanceTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SkillBalanceTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _by_id(ledger: SkillLedger) -> Dictionary:
	var out: Dictionary = {}
	for data in ledger.get_all():
		out[data.id] = data
	return out


# --- 1) Kostenkurve ---------------------------------------------------------

## Jeder Skill kostet, was seine Tiefe vorgibt. Das ist der eigentliche Inhalt
## von HT-166: nicht „diese Preise sind richtig", sondern „die Preise folgen
## einer Regel, die man nachlesen und ändern kann".
func _test_cost_curve(ledger: SkillLedger) -> void:
	var by_id: Dictionary = _by_id(ledger)
	var per_depth: Dictionary = {}

	for data in ledger.get_all():
		var depth: int = SkillLedger.depth_of(data.id, by_id)
		per_depth[depth] = int(per_depth.get(depth, 0)) + 1

		_check(
			is_equal_approx(data.cost_knowledge, SkillLedger.cost_knowledge_for_depth(depth)),
			"'%s' (Tiefe %d) kostet %.0f Wissen (ist %.0f)"
				% [data.id, depth, SkillLedger.cost_knowledge_for_depth(depth), data.cost_knowledge]
		)
		_check(
			is_equal_approx(data.cost_money, SkillLedger.cost_money_for_depth(depth)),
			"'%s' (Tiefe %d) kostet %.0f Geld (ist %.0f)"
				% [data.id, depth, SkillLedger.cost_money_for_depth(depth), data.cost_money]
		)

	# Die Kurve muss auch als Kurve taugen: jede Stufe deutlich teurer als die
	# vorige, und die erste Stufe ohne Geldkosten.
	_check(
		is_zero_approx(SkillLedger.cost_money_for_depth(0)),
		"die erste Stufe kostet kein Geld"
	)
	for depth in range(1, per_depth.size()):
		_check(
			SkillLedger.cost_knowledge_for_depth(depth)
				> SkillLedger.cost_knowledge_for_depth(depth - 1) * 1.5,
			"Stufe %d ist deutlich teurer als Stufe %d" % [depth, depth - 1]
		)

	# Und der Baum muss über seine Tiefen verteilt sein, nicht in einer Stufe
	# hängen: sonst wäre die Kurve zwar sauber, aber ohne Wirkung.
	for depth in per_depth:
		_check(int(per_depth[depth]) >= 1, "auf Tiefe %d steht mindestens ein Skill" % depth)
	_check(per_depth.size() >= 4, "der Baum nutzt mindestens vier Tiefen")


# --- 2) Keine Scheinwahl ----------------------------------------------------

## Zwei Skills, die an **derselben** Stelle zur Wahl stehen – gleiche
## Voraussetzung, gleiche Tiefe, gleicher Preis – dürfen nicht auf denselben
## Kennwert wirken. Sonst ist einer streng besser oder beide sind dasselbe, und
## die Entscheidung wird zur Rechenaufgabe.
##
## Skills mit **verschiedenen** Voraussetzungen bleiben außen vor: sie stehen nie
## nebeneinander zur Wahl (etwa die beiden Enden einer schon getroffenen Weiche).
func _test_no_sham_choices(ledger: SkillLedger) -> void:
	var all: Array[SkillData] = ledger.get_all()
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a: SkillData = all[i]
			var b: SkillData = all[j]
			if a.requires != b.requires:
				continue
			if not is_equal_approx(a.cost_knowledge, b.cost_knowledge):
				continue
			if not is_equal_approx(a.cost_money, b.cost_money):
				continue
			_check(
				a.effect_type != b.effect_type,
				"'%s' und '%s' stehen gleich teuer zur Wahl und wirken verschieden"
					% [a.id, b.id]
			)


# --- 3) Erreichbarkeit ------------------------------------------------------

## Die Wissensrate dreier Ausbaustufen, der Kostenkurve gegenübergestellt. Die
## Rechnung nutzt dieselben Helfer wie der `ProgressionManager`, damit die
## Tabelle nicht neben dem Spiel herläuft.
func _test_reachability(ledger: SkillLedger) -> void:
	var school := load(SCHOOL_PATH) as BuildingData
	_check(school != null, "die Schule ist im Katalog")
	if school == null:
		return

	var rates: Array[float] = []
	for stage in STAGES:
		var rate: float = _knowledge_rate(school, stage)
		rates.append(rate)
		print(
			"  Ausbaustufe %-7s %d Schulen (Stufe %d), %d Einwohner -> %.1f Wissen/min"
				% [stage["name"], stage["schools"], stage["level"], stage["population"], rate]
		)
		_check(rate > 0.0, "die Ausbaustufe '%s' erzeugt Wissen" % stage["name"])

	for i in range(1, rates.size()):
		_check(
			rates[i] > rates[i - 1],
			"'%s' erzeugt mehr Wissen als '%s'" % [STAGES[i]["name"], STAGES[i - 1]["name"]]
		)

	# Der erste Skill: nach etwa drei Minuten frühem Spiel.
	var first_minutes: float = SkillLedger.cost_knowledge_for_depth(0) / rates[0]
	print("  erster Skill nach %.1f min frühem Spiel" % first_minutes)
	_check(
		first_minutes >= FIRST_SKILL_MIN_MINUTES and first_minutes <= FIRST_SKILL_MAX_MINUTES,
		"der erste Skill ist nach %.1f bis %.1f min erreichbar (ist %.1f)"
			% [FIRST_SKILL_MIN_MINUTES, FIRST_SKILL_MAX_MINUTES, first_minutes]
	)

	# Die tiefste Stufe: ein Fernziel, aber kein Zufall.
	var max_depth: int = _max_depth(ledger)
	var last_minutes: float = SkillLedger.cost_knowledge_for_depth(max_depth) / rates[rates.size() - 1]
	print("  tiefste Stufe (%d) nach %.1f min spätem Spiel" % [max_depth, last_minutes])
	_check(
		last_minutes <= LAST_SKILL_MAX_MINUTES,
		"die tiefste Stufe ist in höchstens %.0f min erreichbar (ist %.1f)"
			% [LAST_SKILL_MAX_MINUTES, last_minutes]
	)
	_check(
		last_minutes > first_minutes,
		"und sie bleibt trotzdem das weitere Ziel"
	)


## Wissen pro Minute eines Referenz-Staates: Schulen mal ihrem Ertrag auf der
## jeweiligen Ausbaustufe, mal dem Bevölkerungs-/Bildungsfaktor (HT-90), mal den
## bis dahin gekauften Wissens-Multiplikatoren.
func _knowledge_rate(school: BuildingData, stage: Dictionary) -> float:
	var scaled: BuildingData = school.duplicate()
	scaled.level = int(stage["level"])
	var per_school: float = scaled.get_knowledge()
	return (
		per_school
		* float(stage["schools"])
		* ProgressionCore.population_knowledge_factor(int(stage["population"]))
		* (1.0 + float(stage["bonus"]))
	)


func _max_depth(ledger: SkillLedger) -> int:
	var by_id: Dictionary = _by_id(ledger)
	var deepest: int = 0
	for data in ledger.get_all():
		deepest = maxi(deepest, SkillLedger.depth_of(data.id, by_id))
	return deepest
