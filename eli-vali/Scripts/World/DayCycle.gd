extends Node3D
class_name DayCycle
## Tag- und Nachtstimmung über dem Staat (HT-183 – Präsentation, Säule
## "Bevölkerung" als Bild).
##
## Ein langsamer Lichtwechsel gibt der Sitzung einen Rhythmus: derselbe Staat
## sieht am Mittag anders aus als am Abend, und nachts leuchtende Fenster sind
## die billigste Art zu zeigen, dass in den Gebäuden jemand wohnt.
##
## **Rein optisch.** Keine Rate, kein Kennwert, keine Regel hängt an der
## Tageszeit – wer nachts spielt, verdient genauso viel wie mittags. Der Zyklus
## ist Bild und sonst nichts.
##
## Wie es an einem Zeitpunkt aussieht, steht nicht als Formel im Code, sondern
## als Tabelle in `Data/DayPhases/`: ein paar ausgeschriebene Stützstellen, und
## zwischen zweien blendet dieser Knoten weich über (`DayPhaseData.blend`).
##
## Der Stand liegt im Spielstand: wer am Abend speichert, macht am Abend weiter.
## Abschaltbar über „Tag- und Nachtwechsel" (`Settings`) – dann steht das Licht
## fest auf `fixed_time_of_day`.

## Gruppenname, über den Spielstand und Werkzeuge den Zyklus finden, ohne einen
## festen Szenenpfad zu kennen (gleiches Muster wie `StateGround`).
const GROUP_NAME: StringName = &"day_cycle"

## Ordner mit den Stützstellen.
const PHASES_DIR: String = "res://Data/DayPhases"

## Höhe der Nachtlichter über dem Boden. Knapp darüber, damit sie sich mit der
## Plattform nicht um dieselbe Fläche streiten (Z-Fighting).
const NIGHT_LIGHT_HEIGHT: float = 0.04

## Ab welcher Änderung der Tageszeit die Beleuchtung neu gesetzt wird. Bei einer
## Runde in 20 Minuten sind 0.0005 gut eine halbe Sekunde – fein genug, dass
## niemand eine Stufe sieht, und grob genug, dass Himmel und Licht nicht in
## jedem einzelnen Frame neu geschrieben werden (Handy).
const APPLY_STEP: float = 0.0005

## Dauer einer vollen Runde in Sekunden Spielzeit. Voreinstellung: 20 Minuten.
@export var cycle_seconds: float = 1200.0

## Tageszeit beim Start eines neuen Spiels (0.0 = Mitternacht, 0.5 = Mittag).
## 0.36 ist der späte Vormittag – ein freundlicher erster Eindruck.
@export_range(0.0, 1.0, 0.001) var start_time_of_day: float = 0.36

## Die Tageszeit, die gilt, wenn der Zyklus abgeschaltet ist.
@export_range(0.0, 1.0, 0.001) var fixed_time_of_day: float = 0.42

## Kantenlänge eines Nachtlichts auf einer bebauten Kachel, in Welt-Einheiten.
## Etwas größer als eine Kachel, damit das Licht rings um das Gebäude auf den
## Boden fällt statt unter ihm zu verschwinden.
@export var night_light_size: float = 1.6

## Farbe der Nachtlichter – warmes Fensterlicht, kein Neon.
@export var night_light_color: Color = Color(1.0, 0.82, 0.5)

## Deckkraft eines Nachtlichts bei voller Nacht.
@export_range(0.0, 1.0, 0.01) var night_light_alpha: float = 0.55

## Das gerichtete Licht der Szene. Leer = das erste `DirectionalLight3D` unter
## dem gemeinsamen Elternknoten.
@export var light_path: NodePath

## Die `WorldEnvironment` der Szene. Leer = die erste unter dem gemeinsamen
## Elternknoten.
@export var environment_path: NodePath

## Die Tageszeit hat sich geändert. Anlass für alles, was mitziehen soll, ohne
## selbst zu rechnen.
signal time_changed(time_of_day: float)

# Die Stützstellen, aufsteigend nach `time_of_day`.
var _phases: Array[DayPhaseData] = []

var _light: DirectionalLight3D
var _environment: Environment
var _sky_material: ProceduralSkyMaterial

var _night_lights: MultiMeshInstance3D
var _night_material: StandardMaterial3D

var _grid: GridState
var _settings: SettingsStore

var _time_of_day: float = 0.0

# Zuletzt angewandte Tageszeit; -1 erzwingt das erste Anwenden.
var _applied_time: float = -1.0

# Ein Neuaufbau der Nachtlichter steht an: gesammelt, weil beim Laden eines
# Spielstands eine Zelländerung je Gebäude kommt.
var _lights_pending: bool = false


func _ready() -> void:
	add_to_group(GROUP_NAME)

	_grid = get_node_or_null("/root/GridManager") as GridState
	_settings = get_node_or_null("/root/Settings") as SettingsStore
	_load_phases()
	_resolve_targets()
	_build_night_lights()

	if _grid != null:
		_grid.cell_changed.connect(_on_cell_changed)
	if _settings != null:
		_settings.changed.connect(_on_setting_changed)

	_time_of_day = start_time_of_day
	_request_lights()
	_apply(true)


func _process(delta: float) -> void:
	if not is_enabled() or cycle_seconds <= 0.0:
		return
	_time_of_day = fposmod(_time_of_day + delta / cycle_seconds, 1.0)
	_apply(false)


# --- Zustand ----------------------------------------------------------------

## Die aktuelle Tageszeit als Anteil (0.0 = Mitternacht, 0.5 = Mittag).
func get_time_of_day() -> float:
	return _time_of_day


## Setzt die Tageszeit und wendet sie sofort an. Der Spielstand stellt darüber
## den gespeicherten Stand wieder her; das Screenshot-Werkzeug stellt darüber
## Tag und Nacht ein.
func set_time_of_day(value: float) -> void:
	_time_of_day = fposmod(value, 1.0)
	_apply(true)


## Setzt die Uhr auf die Startzeit zurück. Eine Neugründung fängt am Vormittag
## an und nicht mitten in der Nacht des vorigen Staates.
func reset_time() -> void:
	set_time_of_day(start_time_of_day)


## Läuft der Zyklus? Ohne `Settings` (Szene ohne Autoloads) ja – dann gibt es
## niemanden, der ihn abbestellt hätte.
func is_enabled() -> bool:
	if _settings == null:
		return true
	return _settings.get_bool(SettingsStore.KEY_DAY_CYCLE)


## Die Stützstelle, die gerade gilt – fertig überblendet. Öffentlich, damit sich
## das Bild prüfen lässt, ohne es abzulesen.
func current_phase() -> DayPhaseData:
	return phase_at(_phases, _time_of_day if is_enabled() else fixed_time_of_day)


# --- Katalog ----------------------------------------------------------------

func _load_phases() -> void:
	_phases.clear()

	var dir := DirAccess.open(PHASES_DIR)
	if dir == null:
		push_warning("DayCycle: Ordner '%s' nicht gefunden – kein Lichtwechsel." % PHASES_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var phase := load("%s/%s" % [PHASES_DIR, resource_name]) as DayPhaseData
		if phase == null:
			push_warning("DayCycle: '%s' ist keine DayPhaseData – übersprungen." % resource_name)
			continue
		_phases.append(phase)

	_phases.sort_custom(func(a: DayPhaseData, b: DayPhaseData) -> bool:
		return a.time_of_day < b.time_of_day)


## Die Stützstellen (Kopie). Öffentlich für Werkzeuge und Tests.
func get_phases() -> Array[DayPhaseData]:
	return _phases.duplicate()


## Die überblendete Stützstelle zu einem Zeitpunkt. Der Tag ist ein Kreis: nach
## der letzten Stützstelle geht es über Mitternacht zurück zur ersten, und die
## Lücke dazwischen ist genauso weich wie jede andere.
##
## Statisch und seiteneffektfrei, damit die Tabelle ohne Szene prüfbar bleibt.
static func phase_at(phases: Array[DayPhaseData], time_of_day: float) -> DayPhaseData:
	if phases.is_empty():
		return DayPhaseData.new()
	if phases.size() == 1:
		return phases[0]

	var time: float = fposmod(time_of_day, 1.0)
	for i in phases.size():
		var from: DayPhaseData = phases[i]
		var to: DayPhaseData = phases[(i + 1) % phases.size()]
		var start: float = from.time_of_day
		# Der letzte Abschnitt läuft über Mitternacht: sein Ende liegt eine
		# ganze Runde weiter, damit die Spanne positiv bleibt.
		var end: float = to.time_of_day if i + 1 < phases.size() else to.time_of_day + 1.0
		var moment: float = time if time >= start else time + 1.0
		if moment < start or moment >= end:
			continue
		var span: float = end - start
		return DayPhaseData.blend(from, to, 0.0 if span <= 0.0 else (moment - start) / span)

	return phases[0]


# --- Anwenden ---------------------------------------------------------------

func _apply(force: bool) -> void:
	var time: float = _time_of_day if is_enabled() else fixed_time_of_day
	if not force and _applied_time >= 0.0 and _step_since_applied(time) < APPLY_STEP:
		return
	_applied_time = time

	var phase: DayPhaseData = phase_at(_phases, time)

	if _light != null:
		# Godot dreht in der Reihenfolge Y·X·Z: erst die Höhe über dem Horizont
		# (X), dann die Himmelsrichtung (Y). Ein `DirectionalLight3D` strahlt
		# entlang seiner -Z-Achse, darum das negative Vorzeichen.
		_light.rotation_degrees = Vector3(-phase.sun_elevation_deg, phase.sun_azimuth_deg, 0.0)
		_light.light_color = phase.light_color
		_light.light_energy = phase.light_energy

	if _environment != null:
		_environment.ambient_light_color = phase.ambient_color
		_environment.ambient_light_energy = phase.ambient_energy
	if _sky_material != null:
		_sky_material.sky_top_color = phase.sky_top_color
		_sky_material.sky_horizon_color = phase.sky_horizon_color
		_sky_material.ground_horizon_color = phase.sky_horizon_color
		_sky_material.ground_bottom_color = phase.ground_color

	if _night_material != null:
		_night_material.albedo_color = Color(
			night_light_color, night_light_alpha * phase.window_glow
		)
	if _night_lights != null:
		_night_lights.visible = phase.window_glow > 0.0

	time_changed.emit(time)


## Wie weit die Tageszeit seit dem letzten Anwenden gewandert ist – über
## Mitternacht hinweg gerechnet, sonst wäre der Schritt von 0.999 auf 0.001
## fast eine ganze Runde.
func _step_since_applied(time: float) -> float:
	return absf(fposmod(time - _applied_time + 0.5, 1.0) - 0.5)


func _resolve_targets() -> void:
	_light = get_node_or_null(light_path) as DirectionalLight3D
	var world_environment := get_node_or_null(environment_path) as WorldEnvironment

	var parent := get_parent()
	if parent != null:
		for child in parent.get_children():
			if _light == null and child is DirectionalLight3D:
				_light = child
			if world_environment == null and child is WorldEnvironment:
				world_environment = child

	if world_environment == null:
		return
	# Eine eigene Kopie: die `Environment` und ihr Himmel hängen als Ressourcen
	# in der Szene und würden sonst über den Editor hinaus verändert – die
	# Tageszeit einer Sitzung stünde danach in der Szenendatei.
	_environment = world_environment.environment.duplicate(true) if world_environment.environment != null else null
	world_environment.environment = _environment
	if _environment == null:
		return

	# Das Umgebungslicht kommt ab jetzt aus der Tabelle und nicht mehr aus dem
	# Himmel. Sonst wäre die Nacht so dunkel, wie ein nachtschwarzer Himmel es
	# vorgibt – und die Zusage „das Raster bleibt lesbar" hinge an einer Farbe,
	# die für den Himmel gewählt wurde und nicht für den Boden.
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR

	if _environment.sky != null:
		_sky_material = _environment.sky.sky_material as ProceduralSkyMaterial


# --- Nachtlichter -----------------------------------------------------------

## Ein warmer Fleck je bebauter Kachel, der nachts aufleuchtet. Wie bei der
## Bodendeko eine einzige `MultiMeshInstance3D` statt eines Knotens je Gebäude –
## und bewusst kein `OmniLight3D`: 144 echte Lichtquellen wären auf dem Handy
## das Ende der Bildrate, ein additiv gezeichneter Fleck kostet nichts.
func _build_night_lights() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(night_light_size, night_light_size)

	_night_material = StandardMaterial3D.new()
	_night_material.albedo_color = Color(night_light_color, 0.0)
	# Ein runder Verlauf statt einer harten Kante: sonst liegt unter jedem Haus
	# ein gelbes Quadrat und nicht ein Schein.
	_night_material.albedo_texture = _glow_texture()
	_night_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_night_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_night_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD

	var multi_mesh := MultiMesh.new()
	multi_mesh.transform_format = MultiMesh.TRANSFORM_3D
	multi_mesh.mesh = mesh
	multi_mesh.instance_count = 0

	_night_lights = MultiMeshInstance3D.new()
	_night_lights.name = "NightLights"
	_night_lights.multimesh = multi_mesh
	_night_lights.material_override = _night_material
	_night_lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_night_lights)


## Ein weicher runder Fleck, in der Mitte deckend und am Rand durchsichtig.
## Zur Laufzeit gebaut statt als Bilddatei: eine 64×64-Rampe kostet nichts und
## muss nicht mit dem Projekt mitgepflegt werden.
func _glow_texture() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 1.0)
	texture.width = 64
	texture.height = 64
	return texture


## Setzt die Nachtlichter auf die aktuell bebauten Zellen. Öffentlich, damit
## sich der Aufbau ohne Signalweg anstoßen lässt.
func refresh_night_lights() -> void:
	_lights_pending = false
	if _grid == null or _night_lights == null:
		return

	var cells: Array[Vector2i] = _grid.get_occupied_cells()
	var multi_mesh: MultiMesh = _night_lights.multimesh
	multi_mesh.instance_count = cells.size()
	for slot in cells.size():
		var origin: Vector3 = GridState.cell_to_world(cells[slot]) + Vector3(
			0.0, NIGHT_LIGHT_HEIGHT, 0.0
		)
		multi_mesh.set_instance_transform(slot, Transform3D(Basis.IDENTITY, origin))


# --- Anlässe ----------------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_request_lights()


func _on_setting_changed(key: StringName, _value: Variant) -> void:
	if key == SettingsStore.KEY_DAY_CYCLE:
		_apply(true)


func _request_lights() -> void:
	if _lights_pending:
		return
	_lights_pending = true
	refresh_night_lights.call_deferred()
