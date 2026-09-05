extends SceneTree
## Großprojekte / Wonders (Epic HT-E33 / HT-129 – HT-132).
##
## Ausführen:
##   Godot --headless --script res://Tests/WonderTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile, gleiches Muster wie `SkillResearchTest`:
##  1. **Reine Helfer** ohne Szenenbaum: Restzeit und Fertig-Prüfung, Bauzeit,
##     Freischalt-Bedingung und die beiden Textbausteine der `WonderData` sowie
##     die Modifikator-Buchhaltung (`EffectTotals`).
##  2. **Die echte `World.tscn`** samt Autoloads: ein Wonder wird wirklich
##     platziert, steht als Baustelle da, gibt es nur einmal, wird über einen
##     **zurückdatierten** Fertigstellungs-Zeitpunkt fertig (das ist zugleich der
##     Offline-Fall) und überlebt mit seiner Wirkung den Spielstand.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

const LIBRARY: StringName = &"great_library"
const EXCHANGE: StringName = &"trade_exchange"

## Freie Ecken des Start-Baulands (HT-112) – weit weg vom Rathaus in der Mitte.
const LIBRARY_CELL: Vector2i = Vector2i(4, 4)
const SECOND_CELL: Vector2i = Vector2i(4, 9)

var _failures: int = 0
var _frames: int = 0
var _phase: int = 0
var _phase_frame: int = 0

var _world: Node3D
var _controller: BuildController
var _game_state: GameState
var _grid: GridState
var _wonders: WonderLedger
var _progression: ProgressionCore
var _save: SaveLedger


func _initialize() -> void:
	_test_pure_helpers()

	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_wonders = root.get_node("WonderManager") as WonderLedger
	_progression = root.get_node("ProgressionManager") as ProgressionCore
	_save = root.get_node("SaveManager") as SaveLedger

	# Sauberer Start – ein Spielstand aus einem früheren Lauf darf nicht stören.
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
			_controller = _world.get_node("BuildController") as BuildController
			_test_catalog()
			_test_placement()
			_advance_phase()
		1:
			_test_completion()
			_test_save_roundtrip()
			_advance_phase()
		2:
			if _phase_frame < 3:
				return false
			_test_restored()
			_save.new_game()
			_advance_phase()
		3:
			if _phase_frame < 3:
				return false
			_test_new_game()
			_finish()

	return false


func _advance_phase() -> void:
	_phase += 1
	_phase_frame = 0


func _finish() -> void:
	_save.delete_save()
	if _failures == 0:
		print("WonderTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("WonderTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- 1. Reine Helfer --------------------------------------------------------

func _test_pure_helpers() -> void:
	_test_time_helpers()
	_test_condition_helpers()
	_test_text_helpers()
	_test_effect_totals()


## Restzeit und Fertig-Prüfung – die beiden Rechnungen, auf denen die ganze
## Bauzeit steht (HT-129).
func _test_time_helpers() -> void:
	_check(
		is_equal_approx(WonderData.remaining_seconds(100.0, 60.0), 40.0),
		"Restzeit ist die Differenz zum Fertigstellungs-Zeitpunkt"
	)
	_check(
		is_equal_approx(WonderData.remaining_seconds(100.0, 500.0), 0.0),
		"eine abgelaufene Bauzeit hat keine negative Restzeit"
	)
	_check(not WonderData.is_complete(100.0, 99.9), "kurz davor ist noch nicht fertig")
	_check(WonderData.is_complete(100.0, 100.0), "genau auf dem Zeitpunkt ist fertig")
	_check(
		not WonderData.is_complete(0.0, 1_700_000_000.0),
		"ein nie gestarteter Bau (Zeitpunkt 0) gilt nicht als fertig"
	)

	var data := WonderData.new()
	data.build_time_minutes = 10.0
	_check(is_equal_approx(data.build_seconds(), 600.0), "10 Minuten Bauzeit sind 600 Sekunden")
	data.build_time_minutes = -5.0
	_check(is_equal_approx(data.build_seconds(), 0.0), "eine negative Bauzeit zaehlt als keine")


## Die Freischalt-Bedingung nutzt die Bedingungs-Sprache der Erfolge – geprüft
## wird beides zusammen: der gemessene Wert und die Antwort der `WonderData`.
func _test_condition_helpers() -> void:
	var data := WonderData.new()
	data.unlock_condition = AchievementLedger.CONDITION_POPULATION
	data.unlock_threshold = 250.0

	var half := {AchievementLedger.CONDITION_POPULATION: 100.0}
	var full := {AchievementLedger.CONDITION_POPULATION: 250.0}

	_check(not data.condition_met(half), "100 von 250 Einwohnern erfuellt die Bedingung nicht")
	_check(data.condition_met(full), "250 von 250 Einwohnern erfuellt sie")
	_check(
		is_equal_approx(data.condition_progress(half), 0.4),
		"der Fortschritt ist der Anteil an der Schwelle (ist %.2f)" % data.condition_progress(half)
	)
	_check(
		is_equal_approx(data.condition_progress({}), 0.0),
		"ohne gemessenen Wert steht der Fortschritt bei 0"
	)

	var open := WonderData.new()
	_check(open.condition_met({}), "ohne Bedingung ist ein Wonder von Anfang an offen")
	_check(is_equal_approx(open.condition_progress({}), 1.0), "ohne Bedingung ist der Balken voll")

	# Die Gebäudetyp-Bedingung zählt aus einer eigenen Tabelle im Zustand.
	var counts := {AchievementLedger.STAT_BUILDING_COUNTS: {&"school": 3}}
	_check(
		is_equal_approx(
			AchievementLedger.measure_condition(
				AchievementLedger.CONDITION_BUILDING_TYPE, &"school", counts
			), 3.0
		),
		"die Gebaeudetyp-Bedingung misst die Anzahl dieses Typs"
	)
	_check(
		is_equal_approx(
			AchievementLedger.measure_condition(&"gibt_es_nicht", &"", counts), 0.0
		),
		"eine unbekannte Bedingung misst 0 statt zu krachen"
	)


## Beide Sätze, die eine Zeile im Panel trägt: was es bewirkt und was noch fehlt.
func _test_text_helpers() -> void:
	var data := WonderData.new()
	data.unlock_level = 3
	data.unlock_condition = AchievementLedger.CONDITION_POPULATION
	data.unlock_threshold = 250.0
	_check(
		data.unlock_text() == "Staatslevel 3, 250 Einwohner",
		"die Freischalt-Bedingung nennt Level und Bedingung (ist '%s')" % data.unlock_text()
	)

	var open := WonderData.new()
	_check(open.unlock_text().is_empty(), "ohne Bedingung bleibt der Satz leer")

	var income := EffectData.new()
	income.effect_type = SkillEffects.INCOME_MULTIPLIER
	income.effect_value = 0.2
	var research := EffectData.new()
	research.effect_type = SkillEffects.RESEARCH_TIME_MULTIPLIER
	research.effect_value = -0.15
	data.effects = [income, research]
	_check(
		data.effect_text() == "+20 %% Einkommen, %s15 %% Forschungszeit" % UiFormat.MINUS,
		"die Wirkung wird wie auf einer Skill-Karte geschrieben (ist '%s')" % data.effect_text()
	)
	_check(WonderData.new().effect_text().is_empty(), "ohne Effekte bleibt der Wirkungs-Satz leer")


## Die Buchhaltung, die Skills und Wonders gemeinsam nutzen.
func _test_effect_totals() -> void:
	var totals := EffectTotals.new()
	_check(totals.is_empty(), "eine frische Buchhaltung ist leer")
	_check(is_equal_approx(totals.total(SkillEffects.INCOME_MULTIPLIER), 0.0), "nichts gebucht -> 0")

	totals.add(SkillEffects.INCOME_MULTIPLIER, &"", 0.1)
	totals.add(SkillEffects.INCOME_MULTIPLIER, &"", 0.2)
	_check(
		is_equal_approx(totals.total(SkillEffects.INCOME_MULTIPLIER), 0.3),
		"zwei Buchungen desselben Effekts addieren sich"
	)

	totals.add(SkillEffects.SYNERGY_RANGE_BONUS, &"hospital", 1.0)
	_check(
		totals.targets(SkillEffects.SYNERGY_RANGE_BONUS) == [&"hospital"],
		"zielgerichtete Effekte kommen mit ihrem Ziel zurueck"
	)
	_check(
		totals.targets(SkillEffects.INCOME_MULTIPLIER).is_empty(),
		"der staatsweite Eintrag zaehlt nicht als Ziel"
	)
	_check(
		totals.cells_by_target(SkillEffects.SYNERGY_RANGE_BONUS) == {&"hospital": 1},
		"die Reichweiten-Tabelle steht in ganzen Zellen da"
	)

	totals.clear()
	_check(totals.is_empty(), "nach dem Zuruecksetzen ist die Buchhaltung wieder leer")


# --- 2. Die echte Welt ------------------------------------------------------

## Wonders liegen im Katalog, aber nicht im Baukatalog (HT-129/HT-131).
func _test_catalog() -> void:
	var registry := root.get_node("BuildingRegistry") as BuildingCatalog
	_check(_wonders.count() == 3, "es gibt 3 Platzhalter-Wonders (sind %d)" % _wonders.count())
	_check(registry.has(LIBRARY), "der Katalog kennt das Wonder ueber seine id")

	for data in registry.get_all():
		_check(not (data is WonderData), "kein Wonder in der Gebaeude-Liste ('%s')" % data.id)

	for data in _wonders.get_all():
		_check(data.unique, "'%s' ist einzigartig" % data.id)
		_check(not data.player_buildable, "'%s' steht nicht im Baukatalog" % data.id)
		_check(data.build_seconds() > 0.0, "'%s' hat eine Bauzeit" % data.id)
		_check(not data.effects.is_empty(), "'%s' hat mindestens eine Wirkung" % data.id)
		_check(not data.effect_text().is_empty(), "'%s' kann seine Wirkung sagen" % data.id)
		_check(not data.unlock_text().is_empty(), "'%s' nennt seine Bedingung" % data.id)
		for effect in data.effects:
			_check(
				SkillEffects.is_known(effect.effect_type),
				"'%s' nutzt den bekannten Effekt '%s'" % [data.id, effect.effect_type]
			)


## Platzieren: Baustelle statt Modell, Wirkung noch nicht aktiv, und nur einmal.
func _test_placement() -> void:
	_game_state.money = 100000.0
	_game_state.knowledge = 600.0
	_game_state.state_level = 2

	_check(_wonders.is_unlocked(LIBRARY), "600 Wissen schalten die Bibliothek frei")
	_check(
		not _wonders.is_unlocked(EXCHANGE),
		"die Handelsboerse bleibt ohne 250 Einwohner gesperrt"
	)

	var library := _wonders.get_data(LIBRARY)
	_check(library != null, "die Bibliothek liegt im Katalog")
	if library == null:
		return

	_check(
		WonderPanel.is_available(library, _wonders, _game_state.state_level),
		"das Panel bietet die Bibliothek an"
	)
	_check(
		not WonderPanel.is_available(_wonders.get_data(EXCHANGE), _wonders, _game_state.state_level),
		"das Panel bietet die gesperrte Handelsboerse nicht an"
	)

	_controller.start_placement(library)
	_controller.set_target_cell(LIBRARY_CELL)
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_OK,
		"die freie Ecke nimmt die Bibliothek auf"
	)
	_check(_controller.confirm_placement(), "die Bibliothek ist platziert")

	# Einzigartig: ein zweiter Bau prallt mit eigenem Grund ab.
	_controller.set_target_cell(SECOND_CELL)
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_BUILT,
		"ein zweites Exemplar ist gesperrt (ist '%s')" % _controller.get_placement_status()
	)
	_controller.cancel_placement()

	var building := _grid.get_building(LIBRARY_CELL) as Building
	_check(building != null, "die Bibliothek steht im Grid")
	_check(building != null and building.is_under_construction(), "sie steht als Baustelle da")
	_check(_wonders.is_building(LIBRARY), "der Manager fuehrt sie als laufenden Bau")
	_check(not _wonders.is_completed(LIBRARY), "sie ist noch nicht fertig")
	_check(_wonders.remaining_seconds(LIBRARY) > 0.0, "sie hat eine Restzeit")
	_check(
		is_equal_approx(StateEffects.total(SkillEffects.KNOWLEDGE_MULTIPLIER), 0.0),
		"waehrend der Bauzeit wirkt noch nichts"
	)
	# 2x2: alle vier Zellen sind belegt.
	var cells := 0
	for cell in GridState.cells_in_area(LIBRARY_CELL, library.get_footprint()):
		if not _grid.is_free(cell):
			cells += 1
	_check(cells == 4, "die Bibliothek belegt 2x2 Zellen (sind %d)" % cells)


## Fertigstellung: das Gebäude schließt seinen Bauschritt ab (HT-E33) und meldet
## das – erst dadurch wird das Großprojekt wirksam. Im Test auf Zuruf statt nach
## zehn Minuten; im Spiel geht der Sekunden-Takt genau denselben Weg, und ein
## während der Abwesenheit abgelaufener Bau ebenfalls (er ist beim Laden fällig).
func _test_completion() -> void:
	var building := _grid.get_building(LIBRARY_CELL) as Building
	_check(building != null, "die Baustelle steht noch")
	if building == null:
		return
	building.finish_construction()

	_check(_wonders.is_completed(LIBRARY), "der abgeschlossene Bau ist fertig")
	_check(not _wonders.is_building(LIBRARY), "er laeuft nicht mehr")
	_check(is_equal_approx(_wonders.progress(LIBRARY), 1.0), "sein Fortschritt steht auf voll")
	_check(
		not building.is_under_construction(),
		"die Baustelle ist zum fertigen Gebaeude geworden"
	)
	_check(
		is_equal_approx(StateEffects.total(SkillEffects.KNOWLEDGE_MULTIPLIER), 0.25),
		"die Wissens-Wirkung ist jetzt aktiv (ist %.2f)"
			% StateEffects.total(SkillEffects.KNOWLEDGE_MULTIPLIER)
	)
	_check(
		is_equal_approx(_progression.knowledge_multiplier, 1.25),
		"sie ist im ProgressionManager angekommen (ist %.2f)" % _progression.knowledge_multiplier
	)
	_check(
		StateEffects.total(SkillEffects.RESEARCH_TIME_MULTIPLIER) < 0.0,
		"der zweite Effekt derselben Wonder wirkt ebenfalls"
	)


## Der Wonder-Zustand gehört in den Spielstand (HT-132).
func _test_save_roundtrip() -> void:
	_check(_save.save_game(), "Spielstand geschrieben")

	# Kräftig stören: kein Wonder mehr, keine Wirkung mehr.
	_wonders.reset()
	_check(not _wonders.is_completed(LIBRARY), "nach der Stoerung ist die Bibliothek weg")
	_check(
		is_equal_approx(_progression.knowledge_multiplier, 1.0),
		"nach der Stoerung ist der Multiplikator wieder neutral"
	)

	_check(_save.load_game(), "Spielstand geladen")


func _test_restored() -> void:
	_check(_wonders.is_completed(LIBRARY), "die fertige Bibliothek ist wiederhergestellt")
	_check(
		is_equal_approx(_progression.knowledge_multiplier, 1.25),
		"ihre Wirkung ist wieder aktiv (ist %.2f)" % _progression.knowledge_multiplier
	)
	var building := _grid.get_building(LIBRARY_CELL) as Building
	_check(building != null, "sie steht nach dem Laden wieder im Grid")
	_check(
		building != null and not building.is_under_construction(),
		"und zwar fertig, nicht als Baustelle"
	)


## Anders als Erfolge und Bestwerte ist ein Wonder Fortschritt **dieses**
## Staates: eine Neugruendung faengt ohne es an.
func _test_new_game() -> void:
	_check(not _wonders.is_completed(LIBRARY), "'Neues Spiel' loescht die fertige Bibliothek")
	_check(not _wonders.is_placed(LIBRARY), "danach laesst sie sich neu bauen")
	_check(
		is_equal_approx(_progression.knowledge_multiplier, 1.0),
		"und ihre Wirkung ist weg (ist %.2f)" % _progression.knowledge_multiplier
	)
	_check(_grid.is_free(LIBRARY_CELL), "ihre Zellen sind wieder frei")
