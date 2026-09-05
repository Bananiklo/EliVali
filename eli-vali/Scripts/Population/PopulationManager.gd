extends Node
class_name PopulationRegister
## Fach-Manager der Säule "Bevölkerung" (Autoload-Name "PopulationManager").
##
## Verantwortlich für Wohnraum und Zuzug (HT-E7):
##  - `housing_capacity`: Summe der `population_capacity`-Werte aller platzierten
##    Gebäude, bei jeder Grid-Änderung frisch aus der Gebäudeliste abgeleitet.
##  - Zuzugs-Tick: ein `Timer` lässt `GameManager.population` zeitbasiert und
##    schrittweise Richtung `housing_capacity` wachsen und stoppt exakt dort.
##  - Steuer-Bremse (HT-E8): ein hoher `GameManager.tax_rate` senkt die
##    Zuzugsrate, ein niedriger erhöht sie – über `tax_growth_factor()` in
##    `get_growth_rate_per_minute()`, nicht am Tick selbst.
##  - Arbeitskräfte (HT-E10): `workforce` ist ein fester Anteil (`WORKFORCE_SHARE`)
##    der Bevölkerung und wird bei jeder Bevölkerungsänderung frisch abgeleitet.
##    Die Wirtschaft (EconomyManager) verteilt diese Arbeitskräfte auf die Jobs
##    der Gebäude – dieser Manager kennt die Jobs bewusst nicht.
##  - Zufriedenheit (HT-E9, HT-E14): rechnet `GameManager.happiness` aus einem
##    Sockel plus Gebäudebeiträgen plus Nachbarschafts-Synergien (HT-E14/#65:
##    Wohnen neben Schule/Krankenhaus hebt, neben Fabrik senkt) minus Steuer- und
##    Wohnraummangel-Malus und ist ihr einziger Schreiber. Die Happiness moduliert zusätzlich die Zuzugsrate
##    (`happiness_growth_factor()`), bis hin zur Stagnation bei sehr niedrigen
##    Werten. Damit greift die Kette Gebäude → Happiness → Bevölkerung → Steuern.
##  - Wissens-Modulator (HT-89): der Wissensstand hebt die Zuzugsrate zusätzlich
##    über `knowledge_growth_factor()` – sättigend und nie bremsend. Damit
##    schließt sich die Kette Bevölkerung → Wissen → Bevölkerung.
##  - Offline-Zuzug (HT-93): `apply_offline_growth()` holt den Zuzug für eine
##    Abwesenheit in einem Schritt nach – gleiche Rate, gleicher Helfer, gleicher
##    Stopp an der Kapazität wie beim Tick.
##  - Dieser Manager ist der einzige Schreiber von `GameManager.population`
##    (und `GameManager.happiness`) außerhalb von Debug-Werkzeugen und hält
##    damit die Invariante `population <= housing_capacity`.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager und EconomyLedger/EconomyManager), damit andere Systeme
## sie typisiert über `get_node("/root/PopulationManager") as PopulationRegister`
## ansprechen können, ohne beim Parsen von der Autoload-Reihenfolge abzuhängen.

## Abstand zwischen zwei Zuzugs-Schritten in Sekunden. Kleiner = flüssiger
## steigende Bevölkerung, größer = weniger Timer-Aufrufe. Bewusst als Konstante,
## damit der Wert beim Balancing an einer Stelle liegt.
const GROWTH_TICK_INTERVAL_SECONDS: float = 1.0

## Sekunden pro Minute – die Zuzugsrate ist als Rate "pro Minute" definiert.
const SECONDS_PER_MINUTE: float = 60.0

## Bevölkerungsstände, die einen Vollbild-Moment wert sind (HT-149). Die Abstände
## wachsen bewusst mit: im frühen Spiel ist jede Verdopplung ein Ereignis, später
## wäre sie eine Belästigung. Die Liste ist die **einzige** Stelle, an der über
## diese Meilensteine entschieden wird – wer sie beim Balancing anders setzen
## will, ändert hier Zahlen und sonst nichts.
##
## Aufsteigend sortiert; `highest_threshold()` verlässt sich darauf nicht,
## sondern nimmt schlicht die größte erreichte.
const CELEBRATION_THRESHOLDS: Array[int] = [50, 100, 250, 500, 1000, 2500, 5000, 10000]

## Grund-Zuzug in Einwohnern pro Minute, solange Wohnraum frei ist. Zentraler
## Balancing-Wert und Andockpunkt für die Modifikatoren (Zufriedenheit HT-E9,
## Wissen HT-89) – diese greifen über `get_growth_rate_per_minute()` an, nicht
## am Tick selbst.
const BASE_GROWTH_PER_MINUTE: float = 6.0

## Steuer-Modifikator auf die Zuzugsrate (HT-E8): der Zielkonflikt Geld gegen
## Wachstum. Bei `TAX_GROWTH_REFERENCE_RATE` ist der Faktor exakt 1.0; darüber
## sinkt der Zuzug, darunter steigt er. `TAX_GROWTH_SENSITIVITY` ist die
## Faktor-Änderung pro vollem Steuersatz-Punkt (1.0 = 100 %); der Faktor wird
## auf `[MIN, MAX]` geklemmt. Alle Werte hier gebündelt fürs Balancing.
const TAX_GROWTH_REFERENCE_RATE: float = 0.10
const TAX_GROWTH_SENSITIVITY: float = 3.0
const TAX_GROWTH_FACTOR_MIN: float = 0.1
const TAX_GROWTH_FACTOR_MAX: float = 2.0

# --- Zufriedenheit (HT-E9) ---------------------------------------------------
# Die Happiness wird aus einem festen Sockel plus/minus benannten Modifikatoren
# gerechnet und in `GameManager.happiness` geschrieben (dieser Manager ist ihr
# einziger Schreiber, gleiches Muster wie bei `population`). Alle Zahlen sind
# bewusst Platzhalter und hier gebündelt fürs Balancing.

## Sockel der Happiness-Rechnung in Prozentpunkten. Deckt sich mit
## `GameState.START_HAPPINESS`, damit der Wert vor der ersten Neuberechnung passt.
const BASE_HAPPINESS: float = 70.0

## Steuer-Malus auf die Happiness (HT-E9): bis `TAX_HAPPINESS_REFERENCE_RATE`
## kein Malus, darüber linear `TAX_HAPPINESS_MALUS_PER_RATE` Punkte pro vollem
## Steuersatz-Punkt (1.0 = 100 %). Bei 25 % also 0.15 * 80 = 12 Punkte Abzug.
const TAX_HAPPINESS_REFERENCE_RATE: float = 0.10
const TAX_HAPPINESS_MALUS_PER_RATE: float = 80.0

## Wohnraummangel-Malus (HT-E9): greift ab `HOUSING_SHORTAGE_THRESHOLD`
## Auslastung (Bevölkerung / Kapazität) und rampt linear bis
## `HOUSING_SHORTAGE_MAX_MALUS` Punkte bei voller Auslastung. Da der Zuzug exakt
## an der Kapazität stoppt, erzeugt "voll" bewusst leichten Unzufriedenheits-Druck.
const HOUSING_SHORTAGE_THRESHOLD: float = 0.85
const HOUSING_SHORTAGE_MAX_MALUS: float = 15.0

## Happiness-Modulator auf die Zuzugsrate (HT-E9): bei
## `HAPPINESS_GROWTH_REFERENCE` ist der Faktor 1.0, bei `GameState.MAX_HAPPINESS`
## steigt er auf `HAPPINESS_GROWTH_FACTOR_MAX`. Ab `HAPPINESS_STAGNATION_THRESHOLD`
## abwärts fällt er auf 0 – die Bevölkerung stagniert dann.
const HAPPINESS_GROWTH_REFERENCE: float = 70.0
const HAPPINESS_STAGNATION_THRESHOLD: float = 20.0
const HAPPINESS_GROWTH_FACTOR_MAX: float = 1.5

# --- Wissens-Modulator (HT-89) ----------------------------------------------
# Ein gebildeter Staat ist attraktiv: der angesammelte Wissensstand hebt den
# Zuzug. Bewusst eine sanft sättigende Kurve statt einer Geraden, damit später
# Tausende Wissenspunkte den Zuzug nicht ins Absurde treiben – der Bonus läuft
# gegen eine harte Obergrenze. Wissen bremst nie, der Faktor bleibt >= 1.0.
# Beide Zahlen sind Platzhalter und hier gebündelt fürs Balancing.

## Wissensstand, bei dem die Hälfte des Maximalbonus erreicht ist. Größer =
## später einsetzender Bonus.
const KNOWLEDGE_GROWTH_HALF_POINT: float = 200.0

## Obergrenze des Wissens-Faktors (1.0 = kein Bonus). Wird nur asymptotisch
## angenähert, nie exakt erreicht.
const KNOWLEDGE_GROWTH_FACTOR_MAX: float = 1.5

## Wie weit die Bevölkerung die Wohnkapazität überschreiten darf, wenn
## `overcrowding_growth` (HT-164) gekauft ist: 1.25 = bis 125 % Auslastung.
## Ohne den Skill bleibt die Kapazität eine harte Grenze. Der Deckel gehört
## hierher und nicht in den Skill: der Skill entscheidet, **ob** überbelegt
## werden darf, das Spiel, **wie weit**.
const OVERCROWDING_CAPACITY_LIMIT: float = 1.25

# --- Arbeitskräfte (HT-E10) -----------------------------------------------
# Ein fester Anteil der Bevölkerung zählt als Arbeitskräfte. Bewusst als
# Konstante an einer Stelle fürs Balancing; spätere Modifikatoren (Wissen,
# Staatslevel) können hier andocken, ohne den Rechenweg zu verstreuen.

## Anteil der Bevölkerung, der als Arbeitskraft zur Verfügung steht (0.6 = 60 %).
const WORKFORCE_SHARE: float = 0.6

## Feuert, wenn sich die Wohnkapazität ändert (Bau / Abriss von Wohngebäuden).
signal housing_capacity_changed(value: int)

## Feuert, wenn sich die Arbeitskräfte ändern (Bevölkerungsänderung, HT-E10).
## Wert ist die absolute Zahl der Arbeitskräfte – Andockpunkt für den
## EconomyManager (Job-Deckungsgrad) und das Overlay.
signal workforce_changed(value: int)

## Feuert, wenn sich der Nachbarschafts-Synergie-Beitrag zur Happiness ändert
## (Bau / Abriss, HT-E14/#65). Wert sind Prozentpunkte, positiv wie negativ –
## Andockpunkt fürs Overlay, damit die Positions-Entscheidung sichtbar wird.
signal synergy_happiness_changed(value: float)

## Feuert, wenn sich die effektive Zuzugsrate ändert (Steuersatz, Zufriedenheit).
## Wert ist Einwohner pro Minute – Andockpunkt fürs Overlay, damit die Kette
## Gebäude → Happiness → Zuzug sichtbar wird (HT-E9).
signal growth_rate_per_minute_changed(value: float)

## Gesamte Wohnkapazität aus allen platzierten Gebäuden. Wird nur intern
## geschrieben; Außenstehende lesen den Wert oder hören auf
## `housing_capacity_changed`.
var housing_capacity: int = 0

## Aktuelle Arbeitskräfte: `WORKFORCE_SHARE` der Bevölkerung, abgerundet (HT-E10).
## Wird nur intern geschrieben; Außenstehende lesen den Wert oder hören auf
## `workforce_changed`.
var workforce: int = 0

## Skill-Multiplikator auf die Zuzugsrate (HT-E12, `SkillData.effect_type`
## &"growth_multiplier"). 1.0 = kein Bonus. Einziger Schreiber: `SkillManager`.
var growth_multiplier: float = 1.0

# Der GameState-Singleton (Autoload-Name "GameManager") und das Datengrid
# (Autoload-Name "GridManager"). Über den /root-Pfad geholt, damit der Parser
# nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")

# Der Synergie-Katalog (Autoload-Name "SynergyRegistry", HT-E14). In der
# Autoload-Reihenfolge bewusst vor dem PopulationManager registriert.
@onready var _synergy: SynergyCatalog = get_node("/root/SynergyRegistry")

# Exakter Bevölkerungsstand als Fließkommazahl. `GameManager.population` ist ein
# `int` (Leaderboard-Stat), der Zuzug wächst aber anteilig pro Tick. Die
# Nachkommastelle wird hier gehalten und nur der abgerundete Wert nach außen
# geschrieben, damit die Bevölkerung schrittweise statt sprunghaft steigt.
# Schreibt jemand von außen (Spielstand laden, Debug), zieht
# `_sync_exact_population()` den Wert nach.
var _population_exact: float = 0.0

# Summe der `BuildingData.happiness`-Werte aller platzierten Gebäude (HT-E9).
# Wie `housing_capacity` bei jeder Grid-Änderung frisch abgeleitet, statt sie bei
# jedem Zuzugs-Tick neu über alle Gebäude zu iterieren.
var _building_happiness_sum: float = 0.0

# Summe der Nachbarschafts-Synergien auf die Happiness (HT-E14/#65): Wohnen neben
# Schule/Krankenhaus hebt, Wohnen neben Fabrik senkt. Wie `_building_happiness_sum`
# nur bei Bau/Abriss neu abgeleitet, nicht bei jedem Tick.
var _synergy_happiness_sum: float = 0.0

# Zuletzt gemeldete Zuzugsrate, damit `_broadcast_growth_rate()` nur echte
# Änderungen feuert. Start bewusst negativ (eine Rate ist nie < 0), damit die
# erste Meldung in jedem Fall durchgeht.
var _last_growth_rate: float = -1.0

var _growth_timer: Timer

# Höchste Schwelle aus `CELEBRATION_THRESHOLDS`, die schon gefeiert wurde
# (HT-149). Sie sinkt nie: schrumpft der Staat unter eine Schwelle und wächst
# wieder darüber, ist das kein neuer Meilenstein, sondern eine Erholung.
var _celebrated_threshold: int = 0

# Der SkillManager (Autoload-Name "SkillManager") als **einzige** Quelle der
# aktiven Skill-Modifikatoren (HT-165). Wie im `EconomyLedger` aufgeschoben
# verbunden: er steht in der Autoload-Reihenfolge hinter diesem Manager.
var _skills: SkillLedger = null


func _ready() -> void:
	_population_exact = float(_game_state.population)
	# Ein geladener Staat mit 5.000 Einwohnern hat seine Schwellen längst
	# hinter sich – sie beim Start nachzufeiern wäre acht Mal Leuchten für
	# nichts.
	_celebrated_threshold = highest_threshold(_game_state.population)

	# Bei jeder Belegung / Freigabe Wohnkapazität und Gebäude-Happiness neu
	# aus dem Grid ableiten. Ein Gebäude-Upgrade (HT-E16) skaliert die
	# Wohnkapazität mit, ohne die Belegung zu ändern.
	_grid.cell_changed.connect(_on_cell_changed)
	_grid.building_changed.connect(_on_building_changed)
	_recompute_housing_capacity()
	_recompute_building_happiness()
	_recompute_synergy_happiness()

	# Die Zufriedenheit hängt an Gebäuden, Steuersatz und Auslastung; der Zuzug
	# wiederum an der Zufriedenheit (HT-E9).
	_game_state.happiness_changed.connect(_on_happiness_changed)
	_game_state.tax_rate_changed.connect(_on_tax_rate_changed)
	_game_state.population_changed.connect(_on_population_changed)
	# Und der Wissensstand moduliert den Zuzug zusätzlich (HT-89).
	_game_state.knowledge_changed.connect(_on_knowledge_changed)
	_recompute_happiness()

	# Arbeitskräfte hängen allein an der Bevölkerung (HT-E10).
	_recompute_workforce()

	_growth_timer = Timer.new()
	_growth_timer.name = "GrowthTick"
	_growth_timer.wait_time = GROWTH_TICK_INTERVAL_SECONDS
	_growth_timer.autostart = true
	add_child(_growth_timer)
	_growth_timer.timeout.connect(_on_growth_tick)

	# Aufgeschoben, weil die Effekt-Quellen erst nach diesem Autoload entstehen.
	_connect_effect_sources.call_deferred()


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
	_refresh_from_buildings()
	_broadcast_growth_rate()


## Ein Skill ist wirksam geworden. Wohnraum-Bonus, Steuertoleranz und
## Reichweiten-Bonus hängen alle an den Gebäuden – daher die volle Neuableitung.
func _on_effect_changed(_effect_type: StringName) -> void:
	_refresh_from_buildings()
	_broadcast_growth_rate()


## Summe eines Modifikators über alle Quellen (Skills, Großprojekte), oder 0.0
## außerhalb einer laufenden Szene.
func _effect(effect_type: StringName, target: StringName = &"") -> float:
	return StateEffects.total(effect_type, target)


## Obergrenze, bis zu der die Bevölkerung wachsen darf: die Wohnkapazität, und
## mit `overcrowding_growth` (HT-164) ein Stück darüber hinaus.
func growth_limit() -> float:
	if not StateEffects.has(SkillEffects.OVERCROWDING_GROWTH):
		return float(housing_capacity)
	return float(housing_capacity) * OVERCROWDING_CAPACITY_LIMIT


# --- Zuzugsrate --------------------------------------------------------------

## Aktuelle Zuzugsrate in Einwohnern pro Minute: Grundrate mal Steuer-Faktor
## (HT-E8) mal Zufriedenheits-Faktor (HT-E9) mal Wissens-Faktor (HT-89).
## Modifikatoren greifen hier an, nicht am Tick selbst. Der Tick liest den Wert
## bei jedem Schritt frisch, daher wirken Steuersatz-, Zufriedenheits- und
## Wissens-Änderungen sofort.
func get_growth_rate_per_minute() -> float:
	return (
		BASE_GROWTH_PER_MINUTE
		* tax_growth_factor(_game_state.tax_rate)
		* happiness_growth_factor(
			_game_state.happiness, _effect(SkillEffects.GROWTH_HAPPINESS_TOLERANCE)
		)
		* knowledge_growth_factor(_game_state.knowledge)
		* growth_multiplier
	)


# --- Skill-Effekte (HT-E12) ---------------------------------------------------

## Setzt `growth_multiplier` (Gesamtsumme aus gekauften Skills, 1.0 = kein
## Bonus) und meldet die Zuzugsrate sofort neu, damit der Effekt messbar wirkt.
func set_growth_multiplier(value: float) -> void:
	if is_equal_approx(value, growth_multiplier):
		return
	growth_multiplier = value
	_broadcast_growth_rate()


func _on_happiness_changed(_value: float) -> void:
	# Die Rate selbst liest der Tick frisch; hier nur das Overlay nachziehen.
	_broadcast_growth_rate()


## Wissen hebt den Zuzug (HT-89). Der Wissens-Tick ändert den Stand jede Sekunde,
## deshalb meldet `_broadcast_growth_rate()` nur echte Änderungen weiter.
func _on_knowledge_changed(_value: float) -> void:
	_broadcast_growth_rate()


func _on_tax_rate_changed(_value: float) -> void:
	# Steuersatz senkt die Zufriedenheit (Malus) und bremst zusätzlich direkt
	# den Zuzug (HT-E8) – beide Wege hier anstoßen.
	_recompute_happiness()
	_broadcast_growth_rate()


func _on_population_changed(_value: int) -> void:
	# Hat jemand von außen geschrieben (Spielstand laden, Debug-Werkzeug), muss
	# der exakte Stand mitziehen – sonst rechnet der Zuzugs-Tick vom alten Wert
	# weiter und macht den geladenen Stand beim nächsten Schritt wieder kaputt.
	_sync_exact_population()
	# Auslastung (Bevölkerung / Kapazität) verändert den Wohnraummangel-Malus.
	_recompute_happiness()
	# Und die Bevölkerung ist die Basis der Arbeitskräfte (HT-E10).
	_recompute_workforce()


## Zieht `_population_exact` an einen von außen gesetzten Bevölkerungsstand nach.
## Eigene Schreibvorgänge (`_write_population()`) setzen immer genau
## `floori(_population_exact)` – weicht der Stand davon ab, kam er von außen.
## Die Nachkommastelle geht dabei bewusst verloren, sie ist nicht Teil des
## Spielstands.
func _sync_exact_population() -> void:
	if _game_state.population != floori(_population_exact):
		_population_exact = float(_game_state.population)
		# Ein von außen gesetzter Stand bringt seine Schwellen mit, statt sie zu
		# erreichen (HT-149): den Spielstand zu laden ist kein Meilenstein.
		# Bewusst eine Zuweisung und kein `maxi()` – der Wert darf auch **sinken**.
		# Sonst hätte ein neues Spiel nach einem großen Staat keine Meilensteine
		# mehr, weil die hohe Schwelle aus der vorigen Runde stehen bliebe.
		_celebrated_threshold = highest_threshold(_game_state.population)


## Meldet die aktuelle effektive Zuzugsrate ans Overlay (HT-E9). Nur echte
## Änderungen gehen raus (Muster wie `housing_capacity_changed`): seit dem
## Wissens-Modulator (HT-89) hängt die Rate am sekündlich steigenden Wissen und
## würde sonst bei jedem Wissens-Tick feuern, auch wenn der Bonus längst
## gesättigt ist.
func _broadcast_growth_rate() -> void:
	var rate: float = get_growth_rate_per_minute()
	if is_equal_approx(rate, _last_growth_rate):
		return
	_last_growth_rate = rate
	growth_rate_per_minute_changed.emit(rate)


# --- Wohnkapazität ---------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	_refresh_from_buildings()


## Ein Gebäude-Upgrade (HT-E16) skaliert `population_capacity` – dieselbe
## Neuableitung wie bei Bau / Abriss.
func _on_building_changed(_cell: Vector2i) -> void:
	_refresh_from_buildings()


## Leitet Wohnkapazität, Gebäude-Happiness und Nachbarschafts-Synergien frisch
## aus dem Grid ab und rechnet die Zufriedenheit neu.
func _refresh_from_buildings() -> void:
	_recompute_housing_capacity()
	_recompute_building_happiness()
	_recompute_synergy_happiness()
	_recompute_happiness()


## Leitet `housing_capacity` frisch aus allen belegten Zellen ab. Neuberechnung
## statt Delta-Buchhaltung, damit der Wert nie von der Gebäudeliste abdriftet
## (gleiches Muster wie `EconomyLedger._recompute_income`).
func _recompute_housing_capacity() -> void:
	var total: int = sum_population_capacity(
		_grid.get_active_buildings(), int(_effect(SkillEffects.HOUSING_BONUS_PER_HOUSE))
	)
	if total != housing_capacity:
		housing_capacity = total
		housing_capacity_changed.emit(housing_capacity)

	# Invariante halten: nach einem Abriss darf die Bevölkerung die neue,
	# kleinere Kapazität nicht überschreiten.
	_clamp_population_to_capacity()


# --- Arbeitskräfte (HT-E10) ----------------------------------------------

## Leitet `workforce` frisch aus der Bevölkerung ab und meldet echte Änderungen.
func _recompute_workforce() -> void:
	var next: int = workforce_from_population(_game_state.population, WORKFORCE_SHARE)
	if next != workforce:
		workforce = next
		workforce_changed.emit(workforce)


# --- Zufriedenheit (HT-E9) -------------------------------------------------

## Leitet die Gebäude-Happiness frisch aus allen belegten Zellen ab (Muster wie
## `_recompute_housing_capacity`). Getrennt gehalten, damit der Zuzugs-Tick nicht
## bei jedem Schritt über alle Gebäude iterieren muss.
func _recompute_building_happiness() -> void:
	_building_happiness_sum = sum_building_happiness(_grid.get_active_buildings())


## Leitet den Synergie-Beitrag zur Happiness frisch aus der Nachbarschaft aller
## belegten Zellen ab (HT-E14/#65). Die Regeln liegen als Daten in
## `Data/Synergies/`, die Nachbarschafts-Iteration im `SynergyCatalog`. Nur bei
## Bau/Abriss aufgerufen (`_on_cell_changed`), nicht bei jedem Zuzugs-Tick, und
## meldet echte Änderungen fürs Overlay.
## Aktueller Nachbarschafts-Synergie-Beitrag zur Happiness (Prozentpunkte, mit
## Vorzeichen). Andockpunkt fürs Overlay, das den Startwert einmalig abgreift.
func get_synergy_happiness_sum() -> float:
	return _synergy_happiness_sum


func _recompute_synergy_happiness() -> void:
	var pairs: Array = SynergyCatalog.collect_adjacent_type_pairs(
		_grid, StateEffects.range_bonus_by_building()
	)
	var next: float = _synergy.sum_effect_for_pairs(pairs, &"happiness")
	if is_equal_approx(next, _synergy_happiness_sum):
		return
	_synergy_happiness_sum = next
	synergy_happiness_changed.emit(_synergy_happiness_sum)


## Schreibt die aus Sockel und Modifikatoren berechnete Happiness nach
## `GameManager`. Der Setter dort klemmt auf 0–100 und feuert `happiness_changed`
## nur bei echter Änderung.
func _recompute_happiness() -> void:
	_game_state.happiness = compute_happiness(
		BASE_HAPPINESS,
		_building_happiness_sum,
		_synergy_happiness_sum,
		tax_happiness_malus(_game_state.tax_rate, _effect(SkillEffects.TAX_TOLERANCE_BONUS)),
		housing_shortage_malus(_game_state.population, housing_capacity)
	)


# --- Zuzug ----------------------------------------------------------------

func _on_growth_tick() -> void:
	_population_exact = grow_toward(
		_population_exact,
		growth_limit(),
		get_growth_rate_per_minute(),
		GROWTH_TICK_INTERVAL_SECONDS,
		float(housing_capacity),
		_effect(SkillEffects.OVERCROWDING_GROWTH)
	)
	_write_population()


## Holt den Zuzug für eine Offline-Zeit in einem Schritt nach (HT-93) und gibt
## die tatsächlich dazugekommenen Einwohner zurück. Nutzt dieselbe Rate und
## denselben Helfer wie der Tick, nur mit `seconds` statt einem Tick-Intervall
## und um `efficiency` abgeschwächt – dadurch gelten automatisch alle
## Modulatoren (Steuer, Zufriedenheit, Wissen) und der Stopp an der
## Wohnkapazität. Der Aufrufer (SaveManager) bleibt so von der Rechnung frei;
## dieser Manager bleibt der einzige Schreiber von `GameManager.population`.
func apply_offline_growth(seconds: float, efficiency: float) -> int:
	if seconds <= 0.0 or efficiency <= 0.0:
		return 0

	var before: int = _game_state.population
	_population_exact = grow_toward(
		_population_exact,
		growth_limit(),
		get_growth_rate_per_minute() * efficiency,
		seconds,
		float(housing_capacity),
		_effect(SkillEffects.OVERCROWDING_GROWTH)
	)
	_write_population()
	return _game_state.population - before


func _clamp_population_to_capacity() -> void:
	var limit: float = growth_limit()
	if _population_exact > limit:
		_population_exact = limit
		_write_population()


## Schreibt den abgerundeten Bevölkerungsstand nach `GameManager`. Der Setter
## dort feuert `population_changed` nur bei echter Änderung.
func _write_population() -> void:
	_game_state.population = floori(_population_exact)
	_check_population_milestone()


## Feiert eine neu erreichte Bevölkerungsschwelle (HT-149).
##
## Bewusst nur hier und nicht in `_on_population_changed`: gefeiert wird
## **gewachsene** Bevölkerung. Ein geladener Spielstand oder ein Debug-Werkzeug
## schreibt den Stand von außen, und dafür gibt es keinen Applaus – diesen Fall
## fängt `_sync_exact_population()` ab.
##
## Ein Offline-Zuzug (HT-93), der mehrere Schwellen auf einmal überspringt,
## erzeugt genau einen Moment: den für die höchste erreichte.
func _check_population_milestone() -> void:
	var reached: int = highest_threshold(_game_state.population)
	if reached <= _celebrated_threshold:
		return
	_celebrated_threshold = reached

	var celebration := get_node_or_null("/root/Celebration") as CelebrationLayer
	if celebration == null:
		return
	celebration.celebrate(CelebrationLayer.KIND_POPULATION)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Summe der `population_capacity`-Werte einer Gebäudeliste. Knoten, die kein
## `Building` sind oder keine `BuildingData` tragen, zählen als 0.
## `bonus_per_building` (HT-164, `housing_bonus_per_house`) legt auf jedes
## Wohngebäude - jedes mit `population_capacity > 0` - noch Wohnraum drauf.
## Gebäude ohne Wohnraum bleiben außen vor: der Skill baut Dachgeschosse aus,
## keine Büros um.
static func sum_population_capacity(buildings: Array, bonus_per_building: int = 0) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building == null or building.data == null:
			continue
		var capacity: int = building.data.get_population_capacity()
		if capacity <= 0:
			continue
		total += capacity + maxi(bonus_per_building, 0)
	return total


## Arbeitskräfte aus einer Bevölkerung: `share` (0..1) davon, abgerundet (HT-E10).
## Negative Bevölkerung ist über den GameManager-Setter ausgeschlossen; ein
## Anteil <= 0 liefert 0.
static func workforce_from_population(population: int, share: float) -> int:
	return maxi(0, floori(float(population) * share))


## Die höchste bereits erreichte Meilenstein-Schwelle (HT-149), oder 0, solange
## noch keine erreicht ist. Rein und seiteneffektfrei – die Schwellen-Logik ist
## damit ohne Szenenbaum prüfbar (`FeedbackTest`).
static func highest_threshold(population: int) -> int:
	var best: int = 0
	for threshold in CELEBRATION_THRESHOLDS:
		if population >= threshold and threshold > best:
			best = threshold
	return best


## Nächster exakter Bevölkerungsstand nach einem Tick: wächst mit
## `rate_per_minute` anteilig zum Intervall Richtung `capacity` und stoppt exakt
## dort. Ist die Kapazität schon erreicht (oder wegen Abriss unterschritten),
## bleibt der Wert unverändert – Schrumpfen übernimmt der Kapazitäts-Clamp.
##
## `comfortable` ist die Wohnkapazität, `capacity` die Obergrenze samt erlaubter
## Überbelegung (HT-164). Oberhalb von `comfortable` läuft der Zuzug nur noch mit
## `overflow_share` der Rate weiter - Zuzug auch bei voller Auslastung, aber
## langsamer. Ohne den Skill sind beide Grenzen gleich und `overflow_share` ist
## 0; dann verhält sich die Funktion wie vorher.
static func grow_toward(
	current: float,
	capacity: float,
	rate_per_minute: float,
	interval_seconds: float,
	comfortable: float = -1.0,
	overflow_share: float = 0.0
) -> float:
	if current >= capacity:
		return current

	var limit: float = comfortable if comfortable >= 0.0 else capacity
	var rate: float = rate_per_minute
	if current >= limit:
		rate *= clampf(overflow_share, 0.0, 1.0)
		if rate <= 0.0:
			return current

	var step: float = rate * (interval_seconds / SECONDS_PER_MINUTE)
	# Nie in einem Schritt über die bequeme Grenze hinaus: sonst spränge ein Tick
	# mit voller Rate an der Bremse vorbei.
	if current < limit:
		return minf(current + step, minf(limit, capacity))
	return minf(current + step, capacity)


## Multiplikator auf die Grund-Zuzugsrate abhängig vom Steuersatz (HT-E8):
## linear um `TAX_GROWTH_REFERENCE_RATE` herum, geklemmt auf
## `[TAX_GROWTH_FACTOR_MIN, TAX_GROWTH_FACTOR_MAX]`. > 1.0 bei niedriger Steuer,
## < 1.0 bei hoher – bei 25 % wächst die Bevölkerung spürbar langsamer als bei 5 %.
static func tax_growth_factor(tax_rate: float) -> float:
	var raw: float = 1.0 - TAX_GROWTH_SENSITIVITY * (tax_rate - TAX_GROWTH_REFERENCE_RATE)
	return clampf(raw, TAX_GROWTH_FACTOR_MIN, TAX_GROWTH_FACTOR_MAX)


# --- Reine Helfer: Zufriedenheit (HT-E9) ------------------------------------

## Summe der `BuildingData.happiness`-Werte einer Gebäudeliste – positive wie
## negative Beiträge (z. B. Fabrik). Knoten ohne `Building`/`BuildingData`
## zählen als 0. Muster wie `sum_population_capacity`.
static func sum_building_happiness(buildings: Array) -> float:
	var total: float = 0.0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.get_happiness()
	return total


## Happiness-Abzug durch den Steuersatz (HT-E9): 0 bis
## `TAX_HAPPINESS_REFERENCE_RATE`, darüber linear mit
## `TAX_HAPPINESS_MALUS_PER_RATE`. Nie negativ – niedrige Steuern geben keinen
## Happiness-Bonus, sie beschleunigen nur den Zuzug (`tax_growth_factor`).
## `tolerance` (HT-164, `tax_tolerance_bonus`) verschiebt die freie Spanne nach
## oben: mit +0.10 bleibt ein Steuersatz bis 20 % ohne Abzug.
static func tax_happiness_malus(tax_rate: float, tolerance: float = 0.0) -> float:
	var free_rate: float = TAX_HAPPINESS_REFERENCE_RATE + maxf(tolerance, 0.0)
	return maxf(0.0, tax_rate - free_rate) * TAX_HAPPINESS_MALUS_PER_RATE


## Happiness-Abzug durch Wohnraummangel (HT-E9): 0 unterhalb von
## `HOUSING_SHORTAGE_THRESHOLD` Auslastung, dann linear bis
## `HOUSING_SHORTAGE_MAX_MALUS` bei voller Auslastung. Ohne Wohnraum
## (`capacity <= 0`) gibt es niemanden, der unter Enge leidet -> 0.
static func housing_shortage_malus(population: int, capacity: int) -> float:
	if capacity <= 0:
		return 0.0
	var occupancy: float = float(population) / float(capacity)
	var span: float = 1.0 - HOUSING_SHORTAGE_THRESHOLD
	var ramp: float = clampf((occupancy - HOUSING_SHORTAGE_THRESHOLD) / span, 0.0, 1.0)
	return ramp * HOUSING_SHORTAGE_MAX_MALUS


## Setzt die Happiness aus Sockel und Modifikatoren zusammen und klemmt sie auf
## `[GameState.MIN_HAPPINESS, GameState.MAX_HAPPINESS]`. Rein rechnerisch, damit
## das Zusammenspiel ohne Autoload testbar ist. `synergy_sum` ist der
## Nachbarschafts-Beitrag (HT-E14/#65) – positiv wie negativ, wie `building_sum`.
static func compute_happiness(
	base: float, building_sum: float, synergy_sum: float, tax_malus: float, shortage_malus: float
) -> float:
	var raw: float = base + building_sum + synergy_sum - tax_malus - shortage_malus
	return clampf(raw, GameState.MIN_HAPPINESS, GameState.MAX_HAPPINESS)


## Multiplikator auf die Zuzugsrate abhängig von der Zufriedenheit (HT-E9),
## stückweise linear:
##  - <= `HAPPINESS_STAGNATION_THRESHOLD` -> 0.0 (die Bevölkerung stagniert)
##  - dort bis `HAPPINESS_GROWTH_REFERENCE` -> Rampe 0.0 .. 1.0
##  - darüber bis `GameState.MAX_HAPPINESS` -> Rampe 1.0 .. `HAPPINESS_GROWTH_FACTOR_MAX`
## `tolerance` (HT-164, `growth_happiness_tolerance`) rechnet den Zuzug so, als
## wäre die Bevölkerung um so viele Punkte zufriedener - die erste
## Unzufriedenheitsstufe wird also übersprungen. Die Zufriedenheit selbst ändert
## sich dadurch nicht, nur ihre Wirkung auf den Zuzug.
static func happiness_growth_factor(happiness: float, tolerance: float = 0.0) -> float:
	happiness = minf(happiness + maxf(tolerance, 0.0), GameState.MAX_HAPPINESS)
	if happiness <= HAPPINESS_STAGNATION_THRESHOLD:
		return 0.0
	if happiness < HAPPINESS_GROWTH_REFERENCE:
		var low_span: float = HAPPINESS_GROWTH_REFERENCE - HAPPINESS_STAGNATION_THRESHOLD
		return (happiness - HAPPINESS_STAGNATION_THRESHOLD) / low_span
	var high_span: float = GameState.MAX_HAPPINESS - HAPPINESS_GROWTH_REFERENCE
	var t: float = clampf((happiness - HAPPINESS_GROWTH_REFERENCE) / high_span, 0.0, 1.0)
	return lerpf(1.0, HAPPINESS_GROWTH_FACTOR_MAX, t)


# --- Reiner Helfer: Wissens-Modulator (HT-89) --------------------------------

## Multiplikator auf die Zuzugsrate abhängig vom Wissensstand (HT-89): ein
## gebildeter Staat zieht Zuzug an. Sanft sättigende Kurve über den Anteil
## `knowledge / (knowledge + KNOWLEDGE_GROWTH_HALF_POINT)`, der von 0 nach 1
## läuft; der Faktor geht damit von 1.0 gegen `KNOWLEDGE_GROWTH_FACTOR_MAX` und
## überschreitet ihn nie.
##  - kein oder negatives Wissen -> 1.0 (Wissen bremst nie)
##  - `KNOWLEDGE_GROWTH_HALF_POINT` Wissen -> exakt der halbe Bonus
static func knowledge_growth_factor(knowledge: float) -> float:
	if knowledge <= 0.0:
		return 1.0
	# Ein Halbwertspunkt <= 0 wäre eine kaputte Konfiguration: dann gilt sofort
	# der volle Bonus, statt durch null zu teilen.
	if KNOWLEDGE_GROWTH_HALF_POINT <= 0.0:
		return KNOWLEDGE_GROWTH_FACTOR_MAX
	var t: float = knowledge / (knowledge + KNOWLEDGE_GROWTH_HALF_POINT)
	return lerpf(1.0, KNOWLEDGE_GROWTH_FACTOR_MAX, t)
