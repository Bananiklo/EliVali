extends SceneTree
## End-to-End-Test des Offline-Fortschritts (Epic HT-E25 / HT-92 + HT-93).
##
## Ausführen:
##   Godot --headless --path . --script res://Tests/OfflineProgressTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Anders als `SaveManagerTest` (reine Rechnung) läuft dies gegen die echte
## `World.tscn` samt Autoloads: es baut einen kleinen Staat, speichert, **datiert
## den Spielstand von Hand zurück** und lädt ihn wieder. Nur so lässt sich eine
## Abwesenheit prüfen, ohne im Test wirklich zu warten. Gleiches Frame-Muster wie
## `SaveRoundTripTest`.
##
## Geprüft werden die drei Dinge, die im Betrieb schiefgehen können: dass die
## verstrichene Zeit ankommt, dass der Ertrag an den richtigen Stellen
## gutgeschrieben wird – und dass die Bevölkerung dabei nicht über die
## Wohnkapazität hinausläuft.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

# Ein kleiner Staat mit allen drei Ertragsquellen: Wohnraum (Zuzug), Büro
# (Einkommen) und Schule (Wissen). Alle Zellen liegen im Start-Bauland (HT-112),
# weit weg vom Rathaus (2×2 mittig).
const HOUSE_A: Vector2i = Vector2i(4, 4)
const HOUSE_B: Vector2i = Vector2i(5, 4)
const OFFICE_CELL: Vector2i = Vector2i(4, 6)
const SCHOOL_CELL: Vector2i = Vector2i(6, 4)

## Simulierte Abwesenheit: deutlich über der Berichtsschwelle, deutlich unter dem
## Cap – so lässt sich beides getrennt prüfen.
const AWAY_SECONDS: float = 2.0 * 3600.0

## Toleranz beim Vergleich der Abwesenheit: zwischen dem Zurückdatieren und dem
## Laden vergehen echte Millisekunden.
const SECONDS_TOLERANCE: float = 30.0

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
var _population: PopulationRegister
var _progression: ProgressionCore
var _save: SaveLedger

# Zustand zum Zeitpunkt des Speicherns – die Messlatte für den Offline-Ertrag.
var _money_saved: float = 0.0
var _population_saved: int = 0
var _knowledge_saved: float = 0.0
var _capacity_saved: int = 0


func _initialize() -> void:
	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog
	_economy = root.get_node("EconomyManager") as EconomyLedger
	_population = root.get_node("PopulationManager") as PopulationRegister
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
			_check(
				is_equal_approx(_save.get_last_offline_seconds(), 0.0),
				"ohne Spielstand keine Abwesenheit"
			)
			_setup_and_save()
			_advance_phase()
		1:
			if _phase_frame < 3:
				return false
			_backdate_save(AWAY_SECONDS)
			_check(_save.load_game(), "zurueckdatierter Spielstand geladen")
			_advance_phase()
		2:
			if _phase_frame < 3:
				return false
			_check_offline_gain()
			_check_report_reaches_the_ui()
			_backdate_save(100.0 * 24.0 * 3600.0) # 100 Tage
			_check(_save.load_game(), "uralter Spielstand geladen")
			_advance_phase()
		3:
			if _phase_frame < 3:
				return false
			_check_cap()
			_finish()

	return false


func _advance_phase() -> void:
	_phase += 1
	_phase_frame = 0


func _finish() -> void:
	_save.delete_save()
	if _failures == 0:
		print("OfflineProgressTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("OfflineProgressTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- Ablauf ---------------------------------------------------------------

## Baut Wohnraum, Büro und Schule und schreibt den Spielstand.
func _setup_and_save() -> void:
	_game_state.money = 100000.0
	# Die Schule ist erst ab Staatslevel 2 freigeschaltet (`unlock_level`); hier
	# zählt nur ihre Wissensrate, nicht der Weg dorthin.
	_game_state.state_level = 2

	_build(&"house", HOUSE_A)
	_build(&"house", HOUSE_B)
	_build(&"office", OFFICE_CELL)
	_build(&"school", SCHOOL_CELL)

	_check(_economy.get_total_income_per_minute() > 0.0, "der Staat wirft Geld ab")
	_check(_progression.knowledge_per_minute > 0.0, "die Schule wirft Wissen ab")
	_check(_population.housing_capacity > 0, "die Haeuser liefern Wohnraum")
	_check(_population.get_growth_rate_per_minute() > 0.0, "es zieht jemand zu")

	_check_external_population_write_is_respected()

	_money_saved = _game_state.money
	_population_saved = _game_state.population
	_knowledge_saved = _game_state.knowledge
	_capacity_saved = _population.housing_capacity

	_check(_save.save_game(), "Spielstand geschrieben")


## Der Offline-Zuzug rechnet ab dem **aktuellen** Stand weiter, auch wenn den
## jemand von außen gesetzt hat (genau das macht das Laden eines Spielstands).
## Ohne diesen Abgleich würde der Zuzug vom internen Altstand weiterrechnen und
## die geladene Bevölkerung beim ersten Schritt überschreiben.
func _check_external_population_write_is_respected() -> void:
	var planted: int = 5
	_game_state.population = planted

	var gain: int = _population.apply_offline_growth(1.0, 1.0)
	_check(gain >= 0, "ein Offline-Schritt kostet nie Einwohner (ist %d)" % gain)
	_check(
		_game_state.population >= planted,
		"der von aussen gesetzte Stand bleibt erhalten (%d, gesetzt war %d)"
			% [_game_state.population, planted]
	)


## Prüft den Ertrag nach dem Laden eines um `AWAY_SECONDS` zurückdatierten
## Spielstands.
func _check_offline_gain() -> void:
	var seconds: float = _save.get_last_offline_seconds()
	_check(
		absf(seconds - AWAY_SECONDS) <= SECONDS_TOLERANCE,
		"Abwesenheit von rund %.0f s erkannt (ist %.0f)" % [AWAY_SECONDS, seconds]
	)

	var report: Dictionary = _save.get_last_offline_report()
	_check(
		is_equal_approx(float(report.get("seconds", -1.0)), seconds),
		"der Bericht nennt dieselbe Abwesenheit"
	)

	# Der Wiederaufbau leert das Grid kurzzeitig – die geladene Bevölkerung darf
	# das nicht kosten (sonst startet der Offline-Zuzug bei 0).
	_check(
		_game_state.population >= _population_saved,
		"die gespeicherte Bevoelkerung ueberlebt den Wiederaufbau (%d, gespeichert war %d)"
			% [_game_state.population, _population_saved]
	)

	var money_gain: float = float(report["money"])
	var population_gain: int = int(report["population"])
	var knowledge_gain: float = float(report["knowledge"])

	_check(money_gain > 0.0, "Geld ist offline gewachsen (ist %.1f)" % money_gain)
	_check(knowledge_gain > 0.0, "Wissen ist offline gewachsen (ist %.1f)" % knowledge_gain)
	_check(population_gain > 0, "Bevoelkerung ist offline gewachsen (ist %d)" % population_gain)

	# Der Zuwachs steht auch wirklich im State – die Werte des Spielstands plus
	# das, was der Bericht meldet.
	_check(
		is_equal_approx(_game_state.money, _money_saved + money_gain),
		"das Geld ist um genau den gemeldeten Betrag gestiegen (%.1f vs %.1f)"
			% [_game_state.money, _money_saved + money_gain]
	)
	_check(
		is_equal_approx(_game_state.knowledge, _knowledge_saved + knowledge_gain),
		"das Wissen ist um genau den gemeldeten Betrag gestiegen"
	)
	_check(
		_game_state.population == _population_saved + population_gain,
		"die Bevoelkerung ist um genau den gemeldeten Betrag gestiegen"
	)

	# Die wichtigste Grenze: kein Ueberlauf ueber den Wohnraum.
	_check(
		_game_state.population <= _population.housing_capacity,
		"die Bevoelkerung bleibt in der Wohnkapazitaet (%d / %d)"
			% [_game_state.population, _population.housing_capacity]
	)
	# Zwei Stunden reichen bei dieser Zuzugsrate locker, um den Wohnraum zu
	# fuellen – also muss der Zuzug exakt an der Kapazitaet gestoppt haben.
	_check(
		_game_state.population == _capacity_saved,
		"der Zuzug stoppt exakt an der Kapazitaet (%d / %d)"
			% [_game_state.population, _capacity_saved]
	)

	# Der Ertrag passt zur Rechnung: Rate x Zeit x Wirkungsgrad. Beim Wissen ist
	# die Rate offline konstant (sie haengt an Gebaeuden und der Bevoelkerung zum
	# Ladezeitpunkt), deshalb laesst sie sich hier exakt nachrechnen.
	_check(
		knowledge_gain > OfflineProgress.offline_gain(
			_progression.knowledge_per_minute, seconds, OfflineProgress.OFFLINE_EFFICIENCY
		) * 0.5,
		"der Wissenszuwachs liegt in derselben Groessenordnung wie die Rate"
	)


## Die Kette bis in die UI (HT-94): der Bericht des SaveManagers landet im Modal
## und macht es auf. Beim echten Start passiert derselbe Aufruf aufgeschoben aus
## `GameUi._ready()`.
func _check_report_reaches_the_ui() -> void:
	var ui := _world.get_node_or_null("GameUi") as GameUi
	_check(ui != null, "GameUi in der Welt")
	if ui == null:
		return

	var report := ui.get_node("OfflineReport") as OfflineReportPanel
	_check(report != null, "Offline-Bericht in der GameUi")
	if report == null:
		return

	_check(not report.visible, "der Bericht ist vor dem Aufruf zu")
	_check(ui.show_offline_report(), "GameUi zeigt den Bericht nach langer Abwesenheit")
	_check(report.visible, "das Modal ist offen")

	report.close()
	_check(not report.visible, "das Modal laesst sich schliessen")


## Ein uralter Spielstand wird auf den Cap geklemmt, nicht hochgerechnet.
func _check_cap() -> void:
	_check(
		is_equal_approx(_save.get_last_offline_seconds(), OfflineProgress.OFFLINE_SECONDS_CAP),
		"100 Tage Pause werden auf %.0f s gedeckelt (ist %.0f)"
			% [OfflineProgress.OFFLINE_SECONDS_CAP, _save.get_last_offline_seconds()]
	)
	_check(
		_game_state.population <= _population.housing_capacity,
		"auch nach dem Cap bleibt die Bevoelkerung in der Wohnkapazitaet"
	)


# --- Werkzeuge --------------------------------------------------------------

func _build(id: StringName, cell: Vector2i) -> void:
	var data := _registry.get_data(id)
	_check(data != null, "Gebaeudetyp '%s' im Katalog" % id)
	if data == null:
		return
	_controller.start_placement(data)
	_controller.set_target_cell(cell)
	_check(_controller.confirm_placement(), "'%s' gebaut" % id)
	_controller.cancel_placement()
	# Seit HT-E33 steht ein frisch gesetztes Gebäude erst als Baustelle da und
	# liefert nichts. Dieser Test misst den Ertrag eines **stehenden** Staates –
	# also den Bau auf Zuruf abschließen, statt 30 Sekunden zu warten (und statt
	# nach drei Häusern am Bauarbeiter-Limit zu hängen).
	var construction := root.get_node_or_null("ConstructionManager") as ConstructionLedger
	if construction != null:
		construction.finish_all()


## Schreibt den Zeitstempel im Spielstand um `seconds` in die Vergangenheit. Das
## ist der einzige Weg, eine Abwesenheit zu prüfen, ohne wirklich zu warten – und
## er geht bewusst über die Datei, damit auch das Lesen (`payload_saved_at`) mit
## im Test steckt.
func _backdate_save(seconds: float) -> void:
	var file := FileAccess.open(SaveLedger.SAVE_PATH, FileAccess.READ)
	_check(file != null, "Spielstand zum Zurueckdatieren lesbar")
	if file == null:
		return
	var payload := SaveLedger.decode_payload(file.get_as_text())
	file.close()

	payload["saved_at_unix"] = Time.get_unix_time_from_system() - seconds

	var out := FileAccess.open(SaveLedger.SAVE_PATH, FileAccess.WRITE)
	_check(out != null, "Spielstand zum Zurueckdatieren schreibbar")
	if out == null:
		return
	out.store_string(SaveLedger.encode_payload(payload))
	out.close()
