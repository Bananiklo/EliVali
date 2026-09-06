extends Node
class_name GameState
## Zentrales Singleton für den globalen Spielzustand ("GameState").
##
## Als Autoload trägt dieser Knoten den Namen `GameManager`. Die Klasse heißt
## bewusst anders (`GameState`), damit Fach-Manager den Singleton typisiert über
## `get_node("/root/GameManager") as GameState` ansprechen können, ohne beim
## Parsen von der Autoload-Registrierungsreihenfolge abzuhängen.
##
## Der GameManager hält ausschließlich Daten und meldet Änderungen per Signal.
## Jegliche Berechnungs- und Balancing-Logik gehört in die Fach-Manager
## (EconomyManager, PopulationManager, ProgressionManager) – dieser Autoload
## bleibt bewusst "dumm".

# --- Zentrale Startwerte -------------------------------------------------------
# Alle balancing-relevanten Ausgangswerte stehen hier gebündelt, damit sie
# nicht über den Code verstreut sind.
const START_MONEY: float = 1000.0
const START_POPULATION: int = 0
# Startwert der Zufriedenheit (HT-E9). Deckt sich mit `PopulationRegister.BASE_HAPPINESS`,
# damit das Overlay schon vor der ersten Neuberechnung im PopulationManager 70 zeigt.
const START_HAPPINESS: float = 70.0
const START_KNOWLEDGE: float = 0.0
const START_STATE_LEVEL: int = 1
# Staatskapazität (HT-E13): abstrakte Sammelressource für Energie, Wasser,
# Infrastruktur und Verwaltung – ein Workaround statt eines eigenen
# Versorgungsnetzes. `state_capacity_used` ist die Summe des Verbrauchs aller
# Gebäude (`BuildingData.state_capacity_cost`), `state_capacity_max` die von den
# Versorgungsbauten (Rathaus, je nach Level) gelieferte Kapazität. Beide Werte
# leitet der ProgressionManager frisch aus der Gebäudeliste ab; ohne Rathaus
# ist `max` 0 und es lässt sich nichts Verbrauchendes bauen. Startwerte 0, bis
# die erste Neuberechnung im ProgressionManager läuft.
const START_STATE_CAPACITY_USED: int = 0
const START_STATE_CAPACITY_MAX: int = 0
const START_TAX_RATE: float = 0.10

# --- Grenzwerte --------------------------------------------------------------
const MIN_HAPPINESS: float = 0.0
const MAX_HAPPINESS: float = 100.0
const MIN_TAX_RATE: float = 0.0
const MAX_TAX_RATE: float = 1.0

# Wählbare Steuersatz-Stufen (HT-E8). Reine Daten – die Auswahl-Logik liegt im
# EconomyManager (`step_tax_rate` / `next_tax_rate`). Aufsteigend sortiert und
# `START_TAX_RATE` ist ein Element der Liste.
const TAX_RATE_STEPS: Array[float] = [0.05, 0.10, 0.15, 0.20, 0.25]

# --- Signale ---------------------------------------------------------------
# Pro State-Feld genau ein "_changed"-Signal. Feuert nur bei echter Änderung.
signal money_changed(value: float)
signal population_changed(value: int)
signal happiness_changed(value: float)
signal knowledge_changed(value: float)
signal state_level_changed(value: int)
signal state_capacity_used_changed(value: int)
signal state_capacity_max_changed(value: int)
signal tax_rate_changed(value: float)

## Ein Gebäudetyp wurde in diesem Staat zum **ersten Mal** platziert (HT-193).
## Feuert genau einmal je Typ und Spielstand; Bau-Karte und Platzier-Vorschau
## wechseln daraufhin von der schwarzen Silhouette auf die echte Ansicht.
signal building_discovered(id: StringName)

# --- Interne Felder --------------------------------------------------------
# Streng typisiert, nur über die Properties unten schreibbar.
var _money: float = START_MONEY
var _population: int = START_POPULATION
var _happiness: float = START_HAPPINESS
var _knowledge: float = START_KNOWLEDGE
var _state_level: int = START_STATE_LEVEL
var _state_capacity_used: int = START_STATE_CAPACITY_USED
var _state_capacity_max: int = START_STATE_CAPACITY_MAX
var _tax_rate: float = START_TAX_RATE

## Der nächste Weltstart ist der **erste Blick** auf einen frischen Staat
## (HT-173): der Startbildschirm setzt das beim „Neues Spiel", die Kamera holt
## es sich beim Aufbauen ab und fährt einmal in den Staat hinein.
##
## Bewusst kein gespeicherter Zustand, sondern eine Übergabe zwischen zwei
## Szenen: nach dem Abholen ist es wieder `false`, und ein geladener Spielstand
## setzt es nie.
var pending_intro: bool = false

# Entdeckte Gebäudetypen (HT-193): id (StringName) -> true. Ein Dictionary statt
# eines Arrays, damit die Abfrage in der Bau-Leiste je Karte konstant bleibt.
# Fortschritt *dieses* Staates – wird von `reset_state()` geleert und liegt
# darum im Spielstand, nicht in den Einstellungen.
var _discovered_buildings: Dictionary = {}

# --- Properties mit Settern -------------------------------------------------
# Schreibzugriffe laufen über die Setter, damit jede Änderung ein Signal feuert.

var money: float:
	get:
		return _money
	set(value):
		if is_equal_approx(value, _money):
			return
		_money = value
		money_changed.emit(_money)

var population: int:
	get:
		return _population
	set(value):
		var clamped: int = max(0, value)
		if clamped == _population:
			return
		_population = clamped
		population_changed.emit(_population)

var happiness: float:
	get:
		return _happiness
	set(value):
		var clamped: float = clampf(value, MIN_HAPPINESS, MAX_HAPPINESS)
		if is_equal_approx(clamped, _happiness):
			return
		_happiness = clamped
		happiness_changed.emit(_happiness)

var knowledge: float:
	get:
		return _knowledge
	set(value):
		var clamped: float = maxf(0.0, value)
		if is_equal_approx(clamped, _knowledge):
			return
		_knowledge = clamped
		knowledge_changed.emit(_knowledge)

var state_level: int:
	get:
		return _state_level
	set(value):
		if value == _state_level:
			return
		_state_level = value
		state_level_changed.emit(_state_level)

var state_capacity_used: int:
	get:
		return _state_capacity_used
	set(value):
		var clamped: int = max(0, value)
		if clamped == _state_capacity_used:
			return
		_state_capacity_used = clamped
		state_capacity_used_changed.emit(_state_capacity_used)

var state_capacity_max: int:
	get:
		return _state_capacity_max
	set(value):
		var clamped: int = max(0, value)
		if clamped == _state_capacity_max:
			return
		_state_capacity_max = clamped
		state_capacity_max_changed.emit(_state_capacity_max)

var tax_rate: float:
	get:
		return _tax_rate
	set(value):
		var clamped: float = clampf(value, MIN_TAX_RATE, MAX_TAX_RATE)
		if is_equal_approx(clamped, _tax_rate):
			return
		_tax_rate = clamped
		tax_rate_changed.emit(_tax_rate)


# --- Entdeckte Gebäudetypen (HT-193) ---------------------------------------
# „Du darfst" (Staatslevel, `BuildingData.unlock_level`) und „du hast" (dieser
# Zustand) sind zwei verschiedene Dinge: erst der tatsächliche Bau eines Typs
# deckt seine Ansicht auf der Bau-Karte und in der Platzier-Vorschau auf. Ein
# Abriss nimmt das nicht zurück – entdeckt bleibt entdeckt.

## Wurde dieser Gebäudetyp in diesem Staat schon einmal platziert?
func is_building_discovered(id: StringName) -> bool:
	return _discovered_buildings.has(id)


## Merkt einen Gebäudetyp als entdeckt vor. Gibt `true` zurück, wenn das der
## erste Bau war (dann feuert auch `building_discovered`) – so bleibt der
## Freischalt-Moment für die UI erkennbar.
func discover_building(id: StringName) -> bool:
	if id.is_empty() or _discovered_buildings.has(id):
		return false
	_discovered_buildings[id] = true
	building_discovered.emit(id)
	return true


## Alle entdeckten Typ-ids als `String`-Liste (Spielstand-tauglich, HT-193).
func get_discovered_buildings() -> Array:
	var ids: Array = []
	for id in _discovered_buildings:
		ids.append(String(id))
	return ids


## Setzt den Entdeckt-Zustand aus dem Spielstand. Ersetzt den bisherigen Stand
## vollständig und feuert **kein** `building_discovered` – das Wiederherstellen
## eines Spielstands ist kein Freischalt-Moment, den die UI feiern sollte.
func set_discovered_buildings(ids: Array) -> void:
	_discovered_buildings.clear()
	for raw in ids:
		var id := StringName(raw)
		if not id.is_empty():
			_discovered_buildings[id] = true

# --- Öffentliche Helfer ---------------------------------------------------

## Setzt den kompletten State auf die Startwerte zurück (z. B. für Tests /
## einen Neustart). Feuert für jedes geänderte Feld das passende Signal.
func reset_state() -> void:
	money = START_MONEY
	population = START_POPULATION
	happiness = START_HAPPINESS
	knowledge = START_KNOWLEDGE
	state_level = START_STATE_LEVEL
	state_capacity_used = START_STATE_CAPACITY_USED
	state_capacity_max = START_STATE_CAPACITY_MAX
	tax_rate = START_TAX_RATE
	_discovered_buildings.clear()

## Sendet für jedes Feld das aktuelle Signal erneut. Nützlich für Zuhörer, die
## sich erst nach der Initialisierung verbinden (z. B. das Debug-Overlay) und
## den aktuellen Stand einmalig abgreifen wollen.
func broadcast_state() -> void:
	money_changed.emit(_money)
	population_changed.emit(_population)
	happiness_changed.emit(_happiness)
	knowledge_changed.emit(_knowledge)
	state_level_changed.emit(_state_level)
	state_capacity_used_changed.emit(_state_capacity_used)
	state_capacity_max_changed.emit(_state_capacity_max)
	tax_rate_changed.emit(_tax_rate)
