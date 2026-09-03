extends Node
class_name SaveLedger
## Spielstand speichern und laden (Säule-übergreifend: Bauen, Wirtschaft,
## Bevölkerung, Wissen, Progression).
##
## Als Autoload trägt dieser Knoten den Namen `SaveManager`; die Klasse heißt
## bewusst anders (`SaveLedger`), gleiches Muster wie GameState/GameManager.
##
## Der Spielstand liegt als **lesbares JSON** in `user://savegame.json` – bewusst
## kein Binärformat, damit sich Werte zur Not von Hand nachschauen und anpassen
## lassen. Gespeichert wird:
##   - die nicht abgeleiteten `GameState`-Werte (Geld, Bevölkerung, Wissen,
##     Zufriedenheit, Staatslevel, Steuersatz),
##   - jedes platzierte Gebäude (Typ-id, Ursprungszelle, Ausbaustufe),
##   - die gekauften Skills (ids),
##   - die Leaderboard-Bestwerte (HT-86; überleben bewusst auch `new_game()`).
## Alles andere (Einkommensrate, Wohnkapazität, Staatskapazität …) leiten die
## Fach-Manager nach dem Laden von selbst wieder aus dem Grid ab.
##
## Der `BuildController` meldet sich beim Start über `register_world()` an und
## übernimmt das eigentliche Erzeugen/Entfernen der Gebäude-Knoten – dieser
## Manager kennt die Szene nicht.

## Ablageort des Spielstands.
const SAVE_PATH: String = "user://savegame.json"

## Während des Schreibens genutzte Zwischendatei. Erst wenn sie vollständig
## geschrieben ist, ersetzt sie atomar `SAVE_PATH` – so kann ein Absturz mitten
## im Speichern keinen halb geschriebenen Spielstand hinterlassen.
const SAVE_PATH_TMP: String = "user://savegame.json.tmp"

## Formatversion des Spielstands. Bei inkompatiblen Änderungen hochzählen und
## `load_game()` einen Migrationspfad geben.
const SAVE_VERSION: int = 1

## Abstand zwischen zwei automatischen Speicherungen (Sekunden). Bewusst als
## klar benannte Konstante, damit sich das Intervall leicht anpassen lässt.
const AUTOSAVE_INTERVAL_SECONDS: float = 60.0

# Vom BuildController gesetzt (siehe register_world). Ohne ihn werden Gebäude
# weder erfasst noch wiederhergestellt – und ohne ihn gibt es auch kein
# laufendes Spiel, das zu sichern wäre (Auto-Save/Beenden prüfen darauf).
var _world: Node = null

# True, solange ein Spielstand gerade geladen oder ein Neustart ausgeführt wird.
# Verhindert, dass ein Auto-Save oder das Beenden-Signal mitten im Umbau einen
# inkonsistenten Zwischenzustand schreibt.
var _loading: bool = false

# Timer für den Auto-Save; in `_ready()` erzeugt.
var _autosave_timer: Timer = null


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält – sonst würde der
	# Auto-Save im Pause-Zustand einfach aussetzen.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_autosave_timer = Timer.new()
	_autosave_timer.wait_time = AUTOSAVE_INTERVAL_SECONDS
	_autosave_timer.autostart = true
	_autosave_timer.timeout.connect(_on_autosave_timeout)
	add_child(_autosave_timer)


## Speichert beim Schließen des Fensters und beim Wechsel in den Hintergrund
## (Mobile: `NOTIFICATION_APPLICATION_PAUSED`, Android-Zurück-Taste). So geht der
## Fortschritt auch ohne bewusstes "Speichern & Beenden" nicht verloren.
func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST:
			if _world != null and not _loading:
				save_game()


func _on_autosave_timeout() -> void:
	if _world != null and not _loading:
		save_game()


## Der BuildController meldet sich hier an, sobald die Welt bereitsteht.
func register_world(world: Node) -> void:
	_world = world


## Gibt es einen gespeicherten Spielstand?
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Löscht den Spielstand (z. B. für einen echten Neustart).
func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)


## Sammelt den aktuellen Zustand und schreibt ihn nach `SAVE_PATH`.
## Gibt `true` bei Erfolg zurück. Während eines Ladevorgangs oder Neustarts
## passiert nichts (der Zustand ist dann noch im Umbau).
func save_game() -> bool:
	if _loading:
		return false

	var payload := build_payload(
		_capture_game_state(), _capture_skills(), _capture_buildings(), _capture_leaderboard()
	)

	# Atomar schreiben: erst vollständig in die Zwischendatei, dann per Rename an
	# die eigentliche Stelle. Ein Absturz mitten im Schreiben trifft nur die
	# Zwischendatei, der letzte gültige Spielstand bleibt unberührt.
	var file := FileAccess.open(SAVE_PATH_TMP, FileAccess.WRITE)
	if file == null:
		push_warning("SaveLedger: Spielstand nicht schreibbar (%s)." % SAVE_PATH_TMP)
		return false
	file.store_string(encode_payload(payload))
	file.close()

	var dir := DirAccess.open("user://")
	if dir == null:
		push_warning("SaveLedger: user://-Verzeichnis nicht erreichbar.")
		return false
	var err := dir.rename(SAVE_PATH_TMP.get_file(), SAVE_PATH.get_file())
	if err != OK:
		push_warning("SaveLedger: Spielstand nicht ersetzbar (Fehler %d)." % err)
		return false
	return true


## Liest `SAVE_PATH` und stellt den Zustand wieder her. Gibt `true` bei Erfolg
## zurück; bei fehlender oder kaputter Datei `false` (ohne Änderung am Spiel).
func load_game() -> bool:
	if not has_save():
		return false

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("SaveLedger: Spielstand nicht lesbar (%s)." % SAVE_PATH)
		return false
	var payload := decode_payload(file.get_as_text())
	file.close()

	if payload.is_empty():
		push_warning("SaveLedger: Spielstand ist leer oder ungültig – ignoriert.")
		return false

	_loading = true

	# Reihenfolge: erst die Ressourcen (Geld/Wissen/Bevölkerung), damit die
	# Level-Prüfung beim anschließenden Gebäude-Aufbau die richtigen Werte sieht.
	_apply_game_state(payload.get("game", {}))
	_apply_skills(payload.get("skills", []))
	_apply_leaderboard(payload.get("leaderboard", {}))

	if _world != null and _world.has_method("rebuild_from_save"):
		_world.rebuild_from_save(payload.get("buildings", []))

	# Staatslevel zuletzt hart setzen: der Aufbau kann es über die Rathaus-Stufe
	# nur anheben, ein einmal erreichtes Level bleibt aber erhalten (HT-51).
	var game: Dictionary = payload.get("game", {})
	if game.has("state_level"):
		_game_state().state_level = int(game["state_level"])

	_loading = false
	return true


## Löscht den Spielstand und setzt den kompletten Zustand auf einen echten
## Erststart zurück: Ressourcen auf die Startwerte, keine Skills mehr, Grid
## geleert und das Start-Rathaus neu in der Mitte. Danach ist der Zustand
## identisch zu einem frischen Spiel ohne vorhandenen Spielstand.
##
## Bewusst **nicht** zurückgesetzt: die Leaderboard-Bestwerte (HT-86) – ein
## Neustart soll den erreichten Rekord nicht kosten.
func new_game() -> void:
	_loading = true

	delete_save()
	_game_state().reset_state()
	# Leere Liste: markiert nichts als gekauft und setzt alle Skill-Multiplikatoren
	# auf den neutralen Wert 1.0 zurück.
	_apply_skills([])

	if _world != null and _world.has_method("reset_to_new_game"):
		_world.reset_to_new_game()

	_loading = false


# --- Zustand einsammeln ------------------------------------------------------

func _capture_game_state() -> Dictionary:
	var g := _game_state()
	return {
		"money": g.money,
		"population": g.population,
		"happiness": g.happiness,
		"knowledge": g.knowledge,
		"state_level": g.state_level,
		"tax_rate": g.tax_rate,
	}


func _capture_skills() -> Array:
	var skills := _skill_ledger()
	if skills == null:
		return []
	var ids: Array = []
	for data in skills.get_all():
		if skills.is_purchased(data.id):
			ids.append(String(data.id))
	return ids


func _capture_buildings() -> Array:
	if _world != null and _world.has_method("capture_buildings"):
		return _world.capture_buildings()
	return []


func _capture_leaderboard() -> Dictionary:
	var leaderboard := _leaderboard_ledger()
	if leaderboard == null:
		return {}
	return leaderboard.capture_bests()


# --- Zustand anwenden -------------------------------------------------------

func _apply_game_state(data: Dictionary) -> void:
	var g := _game_state()
	g.money = float(data.get("money", GameState.START_MONEY))
	g.knowledge = float(data.get("knowledge", GameState.START_KNOWLEDGE))
	g.tax_rate = float(data.get("tax_rate", GameState.START_TAX_RATE))
	g.state_level = int(data.get("state_level", GameState.START_STATE_LEVEL))
	g.population = int(data.get("population", GameState.START_POPULATION))
	g.happiness = float(data.get("happiness", GameState.START_HAPPINESS))


func _apply_skills(ids: Array) -> void:
	var skills := _skill_ledger()
	if skills != null and skills.has_method("restore_purchased"):
		skills.restore_purchased(ids)


func _apply_leaderboard(data: Dictionary) -> void:
	var leaderboard := _leaderboard_ledger()
	if leaderboard != null:
		leaderboard.restore_bests(data)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Baut das Spielstand-Dictionary aus seinen vier Teilen.
static func build_payload(game: Dictionary, skills: Array, buildings: Array, leaderboard: Dictionary) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"game": game,
		"skills": skills,
		"buildings": buildings,
		"leaderboard": leaderboard,
	}


## Spielstand-Dictionary -> hübsch eingerückter JSON-Text.
static func encode_payload(payload: Dictionary) -> String:
	return JSON.stringify(payload, "\t")


## JSON-Text -> Dictionary. Leeres Dictionary, wenn der Text kein JSON-Objekt ist.
static func decode_payload(text: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


## Ein Gebäude-Eintrag für den Spielstand.
static func building_entry(id: StringName, origin: Vector2i, level: int) -> Dictionary:
	return {"id": String(id), "cell": [origin.x, origin.y], "level": level}


## Ursprungszelle eines Gebäude-Eintrags (verträgt fehlende/kaputte Werte).
static func entry_origin(entry: Dictionary) -> Vector2i:
	var cell: Array = entry.get("cell", [0, 0])
	if cell.size() < 2:
		return Vector2i.ZERO
	return Vector2i(int(cell[0]), int(cell[1]))


# --- Lazy-Zugriff auf die anderen Autoloads --------------------------------
# Bewusst per get_node statt @onready: dieser Manager wird erst nach dem
# Spielstart benutzt, so hängt das Parsen nicht an der Autoload-Reihenfolge.

func _game_state() -> GameState:
	return get_node("/root/GameManager") as GameState


func _skill_ledger() -> SkillLedger:
	return get_node_or_null("/root/SkillManager") as SkillLedger


func _leaderboard_ledger() -> LeaderboardLedger:
	return get_node_or_null("/root/LeaderboardManager") as LeaderboardLedger
