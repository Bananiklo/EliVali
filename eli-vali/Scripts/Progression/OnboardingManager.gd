extends Node
class_name OnboardingLedger
## Der geführte Einstieg (HT-174, Epic HT-E43).
##
## Als Autoload trägt dieser Knoten den Namen `OnboardingManager`; die Klasse
## heißt bewusst anders (`OnboardingLedger`), gleiches Muster wie
## GameState/GameManager.
##
## Er führt die Kette aus `Data/Onboarding/` von vorn nach hinten durch und
## beantwortet dabei genau zwei Fragen: **welcher Schritt gilt gerade** und
## **ist er inzwischen erledigt**. Wie er aussieht, entscheidet die
## `OnboardingCard`; worauf er zeigt, löst die `GameUi` auf.
##
## Führen, nicht sperren: der Ledger prüft den Zustand des Staates und wartet,
## solange die Bedingung nicht erfüllt ist. Er blockiert nichts, erzwingt nichts
## und überspringt von selbst, was der Spieler schon getan hat – wer zuerst drei
## Häuser baut, wird nicht aufgefordert, eins zu bauen.
##
## Der Fortschritt gehört diesem Staat und liegt darum im Spielstand. Ein
## abgeschlossener Einstieg kommt nie von allein wieder; über das Pause-Menü
## lässt er sich bewusst neu starten.

## Der geltende Schritt hat gewechselt (`null` = die Kette ist durch oder aus).
signal step_changed(step: OnboardingStepData)

## Die Kette ist vollständig durchlaufen – einmal je Staat.
signal finished()

## Ordner mit den Schritten.
const STEPS_DIR: String = "res://Data/Onboarding"

## Spielstand-Schlüssel.
const SAVE_INDEX: String = "index"
const SAVE_DONE: String = "done"
const SAVE_ACTIONS: String = "actions"

# Alle Schritte in Reihenfolge (`sort_order`).
var _steps: Array[OnboardingStepData] = []

# Index des geltenden Schritts. Am Ende der Kette == `_steps.size()`.
var _index: int = 0

# Die Kette ist durch oder abgebrochen: dann meldet sich hier nichts mehr.
var _done: bool = false

# Gemeldete Oberflächen-Aktionen (Schlüssel -> true), siehe `report_action`.
var _actions: Dictionary = {}

# True, solange ein Spielstand eingespielt wird: das Nachrücken ist dann kein
# Ereignis für den Spieler (gleiches Muster wie `AchievementLedger`).
var _restoring: bool = false


func _ready() -> void:
	reload()

	var grid := _grid()
	if grid != null:
		grid.cell_changed.connect(_on_cell_changed)
		grid.building_changed.connect(_on_building_changed)

	var game_state := _game_state()
	if game_state != null:
		game_state.population_changed.connect(_on_stat_changed)

	var skills := _skill_ledger()
	if skills != null and skills.has_signal("skill_purchased"):
		skills.skill_purchased.connect(_on_skill_purchased)


# --- Katalog ----------------------------------------------------------------

## Lädt die Schritte neu ein. Öffentlich, damit Tests die Kette ohne
## Autoload-Umgebung befüllen können (gleiches Muster wie `BuildingCatalog`).
func reload() -> void:
	_steps.clear()

	var dir := DirAccess.open(STEPS_DIR)
	if dir == null:
		push_warning("OnboardingLedger: Ordner '%s' nicht gefunden." % STEPS_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var step := load("%s/%s" % [STEPS_DIR, resource_name]) as OnboardingStepData
		if step == null:
			push_warning("OnboardingLedger: '%s' ist kein Schritt – übersprungen." % resource_name)
			continue
		_steps.append(step)

	_steps.sort_custom(func(a: OnboardingStepData, b: OnboardingStepData) -> bool:
		return a.sort_order < b.sort_order)


## Alle Schritte in Reihenfolge.
func get_all() -> Array[OnboardingStepData]:
	return _steps.duplicate()


# --- Zustand ----------------------------------------------------------------

## Der Schritt, der gerade gilt – oder `null`, wenn die Kette durch, abgebrochen
## oder leer ist.
func current_step() -> OnboardingStepData:
	if _done or _index < 0 or _index >= _steps.size():
		return null
	return _steps[_index]


## Ist die Kette durch (oder abgebrochen)?
func is_done() -> bool:
	return _done


## Nummer des geltenden Schritts und Länge der Kette – für „Schritt 2 von 7".
func step_number() -> int:
	return mini(_index + 1, _steps.size())


func step_count() -> int:
	return _steps.size()


## Meldet eine Handlung in der Oberfläche, die im Staat keine Spur hinterlässt
## (`CONDITION_ACTION`) – etwa das Öffnen des Steuer-Panels.
func report_action(key: StringName) -> void:
	if _actions.has(key):
		return
	_actions[key] = true
	refresh()


## Bricht den Einstieg ab. Er kommt danach nicht von allein wieder – der Weg
## zurück führt über das Pause-Menü (`restart()`).
func skip() -> void:
	if _done:
		return
	_done = true
	step_changed.emit(null)


## Startet die Kette von vorn, auch wenn sie längst durch ist. Schritte, deren
## Bedingung im laufenden Staat schon erfüllt ist, fallen dabei sofort wieder
## heraus – gezeigt wird der erste, der noch etwas beizutragen hat.
func restart() -> void:
	_done = false
	_index = 0
	_actions.clear()
	refresh()


## Prüft den geltenden Schritt gegen den Staat und rückt so weit vor, wie er
## erledigt ist. Meldet höchstens einen Wechsel je Aufruf.
func refresh() -> void:
	if _done:
		return

	var previous: OnboardingStepData = current_step()
	var context: Dictionary = collect_context()

	while _index < _steps.size() and OnboardingStepData.is_met(_steps[_index], context):
		_index += 1

	if _index >= _steps.size():
		_done = true
		if previous != null:
			step_changed.emit(null)
			if not _restoring:
				finished.emit()
		return

	if current_step() != previous:
		step_changed.emit(current_step())


## Das Zustands-Abbild, gegen das die Bedingungen gemessen werden. Öffentlich,
## damit sich nachvollziehen lässt, warum ein Schritt (noch) nicht weiterrückt.
func collect_context() -> Dictionary:
	var context: Dictionary = OnboardingStepData.empty_context()
	context["actions"] = _actions

	var grid := _grid()
	if grid != null:
		# Nur, was wirklich liefert: eine Baustelle ist noch kein Haus (HT-E33).
		var buildings: Array = grid.get_active_buildings()
		context["building_counts"] = ProgressionCore.count_buildings_by_id(buildings)
		context["town_hall_level"] = ProgressionCore.town_hall_level(buildings)

	var game_state := _game_state()
	if game_state != null:
		context["population"] = game_state.population

	var skills := _skill_ledger()
	if skills != null:
		context["skills"] = _purchased_skill_count(skills)

	return context


func _purchased_skill_count(skills: SkillLedger) -> int:
	var count: int = 0
	for data in skills.get_all():
		if skills.is_purchased(data.id):
			count += 1
	return count


# --- Spielstand (HT-174) ----------------------------------------------------

## Der Fortschritt, so wie er im Spielstand steht.
func capture_state() -> Dictionary:
	var actions: Array = []
	for key in _actions:
		actions.append(String(key))
	return {SAVE_INDEX: _index, SAVE_DONE: _done, SAVE_ACTIONS: actions}


## Stellt den Fortschritt wieder her. Ein leeres Dictionary ist der frische
## Staat: die Kette beginnt vorn. Ein abgeschlossener Einstieg bleibt
## abgeschlossen – deshalb steht er überhaupt im Spielstand.
func restore_state(data: Dictionary) -> void:
	_restoring = true

	_index = maxi(0, int(data.get(SAVE_INDEX, 0)))
	_done = bool(data.get(SAVE_DONE, false))
	_actions.clear()
	for key in data.get(SAVE_ACTIONS, []):
		_actions[StringName(key)] = true

	# Nach dem Laden nachrücken: der geladene Staat kann Schritte längst erfüllt
	# haben (etwa aus einem Spielstand von vor dieser Kette).
	refresh()
	step_changed.emit(current_step())

	_restoring = false


# --- Anlässe ----------------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	refresh()


func _on_building_changed(_cell: Vector2i) -> void:
	refresh()


func _on_stat_changed(_value: Variant) -> void:
	refresh()


func _on_skill_purchased(_id: StringName) -> void:
	refresh()


# --- Lazy-Zugriff auf die anderen Autoloads --------------------------------

func _grid() -> GridState:
	return get_node_or_null("/root/GridManager") as GridState


func _game_state() -> GameState:
	return get_node_or_null("/root/GameManager") as GameState


func _skill_ledger() -> SkillLedger:
	return get_node_or_null("/root/SkillManager") as SkillLedger
