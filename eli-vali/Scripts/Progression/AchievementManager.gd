extends Node
class_name AchievementLedger
## Erfolge & Meilensteine (HT-145, Epic HT-E37 – Säule "Progression").
##
## Als Autoload trägt dieser Knoten den Namen `AchievementManager`; die Klasse
## heißt bewusst anders (`AchievementLedger`), gleiches Muster wie
## GameState/GameManager, EconomyLedger/EconomyManager,
## LeaderboardLedger/LeaderboardManager.
##
## Verfolgt alle `AchievementData` aus `Data/Achievements/`, schaltet sie frei,
## sobald ihre Bedingung erfüllt ist, und bucht die Belohnung **über die
## reguläre API** der Fach-Manager (`ProgressionManager.earn_knowledge()`,
## `EconomyManager.earn()`) – dieser Manager schreibt selbst nichts in den
## `GameState`.
##
## Ein Erfolg schaltet **einmal** frei und bleibt es: die Freischaltung
## überlebt wie die Leaderboard-Bestwerte (HT-86) auch eine Neugründung
## (`SaveManager.new_game()`). Genau darum liegt sie im „Meta"-Teil des
## Spielstands (`capture_state()` / `restore_state()`) und nicht bei den
## Ressourcen. Der Fortschritt **zu** einem noch offenen Erfolg wird bewusst
## nicht gespeichert – er ergibt sich jederzeit frisch aus dem Zustand.
##
## Geprüft wird über die vorhandenen Signale (Bevölkerung, Geld, Wissen,
## Staatslevel, Grid-Änderungen), nicht in einem Timer: Erfolge sind Ereignisse,
## keine Rate.

## Ordner mit den Erfolgs-Ressourcen.
const ACHIEVEMENTS_DIR: String = "res://Data/Achievements"

# --- Bedingungs-Schlüssel (`AchievementData.condition`) ----------------------
# Freie StringNames statt eines Enums, damit neue Bedingungen ohne Änderung an
# der Resource-Klasse dazukommen (Muster wie `SkillData.effect_type`).

## Einwohner (`GameManager.population`).
const CONDITION_POPULATION: StringName = &"population"
## Geld (`GameManager.money`).
const CONDITION_MONEY: StringName = &"money"
## Wissen (`GameManager.knowledge`).
const CONDITION_KNOWLEDGE: StringName = &"knowledge"
## Staatslevel (`GameManager.state_level`).
const CONDITION_STATE_LEVEL: StringName = &"state_level"
## Anzahl aller platzierten Gebäude.
const CONDITION_BUILDINGS: StringName = &"buildings"
## Anzahl der Gebäude eines Typs – `AchievementData.target` nennt die id.
const CONDITION_BUILDING_TYPE: StringName = &"building_type"

## Zufriedenheit in Punkten (`GameManager.happiness`, 0..100). Seit HT-125 im
## Katalog, weil die Auftragskarten sie als Bedingung brauchen – die
## Bedingungs-Sprache gehört diesem Ledger und soll nicht zweimal existieren.
const CONDITION_HAPPINESS: StringName = &"happiness"
## Gesamteinkommen je Minute (`EconomyManager.get_total_income_per_minute()`).
const CONDITION_INCOME_PER_MINUTE: StringName = &"income_per_minute"

## Alle bekannten Bedingungen – der Katalog warnt beim Laden bei allem anderen.
const CONDITIONS: Array[StringName] = [
	CONDITION_POPULATION,
	CONDITION_MONEY,
	CONDITION_KNOWLEDGE,
	CONDITION_STATE_LEVEL,
	CONDITION_BUILDINGS,
	CONDITION_BUILDING_TYPE,
	CONDITION_HAPPINESS,
	CONDITION_INCOME_PER_MINUTE,
]

## Wie eine Bedingung im Fließtext heißt (`condition_text()`). Hier und nicht in
## der UI, weil die Bedingungs-Sprache diesem Katalog gehört: seit HT-129 nutzt
## sie auch die Freischaltung der Großprojekte (`WonderData.unlock_condition`),
## und beide sollen dieselbe Bedingung gleich benennen.
const CONDITION_LABELS: Dictionary = {
	CONDITION_POPULATION: "Einwohner",
	CONDITION_MONEY: "Geld",
	CONDITION_KNOWLEDGE: "Wissen",
	CONDITION_STATE_LEVEL: "Staatslevel",
	CONDITION_BUILDINGS: "Gebäude",
	CONDITION_HAPPINESS: "Zufriedenheit",
	CONDITION_INCOME_PER_MINUTE: "Einkommen je Minute",
}

# --- Belohnungs-Schlüssel (`AchievementData.reward_type`) --------------------

## Wissen gutschreiben (`ProgressionManager.earn_knowledge()`).
const REWARD_KNOWLEDGE: StringName = &"knowledge"
## Geld gutschreiben (`EconomyManager.earn()`).
const REWARD_MONEY: StringName = &"money"

# --- Schlüssel des Stats-Dictionaries ---------------------------------------
# `collect_stats()` sammelt den Zustand einmal ein, damit die reine Prüfung
# darunter ohne Autoloads auskommt und eine Runde nicht N-mal übers Grid läuft.

## Gebäudeanzahl je Typ-id (Dictionary) im Stats-Dictionary.
const STAT_BUILDING_COUNTS: StringName = &"building_counts"

## Feuert bei einer echten Freischaltung (nie doppelt, nie beim Laden eines
## Spielstands). Andockpunkt fürs UI-Feedback (HT-146).
signal achievement_unlocked(id: StringName)

# id (StringName) -> AchievementData
var _by_id: Dictionary = {}

# Alle Erfolge nach `sort_order` aufsteigend (Anzeige-Reihenfolge).
var _ordered: Array[AchievementData] = []

# id (StringName) -> true, sobald freigeschaltet. Der Doppel-Auslöse-Schutz.
var _unlocked: Dictionary = {}

# True, solange `restore_state()` läuft: ein geladener Spielstand ist kein
# Ereignis für den Spieler, also kein Signal und kein Toast (gleiches Muster wie
# `LeaderboardLedger.restore_bests()`).
var _restoring: bool = false

@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")


func _ready() -> void:
	reload()

	_game_state.population_changed.connect(_on_stat_changed)
	_game_state.money_changed.connect(_on_stat_changed)
	_game_state.knowledge_changed.connect(_on_stat_changed)
	_game_state.state_level_changed.connect(_on_stat_changed)
	_grid.cell_changed.connect(_on_cell_changed)

	# Einmal gegen den Ausgangszustand prüfen (Startwerte, geladener Spielstand).
	check_all()


## Lädt den Ordner neu ein. Öffentlich, damit Tests den Katalog ohne
## Autoload-Umgebung befüllen können (gleiches Muster wie `SynergyCatalog`).
func reload() -> void:
	_by_id.clear()
	_ordered.clear()

	var dir := DirAccess.open(ACHIEVEMENTS_DIR)
	if dir == null:
		push_warning("AchievementLedger: Ordner '%s' nicht gefunden." % ACHIEVEMENTS_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [ACHIEVEMENTS_DIR, resource_name])

	_ordered.sort_custom(
		func(a: AchievementData, b: AchievementData) -> bool: return a.sort_order < b.sort_order
	)


func _load_entry(path: String) -> void:
	var data := load(path) as AchievementData
	if data == null:
		push_warning("AchievementLedger: '%s' ist keine AchievementData – übersprungen." % path)
		return

	var id := data.id
	if id == &"":
		id = StringName(path.get_file().get_basename())
		push_warning("AchievementLedger: '%s' hat keine id, nutze Dateinamen '%s'." % [path, id])
		data.id = id

	if _by_id.has(id):
		push_warning("AchievementLedger: doppelte id '%s' ('%s') – übersprungen." % [id, path])
		return

	if not CONDITIONS.has(data.condition):
		push_warning(
			"AchievementLedger: Erfolg '%s' hat die unbekannte Bedingung '%s' – wird nie erfüllt."
				% [id, data.condition]
		)

	_by_id[id] = data
	_ordered.append(data)


# --- Abfragen ---------------------------------------------------------------

## Alle Erfolge in Anzeige-Reihenfolge (Kopie – der Aufrufer darf sie gefahrlos
## umsortieren oder filtern).
func get_all() -> Array[AchievementData]:
	return _ordered.duplicate()


## AchievementData zu einer id oder `null`, wenn unbekannt.
func get_data(id: StringName) -> AchievementData:
	return _by_id.get(id) as AchievementData


## Ist eine id bekannt?
func has(id: StringName) -> bool:
	return _by_id.has(id)


## Anzahl geladener Erfolge.
func count() -> int:
	return _ordered.size()


## Ist dieser Erfolg freigeschaltet?
func is_unlocked(id: StringName) -> bool:
	return _unlocked.get(id, false)


## Anzahl der freigeschalteten Erfolge (für die Kopfzeile des Panels).
func unlocked_count() -> int:
	var total: int = 0
	for data in _ordered:
		if is_unlocked(data.id):
			total += 1
	return total


## Aktueller Messwert eines Erfolgs gegen den echten Zustand.
func current_value(data: AchievementData) -> float:
	return measure(data, collect_stats())


## Fortschritt eines Erfolgs als Anteil 0..1 gegen den echten Zustand (HT-146).
## Ein freigeschalteter Erfolg steht immer auf 1.0, auch wenn der Wert seither
## wieder gefallen ist – die Auszeichnung ist erreicht.
func progress_of(id: StringName) -> float:
	var data := get_data(id)
	if data == null:
		return 0.0
	if is_unlocked(id):
		return 1.0
	return progress_ratio(data, collect_stats())


## Sammelt den Zustand einmal in ein Dictionary, gegen das die reinen Helfer
## unten prüfen. Einmal pro Runde statt einmal pro Erfolg – sonst würde jede
## Geldänderung N-mal über alle Gebäude iterieren.
func collect_stats() -> Dictionary:
	# Ohne Baum (ein Test baut den Ledger frei stehend) gibt es keinen Zustand
	# zu messen – dann sind alle Werte 0 und nichts ist erfüllt.
	if not is_inside_tree():
		return {}

	return {
		CONDITION_POPULATION: float(_game_state.population),
		CONDITION_MONEY: _game_state.money,
		CONDITION_KNOWLEDGE: _game_state.knowledge,
		CONDITION_STATE_LEVEL: float(_game_state.state_level),
		# Gezählt wird, was steht – eine Baustelle ist noch kein Gebäude (HT-E33).
		CONDITION_BUILDINGS: float(_grid.get_active_buildings().size()),
		CONDITION_HAPPINESS: _game_state.happiness,
		CONDITION_INCOME_PER_MINUTE: _income_per_minute(),
		STAT_BUILDING_COUNTS: ProgressionCore.count_buildings_by_id(_grid.get_active_buildings()),
	}


## Das Gesamteinkommen je Minute, 0 ohne laufenden `EconomyManager`. Bewusst
## frisch geholt statt gemerkt: dieser Ledger hält keinen fremden Autoload über
## seine Lebenszeit hinaus fest.
func _income_per_minute() -> float:
	var economy := get_node_or_null("/root/EconomyManager") as EconomyLedger
	return economy.get_total_income_per_minute() if economy != null else 0.0


# --- Freischalten -----------------------------------------------------------

## Prüft alle noch offenen Erfolge gegen den aktuellen Zustand und schaltet die
## erfüllten frei. Öffentlich, damit ein Test (oder ein späteres System) die
## Runde von außen anstoßen kann.
func check_all() -> void:
	var stats := collect_stats()
	for data in _ordered:
		if is_unlocked(data.id):
			continue
		if is_met(data, stats):
			unlock(data.id)


## Schaltet einen Erfolg frei: bucht die Belohnung, merkt sich die Freischaltung
## und meldet sie. Ein zweiter Aufruf für dieselbe id tut nichts – der
## Doppel-Auslöse-Schutz sitzt hier und nicht bei den Aufrufern, damit auch ein
## direkter Aufruf sicher ist.
func unlock(id: StringName) -> bool:
	var data := get_data(id)
	if data == null or is_unlocked(id):
		return false

	_unlocked[id] = true
	_grant_reward(data)

	achievement_unlocked.emit(id)
	_show_toast(data)
	return true


## Bucht die Belohnung über die reguläre API des zuständigen Fach-Managers.
## Ein leerer `reward_type` (oder ein Betrag <= 0) bedeutet „nur die
## Auszeichnung" und ist ausdrücklich erlaubt.
func _grant_reward(data: AchievementData) -> void:
	if data.reward_value <= 0.0 or not is_inside_tree():
		return

	match data.reward_type:
		REWARD_KNOWLEDGE:
			var progression := get_node_or_null("/root/ProgressionManager") as ProgressionCore
			if progression != null:
				progression.earn_knowledge(data.reward_value)
		REWARD_MONEY:
			var economy := get_node_or_null("/root/EconomyManager") as EconomyLedger
			if economy != null:
				economy.earn(data.reward_value)
		&"":
			pass
		_:
			push_warning(
				"AchievementLedger: Erfolg '%s' hat die unbekannte Belohnung '%s' – nichts gebucht."
					% [data.id, data.reward_type]
			)


## Meldet die Freischaltung in der Aufstiegs-Form (HT-146): ein Erfolg ist ein
## Ereignis, keine Randnotiz. Fehlt der Toast-Autoload, passiert nichts.
func _show_toast(data: AchievementData) -> void:
	if not is_inside_tree():
		return
	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast == null:
		return
	toast.show_achievement(data.display_name, reward_text(data))


# --- Spielstand (Meta) ------------------------------------------------------

## Freigeschaltete Erfolge als Spielstand-Liste (`SaveManager`, JSON-taugliche
## String-Einträge wie bei `SkillLedger._capture_skills()`).
func capture_state() -> Array:
	var ids: Array = []
	for data in _ordered:
		if is_unlocked(data.id):
			ids.append(String(data.id))
	return ids


## Setzt die freigeschalteten Erfolge aus einem Spielstand. Anders als `unlock()`
## bucht das **keine** Belohnungen und feuert keine Signale/Toasts – die
## Belohnung wurde damals schon gebucht und steckt im gespeicherten Geld/Wissen.
func restore_state(ids: Array) -> void:
	_restoring = true
	_unlocked.clear()
	for raw in ids:
		var id := StringName(raw)
		if _by_id.has(id):
			_unlocked[id] = true
	_restoring = false


# --- Signal-Handler ---------------------------------------------------------

func _on_stat_changed(_value: Variant) -> void:
	if _restoring:
		return
	check_all()


func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	if _restoring:
		return
	check_all()


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Der gemessene Wert eines Erfolgs im Zustand `stats` (Aufbau siehe
## `collect_stats()`). Eine unbekannte Bedingung misst 0 – der Erfolg ist dann
## nie erfüllt, statt zu krachen.
static func measure(data: AchievementData, stats: Dictionary) -> float:
	return measure_condition(data.condition, data.target, stats)


## Derselbe Messwert für eine **frei genannte** Bedingung. Getrennt von
## `measure()`, weil die Bedingungs-Sprache seit HT-129 auch außerhalb der
## Erfolge gebraucht wird (`WonderData.unlock_condition`) – dort gibt es keine
## `AchievementData`, die man vorschieben könnte, und die Regel soll trotzdem nur
## einmal dastehen.
static func measure_condition(
	condition: StringName, target: StringName, stats: Dictionary
) -> float:
	if condition == CONDITION_BUILDING_TYPE:
		var counts: Dictionary = stats.get(STAT_BUILDING_COUNTS, {})
		return float(counts.get(target, 0))
	return float(stats.get(condition, 0.0))


## Eine Bedingung als kurzer Satz fürs UI ("250 Einwohner", "Staatslevel 3",
## "3 × Schule"). Ein unbekannter Schlüssel liefert einen leeren String – der
## Aufrufer zeigt dann nichts statt einer halben Aussage.
##
## Bei `building_type` steht der Anzeigename des Gebäudetyps im Satz, nicht seine
## id; ohne laufenden `BuildingRegistry` (Unit-Test) bleibt es bei der id.
static func condition_text(
	condition: StringName, target: StringName, threshold: float
) -> String:
	if condition == CONDITION_BUILDING_TYPE:
		return "%d × %s" % [int(threshold), _building_label(target)]
	var label: String = String(CONDITION_LABELS.get(condition, ""))
	if label.is_empty():
		return ""
	# Staatslevel und Zufriedenheit sind Skalenwerte, keine Mengen: sie stehen
	# hinter ihrem Namen ("Staatslevel 3"), nicht davor ("3 Staatslevel").
	if condition == CONDITION_STATE_LEVEL or condition == CONDITION_HAPPINESS:
		return "%s %d" % [label, int(threshold)]
	if condition == CONDITION_INCOME_PER_MINUTE:
		return UiFormat.rate_per_minute(threshold)
	return "%s %s" % [UiFormat.compact_number(threshold), label]


## Anzeigename eines Gebäudetyps, sonst seine id. Bewusst über einen frisch
## geholten Katalog: diese Helfer haben keinen Zustand und dürfen keinen Knoten
## über seine Lebenszeit hinaus festhalten (Muster wie `BuildingCosts._skills`).
static func _building_label(id: StringName) -> String:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return String(id)
	var registry := loop.root.get_node_or_null(^"BuildingRegistry") as BuildingCatalog
	if registry == null or not registry.has(id):
		return String(id)
	return registry.get_data(id).display_name


## Ist die Bedingung erfüllt? Die Schwelle gilt als erreicht, sobald der
## gemessene Wert sie trifft (`>=`). Eine Schwelle <= 0 ist sofort erfüllt –
## bewusst, so lässt sich ein „Willkommen"-Erfolg ohne Sonderfall bauen.
static func is_met(data: AchievementData, stats: Dictionary) -> bool:
	return measure(data, stats) >= data.threshold


## Fortschritt als Anteil 0..1 (HT-146). Eine Schwelle <= 0 gilt als voll
## erreicht, damit die Anzeige nicht durch null teilt.
static func progress_ratio(data: AchievementData, stats: Dictionary) -> float:
	if data.threshold <= 0.0:
		return 1.0
	return clampf(measure(data, stats) / data.threshold, 0.0, 1.0)


## Belohnung als kurzer Satzteil fürs UI ("+50 Wissen"). Ohne Belohnung ein
## leerer String – der Aufrufer zeigt dann nur den Namen (Muster wie
## `UiFormat.skill_effect`).
static func reward_text(data: AchievementData) -> String:
	if data.reward_value <= 0.0:
		return ""
	match data.reward_type:
		REWARD_KNOWLEDGE:
			return "+%s Wissen" % UiFormat.compact_number(data.reward_value)
		REWARD_MONEY:
			return "+%s Geld" % UiFormat.compact_number(data.reward_value)
		_:
			return ""
