extends SceneTree
## Bauzeit und Bauarbeiter (Epic HT-E33).
##
## Ausführen:
##   Godot --headless --script res://Tests/ConstructionTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. **Reine Helfer** ohne Szene: die Bauzeit-Kurve (`BuildTimes`) und die
##     Spielstand-Felder eines laufenden Bauschritts.
##  2. **Die echte `World.tscn`**: ein Haus wird wirklich gesetzt, steht als
##     Baustelle da und liefert dabei **nichts**; ein Ausbau lässt es weiter
##     liefern und hebt die Stufe erst am Ende; drei Bauarbeiter begrenzen, wie
##     viel gleichzeitig laufen kann; und ein laufender Bau übersteht den
##     Spielstand mit seiner Restzeit.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

# Freie Zellen im Start-Bauland (12×12 ab (4,4)); das Rathaus steht mittig.
const HOUSE_A: Vector2i = Vector2i(4, 4)
const HOUSE_B: Vector2i = Vector2i(5, 4)
const HOUSE_C: Vector2i = Vector2i(6, 4)
const HOUSE_D: Vector2i = Vector2i(7, 4)

var _failures: int = 0
var _frames: int = 0
var _phase: int = 0
var _phase_frame: int = 0

var _world: Node3D
var _controller: BuildController
var _game_state: GameState
var _grid: GridState
var _registry: BuildingCatalog
var _population: PopulationRegister
var _construction: ConstructionLedger
var _save: SaveLedger

var _house: BuildingData
var _capacity_before: int = 0
var _remaining_before: float = 0.0


func _initialize() -> void:
	_test_curve()
	_test_time_scale_bonus()
	_test_save_fields()

	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog
	_population = root.get_node("PopulationManager") as PopulationRegister
	_construction = root.get_node("ConstructionManager") as ConstructionLedger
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
			_controller = _world.get_node("BuildController") as BuildController
			_game_state.money = 100000.0
			_house = _registry.get_data(&"house")
			_test_new_build_delivers_nothing()
			_advance_phase()
		1:
			_test_builders_are_limited()
			_advance_phase()
		2:
			_test_finishing_delivers()
			_advance_phase()
		3:
			_test_upgrade_takes_time()
			_advance_phase()
		4:
			_test_running_build_survives_save()
			_advance_phase()
		5:
			if _phase_frame < 3:
				return false
			_test_restored_build()
			_finish()

	return false


func _advance_phase() -> void:
	_phase += 1
	_phase_frame = 0


func _finish() -> void:
	_save.delete_save()
	if _failures == 0:
		print("ConstructionTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("ConstructionTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- 1. Reine Helfer --------------------------------------------------------

## Die Kurve ist die ganze Balancing-Aussage: sie steht an einer Stelle und gilt
## für jeden Gebäudetyp.
func _test_curve() -> void:
	_check(is_equal_approx(BuildTimes.seconds_for_level(1), 30.0), "Stufe 1 dauert 30 s")
	_check(is_equal_approx(BuildTimes.seconds_for_level(2), 60.0), "Ausbau auf 2 dauert 1 min")
	_check(is_equal_approx(BuildTimes.seconds_for_level(3), 180.0), "Ausbau auf 3 dauert 3 min")
	_check(is_equal_approx(BuildTimes.seconds_for_level(4), 300.0), "Ausbau auf 4 dauert 5 min")
	_check(is_equal_approx(BuildTimes.seconds_for_level(5), 600.0), "Ausbau auf 5 dauert 10 min")
	_check(is_equal_approx(BuildTimes.seconds_for_level(6), 600.0), "Ausbau auf 6 dauert 10 min")

	# Das Rathaus geht bis Stufe 10 (HT-E29): darüber gilt der letzte Eintrag,
	# ohne dass die Liste jede Stufe einzeln nennen muss.
	_check(
		is_equal_approx(BuildTimes.seconds_for_level(10), 600.0),
		"Stufen über der Tabelle behalten den letzten Wert"
	)
	_check(is_equal_approx(BuildTimes.seconds_for_level(0), 30.0), "Stufe 0 zaehlt wie Stufe 1")

	var plain := BuildingData.new()
	_check(
		is_equal_approx(BuildTimes.seconds_for(plain, 2), 60.0),
		"ein gewoehnlicher Gebaeudetyp folgt der Kurve"
	)

	# Ein Großprojekt bringt seine eigene Größenordnung mit – das ist die einzige
	# Ausnahme, und sie steht in genau einer Funktion.
	var wonder := WonderData.new()
	wonder.build_time_minutes = 10.0
	_check(
		is_equal_approx(BuildTimes.seconds_for(wonder, 1), 600.0),
		"ein Grossprojekt bringt seine eigene Bauzeit mit"
	)

	_check(
		is_equal_approx(BuildTimes.completion_time(plain, 1, 1000.0), 1030.0),
		"der Fertigstellungs-Zeitpunkt ist jetzt plus Bauzeit"
	)
	wonder.build_time_minutes = 0.0
	_check(
		is_equal_approx(BuildTimes.completion_time(wonder, 1, 1000.0), 0.0),
		"ohne Bauzeit gibt es keinen Zeitpunkt"
	)

	_check(BuildTimes.BUILDER_COUNT == 3, "es gibt 3 Bauarbeiter")


## Der Zeitraffer-Ausgleich: die Bauzeit hängt an der Echtzeit-Uhr (damit sie
## offline läuft) und wäre sonst als Einzige immun gegen `Engine.time_scale`.
func _test_time_scale_bonus() -> void:
	_check(
		is_zero_approx(ConstructionLedger.time_scale_bonus(0.1, 1.0)),
		"bei normaler Geschwindigkeit wird nichts verschoben"
	)
	# 16-facher Zeitraffer: von 16 skalierten Sekunden ist genau 1 echt, die
	# uebrigen 15 sind geschenkt.
	_check(
		is_equal_approx(ConstructionLedger.time_scale_bonus(16.0, 16.0), 15.0),
		"16x schenkt 15 von 16 Sekunden (ist %.2f)"
			% ConstructionLedger.time_scale_bonus(16.0, 16.0)
	)
	_check(
		ConstructionLedger.time_scale_bonus(0.5, 0.5) < 0.0,
		"halbe Geschwindigkeit schiebt den Bau nach hinten"
	)
	_check(
		is_zero_approx(ConstructionLedger.time_scale_bonus(0.1, 0.0)),
		"eine Geschwindigkeit von 0 verschiebt nichts"
	)


## Ein laufender Bauschritt gehört in den Spielstand – und ein fertiges Gebäude
## soll dort weiterhin nichts Zusätzliches stehen haben.
func _test_save_fields() -> void:
	var done := SaveLedger.building_entry(&"house", Vector2i(3, 4), 2)
	_check(not done.has("ends_at"), "ein fertiges Gebaeude schreibt keine Bauzeit")
	_check(
		is_equal_approx(SaveLedger.entry_construction_ends_at(done), 0.0),
		"und wird als 'steht' gelesen"
	)
	_check(SaveLedger.entry_pending_level(done) == 0, "ohne Ausbau keine Zielstufe")

	var running := SaveLedger.building_entry(&"house", Vector2i(3, 4), 1, 1_700_000_030.0)
	_check(
		is_equal_approx(SaveLedger.entry_construction_ends_at(running), 1_700_000_030.0),
		"ein Neubau speichert seinen Fertigstellungs-Zeitpunkt"
	)
	_check(SaveLedger.entry_pending_level(running) == 0, "ein Neubau hat keine Zielstufe")

	var upgrading := SaveLedger.building_entry(&"house", Vector2i(3, 4), 2, 1_700_000_060.0, 3)
	_check(SaveLedger.entry_pending_level(upgrading) == 3, "ein Ausbau speichert seine Zielstufe")

	# Alt-Spielstände (vor HT-E33) haben keines der beiden Felder.
	_check(
		is_equal_approx(SaveLedger.entry_construction_ends_at({"id": "house"}), 0.0),
		"ein Alt-Eintrag gilt als fertig"
	)
	_check(
		is_equal_approx(SaveLedger.entry_construction_ends_at({"ends_at": "kaputt"}), 0.0),
		"ein kaputter Wert gilt als fertig statt zu krachen"
	)
	_check(
		SaveLedger.entry_pending_level({"pending_level": "kaputt"}) == 0,
		"eine kaputte Zielstufe gilt als keine"
	)


# --- 2. Die echte Welt ------------------------------------------------------

## Der Kern der Bremse: platzieren heißt nicht mehr fertig sein, und eine
## Baustelle liefert nichts.
func _test_new_build_delivers_nothing() -> void:
	_check(_house != null, "Gebaeudetyp 'house' im Katalog")
	if _house == null:
		return

	_capacity_before = _population.housing_capacity

	_controller.start_placement(_house)
	_controller.set_target_cell(HOUSE_A)
	_check(_controller.confirm_placement(), "das erste Haus ist platziert")
	_controller.cancel_placement()

	var building := _grid.get_building(HOUSE_A) as Building
	_check(building != null, "es steht im Grid")
	if building == null:
		return

	_check(building.is_under_construction(), "es ist eine Baustelle")
	_check(building.is_new_build(), "und zwar ein Neubau")
	_check(not building.is_operational(), "ein Neubau liefert nichts")
	_check(
		absf(building.construction_remaining_seconds() - 30.0) < 2.0,
		"seine Restzeit sind rund 30 s (ist %.1f)" % building.construction_remaining_seconds()
	)
	_check(
		_population.housing_capacity == _capacity_before,
		"der Wohnraum steigt noch nicht (ist %d, war %d)"
			% [_population.housing_capacity, _capacity_before]
	)
	_check(
		not _grid.get_active_buildings().has(building),
		"die Baustelle steht nicht in der Liste der liefernden Gebaeude"
	)
	_check(
		_grid.get_all_buildings().has(building),
		"in der Liste aller Gebaeude aber schon – sie belegt ihre Zellen"
	)
	_check(_construction.busy_builders() == 1, "ein Bauarbeiter ist gebunden")


## Drei Bauarbeiter sind die zweite Hälfte der Bremse: sie machen aus der
## Wartezeit eine Reihenfolge-Entscheidung.
func _test_builders_are_limited() -> void:
	_controller.start_placement(_house)
	_controller.set_target_cell(HOUSE_B)
	_check(_controller.confirm_placement(), "das zweite Haus ist platziert")
	_controller.set_target_cell(HOUSE_C)
	_check(_controller.confirm_placement(), "das dritte Haus ist platziert")

	_check(_construction.busy_builders() == 3, "alle drei Bauarbeiter sind gebunden")
	_check(not _construction.has_free_builder(), "keiner ist mehr frei")
	_check(_construction.free_builders() == 0, "die Anzeige sagt 0 frei")

	_controller.set_target_cell(HOUSE_D)
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_NO_BUILDER,
		"ein vierter Bau ist gesperrt (ist '%s')" % _controller.get_placement_status()
	)
	_check(not _controller.confirm_placement(), "und laesst sich auch nicht erzwingen")
	_check(_grid.is_free(HOUSE_D), "die vierte Zelle bleibt frei")
	_controller.cancel_placement()


## Erst die Fertigstellung bringt die Kennwerte – und den Bauarbeiter zurück.
func _test_finishing_delivers() -> void:
	_construction.finish_all()

	var building := _grid.get_building(HOUSE_A) as Building
	_check(building != null and not building.is_under_construction(), "das Haus ist fertig")
	_check(building != null and building.is_operational(), "und liefert jetzt")
	_check(
		_population.housing_capacity > _capacity_before,
		"der Wohnraum ist gestiegen (ist %d, war %d)"
			% [_population.housing_capacity, _capacity_before]
	)
	_check(_construction.busy_builders() == 0, "kein Bauarbeiter ist mehr gebunden")
	_check(_construction.free_builders() == 3, "alle drei sind wieder frei")


## Ein Ausbau ist sofort bezahlt, wirkt aber erst am Ende – und das Gebäude
## liefert währenddessen weiter seine alte Stufe.
func _test_upgrade_takes_time() -> void:
	var building := _grid.get_building(HOUSE_A) as Building
	if building == null:
		_check(false, "das Haus fuer den Ausbau steht")
		return

	var capacity_before: int = _population.housing_capacity
	var money_before: float = _game_state.money

	_controller.select_building_at(HOUSE_A)
	_check(_controller.upgrade_selected(), "der Ausbau ist gestartet")

	_check(_game_state.money < money_before, "er ist sofort bezahlt")
	_check(building.is_under_construction(), "es wird gebaut")
	_check(not building.is_new_build(), "aber es ist kein Neubau")
	_check(building.is_operational(), "das Gebaeude liefert waehrenddessen weiter")
	_check(building.data.level == 1, "die Stufe steigt noch nicht (ist %d)" % building.data.level)
	_check(building.pending_level == 2, "die Zielstufe steht fest")
	_check(
		_population.housing_capacity == capacity_before,
		"der Wohnraum bleibt bis zum Ende auf dem alten Stand"
	)
	_check(
		absf(building.construction_remaining_seconds() - 60.0) < 2.0,
		"der Ausbau dauert rund 1 min (ist %.1f)" % building.construction_remaining_seconds()
	)
	_check(not _controller.upgrade_selected(), "ein zweiter Ausbau parallel geht nicht")

	# Der Zeitraffer zieht einen laufenden Bau vor, statt ihn stur in Echtzeit
	# weiterlaufen zu lassen.
	var remaining_before: float = building.construction_remaining_seconds()
	building.shift_construction(10.0)
	_check(
		building.construction_remaining_seconds() < remaining_before - 9.0,
		"der Zeitraffer-Ausgleich zieht die Restzeit vor (%.1f -> %.1f)"
			% [remaining_before, building.construction_remaining_seconds()]
	)

	building.finish_construction()
	_check(building.data.level == 2, "nach dem Bau steht Stufe 2 (ist %d)" % building.data.level)
	_check(
		_population.housing_capacity > capacity_before,
		"und erst jetzt steigt der Wohnraum"
	)
	_controller.deselect()


## Ein laufender Bau gehört in den Spielstand: sein Fertigstellungs-Zeitpunkt ist
## absolut, die Restzeit stimmt also auch nach dem Laden.
func _test_running_build_survives_save() -> void:
	_controller.start_placement(_house)
	_controller.set_target_cell(HOUSE_D)
	_check(_controller.confirm_placement(), "ein Haus fuer den Spielstand ist platziert")
	_controller.cancel_placement()

	var building := _grid.get_building(HOUSE_D) as Building
	_remaining_before = building.construction_remaining_seconds() if building != null else 0.0
	_check(_remaining_before > 0.0, "es ist im Bau")

	_check(_save.save_game(), "Spielstand geschrieben")
	_check(_save.load_game(), "Spielstand geladen")


func _test_restored_build() -> void:
	var building := _grid.get_building(HOUSE_D) as Building
	_check(building != null, "das Haus steht nach dem Laden wieder da")
	if building == null:
		return

	_check(building.is_under_construction(), "und ist weiter im Bau")
	_check(
		absf(building.construction_remaining_seconds() - _remaining_before) < 5.0,
		"seine Restzeit stimmt noch (%.1f vs %.1f)"
			% [building.construction_remaining_seconds(), _remaining_before]
	)
	_check(_construction.busy_builders() == 1, "der Bauarbeiter ist nach dem Laden gebunden")

	# Das ausgebaute Haus von vorhin steht wieder auf Stufe 2 und fertig da.
	var upgraded := _grid.get_building(HOUSE_A) as Building
	_check(
		upgraded != null and upgraded.data.level == 2 and not upgraded.is_under_construction(),
		"das ausgebaute Haus ist nach dem Laden fertig auf Stufe 2"
	)
