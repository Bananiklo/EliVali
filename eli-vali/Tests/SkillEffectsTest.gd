extends SceneTree
## End-to-End-Test der Skill-Effekte (HT-165, Epic HT-E41).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/SkillEffectsTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Die Frage, die dieser Test beantwortet, ist genau die aus dem Ticket: **wirkt
## jeder Effekt, und wird er wieder zurückgenommen?** Der zweite Teil ist der
## wichtigere: ein Effekt, der beim Laden eines anderen Spielstands hängen
## bleibt, verfälscht jede Zahl danach – und fällt sonst nirgends auf.
##
## Ablauf je Effekt: Kennwert messen, den Skill über `restore_purchased()`
## wirksam machen (das ist der Weg des Spielstands – ohne Kosten und ohne
## Voraussetzungen), erneut messen, alles zurücksetzen, ein drittes Mal messen.
## Der dritte Wert muss wieder der erste sein.
##
## Läuft gegen die echte `World.tscn` samt Autoloads, weil genau das
## Zusammenspiel geprüft wird: der `SkillLedger` hält die Summe, der Fach-Manager
## fragt sie ab. Gleiches Frame-Muster wie `SkillResearchTest`.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

## Reichlich Ressourcen: hier geht es um die Wirkung, nicht um die Kassenlage.
const PLENTY_MONEY: float = 500000.0
const PLENTY_KNOWLEDGE: float = 50000.0

## Zellen für die Test-Gebäude. Im Start-Bauland (HT-112) und weit weg vom
## Rathaus (mittig 2×2); die drei Büros stehen bewusst zusammen – der
## Verbund-Bonus (HT-164) braucht das.
const OFFICE_CELLS: Array[Vector2i] = [Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4)]
const HOUSE_CELL: Vector2i = Vector2i(4, 7)
const SCHOOL_CELL: Vector2i = Vector2i(6, 7)
## Zwei Zellen neben dem Haus: außerhalb der normalen Nachbarschaft, innerhalb
## der um eine Zelle erweiterten (`synergy_range_bonus`).
const HOSPITAL_CELL: Vector2i = Vector2i(4, 9)

var _failures: int = 0
var _frames: int = 0

var _world: Node3D
var _game_state: GameState
var _grid: GridState
var _registry: BuildingCatalog
var _economy: EconomyLedger
var _population: PopulationRegister
var _progression: ProgressionCore
var _skills: SkillLedger
var _controller: BuildController


func _initialize() -> void:
	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog
	_economy = root.get_node("EconomyManager") as EconomyLedger
	_population = root.get_node("PopulationManager") as PopulationRegister
	_progression = root.get_node("ProgressionManager") as ProgressionCore
	_skills = root.get_node("SkillManager") as SkillLedger

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false # eine Runde, damit alle `_ready` durch sind

	_controller = _world.find_child("BuildController", true, false) as BuildController
	_prepare_state()

	_test_effect_catalog()
	_test_legacy_multipliers()
	_test_build_effects()
	_test_economy_effects()
	_test_population_effects()
	_test_knowledge_effects()
	_test_state_effects()
	_test_reset_clears_everything()

	if _failures == 0:
		print("SkillEffectsTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SkillEffectsTest: %d Fehler." % _failures)
		quit(1)
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- Aufbau -----------------------------------------------------------------

## Ein kleiner, aber vollständiger Staat: Bevölkerung, Geld, Wissen und je ein
## Gebäude der Typen, an denen die zielgerichteten Effekte hängen.
func _prepare_state() -> void:
	_game_state.money = PLENTY_MONEY
	_game_state.knowledge = PLENTY_KNOWLEDGE
	_game_state.state_level = 5

	_place(&"office", OFFICE_CELLS[0])
	_place(&"office", OFFICE_CELLS[1])
	_place(&"office", OFFICE_CELLS[2])
	_place(&"house", HOUSE_CELL)
	_place(&"school", SCHOOL_CELL)
	_place(&"hospital", HOSPITAL_CELL)

	_game_state.population = 200
	_skills.restore_purchased([])


func _place(id: StringName, cell: Vector2i) -> void:
	if _controller == null:
		return
	var data := _registry.get_data(id)
	if data == null:
		_check(false, "Gebäudetyp '%s' im Katalog" % id)
		return
	_controller.start_placement(data)
	_controller.set_target_cell(cell)
	_check(_controller.confirm_placement(), "'%s' auf %s gebaut" % [id, cell])
	_controller.cancel_placement()
	# Dieser Test misst die Wirkung von Skills auf einen **stehenden** Staat: den
	# Bauschritt darum sofort abschließen, statt 30 Sekunden zu warten – und
	# statt nach dem dritten Gebäude am Bauarbeiter-Limit zu hängen (HT-E33).
	var construction := root.get_node_or_null("ConstructionManager") as ConstructionLedger
	if construction != null:
		construction.finish_all()


# --- Der Prüf-Rahmen --------------------------------------------------------

## Misst einen Kennwert ohne den Skill, mit ihm und nach dem Zurücksetzen.
## Liefert `[vorher, mit, nachher]`.
func _measure(id: StringName, measure: Callable) -> Array:
	_skills.restore_purchased([])
	var before: float = float(measure.call())
	_skills.restore_purchased([id])
	var during: float = float(measure.call())
	_skills.restore_purchased([])
	var after: float = float(measure.call())
	return [before, during, after]


## Der Standard-Fall: der Skill verändert den Kennwert in die erwartete
## Richtung, und nach dem Zurücksetzen steht wieder der Ausgangswert.
func _check_effect(id: StringName, label: String, measure: Callable, expect_up: bool) -> void:
	var values: Array = _measure(id, measure)
	var moved: bool = (
		values[1] > values[0] + 0.0001 if expect_up else values[1] < values[0] - 0.0001
	)
	_check(
		moved,
		"'%s' verändert %s (%.4f -> %.4f, erwartet %s)"
			% [id, label, values[0], values[1], "höher" if expect_up else "niedriger"]
	)
	_check(
		is_equal_approx(values[2], values[0]),
		"'%s' wird zurückgenommen: %s ist wieder %.4f (ist %.4f)"
			% [id, label, values[0], values[2]]
	)


# --- Katalog ----------------------------------------------------------------

## Jeder Effekt-Typ, den die Daten nennen, steht im Katalog – und umgekehrt wird
## jeder Katalog-Eintrag von mindestens einer Quelle benutzt. Ohne die zweite
## Richtung sammelt sich toter Code an.
##
## Quellen sind seit HT-123 drei: Skills, Großprojekte (`WonderData.effects`)
## und Meta-Perks (`MetaPerkData.effects`). Sie teilen sich denselben Katalog,
## also zählt auch jede von ihnen als Verwendung.
func _test_effect_catalog() -> void:
	var used: Dictionary = {}
	for data in _skills.get_all():
		used[data.effect_type] = true
		_check(
			SkillEffects.is_known(data.effect_type),
			"'%s' nennt einen bekannten effect_type ('%s')" % [data.id, data.effect_type]
		)

	for wonder in _registry.get_wonders():
		for effect in wonder.effects:
			if effect != null:
				used[effect.effect_type] = true

	var meta := root.get_node_or_null(^"MetaManager") as MetaLedger
	if meta != null:
		for perk in meta.get_all():
			for effect in perk.effects:
				if effect != null:
					used[effect.effect_type] = true

	for effect_type in SkillEffects.all_types():
		_check(
			used.has(effect_type),
			"der Effekt '%s' wird von Skill, Großprojekt oder Perk benutzt" % effect_type
		)


# --- Die drei ältesten Multiplikatoren (HT-42) ------------------------------

func _test_legacy_multipliers() -> void:
	_check_effect(
		&"trade_efficiency", "den Einkommens-Multiplikator",
		func() -> float: return _economy.income_multiplier, true
	)
	_check_effect(
		&"research_basics", "den Wissens-Multiplikator",
		func() -> float: return _progression.knowledge_multiplier, true
	)
	_check_effect(
		&"community_welcome", "den Zuzugs-Multiplikator",
		func() -> float: return _population.growth_multiplier, true
	)


# --- Bau (HT-164) -----------------------------------------------------------

func _test_build_effects() -> void:
	var house := _registry.get_data(&"house")
	var factory := _registry.get_data(&"factory")

	_check_effect(
		&"standard_parts", "die Baukosten",
		func() -> float: return BuildingCosts.build_cost(house), false
	)
	_check_effect(
		&"modular_construction", "die Ausbaukosten",
		func() -> float: return BuildingCosts.upgrade_cost(house), false
	)
	_check_effect(
		&"recycling_yard", "die Abriss-Erstattung",
		func() -> float: return BuildingCosts.refund_ratio(0.0), true
	)

	# Die Anschubförderung wirkt nur auf die **erste** Ausbaustufe.
	_check(house.level == 1, "das Testgebäude steht auf Stufe 1")
	_check_effect(
		&"starter_grants", "die erste Ausbaustufe",
		func() -> float: return BuildingCosts.upgrade_cost(house), false
	)

	_check_effect(
		&"pioneer_permits", "das Freischalt-Level",
		func() -> float: return float(BuildingCosts.unlock_level(factory)), false
	)
	_check(
		BuildingCosts.unlock_level(house) == house.unlock_level,
		"ein Gebäude auf Stufe 1 lässt sich nicht weiter vorziehen"
	)


# --- Wirtschaft (HT-164) ----------------------------------------------------

func _test_economy_effects() -> void:
	# Steuertoleranz: bei hoher Steuer steigt die Zufriedenheit wieder.
	_economy.set_tax_rate(0.20)
	_check_effect(
		&"tax_reform", "die Zufriedenheit bei hoher Steuer",
		func() -> float: return _game_state.happiness, true
	)
	_economy.set_tax_rate(GameState.START_TAX_RATE)

	# Verbund-Bonus: drei Büros nebeneinander bringen zusätzliches Einkommen.
	_check_effect(
		&"business_district", "das Einkommen des Büro-Verbunds",
		func() -> float: return _economy.income_per_minute, true
	)

	# Staatslevel-Skalierung: derselbe Staat, mehr Stufen, mehr Einkommen.
	_check_effect(
		&"state_holdings", "das Einkommen auf Staatsstufe 5",
		func() -> float: return _economy.income_per_minute, true
	)
	_check(
		is_equal_approx(EconomyLedger.state_level_income_factor(1, 0.04), 1.0),
		"auf der Startstufe gibt der Skill nichts (Faktor 1.0)"
	)

	# Offline-Ertrag: der Wirkungsgrad steigt, aber nie über den vollen Betrieb.
	_check(
		OfflineProgress.efficiency_with_bonus(0.25) > OfflineProgress.OFFLINE_EFFICIENCY,
		"der Offline-Bonus hebt den Wirkungsgrad"
	)
	_check(
		OfflineProgress.efficiency_with_bonus(10.0) <= 1.0,
		"aber nie über den vollen Betrieb hinaus"
	)
	var offline: Array = _measure(
		&"night_shift",
		func() -> float: return _skills.effect_total(SkillEffects.OFFLINE_YIELD_MULTIPLIER)
	)
	_check(offline[1] > 0.0, "die Nachtschicht setzt den Offline-Bonus")
	_check(is_equal_approx(offline[2], 0.0), "und nimmt ihn zurück")


# --- Bevölkerung (HT-164) ---------------------------------------------------

func _test_population_effects() -> void:
	_check_effect(
		&"attic_conversion", "die Wohnkapazität",
		func() -> float: return float(_population.housing_capacity), true
	)
	_check_effect(
		&"shared_housing", "die Zuzugs-Obergrenze",
		func() -> float: return _population.growth_limit(), true
	)

	# Zuzugs-Toleranz: bei niedriger Zufriedenheit wächst der Staat trotzdem.
	var happiness_before: float = _game_state.happiness
	_game_state.happiness = 30.0
	_check_effect(
		&"open_doors", "die Zuzugsrate bei niedriger Zufriedenheit",
		func() -> float: return _population.get_growth_rate_per_minute(), true
	)
	_game_state.happiness = happiness_before

	# Reichweite: das Krankenhaus erreicht das Haus erst zwei Zellen weiter.
	_check_effect(
		&"mobile_clinics", "den Nachbarschafts-Beitrag des Krankenhauses",
		func() -> float: return _population.get_synergy_happiness_sum(), true
	)


# --- Wissen (HT-164) --------------------------------------------------------

func _test_knowledge_effects() -> void:
	var institute := _skills.get_data(&"research_institute")

	_check_effect(
		&"applied_research", "die Forschungszeit",
		func() -> float: return _skills.research_duration(institute), false
	)
	_check_effect(
		&"parallel_research", "die Zahl der Forschungsplätze",
		func() -> float: return float(_skills.research_slots()), true
	)
	_check_effect(
		&"civic_education", "die Wissensrate",
		func() -> float: return _progression.knowledge_per_minute, true
	)

	# Erstattung: ein Projekt, dessen Zeit abgelaufen ist, zahlt Geld zurück.
	_skills.restore_purchased([&"patent_office"])
	var project := _skills.get_data(&"stock_exchange")
	var money_before: float = _game_state.money
	_skills.restore_research({String(project.id): Time.get_unix_time_from_system() - 1.0})
	_check(_skills.is_purchased(project.id), "das abgelaufene Projekt ist fertig")
	_check(
		_game_state.money > money_before,
		"das Patentamt erstattet Geld (%.0f -> %.0f)" % [money_before, _game_state.money]
	)
	_skills.restore_purchased([])


# --- Staat (HT-164) ---------------------------------------------------------

func _test_state_effects() -> void:
	var school := _registry.get_data(&"school")

	_check_effect(
		&"administrative_reform", "die Staatskapazität",
		func() -> float: return float(_game_state.state_capacity_max), true
	)
	_check_effect(
		&"public_education_act", "die Kapazitätskosten einer Schule",
		func() -> float: return float(BuildingCosts.capacity_cost(school)), false
	)

	# Niedrigere Schwellen: dieselbe Stufe wird mit weniger erreicht.
	var level := LevelData.new()
	level.level = 2
	level.min_population = 100
	level.min_money = 1000.0
	level.min_knowledge = 100.0
	_check(
		not ProgressionCore.level_requirements_met(level, 95, 950.0, 95.0, {}, 1.0),
		"knapp darunter reicht die Stufe nicht"
	)
	_check(
		ProgressionCore.level_requirements_met(level, 95, 950.0, 95.0, {}, 0.9),
		"mit 10 % niedrigeren Schwellen dann doch"
	)
	var thresholds: Array = _measure(
		&"decentralisation",
		func() -> float: return _skills.effect_total(SkillEffects.LEVEL_THRESHOLD_MULTIPLIER)
	)
	_check(thresholds[1] < 0.0, "die Dezentralisierung senkt die Schwellen")
	_check(is_equal_approx(thresholds[2], 0.0), "und nimmt das zurück")


# --- Rücknahme insgesamt ----------------------------------------------------

## Nach `restore_purchased([])` darf **kein** Effekt mehr stehen. Das ist der
## Zustand nach „Neues Spiel" und nach jedem Laden eines fremden Spielstands.
func _test_reset_clears_everything() -> void:
	var everything: Array = []
	for data in _skills.get_all():
		everything.append(String(data.id))
	# Weichen zulassen: `restore_purchased` überspringt die gesperrte Seite von
	# selbst und warnt dabei – hier zählt nur, dass danach alles wieder auf null
	# geht.
	_skills.restore_purchased(everything)

	var any_active: bool = false
	for effect_type in SkillEffects.all_types():
		if not is_zero_approx(_skills.effect_total(effect_type)):
			any_active = true
	_check(any_active, "mit dem ganzen Baum sind Effekte aktiv")

	_skills.restore_purchased([])
	for effect_type in SkillEffects.all_types():
		_check(
			is_zero_approx(_skills.effect_total(effect_type)),
			"nach dem Zurücksetzen ist '%s' auf null" % effect_type
		)
	_check(
		is_equal_approx(_economy.income_multiplier, 1.0)
		and is_equal_approx(_progression.knowledge_multiplier, 1.0)
		and is_equal_approx(_population.growth_multiplier, 1.0),
		"und die drei Multiplikatoren stehen wieder auf 1.0"
	)
	_check(
		_skills.research_slots() == SkillLedger.RESEARCH_SLOTS_BASE,
		"auch die Forschungsplätze sind wieder auf dem Sockel"
	)
