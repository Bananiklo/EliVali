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
##   - die gekauften Skills (ids) und die laufenden Forschungsprojekte
##     (HT-142: id -> Fertigstellungs-Zeitpunkt, damit sie auch während der
##     Abwesenheit weiterlaufen),
##   - die entdeckten Gebäudetypen (HT-193): jeder Typ, der in diesem Staat schon
##     einmal gebaut wurde – Grundlage für die 3D-Ansicht auf der Bau-Karte und
##     die Vorschau beim Platzieren,
##   - die Leaderboard-Bestwerte (HT-86) und die freigeschalteten Erfolge
##     (HT-145) – beide überleben bewusst auch `new_game()` und bilden damit den
##     „Meta"-Teil des Spielstands,
##   - die laufenden Aufträge samt Fortschritt (HT-126): welche Aufträge heute
##     bzw. diese Woche gelten, wie weit sie sind und was schon abgeholt wurde,
##   - die Großprojekte (HT-132): welche fertig sind und wann ein laufender Bau
##     fertig wird – als **absoluter** Zeitpunkt, damit er auch während der
##     Abwesenheit weiterläuft (wie die Forschungsprojekte),
##   - der Zeitpunkt des Speicherns (`saved_at_unix`, HT-92) als Grundlage für
##     den Offline-Fortschritt.
## Alles andere (Einkommensrate, Wohnkapazität, Staatskapazität …) leiten die
## Fach-Manager nach dem Laden von selbst wieder aus dem Grid ab. Dazu gehört
## seit Epic HT-E29 auch die **Größe des Staatsgebiets**: sie hängt an der Stufe
## des Rathauses und steht deshalb nicht im Spielstand – nur die Reihenfolge ist
## wichtig (erst die Fläche, dann die Gebäude darauf).
##
## Offline-Fortschritt (HT-E25): direkt nach dem Wiederaufbau rechnet
## `_apply_offline_progress()` aus den frisch abgeleiteten Raten und der
## verstrichenen Realzeit einmalig Geld, Bevölkerung und Wissen hoch. Das
## Balancing dazu steht gebündelt in `OfflineProgress`; das Ergebnis liegt als
## Bericht bereit (`get_last_offline_report()`), den die UI beim Start zeigt.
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
##
## 2 (Epic HT-E29): das Grid ist von 12×12 auf `GridState.GRID_SIZE` gewachsen,
## damit das Staatsgebiet später größer werden kann. Weil das Grid um den
## Ursprung zentriert ist, meint dieselbe Zellkoordinate seitdem einen anderen
## Ort – ältere Spielstände werden beim Laden verschoben
## (`migrate_building_cells`).
const SAVE_VERSION: int = 2

## Kantenlänge des Grids in Spielständen der Version 1. Grundlage der
## Zell-Migration und sonst nirgends von Bedeutung.
const LEGACY_GRID_SIZE: int = 12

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

# Angerechnete Abwesenheit des letzten Ladevorgangs in Sekunden (HT-92), schon
# geklemmt. 0 ohne Spielstand, nach `new_game()` und bei einem Spielstand ohne
# Zeitstempel.
var _last_offline_seconds: float = 0.0

# Ertrag des letzten Ladevorgangs (HT-93) – die Vorlage für den
# „Während du weg warst"-Bericht. Aufbau siehe `empty_report()`.
var _last_offline_report: Dictionary = empty_report()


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


## Der BuildController meldet sich hier an, sobald die Welt bereitsteht – und
## mit `null` wieder ab, wenn sie verlassen wird (HT-172).
func register_world(world: Node) -> void:
	_world = world


## Die angemeldete Welt (`null`, wenn keine läuft). Nur damit sich ein
## Controller beim Verlassen vergewissern kann, dass er sich selbst abmeldet und
## nicht die Welt, die schon nach ihm gekommen ist.
func get_world() -> Node:
	return _world


## Gibt es einen gespeicherten Spielstand?
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## Löscht den Spielstand (z. B. für einen echten Neustart).
func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)


## Läuft gerade eine Welt? Der `BuildController` meldet sich beim Start an und
## beim Verlassen wieder ab (HT-172). Wer wissen will, ob der Spieler im Spiel
## ist oder im Startbildschirm steht, fragt hier – etwa das Pause-Menü, das ohne
## Welt gar nicht aufgehen soll.
func has_world() -> bool:
	return _world != null


## Liest den Spielstand roh aus der Datei, **ohne** ihn anzuwenden. Grundlage der
## Zustandszeile am „Weiterspielen" im Startbildschirm (HT-172) – der ihn ja nur
## beschreiben und nicht laden will. Leeres Dictionary ohne oder bei kaputtem
## Spielstand.
func read_payload() -> Dictionary:
	if not has_save():
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("SaveLedger: Spielstand nicht lesbar (%s)." % SAVE_PATH)
		return {}
	var payload := decode_payload(file.get_as_text())
	file.close()
	return payload


## Sammelt den aktuellen Zustand und schreibt ihn nach `SAVE_PATH`.
## Gibt `true` bei Erfolg zurück. Während eines Ladevorgangs oder Neustarts
## passiert nichts (der Zustand ist dann noch im Umbau).
func save_game() -> bool:
	if _loading:
		return false

	var payload := build_payload(
		_capture_game_state(),
		_capture_skills(),
		_capture_buildings(),
		_capture_leaderboard(),
		Time.get_unix_time_from_system(),
		_capture_achievements(),
		_capture_research(),
		_game_state().get_discovered_buildings(),
		_capture_wonders(),
		_capture_missions(),
		_capture_world()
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

	var payload := read_payload()
	if payload.is_empty():
		push_warning("SaveLedger: Spielstand ist leer oder ungültig – ignoriert.")
		return false

	_loading = true

	# Erfolge zuerst (HT-145): der AchievementManager prüft bei jeder Änderung
	# von Geld/Wissen/Bevölkerung nach. Stünde die Wiederherstellung nach
	# `_apply_game_state()`, würde ein längst freigeschalteter Erfolg beim Laden
	# eines frisch gestarteten Spiels erneut auslösen und seine Belohnung ein
	# zweites Mal buchen.
	_apply_achievements(payload.get("achievements", []))

	# Dann die Ressourcen (Geld/Wissen/Bevölkerung), damit die Level-Prüfung beim
	# anschließenden Gebäude-Aufbau die richtigen Werte sieht.
	_apply_game_state(payload.get("game", {}))
	# Skills und laufende Forschungsprojekte gehören zusammen: `_apply_skills()`
	# leert den kompletten Skill-Zustand, `_apply_research()` setzt die Projekte
	# danach wieder auf (HT-142).
	_apply_skills(payload.get("skills", []))
	_apply_research(payload.get("research", {}))
	_apply_leaderboard(payload.get("leaderboard", {}))
	# Vor dem Wiederaufbau: die Gebäude fragen hier nach ihrer Restbauzeit.
	_apply_wonders(payload.get("wonders", {}))
	# Aufträge (HT-126): der Zustand gehört diesem Staat, nicht dem Spieler –
	# darum liegt er im Spielstand und nicht im Meta-Save.
	_apply_missions(payload.get("missions", {}))
	# Tageszeit (HT-183): rein optisch, darum ohne Rücksicht auf die Reihenfolge.
	_apply_world(payload.get("world", {}))

	# Staatsgebiet (HT-116) unmittelbar vor dem Wiederaufbau: ein großer Staat
	# steht zum Teil auf Fläche, die es erst ab einer Rathaus-Stufe gibt, und
	# eine Zelle außerhalb des Gebiets nimmt kein Gebäude an. Erst die Fläche,
	# dann was darauf steht.
	#
	# Die Ausbaustufe steht **nicht** im Spielstand: sie folgt aus dem Rathaus,
	# und dessen Stufe steht in den Gebäude-Einträgen. Ein abgeleiteter Zustand
	# soll auch abgeleitet bleiben – sonst gäbe es zwei Wahrheiten.
	var entries: Array = migrate_building_cells(payload.get("buildings", []), payload_version(payload))
	_apply_land_stage(town_hall_level_in(entries, _building_catalog()))

	if _world != null and _world.has_method("rebuild_from_save"):
		_world.rebuild_from_save(entries)

	# Entdeckte Gebäudetypen (HT-193) erst nach dem Wiederaufbau: ein Spielstand
	# ohne das Feld leitet den Zustand aus den bereits stehenden Gebäuden ab, und
	# die stehen erst jetzt.
	_apply_discovered(payload)

	# Staatslevel zuletzt hart setzen: der Aufbau kann es über die Rathaus-Stufe
	# nur anheben, ein einmal erreichtes Level bleibt aber erhalten (HT-51).
	var game: Dictionary = payload.get("game", {})
	if game.has("state_level"):
		_game_state().state_level = int(game["state_level"])

	# Bevölkerung ebenfalls erst jetzt: der Wiederaufbau leert das Grid einmal
	# komplett, die Wohnkapazität fällt dabei auf 0 – und der PopulationManager
	# hält die Invariante `population <= housing_capacity`, quartiert die eben
	# geladenen Einwohner also aus. Nach dem Aufbau steht der Wohnraum wieder,
	# darum wird der gespeicherte Stand hier ein zweites Mal gesetzt.
	if game.has("population"):
		_game_state().population = int(game["population"])

	# Offline-Fortschritt (HT-E25) ganz zum Schluss: erst jetzt stehen die
	# Gebäude wieder und die Fach-Manager haben ihre Raten frisch abgeleitet.
	_last_offline_seconds = OfflineProgress.offline_seconds(
		payload_saved_at(payload),
		Time.get_unix_time_from_system(),
		OfflineProgress.OFFLINE_SECONDS_CAP
	)
	_last_offline_report = _apply_offline_progress(_last_offline_seconds)

	_loading = false
	return true


## Löscht den Spielstand und setzt den kompletten Zustand auf einen echten
## Erststart zurück: Ressourcen auf die Startwerte, keine Skills mehr, Grid
## geleert und das Start-Rathaus neu in der Mitte. Danach ist der Zustand
## identisch zu einem frischen Spiel ohne vorhandenen Spielstand.
##
## Bewusst **nicht** zurückgesetzt: die Leaderboard-Bestwerte (HT-86) und die
## freigeschalteten Erfolge (HT-145) – ein Neustart soll weder den erreichten
## Rekord noch eine Auszeichnung kosten.
func new_game() -> void:
	_loading = true
	_reset_for_new_game()

	if _world != null and _world.has_method("reset_to_new_game"):
		_world.reset_to_new_game()

	# Startboni der gekauften Meta-Perks (HT-123): ein frischer Staat fängt mit
	# ihnen an, sonst wäre der Perk-Baum erst ab der übernächsten Gründung zu
	# spüren. Läuft nach dem Reset, weil `reset_state()` das Geld sonst wieder
	# auf den Startwert zöge.
	var meta := get_node_or_null("/root/MetaManager") as MetaLedger
	if meta != null:
		meta.apply_start_bonuses()

	_loading = false


## Räumt den Zustand für ein neues Spiel ab, **ohne** die Welt anzufassen und
## ohne die Startboni zu buchen (HT-172). Genau das braucht der Startbildschirm:
## dort gibt es noch keine Welt, und den frischen Staat samt Boni stellt danach
## der Weltstart selbst auf (`BuildController._ready()`).
func prepare_new_game() -> void:
	_loading = true
	_reset_for_new_game()
	_loading = false


## Der gemeinsame Kern beider Wege: Spielstand weg, Ressourcen, Skills,
## Großprojekte, Aufträge und Staatsgebiet auf Anfang.
func _reset_for_new_game() -> void:
	# Ein Neustart hat keine Abwesenheit – sonst würde der Bericht des vorigen
	# Ladevorgangs weiterhin bereitliegen.
	_last_offline_seconds = 0.0
	_last_offline_report = empty_report()

	delete_save()
	_game_state().reset_state()
	# Leere Liste: markiert nichts als gekauft, räumt laufende Forschungsprojekte
	# ab (HT-142) und setzt alle Skill-Multiplikatoren auf 1.0 zurück.
	_apply_skills([])
	# Großprojekte sind Fortschritt **dieses** Staates, kein Meta-Fortschritt wie
	# Erfolge und Bestwerte: eine Neugründung fängt ohne sie an (HT-132).
	_apply_wonders({})
	# Aufträge ebenso: der Fortschritt gehört dem alten Staat. Die Auswahl des
	# Tages bleibt dieselbe (sie hängt am Datum), nur die Balken stehen wieder
	# auf null (HT-126).
	_apply_missions({})
	# Staatsgebiet ebenso (HT-116): eine Neugründung fängt wieder auf der
	# Startfläche an – das neue Rathaus steht auf Stufe 1. Muss **vor**
	# `reset_to_new_game()` laufen, denn das Rathaus stellt sich in die Mitte der
	# dann aktiven Fläche.
	_apply_land_stage(1)
	# Und die Uhr auf Anfang (HT-183): ein neuer Staat fängt am Vormittag an und
	# nicht mitten in der Nacht des vorigen.
	var cycle := _day_cycle()
	if cycle != null:
		cycle.reset_time()


# --- Offline-Fortschritt (HT-E25) -------------------------------------------

## Angerechnete Abwesenheit des letzten Ladevorgangs in Sekunden – schon auf
## `OfflineProgress.OFFLINE_SECONDS_CAP` geklemmt (HT-92). 0 ohne Spielstand,
## nach `new_game()` und bei einem Spielstand ohne Zeitstempel.
func get_last_offline_seconds() -> float:
	return _last_offline_seconds


## Der Ertrag des letzten Ladevorgangs als Bericht (`seconds`, `money`,
## `population`, `knowledge`) – Vorlage fürs „Während du weg warst"-Modal
## (HT-94). Kopie, damit die UI ihn nicht verändern kann.
func get_last_offline_report() -> Dictionary:
	return _last_offline_report.duplicate()


## Rechnet den Offline-Ertrag aus den frisch abgeleiteten Raten hoch und
## schreibt ihn einmalig gut (HT-93). Jede Ressource geht über die reguläre API
## ihres Fach-Managers, damit die bestehenden Invarianten gelten: Geld über
## `earn()`, Wissen über `earn_knowledge()`, Bevölkerung über
## `apply_offline_growth()` (stoppt exakt an der Wohnkapazität).
##
## Bewusst **keine** Simulation: Level-Aufstiege, Skill-Käufe und Events werden
## nicht nachgeholt. Die Staatslevel-Prüfung läuft ohnehin an, weil sie an
## `money_changed` / `knowledge_changed` / `population_changed` hängt.
func _apply_offline_progress(seconds: float) -> Dictionary:
	var report := empty_report()
	report["seconds"] = seconds
	if seconds <= 0.0:
		return report

	# Der Wirkungsgrad ist Balancing (HT-95); ein Skill oder ein Großprojekt kann
	# ihn heben (`offline_yield_multiplier`). Alles trifft sich an dieser einen
	# Stelle, statt in jeder der drei Ressourcen-Hochrechnungen – und welche
	# Quelle den Bonus stellt, fragt `StateEffects` (HT-132).
	var efficiency: float = OfflineProgress.efficiency_with_bonus(
		StateEffects.total(SkillEffects.OFFLINE_YIELD_MULTIPLIER)
	)

	var economy := _economy_ledger()
	if economy != null:
		var money: float = OfflineProgress.offline_gain(
			economy.get_total_income_per_minute(), seconds, efficiency
		)
		economy.earn(money)
		report["money"] = money

	var progression := _progression_core()
	if progression != null:
		var knowledge: float = OfflineProgress.offline_gain(
			progression.knowledge_per_minute, seconds, efficiency
		)
		progression.earn_knowledge(knowledge)
		report["knowledge"] = knowledge

	# Die Bevölkerung rechnet der PopulationManager selbst hoch – er ist ihr
	# einziger Schreiber und hält dabei die Kapazitätsgrenze ein.
	var population := _population_register()
	if population != null:
		report["population"] = population.apply_offline_growth(seconds, efficiency)

	return report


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


func _capture_achievements() -> Array:
	var achievements := _achievement_ledger()
	if achievements == null:
		return []
	return achievements.capture_state()


func _capture_research() -> Dictionary:
	var skills := _skill_ledger()
	if skills == null:
		return {}
	return skills.capture_research()


func _capture_wonders() -> Dictionary:
	var wonders := _wonder_ledger()
	if wonders == null:
		return {}
	return wonders.capture_state()


func _capture_missions() -> Dictionary:
	var missions := _mission_ledger()
	if missions == null:
		return {}
	return missions.capture_state()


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


func _apply_research(data: Dictionary) -> void:
	var skills := _skill_ledger()
	if skills != null:
		skills.restore_research(data)


## Stellt die Großprojekte wieder her (HT-132). Muss **vor** dem Wiederaufbau der
## Gebäude laufen: der `BuildController` fragt beim Aufstellen, ob ein Wonder
## noch im Bau ist, um seine Baustelle mit der richtigen Restzeit zu zeigen.
func _apply_wonders(data: Dictionary) -> void:
	var wonders := _wonder_ledger()
	if wonders != null:
		wonders.restore_state(data)


## Stellt die laufenden Aufträge samt Fortschritt wieder her (HT-126). Ein
## leeres Dictionary (Neustart, Spielstand vor HT-E32) zieht frisch für heute.
func _apply_missions(data: Dictionary) -> void:
	var missions := _mission_ledger()
	if missions != null:
		missions.restore_state(data)


## Die Tageszeit (HT-183): wer am Abend speichert, macht am Abend weiter. Sie
## gehört zum Staat und nicht zum Spieler, liegt also im Spielstand und nicht in
## den Einstellungen. Ohne laufende Welt (Startbildschirm) gibt es nichts zu
## sichern.
func _capture_world() -> Dictionary:
	var cycle := _day_cycle()
	return {} if cycle == null else {"time_of_day": cycle.get_time_of_day()}


## Spielt die Tageszeit wieder ein. Ein Spielstand ohne den Eintrag (vor HT-183)
## lässt sie stehen, wo sie ist – das ist die Voreinstellung eines neuen Tages
## und keine falsche Uhrzeit.
func _apply_world(data: Dictionary) -> void:
	var cycle := _day_cycle()
	if cycle != null and data.has("time_of_day"):
		cycle.set_time_of_day(float(data["time_of_day"]))


## Setzt das Staatsgebiet auf die Ausbaustufe, die zu dieser Rathaus-Stufe gehört
## (HT-116) – ohne Meldung, denn ein wiederhergestelltes Gebiet ist kein
## Ereignis. Ohne Ausbaustufen-Katalog bleibt es bei der Startfläche.
func _apply_land_stage(town_hall_level: int) -> void:
	var stages := _land_stage_ledger()
	if stages != null:
		stages.restore_for_town_hall_level(town_hall_level)


func _apply_achievements(ids: Array) -> void:
	var achievements := _achievement_ledger()
	if achievements != null:
		achievements.restore_state(ids)


## Stellt die entdeckten Gebäudetypen wieder her (HT-193).
##
## Fehlt der Schlüssel (Spielstände vor HT-193), gilt jeder Typ als entdeckt, der
## bereits im Staat steht – wer ein Haus gebaut hat, soll durch das Update keine
## Silhouette zurückbekommen. Nur was noch nie gebaut wurde, ist danach noch
## unentdeckt.
func _apply_discovered(payload: Dictionary) -> void:
	if payload.has("discovered"):
		_game_state().set_discovered_buildings(payload.get("discovered", []))
		return
	_game_state().set_discovered_buildings(_discovered_from_world())


## Typ-ids aller aktuell im Grid stehenden Gebäude – die Migrationsquelle für
## Spielstände ohne `discovered`-Feld.
func _discovered_from_world() -> Array:
	var ids: Array = []
	var grid := get_node_or_null("/root/GridManager") as GridState
	if grid == null:
		return ids
	for node in grid.get_all_buildings():
		var building := node as Building
		if building == null or building.data == null:
			continue
		var id := String(building.data.id)
		if not id.is_empty() and not ids.has(id):
			ids.append(id)
	return ids


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Baut das Spielstand-Dictionary aus seinen Teilen. `saved_at_unix` ist der
## Speicherzeitpunkt als Unix-Zeit in UTC (HT-92) – Grundlage des
## Offline-Fortschritts. Ein älterer Spielstand ohne diesen Schlüssel bleibt
## lesbar und liefert beim Laden einfach 0 Sekunden Abwesenheit.
static func build_payload(
	game: Dictionary,
	skills: Array,
	buildings: Array,
	leaderboard: Dictionary,
	saved_at_unix: float,
	achievements: Array = [],
	research: Dictionary = {},
	discovered: Array = [],
	wonders: Dictionary = {},
	missions: Dictionary = {},
	world: Dictionary = {}
) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"game": game,
		"skills": skills,
		"buildings": buildings,
		"leaderboard": leaderboard,
		"saved_at_unix": saved_at_unix,
		"achievements": achievements,
		"research": research,
		"discovered": discovered,
		"wonders": wonders,
		"missions": missions,
		"world": world,
	}


## Der Speicherzeitpunkt eines Spielstands, 0.0 wenn er fehlt oder kaputt ist
## (Spielstände vor HT-92). Verträgt sowohl Zahl als auch Zahl-als-Text, weil
## JSON-Zahlen je nach Schreiber unterschiedlich ankommen können.
static func payload_saved_at(payload: Dictionary) -> float:
	var raw: Variant = payload.get("saved_at_unix", 0.0)
	if raw is float or raw is int:
		return float(raw)
	if raw is String:
		return float(raw) if (raw as String).is_valid_float() else 0.0
	return 0.0


## Kurzbeschreibung eines Spielstands für den Startbildschirm (HT-172):
## Staatslevel, Bevölkerung und Speicherzeitpunkt. Rein und statisch, damit sich
## die Zeile ohne Spielstand-Datei prüfen lässt. Fehlende Werte werden zu den
## Startwerten – ein Spielstand, der sie nicht enthält, beschreibt einen frisch
## gegründeten Staat.
static func save_summary(payload: Dictionary) -> Dictionary:
	var game: Dictionary = payload.get("game", {})
	return {
		"state_level": int(game.get("state_level", GameState.START_STATE_LEVEL)),
		"population": int(game.get("population", GameState.START_POPULATION)),
		"saved_at_unix": payload_saved_at(payload),
	}


## Leerer Offline-Bericht – zugleich die Beschreibung seines Aufbaus: die
## angerechnete Abwesenheit in Sekunden plus der Zuwachs je Ressource.
static func empty_report() -> Dictionary:
	return {"seconds": 0.0, "money": 0.0, "population": 0, "knowledge": 0.0}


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


## Formatversion eines Spielstands, 1 wenn das Feld fehlt oder kaputt ist.
static func payload_version(payload: Dictionary) -> int:
	var raw: Variant = payload.get("version", 1)
	return int(raw) if (raw is float or raw is int) else 1


## Verschiebt die Zellen älterer Spielstände in das gewachsene Grid (Version 1 →
## 2, Epic HT-E29). Das Grid ist um den Ursprung zentriert: eine größere
## Kantenlänge schiebt jede alte Zelle um die halbe Differenz nach innen, damit
## der Staat an derselben Stelle in der Welt wieder aufgebaut wird. Aktuelle
## Spielstände laufen unverändert durch.
static func migrate_building_cells(entries: Array, version: int) -> Array:
	if version >= SAVE_VERSION:
		return entries

	var offset: int = (GridState.GRID_SIZE - LEGACY_GRID_SIZE) / 2
	if offset == 0:
		return entries

	var moved: Array = []
	for entry in entries:
		var copy: Dictionary = (entry as Dictionary).duplicate()
		var origin: Vector2i = entry_origin(copy) + Vector2i(offset, offset)
		copy["cell"] = [origin.x, origin.y]
		moved.append(copy)
	return moved


## Die Stufe des Regierungssitzes in einer Liste von Gebäude-Einträgen, 0 wenn
## keiner dabei ist. Der Spielstand kennt nur Typ-ids – welcher Typ der
## Regierungssitz ist, sagt der Katalog (`BuildingData.is_supply_building()`),
## dieselbe Quelle wie bei Staatskapazität und Staatslevel. Der Katalog kommt als
## Parameter, damit die Rechnung ohne Autoloads prüfbar bleibt.
static func town_hall_level_in(entries: Array, registry: BuildingCatalog) -> int:
	if registry == null:
		return 0

	var best: int = 0
	for entry in entries:
		var data := registry.get_data(StringName(entry.get("id", "")))
		if data == null or not data.is_supply_building():
			continue
		best = maxi(best, int(entry.get("level", 1)))
	return best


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


func _achievement_ledger() -> AchievementLedger:
	return get_node_or_null("/root/AchievementManager") as AchievementLedger


func _economy_ledger() -> EconomyLedger:
	return get_node_or_null("/root/EconomyManager") as EconomyLedger


func _population_register() -> PopulationRegister:
	return get_node_or_null("/root/PopulationManager") as PopulationRegister


func _progression_core() -> ProgressionCore:
	return get_node_or_null("/root/ProgressionManager") as ProgressionCore


func _wonder_ledger() -> WonderLedger:
	return get_node_or_null("/root/WonderManager") as WonderLedger


func _mission_ledger() -> MissionLedger:
	return get_node_or_null("/root/MissionManager") as MissionLedger



func _land_stage_ledger() -> LandStageLedger:
	return get_node_or_null("/root/LandStageManager") as LandStageLedger


func _building_catalog() -> BuildingCatalog:
	return get_node_or_null("/root/BuildingRegistry") as BuildingCatalog


## Der Tag-und-Nacht-Zyklus der laufenden Welt (HT-183). Er ist kein Autoload,
## sondern hängt in `World.tscn` – gefunden wird er darum über seine Gruppe,
## genau wie der `StateGround`. `null` im Startbildschirm.
func _day_cycle() -> DayCycle:
	return get_tree().get_first_node_in_group(DayCycle.GROUP_NAME) as DayCycle
