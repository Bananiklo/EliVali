extends Node
class_name EconomyLedger
## Fach-Manager der Säule "Wirtschaft" (Autoload-Name "EconomyManager").
##
## Verantwortlich für den Geld-Kreislauf (HT-E6):
##  - Kauf-/Erstattungs-API (`can_afford`, `spend`, `earn`) – der einzige
##    Schreiber von `GameManager.money` außerhalb von Debug-Werkzeugen.
##  - `income_per_minute`: Summe der `income`-Werte aller platzierten Gebäude,
##    bei jeder Grid-Änderung frisch aus der Gebäudeliste abgeleitet.
##  - Einnahmen-Tick: ein `Timer` schreibt die Minutenrate anteilig auf `money`,
##    zeitbasiert und damit unabhängig von der Framerate.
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

## Aktuelle Einkommensrate (Geld pro Minute) aus allen platzierten Gebäuden.
## Wird nur intern geschrieben; Außenstehende lesen den Wert oder hören auf
## `income_per_minute_changed`.
var income_per_minute: float = 0.0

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


## Schreibt `amount` dem Geld gut (Abriss-Erstattung, Einnahmen-Tick, später
## Steuereinnahmen). Beträge <= 0 werden ignoriert.
func earn(amount: float) -> void:
	if amount <= 0.0:
		return
	_game_state.money += amount


# --- Einkommensrate ----------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_recompute_income()


## Leitet `income_per_minute` frisch aus allen belegten Zellen ab. Neuberechnung
## statt Delta-Buchhaltung, damit der Wert nie von der Gebäudeliste abdriftet.
func _recompute_income() -> void:
	var total: float = sum_income(_grid.get_all_buildings())
	if is_equal_approx(total, income_per_minute):
		return
	income_per_minute = total
	income_per_minute_changed.emit(income_per_minute)


func _on_income_tick() -> void:
	earn(tick_earnings(income_per_minute, TICK_INTERVAL_SECONDS))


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
