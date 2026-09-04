extends Node
class_name LeaderboardLedger
## Lokale Bestwerte (HT-86, Epic HT-E23 – Säule "Langzeitprogression & Wettbewerb").
##
## Als Autoload trägt dieser Knoten den Namen `LeaderboardManager`; die Klasse
## heißt bewusst anders (`LeaderboardLedger`), gleiches Muster wie
## GameState/GameManager, EconomyLedger/EconomyManager, SkillLedger/SkillManager.
##
## Reine Datenhaltung: pro Kategorie (Bevölkerung, Wirtschaft/Geld, Wissen,
## Staatslevel, gewichteter Overall-Score – HT-87) den höchsten je erreichten
## Wert. Ein Bestwert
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

## Kategorie-ids (datengetrieben als Liste, HT-86). `OVERALL` ist der
## gewichtete Score aus `overall_score()` (HT-87).
const POPULATION: StringName = &"population"
const MONEY: StringName = &"money"
const KNOWLEDGE: StringName = &"knowledge"
const STATE_LEVEL: StringName = &"state_level"
const OVERALL: StringName = &"overall"

## Alle Kategorien in Anzeige-Reihenfolge (HT-88 nutzt dieselbe Liste).
const CATEGORIES: Array[StringName] = [POPULATION, MONEY, KNOWLEDGE, STATE_LEVEL, OVERALL]

## Gewichte der Overall-Score-Formel (HT-87), an einer Stelle konfigurierbar.
## Staatslevel ist eine kleine ganze Zahl (aktuell 1–6) und bekäme gegenüber
## vier- bis fünfstelligem Geld sonst kein Gewicht in der Summe – der hohe
## Faktor gleicht die Größenordnung grob aus. Kein Balancing-Anspruch, reine
## Platzhalter.
const DEFAULT_WEIGHTS: Dictionary = {
	POPULATION: 10.0,
	MONEY: 1.0,
	KNOWLEDGE: 5.0,
	STATE_LEVEL: 500.0,
}

## Feuert bei einem echten neuen Bestwert (nicht bei jedem intern geprüften
## Wert, der keine Verbesserung ist). Andockpunkt fürs UI-Feedback (HT-88).
##
## Achtung beim Anschluss: das Signal feuert **oft** – Geld und Einwohner
## wachsen ja stetig, jede Erhöhung ist gleichzeitig ein neuer Bestwert. Für die
## Anzeige einer Meldung ist es deshalb zu fein; dafür gibt es `is_reportable()`.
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
	_record(OVERALL, get_current(OVERALL))


## Bisheriger Bestwert einer Kategorie. Unbekannte id -> 0.0.
func get_best(category: StringName) -> float:
	return float(_bests.get(category, 0.0))


## Aktueller (nicht bester) Wert einer Kategorie – direkt aus dem `GameState`
## abgeleitet. `OVERALL` rechnet `overall_score()` aus den vier anderen Werten
## (HT-87).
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
			return overall_score(
				_game_state.population, _game_state.money, _game_state.knowledge,
				_game_state.state_level, DEFAULT_WEIGHTS
			)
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
# Alle vier speisen zusätzlich den Overall-Score (HT-87): er hängt von jedem
# der vier Werte ab, darum stößt jede Änderung auch seine Neuprüfung an.

func _on_population_changed(value: int) -> void:
	_record(POPULATION, float(value))
	_record(OVERALL, get_current(OVERALL))


func _on_money_changed(value: float) -> void:
	_record(MONEY, value)
	_record(OVERALL, get_current(OVERALL))


func _on_knowledge_changed(value: float) -> void:
	_record(KNOWLEDGE, value)
	_record(OVERALL, get_current(OVERALL))


func _on_state_level_changed(value: int) -> void:
	_record(STATE_LEVEL, float(value))
	_record(OVERALL, get_current(OVERALL))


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


## Die Meldestufe eines Wertes: die größte Zahl der Reihe 1–2–5 × 10^n, die
## `value` nicht übersteigt (…, 100, 200, 500, 1000, 2000, 5000, …). Werte unter
## 1 haben die Stufe 0.
##
## Hintergrund: Geld, Einwohner und Wissen **steigen im Normalbetrieb ständig**,
## also ist auch fast jeder Tick ein neuer Bestwert. Jeden davon zu melden hieße,
## dauerhaft eine Benachrichtigung im Bild zu haben (genau das war der Zustand
## vor dem UI-Rework). Die Stufen machen daraus eine Handvoll Meldungen je
## Größenordnung – gemeldet wird nur, was sich auch wie ein Sprung anfühlt.
static func milestone_tier(value: float) -> float:
	if value < 1.0:
		return 0.0
	var magnitude: float = pow(10.0, floorf(log(value) / log(10.0)))
	# `log()` liefert für glatte Zehnerpotenzen knapp danebenliegende Werte
	# (log(1000)/log(10) = 2.9999…), was eine Größenordnung verschenken würde –
	# darum die Stufe hinterher gerade ziehen.
	if value / magnitude >= 10.0:
		magnitude *= 10.0
	elif value / magnitude < 1.0:
		magnitude /= 10.0

	var lead: float = value / magnitude
	if lead >= 5.0:
		return 5.0 * magnitude
	if lead >= 2.0:
		return 2.0 * magnitude
	return magnitude


## Ist `value` einen Aushang wert, wenn zuletzt `last_reported` gemeldet wurde?
## Nur, wenn er eine neue Meldestufe erreicht hat.
static func is_reportable(last_reported: float, value: float) -> bool:
	return milestone_tier(value) > milestone_tier(last_reported)


## Gewichtete Gesamtpunktzahl aus den vier Fortschrittswerten (HT-87). `weights`
## ist ein Dictionary mit denselben Kategorie-ids wie `CATEGORIES`
## (`DEFAULT_WEIGHTS` ist die Standardbelegung); ein fehlender Eintrag zählt als
## Gewicht 0.
static func overall_score(
	population: float, money: float, knowledge: float, state_level: float, weights: Dictionary
) -> float:
	return (
		population * float(weights.get(POPULATION, 0.0))
		+ money * float(weights.get(MONEY, 0.0))
		+ knowledge * float(weights.get(KNOWLEDGE, 0.0))
		+ state_level * float(weights.get(STATE_LEVEL, 0.0))
	)
