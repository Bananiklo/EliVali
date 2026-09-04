extends SceneTree
## End-to-End-Test der Kauf-API, der exklusiven Äste und der Forschungsprojekte
## (Epic HT-E36 / HT-141 + HT-142).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/SkillResearchTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Anders als `SkillManagerTest` (Katalog und reine Helfer) läuft dies gegen die
## echte `World.tscn` samt Autoloads: es kauft wirklich, prüft die abgebuchten
## Kosten und die gesetzten Multiplikatoren, stellt die exklusive Weiche und
## schreibt/lädt den Spielstand. Gleiches Frame-Muster wie `SaveRoundTripTest`.
##
## Ein laufendes Projekt lässt sich nicht abwarten (es dauert Minuten), deshalb
## wird der Fertigstellungs-Zeitpunkt im **Spielstand** in die Vergangenheit
## gerückt – genau wie in `OfflineProgressTest`. Das prüft zugleich, dass ein
## Projekt während der Abwesenheit fertig wird (offline-tauglich, HT-92).

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

## Reichlich Ressourcen: hier geht es um die Regeln, nicht um die Kassenlage.
const PLENTY_MONEY: float = 500000.0
const PLENTY_KNOWLEDGE: float = 50000.0

var _failures: int = 0
var _frames: int = 0
var _phase: int = 0
var _phase_frame: int = 0

var _world: Node3D
var _game_state: GameState
var _economy: EconomyLedger
var _population: PopulationRegister
var _skills: SkillLedger
var _save: SaveLedger


func _initialize() -> void:
	_game_state = root.get_node("GameManager") as GameState
	_economy = root.get_node("EconomyManager") as EconomyLedger
	_population = root.get_node("PopulationManager") as PopulationRegister
	_skills = root.get_node("SkillManager") as SkillLedger
	_save = root.get_node("SaveManager") as SaveLedger

	_save.delete_save()

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	_phase_frame += 1
	if _frames < 2:
		return false # eine Runde, damit alle `_ready` durch sind

	match _phase:
		0:
			_fill_resources()
			_test_chain_purchase()
			_test_exclusive_branch()
			_test_research_start()
			_check(_save.save_game(), "Spielstand mit laufendem Projekt geschrieben")
			_backdate_research()
			_check(_save.load_game(), "Spielstand geladen")
			_advance_phase()
		1:
			if _phase_frame < 3:
				return false
			_test_research_completed_offline()
			_test_blocked_skill_survives_save()
			_finish()

	return false


func _advance_phase() -> void:
	_phase += 1
	_phase_frame = 0


func _finish() -> void:
	_save.delete_save()
	if _failures == 0:
		print("SkillResearchTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SkillResearchTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _fill_resources() -> void:
	_game_state.money = PLENTY_MONEY
	_game_state.knowledge = PLENTY_KNOWLEDGE


# --- Ablauf ---------------------------------------------------------------

## Eine Kette lässt sich nur von unten nach oben kaufen (HT-140), und der
## Kauf bucht Kosten ab und setzt den Multiplikator.
func _test_chain_purchase() -> void:
	_check(
		not _skills.can_purchase(&"scientific_method"),
		"die zweite Stufe ist ohne die erste nicht kaufbar"
	)
	_check(
		_skills.get_status(&"scientific_method") == SkillLedger.Status.LOCKED,
		"und zeigt sich als gesperrt"
	)

	var knowledge_before: float = _game_state.knowledge
	var basics := _skills.get_data(&"research_basics")
	_check(_skills.purchase(&"research_basics"), "die erste Stufe ist kaufbar")
	_check(
		is_equal_approx(_game_state.knowledge, knowledge_before - basics.cost_knowledge),
		"der Kauf bucht die Wissenskosten ab"
	)
	_check(
		_skills.get_status(&"research_basics") == SkillLedger.Status.PURCHASED,
		"ein Skill ohne Laufzeit ist sofort gekauft"
	)

	_check(_skills.can_purchase(&"scientific_method"), "jetzt ist die zweite Stufe frei")
	_check(_skills.purchase(&"scientific_method"), "und laesst sich kaufen")

	# Der Effekt ist wirklich angekommen (Summe beider Wissens-Skills).
	var expected: float = 1.0 + basics.effect_value + _skills.get_data(&"scientific_method").effect_value
	_check(
		is_equal_approx(_progression_multiplier(), expected),
		"beide Wissens-Skills summieren sich im Multiplikator (%.3f vs %.3f)"
			% [_progression_multiplier(), expected]
	)


## Die Weiche Industrie gegen Ökologie ist endgültig (HT-141).
func _test_exclusive_branch() -> void:
	_check(_skills.purchase(&"trade_efficiency"), "Wirtschafts-Einstieg gekauft")
	_check(_skills.purchase(&"logistics"), "Logistiknetz gekauft")

	_check(_skills.can_purchase(&"heavy_industry"), "die Schwerindustrie ist offen")
	_check(_skills.can_purchase(&"green_economy"), "die Oekologische Wende ist offen")

	var growth_before: float = _population.growth_multiplier
	_check(_skills.purchase(&"heavy_industry"), "Schwerindustrie gekauft")

	# Die Gegenseite ist ab jetzt gesperrt – und bleibt es.
	_check(_skills.is_blocked(&"green_economy"), "die Oekologische Wende ist gesperrt")
	_check(
		_skills.blocking_skill(&"green_economy") == &"heavy_industry",
		"und nennt die Schwerindustrie als Grund"
	)
	_check(
		_skills.get_status(&"green_economy") == SkillLedger.Status.BLOCKED,
		"ihr Status ist BLOCKED (nicht bloss LOCKED)"
	)
	_check(not _skills.can_purchase(&"green_economy"), "sie laesst sich nicht kaufen")
	_check(not _skills.purchase(&"green_economy"), "auch ein direkter purchase() greift nicht")
	_check(
		is_equal_approx(_population.growth_multiplier, growth_before),
		"und ihr Effekt wurde nicht angewandt"
	)

	# Was hinter der gesperrten Seite hängt, bleibt ebenfalls unerreichbar.
	_check(
		not _skills.can_purchase(&"circular_economy"),
		"der Skill hinter der gesperrten Seite bleibt unerreichbar"
	)


## Ein Forschungsprojekt ist sofort bezahlt, aber noch nicht wirksam (HT-142).
func _test_research_start() -> void:
	var project := _skills.get_data(&"stock_exchange")
	var money_before: float = _game_state.money
	var income_before: float = _economy.income_multiplier

	_check(_skills.can_purchase(&"stock_exchange"), "der Boersenplatz ist kaufbar")
	_check(_skills.purchase(&"stock_exchange"), "und wird gestartet")

	_check(
		is_equal_approx(_game_state.money, money_before - project.cost_money),
		"die Geldkosten sind sofort weg"
	)
	_check(_skills.is_researching(&"stock_exchange"), "das Projekt laeuft")
	_check(not _skills.is_purchased(&"stock_exchange"), "es gilt noch nicht als gekauft")
	_check(
		_skills.get_status(&"stock_exchange") == SkillLedger.Status.RESEARCHING,
		"sein Status ist RESEARCHING"
	)
	_check(
		is_equal_approx(_economy.income_multiplier, income_before),
		"der Effekt greift noch nicht"
	)
	_check(
		not _skills.can_purchase(&"stock_exchange"),
		"ein laufendes Projekt laesst sich nicht doppelt starten"
	)

	# Frisch gestartet: fast die volle Laufzeit steht noch aus.
	_check(
		_skills.research_remaining_seconds(&"stock_exchange") > project.research_time - 5.0,
		"die Restzeit entspricht der Laufzeit"
	)
	_check(
		_skills.research_progress(&"stock_exchange") < 0.05,
		"der Fortschritt startet bei ~0 (ist %.3f)" % _skills.research_progress(&"stock_exchange")
	)


## Nach dem Laden eines Spielstands, dessen Fertigstellungs-Zeitpunkt vorbei ist,
## ist das Projekt fertig und sein Effekt aktiv (HT-142 × HT-92).
func _test_research_completed_offline() -> void:
	_check(
		not _skills.is_researching(&"stock_exchange"),
		"das zurueckdatierte Projekt laeuft nicht mehr"
	)
	_check(_skills.is_purchased(&"stock_exchange"), "es ist fertig")
	_check(
		_skills.get_status(&"stock_exchange") == SkillLedger.Status.PURCHASED,
		"sein Status ist PURCHASED"
	)

	var expected: float = 1.0
	for id in [&"trade_efficiency", &"logistics", &"heavy_industry", &"stock_exchange"]:
		expected += _skills.get_data(id).effect_value
	_check(
		is_equal_approx(_economy.income_multiplier, expected),
		"der Effekt des fertigen Projekts steckt im Einkommens-Multiplikator (%.3f vs %.3f)"
			% [_economy.income_multiplier, expected]
	)


## Die getroffene Weiche übersteht den Spielstand (HT-141).
func _test_blocked_skill_survives_save() -> void:
	_check(_skills.is_purchased(&"heavy_industry"), "die Schwerindustrie ist nach dem Laden gekauft")
	_check(_skills.is_blocked(&"green_economy"), "die Gegenseite ist nach dem Laden weiter gesperrt")
	_check(
		is_equal_approx(_population.growth_multiplier, 1.0),
		"und ihr Effekt ist nirgends eingerechnet"
	)


# --- Werkzeuge --------------------------------------------------------------

func _progression_multiplier() -> float:
	return (root.get_node("ProgressionManager") as ProgressionCore).knowledge_multiplier


## Rückt den Fertigstellungs-Zeitpunkt im Spielstand in die Vergangenheit – der
## einzige Weg, eine Laufzeit von Minuten im Test zu prüfen. Bewusst über die
## Datei, damit `capture_research()`/`restore_research()` mit im Test stecken.
func _backdate_research() -> void:
	var file := FileAccess.open(SaveLedger.SAVE_PATH, FileAccess.READ)
	_check(file != null, "Spielstand lesbar")
	if file == null:
		return
	var payload := SaveLedger.decode_payload(file.get_as_text())
	file.close()

	var research: Dictionary = payload.get("research", {})
	_check(research.has("stock_exchange"), "das laufende Projekt steht im Spielstand")
	for id in research:
		research[id] = Time.get_unix_time_from_system() - 1.0

	payload["research"] = research
	var out := FileAccess.open(SaveLedger.SAVE_PATH, FileAccess.WRITE)
	if out == null:
		return
	out.store_string(SaveLedger.encode_payload(payload))
	out.close()
