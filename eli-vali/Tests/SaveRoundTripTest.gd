extends SceneTree
## Round-Trip-Test des Spielstands (Epic HT-E20 / HT-77 + HT-78): speichern,
## Zustand verändern, laden – und prüfen, dass Grid, Gebäude-Level, Ressourcen,
## Einkommensrate, gekaufte Skills und das gewachsene Staatsgebiet (HT-116)
## wieder stimmen. Zusätzlich der Neustart
## (`SaveManager.new_game()`, HT-80) und dass die Leaderboard-Bestwerte (HT-86)
## sowohl das Laden als auch den Neustart überstehen.
##
## Ausführen:
##   Godot --headless --script res://Tests/SaveRoundTripTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Anders als SaveManagerTest (reine Serialisierung) läuft dies gegen die echte
## World.tscn samt Autoloads – der SaveManager baut das Grid also wirklich neu
## auf und stößt die Fach-Manager an. Gleiches Frame-Muster wie GameUiTest.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

const HOUSE_A: Vector2i = Vector2i(4, 4)
const HOUSE_B: Vector2i = Vector2i(5, 4)
const TOWN_HALL_CELL: Vector2i = Vector2i(9, 9)
const SKILL_ID: StringName = &"trade_efficiency"
## Ein Großprojekt im Bau (HT-132): sein Fertigstellungs-Zeitpunkt muss den
## Spielstand überstehen, sonst finge die Bauzeit beim Laden von vorne an.
const WONDER_ID: StringName = &"great_library"
const WONDER_CELL: Vector2i = Vector2i(4, 6)
## Ein gewachsenes Staatsgebiet (HT-116) samt einem Haus darauf: die Fläche folgt
## der Rathaus-Stufe und steht selbst nicht im Spielstand – sie muss beim Laden
## trotzdem vor den Gebäuden stehen, sonst fällt dieses Haus aus dem Grid.
const GROWN_TOWN_HALL_LEVEL: int = 5
const GROWN_HOUSE_CELL: Vector2i = Vector2i(2, 2)

var _failures: int = 0
var _frames: int = 0
var _phase: int = 0
var _phase_frame: int = 0

var _world: Node3D
var _controller: BuildController
var _game_state: GameState
var _grid: GridState
var _registry: BuildingCatalog
var _economy: EconomyLedger
var _skills: SkillLedger
var _save: SaveLedger
var _wonders: WonderLedger
var _construction: ConstructionLedger
var _stages: LandStageLedger
var _leaderboard: LeaderboardLedger
var _achievements: AchievementLedger
var _meta: MetaLedger
var _missions: MissionLedger

# Der Meta-Fortschritt des Spielers, so wie er vor dem Testlauf war. Er liegt in
# einer eigenen Datei (`user://meta.json`), und dieser Test schreibt hinein –
# also wird er am Ende wiederhergestellt. Ein Testlauf darf keinen echten
# Fortschritt kosten.
var _meta_before: Dictionary = {}
var _meta_points_before: int = 0

# Gewinn der Neugruendung: erwartet (Vorschau) und tatsaechlich gutgeschrieben.
var _founding_gain_expected: int = 0
var _founding_gain: int = 0

# Vor dem Speichern festgehaltene Sollwerte.
var _buildings_before: int = 0
var _level_before: int = 0
var _income_before: float = 0.0
var _money_before: float = 0.0
var _multiplier_before: float = 0.0
var _knowledge_before: float = 0.0
var _wonder_remaining_before: float = 0.0


func _initialize() -> void:
	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog
	_economy = root.get_node("EconomyManager") as EconomyLedger
	_skills = root.get_node("SkillManager") as SkillLedger
	_save = root.get_node("SaveManager") as SaveLedger
	_wonders = root.get_node("WonderManager") as WonderLedger
	_construction = root.get_node("ConstructionManager") as ConstructionLedger
	_stages = root.get_node("LandStageManager") as LandStageLedger
	_leaderboard = root.get_node("LeaderboardManager") as LeaderboardLedger
	_achievements = root.get_node("AchievementManager") as AchievementLedger
	_meta = root.get_node("MetaManager") as MetaLedger
	_missions = root.get_node("MissionManager") as MissionLedger

	_meta_before = _meta.capture_state()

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
			_setup_and_save()
			_perturb_and_load()
			_advance_phase()
		1:
			# Ein paar Frames warten: der Wiederaufbau räumt alte Knoten per
			# `queue_free()` ab.
			if _phase_frame < 3:
				return false
			_check_roundtrip_restored()
			# Verfassungspunkte (HT-121) müssen den Neustart überleben – deshalb
			# vorher welche gutschreiben.
			_meta_points_before = _meta.get_points() + 5
			_meta.earn_meta(5)
			_save.new_game()
			_advance_phase()
		2:
			if _phase_frame < 3:
				return false
			_check_new_game_reset()
			_check_meta_survives_new_game()
			_do_founding()
			_advance_phase()
		3:
			if _phase_frame < 3:
				return false
			_check_founding()
			_finish()

	return false


func _advance_phase() -> void:
	_phase += 1
	_phase_frame = 0


func _finish() -> void:
	_save.delete_save()
	# Den Meta-Fortschritt des Spielers zurücklegen, wie er vor dem Lauf war.
	_meta.restore_state(_meta_before)
	_meta.save_meta()
	if _failures == 0:
		print("SaveRoundTripTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("SaveRoundTripTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- Ablauf ---------------------------------------------------------------

## Baut ein kleines Beispiel-Layout auf, kauft einen Skill und schreibt den
## Spielstand.
func _setup_and_save() -> void:
	# Erfolg mit **Geld**-Belohnung an einer Wissens-Bedingung („Gelehrter Staat",
	# HT-E37: 500 Wissen -> +1000 Geld). Bewusst **vor** dem Geld-Wert unten, damit
	# seine Belohnung den Leaderboard-Bestwert nicht verschiebt. Dieser Erfolg
	# deckt die Doppel-Buchung beim Laden ab: `_apply_game_state()` setzt zuerst
	# das Geld und danach das Wissen – eine zu spät wiederhergestellte
	# Freischaltung würde die Belohnung also nach dem Geld-Wert buchen und ihn
	# verfälschen.
	_game_state.knowledge = 600.0
	_check(_achievements.is_unlocked(&"scholars"), "der Wissens-Erfolg ist freigeschaltet")

	_game_state.money = 100000.0
	# Der Leaderboard-Bestwert merkt sich dieses Maximum, auch wenn das Geld
	# unten fürs Bauen wieder sinkt (HT-86: ein Bestwert fällt nie).
	_check(
		is_equal_approx(_leaderboard.get_best(LeaderboardLedger.MONEY), 100000.0),
		"Leaderboard haelt den Geld-Bestwert fest (ist %.0f)" % _leaderboard.get_best(LeaderboardLedger.MONEY)
	)
	# Der Overall-Score (HT-87) haengt am Geld und zieht mit ihm nach.
	_check(
		_leaderboard.get_best(LeaderboardLedger.OVERALL) > 0.0,
		"der Overall-Bestwert zieht mit dem Geld-Rekord nach"
	)

	# Einmal früh speichern, damit der zweite Aufruf unten den bestehenden
	# Spielstand ersetzen muss (atomares Rename über eine vorhandene Datei).
	_check(_save.save_game(), "erster Spielstand geschrieben")

	var house := _registry.get_data(&"house")
	_check(house != null, "Gebaeudetyp 'house' im Katalog")
	if house == null:
		return

	_controller.start_placement(house)
	_controller.set_target_cell(HOUSE_A)
	_check(_controller.confirm_placement(), "erstes Haus gebaut")
	_controller.set_target_cell(HOUSE_B)
	_check(_controller.confirm_placement(), "zweites Haus gebaut")
	_controller.cancel_placement()
	# Seit HT-E33 hat jeder Bauschritt eine Bauzeit; im Test wird sie auf Zuruf
	# abgeschlossen, statt sie abzuwarten. Ohne das laege hier eine Baustelle,
	# die weder ausbaubar ist noch Kennwerte liefert.
	_construction.finish_all()

	# Ein Haus eine Stufe ausbauen – der Level muss den Spielstand überleben.
	_controller.select_building_at(HOUSE_A)
	_check(_controller.upgrade_selected(), "erstes Haus ausgebaut")
	_construction.finish_all()
	_controller.deselect()

	# Das Rathaus so weit ausbauen, dass das Staatsgebiet waechst (Epic HT-E29) –
	# und die neue Flaeche gleich bebauen. Je Schritt einmal fertigstellen: an
	# einem Gebäude laeuft immer nur ein Bau.
	_check(not _grid.is_active_cell(GROWN_HOUSE_CELL), "die neue Flaeche ist anfangs gesperrt")
	_controller.select_building_at(TOWN_HALL_CELL)
	for step in GROWN_TOWN_HALL_LEVEL - 1:
		_check(_controller.upgrade_selected(), "Rathaus auf Stufe %d ausgebaut" % (step + 2))
		_construction.finish_all()
	_controller.deselect()

	_check(
		_grid.get_active_area_size() > GridState.START_AREA_SIZE,
		"das Staatsgebiet ist mit dem Rathaus gewachsen (ist %d)" % _grid.get_active_area_size()
	)
	_check(_grid.is_active_cell(GROWN_HOUSE_CELL), "die neue Flaeche ist jetzt bebaubar")
	_controller.start_placement(house)
	_controller.set_target_cell(GROWN_HOUSE_CELL)
	_check(_controller.confirm_placement(), "Haus auf dem neuen Bauland gebaut")
	_controller.cancel_placement()
	_construction.finish_all()

	# Ein Großprojekt **im Bau** (HT-132) – bewusst als Letztes, damit es die
	# Fertigstellung oben nicht mitnimmt: sein laufender Bauschritt ist genau
	# das, was der Spielstand hier beweisen soll. Staatslevel 2 von Hand, weil
	# die reguläre Stufe erst über Einwohner käme.
	_game_state.state_level = 2
	var library := _registry.get_data(WONDER_ID)
	_check(library != null, "Grossprojekt '%s' im Katalog" % WONDER_ID)
	if library != null:
		_controller.start_placement(library)
		_controller.set_target_cell(WONDER_CELL)
		_check(_controller.confirm_placement(), "Grossprojekt platziert")
		_controller.cancel_placement()
		_wonder_remaining_before = _wonders.remaining_seconds(WONDER_ID)
		_check(_wonder_remaining_before > 0.0, "das Grossprojekt ist im Bau")

	# Skill direkt als gekauft setzen (die Kauf-API braucht Wissen; hier zählt
	# nur, dass der Effekt-Multiplikator den Round-Trip übersteht).
	_skills.restore_purchased([SKILL_ID])

	# Die 100000 Geld oben haben den Erfolg „Volle Kasse" (HT-E37) ausgeloest und
	# seine Wissens-Belohnung gebucht. Genau der Fall, der beim Laden nicht ein
	# zweites Mal passieren darf: seine Bedingung ist danach weiterhin erfuellt.
	_check(
		_achievements.is_unlocked(&"full_treasury"),
		"der Geld-Erfolg ist durch die 100000 freigeschaltet"
	)

	_buildings_before = _grid.get_all_buildings().size()
	_level_before = _building_level(HOUSE_A)
	_income_before = _economy.income_per_minute
	_money_before = _game_state.money
	_multiplier_before = _economy.income_multiplier
	_knowledge_before = _game_state.knowledge

	_check(
		_buildings_before == 5,
		"Rathaus + 3 Haeuser + Grossprojekt stehen (ist %d)" % _buildings_before
	)
	_check(_level_before == 2, "das ausgebaute Haus ist auf Stufe 2 (ist %d)" % _level_before)
	_check(_multiplier_before > 1.0, "der Skill hebt den Einkommens-Multiplikator (ist %.3f)" % _multiplier_before)

	_check(_save.save_game(), "Spielstand geschrieben")
	_check(_save.has_save(), "Spielstand liegt vor")


## Verändert den Zustand kräftig und lädt dann den Spielstand zurück.
func _perturb_and_load() -> void:
	_game_state.money = 7.0
	_skills.restore_purchased([])
	_controller.select_building_at(HOUSE_B)
	_check(_controller.demolish_selected(), "zweites Haus abgerissen (Stoerung)")
	_controller.deselect()

	_check(_grid.get_all_buildings().size() == 4, "nach der Stoerung stehen nur noch 4 Gebaeude")
	_check(not _skills.is_purchased(SKILL_ID), "nach der Stoerung ist der Skill weg")

	# Der Ledger merkt sich seit HT-E33 nur noch, welche Großprojekte **fertig**
	# sind – die laufende Bauzeit gehört dem Gebäude. Gestört wird darum genau
	# das: nach dem Laden muss beides wieder stimmen.
	_wonders.reset()
	_check(
		not _wonders.is_completed(WONDER_ID),
		"nach der Stoerung gilt kein Grossprojekt als fertig"
	)

	# Das Staatsgebiet zurueck auf die Startflaeche (HT-116): so wie es in einem
	# frischen Prozess waere, der den Spielstand noch nicht gelesen hat.
	_stages.restore_for_town_hall_level(1)
	_check(
		_grid.get_active_area_size() == GridState.START_AREA_SIZE,
		"nach der Stoerung gilt wieder die Startflaeche"
	)
	_check(not _grid.is_active_cell(GROWN_HOUSE_CELL), "und die neue Flaeche ist gesperrt")

	# Freischaltungen zuletzt leeren, direkt vor dem Laden: im echten Spiel wird
	# ein Spielstand in einem **frischen Prozess** geladen, der noch keinen Erfolg
	# kennt. Wuerde davor noch irgendetwas den Zustand anfassen (der Abriss oben
	# etwa), liefe die Erfolgs-Pruefung sofort wieder an und die Doppel-Buchung
	# beim Laden koennte gar nicht mehr auftreten.
	_achievements.restore_state([])
	_check(
		not _achievements.is_unlocked(&"full_treasury")
		and not _achievements.is_unlocked(&"scholars"),
		"nach der Stoerung kennt der AchievementManager keine Freischaltung"
	)

	_check(_save.load_game(), "Spielstand geladen")


func _check_roundtrip_restored() -> void:
	_check(
		_grid.get_all_buildings().size() == _buildings_before,
		"nach dem Laden stehen wieder %d Gebaeude (ist %d)"
			% [_buildings_before, _grid.get_all_buildings().size()]
	)
	_check(_building_level(HOUSE_A) == _level_before, "das Haus ist wieder auf Stufe %d" % _level_before)
	_check(not _grid.is_free(HOUSE_B), "das abgerissene Haus ist wieder da")

	# Rathaus als 2x2: seine vier Zellen sind belegt.
	var town_hall_cells := 0
	for cell in [Vector2i(9, 9), Vector2i(10, 9), Vector2i(9, 10), Vector2i(10, 10)]:
		if not _grid.is_free(cell):
			town_hall_cells += 1
	_check(town_hall_cells == 4, "das Rathaus belegt wieder 2x2 Zellen (ist %d)" % town_hall_cells)

	_check(is_equal_approx(_game_state.money, _money_before), "das Geld ist wiederhergestellt")
	_check(
		is_equal_approx(_economy.income_per_minute, _income_before),
		"die Einkommensrate ist wiederhergestellt (%.3f vs %.3f)"
			% [_economy.income_per_minute, _income_before]
	)
	# Großprojekt (HT-132): es steht wieder als Baustelle da, und zwar mit der
	# Restzeit von vorhin – gespeichert wird der absolute Fertigstellungs-
	# Zeitpunkt, nicht die Restzeit, also darf der Ladevorgang die Uhr nicht
	# zurueckdrehen. Ein paar Sekunden Toleranz: zwischen Speichern und Laden
	# vergeht echte Zeit.
	_check(_wonders.is_building(WONDER_ID), "das Grossprojekt ist wieder im Bau")
	_check(
		absf(_wonders.remaining_seconds(WONDER_ID) - _wonder_remaining_before) < 5.0,
		"seine Restzeit stimmt noch (%.1f vs %.1f)"
			% [_wonders.remaining_seconds(WONDER_ID), _wonder_remaining_before]
	)
	var wonder_building := _grid.get_building(WONDER_CELL) as Building
	_check(
		wonder_building != null and wonder_building.is_under_construction(),
		"es steht als Baustelle in der Welt"
	)

	# Staatsgebiet (HT-116): die Flaeche ist wieder da – abgeleitet aus der
	# Rathaus-Stufe im Spielstand – und das Haus darauf steht wieder. Genau die
	# Reihenfolge, die `load_game()` einhalten muss.
	_check(
		_grid.get_active_area_size() > GridState.START_AREA_SIZE,
		"das gewachsene Staatsgebiet ist wiederhergestellt (ist %d)" % _grid.get_active_area_size()
	)
	_check(_grid.is_active_cell(GROWN_HOUSE_CELL), "die neue Flaeche ist wieder bebaubar")
	_check(
		_grid.get_building(GROWN_HOUSE_CELL) != null,
		"das Haus auf dem neuen Bauland steht wieder"
	)

	_check(_skills.is_purchased(SKILL_ID), "der gekaufte Skill ist wiederhergestellt")
	_check(
		is_equal_approx(_economy.income_multiplier, _multiplier_before),
		"der Einkommens-Multiplikator stimmt wieder (%.3f vs %.3f)"
			% [_economy.income_multiplier, _multiplier_before]
	)
	_check(
		is_equal_approx(_leaderboard.get_best(LeaderboardLedger.MONEY), 100000.0),
		"der Leaderboard-Geld-Bestwert ist nach dem Laden wiederhergestellt (ist %.0f)"
			% _leaderboard.get_best(LeaderboardLedger.MONEY)
	)

	# Erfolge (HT-E37): die Freischaltung ist wieder da – und die Belohnung wurde
	# **nicht** erneut gebucht. Deshalb steht das Wissen genau wie vorher; sonst
	# waeren die 100 Wissen des Erfolgs ein zweites Mal draufgekommen.
	_check(
		_achievements.is_unlocked(&"full_treasury")
		and _achievements.is_unlocked(&"scholars"),
		"die Erfolgs-Freischaltungen sind nach dem Laden wiederhergestellt"
	)
	_check(
		is_equal_approx(_game_state.knowledge, _knowledge_before),
		"das Laden bucht die Wissens-Belohnung nicht erneut (%.1f vs %.1f)"
			% [_game_state.knowledge, _knowledge_before]
	)
	# Die Geld-Prüfung oben ("das Geld ist wiederhergestellt") ist die zweite
	# Hälfte davon: eine erneut gebuchte Geld-Belohnung würde sie reißen.


func _check_new_game_reset() -> void:
	_check(
		_grid.get_all_buildings().size() == 1,
		"nach 'Neues Spiel' steht nur noch das Rathaus (ist %d)" % _grid.get_all_buildings().size()
	)
	_check(not _grid.is_free(TOWN_HALL_CELL), "das Start-Rathaus steht wieder in der Mitte")
	_check(_grid.is_free(HOUSE_A), "die alten Haeuser sind weg")
	_check(_grid.is_free(WONDER_CELL), "das Grossprojekt ist weg")
	_check(
		not _wonders.is_placed(WONDER_ID),
		"'Neues Spiel' laesst das Grossprojekt neu bauen"
	)
	_check(is_equal_approx(_game_state.money, GameState.START_MONEY), "das Geld ist auf dem Startwert")
	# Staatsgebiet (HT-116): eine Neugruendung faengt wieder auf der Startflaeche
	# an – das neue Rathaus steht auf Stufe 1.
	_check(
		_grid.get_active_area_size() == GridState.START_AREA_SIZE,
		"'Neues Spiel' setzt das Staatsgebiet zurueck (ist %d)" % _grid.get_active_area_size()
	)
	_check(not _grid.is_active_cell(GROWN_HOUSE_CELL), "die Erweiterung ist wieder gesperrt")
	_check(not _skills.is_purchased(SKILL_ID), "nach 'Neues Spiel' ist kein Skill gekauft")
	_check(is_equal_approx(_economy.income_multiplier, 1.0), "der Einkommens-Multiplikator ist wieder neutral")
	_check(not _save.has_save(), "'Neues Spiel' hat den Spielstand geloescht")
	_check(
		is_equal_approx(_leaderboard.get_best(LeaderboardLedger.MONEY), 100000.0),
		"'Neues Spiel' loescht den Leaderboard-Bestwert nicht (ist %.0f)"
			% _leaderboard.get_best(LeaderboardLedger.MONEY)
	)
	# Erfolge sind wie die Bestwerte Meta-Fortschritt: eine Neugruendung kostet
	# keine Auszeichnung (HT-145).
	_check(
		_achievements.is_unlocked(&"full_treasury"),
		"'Neues Spiel' loescht die Erfolgs-Freischaltung nicht"
	)


func _building_level(cell: Vector2i) -> int:
	var building := _grid.get_building(cell) as Building
	if building == null or building.data == null:
		return 0
	return building.data.level


# --- Meta-Fortschritt & Neugruendung (Epic HT-E31) --------------------------

## Verfassungspunkte und die laufenden Auftraege nach einem "Neues Spiel":
## die Punkte gehoeren dem Spieler und bleiben, der Auftrags-Fortschritt gehoert
## dem aufgegebenen Staat und faengt von vorne an.
func _check_meta_survives_new_game() -> void:
	_check(
		_meta.get_points() == _meta_points_before,
		"'Neues Spiel' laesst die Verfassungspunkte stehen (%d statt %d)"
			% [_meta.get_points(), _meta_points_before]
	)
	_check(_meta.has_meta_file(), "der Meta-Fortschritt liegt in einer eigenen Datei")
	_check(
		not _missions.get_active().is_empty(),
		"nach 'Neues Spiel' laufen wieder Auftraege"
	)
	for id in _missions.get_active():
		_check(
			not _missions.is_completed(id) and is_zero_approx(_missions.held_seconds(id)),
			"der Auftrags-Fortschritt von '%s' faengt von vorne an" % id
		)


## Fuehrt eine Neugruendung aus einem Staat aus, der genug Score fuer Punkte
## hat. Der Gewinn wird vor dem Reset berechnet, die Pruefung folgt im naechsten
## Frame (der Wiederaufbau braucht ihn).
func _do_founding() -> void:
	_game_state.money = 120000.0
	_meta_points_before = _meta.get_points()
	_founding_gain_expected = _meta.preview_gain()
	_check(
		_founding_gain_expected > 0,
		"ein grosser Staat bringt Verfassungspunkte (%d)" % _founding_gain_expected
	)
	_founding_gain = _meta.found_new_state()


## Nach der Neugruendung: der Gewinn ist genau einmal gutgeschrieben und der
## Staat steht wieder am Anfang.
func _check_founding() -> void:
	_check(
		_founding_gain == _founding_gain_expected,
		"die Neugruendung schreibt den vorher gezeigten Gewinn gut (%d statt %d)"
			% [_founding_gain, _founding_gain_expected]
	)
	_check(
		_meta.get_points() == _meta_points_before + _founding_gain,
		"die Punkte sind genau einmal gutgeschrieben (%d statt %d)"
			% [_meta.get_points(), _meta_points_before + _founding_gain]
	)
	_check(
		is_equal_approx(_game_state.money, GameState.START_MONEY),
		"nach der Neugruendung steht das Geld auf dem Startwert (ist %.0f)" % _game_state.money
	)
	_check(not _save.has_save(), "die Neugruendung hat den Spielstand geloescht")
	_check(_meta.get_foundings() > 0, "die Neugruendung ist gezaehlt")

	# Und ein zweiter Aufruf brächte nichts mehr: der Score ist zurueck auf
	# Startniveau.
	_check(
		_meta.preview_gain() == 0,
		"ein frisch gegruendeter Staat bringt sofort keine Punkte mehr"
	)
