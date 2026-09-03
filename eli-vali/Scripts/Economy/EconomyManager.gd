extends Node
class_name EconomyLedger
## Fach-Manager der Säule "Wirtschaft" (Autoload-Name "EconomyManager").
##
## Verantwortlich für den Geld-Kreislauf (HT-E6):
##  - Kauf-/Erstattungs-API (`can_afford`, `spend`, `earn`) – der einzige
##    Schreiber von `GameManager.money` außerhalb von Debug-Werkzeugen.
##  - `income_per_minute`: Summe der `income`-Werte aller platzierten Gebäude,
##    bei jeder Grid-Änderung frisch aus der Gebäudeliste abgeleitet.
##  - `tax_income_per_minute` (HT-E8): Steuereinnahmen `population × tax_rate`,
##    ein eigener Posten neben dem Gebäude-Einkommen. Wird bei jeder Änderung
##    der Bevölkerung oder des Steuersatzes frisch berechnet.
##  - Steuersatz-Bedienung (HT-E8): `step_tax_rate()` schaltet `GameManager.tax_rate`
##    über die konfigurierbaren `GameState.TAX_RATE_STEPS`.
##  - Einnahmen-Tick: ein `Timer` schreibt die Gesamt-Minutenrate (Gebäude +
##    Steuern) anteilig auf `money`, zeitbasiert und damit unabhängig von der
##    Framerate.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager), damit andere Systeme sie typisiert über
## `get_node("/root/EconomyManager") as EconomyLedger` ansprechen können, ohne
## beim Parsen von der Autoload-Reihenfolge abzuhängen.

## Abstand zwischen zwei Einnahmen-Gutschriften in Sekunden. Kleiner = flüssiger
## steigendes Geld, größer = weniger Timer-Aufrufe. Bewusst als Konstante, damit
## der Wert beim Balancing an einer Stelle liegt.
const TICK_INTERVAL_SECONDS: float = 1.0

## Sekunden pro Minute – `BuildingData.income` ist als Rate "pro Minute" definiert.
const SECONDS_PER_MINUTE: float = 60.0

## Feuert, wenn sich die Einkommensrate ändert (Bau / Abriss). Wert ist Geld pro
## Minute.
signal income_per_minute_changed(value: float)

## Feuert, wenn sich die Steuereinnahmen ändern (Bevölkerung oder Steuersatz).
## Wert ist Geld pro Minute (HT-E8).
signal tax_income_per_minute_changed(value: float)

## Aktuelle Einkommensrate (Geld pro Minute) aus allen platzierten Gebäuden.
## Wird nur intern geschrieben; Außenstehende lesen den Wert oder hören auf
## `income_per_minute_changed`.
var income_per_minute: float = 0.0

## Aktuelle Steuereinnahmen (Geld pro Minute) aus `population × tax_rate`.
## Eigener Posten neben `income_per_minute`; nur intern geschrieben.
var tax_income_per_minute: float = 0.0

# Der GameState-Singleton (Autoload-Name "GameManager") und das Datengrid
# (Autoload-Name "GridManager"). Über den /root-Pfad geholt, damit der Parser
# nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")

var _tick_timer: Timer


func _ready() -> void:
	# Bei jeder Belegung / Freigabe die Einkommensrate neu aus dem Grid ableiten.
	_grid.cell_changed.connect(_on_cell_changed)
	_recompute_income()

	# Steuereinnahmen hängen an Bevölkerung und Steuersatz (HT-E8).
	_game_state.population_changed.connect(_on_population_changed)
	_game_state.tax_rate_changed.connect(_on_tax_rate_changed)
	_recompute_tax_income()

	_tick_timer = Timer.new()
	_tick_timer.name = "IncomeTick"
	_tick_timer.wait_time = TICK_INTERVAL_SECONDS
	_tick_timer.autostart = true
	add_child(_tick_timer)
	_tick_timer.timeout.connect(_on_income_tick)


# --- Kauf- / Erstattungs-API ---------------------------------------------------

## Reicht das aktuelle Geld für `amount`?
func can_afford(amount: float) -> bool:
	return amount <= _game_state.money


## Zieht `amount` vom Geld ab, wenn es reicht. Gibt `true` bei Erfolg zurück,
## `false` (ohne jede Änderung) bei zu wenig Geld oder negativem Betrag.
func spend(amount: float) -> bool:
	if amount < 0.0 or not can_afford(amount):
		return false
	_game_state.money -= amount
	return true


## Schreibt `amount` dem Geld gut (Abriss-Erstattung, Einnahmen-Tick inkl.
## Steuereinnahmen). Beträge <= 0 werden ignoriert.
func earn(amount: float) -> void:
	if amount <= 0.0:
		return
	_game_state.money += amount


# --- Steuersatz-Bedienung (HT-E8) -------------------------------------------

## Schaltet `GameManager.tax_rate` um eine Stufe weiter: `direction > 0` erhöht,
## `direction < 0` senkt. An den Enden der `GameState.TAX_RATE_STEPS`-Liste
## bleibt der Satz stehen. Das Einkommen reagiert über `tax_rate_changed` sofort.
func step_tax_rate(direction: int) -> void:
	_game_state.tax_rate = next_tax_rate(
		_game_state.tax_rate, GameState.TAX_RATE_STEPS, direction
	)


# --- Einkommensrate ----------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_recompute_income()


func _on_population_changed(_value: int) -> void:
	_recompute_tax_income()


func _on_tax_rate_changed(_value: float) -> void:
	_recompute_tax_income()


## Leitet `income_per_minute` frisch aus allen belegten Zellen ab. Neuberechnung
## statt Delta-Buchhaltung, damit der Wert nie von der Gebäudeliste abdriftet.
func _recompute_income() -> void:
	var total: float = sum_income(_grid.get_all_buildings())
	if is_equal_approx(total, income_per_minute):
		return
	income_per_minute = total
	income_per_minute_changed.emit(income_per_minute)


## Leitet `tax_income_per_minute` frisch aus Bevölkerung und Steuersatz ab.
func _recompute_tax_income() -> void:
	var total: float = tax_income(_game_state.population, _game_state.tax_rate)
	if is_equal_approx(total, tax_income_per_minute):
		return
	tax_income_per_minute = total
	tax_income_per_minute_changed.emit(tax_income_per_minute)


## Gesamte Einnahmenrate pro Minute: Gebäude-Einkommen plus Steuereinnahmen.
## Andockpunkt für den Tick und spätere Einkommens-Modifikatoren.
func get_total_income_per_minute() -> float:
	return income_per_minute + tax_income_per_minute


func _on_income_tick() -> void:
	earn(tick_earnings(get_total_income_per_minute(), TICK_INTERVAL_SECONDS))


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Summe der `income`-Werte einer Gebäudeliste. Knoten, die kein `Building` sind
## oder keine `BuildingData` tragen, zählen als 0.
static func sum_income(buildings: Array) -> float:
	var total: float = 0.0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.income
	return total


## Anteiliger Geldbetrag, den eine Minutenrate in `interval_seconds` abwirft.
static func tick_earnings(income_per_minute_rate: float, interval_seconds: float) -> float:
	return income_per_minute_rate * (interval_seconds / SECONDS_PER_MINUTE)


## Steuereinnahmen pro Minute: `population × tax_rate` (HT-E8). Skaliert linear
## mit beiden Größen; `tax_rate` ist der Anteil (0.10 = 10 %).
static func tax_income(population: int, tax_rate: float) -> float:
	return float(population) * tax_rate


## Nächste Steuersatz-Stufe aus `steps` relativ zur aktuell nächstgelegenen:
## `direction > 0` eine Stufe höher, `direction < 0` eine Stufe tiefer, an den
## Enden bleibt der Wert stehen. Leere Liste -> `current` unverändert.
static func next_tax_rate(current: float, steps: Array, direction: int) -> float:
	if steps.is_empty():
		return current
	var index: int = 0
	var best_distance: float = absf(float(steps[0]) - current)
	for i in steps.size():
		var distance: float = absf(float(steps[i]) - current)
		if distance < best_distance:
			best_distance = distance
			index = i
	var next_index: int = clampi(index + signi(direction), 0, steps.size() - 1)
	return float(steps[next_index])
