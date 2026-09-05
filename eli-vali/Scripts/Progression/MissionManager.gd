extends Node
class_name MissionLedger
## Auftragskarten & Streak (HT-126/HT-127, Epic HT-E32 – Säule "Progression").
##
## Als Autoload trägt dieser Knoten den Namen `MissionManager`; die Klasse heißt
## bewusst anders (`MissionLedger`), gleiches Muster wie GameState/GameManager
## und AchievementLedger/AchievementManager.
##
## Er beantwortet drei Fragen:
##  1. **Was ist heute zu tun?** – zum Tages- bzw. Wochenwechsel wählt er neue
##     Aufträge aus dem `.tres`-Pool. Die Auswahl ist **deterministisch aus dem
##     Datum** abgeleitet: derselbe Tag ergibt immer dieselben Aufträge, ein
##     Neustart würfelt also nichts neu (und ein unliebsamer Auftrag lässt sich
##     nicht wegstarten).
##  2. **Wie weit bin ich?** – im Sekundentakt misst er die Bedingungen gegen
##     denselben Zustand, den auch die Erfolge auswerten
##     (`AchievementLedger.collect_stats()`). Aufträge mit Ausdauer
##     (`MissionData.hold_seconds`) zählen die Sekunden, in denen die Bedingung
##     hält, und fangen bei einem Riss von vorne an.
##  3. **Was bringt es?** – ein erfüllter Auftrag wird **abgeholt** (HT-128):
##     erst dann bucht der Ledger die Belohnung, angehoben um die Streak-Staffel
##     (HT-127). Der Streak selbst zählt Tage mit mindestens einem erfüllten
##     Auftrag und liegt im Meta-Save (`MetaManager`), überlebt also die
##     Neugründung.
##
## Der Zustand (aktive Aufträge, Haltedauer, erfüllt/abgeholt, Datum) liegt im
## **Spielstand** und nicht im Meta-Save: er beschreibt diesen Staat. Nur der
## Streak gehört dem Spieler.

## Ordner mit den Auftrags-Ressourcen.
const MISSIONS_DIR: String = "res://Data/Missions"

# --- Balancing --------------------------------------------------------------

## Wie viele Tages-Aufträge gleichzeitig laufen.
const DAILY_SLOTS: int = 3

## Wie viele Wochen-Aufträge gleichzeitig laufen.
const WEEKLY_SLOTS: int = 1

## Takt der Fortschritts-Prüfung. Eine Sekunde wie beim `WonderManager`: die
## Haltedauer steht in Minuten auf der Karte, niemand sieht den Takt.
const TICK_SECONDS: float = 1.0

## Streak-Staffel (HT-127): ab wie vielen Tagen am Stück die Belohnungen um
## welchen Faktor steigen. Ausgeschriebene Tabelle statt Formel – jede Stufe
## lässt sich einzeln anfassen. Aufsteigend lesen: die letzte erreichte Zeile
## gilt.
const STREAK_TIERS: Array[Dictionary] = [
	{"days": 1, "multiplier": 1.0},
	{"days": 3, "multiplier": 1.1},
	{"days": 7, "multiplier": 1.25},
	{"days": 14, "multiplier": 1.5},
	{"days": 30, "multiplier": 2.0},
]

## Sekunden eines Tages – die Einheit, in der `day_key()` rechnet.
const SECONDS_PER_DAY: int = 86400

## Tage einer Woche.
const DAYS_PER_WEEK: int = 7

# --- Belohnungs-Schlüssel (`MissionData.reward_type`) -----------------------

## Geld gutschreiben (`EconomyManager.earn()`).
const REWARD_MONEY: StringName = &"money"
## Wissen gutschreiben (`ProgressionManager.earn_knowledge()`).
const REWARD_KNOWLEDGE: StringName = &"knowledge"
## Verfassungspunkte gutschreiben (`MetaManager.earn_meta()`, HT-121).
const REWARD_CONSTITUTION: StringName = &"constitution"

## Alle bekannten Belohnungsarten – der Katalog warnt beim Laden bei allem
## anderen.
const REWARDS: Array[StringName] = [REWARD_MONEY, REWARD_KNOWLEDGE, REWARD_CONSTITUTION]

# --- Spielstand-Schlüssel ---------------------------------------------------
const SAVE_DAY: String = "day"
const SAVE_WEEK: String = "week"
const SAVE_DAILY: String = "daily"
const SAVE_WEEKLY: String = "weekly"
const SAVE_HELD: String = "held"
const SAVE_COMPLETED: String = "completed"
const SAVE_CLAIMED: String = "claimed"

## Die aktiven Aufträge wurden ausgetauscht (Tages-/Wochenwechsel, Spielstand).
signal missions_changed()

## Der Fortschritt eines Auftrags hat sich geändert – der Andockpunkt für die
## Balken im Panel (HT-128). Feuert höchstens einmal je Takt und Auftrag.
signal mission_progress_changed(id: StringName)

## Ein Auftrag ist erfüllt. Die Belohnung liegt jetzt zum Abholen bereit.
signal mission_completed(id: StringName)

## Eine Belohnung wurde abgeholt und gebucht.
signal mission_claimed(id: StringName)

# id (StringName) -> MissionData
var _by_id: Dictionary = {}

# Alle Aufträge nach `sort_order` aufsteigend.
var _ordered: Array[MissionData] = []

# Die gerade laufenden Aufträge, getrennt nach Zeitfenster.
var _daily: Array[StringName] = []
var _weekly: Array[StringName] = []

# Tag und Woche, für die `_daily` / `_weekly` gezogen wurden.
var _day: int = 0
var _week: int = 0

# id -> am Stück gehaltene Sekunden (nur Ausdauer-Aufträge).
var _held: Dictionary = {}

# id -> true, sobald erfüllt bzw. abgeholt.
var _completed: Dictionary = {}
var _claimed: Dictionary = {}

# True, solange ein Spielstand eingespielt wird: ein wiederhergestellter
# Auftrag ist kein Ereignis für den Spieler (Muster wie `AchievementLedger`).
var _restoring: bool = false

var _tick_timer: Timer


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält: der Takt zählt nur
	# Haltedauern und darf nicht davon abhängen, ob gerade ein Menü offen ist.
	process_mode = Node.PROCESS_MODE_ALWAYS

	reload()

	_tick_timer = Timer.new()
	_tick_timer.name = "MissionTick"
	_tick_timer.wait_time = TICK_SECONDS
	_tick_timer.autostart = true
	add_child(_tick_timer)
	_tick_timer.timeout.connect(_on_tick)

	# Beim Start einmal ziehen; lädt der `SaveManager` gleich danach einen
	# Spielstand, ersetzt der die Auswahl (und stellt den Fortschritt wieder her).
	refresh_rotation(Time.get_unix_time_from_system())


## Lädt den Auftrags-Ordner neu ein. Öffentlich, damit Tests den Pool ohne
## Autoload-Umgebung befüllen können.
func reload() -> void:
	_by_id.clear()
	_ordered.clear()

	var dir := DirAccess.open(MISSIONS_DIR)
	if dir == null:
		push_warning("MissionLedger: Ordner '%s' nicht gefunden." % MISSIONS_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [MISSIONS_DIR, resource_name])

	_ordered.sort_custom(
		func(a: MissionData, b: MissionData) -> bool: return a.sort_order < b.sort_order
	)


func _load_entry(path: String) -> void:
	var data := load(path) as MissionData
	if data == null:
		push_warning("MissionLedger: '%s' ist keine MissionData – übersprungen." % path)
		return

	var id := data.id
	if id == &"":
		id = StringName(path.get_file().get_basename())
		push_warning("MissionLedger: '%s' hat keine id, nutze Dateinamen '%s'." % [path, id])
		data.id = id

	if _by_id.has(id):
		push_warning("MissionLedger: doppelte id '%s' ('%s') – übersprungen." % [id, path])
		return

	if not AchievementLedger.CONDITIONS.has(data.condition):
		push_warning(
			"MissionLedger: Auftrag '%s' hat die unbekannte Bedingung '%s' – nie erfüllbar."
				% [id, data.condition]
		)
	if not data.reward_type.is_empty() and not REWARDS.has(data.reward_type):
		push_warning(
			"MissionLedger: Auftrag '%s' hat die unbekannte Belohnung '%s' – nichts gebucht."
				% [id, data.reward_type]
		)

	_by_id[id] = data
	_ordered.append(data)


# --- Katalog ----------------------------------------------------------------

## Alle bekannten Aufträge in Anzeige-Reihenfolge (Kopie).
func get_all() -> Array[MissionData]:
	return _ordered.duplicate()


## `MissionData` zu einer id oder `null`, wenn unbekannt.
func get_data(id: StringName) -> MissionData:
	return _by_id.get(id) as MissionData


## Ist eine id bekannt?
func has(id: StringName) -> bool:
	return _by_id.has(id)


## Anzahl geladener Aufträge.
func count() -> int:
	return _ordered.size()


## Die ids des Pools eines Zeitfensters, aufsteigend sortiert – die Grundlage
## der deterministischen Auswahl.
func pool_ids(period: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for data in _ordered:
		if data.normalized_period() == period:
			ids.append(data.id)
	ids.sort()
	return ids


# --- Rotation (HT-126) ------------------------------------------------------

## Die gerade laufenden Aufträge (Tages- vor Wochen-Aufträgen).
func get_active() -> Array[StringName]:
	var out: Array[StringName] = []
	out.append_array(_daily)
	out.append_array(_weekly)
	return out


## Läuft dieser Auftrag gerade?
func is_active(id: StringName) -> bool:
	return _daily.has(id) or _weekly.has(id)


## Der Tag, für den die aktuellen Tages-Aufträge gezogen wurden.
func get_day() -> int:
	return _day


## Die Woche, für die der aktuelle Wochen-Auftrag gezogen wurde.
func get_week() -> int:
	return _week


## Zieht die Aufträge für den Zeitpunkt `now` (Unix-Zeit), wenn sich Tag oder
## Woche geändert haben. Gibt zurück, ob etwas ausgetauscht wurde.
##
## Ein Wechsel räumt nur die eigene Gruppe ab: der Wochen-Auftrag überlebt den
## Tageswechsel, sonst wäre er in einem Tag zu schaffen oder gar nicht.
func refresh_rotation(now: float) -> bool:
	var today: int = day_key(now)
	var this_week: int = week_key(now)
	var changed: bool = false

	if today != _day:
		_day = today
		_replace_group(_daily, pick_for_period(pool_ids(MissionData.PERIOD_DAILY), DAILY_SLOTS, today))
		changed = true

	if this_week != _week:
		_week = this_week
		_replace_group(
			_weekly, pick_for_period(pool_ids(MissionData.PERIOD_WEEKLY), WEEKLY_SLOTS, this_week)
		)
		changed = true

	if changed and not _restoring:
		missions_changed.emit()
	return changed


## Tauscht eine Gruppe aus und vergisst den Fortschritt der abgelösten Aufträge –
## ein neuer Tag fängt bei null an.
func _replace_group(group: Array[StringName], picked: Array[StringName]) -> void:
	for id in group:
		_held.erase(id)
		_completed.erase(id)
		_claimed.erase(id)
	group.clear()
	group.append_array(picked)


# --- Fortschritt ------------------------------------------------------------

## Am Stück gehaltene Sekunden eines Auftrags (0 bei Aufträgen ohne Ausdauer).
func held_seconds(id: StringName) -> float:
	return float(_held.get(id, 0.0))


## Ist dieser Auftrag erfüllt?
func is_completed(id: StringName) -> bool:
	return _completed.has(id)


## Wurde die Belohnung schon abgeholt?
func is_claimed(id: StringName) -> bool:
	return _claimed.has(id)


## Wartet hier eine Belohnung? Genau der Zustand, den der Abhol-Button zeigt.
func is_claimable(id: StringName) -> bool:
	return is_completed(id) and not is_claimed(id)


## Anzahl der abholbereiten Aufträge – die Zahl am HUD-Knopf.
func claimable_count() -> int:
	var total: int = 0
	for id in get_active():
		if is_claimable(id):
			total += 1
	return total


## Fortschritt eines Auftrags als Anteil 0..1 gegen den echten Zustand. Ein
## erfüllter Auftrag steht immer auf 1.0.
func progress_of(id: StringName) -> float:
	var data := get_data(id)
	if data == null:
		return 0.0
	if is_completed(id):
		return 1.0
	return MissionData.progress_ratio(data, collect_stats(), held_seconds(id))


## Der Zustand, gegen den die Bedingungen messen. Bewusst derselbe wie bei den
## Erfolgen – die Bedingungs-Sprache gehört dem `AchievementLedger`.
func collect_stats() -> Dictionary:
	if not is_inside_tree():
		return {}
	var achievements := get_node_or_null("/root/AchievementManager") as AchievementLedger
	return achievements.collect_stats() if achievements != null else {}


func _on_tick() -> void:
	refresh_rotation(Time.get_unix_time_from_system())
	check_all(TICK_SECONDS)


## Prüft alle laufenden Aufträge und schreibt `elapsed` Sekunden Haltedauer fort.
## Öffentlich, damit Tests (und ein späteres System) die Runde von außen
## anstoßen können.
func check_all(elapsed: float) -> void:
	var stats := collect_stats()
	if stats.is_empty():
		return

	for id in get_active():
		if is_completed(id):
			continue
		var data := get_data(id)
		if data == null:
			continue

		var before: float = held_seconds(id)
		var holding: bool = MissionData.is_holding(data, stats)
		# Reißt die Bedingung, fängt die Ausdauer von vorne an – „für fünf
		# Minuten" heißt am Stück, sonst wäre es eine Summe.
		var after: float = (before + elapsed) if holding else 0.0
		# Nur echte Haltedauern merken: ein Auftrag ohne Ausdauer soll keinen
		# Null-Eintrag in den Spielstand schreiben.
		if after > 0.0:
			_held[id] = after
		else:
			_held.erase(id)

		if not is_equal_approx(before, after):
			mission_progress_changed.emit(id)

		if MissionData.is_met(data, stats, after):
			_complete(id)


## Markiert einen Auftrag als erfüllt und zieht den Streak nach. Die Belohnung
## wartet danach aufs Abholen (`claim`).
func _complete(id: StringName) -> void:
	if is_completed(id):
		return
	_completed[id] = true

	if _restoring:
		return

	_register_streak_day()
	mission_completed.emit(id)

	var data := get_data(id)
	if data != null:
		_notify(data.display_name, "Belohnung abholbereit")


## Holt die Belohnung eines erfüllten Auftrags ab und bucht sie – angehoben um
## die Streak-Staffel (HT-127). Gibt zurück, ob gebucht wurde.
func claim(id: StringName) -> bool:
	if not is_claimable(id):
		return false
	var data := get_data(id)
	if data == null:
		return false

	_claimed[id] = true
	var value: float = reward_with_streak(data.reward_value, _streak())
	_grant_reward(data.reward_type, value)

	mission_claimed.emit(id)
	_notify(data.display_name, MissionData.reward_label(data.reward_type, value))
	return true


## Bucht eine Belohnung über die reguläre API des zuständigen Fach-Managers.
func _grant_reward(reward_type: StringName, value: float) -> void:
	if value <= 0.0 or not is_inside_tree():
		return

	match reward_type:
		REWARD_MONEY:
			var economy := get_node_or_null("/root/EconomyManager") as EconomyLedger
			if economy != null:
				economy.earn(value)
		REWARD_KNOWLEDGE:
			var progression := get_node_or_null("/root/ProgressionManager") as ProgressionCore
			if progression != null:
				progression.earn_knowledge(value)
		REWARD_CONSTITUTION:
			var meta := _meta()
			if meta != null:
				meta.earn_meta(int(value))
		&"":
			pass
		_:
			push_warning(
				"MissionLedger: unbekannte Belohnung '%s' – nichts gebucht." % reward_type
			)


# --- Streak (HT-127) --------------------------------------------------------

## Der aktuelle Streak in Tagen (0 ohne Meta-Ablage).
func get_streak() -> int:
	return _streak()


## Der Faktor, mit dem der aktuelle Streak die Belohnungen anhebt.
func get_streak_multiplier() -> float:
	return streak_multiplier(_streak())


## Meldet dem `MetaManager`, dass heute ein Auftrag erfüllt wurde.
func _register_streak_day() -> void:
	var meta := _meta()
	if meta != null:
		meta.register_active_day(_day)


func _streak() -> int:
	var meta := _meta()
	return meta.get_streak() if meta != null else 0


func _meta() -> MetaLedger:
	return get_node_or_null("/root/MetaManager") as MetaLedger


func _notify(title: String, subtitle: String) -> void:
	if not is_inside_tree():
		return
	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast != null:
		toast.show_notice(&"check", title, subtitle)


# --- Spielstand -------------------------------------------------------------

## Der Auftrags-Zustand als Spielstand-Dictionary (`SaveManager`).
func capture_state() -> Dictionary:
	return build_payload(
		_day, _week, _daily, _weekly, _held, _completed.keys(), _claimed.keys()
	)


## Setzt den Auftrags-Zustand aus einem Spielstand. Anders als der laufende
## Betrieb feuert das keine Ereignisse – ein geladener Auftrag ist keine frische
## Erfüllung.
##
## Ein leeres Dictionary (Neustart, alter Spielstand) zieht frisch für heute.
func restore_state(payload: Dictionary) -> void:
	_restoring = true

	_daily.clear()
	_weekly.clear()
	_held.clear()
	_completed.clear()
	_claimed.clear()

	_day = int(payload.get(SAVE_DAY, 0))
	_week = int(payload.get(SAVE_WEEK, 0))
	_append_known(_daily, payload.get(SAVE_DAILY, []))
	_append_known(_weekly, payload.get(SAVE_WEEKLY, []))

	var held: Dictionary = payload.get(SAVE_HELD, {})
	for raw in held:
		var id := StringName(raw)
		if _by_id.has(id):
			_held[id] = float(held[raw])

	for raw in payload.get(SAVE_COMPLETED, []):
		var id := StringName(raw)
		if _by_id.has(id):
			_completed[id] = true
	for raw in payload.get(SAVE_CLAIMED, []):
		var id := StringName(raw)
		if _by_id.has(id):
			_claimed[id] = true

	# Der Spielstand kann von gestern sein: Tag und Woche entscheiden, ob die
	# geladenen Aufträge noch gelten oder sofort ausgetauscht werden.
	refresh_rotation(Time.get_unix_time_from_system())

	_restoring = false
	missions_changed.emit()


func _append_known(group: Array[StringName], ids: Array) -> void:
	for raw in ids:
		var id := StringName(raw)
		if _by_id.has(id):
			group.append(id)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Der Tag eines Zeitpunkts als fortlaufende Zahl (Tage seit der Unix-Epoche).
## Grundlage von Rotation und Streak: eine ganze Zahl vergleicht sich einfacher
## als ein Datum, und ein Tageswechsel ist genau ein Sprung um 1.
static func day_key(unix_time: float) -> int:
	return int(floorf(unix_time / float(SECONDS_PER_DAY)))


## Die Woche eines Zeitpunkts als fortlaufende Zahl.
static func week_key(unix_time: float) -> int:
	return int(floorf(float(day_key(unix_time)) / float(DAYS_PER_WEEK)))


## Wählt `slots` Aufträge aus `ids` – deterministisch aus `seed_value`
## (Tages- bzw. Wochennummer). Derselbe Tag ergibt immer dieselbe Auswahl, ein
## Neustart würfelt also nichts neu.
##
## `ids` wird sortiert erwartet (siehe `pool_ids()`): die Auswahl darf nicht
## davon abhängen, in welcher Reihenfolge das Dateisystem den Ordner ausliest.
static func pick_for_period(
	ids: Array[StringName], slots: int, seed_value: int
) -> Array[StringName]:
	var pool: Array[StringName] = ids.duplicate()
	var picked: Array[StringName] = []
	if slots <= 0 or pool.is_empty():
		return picked

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var wanted: int = mini(slots, pool.size())
	for i in wanted:
		var index: int = rng.randi_range(0, pool.size() - 1)
		picked.append(pool[index])
		pool.remove_at(index)
	return picked


## Der Belohnungs-Faktor eines Streaks über `STREAK_TIERS`: die letzte erreichte
## Zeile gilt. Ein Streak unter der ersten Stufe zahlt einfach (1.0).
static func streak_multiplier(streak: int) -> float:
	var factor: float = 1.0
	for tier in STREAK_TIERS:
		if streak >= int(tier["days"]):
			factor = float(tier["multiplier"])
	return factor


## Die um den Streak angehobene Belohnung, kaufmännisch gerundet – eine
## Belohnung soll eine runde Zahl sein und keine mit Nachkommastellen.
static func reward_with_streak(value: float, streak: int) -> float:
	return roundf(value * streak_multiplier(streak))


## Der Auftrags-Zustand als Dictionary (JSON-taugliche String-Schlüssel wie im
## übrigen Spielstand).
static func build_payload(
	day: int,
	week: int,
	daily: Array[StringName],
	weekly: Array[StringName],
	held: Dictionary,
	completed: Array,
	claimed: Array
) -> Dictionary:
	return {
		SAVE_DAY: day,
		SAVE_WEEK: week,
		SAVE_DAILY: _to_strings(daily),
		SAVE_WEEKLY: _to_strings(weekly),
		SAVE_HELD: _held_to_strings(held),
		SAVE_COMPLETED: _to_strings(completed),
		SAVE_CLAIMED: _to_strings(claimed),
	}


static func _to_strings(ids: Array) -> Array:
	var out: Array = []
	for id in ids:
		out.append(String(id))
	return out


static func _held_to_strings(held: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id in held:
		out[String(id)] = float(held[id])
	return out
