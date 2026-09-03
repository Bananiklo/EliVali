extends Node
class_name LeaderboardLedger
## Lokale Bestwerte (HT-86, Epic HT-E23 – Säule "Langzeitprogression & Wettbewerb").
##
## Als Autoload trägt dieser Knoten den Namen `LeaderboardManager`; die Klasse
## heißt bewusst anders (`LeaderboardLedger`), gleiches Muster wie
## GameState/GameManager, EconomyLedger/EconomyManager, SkillLedger/SkillManager.
##
## Reine Datenhaltung: pro Kategorie (Bevölkerung, Wirtschaft/Geld, Wissen,
## Staatslevel, Overall – HT-87) den höchsten je erreichten Wert. Ein Bestwert
## steigt nur, er fällt nie – auch nicht bei "Neues Spiel" (HT-E20), denn genau
## das ist der Sinn eines Leaderboards: eine Bestmarke, die den Neustart
## überlebt. `SaveManager` liest/schreibt die Bestwerte zusätzlich zum
## eigentlichen Spielstand (`capture_bests()`/`restore_bests()`); ein
## `new_game()` löscht zwar die Save-Datei, die Bestwerte bleiben aber im
## Speicher dieses Autoloads stehen und landen beim nächsten `save_game()`
## (Auto-Save/Beenden) wieder in einer neuen Datei.
##
## Aktualisierung ausschließlich über die vorhandenen `GameManager`-Signale –
## dieser Manager schreibt selbst nichts in den `GameState`.

## Kategorie-ids (datengetrieben als Liste, HT-86). `OVERALL` bekommt seinen
## aktuellen Wert erst mit HT-87 (Overall-Score-Formel); bis dahin bleibt sein
## Bestwert 0.
const POPULATION: StringName = &"population"
const MONEY: StringName = &"money"
const KNOWLEDGE: StringName = &"knowledge"
const STATE_LEVEL: StringName = &"state_level"
const OVERALL: StringName = &"overall"

## Alle Kategorien in Anzeige-Reihenfolge (HT-88 nutzt dieselbe Liste).
const CATEGORIES: Array[StringName] = [POPULATION, MONEY, KNOWLEDGE, STATE_LEVEL, OVERALL]

## Feuert bei einem echten neuen Bestwert (nicht bei jedem intern geprüften
## Wert, der keine Verbesserung ist). Andockpunkt fürs UI-Feedback (HT-88).
signal new_record(category: StringName, value: float)

# Kategorie-id -> bisheriger Bestwert. Startet mit 0.0 in jeder Kategorie.
var _bests: Dictionary = {}

@onready var _game_state: GameState = get_node("/root/GameManager")


func _ready() -> void:
	for category in CATEGORIES:
		_bests[category] = 0.0

	_game_state.population_changed.connect(_on_population_changed)
	_game_state.money_changed.connect(_on_money_changed)
	_game_state.knowledge_changed.connect(_on_knowledge_changed)
	_game_state.state_level_changed.connect(_on_state_level_changed)

	# Direkt beim Start gegen den Ausgangszustand prüfen – etwa nach einem
	# geladenen Spielstand mit hohem Startwert, aber frischem Bestwert-Cache.
	_record(POPULATION, float(_game_state.population))
	_record(MONEY, _game_state.money)
	_record(KNOWLEDGE, _game_state.knowledge)
	_record(STATE_LEVEL, float(_game_state.state_level))


## Bisheriger Bestwert einer Kategorie. Unbekannte id -> 0.0.
func get_best(category: StringName) -> float:
	return float(_bests.get(category, 0.0))


## Aktueller (nicht bester) Wert einer Kategorie – direkt aus dem `GameState`
## gelesen. `OVERALL` liefert bis HT-87 immer 0.0.
func get_current(category: StringName) -> float:
	match category:
		POPULATION:
			return float(_game_state.population)
		MONEY:
			return _game_state.money
		KNOWLEDGE:
			return _game_state.knowledge
		STATE_LEVEL:
			return float(_game_state.state_level)
		OVERALL:
			return 0.0 # TODO(HT-87): Overall-Score-Formel
		_:
			return 0.0


## Setzt alle Bestwerte aus einem Spielstand (`SaveManager`). Anders als der
## interne `_record()`-Weg löst das **keine** `new_record`-Signale aus – ein
## geladener Spielstand ist kein neues Ereignis für den Spieler.
func restore_bests(data: Dictionary) -> void:
	for category in CATEGORIES:
		_bests[category] = float(data.get(String(category), 0.0))


## Bestwerte als Spielstand-Dictionary (`SaveManager`, JSON-taugliche
## String-Schlüssel wie bei `SkillLedger._capture_skills()`).
func capture_bests() -> Dictionary:
	var out: Dictionary = {}
	for category in CATEGORIES:
		out[String(category)] = get_best(category)
	return out


# --- Signal-Handler ----------------------------------------------------------

func _on_population_changed(value: int) -> void:
	_record(POPULATION, float(value))


func _on_money_changed(value: float) -> void:
	_record(MONEY, value)


func _on_knowledge_changed(value: float) -> void:
	_record(KNOWLEDGE, value)


func _on_state_level_changed(value: int) -> void:
	_record(STATE_LEVEL, float(value))


## Prüft `value` gegen den Bestwert von `category` und schreibt/feuert nur bei
## echter Verbesserung.
func _record(category: StringName, value: float) -> void:
	var best: float = get_best(category)
	if not is_new_record(best, value):
		return
	_bests[category] = updated_best(best, value)
	new_record.emit(category, _bests[category])


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Ist `value` eine Verbesserung gegenüber `best`? Gleichstand zählt nicht als
## neuer Rekord.
static func is_new_record(best: float, value: float) -> bool:
	return value > best


## Der neue Bestwert nach `value` – nie kleiner als `best` (ein Bestwert fällt
## nie).
static func updated_best(best: float, value: float) -> float:
	return maxf(best, value)
