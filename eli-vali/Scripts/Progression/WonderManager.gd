extends Node
class_name WonderLedger
## Großprojekte / Wonders (Epic HT-E33 – Säule "Bauen", Wirkung auf alle).
##
## Als Autoload trägt dieser Knoten den Namen `WonderManager`; die Klasse heißt
## bewusst anders (`WonderLedger`), gleiches Muster wie GameState/GameManager
## und SkillLedger/SkillManager.
##
## Er beantwortet drei Fragen und sonst keine:
##  1. **Darf ich?** – `is_unlocked()` misst die Freischalt-Bedingung der
##     `WonderData` gegen den Staat (HT-129); `is_placed()` hält die
##     Einzigartigkeit.
##  2. **Wie lange noch?** – ein gestartetes Projekt merkt sich seinen
##     **absoluten** Fertigstellungs-Zeitpunkt (HT-130), genau wie ein
##     Forschungsprojekt (HT-142). Deshalb läuft der Bau weiter, während das
##     Spiel geschlossen ist, ohne dass der Offline-Fortschritt (HT-92) etwas
##     nachrechnen müsste: beim Laden ist er schlicht fällig.
##  3. **Was bewirkt es?** – mit der Fertigstellung wandern die Modifikatoren der
##     `WonderData` in dieselbe Buchhaltung, die auch die Skills führen
##     (`EffectTotals`). Zusammengelegt werden beide von `StateEffects`; kein
##     Fach-Manager erfährt, aus welcher Quelle sein Modifikator kommt (HT-132).
##
## Der Manager kennt die Szene nicht: **wo** ein Wonder steht, weiß der
## `BuildController` (und über ihn der Spielstand); dieser Ledger weiß nur, dass
## es steht und wie weit es ist.

## Ein Bau wurde gestartet (Baustelle steht).
signal wonder_started(id: StringName)

## Ein Bau ist fertig – die Modifikatoren gelten ab jetzt (HT-130). Der
## `BuildController` tauscht daraufhin die Baustelle gegen das fertige Modell.
signal wonder_completed(id: StringName)

## Die Summe eines Effekt-Typs hat sich geändert (gleiche Bedeutung wie
## `SkillLedger.effect_changed`) – die Fach-Manager leiten daraufhin neu ab.
signal effect_changed(effect_type: StringName)

## Takt der Fertigstellungs-Prüfung. Wie bei den Forschungsprojekten reicht eine
## Sekunde: die Restzeit steht in Minuten am Gebäude, niemand sieht den Takt.
const TICK_SECONDS: float = 1.0

## Spielstand-Schlüssel: laufende Bauten (id -> Fertigstellungs-Zeitpunkt).
const SAVE_RUNNING: String = "running"

## Spielstand-Schlüssel: fertige Wonders (Liste der ids).
const SAVE_COMPLETED: String = "completed"

# Laufende Bauten: id (StringName) -> Fertigstellungs-Zeitpunkt als Unix-Zeit.
var _running: Dictionary = {}

# Fertige Wonders: id (StringName) -> true.
var _completed: Dictionary = {}

# Die aktiven Modifikatoren dieser Quelle (siehe `EffectTotals`).
var _effects: EffectTotals = EffectTotals.new()

var _tick_timer: Timer

# True, solange ein Spielstand eingespielt wird: ein wiederhergestellter Bau ist
# kein Ereignis für den Spieler (gleiches Muster wie `AchievementLedger`).
var _restoring: bool = false


func _ready() -> void:
	_tick_timer = Timer.new()
	_tick_timer.name = "WonderTick"
	_tick_timer.wait_time = TICK_SECONDS
	_tick_timer.autostart = true
	add_child(_tick_timer)
	_tick_timer.timeout.connect(_on_tick)


# --- Katalog ----------------------------------------------------------------
# Die `.tres` liegen in `Data/Wonders/` und werden vom `BuildingRegistry`
# geladen – ein Wonder **ist** ein Gebäudetyp und muss beim Laden eines
# Spielstands über dieselbe id auffindbar sein wie ein Haus.

## Alle Wonders in Anzeige-Reihenfolge (`sort_order`). Leere Liste ohne Katalog.
func get_all() -> Array[WonderData]:
	var registry := _registry()
	if registry == null:
		return []
	return registry.get_wonders()


## Die `WonderData` zu einer id, oder `null` (ohne Warnung – der Aufrufer fragt
## oft nur, *ob* eine id ein Wonder ist).
func get_data(id: StringName) -> WonderData:
	var registry := _registry()
	if registry == null or not registry.has(id):
		return null
	return registry.get_data(id) as WonderData


## Anzahl bekannter Wonders.
func count() -> int:
	return get_all().size()


# --- Zustand ----------------------------------------------------------------

## Ist die Freischalt-Bedingung erfüllt (HT-129)? Das Mindest-Staatslevel prüft
## der `BuildController` über `BuildingCosts.unlock_level()` – es gilt für jeden
## Gebäudetyp gleich und ist keine Wonder-Besonderheit.
func is_unlocked(id: StringName) -> bool:
	var data := get_data(id)
	return data != null and data.condition_met(_stats())


## Fortschritt zur Freischalt-Bedingung (0..1) – der Balken im Wonder-Panel.
func unlock_progress(id: StringName) -> float:
	var data := get_data(id)
	return data.condition_progress(_stats()) if data != null else 0.0


## Steht dieses Wonder schon im Staat (im Bau **oder** fertig)? Die Antwort auf
## die Einzigartigkeit: ein zweites gibt es nicht.
func is_placed(id: StringName) -> bool:
	return _running.has(id) or _completed.has(id)


## Wird dieses Wonder gerade gebaut?
func is_building(id: StringName) -> bool:
	return _running.has(id)


## Ist dieses Wonder fertig (und seine Wirkung damit aktiv)?
func is_completed(id: StringName) -> bool:
	return _completed.has(id)


## Fertigstellungs-Zeitpunkt eines laufenden Baus als Unix-Zeit; 0.0, wenn
## nichts läuft. Der `BuildController` gibt ihn an die Baustelle weiter, damit
## sie ihre Restzeit selbst herunterzählen kann.
func completion_time(id: StringName) -> float:
	return float(_running.get(id, 0.0))


## Restzeit eines laufenden Baus in Sekunden (0, wenn nichts läuft).
func remaining_seconds(id: StringName) -> float:
	if not _running.has(id):
		return 0.0
	return WonderData.remaining_seconds(
		float(_running[id]), Time.get_unix_time_from_system()
	)


## Baufortschritt eines laufenden Baus (0..1). Fertige Wonders liefern 1.0,
## nicht begonnene 0.0.
func progress(id: StringName) -> float:
	if _completed.has(id):
		return 1.0
	var data := get_data(id)
	if data == null or not _running.has(id):
		return 0.0
	return SkillLedger.progress_from_remaining(remaining_seconds(id), data.build_seconds())


# --- Bauen ------------------------------------------------------------------

## Startet den Bau eines Wonders: merkt sich den Fertigstellungs-Zeitpunkt und
## meldet den Start. Ein Wonder ohne Bauzeit ist sofort fertig.
##
## Geprüft wird hier nur, was **diesem** Manager gehört (bekannt, einzigartig);
## Geld, Kapazität, Freischaltung und freie Zellen sind Sache des
## `BuildController`, der auch schon bezahlt hat, wenn er hier ankommt.
func start_construction(id: StringName) -> bool:
	var data := get_data(id)
	if data == null:
		push_warning("WonderLedger: '%s' ist kein bekanntes Großprojekt." % id)
		return false
	if data.unique and is_placed(id):
		return false

	var seconds: float = data.build_seconds()
	if seconds <= 0.0:
		_complete(id)
		return true

	_running[id] = Time.get_unix_time_from_system() + seconds
	wonder_started.emit(id)
	return true


## Schließt alle fälligen Bauten ab. Öffentlich, damit der Spielstand sie direkt
## nach dem Laden nachziehen kann (ein Bau, der während der Abwesenheit fertig
## geworden ist) – und damit ein Test nicht warten muss.
func complete_due() -> void:
	var now: float = Time.get_unix_time_from_system()
	# Über eine Kopie laufen: `_complete()` verändert `_running`.
	for id in _running.keys():
		if WonderData.is_complete(float(_running[id]), now):
			_complete(id)


func _on_tick() -> void:
	complete_due()


## Bricht einen laufenden Bau ab und nimmt die Wirkung eines fertigen zurück
## (Abriss). Die `.tres` der Wonders sind `demolishable = false`, dieser Weg ist
## also gerade nicht erreichbar – er steht hier, damit ein späteres abreißbares
## Großprojekt keinen Sonderweg braucht und die Effekt-Summen nicht hängen
## bleiben.
func remove(id: StringName) -> void:
	if not is_placed(id):
		return
	_running.erase(id)
	_completed.erase(id)
	_rebuild_effects()


# --- Wirkung ----------------------------------------------------------------

## Die Modifikator-Buchhaltung dieser Quelle. `StateEffects` legt sie mit der des
## `SkillManager` zusammen – die Fach-Manager fragen nie hier direkt.
func get_effect_totals() -> EffectTotals:
	return _effects


## Summe eines Effekt-Typs **allein aus den Wonders**. Für Tests und Debug; im
## Spiel zählt die Gesamtsumme aus `StateEffects`.
func effect_total(effect_type: StringName, target: StringName = &"") -> float:
	return _effects.total(effect_type, target)


func _complete(id: StringName) -> void:
	_running.erase(id)
	if _completed.has(id):
		return
	_completed[id] = true

	var data := get_data(id)
	if data != null:
		_apply_effects(data)

	wonder_completed.emit(id)
	if not _restoring and data != null:
		_show_completion_toast(data)
		_celebrate_completion()


## Bucht die Modifikatoren eines fertigen Wonders ein. Jeder Eintrag geht durch
## dieselbe Prüfung wie ein Skill-Effekt (HT-165): ein unbekannter Schlüssel oder
## ein fehlendes Ziel warnt, statt still wirkungslos zu bleiben.
func _apply_effects(data: WonderData) -> void:
	var changed: Array[StringName] = []
	for effect in data.effects:
		if effect == null or effect.effect_type.is_empty():
			continue
		if not SkillEffects.is_known(effect.effect_type):
			push_warning(
				"WonderLedger: '%s' nennt den unbekannten effect_type '%s' – wirkungslos."
					% [data.id, effect.effect_type]
			)
			continue
		if SkillEffects.needs_target(effect.effect_type) and effect.effect_target == &"":
			push_warning(
				"WonderLedger: '%s' braucht ein effect_target für '%s' – wirkungslos."
					% [data.id, effect.effect_type]
			)
			continue
		_effects.add(effect.effect_type, effect.effect_target, effect.effect_value)
		if not changed.has(effect.effect_type):
			changed.append(effect.effect_type)

	if changed.is_empty():
		return
	# Erst alles buchen, dann melden: ein Wonder mit zwei Effekten soll die
	# Fach-Manager nicht zweimal mit einem halben Stand rechnen lassen.
	StateEffects.push_multipliers()
	for effect_type in changed:
		effect_changed.emit(effect_type)


## Baut die Effekt-Summen komplett aus den fertigen Wonders neu auf. Nach dem
## Laden eines Spielstands und nach einem Abriss – so kann sich nichts doppelt
## oder gar nicht buchen.
func _rebuild_effects() -> void:
	_effects.clear()
	for id in _completed:
		var data := get_data(id)
		if data != null:
			_apply_effects(data)
	StateEffects.push_multipliers()
	effect_changed.emit(&"")


func _show_completion_toast(data: WonderData) -> void:
	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast == null:
		return
	# Dieselbe Aufstiegs-Form wie bei Erfolg und Forschung: ein fertiges Wonder
	# ist ein Ereignis, keine Randnotiz.
	toast.show_notice(&"wonder", "%s fertiggestellt" % data.display_name, data.effect_text())


## Vollbild-Akzent zum fertigen Großprojekt (HT-149). Gefeiert wird **jede**
## Fertigstellung, nicht nur die erste: es gibt nur eine Handvoll Großprojekte,
## jedes kostet viele Minuten Bauzeit, und keines davon ist eine Randnotiz.
## Fehlt der Autoload, passiert nichts.
func _celebrate_completion() -> void:
	var celebration := get_node_or_null("/root/Celebration") as CelebrationLayer
	if celebration == null:
		return
	celebration.celebrate(CelebrationLayer.KIND_WONDER)


# --- Spielstand (HT-132) ----------------------------------------------------

## Laufende und fertige Wonders für den Spielstand. Der Fertigstellungs-Zeitpunkt
## wird **absolut** gespeichert – nur so ist ein Bau nach dem Laden genau so weit,
## wie er in Echtzeit gekommen wäre.
func capture_state() -> Dictionary:
	var running: Dictionary = {}
	for id in _running:
		running[String(id)] = float(_running[id])
	var completed: Array = []
	for id in _completed:
		completed.append(String(id))
	return {SAVE_RUNNING: running, SAVE_COMPLETED: completed}


## Stellt den Wonder-Zustand aus einem Spielstand her: erst die fertigen (deren
## Wirkung sofort wieder gilt), dann die laufenden – und zuletzt alles, was
## während der Abwesenheit fällig geworden ist. Feuert dabei keinen Toast; ein
## geladener Spielstand ist kein Ereignis.
func restore_state(data: Dictionary) -> void:
	_restoring = true

	_running.clear()
	_completed.clear()

	for raw_id in data.get(SAVE_COMPLETED, []):
		var completed_id := StringName(raw_id)
		if get_data(completed_id) != null:
			_completed[completed_id] = true

	var running: Dictionary = data.get(SAVE_RUNNING, {})
	for raw_id in running:
		var running_id := StringName(raw_id)
		if get_data(running_id) == null or _completed.has(running_id):
			continue
		_running[running_id] = float(running[raw_id])

	_rebuild_effects()
	# Was in der Abwesenheit fertig geworden ist, ist es auch jetzt (HT-130).
	complete_due()

	_restoring = false


## Setzt alles zurück (Neustart, `SaveManager.new_game()`).
func reset() -> void:
	restore_state({})


# --- Lazy-Zugriff auf die anderen Autoloads ---------------------------------

func _registry() -> BuildingCatalog:
	return get_node_or_null("/root/BuildingRegistry") as BuildingCatalog


## Der Zustand des Staates in der Form, in der die Bedingungs-Sprache ihn misst
## (`AchievementLedger.collect_stats()`). Ohne den Autoload gilt nichts als
## erfüllt – ein Wonder ohne Bedingung bleibt trotzdem offen.
func _stats() -> Dictionary:
	var achievements := get_node_or_null("/root/AchievementManager") as AchievementLedger
	return achievements.collect_stats() if achievements != null else {}
