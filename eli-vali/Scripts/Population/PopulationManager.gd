extends Node
class_name PopulationRegister
## Fach-Manager der Säule "Bevölkerung" (Autoload-Name "PopulationManager").
##
## Verantwortlich für Wohnraum und Zuzug (HT-E7):
##  - `housing_capacity`: Summe der `population_capacity`-Werte aller platzierten
##    Gebäude, bei jeder Grid-Änderung frisch aus der Gebäudeliste abgeleitet.
##  - Zuzugs-Tick: ein `Timer` lässt `GameManager.population` zeitbasiert und
##    schrittweise Richtung `housing_capacity` wachsen und stoppt exakt dort.
##  - Steuer-Bremse (HT-E8): ein hoher `GameManager.tax_rate` senkt die
##    Zuzugsrate, ein niedriger erhöht sie – über `tax_growth_factor()` in
##    `get_growth_rate_per_minute()`, nicht am Tick selbst.
##  - Dieser Manager ist der einzige Schreiber von `GameManager.population`
##    außerhalb von Debug-Werkzeugen und hält damit die Invariante
##    `population <= housing_capacity`.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager und EconomyLedger/EconomyManager), damit andere Systeme
## sie typisiert über `get_node("/root/PopulationManager") as PopulationRegister`
## ansprechen können, ohne beim Parsen von der Autoload-Reihenfolge abzuhängen.

## Abstand zwischen zwei Zuzugs-Schritten in Sekunden. Kleiner = flüssiger
## steigende Bevölkerung, größer = weniger Timer-Aufrufe. Bewusst als Konstante,
## damit der Wert beim Balancing an einer Stelle liegt.
const GROWTH_TICK_INTERVAL_SECONDS: float = 1.0

## Sekunden pro Minute – die Zuzugsrate ist als Rate "pro Minute" definiert.
const SECONDS_PER_MINUTE: float = 60.0

## Grund-Zuzug in Einwohnern pro Minute, solange Wohnraum frei ist. Zentraler
## Balancing-Wert und Andockpunkt für spätere Modifikatoren (Zufriedenheit
## HT-E9, Wissen HT-E11) – diese greifen über `get_growth_rate_per_minute()` an,
## nicht am Tick selbst.
const BASE_GROWTH_PER_MINUTE: float = 6.0

## Steuer-Modifikator auf die Zuzugsrate (HT-E8): der Zielkonflikt Geld gegen
## Wachstum. Bei `TAX_GROWTH_REFERENCE_RATE` ist der Faktor exakt 1.0; darüber
## sinkt der Zuzug, darunter steigt er. `TAX_GROWTH_SENSITIVITY` ist die
## Faktor-Änderung pro vollem Steuersatz-Punkt (1.0 = 100 %); der Faktor wird
## auf `[MIN, MAX]` geklemmt. Alle Werte hier gebündelt fürs Balancing.
const TAX_GROWTH_REFERENCE_RATE: float = 0.10
const TAX_GROWTH_SENSITIVITY: float = 3.0
const TAX_GROWTH_FACTOR_MIN: float = 0.1
const TAX_GROWTH_FACTOR_MAX: float = 2.0

## Feuert, wenn sich die Wohnkapazität ändert (Bau / Abriss von Wohngebäuden).
signal housing_capacity_changed(value: int)

## Gesamte Wohnkapazität aus allen platzierten Gebäuden. Wird nur intern
## geschrieben; Außenstehende lesen den Wert oder hören auf
## `housing_capacity_changed`.
var housing_capacity: int = 0

# Der GameState-Singleton (Autoload-Name "GameManager") und das Datengrid
# (Autoload-Name "GridManager"). Über den /root-Pfad geholt, damit der Parser
# nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")

# Exakter Bevölkerungsstand als Fließkommazahl. `GameManager.population` ist ein
# `int` (Leaderboard-Stat), der Zuzug wächst aber anteilig pro Tick. Die
# Nachkommastelle wird hier gehalten und nur der abgerundete Wert nach außen
# geschrieben, damit die Bevölkerung schrittweise statt sprunghaft steigt.
var _population_exact: float = 0.0

var _growth_timer: Timer


func _ready() -> void:
	_population_exact = float(_game_state.population)

	# Bei jeder Belegung / Freigabe die Wohnkapazität neu aus dem Grid ableiten.
	_grid.cell_changed.connect(_on_cell_changed)
	_recompute_housing_capacity()

	# Der Zuzug wird später über die Zufriedenheit moduliert (HT-E9).
	_game_state.happiness_changed.connect(_on_happiness_changed)

	_growth_timer = Timer.new()
	_growth_timer.name = "GrowthTick"
	_growth_timer.wait_time = GROWTH_TICK_INTERVAL_SECONDS
	_growth_timer.autostart = true
	add_child(_growth_timer)
	_growth_timer.timeout.connect(_on_growth_tick)


# --- Zuzugsrate --------------------------------------------------------------

## Aktuelle Zuzugsrate in Einwohnern pro Minute: Grundrate mal Steuer-Faktor
## (HT-E8). Spätere Säulen (Zufriedenheit HT-E9, Wissen HT-E11) hängen hier
## weitere Modifikatoren ein, statt den Tick selbst anzufassen. Der Tick liest
## den Wert bei jedem Schritt frisch, daher wirkt eine Steuersatz-Änderung sofort.
func get_growth_rate_per_minute() -> float:
	return BASE_GROWTH_PER_MINUTE * tax_growth_factor(_game_state.tax_rate)


func _on_happiness_changed(_value: float) -> void:
	# TODO(HT-E9): Zuzugsrate anhand der Zufriedenheit anpassen
	# (Modifikator in `get_growth_rate_per_minute()`).
	pass


# --- Wohnkapazität ---------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_recompute_housing_capacity()


## Leitet `housing_capacity` frisch aus allen belegten Zellen ab. Neuberechnung
## statt Delta-Buchhaltung, damit der Wert nie von der Gebäudeliste abdriftet
## (gleiches Muster wie `EconomyLedger._recompute_income`).
func _recompute_housing_capacity() -> void:
	var total: int = sum_population_capacity(_grid.get_all_buildings())
	if total != housing_capacity:
		housing_capacity = total
		housing_capacity_changed.emit(housing_capacity)

	# Invariante halten: nach einem Abriss darf die Bevölkerung die neue,
	# kleinere Kapazität nicht überschreiten.
	_clamp_population_to_capacity()


# --- Zuzug ----------------------------------------------------------------

func _on_growth_tick() -> void:
	_population_exact = grow_toward(
		_population_exact,
		float(housing_capacity),
		get_growth_rate_per_minute(),
		GROWTH_TICK_INTERVAL_SECONDS
	)
	_write_population()


func _clamp_population_to_capacity() -> void:
	if _population_exact > float(housing_capacity):
		_population_exact = float(housing_capacity)
		_write_population()


## Schreibt den abgerundeten Bevölkerungsstand nach `GameManager`. Der Setter
## dort feuert `population_changed` nur bei echter Änderung.
func _write_population() -> void:
	_game_state.population = floori(_population_exact)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Summe der `population_capacity`-Werte einer Gebäudeliste. Knoten, die kein
## `Building` sind oder keine `BuildingData` tragen, zählen als 0.
static func sum_population_capacity(buildings: Array) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.population_capacity
	return total


## Nächster exakter Bevölkerungsstand nach einem Tick: wächst mit
## `rate_per_minute` anteilig zum Intervall Richtung `capacity` und stoppt exakt
## dort. Ist die Kapazität schon erreicht (oder wegen Abriss unterschritten),
## bleibt der Wert unverändert – Schrumpfen übernimmt der Kapazitäts-Clamp.
static func grow_toward(
	current: float, capacity: float, rate_per_minute: float, interval_seconds: float
) -> float:
	if current >= capacity:
		return current
	var step: float = rate_per_minute * (interval_seconds / SECONDS_PER_MINUTE)
	return minf(current + step, capacity)


## Multiplikator auf die Grund-Zuzugsrate abhängig vom Steuersatz (HT-E8):
## linear um `TAX_GROWTH_REFERENCE_RATE` herum, geklemmt auf
## `[TAX_GROWTH_FACTOR_MIN, TAX_GROWTH_FACTOR_MAX]`. > 1.0 bei niedriger Steuer,
## < 1.0 bei hoher – bei 25 % wächst die Bevölkerung spürbar langsamer als bei 5 %.
static func tax_growth_factor(tax_rate: float) -> float:
	var raw: float = 1.0 - TAX_GROWTH_SENSITIVITY * (tax_rate - TAX_GROWTH_REFERENCE_RATE)
	return clampf(raw, TAX_GROWTH_FACTOR_MIN, TAX_GROWTH_FACTOR_MAX)
