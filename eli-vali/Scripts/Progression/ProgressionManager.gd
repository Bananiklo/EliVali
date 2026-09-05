extends Node
class_name ProgressionCore
## Fach-Manager der Säule "Wissen" (Autoload-Name "ProgressionManager").
##
## Verantwortlich für die Wissens-Ressource (HT-E11):
##  - `knowledge_per_minute`: Summe der `BuildingData.knowledge`-Werte aller
##    platzierten Gebäude, bei jeder Grid-Änderung frisch aus der Gebäudeliste
##    abgeleitet (gleiches Muster wie `EconomyLedger.income_per_minute`). Ab
##    HT-90 zusätzlich um den Bevölkerungs-/Bildungsfaktor skaliert
##    (`population_knowledge_factor()`) – ohne Menschen keine Forschung.
##  - Wissens-Tick: ein `Timer` schreibt die Minutenrate anteilig auf
##    `GameManager.knowledge`, zeitbasiert und damit unabhängig von der Framerate
##    (gleiches Muster wie der Einnahmen-Tick im EconomyManager).
##  - Abzugs-API (`can_afford_knowledge`, `spend_knowledge`): dieser Manager ist
##    der einzige Schreiber von `GameManager.knowledge` außerhalb von
##    Debug-Werkzeugen (gleiches Muster wie `EconomyLedger` bei `money`), damit
##    spätere Systeme (Skill-Tree, HT-E12) Wissen kontrolliert abziehen können.
##
## Staatskapazität (HT-E13): dieser Manager ist außerdem der einzige Schreiber
## von `GameManager.state_capacity_used` / `_max`. Die Kapazität fasst Energie,
## Wasser, Infrastruktur und Verwaltung abstrakt zusammen (Workaround statt eines
## Versorgungsnetzes). `used` ist die Summe von `BuildingData.state_capacity_cost`
## aller Gebäude, `max` die Summe der von Versorgungsbauten (Rathaus, je nach
## `level`) gelieferten Kapazität – beides bei jedem `GridManager.cell_changed`
## frisch abgeleitet. `has_capacity_for()` beantwortet dem BuildController, ob ein
## weiterer Bau in die freie Kapazität passt.
##
## Staatslevel (HT-E15): dieser Manager ist auch der einzige Schreiber von
## `GameManager.state_level`. Der Sockel ist das Level des Rathauses (HT-50/#66);
## darüber heben datengetriebene `LevelData`-Bedingungen aus `Data/Levels/`
## (Bevölkerung, Geld, Wissen, benötigte Gebäude) das Level – laufend geprüft und
## nie fallend (kein Rück-Level, HT-51/#67). `BuildingData.unlock_level` wird vom
## `BuildCatalogUI` gegen `state_level` geprüft (HT-52/#68).
##
## Kommunikation läuft ausschließlich über Signale, nie über harte Knoten-Pfade.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager und EconomyLedger/EconomyManager), damit andere Systeme
## sie typisiert über `get_node("/root/ProgressionManager") as ProgressionCore`
## ansprechen können, ohne beim Parsen von der Autoload-Reihenfolge abzuhängen.

## Abstand zwischen zwei Wissens-Gutschriften in Sekunden. Kleiner = flüssiger
## steigendes Wissen, größer = weniger Timer-Aufrufe. Bewusst als Konstante,
## damit der Wert beim Balancing an einer Stelle liegt.
const TICK_INTERVAL_SECONDS: float = 1.0

## Sekunden pro Minute – `BuildingData.knowledge` ist als Rate "pro Minute"
## definiert.
const SECONDS_PER_MINUTE: float = 60.0

## Ordner mit den `LevelData`-Ressourcen (HT-E15).
const LEVELS_DIR: String = "res://Data/Levels"

# --- Bevölkerungs-/Bildungsfaktor (HT-90) ------------------------------------
# Eine Schule ohne Schüler forscht nicht: die Bevölkerung skaliert die
# Wissensrate, analog zum Job-Deckungsgrad in `EconomyLedger.productivity_factor`.
# Bewusst eine sättigende Kurve statt einer Geraden – der Zuwachs pro Einwohner
# nimmt ab, damit reines Bevölkerungswachstum das Wissen nicht davonlaufen lässt.
# Ohne Bevölkerung ist der Faktor neutral 1.0: ein frischer Staat verliert nichts,
# er gewinnt nur nichts dazu. Beide Zahlen sind Platzhalter fürs Balancing.

## Bevölkerung, bei der die Hälfte des Maximalbonus erreicht ist. Größer =
## später einsetzender Bonus.
const KNOWLEDGE_POPULATION_HALF_POINT: float = 120.0

## Obergrenze des Bevölkerungs-Faktors (1.0 = kein Bonus). Wird nur asymptotisch
## angenähert, nie exakt erreicht.
const KNOWLEDGE_POPULATION_FACTOR_MAX: float = 2.0

## Feuert, wenn sich die Wissensrate ändert (Bau / Abriss von Bildungsgebäuden).
## Wert ist Wissen pro Minute – Andockpunkt fürs Overlay (HT-E11).
signal knowledge_per_minute_changed(value: float)

## Feuert bei einem Staatslevel-Aufstieg (HT-E15). `level` ist das neue Level,
## `display_name` kommt aus der `LevelData` (leer beim Rathaus-Sockel-Aufstieg).
## Andockpunkt für Spieler-Feedback (Toast) – die reine Zahl steht in
## `GameManager.state_level` / `state_level_changed`.
signal state_level_up(level: int, display_name: String)

## Aktuelle Wissensrate (Wissen pro Minute) aus allen platzierten Gebäuden.
## Wird nur intern geschrieben; Außenstehende lesen den Wert oder hören auf
## `knowledge_per_minute_changed`.
var knowledge_per_minute: float = 0.0

## Skill-Multiplikator auf die Wissensrate (HT-E12, `SkillData.effect_type`
## &"knowledge_multiplier"). 1.0 = kein Bonus. Einziger Schreiber: `SkillManager`.
var knowledge_multiplier: float = 1.0

# Der GameState-Singleton (Autoload-Name "GameManager") und das Datengrid
# (Autoload-Name "GridManager"). Über den /root-Pfad geholt, damit der Parser
# nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")

# Der SkillManager (Autoload-Name "SkillManager") als einzige Quelle der aktiven
# Skill-Modifikatoren (HT-165). Aufgeschoben verbunden: er steht in der
# Autoload-Reihenfolge hinter diesem Manager.
var _skills: SkillLedger = null

var _tick_timer: Timer

# --- Staatslevel (HT-E15) --------------------------------------------------
# Alle `LevelData` aufsteigend nach `level` sortiert.
var _levels: Array[LevelData] = []

# Bei jedem `cell_changed` frisch: Gebäudeanzahl je id und das Rathaus-Level.
# Getrennt gecacht, damit Geld-/Bevölkerungs-Ticks die Level-Prüfung ohne
# Grid-Iteration wiederholen können.
var _building_counts: Dictionary = {}
var _town_hall_level: int = 0


func _ready() -> void:
	_load_levels()

	# Progression reagiert auf verfügbares Wissen, Geld und Bevölkerung
	# (Staatslevel-Bedingungen, HT-E15).
	_game_state.knowledge_changed.connect(_on_progress_stat_changed)
	_game_state.money_changed.connect(_on_progress_stat_changed)
	# Die Bevölkerung ist doppelt relevant: Level-Bedingung (HT-E15) und
	# Bildungsfaktor auf die Wissensrate (HT-90) – daher ein eigener Handler.
	_game_state.population_changed.connect(_on_population_changed)
	_game_state.state_capacity_used_changed.connect(_on_state_capacity_changed)
	_game_state.state_capacity_max_changed.connect(_on_state_capacity_changed)

	# Bei jeder Belegung / Freigabe die Wissensrate (HT-E11), die Staatskapazität
	# (HT-E13) und die Level-Voraussetzungen (HT-E15) neu aus dem Grid ableiten.
	# Ein Gebäude-Upgrade (HT-E16) ändert dieselben Größen – vor allem hebt ein
	# Rathaus-Upgrade das Kapazitäts-Angebot und den Staatslevel-Sockel.
	_grid.cell_changed.connect(_on_cell_changed)
	_grid.building_changed.connect(_on_building_changed)
	_recompute_knowledge_per_minute()
	_recompute_state_capacity()
	_recompute_building_snapshot()
	_recompute_state_level()

	_tick_timer = Timer.new()
	_tick_timer.name = "KnowledgeTick"
	_tick_timer.wait_time = TICK_INTERVAL_SECONDS
	_tick_timer.autostart = true
	add_child(_tick_timer)
	_tick_timer.timeout.connect(_on_knowledge_tick)

	# Aufgeschoben, weil die Effekt-Quellen erst nach diesem Autoload entstehen.
	_connect_effect_sources.call_deferred()


## Wissen, Geld oder Bevölkerung haben sich geändert – das kann eine
## Level-Bedingung erfüllen (HT-E15). Die Gebäude-Bedingung liegt gecacht vor,
## daher genügt hier die reine Neuprüfung.
# --- Modifikatoren (HT-165 / HT-132) ----------------------------------------
# Gefragt wird nie eine einzelne Quelle, sondern `StateEffects`: es legt Skills
# und Großprojekte zusammen. Verbunden werden dagegen alle Quellen einzeln – nur
# sie wissen, wann sich bei ihnen etwas geändert hat.

## Verbindet sich mit allen Effekt-Quellen und leitet einmal mit ihren Effekten
## nach. Fehlt eine (Unit-Tests ohne Szene), bleibt alles beim Listenwert.
func _connect_effect_sources() -> void:
	_skills = get_node_or_null("/root/SkillManager") as SkillLedger
	if _skills != null:
		_skills.effect_changed.connect(_on_effect_changed)
	var wonders := get_node_or_null("/root/WonderManager") as WonderLedger
	if wonders != null:
		wonders.effect_changed.connect(_on_effect_changed)
	_refresh_from_grid()


## Ein Skill ist wirksam geworden: Wissensrate, Staatskapazität und die
## Level-Schwellen können sich alle drei verschoben haben.
func _on_effect_changed(_effect_type: StringName) -> void:
	_refresh_from_grid()


## Summe eines Modifikators über alle Quellen (Skills, Großprojekte), oder 0.0
## außerhalb einer laufenden Szene.
func _effect(effect_type: StringName, target: StringName = &"") -> float:
	return StateEffects.total(effect_type, target)


func _on_progress_stat_changed(_value: Variant) -> void:
	_recompute_state_level()


## Die Bevölkerung trägt die Bildung: sie skaliert die Wissensrate (HT-90) und
## kann zugleich eine Level-Bedingung erfüllen (HT-E15).
func _on_population_changed(_value: int) -> void:
	_recompute_knowledge_per_minute()
	_recompute_state_level()


func _on_state_capacity_changed(_value: int) -> void:
	# Die Kapazitäts-Auslastung fließt aktuell nicht in den Aufstieg ein – die
	# Bedingungen stehen in den `LevelData` (HT-E15).
	pass


# --- Abzugs-API ---------------------------------------------------------------

## Reicht das aktuelle Wissen für `amount`?
func can_afford_knowledge(amount: float) -> bool:
	return amount <= _game_state.knowledge


## Zieht `amount` vom Wissen ab, wenn es reicht. Gibt `true` bei Erfolg zurück,
## `false` (ohne jede Änderung) bei zu wenig Wissen oder negativem Betrag.
func spend_knowledge(amount: float) -> bool:
	if amount < 0.0 or not can_afford_knowledge(amount):
		return false
	_game_state.knowledge -= amount
	return true


## Schreibt `amount` dem Wissen gut (Wissens-Tick). Beträge <= 0 werden ignoriert.
func earn_knowledge(amount: float) -> void:
	if amount <= 0.0:
		return
	_game_state.knowledge += amount


# --- Skill-Effekte (HT-E12) ---------------------------------------------------

## Setzt `knowledge_multiplier` (Gesamtsumme aus gekauften Skills, 1.0 = kein
## Bonus) und rechnet die Wissensrate sofort neu, damit der Effekt messbar wirkt.
func set_knowledge_multiplier(value: float) -> void:
	if is_equal_approx(value, knowledge_multiplier):
		return
	knowledge_multiplier = value
	_recompute_knowledge_per_minute()


# --- Wissensrate ---------------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_refresh_from_grid()


## Ein Gebäude-Upgrade (HT-E16) skaliert `knowledge` und `state_capacity_cost`
## und hebt – beim Rathaus – Kapazitäts-Angebot und Staatslevel-Sockel.
## Dieselbe Neuableitung wie bei Bau / Abriss.
func _on_building_changed(_cell: Vector2i) -> void:
	_refresh_from_grid()


## Leitet Wissensrate, Staatskapazität, den Gebäude-Snapshot und daraus das
## Staatslevel frisch aus dem Grid ab.
func _refresh_from_grid() -> void:
	_recompute_knowledge_per_minute()
	_recompute_state_capacity()
	_recompute_building_snapshot()
	_recompute_state_level()


## Leitet `knowledge_per_minute` frisch aus allen belegten Zellen ab (gleiches
## Muster wie `EconomyLedger._recompute_income`), skaliert um den
## Bevölkerungs-/Bildungsfaktor (HT-90). Neuberechnung statt Delta-Buchhaltung,
## damit der Wert nie von der Gebäudeliste abdriftet.
func _recompute_knowledge_per_minute() -> void:
	var total: float = (
		(
			sum_knowledge(_grid.get_active_buildings())
			* population_knowledge_factor(_game_state.population)
			+ civic_knowledge(
				_game_state.population, _effect(SkillEffects.KNOWLEDGE_FROM_POPULATION)
			)
		)
		* knowledge_multiplier
	)
	if is_equal_approx(total, knowledge_per_minute):
		return
	knowledge_per_minute = total
	knowledge_per_minute_changed.emit(knowledge_per_minute)


func _on_knowledge_tick() -> void:
	earn_knowledge(tick_knowledge(knowledge_per_minute, TICK_INTERVAL_SECONDS))


# --- Staatskapazität (HT-E13) -----------------------------------------------

## Leitet `state_capacity_used` (Verbrauch aller Gebäude) und
## `state_capacity_max` (Angebot der Versorgungsbauten je Level) frisch aus dem
## Grid ab und schreibt sie nach `GameManager`. Neuberechnung statt
## Delta-Buchhaltung, damit die Werte nie von der Gebäudeliste abdriften
## (gleiches Muster wie `_recompute_knowledge_per_minute` und
## `PopulationRegister._recompute_housing_capacity`). Die GameManager-Setter
## klemmen auf `>= 0` und feuern ihre Signale nur bei echter Änderung.
func _recompute_state_capacity() -> void:
	# Zwei verschiedene Listen (HT-E33): **verbraucht** wird ab dem ersten Tag,
	# auch von einer Baustelle – sonst ließe sich das Kapazitätslimit umgehen,
	# indem man alles gleichzeitig anfängt. **Geliefert** wird erst, wenn der
	# Versorgungsbau steht.
	_game_state.state_capacity_used = sum_capacity_cost(_grid.get_all_buildings())
	_game_state.state_capacity_max = int(
		float(sum_capacity_supply(_grid.get_active_buildings()))
		* (1.0 + _effect(SkillEffects.STATE_CAPACITY_MULTIPLIER))
	)


## Passt ein zusätzlicher Verbrauch von `additional_cost` noch in die freie
## Staatskapazität? Der BuildController fragt das vor jedem Platzieren ab
## (HT-46/#62). Negativer Verbrauch (kein Gebäudetyp hat das) gilt als passend.
func has_capacity_for(additional_cost: int) -> bool:
	return can_place(
		_game_state.state_capacity_used, _game_state.state_capacity_max, additional_cost
	)


## Wie viel Staatskapazität gerade frei ist. Beantwortet die Anschlussfrage zu
## `has_capacity_for()`: nicht nur „passt es nicht?", sondern „wie viel fehlt?"
## – die Zahl, die der Hinweis an der Zelle nennt (HT-186). Nie negativ; ein
## Überhang (etwa nach einem Rathaus-Abriss) heißt schlicht „nichts frei".
func free_capacity() -> int:
	return maxi(_game_state.state_capacity_max - _game_state.state_capacity_used, 0)


# --- Staatslevel (HT-E15) -------------------------------------------------

## Lädt alle `LevelData` aus `Data/Levels/` und sortiert sie aufsteigend nach
## `level` (Muster wie `BuildingCatalog.reload`). Die reine Aufstiegs-Rechnung
## steckt in den statischen Helfern unten und ist damit ohne Autoload testbar.
func _load_levels() -> void:
	_levels.clear()

	var dir := DirAccess.open(LEVELS_DIR)
	if dir == null:
		push_warning("ProgressionCore: Ordner '%s' nicht gefunden." % LEVELS_DIR)
		return

	for file_name in dir.get_files():
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		var data := load("%s/%s" % [LEVELS_DIR, resource_name]) as LevelData
		if data == null:
			push_warning("ProgressionCore: '%s' ist keine LevelData – übersprungen." % resource_name)
			continue
		_levels.append(data)

	_levels.sort_custom(func(a: LevelData, b: LevelData) -> bool: return a.level < b.level)


## Cacht Gebäudeanzahl je id und das Rathaus-Level frisch aus dem Grid – bei
## jedem `cell_changed`, damit die Level-Prüfung bei Geld-/Bevölkerungs-Ticks
## nicht über alle Gebäude iterieren muss.
func _recompute_building_snapshot() -> void:
	# Eine Baustelle erfüllt noch keine Level-Bedingung (HT-E33).
	var buildings: Array = _grid.get_active_buildings()
	_building_counts = count_buildings_by_id(buildings)
	_town_hall_level = town_hall_level(buildings)


## Rechnet das Staatslevel neu: Sockel ist das Rathaus-Level (HT-50/#66), darüber
## heben erfüllte `LevelData`-Bedingungen (HT-51/#67). Das Level fällt nie
## (kein Rück-Level); bei einem echten Aufstieg feuert `state_level_up` und ein
## Toast informiert den Spieler.
func _recompute_state_level() -> void:
	if _town_hall_level < 1:
		return # ohne Rathaus bleibt das Startlevel stehen

	var target: int = highest_reached_level(
		_town_hall_level,
		_levels,
		_game_state.population,
		_game_state.money,
		_game_state.knowledge,
		_building_counts,
		1.0 + _effect(SkillEffects.LEVEL_THRESHOLD_MULTIPLIER)
	)
	if target <= _game_state.state_level:
		return

	var previous: int = _game_state.state_level
	_game_state.state_level = target
	# Für jede übersprungene Stufe eine Meldung – normal ist genau eine.
	for lvl in range(previous + 1, target + 1):
		var data := level_data_for(_levels, lvl)
		var label: String = data.display_name if data != null else ""
		state_level_up.emit(lvl, label)
		_show_level_up_toast(lvl, label)

	# Der Vollbild-Akzent (HT-149) kommt **einmal**, auch wenn mehrere Stufen auf
	# einen Schlag fallen: gefeiert wird der Aufstieg, nicht jede Zwischenstufe.
	_celebrate_level_up()


## Zeigt dem Spieler den Aufstieg an. Der Toast hat dafür eine eigene, größere
## Darstellung (HT-71) – ein Staatslevel ist ein Ereignis und keine Randnotiz.
## Fehlt der Toast-Autoload, passiert nichts.
func _show_level_up_toast(level: int, label: String) -> void:
	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast == null:
		return
	toast.show_level_up(level, label)


## Der kurze Vollbild-Akzent zum Aufstieg (HT-149). Er ersetzt die Karte nicht,
## er kommt davor: das Leuchten sagt „etwas Großes", die Karte sagt „was".
## Fehlt der Autoload, passiert nichts.
func _celebrate_level_up() -> void:
	var celebration := get_node_or_null("/root/Celebration") as CelebrationLayer
	if celebration == null:
		return
	celebration.celebrate(CelebrationLayer.KIND_STATE_LEVEL)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Summe der `knowledge`-Werte einer Gebäudeliste (HT-E11). Knoten, die kein
## `Building` sind oder keine `BuildingData` tragen, zählen als 0.
static func sum_knowledge(buildings: Array) -> float:
	var total: float = 0.0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.get_knowledge()
	return total


## Anteiliges Wissen, das eine Minutenrate in `interval_seconds` abwirft
## (gleiches Muster wie `EconomyLedger.tick_earnings`).
## Wissen pro Minute, das die Bevölkerung selbst erzeugt (HT-164,
## `knowledge_from_population`): `per_capita` je Einwohner. Ohne den Skill exakt
## 0 - Wissen kommt dann weiterhin nur aus Bildungsgebäuden.
##
## Bewusst **nicht** über `population_knowledge_factor` geführt: der Faktor
## beschreibt, wie gut eine Bevölkerung vorhandene Schulen ausnutzt. Dieser Skill
## macht die Bevölkerung selbst zur Quelle, das ist eine andere Aussage.
static func civic_knowledge(population: int, per_capita: float) -> float:
	if per_capita <= 0.0 or population <= 0:
		return 0.0
	return float(population) * per_capita


static func tick_knowledge(rate_per_minute: float, interval_seconds: float) -> float:
	return rate_per_minute * (interval_seconds / SECONDS_PER_MINUTE)


## Multiplikator auf die Wissensrate abhängig von der Bevölkerung (HT-90):
## Bildungseinrichtungen brauchen Menschen, die sie nutzen. Sanft sättigende
## Kurve über den Anteil `population / (population + KNOWLEDGE_POPULATION_HALF_POINT)`,
## der von 0 nach 1 läuft; der Faktor geht damit von 1.0 gegen
## `KNOWLEDGE_POPULATION_FACTOR_MAX` und überschreitet ihn nie.
##  - keine Bevölkerung -> 1.0 (neutraler Default, die Rate bleibt unangetastet)
##  - `KNOWLEDGE_POPULATION_HALF_POINT` Einwohner -> exakt der halbe Bonus
static func population_knowledge_factor(population: int) -> float:
	if population <= 0:
		return 1.0
	# Ein Halbwertspunkt <= 0 wäre eine kaputte Konfiguration: dann gilt sofort
	# der volle Bonus, statt durch null zu teilen.
	if KNOWLEDGE_POPULATION_HALF_POINT <= 0.0:
		return KNOWLEDGE_POPULATION_FACTOR_MAX
	var people: float = float(population)
	var t: float = people / (people + KNOWLEDGE_POPULATION_HALF_POINT)
	return lerpf(1.0, KNOWLEDGE_POPULATION_FACTOR_MAX, t)


## Summe der Kapazitätskosten einer Gebäudeliste (HT-45/#61). Sie kommen über
## `BuildingCosts`, weil ein Skill einen ganzen Gebäudetyp davon befreien kann
## (HT-165) – diese Funktion bleibt trotzdem statisch: `BuildingCosts` holt sich
## den `SkillManager` selbst und liefert ohne ihn die Listenwerte. Knoten,
## die kein `Building` sind oder keine `BuildingData` tragen, zählen als 0.
static func sum_capacity_cost(buildings: Array) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += BuildingCosts.capacity_cost(building.data)
	return total


## Summe der gelieferten Staatskapazität einer Gebäudeliste (HT-46/#62): pro
## Gebäude der zur aktuellen Stufe passende Wert (`BuildingData.get_state_capacity_supply()`
## – aus der Level-Tabelle HT-E19 oder der Alt-Liste `state_capacity_per_level`).
## Gebäude ohne Versorgung (Nicht-Versorgungsbauten) liefern 0.
static func sum_capacity_supply(buildings: Array) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.get_state_capacity_supply()
	return total


## Gelieferte Kapazität eines Versorgungsbaus auf `level` (1-basiert). Leere Liste
## -> 0. Levels über die Listenlänge hinaus nutzen den letzten (höchsten)
## Eintrag, Levels unter 1 den ersten – so bleibt der Wert immer definiert.
static func capacity_for_level(per_level: PackedInt32Array, level: int) -> int:
	if per_level.is_empty():
		return 0
	return per_level[clampi(level - 1, 0, per_level.size() - 1)]


## Passt ein zusätzlicher Verbrauch von `additional_cost` noch in die freie
## Kapazität (`max - used`)? Rein rechnerisch, damit die Bau-Sperre ohne Autoload
## testbar ist (HT-46/#62).
static func can_place(used: int, max_capacity: int, additional_cost: int) -> bool:
	return used + additional_cost <= max_capacity


# --- Reine Helfer: Staatslevel (HT-E15) ----------------------------------

## `level` des Regierungssitzes in einer Gebäudeliste, sonst 0. Regierungssitz =
## Versorgungsbau (`BuildingData.is_supply_building()`, gleiches Kriterium wie bei
## der Staatskapazität). Mehrere -> das höchste Level zählt.
static func town_hall_level(buildings: Array) -> int:
	var best: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null \
				and building.data.is_supply_building():
			best = maxi(best, building.data.level)
	return best


## Gebäudeanzahl je `id` in einer Gebäudeliste. Knoten ohne `Building`/`BuildingData`
## zählen nicht.
static func count_buildings_by_id(buildings: Array) -> Dictionary:
	var counts: Dictionary = {}
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			var id: StringName = building.data.id
			counts[id] = int(counts.get(id, 0)) + 1
	return counts


## Sind alle Bedingungen einer `LevelData` erfüllt? Reine Prüfung gegen die
## übergebenen Werte (kein GameManager-Zugriff), damit sie ohne Autoload testbar ist.
## `threshold_factor` (HT-164, `level_threshold_multiplier`) senkt die drei
## Zahl-Schwellen - 0.9 heißt: alle Schwellen 10 % niedriger. Die geforderten
## **Gebäude** bleiben davon unberührt: ein halbes Rathaus gibt es nicht.
static func level_requirements_met(
	data: LevelData, population: int, money: float, knowledge: float,
	building_counts: Dictionary, threshold_factor: float = 1.0
) -> bool:
	var factor: float = maxf(threshold_factor, 0.0)
	if float(population) < float(data.min_population) * factor:
		return false
	if money < data.min_money * factor:
		return false
	if knowledge < data.min_knowledge * factor:
		return false
	for id in data.required_buildings:
		if int(building_counts.get(id, 0)) < int(data.required_buildings[id]):
			return false
	return true


## Höchstes zusammenhängend erreichbares Level ab `base`: geht `levels`
## (aufsteigend sortiert) durch und steigt Stufe für Stufe auf, solange die
## nächste `LevelData` direkt anschließt (`level == erreicht + 1`) und ihre
## Bedingungen erfüllt sind. Eine Lücke stoppt den Aufstieg.
static func highest_reached_level(
	base: int, levels: Array, population: int, money: float, knowledge: float,
	building_counts: Dictionary, threshold_factor: float = 1.0
) -> int:
	var reached: int = base
	for data in levels:
		if data.level != reached + 1:
			continue
		if level_requirements_met(
			data, population, money, knowledge, building_counts, threshold_factor
		):
			reached = data.level
	return reached


## Die `LevelData` mit `level == level` aus einer Liste, sonst `null`.
static func level_data_for(levels: Array, level: int) -> LevelData:
	for data in levels:
		if data.level == level:
			return data
	return null
