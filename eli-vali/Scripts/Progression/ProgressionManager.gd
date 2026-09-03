extends Node
class_name ProgressionCore
## Fach-Manager der Säule "Wissen" (Autoload-Name "ProgressionManager").
##
## Verantwortlich für die Wissens-Ressource (HT-E11):
##  - `knowledge_per_minute`: Summe der `BuildingData.knowledge`-Werte aller
##    platzierten Gebäude, bei jeder Grid-Änderung frisch aus der Gebäudeliste
##    abgeleitet (gleiches Muster wie `EconomyLedger.income_per_minute`).
##  - Wissens-Tick: ein `Timer` schreibt die Minutenrate anteilig auf
##    `GameManager.knowledge`, zeitbasiert und damit unabhängig von der Framerate
##    (gleiches Muster wie der Einnahmen-Tick im EconomyManager).
##  - Abzugs-API (`can_afford_knowledge`, `spend_knowledge`): dieser Manager ist
##    der einzige Schreiber von `GameManager.knowledge` außerhalb von
##    Debug-Werkzeugen (gleiches Muster wie `EconomyLedger` bei `money`), damit
##    spätere Systeme (Skill-Tree, HT-E12) Wissen kontrolliert abziehen können.
##
## Staatskapazität (HT-E13): dieser Manager ist außerdem der einzige Schreiber
## von `GameManager.state_capacity_used` / `_max`. Die Kapazität fasst Energie,
## Wasser, Infrastruktur und Verwaltung abstrakt zusammen (Workaround statt eines
## Versorgungsnetzes). `used` ist die Summe von `BuildingData.state_capacity_cost`
## aller Gebäude, `max` die Summe der von Versorgungsbauten (Regierung, je nach
## `level`) gelieferten Kapazität – beides bei jedem `GridManager.cell_changed`
## frisch abgeleitet. `has_capacity_for()` beantwortet dem BuildController, ob ein
## weiterer Bau in die freie Kapazität passt.
##
## Zuständig wird später zusätzlich: Staatslevel-Aufstieg anhand der Auslastung
## (HT-E15). Kommunikation läuft ausschließlich über Signale, nie über harte
## Knoten-Pfade.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager und EconomyLedger/EconomyManager), damit andere Systeme
## sie typisiert über `get_node("/root/ProgressionManager") as ProgressionCore`
## ansprechen können, ohne beim Parsen von der Autoload-Reihenfolge abzuhängen.

## Abstand zwischen zwei Wissens-Gutschriften in Sekunden. Kleiner = flüssiger
## steigendes Wissen, größer = weniger Timer-Aufrufe. Bewusst als Konstante,
## damit der Wert beim Balancing an einer Stelle liegt.
const TICK_INTERVAL_SECONDS: float = 1.0

## Sekunden pro Minute – `BuildingData.knowledge` ist als Rate "pro Minute"
## definiert.
const SECONDS_PER_MINUTE: float = 60.0

## Feuert, wenn sich die Wissensrate ändert (Bau / Abriss von Bildungsgebäuden).
## Wert ist Wissen pro Minute – Andockpunkt fürs Overlay (HT-E11).
signal knowledge_per_minute_changed(value: float)

## Aktuelle Wissensrate (Wissen pro Minute) aus allen platzierten Gebäuden.
## Wird nur intern geschrieben; Außenstehende lesen den Wert oder hören auf
## `knowledge_per_minute_changed`.
var knowledge_per_minute: float = 0.0

## Skill-Multiplikator auf die Wissensrate (HT-E12, `SkillData.effect_type`
## &"knowledge_multiplier"). 1.0 = kein Bonus. Einziger Schreiber: `SkillManager`.
var knowledge_multiplier: float = 1.0

# Der GameState-Singleton (Autoload-Name "GameManager") und das Datengrid
# (Autoload-Name "GridManager"). Über den /root-Pfad geholt, damit der Parser
# nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")

var _tick_timer: Timer


func _ready() -> void:
	# Progression reagiert auf verfügbares Wissen und die Auslastung der
	# Staatskapazität.
	_game_state.knowledge_changed.connect(_on_knowledge_changed)
	_game_state.state_capacity_used_changed.connect(_on_state_capacity_changed)
	_game_state.state_capacity_max_changed.connect(_on_state_capacity_changed)

	# Bei jeder Belegung / Freigabe die Wissensrate (HT-E11) und die
	# Staatskapazität (HT-E13) neu aus dem Grid ableiten.
	_grid.cell_changed.connect(_on_cell_changed)
	_recompute_knowledge_per_minute()
	_recompute_state_capacity()

	_tick_timer = Timer.new()
	_tick_timer.name = "KnowledgeTick"
	_tick_timer.wait_time = TICK_INTERVAL_SECONDS
	_tick_timer.autostart = true
	add_child(_tick_timer)
	_tick_timer.timeout.connect(_on_knowledge_tick)


func _on_knowledge_changed(_value: float) -> void:
	# TODO(HT-E12): Freischaltbare Skills / Aufstiegsbedingungen prüfen.
	pass


func _on_state_capacity_changed(_value: int) -> void:
	# TODO(HT-E15): Staatslevel-Aufstieg anhand der Kapazitäts-Auslastung prüfen.
	pass


# --- Abzugs-API ---------------------------------------------------------------

## Reicht das aktuelle Wissen für `amount`?
func can_afford_knowledge(amount: float) -> bool:
	return amount <= _game_state.knowledge


## Zieht `amount` vom Wissen ab, wenn es reicht. Gibt `true` bei Erfolg zurück,
## `false` (ohne jede Änderung) bei zu wenig Wissen oder negativem Betrag.
func spend_knowledge(amount: float) -> bool:
	if amount < 0.0 or not can_afford_knowledge(amount):
		return false
	_game_state.knowledge -= amount
	return true


## Schreibt `amount` dem Wissen gut (Wissens-Tick). Beträge <= 0 werden ignoriert.
func earn_knowledge(amount: float) -> void:
	if amount <= 0.0:
		return
	_game_state.knowledge += amount


# --- Skill-Effekte (HT-E12) ---------------------------------------------------

## Setzt `knowledge_multiplier` (Gesamtsumme aus gekauften Skills, 1.0 = kein
## Bonus) und rechnet die Wissensrate sofort neu, damit der Effekt messbar wirkt.
func set_knowledge_multiplier(value: float) -> void:
	if is_equal_approx(value, knowledge_multiplier):
		return
	knowledge_multiplier = value
	_recompute_knowledge_per_minute()


# --- Wissensrate ---------------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_recompute_knowledge_per_minute()
	_recompute_state_capacity()


## Leitet `knowledge_per_minute` frisch aus allen belegten Zellen ab (gleiches
## Muster wie `EconomyLedger._recompute_income`). Neuberechnung statt
## Delta-Buchhaltung, damit der Wert nie von der Gebäudeliste abdriftet.
##
## TODO(HT-E11-Folgeticket): optionaler Bevölkerungs-/Bildungsfaktor auf die
## Rate, analog zum Job-Deckungsgrad in `EconomyLedger.productivity_factor`.
func _recompute_knowledge_per_minute() -> void:
	var total: float = sum_knowledge(_grid.get_all_buildings()) * knowledge_multiplier
	if is_equal_approx(total, knowledge_per_minute):
		return
	knowledge_per_minute = total
	knowledge_per_minute_changed.emit(knowledge_per_minute)


func _on_knowledge_tick() -> void:
	earn_knowledge(tick_knowledge(knowledge_per_minute, TICK_INTERVAL_SECONDS))


# --- Staatskapazität (HT-E13) -----------------------------------------------

## Leitet `state_capacity_used` (Verbrauch aller Gebäude) und
## `state_capacity_max` (Angebot der Versorgungsbauten je Level) frisch aus dem
## Grid ab und schreibt sie nach `GameManager`. Neuberechnung statt
## Delta-Buchhaltung, damit die Werte nie von der Gebäudeliste abdriften
## (gleiches Muster wie `_recompute_knowledge_per_minute` und
## `PopulationRegister._recompute_housing_capacity`). Die GameManager-Setter
## klemmen auf `>= 0` und feuern ihre Signale nur bei echter Änderung.
func _recompute_state_capacity() -> void:
	var buildings: Array = _grid.get_all_buildings()
	_game_state.state_capacity_used = sum_capacity_cost(buildings)
	_game_state.state_capacity_max = sum_capacity_supply(buildings)


## Passt ein zusätzlicher Verbrauch von `additional_cost` noch in die freie
## Staatskapazität? Der BuildController fragt das vor jedem Platzieren ab
## (HT-46/#62). Negativer Verbrauch (kein Gebäudetyp hat das) gilt als passend.
func has_capacity_for(additional_cost: int) -> bool:
	return can_place(
		_game_state.state_capacity_used, _game_state.state_capacity_max, additional_cost
	)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Summe der `knowledge`-Werte einer Gebäudeliste (HT-E11). Knoten, die kein
## `Building` sind oder keine `BuildingData` tragen, zählen als 0.
static func sum_knowledge(buildings: Array) -> float:
	var total: float = 0.0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.knowledge
	return total


## Anteiliges Wissen, das eine Minutenrate in `interval_seconds` abwirft
## (gleiches Muster wie `EconomyLedger.tick_earnings`).
static func tick_knowledge(rate_per_minute: float, interval_seconds: float) -> float:
	return rate_per_minute * (interval_seconds / SECONDS_PER_MINUTE)


## Summe der `state_capacity_cost`-Werte einer Gebäudeliste (HT-45/#61). Knoten,
## die kein `Building` sind oder keine `BuildingData` tragen, zählen als 0.
static func sum_capacity_cost(buildings: Array) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.state_capacity_cost
	return total


## Summe der gelieferten Staatskapazität einer Gebäudeliste (HT-46/#62): pro
## Gebäude der zum `level` passende Eintrag aus `state_capacity_per_level`.
## Gebäude ohne Einträge (Nicht-Versorgungsbauten) liefern 0.
static func sum_capacity_supply(buildings: Array) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += capacity_for_level(building.data.state_capacity_per_level, building.data.level)
	return total


## Gelieferte Kapazität eines Versorgungsbaus auf `level` (1-basiert). Leere Liste
## -> 0. Levels über die Listenlänge hinaus nutzen den letzten (höchsten)
## Eintrag, Levels unter 1 den ersten – so bleibt der Wert immer definiert.
static func capacity_for_level(per_level: PackedInt32Array, level: int) -> int:
	if per_level.is_empty():
		return 0
	return per_level[clampi(level - 1, 0, per_level.size() - 1)]


## Passt ein zusätzlicher Verbrauch von `additional_cost` noch in die freie
## Kapazität (`max - used`)? Rein rechnerisch, damit die Bau-Sperre ohne Autoload
## testbar ist (HT-46/#62).
static func can_place(used: int, max_capacity: int, additional_cost: int) -> bool:
	return used + additional_cost <= max_capacity
