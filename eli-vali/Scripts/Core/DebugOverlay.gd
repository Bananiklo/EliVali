extends CanvasLayer
## Live-Anzeige des kompletten GameManager-States.
##
## Werkzeug fürs Balancing und Testing: zeigt alle State-Felder als Labels und
## aktualisiert jeweils nur das betroffene Label per Signal. Mit einer Taste
## ein-/ausblendbar. Als Autoload registriert, damit es nicht fest in
## Gameplay-Szenen verdrahtet werden muss.
##
## Zusätzlich zu den reinen State-Zeilen: die abgeleiteten Raten aus den
## Fach-Managern (Einkommen, Steuern, Zuzug, Wissen, Jobabdeckung …).
##
## Reines Entwickler-Werkzeug und ausdrücklich **nicht** Teil der Spiel-UI
## (HT-E18): es startet ausgeblendet, damit es das HUD nicht überdeckt, und
## bedient nichts mehr. Der Steuersatz wird im Steuer-Panel gestellt (HT-69).

## Taste zum Ein-/Ausblenden des Overlays.
const TOGGLE_KEY := KEY_F3

# Reihenfolge und Beschriftung der angezeigten Zeilen. Der Schlüssel dient nur
# zur internen Zuordnung, der Text ist die sichtbare Beschriftung.
const _ROWS: Array[Dictionary] = [
	{"key": "money", "label": "Geld"},
	{"key": "income", "label": "Einkommen/min"},
	{"key": "tax_income", "label": "Steuern/min"},
	{"key": "jobs", "label": "Jobs"},
	{"key": "job_coverage", "label": "Jobabdeckung"},
	{"key": "synergy_productivity", "label": "Synergie (Prod.)"},
	{"key": "population", "label": "Bevölkerung"},
	{"key": "workforce", "label": "Arbeitskräfte"},
	{"key": "growth_rate", "label": "Zuzug/min"},
	{"key": "happiness", "label": "Zufriedenheit"},
	{"key": "synergy", "label": "Synergie (Zufr.)"},
	{"key": "knowledge", "label": "Wissen"},
	{"key": "knowledge_rate", "label": "Wissen/min"},
	{"key": "state_level", "label": "Staatslevel"},
	{"key": "state_capacity", "label": "Kapazität"},
	{"key": "tax_rate", "label": "Steuersatz"},
	{"key": "built", "label": "Bebaut"},
	{"key": "town_hall", "label": "Rathaus-Stufe"},
	{"key": "land_stage", "label": "Staatsgebiet"},
]

# Der GameState-Singleton (Autoload-Name "GameManager").
@onready var _game_state: GameState = get_node("/root/GameManager")

# Das Datengrid (Autoload-Name "GridManager"), für die Anzeige der Bebauung.
@onready var _grid: GridState = get_node("/root/GridManager")

# Der EconomyManager (Autoload-Name "EconomyManager"), für die Einkommensrate.
@onready var _economy: EconomyLedger = get_node("/root/EconomyManager")

# Der PopulationManager (Autoload-Name "PopulationManager"), für die Wohnkapazität.
@onready var _population: PopulationRegister = get_node("/root/PopulationManager")

# Der ProgressionManager (Autoload-Name "ProgressionManager"), für die Wissensrate.
@onready var _progression: ProgressionCore = get_node("/root/ProgressionManager")

# Der LandStageManager (Autoload-Name "LandStageManager"), für die Ausbaustufe
# des Staatsgebiets. `get_node_or_null`, weil Werkzeuge und Tests das Overlay
# auch ohne ihn hochziehen.
@onready var _land_stages: LandStageLedger = get_node_or_null("/root/LandStageManager")

# key -> Value-Label
var _value_labels: Dictionary = {}


func _ready() -> void:
	layer = 128
	visible = false
	_build_ui()

	_game_state.money_changed.connect(_on_money_changed)
	_game_state.population_changed.connect(_on_population_changed)
	_game_state.happiness_changed.connect(_on_happiness_changed)
	_game_state.knowledge_changed.connect(_on_knowledge_changed)
	_game_state.state_level_changed.connect(_on_state_level_changed)
	_game_state.state_capacity_used_changed.connect(_on_state_capacity_changed)
	_game_state.state_capacity_max_changed.connect(_on_state_capacity_changed)
	_game_state.tax_rate_changed.connect(_on_tax_rate_changed)

	_grid.cell_changed.connect(_on_cell_changed)
	_grid.building_changed.connect(_on_building_changed)
	if _land_stages != null:
		_land_stages.stage_changed.connect(_on_stage_changed)
	_economy.income_per_minute_changed.connect(_on_income_changed)
	_economy.tax_income_per_minute_changed.connect(_on_tax_income_changed)
	_economy.jobs_total_changed.connect(_on_jobs_total_changed)
	_economy.job_coverage_changed.connect(_on_job_coverage_changed)
	_economy.synergy_productivity_changed.connect(_on_synergy_productivity_changed)
	_population.housing_capacity_changed.connect(_on_housing_capacity_changed)
	_population.workforce_changed.connect(_on_workforce_changed)
	_population.growth_rate_per_minute_changed.connect(_on_growth_rate_changed)
	_population.synergy_happiness_changed.connect(_on_synergy_happiness_changed)
	_progression.knowledge_per_minute_changed.connect(_on_knowledge_rate_changed)

	# Aktuellen Stand einmalig abgreifen.
	_game_state.broadcast_state()
	_update_built()
	_update_land_stage()
	_update_population()
	_on_income_changed(_economy.income_per_minute)
	_on_tax_income_changed(_economy.tax_income_per_minute)
	_on_jobs_total_changed(_economy.jobs_total)
	_on_job_coverage_changed(_economy.job_coverage)
	_on_synergy_productivity_changed(_economy.synergy_productivity_sum)
	_on_workforce_changed(_population.workforce)
	_on_growth_rate_changed(_population.get_growth_rate_per_minute())
	_on_synergy_happiness_changed(_population.get_synergy_happiness_sum())
	_on_knowledge_rate_changed(_progression.knowledge_per_minute)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == TOGGLE_KEY:
			visible = not visible
			get_viewport().set_input_as_handled()


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.position = Vector2(8, 8)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "GameState (%s zum Ein-/Ausblenden)" % OS.get_keycode_string(TOGGLE_KEY)
	vbox.add_child(title)

	for row in _ROWS:
		var line := HBoxContainer.new()
		vbox.add_child(line)

		var name_label := Label.new()
		name_label.text = "%s:" % row["label"]
		name_label.custom_minimum_size = Vector2(120, 0)
		line.add_child(name_label)

		var value_label := Label.new()
		value_label.text = "-"
		line.add_child(value_label)

		_value_labels[row["key"]] = value_label


func _set_value(key: String, text: String) -> void:
	var label: Label = _value_labels.get(key)
	if label != null:
		label.text = text


func _on_money_changed(value: float) -> void:
	_set_value("money", "%.0f" % value)


func _on_income_changed(value: float) -> void:
	_set_value("income", "%.1f" % value)


func _on_tax_income_changed(value: float) -> void:
	_set_value("tax_income", "%.1f" % value)


func _on_jobs_total_changed(value: int) -> void:
	_set_value("jobs", str(value))


func _on_job_coverage_changed(value: float) -> void:
	_set_value("job_coverage", "%.0f %%" % (value * 100.0))


func _on_workforce_changed(value: int) -> void:
	_set_value("workforce", str(value))


func _on_population_changed(_value: int) -> void:
	_update_population()


func _on_housing_capacity_changed(_value: int) -> void:
	_update_population()


## Zeigt Bevölkerung und Wohnkapazität als "X / Y" (Stil wie die Kapazitätszeile).
func _update_population() -> void:
	_set_value(
		"population",
		"%d / %d" % [_game_state.population, _population.housing_capacity]
	)


func _on_growth_rate_changed(value: float) -> void:
	_set_value("growth_rate", "%.1f" % value)


func _on_happiness_changed(value: float) -> void:
	_set_value("happiness", "%.1f" % value)


## Nachbarschafts-Synergie-Beitrag zur Zufriedenheit (HT-E14/#65), mit Vorzeichen.
func _on_synergy_happiness_changed(value: float) -> void:
	_set_value("synergy", "%+.1f" % value)


## Nachbarschafts-Synergie-Beitrag zur Produktivität (HT-91) in Prozentpunkten,
## mit Vorzeichen – wirkt über `EconomyManager` aufs Gebäude-Einkommen.
func _on_synergy_productivity_changed(value: float) -> void:
	_set_value("synergy_productivity", "%+.1f %%" % value)


func _on_knowledge_changed(value: float) -> void:
	_set_value("knowledge", "%.1f" % value)


func _on_knowledge_rate_changed(value: float) -> void:
	_set_value("knowledge_rate", "%.1f" % value)


func _on_state_level_changed(value: int) -> void:
	_set_value("state_level", str(value))


func _on_state_capacity_changed(_value: int) -> void:
	_set_value(
		"state_capacity",
		"%d / %d" % [_game_state.state_capacity_used, _game_state.state_capacity_max]
	)


func _on_tax_rate_changed(value: float) -> void:
	_set_value("tax_rate", "%.0f %%" % (value * 100.0))


func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_update_built()
	_update_land_stage()


func _on_building_changed(_cell: Vector2i) -> void:
	_update_land_stage()


func _on_stage_changed(_stage: LandStageData) -> void:
	_update_land_stage()


func _update_built() -> void:
	_set_value("built", "%d / %d" % [_grid.get_occupied_count(), GridState.CELL_COUNT])


## Rathaus-Stufe und die daraus folgende Ausbaustufe des Staatsgebiets (HT-E29).
##
## Zwei Zeilen und nicht eine, weil beim Wachsen genau dazwischen der Fehler
## sitzen kann: steht das Rathaus schon auf 10, während das Gebiet noch 16
## Felder breit ist, liegt es an der Stufen-Regel; stimmen beide und die Karte
## fehlt trotzdem, liegt es an der Plattform. Ohne diese Auskunft ist „die neue
## Karte kommt nicht" nicht auseinanderzuhalten.
func _update_land_stage() -> void:
	var level: int = ProgressionCore.town_hall_level(_grid.get_all_buildings())
	_set_value("town_hall", str(level))

	var edge: int = _grid.get_active_area_size()
	if _land_stages == null:
		_set_value("land_stage", "%d x %d (keine Stufen)" % [edge, edge])
		return

	var stage: LandStageData = _land_stages.get_current()
	var next: int = _land_stages.next_town_hall_level()
	var outlook: String = "letzte Stufe"
	if next > 0:
		outlook = "naechste ab Rathaus %d" % next
	_set_value(
		"land_stage",
		"%d x %d · %s · %s" % [edge, edge, stage.id if stage != null else "-", outlook]
	)
