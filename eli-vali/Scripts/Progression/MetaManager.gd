extends Node
class_name MetaLedger
## Verfassungspunkte, Meta-Perks und Streak (HT-121 bis HT-123, Epic HT-E31 –
## Säule "Progression").
##
## Als Autoload trägt dieser Knoten den Namen `MetaManager`; die Klasse heißt
## bewusst anders (`MetaLedger`), gleiches Muster wie GameState/GameManager und
## LeaderboardLedger/LeaderboardManager.
##
## Er hält den Fortschritt, der **über einen Staat hinausreicht**. Passend zur
## Game-DNA („es gibt keine einzige Win-Condition") kann der Spieler seinen Staat
## freiwillig neu gründen: der erreichte Overall-Score (HT-87) wird dabei in
## **Verfassungspunkte** umgerechnet (HT-122), und die kaufen im Meta-Perk-Baum
## dauerhafte Startboni (HT-123). Damit ist die Kern-Schleife endlos – ein
## Neuanfang ist stärker als der vorige.
##
## Eigene Ablage, eigener Lebenszyklus: `user://meta.json` liegt **neben** dem
## Spielstand und wird von `SaveManager.new_game()` nicht angefasst. Genau das
## ist der Sinn der Währung – sie überlebt die Neugründung, die sie erzeugt hat.
## Aufbau und Schreibweise sind dieselben wie bei den Einstellungen (HT-153):
## lesbares JSON, atomar über eine Zwischendatei geschrieben.
##
## Wirkung der gekauften Perks: sie landen in derselben `EffectTotals`-
## Buchhaltung, die auch Skills und Großprojekte führen. Dieser Ledger ist damit
## die **dritte Quelle** in `StateEffects.SOURCES`; kein Fach-Manager erfährt,
## woher sein Modifikator kommt (HT-132). Die beiden Ausnahmen sind
## `SkillEffects.START_MONEY` und `START_KNOWLEDGE`: die wirken nicht laufend,
## sondern werden beim Start eines frischen Staates einmalig gebucht
## (`apply_start_bonuses()`).

## Ablageort des Meta-Fortschritts.
const META_PATH: String = "user://meta.json"

## Während des Schreibens genutzte Zwischendatei – erst vollständig schreiben,
## dann atomar umbenennen (gleiches Muster wie Spielstand und Einstellungen).
const META_PATH_TMP: String = "user://meta.json.tmp"

## Formatversion des Meta-Fortschritts.
const META_VERSION: int = 1

## Ordner mit den Perk-Ressourcen.
const PERKS_DIR: String = "res://Data/MetaPerks"

# --- Schlüssel der Ablage ---------------------------------------------------
const SAVE_POINTS: String = "constitution_points"
const SAVE_PERKS: String = "perks"
const SAVE_FOUNDINGS: String = "foundings"
const SAVE_STREAK: String = "streak"
const SAVE_STREAK_DAY: String = "streak_day"

# --- Balancing: Umrechnung Score -> Verfassungspunkte (HT-122) ---------------
# Bewusst eine **ausgeschriebene Tabelle** statt einer Wurzel-Formel: hier steht
# direkt, was ein Lauf einbringt, und jede Zeile lässt sich einzeln anfassen,
# ohne eine Kurve nachrechnen zu müssen. Aufsteigend sortiert lesen – die letzte
# Zeile, deren `score` erreicht ist, bestimmt die Punkte.
#
# Die Punktzahl ist bewusst klein: ein Perk kostet ein bis fünf Punkte, ein
# guter Lauf soll also einen Perk bringen und kein ganzes Brett.
const GAIN_TABLE: Array[Dictionary] = [
	{"score": 20000.0, "points": 1},
	{"score": 50000.0, "points": 2},
	{"score": 100000.0, "points": 4},
	{"score": 200000.0, "points": 7},
	{"score": 350000.0, "points": 11},
	{"score": 600000.0, "points": 16},
	{"score": 1000000.0, "points": 22},
	{"score": 1600000.0, "points": 30},
	{"score": 2500000.0, "points": 40},
	{"score": 4000000.0, "points": 55},
]

## Jenseits der letzten Tabellenzeile: so viel Score kostet jeder weitere Punkt.
## Ohne diese Zeile hätte die Umrechnung eine Obergrenze – ein sehr weit
## getriebener Staat brächte dann nicht mehr als ein mittelmäßiger.
const SCORE_PER_EXTRA_POINT: float = 250000.0

## Die Punkte haben sich geändert (Gutschrift oder Kauf).
signal points_changed(value: int)

## Ein Perk wurde gekauft – seine Wirkung gilt ab sofort bzw. ab dem nächsten
## Staat (Startboni).
signal perk_purchased(id: StringName)

## Die Summe eines Effekt-Typs hat sich geändert (gleiche Bedeutung wie
## `SkillLedger.effect_changed`), damit die Fach-Manager neu ableiten.
signal effect_changed(effect_type: StringName)

## Der Streak-Zähler hat sich geändert (HT-127).
signal streak_changed(days: int)

# Verfassungspunkte. Ganzzahlig: eine Währung, die man abzählt.
var _points: int = 0

# Gekaufte Perks: id (StringName) -> true.
var _purchased: Dictionary = {}

# Wie oft der Spieler seinen Staat schon neu gegründet hat (Anzeige, HT-124).
var _foundings: int = 0

# Streak (HT-127): aufeinanderfolgende Tage mit mindestens einem erfüllten
# Auftrag, plus der Tag, an dem zuletzt einer erfüllt wurde (`day_key`).
var _streak: int = 0
var _streak_day: int = 0

# Die aktiven Modifikatoren dieser Quelle (siehe `EffectTotals`).
var _effects: EffectTotals = EffectTotals.new()

# id (StringName) -> MetaPerkData
var _by_id: Dictionary = {}

# Alle Perks nach `sort_order` aufsteigend (Anzeige-Reihenfolge).
var _ordered: Array[MetaPerkData] = []


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält – dort wird neu
	# gegründet und der Perk-Baum bedient.
	process_mode = Node.PROCESS_MODE_ALWAYS

	reload()
	load_meta()

	# Die Fach-Manager haben ihre Multiplikatoren beim Start schon einmal
	# abgeleitet; die Perks kommen je nach Autoload-Reihenfolge danach. Ein
	# Nachziehen am Ende des Frames kostet nichts und stimmt sicher.
	StateEffects.push_multipliers.call_deferred()


## Lädt den Perk-Ordner neu ein. Öffentlich, damit Tests den Katalog ohne
## Autoload-Umgebung befüllen können (gleiches Muster wie `AchievementLedger`).
func reload() -> void:
	_by_id.clear()
	_ordered.clear()

	var dir := DirAccess.open(PERKS_DIR)
	if dir == null:
		push_warning("MetaLedger: Ordner '%s' nicht gefunden." % PERKS_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [PERKS_DIR, resource_name])

	_ordered.sort_custom(
		func(a: MetaPerkData, b: MetaPerkData) -> bool: return a.sort_order < b.sort_order
	)


func _load_entry(path: String) -> void:
	var data := load(path) as MetaPerkData
	if data == null:
		push_warning("MetaLedger: '%s' ist keine MetaPerkData – übersprungen." % path)
		return

	var id := data.id
	if id == &"":
		id = StringName(path.get_file().get_basename())
		push_warning("MetaLedger: '%s' hat keine id, nutze Dateinamen '%s'." % [path, id])
		data.id = id

	if _by_id.has(id):
		push_warning("MetaLedger: doppelte id '%s' ('%s') – übersprungen." % [id, path])
		return

	for effect in data.effects:
		if effect != null and not SkillEffects.is_known(effect.effect_type):
			push_warning(
				"MetaLedger: Perk '%s' nennt den unbekannten effect_type '%s' – wirkungslos."
					% [id, effect.effect_type]
			)

	_by_id[id] = data
	_ordered.append(data)


# --- Verfassungspunkte (HT-121) ---------------------------------------------

## Der aktuelle Punktestand.
func get_points() -> int:
	return _points


## Reichen die Punkte für `amount`? Ein Betrag <= 0 ist immer bezahlbar.
func can_afford_meta(amount: int) -> bool:
	return _points >= amount


## Schreibt Punkte gut und sichert sofort weg – eine Gutschrift darf kein
## Autosave abwarten müssen. Ein Betrag <= 0 tut nichts.
func earn_meta(amount: int) -> void:
	if amount <= 0:
		return
	_points += amount
	_persist()
	points_changed.emit(_points)


## Bucht `amount` ab, wenn es reicht. Gibt zurück, ob gebucht wurde (Muster wie
## `EconomyLedger.spend()`).
func spend_meta(amount: int) -> bool:
	if amount <= 0:
		return true
	if not can_afford_meta(amount):
		return false
	_points -= amount
	_persist()
	points_changed.emit(_points)
	return true


## Anzahl der bisherigen Neugründungen (Anzeige im Pause-Menü).
func get_foundings() -> int:
	return _foundings


# --- Perks (HT-123) ---------------------------------------------------------

## Alle Perks in Anzeige-Reihenfolge (Kopie).
func get_all() -> Array[MetaPerkData]:
	return _ordered.duplicate()


## `MetaPerkData` zu einer id oder `null`, wenn unbekannt.
func get_data(id: StringName) -> MetaPerkData:
	return _by_id.get(id) as MetaPerkData


## Ist eine id bekannt?
func has(id: StringName) -> bool:
	return _by_id.has(id)


## Anzahl geladener Perks.
func count() -> int:
	return _ordered.size()


## Ist dieser Perk gekauft?
func is_purchased(id: StringName) -> bool:
	return _purchased.has(id)


## Anzahl der gekauften Perks (Kopfzeile des Panels).
func purchased_count() -> int:
	return _purchased.size()


## Sind die Voraussetzungen dieses Perks erfüllt (unabhängig vom Preis)?
func is_available(id: StringName) -> bool:
	var data := get_data(id)
	return data != null and data.requirements_met(_purchased)


## Ließe sich dieser Perk jetzt kaufen – bekannt, noch nicht gekauft,
## Voraussetzungen erfüllt und bezahlbar?
func can_purchase(id: StringName) -> bool:
	var data := get_data(id)
	if data == null or is_purchased(id) or not is_available(id):
		return false
	return can_afford_meta(data.cost)


## Kauft einen Perk: bucht die Punkte ab, merkt den Kauf und legt seine
## Modifikatoren in die Buchhaltung. Gibt zurück, ob gekauft wurde.
##
## Die Multiplikatoren gelten sofort (sie liegen in derselben Summe wie Skills
## und Großprojekte); die Startboni erst beim nächsten frischen Staat – die sind
## ja längst vergeben, wenn man mitten im Spiel kauft.
func purchase(id: StringName) -> bool:
	if not can_purchase(id):
		return false
	var data := get_data(id)
	if not spend_meta(data.cost):
		return false

	_purchased[id] = true
	_apply_effects(data)
	_persist()

	perk_purchased.emit(id)
	_show_toast(data)
	return true


## Die Buchhaltung dieser Quelle – `StateEffects` legt sie mit den anderen
## zusammen.
func get_effect_totals() -> EffectTotals:
	return _effects


## Summe eines Effekt-Typs über die gekauften Perks.
func effect_total(effect_type: StringName, target: StringName = &"") -> float:
	return _effects.total(effect_type, target)


## Bucht die Modifikatoren eines Perks ein und meldet jede geänderte Summe.
func _apply_effects(data: MetaPerkData) -> void:
	for effect in data.effects:
		if effect == null or effect.effect_type.is_empty():
			continue
		_effects.add(effect.effect_type, effect.effect_target, effect.effect_value)
		effect_changed.emit(effect.effect_type)
	if is_inside_tree():
		StateEffects.push_multipliers()


## Baut die Buchhaltung aus den gekauften Perks neu auf (nach dem Laden).
func _rebuild_effects() -> void:
	_effects.clear()
	for data in _ordered:
		if not is_purchased(data.id):
			continue
		for effect in data.effects:
			if effect != null and not effect.effect_type.is_empty():
				_effects.add(effect.effect_type, effect.effect_target, effect.effect_value)
	effect_changed.emit(&"")
	if is_inside_tree():
		StateEffects.push_multipliers()


## Bucht die einmaligen Startboni eines frischen Staates (HT-123). Aufgerufen
## von `SaveLedger.new_game()` und vom `BuildController`, wenn es keinen
## Spielstand zu laden gibt – also genau dann, wenn ein Staat bei null anfängt.
##
## Bewusst über die reguläre API der Fach-Manager (`earn`, `earn_knowledge`),
## damit die üblichen Invarianten und Signale gelten.
func apply_start_bonuses() -> void:
	if not is_inside_tree():
		return

	var money: float = _effects.total(SkillEffects.START_MONEY)
	if money > 0.0:
		var economy := get_node_or_null("/root/EconomyManager") as EconomyLedger
		if economy != null:
			economy.earn(money)

	var knowledge: float = _effects.total(SkillEffects.START_KNOWLEDGE)
	if knowledge > 0.0:
		var progression := get_node_or_null("/root/ProgressionManager") as ProgressionCore
		if progression != null:
			progression.earn_knowledge(knowledge)


# --- Neugründung (HT-122) ---------------------------------------------------

## Der Zustand, aus dem sich der Gewinn errechnet – einmal eingesammelt, damit
## die reine Umrechnung darunter ohne Autoloads auskommt.
func snapshot() -> Dictionary:
	var leaderboard := get_node_or_null("/root/LeaderboardManager") as LeaderboardLedger
	if leaderboard == null:
		return {}
	# Der **aktuelle** Score, nicht der Bestwert: umgerechnet wird der Staat, den
	# man gerade aufgibt, nicht der beste, den man je hatte.
	return {"overall": leaderboard.get_current(LeaderboardLedger.OVERALL)}


## Die Punkte, die eine Neugründung **jetzt** einbrächte (Vorschau, HT-124).
func preview_gain() -> int:
	return constitution_gain(snapshot())


## Gründet den Staat neu: schreibt den Gewinn gut, zählt die Neugründung und
## setzt den Spielstand zurück. Gibt die gutgeschriebenen Punkte zurück.
##
## Die Gutschrift passiert genau einmal, weil sie **vor** dem Reset aus dem
## alten Zustand berechnet wird – danach steht der Score wieder auf Startniveau
## und ein zweiter Aufruf brächte nichts mehr.
func found_new_state() -> int:
	var gain: int = preview_gain()
	if gain > 0:
		_points += gain
	_foundings += 1
	_persist()
	if gain > 0:
		points_changed.emit(_points)

	var save := get_node_or_null("/root/SaveManager") as SaveLedger
	if save != null:
		# `new_game()` bucht am Ende auch die Startboni der gekauften Perks.
		save.new_game()
	return gain


# --- Streak (HT-127) --------------------------------------------------------

## Der aktuelle Streak in Tagen.
func get_streak() -> int:
	return _streak


## Der Tag der letzten Auftrags-Erfüllung (`MissionLedger.day_key`), 0 wenn es
## noch keine gab.
func get_streak_day() -> int:
	return _streak_day


## Meldet, dass an `today` ein Auftrag erfüllt wurde, und zieht den Streak nach.
## Gibt den neuen Streak zurück. Ein zweiter Auftrag am selben Tag ändert nichts
## – gezählt werden Tage, nicht Aufträge.
func register_active_day(today: int) -> int:
	var next: int = streak_after(_streak, _streak_day, today)
	if next == _streak and today == _streak_day:
		return _streak
	_streak = next
	_streak_day = today
	_persist()
	streak_changed.emit(_streak)
	return _streak


# --- Ablage -----------------------------------------------------------------

## Gibt es schon einen Meta-Fortschritt auf der Platte? Heißt bewusst nicht
## `has_meta()` – so hieße `Object.has_meta()`, und ein Überschreiben davon
## wäre ein Fehler.
func has_meta_file() -> bool:
	return FileAccess.file_exists(META_PATH)


## Liest `META_PATH`. Fehlt die Datei oder ist sie kaputt, fängt der
## Meta-Fortschritt bei null an – ohne Fehler und ohne die Datei anzufassen.
func load_meta() -> void:
	_apply_payload(_read_payload() if has_meta_file() else {})


func _read_payload() -> Dictionary:
	var file := FileAccess.open(META_PATH, FileAccess.READ)
	if file == null:
		push_warning("MetaLedger: Meta-Fortschritt nicht lesbar (%s)." % META_PATH)
		return {}
	var text := file.get_as_text()
	file.close()
	return decode_payload(text)


## Schreibt den Stand weg, sofern dieser Ledger im Baum hängt. Ein frei
## stehender Ledger (Unit-Test) besitzt die Datei nicht und darf den echten
## Meta-Fortschritt des Spielers nicht überschreiben.
func _persist() -> void:
	if is_inside_tree():
		save_meta()


## Schreibt den Meta-Fortschritt atomar nach `META_PATH`. `true` bei Erfolg.
func save_meta() -> bool:
	var file := FileAccess.open(META_PATH_TMP, FileAccess.WRITE)
	if file == null:
		push_warning("MetaLedger: Meta-Fortschritt nicht schreibbar (%s)." % META_PATH_TMP)
		return false
	file.store_string(encode_payload(capture_state()))
	file.close()

	var dir := DirAccess.open("user://")
	if dir == null:
		push_warning("MetaLedger: user://-Verzeichnis nicht erreichbar.")
		return false
	var err := dir.rename(META_PATH_TMP.get_file(), META_PATH.get_file())
	if err != OK:
		push_warning("MetaLedger: Meta-Fortschritt nicht ersetzbar (Fehler %d)." % err)
		return false
	return true


## Löscht den Meta-Fortschritt. **Nicht** Teil von „Neues Spiel" – nur für einen
## echten Werks-Reset und für Tests.
func delete_meta() -> void:
	if has_meta_file():
		DirAccess.remove_absolute(META_PATH)


## Der Meta-Fortschritt als Dictionary (die Form in der Datei).
func capture_state() -> Dictionary:
	var perks: Array = []
	for data in _ordered:
		if is_purchased(data.id):
			perks.append(String(data.id))
	return build_payload(_points, perks, _foundings, _streak, _streak_day)


## Setzt den Meta-Fortschritt aus einem gelesenen Dictionary. Unbekannte
## Perk-ids (aus einer neueren Version) fallen dabei still heraus.
func restore_state(payload: Dictionary) -> void:
	_apply_payload(payload)


func _apply_payload(payload: Dictionary) -> void:
	_points = int(payload.get(SAVE_POINTS, 0))
	_foundings = int(payload.get(SAVE_FOUNDINGS, 0))
	_streak = int(payload.get(SAVE_STREAK, 0))
	_streak_day = int(payload.get(SAVE_STREAK_DAY, 0))

	_purchased.clear()
	for raw in payload.get(SAVE_PERKS, []):
		var id := StringName(raw)
		if _by_id.has(id):
			_purchased[id] = true

	_rebuild_effects()
	points_changed.emit(_points)
	streak_changed.emit(_streak)


func _show_toast(data: MetaPerkData) -> void:
	if not is_inside_tree():
		return
	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast == null:
		return
	toast.show_notice(&"state_level", data.display_name, data.effect_text())


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Die Verfassungspunkte für einen Zustands-Schnappschuss (HT-122).
## `snapshot_data` trägt den Overall-Score unter &"overall" (siehe `snapshot()`);
## fehlt er, rechnet ihn `LeaderboardLedger.overall_score()` aus den Einzelwerten
## aus – so bleibt die Umrechnung auch ohne laufendes Leaderboard prüfbar.
static func constitution_gain(snapshot_data: Dictionary) -> int:
	return gain_for_score(snapshot_score(snapshot_data))


## Der Score eines Schnappschusses: entweder direkt (&"overall") oder aus
## Bevölkerung, Geld, Wissen und Staatslevel gewichtet.
static func snapshot_score(snapshot_data: Dictionary) -> float:
	if snapshot_data.has("overall"):
		return float(snapshot_data["overall"])
	return LeaderboardLedger.overall_score(
		float(snapshot_data.get("population", 0.0)),
		float(snapshot_data.get("money", 0.0)),
		float(snapshot_data.get("knowledge", 0.0)),
		float(snapshot_data.get("state_level", 0.0)),
		LeaderboardLedger.DEFAULT_WEIGHTS
	)


## Score -> Punkte über `GAIN_TABLE`: die letzte erreichte Zeile bestimmt den
## Wert, jenseits der Tabelle kommt je `SCORE_PER_EXTRA_POINT` ein Punkt dazu.
## Monoton steigend und nie negativ.
static func gain_for_score(score: float) -> int:
	if score <= 0.0:
		return 0

	var points: int = 0
	var reached: float = 0.0
	for entry in GAIN_TABLE:
		var threshold: float = float(entry["score"])
		if score < threshold:
			return points
		points = int(entry["points"])
		reached = threshold

	# Jenseits der Tabelle linear weiter, damit ein sehr weit getriebener Staat
	# nicht an einer Obergrenze hängen bleibt.
	if SCORE_PER_EXTRA_POINT > 0.0:
		points += int(floorf((score - reached) / SCORE_PER_EXTRA_POINT))
	return points


## Der Streak nach einer Auftrags-Erfüllung am Tag `today` (HT-127):
##  - derselbe Tag wie zuletzt -> unverändert (Tage zählen, nicht Aufträge),
##  - der Folgetag -> eine Stufe höher,
##  - eine Lücke (oder der erste Tag überhaupt) -> zurück auf 1.
## Ein Tag in der Vergangenheit (verstellte Systemuhr) zählt wie eine Lücke.
static func streak_after(prev_streak: int, last_day: int, today: int) -> int:
	if last_day > 0 and today == last_day:
		return maxi(prev_streak, 1)
	if last_day > 0 and today == last_day + 1:
		return maxi(prev_streak, 0) + 1
	return 1


## Meta-Fortschritt -> Dictionary (die Form in der Datei).
static func build_payload(
	points: int, perks: Array, foundings: int, streak: int, streak_day: int
) -> Dictionary:
	return {
		"version": META_VERSION,
		SAVE_POINTS: points,
		SAVE_PERKS: perks,
		SAVE_FOUNDINGS: foundings,
		SAVE_STREAK: streak,
		SAVE_STREAK_DAY: streak_day,
	}


## Meta-Fortschritt -> hübsch eingerückter JSON-Text.
static func encode_payload(payload: Dictionary) -> String:
	return JSON.stringify(payload, "\t")


## JSON-Text -> Dictionary. Leeres Dictionary, wenn der Text kein JSON-Objekt
## ist (abgeschnittene oder von Hand verhunzte Datei).
static func decode_payload(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}
