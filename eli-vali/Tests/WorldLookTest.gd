extends SceneTree
## Selbsttest der Weltoptik (Epic HT-E45 – HT-181 und HT-183).
##
## Ausführen:
##   Godot --headless --script res://Tests/WorldLookTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile, gleiches Muster wie `WonderTest`:
##  1. **Reine Helfer** ohne Szenenbaum: die Überblendung der Tageszeit-Tabelle
##     und der Umlauf über Mitternacht.
##  2. **Die echte `World.tscn`** samt Autoloads: die Tabelle in
##     `Data/DayPhases/` ist vollständig, Tag und Nacht unterscheiden sich ohne
##     dass die Nacht unlesbar wird, an bebauten Kacheln hängen Nachtlichter,
##     das Erscheinen und der Abriss eines Gebäudes halten niemanden auf, und
##     die Tageszeit übersteht einen Spielstand.
##
## Was hier bewusst **nicht** geprüft wird: wie es aussieht. Dafür gibt es die
## Bildschirmfotos unter `Docs/Screenshots/HT-183/`.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

## Eine freie Ecke des Start-Baulands (HT-112) – weit weg vom Rathaus.
const TEST_CELL: Vector2i = Vector2i(4, 4)

var _failures: int = 0
var _frames: int = 0
var _phase: int = 0
var _phase_frame: int = 0

var _world: Node3D
var _controller: BuildController
var _grid: GridState
var _save: SaveLedger
var _settings: SettingsStore
var _registry: BuildingCatalog
var _cycle: DayCycle

# Tageszeit, die der Spielstand später wiederbringen muss.
var _saved_time: float = 0.0


func _initialize() -> void:
	_test_angles_and_blend()
	_test_phase_lookup()

	_grid = root.get_node("GridManager") as GridState
	_save = root.get_node("SaveManager") as SaveLedger
	_settings = root.get_node("Settings") as SettingsStore
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog

	_test_settings_defaults()

	# Sauberer Start – ein Spielstand aus einem früheren Lauf darf nicht stören.
	_save.delete_save()

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	_phase_frame += 1
	if _frames < 3:
		return false # Runden, damit `_ready` und die aufgeschobenen Aufbauten durch sind

	match _phase:
		0:
			_controller = _world.get_node("BuildController") as BuildController
			_cycle = _world.get_node("DayCycle") as DayCycle
			_test_phase_catalog()
			_test_day_and_night_differ()
			_test_build_and_demolish_never_block()
			_advance_phase()
		1:
			if _phase_frame < 3:
				return false
			_test_time_survives_save()
			_advance_phase()
		2:
			if _phase_frame < 3:
				return false
			_test_time_restored()
			_finish()

	return false


func _advance_phase() -> void:
	_phase += 1
	_phase_frame = 0


func _finish() -> void:
	_save.delete_save()
	if _failures == 0:
		print("WorldLookTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("WorldLookTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


# --- 1. Reine Helfer --------------------------------------------------------

## Der Azimut läuft im Kreis: von 350° nach 10° geht es über 0° und nicht
## rückwärts über den halben Himmel.
func _test_angles_and_blend() -> void:
	_check(is_equal_approx(DayPhaseData.shortest_angle(350.0, 10.0), 20.0), "350 -> 10 sind +20 Grad")
	_check(is_equal_approx(DayPhaseData.shortest_angle(10.0, 350.0), -20.0), "10 -> 350 sind -20 Grad")
	_check(is_equal_approx(DayPhaseData.shortest_angle(0.0, 90.0), 90.0), "0 -> 90 sind +90 Grad")

	var night := DayPhaseData.new()
	night.sun_elevation_deg = 0.0
	night.light_energy = 0.0
	night.window_glow = 1.0
	night.sun_azimuth_deg = 350.0

	var noon := DayPhaseData.new()
	noon.sun_elevation_deg = 60.0
	noon.light_energy = 1.0
	noon.window_glow = 0.0
	noon.sun_azimuth_deg = 10.0

	var middle := DayPhaseData.blend(night, noon, 0.5)
	_check(is_equal_approx(middle.sun_elevation_deg, 30.0), "die Sonne steht auf halbem Weg")
	_check(is_equal_approx(middle.light_energy, 0.5), "das Licht liegt auf halber Staerke")
	_check(is_equal_approx(middle.window_glow, 0.5), "die Fenster leuchten halb")
	_check(is_equal_approx(middle.sun_azimuth_deg, 360.0), "der Azimut nimmt den kurzen Weg ueber 0")

	var clamped := DayPhaseData.blend(night, noon, 5.0)
	_check(is_equal_approx(clamped.light_energy, 1.0), "ein Anteil ueber 1 landet ganz beim Ziel")
	_check(DayPhaseData.blend(null, noon, 0.5) != null, "eine fehlende Stuetzstelle ergibt keinen Absturz")


## Die Tabelle ist ein Kreis: nach der letzten Stützstelle geht es über
## Mitternacht zurück zur ersten.
func _test_phase_lookup() -> void:
	var first := DayPhaseData.new()
	first.time_of_day = 0.2
	first.light_energy = 0.0

	var second := DayPhaseData.new()
	second.time_of_day = 0.7
	second.light_energy = 1.0

	var phases: Array[DayPhaseData] = [first, second]

	_check(is_equal_approx(DayCycle.phase_at(phases, 0.2).light_energy, 0.0), "auf der Stuetzstelle gilt sie selbst")
	_check(is_equal_approx(DayCycle.phase_at(phases, 0.45).light_energy, 0.5), "dazwischen wird gemischt")
	_check(is_equal_approx(DayCycle.phase_at(phases, 0.7).light_energy, 1.0), "und auf der naechsten wieder sie")
	# 0.95 liegt im Abschnitt ueber Mitternacht (0.7 .. 1.2), auf halbem Weg.
	_check(
		is_equal_approx(DayCycle.phase_at(phases, 0.95).light_energy, 0.5),
		"der Abschnitt ueber Mitternacht wird genauso gemischt"
	)
	# 0.05 liegt im selben Abschnitt, schon jenseits von Mitternacht: 0.35 von
	# 0.5 sind hinter der zweiten Stuetzstelle, also 70 % zurueck zur ersten.
	_check(
		is_equal_approx(DayCycle.phase_at(phases, 0.05).light_energy, 0.3),
		"und laeuft ueber 0 hinweg weiter"
	)

	var empty: Array[DayPhaseData] = []
	_check(DayCycle.phase_at(empty, 0.5) != null, "eine leere Tabelle ergibt keinen Absturz")


## Der neue Schalter steht in den Voreinstellungen und ist an – ohne ihn wäre
## der Zyklus für jeden bestehenden Spieler stumm aus.
func _test_settings_defaults() -> void:
	var defaults := SettingsStore.defaults()
	_check(
		defaults.has(String(SettingsStore.KEY_DAY_CYCLE)),
		"der Tag-Nacht-Schalter steht in den Voreinstellungen"
	)
	_check(
		bool(defaults.get(String(SettingsStore.KEY_DAY_CYCLE), false)),
		"und ist voreingestellt an"
	)
	_check(
		SettingsStore.merge_with_defaults({}).has(String(SettingsStore.KEY_DAY_CYCLE)),
		"eine aeltere Einstellungsdatei bekommt ihn dazu"
	)


# --- 2. Die echte Welt ------------------------------------------------------

## Die Tabelle in `Data/DayPhases/` deckt den ganzen Tag ab, aufsteigend und
## ohne Lücke am Anfang.
func _test_phase_catalog() -> void:
	_check(_cycle != null, "die Welt hat einen DayCycle")
	if _cycle == null:
		return

	_check(_cycle.is_in_group(DayCycle.GROUP_NAME), "der DayCycle ist ueber seine Gruppe zu finden")
	_check(_cycle.cycle_seconds > 0.0, "eine Runde dauert laenger als nichts")

	var phases := _cycle.get_phases()
	_check(phases.size() >= 4, "es gibt mindestens vier Stuetzstellen (sind %d)" % phases.size())

	var previous: DayPhaseData = null
	var has_night: bool = false
	var has_day: bool = false
	for phase in phases:
		_check(not phase.display_name.is_empty(), "jede Stuetzstelle hat einen Namen")
		_check(phase.ambient_energy > 0.0, "'%s' laesst das Raster lesbar" % phase.display_name)
		if previous != null:
			_check(
				phase.time_of_day > previous.time_of_day,
				"'%s' kommt nach '%s'" % [phase.display_name, previous.display_name]
			)
		if phase.window_glow >= 1.0:
			has_night = true
		if phase.window_glow <= 0.0:
			has_day = true
		previous = phase

	_check(has_night, "es gibt eine Stuetzstelle mit voll leuchtenden Fenstern")
	_check(has_day, "und eine, an der sie aus sind")


## Tag und Nacht müssen sich unterscheiden – und die Nacht darf nie so dunkel
## werden, dass vom Staat nichts mehr zu sehen ist.
func _test_day_and_night_differ() -> void:
	if _cycle == null:
		return

	_cycle.set_time_of_day(0.5)
	var noon := _cycle.current_phase()
	_cycle.set_time_of_day(0.0)
	var night := _cycle.current_phase()

	_check(noon.light_energy > night.light_energy, "mittags ist es heller als nachts")
	_check(noon.sun_elevation_deg > night.sun_elevation_deg, "und die Sonne steht hoeher")
	_check(night.window_glow > noon.window_glow, "nachts leuchten die Fenster, mittags nicht")
	_check(night.ambient_energy >= noon.ambient_energy, "nachts fuellt mehr Umgebungslicht die Schatten")
	_check(night.light_energy + night.ambient_energy > 0.5, "die Nacht wird nie stockdunkel")

	_check(
		_night_light_count() == _grid.get_occupied_cells().size(),
		"an jeder bebauten Kachel haengt ein Nachtlicht"
	)

	_cycle.set_time_of_day(_cycle.start_time_of_day)


## Bauen und Abreißen sind sofort gültig – die Bewegung (HT-181) ist Bild und
## keine Sperre. Und „Reduzierte Bewegung" schaltet die Bewegung ab, nicht das
## Gebäude.
func _test_build_and_demolish_never_block() -> void:
	if _controller == null:
		return

	var data := _registry.get_data(&"house")
	_check(data != null, "der Katalog kennt das Haus")
	if data == null:
		return

	var lights_before: int = _night_light_count()

	_controller.start_placement(data)
	_controller.set_target_cell(TEST_CELL)
	_check(_controller.confirm_placement(), "das Haus laesst sich setzen")

	# Sofort, ohne auf eine Animation zu warten.
	_check(not _grid.is_free(TEST_CELL), "die Zelle ist sofort belegt")
	var building := _grid.get_building(TEST_CELL) as Building
	_check(building != null, "und traegt das Haus")
	if building == null:
		return

	_cycle.refresh_night_lights()
	_check(_night_light_count() == lights_before + 1, "an der neuen Kachel haengt ein Nachtlicht")

	var motion_before: bool = _settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)
	_settings.set_value(SettingsStore.KEY_REDUCE_MOTION, true)
	_check(not building.motion_enabled(), "reduzierte Bewegung schaltet die Effekte ab")
	# Ein zweiter Aufruf darf nichts kaputt machen – er tut dann schlicht nichts.
	building.play_spawn()
	_check(_grid.get_building(TEST_CELL) == building, "und das Gebaeude steht weiter da")
	_settings.set_value(SettingsStore.KEY_REDUCE_MOTION, motion_before)
	_check(building.motion_enabled(), "der Schalter zurueck schaltet sie wieder an")

	# Abreissen: die Zelle ist sofort wieder frei, das Gebaeude raeumt sich
	# waehrend seiner Abriss-Bewegung selbst ab.
	_controller.select_building_at(TEST_CELL)
	_check(_controller.demolish_selected(), "das Haus laesst sich wieder abreissen")
	_check(_grid.is_free(TEST_CELL), "die Zelle ist sofort wieder frei")

	_cycle.refresh_night_lights()
	_check(_night_light_count() == lights_before, "und ihr Nachtlicht ist mit weg")


## Die Tageszeit gehört zum Staat: wer am Abend speichert, macht am Abend weiter.
func _test_time_survives_save() -> void:
	if _cycle == null:
		return
	_saved_time = 0.81
	_cycle.set_time_of_day(_saved_time)
	_check(_save.save_game(), "der Spielstand laesst sich schreiben")

	# Störung: die Uhr steht danach woanders.
	_cycle.set_time_of_day(0.13)
	_check(_save.load_game(), "und wieder laden")


func _test_time_restored() -> void:
	if _cycle == null:
		return
	_check(
		absf(_cycle.get_time_of_day() - _saved_time) < 0.001,
		"die Tageszeit steht nach dem Laden wieder auf %.2f (ist %.2f)"
			% [_saved_time, _cycle.get_time_of_day()]
	)

	var payload := _save.read_payload()
	_check(payload.has("world"), "der Spielstand fuehrt einen Weltteil")
	_check(
		Dictionary(payload.get("world", {})).has("time_of_day"),
		"und darin die Tageszeit"
	)


# --- Ablesehilfen -----------------------------------------------------------

## Wie viele Nachtlichter gerade hängen.
##
## Gezählt wird die Zahl der Instanzen, nicht ihre Lage: `--headless` hat keinen
## echten Renderer, `MultiMesh.get_instance_transform()` liefert dort für jede
## Instanz die Einheitsmatrix. Wo genau ein Licht liegt, sagen darum die
## Bildschirmfotos und nicht dieser Test.
func _night_light_count() -> int:
	var lights := _cycle.get_node_or_null("NightLights") as MultiMeshInstance3D
	return 0 if lights == null or lights.multimesh == null else lights.multimesh.instance_count
