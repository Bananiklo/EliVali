extends SceneTree
## Selbsttest des SkillManager und des Skill-Baums (HT-E12, Epic HT-E36).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/SkillManagerTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. der geladene Katalog: Vollzähligkeit, Rollen-Plausibilität je Ast, die
##     Voraussetzungs-Ketten (HT-140), die exklusive Weiche (HT-141) und die
##     Forschungsprojekte (HT-142).
##  2. die reinen, seiteneffektfreien Helfer: `prerequisites_met`, `blocked_by`,
##     `depth_of`, `progress_from_remaining`, `branch_rank` und das Baum-Raster
##     `layout_slots` (HT-143).
##
## Die Kauf-API (`can_afford`, `purchase`) hängt an
## ProgressionManager/EconomyManager/PopulationManager und wird im laufenden
## Spiel geprüft (gleiches Muster wie die Kauf-API in EconomyManagerTest);
## `SkillResearchTest` deckt Kauf, Laufzeit und Spielstand gegen die echte
## World.tscn ab.

## Alle erwarteten Skills je Ast, in Anzeige-Reihenfolge (HT-164: 35 Skills in
## fuenf Kategorien).
const BRANCHES: Dictionary = {
	&"knowledge": [
		&"research_basics", &"scientific_method", &"civic_education", &"applied_research",
		&"public_libraries", &"research_institute", &"parallel_research", &"patent_office",
	],
	&"economy": [
		&"trade_efficiency", &"logistics", &"tax_reform", &"night_shift",
		&"heavy_industry", &"green_economy", &"business_district",
		&"stock_exchange", &"circular_economy", &"state_holdings",
	],
	&"population": [
		&"community_welcome", &"healthcare_reform", &"open_doors", &"attic_conversion",
		&"mobile_clinics", &"urban_planning", &"shared_housing", &"immigration_office",
	],
	&"state": [
		&"administrative_reform", &"public_education_act", &"decentralisation",
		&"pioneer_permits", &"constitution_reform",
	],
	&"build": [
		&"standard_parts", &"modular_construction", &"recycling_yard", &"starter_grants",
	],
}

## Weichen (HT-164): Paare, die sich gegenseitig ausschliessen. Verlangt wird,
## dass beide Seiten auf **verschiedene** Kennwerte wirken - sonst waere die
## Wahl eine Rechenaufgabe und keine Entscheidung.
const EXCLUSIVE_PAIRS: Array = [
	[&"civic_education", &"applied_research"],
	[&"tax_reform", &"night_shift"],
	[&"open_doors", &"attic_conversion"],
	[&"public_education_act", &"decentralisation"],
	[&"heavy_industry", &"green_economy"],
]

## Hoechste erlaubte Tiefe: kein Ast wird tiefer als sechs Stufen (HT-164).
const MAX_DEPTH: int = 5

var _failures: int = 0


func _initialize() -> void:
	var ledger := SkillLedger.new()
	ledger.reload()

	_test_catalog_complete(ledger)
	_test_branches_and_order(ledger)
	_test_requires_chains(ledger)
	_test_exclusive_branch(ledger)
	_test_research_projects(ledger)
	_test_unknown_id(ledger)
	_test_layout_slots(ledger)

	ledger.free()

	_test_prerequisites_met()
	_test_blocked_by()
	_test_depth_of()
	_test_progress_from_remaining()
	_test_branch_rank()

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


## Der Katalog als id -> SkillData, wie ihn die statischen Helfer erwarten.
func _by_id(ledger: SkillLedger) -> Dictionary:
	var out: Dictionary = {}
	for data in ledger.get_all():
		out[data.id] = data
	return out


## Alle ids aus `BRANCHES` zusammen, in Ast-Reihenfolge.
func _expected_ids() -> Array:
	var ids: Array = []
	for branch in SkillLedger.BRANCH_ORDER:
		for id in BRANCHES[branch]:
			ids.append(id)
	return ids


# --- Teil 1: geladener Katalog ----------------------------------------------

## Der Baum ist vollzählig und jeder Skill per id erreichbar (HT-140).
func _test_catalog_complete(ledger: SkillLedger) -> void:
	var expected := _expected_ids()
	var all := ledger.get_all()
	_check(
		all.size() == expected.size(),
		"genau %d Skills geladen (ist %d)" % [expected.size(), all.size()]
	)
	_check(all.size() >= 35, "der Baum hat mindestens 35 Skills (HT-164)")
	for id in expected:
		_check(ledger.get_data(id) != null, "get_data('%s') liefert Daten" % id)

	for data in all:
		_check(not data.display_name.is_empty(), "'%s' hat einen Anzeigenamen" % data.id)
		_check(not data.description.is_empty(), "'%s' hat eine Beschreibung" % data.id)
		_check(not is_zero_approx(data.effect_value), "'%s' hat eine Wirkung" % data.id)
		_check(data.cost_knowledge > 0.0, "'%s' kostet Wissen" % data.id)
		_check(
			SkillEffects.is_known(data.effect_type) and data.effect_type != &"",
			"'%s' wirkt auf einen bekannten effect_type (ist '%s')" % [data.id, data.effect_type]
		)
		# Ein zielgerichteter Effekt ohne Ziel bliebe still wirkungslos (HT-165).
		_check(
			not SkillEffects.needs_target(data.effect_type) or data.effect_target != &"",
			"'%s' nennt sein effect_target" % data.id
		)


## Jede Säule hat ihren Ast, und die Reihenfolge hängt nicht an der
## Ordner-Reihenfolge, sondern an `BRANCH_ORDER` + `sort_order` (HT-140).
func _test_branches_and_order(ledger: SkillLedger) -> void:
	var actual: Array = []
	for data in ledger.get_all():
		actual.append(data.id)
	_check(
		actual == _expected_ids(),
		"Skills kommen in der erwarteten Reihenfolge (ist %s)" % [actual]
	)

	for branch in BRANCHES:
		for id in BRANCHES[branch]:
			var data := ledger.get_data(id)
			if data != null:
				_check(data.branch == branch, "'%s' gehoert zum Ast '%s'" % [id, branch])

	# Je Einstiegs-Skill genau einer ohne Voraussetzung pro Ast.
	for branch in BRANCHES:
		var roots: int = 0
		for id in BRANCHES[branch]:
			var data := ledger.get_data(id)
			if data != null and data.requires.is_empty():
				roots += 1
		_check(roots == 1, "Ast '%s' hat genau einen Einstiegs-Skill (ist %d)" % [branch, roots])


## Die Ketten hängen wirklich zusammen: jede Voraussetzung existiert, und der
## Baum hat mehrere Tiefen (HT-140).
func _test_requires_chains(ledger: SkillLedger) -> void:
	var by_id: Dictionary = {}
	for data in ledger.get_all():
		by_id[data.id] = data

	var deepest: int = 0
	for data in ledger.get_all():
		for required_id in data.requires:
			_check(
				by_id.has(required_id),
				"Voraussetzung '%s' von '%s' existiert" % [required_id, data.id]
			)
		deepest = maxi(deepest, SkillLedger.depth_of(data.id, by_id))

	_check(deepest >= 3, "der Baum ist mindestens 4 Stufen tief (tiefste Stufe %d)" % deepest)

	# Ein Skill mit Voraussetzungen aus zwei Ästen (die Behörde braucht Forschung).
	var office := ledger.get_data(&"immigration_office")
	_check(office.requires.size() == 2, "die Einwanderungsbehoerde hat zwei Voraussetzungen")
	_check(
		office.requires.has(&"research_basics"),
		"eine davon kommt aus einem anderen Ast (Ketten ueber Aeste hinweg)"
	)

	# Der Kapstein braucht beide tiefen Äste.
	var capstone := ledger.get_data(&"constitution_reform")
	_check(
		capstone.requires.has(&"research_institute") and capstone.requires.has(&"immigration_office"),
		"die Verfassungsreform braucht Forschungsinstitut und Einwanderungsbehoerde"
	)


## Die Weichen des Baums (HT-141, ausgebaut in HT-164). Verlangt wird nicht nur,
## dass sie existieren: beide Seiten müssen an derselben Voraussetzung hängen
## (sonst wäre es keine Wahl, sondern eine Reihenfolge) und auf **verschiedene**
## Kennwerte wirken (sonst wäre es eine Rechenaufgabe).
func _test_exclusive_branch(ledger: SkillLedger) -> void:
	_check(EXCLUSIVE_PAIRS.size() >= 4, "es gibt mindestens vier Weichen")

	for pair in EXCLUSIVE_PAIRS:
		var left := ledger.get_data(pair[0])
		var right := ledger.get_data(pair[1])
		_check(left != null and right != null, "beide Seiten von %s existieren" % [pair])
		if left == null or right == null:
			continue

		_check(
			left.excludes.has(right.id) or right.excludes.has(left.id),
			"'%s' und '%s' schliessen sich aus" % [left.id, right.id]
		)
		_check(
			left.requires == right.requires,
			"'%s' und '%s' haengen an derselben Voraussetzung" % [left.id, right.id]
		)
		_check(
			left.effect_type != right.effect_type,
			"'%s' und '%s' wirken auf verschiedene Kennwerte" % [left.id, right.id]
		)
		_check(
			SkillLedger.blocked_by(right.id, _by_id(ledger), {left.id: true}) == left.id,
			"ein gekauftes '%s' sperrt '%s'" % [left.id, right.id]
		)
		_check(
			SkillLedger.blocked_by(left.id, _by_id(ledger), {right.id: true}) == right.id,
			"und umgekehrt genauso"
		)

	# Kein Skill schließt sich selbst aus, und kein Ausschluss zeigt ins Leere.
	for data in ledger.get_all():
		for excluded_id in data.excludes:
			_check(excluded_id != data.id, "'%s' schliesst sich nicht selbst aus" % data.id)
			_check(
				ledger.get_data(excluded_id) != null,
				"Ausschluss '%s' von '%s' existiert" % [excluded_id, data.id]
			)


## Forschungsprojekte tragen eine Laufzeit, flache Skills nicht (HT-142 × HT-166).
## Massgeblich ist allein die Tiefe: ab `RESEARCH_FROM_DEPTH` wartet man, darunter
## nie. Das ist dieselbe Regel wie fuer die Kosten - nichts wird je Karte geraten.
func _test_research_projects(ledger: SkillLedger) -> void:
	var by_id: Dictionary = _by_id(ledger)
	var projects: int = 0

	for data in ledger.get_all():
		var depth: int = SkillLedger.depth_of(data.id, by_id)
		var expected: float = SkillLedger.research_time_for_depth(depth)
		_check(
			is_equal_approx(data.research_time, expected),
			"'%s' (Tiefe %d) hat die Laufzeit der Kurve: %.0f s (ist %.0f s)"
				% [data.id, depth, expected, data.research_time]
		)
		if data.research_time > 0.0:
			projects += 1
			_check(
				depth >= SkillLedger.RESEARCH_FROM_DEPTH,
				"das Projekt '%s' liegt nicht direkt am Einstieg" % data.id
			)
			_check(
				data.research_time <= SkillLedger.RESEARCH_SECONDS_MAX,
				"'%s' laesst keine Sitzung leer laufen" % data.id
			)

	_check(projects > 0, "es gibt ueberhaupt Forschungsprojekte (sind %d)" % projects)
	_check(
		ledger.get_data(&"research_basics").research_time == 0.0,
		"ein Einstiegs-Skill wirkt sofort (research_time 0)"
	)


## Eine unbekannte id liefert null.
func _test_unknown_id(ledger: SkillLedger) -> void:
	_check(ledger.get_data(&"does_not_exist") == null, "unbekannte id -> null")


## Das Raster des echten Baums: jeder Skill bekommt einen eigenen Platz, die
## Spalte entspricht der Tiefe, und die beiden Seiten der Weiche liegen in
## derselben Spalte auf verschiedenen Zeilen (HT-143).
func _test_layout_slots(ledger: SkillLedger) -> void:
	var slots: Dictionary = ledger.get_layout_slots()
	_check(slots.size() == ledger.get_all().size(), "jeder Skill hat einen Rasterplatz")

	var taken: Dictionary = {}
	for id in slots:
		var key: String = str(slots[id])
		_check(not taken.has(key), "Platz %s ist nur einmal belegt (%s)" % [key, id])
		taken[key] = id

	var by_id: Dictionary = {}
	for data in ledger.get_all():
		by_id[data.id] = data
	for id in slots:
		_check(
			(slots[id] as Vector2i).x == SkillLedger.depth_of(id, by_id),
			"die Spalte von '%s' ist seine Tiefe" % id
		)

	var industry: Vector2i = slots[&"heavy_industry"]
	var green: Vector2i = slots[&"green_economy"]
	_check(industry.x == green.x, "die beiden Seiten der Weiche stehen in derselben Spalte")
	_check(industry.y != green.y, "aber auf verschiedenen Zeilen")

	# Die Einstiegs-Skills stehen alle in Spalte 0.
	for branch in BRANCHES:
		var root: StringName = BRANCHES[branch][0]
		_check((slots[root] as Vector2i).x == 0, "'%s' steht in Spalte 0" % root)

	# Der Baum bleibt lesbar: kein Ast wird tiefer als sechs Stufen (HT-164).
	for id in slots:
		_check(
			(slots[id] as Vector2i).x <= MAX_DEPTH,
			"'%s' liegt hoechstens auf Stufe %d (ist %d)"
				% [id, MAX_DEPTH, (slots[id] as Vector2i).x]
		)

	# Äste liegen untereinander: kein Ast teilt eine Zeile mit einem anderen.
	var rows_by_branch: Dictionary = {}
	for data in ledger.get_all():
		var row: int = (slots[data.id] as Vector2i).y
		if not rows_by_branch.has(data.branch):
			rows_by_branch[data.branch] = {}
		rows_by_branch[data.branch][row] = true
	var seen_rows: Dictionary = {}
	for branch in rows_by_branch:
		for row in rows_by_branch[branch]:
			_check(
				not seen_rows.has(row),
				"Zeile %d gehoert nur einem Ast (Konflikt bei '%s')" % [row, branch]
			)
			seen_rows[row] = branch


# --- Teil 2: reine Helfer ---------------------------------------------------

## Voraussetzungen sind erst erfüllt, wenn alle requires-ids gekauft sind.
func _test_prerequisites_met() -> void:
	var empty: Array[StringName] = []
	_check(SkillLedger.prerequisites_met(empty, {}), "keine Voraussetzung -> erfuellt")

	var chain: Array[StringName] = [&"a", &"b"]
	_check(not SkillLedger.prerequisites_met(chain, {}), "nichts gekauft -> nicht erfuellt")
	_check(not SkillLedger.prerequisites_met(chain, {&"a": true}), "nur ein Teil gekauft -> nicht erfuellt")
	_check(SkillLedger.prerequisites_met(chain, {&"a": true, &"b": true}), "alle gekauft -> erfuellt")


## `blocked_by` wertet die Weiche in beide Richtungen aus – die Regel muss nur
## auf einer Seite in den Daten stehen (HT-141).
func _test_blocked_by() -> void:
	var a := SkillData.new()
	a.id = &"a"
	a.excludes = [&"b"] as Array[StringName]
	var b := SkillData.new()
	b.id = &"b"
	var c := SkillData.new()
	c.id = &"c"
	var by_id := {&"a": a, &"b": b, &"c": c}

	_check(SkillLedger.blocked_by(&"b", by_id, {}) == &"", "ohne Entscheidung ist nichts gesperrt")
	_check(
		SkillLedger.blocked_by(&"b", by_id, {&"a": true}) == &"a",
		"der gekaufte 'a' sperrt 'b' (Regel steht bei 'a')"
	)
	_check(
		SkillLedger.blocked_by(&"a", by_id, {&"b": true}) == &"b",
		"und umgekehrt sperrt der gekaufte 'b' den 'a' (Gegenrichtung)"
	)
	_check(
		SkillLedger.blocked_by(&"c", by_id, {&"a": true, &"b": true}) == &"",
		"ein unbeteiligter Skill bleibt frei"
	)
	_check(
		SkillLedger.blocked_by(&"a", by_id, {&"a": true}) == &"",
		"ein entschiedener Skill sperrt sich nicht selbst"
	)
	_check(
		SkillLedger.blocked_by(&"unbekannt", by_id, {&"a": true}) == &"",
		"unbekannte id -> nicht gesperrt (kein Absturz)"
	)


## Die Tiefe ist eine Stufe hinter der tiefsten Voraussetzung; ein Zyklus in den
## Daten endet in 0 statt in einer Endlosschleife.
func _test_depth_of() -> void:
	var root := SkillData.new()
	root.id = &"root"
	var mid := SkillData.new()
	mid.id = &"mid"
	mid.requires = [&"root"] as Array[StringName]
	var leaf := SkillData.new()
	leaf.id = &"leaf"
	leaf.requires = [&"mid"] as Array[StringName]
	var wide := SkillData.new()
	wide.id = &"wide"
	wide.requires = [&"root", &"leaf"] as Array[StringName]
	var by_id := {&"root": root, &"mid": mid, &"leaf": leaf, &"wide": wide}

	_check(SkillLedger.depth_of(&"root", by_id) == 0, "ohne Voraussetzung -> Tiefe 0")
	_check(SkillLedger.depth_of(&"mid", by_id) == 1, "eine Stufe -> Tiefe 1")
	_check(SkillLedger.depth_of(&"leaf", by_id) == 2, "zwei Stufen -> Tiefe 2")
	_check(
		SkillLedger.depth_of(&"wide", by_id) == 3,
		"bei mehreren Voraussetzungen zaehlt die tiefste (ist %d)"
			% SkillLedger.depth_of(&"wide", by_id)
	)
	_check(SkillLedger.depth_of(&"unbekannt", by_id) == 0, "unbekannte id -> Tiefe 0")

	# Zyklus: a braucht b, b braucht a.
	var cycle_a := SkillData.new()
	cycle_a.id = &"ca"
	cycle_a.requires = [&"cb"] as Array[StringName]
	var cycle_b := SkillData.new()
	cycle_b.id = &"cb"
	cycle_b.requires = [&"ca"] as Array[StringName]
	var cyclic := {&"ca": cycle_a, &"cb": cycle_b}
	_check(SkillLedger.depth_of(&"ca", cyclic) >= 0, "ein Zyklus endet statt endlos zu laufen")


## Der Forschungs-Fortschritt aus Restzeit und Gesamtlaufzeit (HT-142).
func _test_progress_from_remaining() -> void:
	_check(
		is_equal_approx(SkillLedger.progress_from_remaining(300.0, 300.0), 0.0),
		"gerade gestartet -> 0"
	)
	_check(
		is_equal_approx(SkillLedger.progress_from_remaining(150.0, 300.0), 0.5),
		"halbe Restzeit -> 0.5"
	)
	_check(
		is_equal_approx(SkillLedger.progress_from_remaining(0.0, 300.0), 1.0),
		"keine Restzeit -> fertig"
	)
	_check(
		is_equal_approx(SkillLedger.progress_from_remaining(-50.0, 300.0), 1.0),
		"ueberfaellig -> nach oben geklemmt"
	)
	_check(
		is_equal_approx(SkillLedger.progress_from_remaining(10.0, 0.0), 1.0),
		"ohne Laufzeit gilt es als fertig (keine Division durch null)"
	)


## Bekannte Äste stehen in ihrer Reihenfolge, unbekannte dahinter.
func _test_branch_rank() -> void:
	for i in SkillLedger.BRANCH_ORDER.size():
		_check(
			SkillLedger.branch_rank(SkillLedger.BRANCH_ORDER[i]) == i,
			"Ast '%s' hat Rang %d" % [SkillLedger.BRANCH_ORDER[i], i]
		)
	_check(
		SkillLedger.branch_rank(&"gibt_es_nicht") == SkillLedger.BRANCH_ORDER.size(),
		"ein unbekannter Ast landet hinten"
	)
