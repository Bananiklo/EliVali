extends Node
class_name EconomyLedger
## Fach-Manager der Säule "Wirtschaft" (Autoload-Name "EconomyManager").
##
## Verantwortlich für den Geld-Kreislauf (HT-E6):
##  - Kauf-/Erstattungs-API (`can_afford`, `spend`, `earn`) – der einzige
##    Schreiber von `GameManager.money` außerhalb von Debug-Werkzeugen.
##  - `income_per_minute`: Summe der `income`-Werte aller platzierten Gebäude,
##    bei jeder Grid-Änderung frisch aus der Gebäudeliste abgeleitet. Ab HT-E10
##    zusätzlich um den Job-Deckungsgrad skaliert (unterbesetzt = weniger).
##  - Arbeitskräfte & Produktivität (HT-E10): `jobs_total` ist die Summe der
##    `BuildingData.jobs`, `job_coverage` der Anteil davon, den die
##    `PopulationManager.workforce` deckt (0..1). Der Deckungsgrad skaliert das
##    Einkommen jedes Gebäudes mit Jobs über `productivity_factor()`. Damit
##    schließt sich der Loop: mehr Betriebe → mehr Jobs → mehr Bevölkerung nötig.
##  - Synergie-Produktivität (HT-91): `synergy_productivity_sum` ist die Summe
##    aller Nachbarschafts-Regeln mit `effect = &"productivity"` in Prozentpunkten
##    (Daten in `Data/Synergies/`, Iteration im `SynergyCatalog`). Über
##    `synergy_income_factor()` skaliert sie das Gebäude-Einkommen – die
##    Anordnung des Staates zahlt damit direkt aufs Konto ein.
##  - `tax_income_per_minute` (HT-E8): Steuereinnahmen `population × tax_rate`,
##    ein eigener Posten neben dem Gebäude-Einkommen. Wird bei jeder Änderung
##    der Bevölkerung oder des Steuersatzes frisch berechnet.
##  - Steuersatz-Bedienung (HT-E8): `step_tax_rate()` schaltet `GameManager.tax_rate`
##    über die konfigurierbaren `GameState.TAX_RATE_STEPS`.
##  - Einnahmen-Tick: ein `Timer` schreibt die Gesamt-Minutenrate (Gebäude +
##    Steuern) anteilig auf `money`, zeitbasiert und damit unabhängig von der
##    Framerate.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager), damit andere Systeme sie typisiert über
## `get_node("/root/EconomyManager") as EconomyLedger` ansprechen können, ohne
## beim Parsen von der Autoload-Reihenfolge abzuhängen.

## Abstand zwischen zwei Einnahmen-Gutschriften in Sekunden. Kleiner = flüssiger
## steigendes Geld, größer = weniger Timer-Aufrufe. Bewusst als Konstante, damit
## der Wert beim Balancing an einer Stelle liegt.
const TICK_INTERVAL_SECONDS: float = 1.0

## Sekunden pro Minute – `BuildingData.income` ist als Rate "pro Minute" definiert.
const SECONDS_PER_MINUTE: float = 60.0

# --- Produktivität (HT-E10) -------------------------------------------------
# Der Job-Deckungsgrad (0..1) skaliert das Einkommen eines Gebäudes mit Jobs
# über eine konfigurierbare Kurve. Alle Werte hier gebündelt fürs Balancing.

## Produktivität eines komplett unbesetzten Betriebs (Deckungsgrad 0). Sockel > 0,
## damit ein Betrieb nicht völlig einbricht, aber deutlich unter Vollbesetzung liegt.
const UNSTAFFED_PRODUCTIVITY: float = 0.15

## Exponent der Deckungsgrad-Kurve. 1.0 = linear; > 1.0 lässt Unterbesetzung
## härter durchschlagen, < 1.0 milder.
const PRODUCTIVITY_EXPONENT: float = 1.0

# --- Steuereinnahmen (HT-E8, neu gefasst in HT-188) -------------------------
# Vorher waren die Steuern `Einwohner × Steuersatz` – bei 10 % also 0,1 Geld je
# Einwohner und Minute. Neben einem Büro, das 24 pro Minute abwirft, war das
# keine zweite Einnahmequelle, sondern ein Rundungsfehler: die Bevölkerung, laut
# Game-DNA **der** Motor der Wirtschaft, verdiente praktisch nichts.
#
# Das Modell dahinter ist jetzt ausgesprochen: ein Einwohner **mit Arbeit**
# erwirtschaftet `CITIZEN_OUTPUT` pro Minute, und der Steuersatz ist der Anteil,
# den sich der Staat davon nimmt. Damit hängt die Steuerkraft an zwei Dingen,
# die der Spieler baut – Wohnraum **und** Arbeitsplätze – statt nur an einem.

## Wirtschaftsleistung eines beschäftigten Einwohners pro Minute. Bei den
## voreingestellten 10 % Steuer bleiben davon 3 pro Einwohner und Minute im
## Staatshaushalt. Zentraler Balancing-Wert der frühen Minuten (HT-188).
const CITIZEN_OUTPUT: float = 30.0

# --- Synergie-Produktivität (HT-91) -----------------------------------------
# Die Nachbarschaft entscheidet mit, wie produktiv ein Staat ist: Regeln aus
# `Data/Synergies/` mit `effect = &"productivity"` liefern je benachbartem Paar
# einen Wert in **Prozentpunkten** aufs Gebäude-Einkommen (Muster wie die
# Happiness-Synergien im PopulationManager, dort sind es Happiness-Punkte).
# Genau die "Synergien statt kurzer Wege"-Philosophie: die Anordnung zählt.

## Prozentpunkte pro Faktor-Punkt: 100 Punkte Synergie = Faktor +1.0.
const SYNERGY_PERCENT_PER_FACTOR: float = 100.0

## Grenzen des Synergie-Faktors aufs Gebäude-Einkommen (1.0 = keine Synergie).
## Der Mindestwert verhindert, dass eine extrem schlecht gebaute Stadt das
## Einkommen auf null (oder ins Negative) zieht.
const SYNERGY_INCOME_FACTOR_MIN: float = 0.25
const SYNERGY_INCOME_FACTOR_MAX: float = 3.0

## Feuert, wenn sich die Einkommensrate ändert (Bau / Abriss). Wert ist Geld pro
## Minute.
signal income_per_minute_changed(value: float)

## Feuert, wenn sich die Steuereinnahmen ändern (Bevölkerung oder Steuersatz).
## Wert ist Geld pro Minute (HT-E8).
signal tax_income_per_minute_changed(value: float)

## Feuert, wenn sich der Gesamt-Jobbedarf ändert (Bau / Abriss, HT-E10).
signal jobs_total_changed(value: int)

## Feuert, wenn sich der Job-Deckungsgrad ändert (Jobs oder Arbeitskräfte).
## Wert ist der Anteil der gedeckten Jobs, 0.0–1.0 (HT-E10).
signal job_coverage_changed(value: float)

## Feuert, wenn sich der Nachbarschafts-Synergie-Beitrag zur Produktivität ändert
## (Bau / Abriss / Upgrade, HT-91). Wert sind Prozentpunkte, positiv wie negativ –
## Andockpunkt fürs Overlay, damit die Positions-Entscheidung sichtbar wird
## (Muster wie `PopulationRegister.synergy_happiness_changed`).
signal synergy_productivity_changed(value: float)

## Aktuelle Einkommensrate (Geld pro Minute) aus allen platzierten Gebäuden.
## Wird nur intern geschrieben; Außenstehende lesen den Wert oder hören auf
## `income_per_minute_changed`.
var income_per_minute: float = 0.0

## Aktuelle Steuereinnahmen (Geld pro Minute) aus `population × tax_rate`.
## Eigener Posten neben `income_per_minute`; nur intern geschrieben.
var tax_income_per_minute: float = 0.0

## Gesamter Jobbedarf aller platzierten Gebäude (HT-E10). Nur intern geschrieben.
var jobs_total: int = 0

## Anteil der gedeckten Jobs, 0.0–1.0 (HT-E10). Ohne Jobs voll gedeckt (1.0).
## Nur intern geschrieben; skaliert das Gebäude-Einkommen.
var job_coverage: float = 1.0

## Skill-Multiplikator aufs Gebäude-Einkommen (HT-E12, `SkillData.effect_type`
## &"income_multiplier"). 1.0 = kein Bonus. Einziger Schreiber: `SkillManager`.
var income_multiplier: float = 1.0

## Wie viele gleichartige Nachbarn ein Gebäude braucht, damit der
## Verbund-Bonus (HT-164, `cluster_income_bonus`) für es gilt. Zwei Nachbarn
## heißt: drei Gebäude desselben Typs stehen zusammen. Bewusst eine Konstante –
## der Skill bestimmt die Höhe des Bonus, nicht die Regel dahinter.
const CLUSTER_MIN_NEIGHBOURS: int = 2

## Summe der Nachbarschafts-Synergien auf die Produktivität in Prozentpunkten
## (HT-91), mit Vorzeichen. Wie `jobs_total` nur bei Bau / Abriss / Upgrade frisch
## abgeleitet, nicht bei jedem Einnahmen-Tick. Nur intern geschrieben;
## Außenstehende lesen den Wert oder hören auf `synergy_productivity_changed`.
var synergy_productivity_sum: float = 0.0

# Der GameState-Singleton (Autoload-Name "GameManager") und das Datengrid
# (Autoload-Name "GridManager"). Über den /root-Pfad geholt, damit der Parser
# nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")
@onready var _grid: GridState = get_node("/root/GridManager")

# Der PopulationManager (Autoload-Name "PopulationManager") als Quelle der
# Arbeitskräfte (HT-E10). Er ist in der Autoload-Reihenfolge bewusst vor dem
# EconomyManager registriert (Bevölkerung ist im Core-Loop upstream).
@onready var _population: PopulationRegister = get_node("/root/PopulationManager")

# Der Synergie-Katalog (Autoload-Name "SynergyRegistry", HT-E14) als Quelle der
# Produktivitäts-Regeln (HT-91). Gleiches Muster wie im `PopulationManager`.
@onready var _synergy: SynergyCatalog = get_node("/root/SynergyRegistry")

# Der SkillManager (Autoload-Name "SkillManager") als **einzige** Quelle der
# aktiven Skill-Modifikatoren (HT-165). Bewusst kein `@onready`: er steht in der
# Autoload-Reihenfolge hinter diesem Manager und existiert beim `_ready()` noch
# nicht. Bis er verbunden ist, rechnet dieser Manager ohne Boni – das ist genau
# der Zustand eines frischen Spielstands.
var _skills: SkillLedger = null

var _tick_timer: Timer


func _ready() -> void:
	# Bei jeder Belegung / Freigabe Jobbedarf, Deckungsgrad und daraus die
	# Einkommensrate neu aus dem Grid ableiten (HT-E10). Ein Gebäude-Upgrade
	# (HT-E16) ändert dieselben Summen, ohne die Belegung zu ändern.
	_grid.cell_changed.connect(_on_cell_changed)
	_grid.building_changed.connect(_on_building_changed)

	# Der Job-Deckungsgrad hängt zusätzlich an den Arbeitskräften (HT-E10).
	_population.workforce_changed.connect(_on_workforce_changed)
	_refresh_from_buildings()

	# Steuereinnahmen hängen an Bevölkerung und Steuersatz (HT-E8).
	_game_state.population_changed.connect(_on_population_changed)
	_game_state.tax_rate_changed.connect(_on_tax_rate_changed)
	_recompute_tax_income()

	_tick_timer = Timer.new()
	_tick_timer.name = "IncomeTick"
	_tick_timer.wait_time = TICK_INTERVAL_SECONDS
	_tick_timer.autostart = true
	add_child(_tick_timer)
	_tick_timer.timeout.connect(_on_income_tick)

	# Einkommen skaliert ab HT-164 auch mit dem Staatslevel.
	_game_state.state_level_changed.connect(_on_state_level_changed)

	# Aufgeschoben, weil die Effekt-Quellen erst nach diesem Autoload entstehen.
	_connect_effect_sources.call_deferred()


# --- Modifikatoren (HT-165 / HT-132) ----------------------------------------
# Gefragt wird nie eine einzelne Quelle, sondern `StateEffects`: es legt Skills
# und Großprojekte zusammen. Verbunden werden dagegen alle Quellen einzeln – nur
# sie wissen, wann sich bei ihnen etwas geändert hat.

## Verbindet sich mit allen Effekt-Quellen und rechnet einmal mit ihren Effekten
## nach. Fehlt eine (Unit-Tests ohne Szene), bleibt alles beim Listenwert.
func _connect_effect_sources() -> void:
	_skills = get_node_or_null("/root/SkillManager") as SkillLedger
	if _skills != null:
		_skills.effect_changed.connect(_on_effect_changed)
	var wonders := get_node_or_null("/root/WonderManager") as WonderLedger
	if wonders != null:
		wonders.effect_changed.connect(_on_effect_changed)
	_refresh_from_buildings()


## Ein Skill ist wirksam geworden (oder ein Spielstand wurde geladen). Der
## Verbund-Bonus hängt an der Nachbarschaft, die Reichweiten-Boni an denselben
## Paaren – deshalb die volle Neuableitung statt nur `_recompute_income()`.
func _on_effect_changed(_effect_type: StringName) -> void:
	_refresh_from_buildings()


func _on_state_level_changed(_value: int) -> void:
	_recompute_income()


# --- Kauf- / Erstattungs-API ---------------------------------------------------

## Reicht das aktuelle Geld für `amount`?
func can_afford(amount: float) -> bool:
	return amount <= _game_state.money


## Zieht `amount` vom Geld ab, wenn es reicht. Gibt `true` bei Erfolg zurück,
## `false` (ohne jede Änderung) bei zu wenig Geld oder negativem Betrag.
func spend(amount: float) -> bool:
	if amount < 0.0 or not can_afford(amount):
		return false
	_game_state.money -= amount
	return true


## Schreibt `amount` dem Geld gut (Abriss-Erstattung, Einnahmen-Tick inkl.
## Steuereinnahmen). Beträge <= 0 werden ignoriert.
func earn(amount: float) -> void:
	if amount <= 0.0:
		return
	_game_state.money += amount


# --- Steuersatz-Bedienung (HT-E8) -------------------------------------------

## Schaltet `GameManager.tax_rate` um eine Stufe weiter: `direction > 0` erhöht,
## `direction < 0` senkt. An den Enden der `GameState.TAX_RATE_STEPS`-Liste
## bleibt der Satz stehen. Das Einkommen reagiert über `tax_rate_changed` sofort.
func step_tax_rate(direction: int) -> void:
	_game_state.tax_rate = next_tax_rate(
		_game_state.tax_rate, GameState.TAX_RATE_STEPS, direction
	)


## Setzt `GameManager.tax_rate` direkt auf eine der Stufen. Ein Wert dazwischen
## rastet auf die nächstgelegene Stufe ein, damit auch dieser Weg nur die
## vorgesehenen Sätze erzeugt (Steuer-Panel, HT-69).
func set_tax_rate(rate: float) -> void:
	_game_state.tax_rate = snap_tax_rate(rate, GameState.TAX_RATE_STEPS)


# --- Skill-Effekte (HT-E12) ---------------------------------------------------

## Setzt `income_multiplier` (Gesamtsumme aus gekauften Skills, 1.0 = kein
## Bonus) und rechnet das Einkommen sofort neu, damit der Effekt messbar wirkt.
func set_income_multiplier(value: float) -> void:
	if is_equal_approx(value, income_multiplier):
		return
	income_multiplier = value
	_recompute_income()


# --- Einkommensrate ----------------------------------------------------------

func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	# Bau / Abriss ändert Jobbedarf, Deckungsgrad und Nachbarschaft; die
	# Einkommens-Neuberechnung hängt hinten dran (HT-E10, HT-91).
	_refresh_from_buildings()


func _on_building_changed(_cell: Vector2i) -> void:
	# Ein Upgrade skaliert `jobs` und `income` des Gebäudes (HT-E16) – gleiche
	# Neuberechnung wie bei Bau / Abriss.
	_refresh_from_buildings()


func _on_workforce_changed(_value: int) -> void:
	# Mehr / weniger Arbeitskräfte verschieben nur den Deckungsgrad, nicht den
	# Jobbedarf (HT-E10) – seit HT-188 aber auch die Beschäftigungsquote und
	# damit die Steuerkraft.
	_recompute_coverage()
	_recompute_tax_income()


func _on_population_changed(_value: int) -> void:
	_recompute_tax_income()


func _on_tax_rate_changed(_value: float) -> void:
	_recompute_tax_income()


## Leitet alle gebäudeabhängigen Größen frisch aus dem Grid ab. Reihenfolge
## zählt: erst der Synergie-Beitrag (HT-91), dann Jobs und Deckungsgrad (HT-E10)
## – das Einkommen ganz am Ende braucht beides.
func _refresh_from_buildings() -> void:
	_recompute_synergy_productivity()
	_recompute_jobs_and_coverage()


## Leitet den Produktivitäts-Beitrag der Nachbarschaft frisch aus allen belegten
## Zellen ab (HT-91). Die Regeln liegen als Daten in `Data/Synergies/`, die
## Nachbarschafts-Iteration im `SynergyCatalog` – gleiches Muster wie
## `PopulationRegister._recompute_synergy_happiness()`. Nur bei Bau / Abriss /
## Upgrade aufgerufen, nicht bei jedem Einnahmen-Tick, und meldet echte
## Änderungen fürs Overlay. Die Einkommens-Neuberechnung stößt der Aufrufer an.
func _recompute_synergy_productivity() -> void:
	var pairs: Array = SynergyCatalog.collect_adjacent_type_pairs(_grid, _range_bonuses())
	var next: float = _synergy.sum_effect_for_pairs(pairs, &"productivity")
	if is_equal_approx(next, synergy_productivity_sum):
		return
	synergy_productivity_sum = next
	synergy_productivity_changed.emit(synergy_productivity_sum)


## Leitet Jobbedarf und Deckungsgrad frisch aus dem Grid ab und zieht die
## Einkommens-Neuberechnung hinterher (HT-E10). Reihenfolge: erst `jobs_total`,
## dann `job_coverage` (braucht `jobs_total`), dann das Einkommen (braucht den
## Deckungsgrad).
func _recompute_jobs_and_coverage() -> void:
	var total: int = sum_jobs(_grid.get_active_buildings())
	if total != jobs_total:
		jobs_total = total
		jobs_total_changed.emit(jobs_total)
	_recompute_coverage()
	# Neue Stellen heben die Beschäftigungsquote und damit die Steuern (HT-188).
	_recompute_tax_income()


## Leitet `job_coverage` aus `jobs_total` und den Arbeitskräften ab und zieht
## bei Änderung die Einkommens-Neuberechnung hinterher (HT-E10).
func _recompute_coverage() -> void:
	var next: float = job_coverage_ratio(_population.workforce, jobs_total)
	if not is_equal_approx(next, job_coverage):
		job_coverage = next
		job_coverage_changed.emit(job_coverage)
	_recompute_income()


## Leitet `income_per_minute` frisch aus allen belegten Zellen ab, skaliert um
## den Job-Deckungsgrad (HT-E10) und den Nachbarschafts-Synergie-Faktor (HT-91).
## Neuberechnung statt Delta-Buchhaltung, damit der Wert nie von der
## Gebäudeliste abdriftet.
func _recompute_income() -> void:
	# Nur was fertig ist, bringt etwas ein (HT-E33): eine Baustelle steht zwar
	# schon auf ihren Zellen, verdient aber noch nichts.
	var buildings: Array = _grid.get_active_buildings()
	var total: float = (
		(effective_income(buildings, job_coverage) + _cluster_bonus_income())
		* income_multiplier
		* synergy_income_factor(synergy_productivity_sum)
		* state_level_income_factor(
			_game_state.state_level, _effect(SkillEffects.INCOME_PER_STATE_LEVEL)
		)
	)
	if is_equal_approx(total, income_per_minute):
		return
	income_per_minute = total
	income_per_minute_changed.emit(income_per_minute)


## Leitet `tax_income_per_minute` frisch aus Bevölkerung, Steuersatz und
## Beschäftigung ab (HT-188). Die Beschäftigung kommt aus denselben zwei Zahlen
## wie der Job-Deckungsgrad, damit beide Seiten derselben Waage dieselbe Quelle
## haben.
func _recompute_tax_income() -> void:
	var total: float = tax_income(
		_game_state.population,
		_game_state.tax_rate,
		employment_ratio(_population.workforce, jobs_total)
	)
	if is_equal_approx(total, tax_income_per_minute):
		return
	tax_income_per_minute = total
	tax_income_per_minute_changed.emit(tax_income_per_minute)


## Zusätzliches Einkommen aus dem Verbund-Bonus (HT-164): jeder Gebäudetyp, für
## den ein `cluster_income_bonus` gekauft ist, wird einzeln ausgewertet. Ohne
## einen solchen Skill kostet das genau eine leere Schleife.
func _cluster_bonus_income() -> float:
	var total: float = 0.0
	for target in StateEffects.targets(SkillEffects.CLUSTER_INCOME_BONUS):
		total += cluster_bonus_income(
			_grid,
			StringName(target),
			job_coverage,
			StateEffects.total(SkillEffects.CLUSTER_INCOME_BONUS, StringName(target)),
			CLUSTER_MIN_NEIGHBOURS
		)
	return total


## Summe eines Modifikators über alle Quellen (Skills, Großprojekte), oder 0.0
## außerhalb einer laufenden Szene.
func _effect(effect_type: StringName, target: StringName = &"") -> float:
	return StateEffects.total(effect_type, target)


## Zusätzliche Wirkungsweite je Gebäudetyp (HT-165) über alle Quellen.
func _range_bonuses() -> Dictionary:
	return StateEffects.range_bonus_by_building()


## Gesamte Einnahmenrate pro Minute: Gebäude-Einkommen plus Steuereinnahmen.
## Andockpunkt für den Tick und spätere Einkommens-Modifikatoren.
func get_total_income_per_minute() -> float:
	return income_per_minute + tax_income_per_minute


func _on_income_tick() -> void:
	earn(tick_earnings(get_total_income_per_minute(), TICK_INTERVAL_SECONDS))


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Summe der `jobs`-Werte einer Gebäudeliste (HT-E10). Knoten, die kein
## `Building` sind oder keine `BuildingData` tragen, zählen als 0.
static func sum_jobs(buildings: Array) -> int:
	var total: int = 0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building.data.get_jobs()
	return total


## Anteil der Jobs, den `workforce` deckt: `workforce / jobs`, geklemmt auf
## 0.0–1.0 (HT-E10). Ohne Jobs (`jobs <= 0`) gibt es nichts zu besetzen -> 1.0.
## Bewusst ein globaler Wert: die Arbeitskräfte verteilen sich statistisch
## gleichmäßig über alle Betriebe, kein Weg- oder Standort-Matching.
static func job_coverage_ratio(workforce: int, jobs: int) -> float:
	if jobs <= 0:
		return 1.0
	return clampf(float(workforce) / float(jobs), 0.0, 1.0)


## Produktivitäts-Multiplikator (0..1) zu einem Job-Deckungsgrad (HT-E10):
## Kurve `UNSTAFFED_PRODUCTIVITY .. 1.0` über `coverage ^ PRODUCTIVITY_EXPONENT`.
## Voll besetzt (1.0) -> 1.0, ganz unbesetzt (0.0) -> `UNSTAFFED_PRODUCTIVITY`.
static func productivity_factor(coverage: float) -> float:
	var shaped: float = pow(clampf(coverage, 0.0, 1.0), PRODUCTIVITY_EXPONENT)
	return lerpf(UNSTAFFED_PRODUCTIVITY, 1.0, shaped)


## Einkommen eines einzelnen Gebäudes bei gegebenem Job-Deckungsgrad (HT-E10).
## Gebäude ohne Jobs sind passiv und bleiben von der Job-Deckung unberührt.
## `get_income()` / `get_jobs()` berücksichtigen die Ausbaustufe (HT-E16).
static func building_income(data: BuildingData, coverage: float) -> float:
	if data.get_jobs() <= 0:
		return data.get_income()
	return data.get_income() * productivity_factor(coverage)


## Multiplikator aufs Gebäude-Einkommen aus dem Nachbarschafts-Synergie-Beitrag
## (HT-91). `percent_sum` sind Prozentpunkte mit Vorzeichen: +25 → Faktor 1.25,
## −40 → 0.6, 0 → exakt 1.0 (keine Synergie ändert nichts). Geklemmt auf
## `[SYNERGY_INCOME_FACTOR_MIN, SYNERGY_INCOME_FACTOR_MAX]`, damit weder eine
## Extrem-Anordnung noch ein Datenfehler das Einkommen kippen kann.
static func synergy_income_factor(percent_sum: float) -> float:
	var raw: float = 1.0 + percent_sum / SYNERGY_PERCENT_PER_FACTOR
	return clampf(raw, SYNERGY_INCOME_FACTOR_MIN, SYNERGY_INCOME_FACTOR_MAX)


## Summe der um den Deckungsgrad skalierten `income`-Werte einer Gebäudeliste
## (HT-E10). Knoten ohne `Building`/`BuildingData` zählen als 0.
static func effective_income(buildings: Array, coverage: float) -> float:
	var total: float = 0.0
	for node in buildings:
		var building := node as Building
		if building != null and building.data != null:
			total += building_income(building.data, coverage)
	return total


## Multiplikator aufs Gebäude-Einkommen aus dem Staatslevel (HT-164,
## `income_per_state_level`): jede Stufe **über** dem Startlevel gibt
## `per_level` dazu. Ohne den Skill (`per_level == 0`) exakt 1.0 – ein Staat
## ohne diesen Skill soll auf Level 8 genauso rechnen wie vorher.
static func state_level_income_factor(state_level: int, per_level: float) -> float:
	return 1.0 + per_level * float(maxi(state_level - GameState.START_STATE_LEVEL, 0))


## Zusätzliches Einkommen aus einem Gebäude-Verbund (HT-164,
## `cluster_income_bonus`): jedes Gebäude vom Typ `target`, das mindestens
## `min_neighbours` Nachbarn desselben Typs hat, wirft `share` seines eigenen
## Einkommens zusätzlich ab. Zwei Nachbarn heißt: drei stehen zusammen.
##
## Das ist bewusst **keine** Wege-Rechnung, sondern eine Anordnungs-Regel im
## Sinne der Game-DNA: der Spieler entscheidet, ob er seine Büros bündelt oder
## sie über den Staat verteilt, wo sie andere Synergien bedienen.
static func cluster_bonus_income(
	grid: GridState, target: StringName, coverage: float, share: float, min_neighbours: int
) -> float:
	if target.is_empty() or share <= 0.0:
		return 0.0

	var total: float = 0.0
	var counted: Dictionary = {}
	for cell in grid.get_occupied_cells():
		var building := grid.get_building(cell) as Building
		if building == null or building.data == null or building.data.id != target:
			continue
		# Eine Baustelle verdient noch nichts und zählt auch nicht zum Verbund.
		if not building.is_operational():
			continue
		# Ein Mehrfeld-Gebäude belegt mehrere Zellen und darf trotzdem nur
		# einmal zählen.
		if counted.has(building):
			continue
		counted[building] = true
		if same_type_neighbours(grid, cell, building) >= min_neighbours:
			total += building_income(building.data, coverage) * share
	return total


## Anzahl der **verschiedenen** Nachbargebäude desselben Typs wie `building`.
## Ein Mehrfeld-Nachbar zählt einmal, das Gebäude selbst nie.
static func same_type_neighbours(grid: GridState, cell: Vector2i, building: Building) -> int:
	var seen: Dictionary = {}
	for neighbour in grid.get_neighbours(cell, GridState.DEFAULT_NEIGHBOUR_MODE):
		var other := neighbour.building as Building
		if other == null or other == building or other.data == null:
			continue
		if not other.is_operational():
			continue
		if other.data.id == building.data.id:
			seen[other] = true
	return seen.size()


## Anteiliger Geldbetrag, den eine Minutenrate in `interval_seconds` abwirft.
static func tick_earnings(income_per_minute_rate: float, interval_seconds: float) -> float:
	return income_per_minute_rate * (interval_seconds / SECONDS_PER_MINUTE)


## Steuereinnahmen pro Minute (HT-E8, Formel aus HT-188): die
## Wirtschaftsleistung der **beschäftigten** Einwohner, mal Steuersatz.
##
## `employment` ist der Anteil der Arbeitskräfte mit Arbeit (siehe
## `employment_ratio`); 1.0 heißt Vollbeschäftigung. Der Vorgabewert hält die
## Funktion für sich allein prüfbar.
static func tax_income(population: int, tax_rate: float, employment: float = 1.0) -> float:
	return float(population) * tax_rate * CITIZEN_OUTPUT * clampf(employment, 0.0, 1.0)


## Anteil der Arbeitskräfte, die Arbeit finden: `jobs / workforce`, geklemmt auf
## 0.0–1.0. Das **Gegenstück** zu `job_coverage_ratio` (dort: Anteil der Stellen,
## die besetzt werden können) – und der Grund, warum ein Staat beides braucht:
##
##  - Nur Häuser: viele Arbeitskräfte, kaum Stellen → niedrige Beschäftigung →
##    kaum Steuern.
##  - Nur Betriebe: viele Stellen, kaum Arbeitskräfte → niedriger Deckungsgrad →
##    kaum Gebäude-Einkommen.
##
## Beide Kurven sind bei `jobs == workforce` gleichzeitig auf 1.0. Genau da liegt
## das Optimum, und genau das ist die Entscheidung, die das Spiel stellen will.
##
## Ohne Arbeitskräfte gibt es niemanden, der arbeiten könnte -> 0.0.
static func employment_ratio(workforce: int, jobs: int) -> float:
	if workforce <= 0:
		return 0.0
	return clampf(float(jobs) / float(workforce), 0.0, 1.0)


## Die zu `rate` nächstgelegene Stufe aus `steps`. Leere Liste -> `rate`
## unverändert. Grundlage für die direkte Auswahl im Steuer-Panel (HT-69).
static func snap_tax_rate(rate: float, steps: Array) -> float:
	if steps.is_empty():
		return rate
	var best: float = float(steps[0])
	var best_distance: float = absf(best - rate)
	for step in steps:
		var distance: float = absf(float(step) - rate)
		if distance < best_distance:
			best_distance = distance
			best = float(step)
	return best


## Nächste Steuersatz-Stufe aus `steps` relativ zur aktuell nächstgelegenen:
## `direction > 0` eine Stufe höher, `direction < 0` eine Stufe tiefer, an den
## Enden bleibt der Wert stehen. Leere Liste -> `current` unverändert.
static func next_tax_rate(current: float, steps: Array, direction: int) -> float:
	if steps.is_empty():
		return current
	var index: int = 0
	var best_distance: float = absf(float(steps[0]) - current)
	for i in steps.size():
		var distance: float = absf(float(steps[i]) - current)
		if distance < best_distance:
			best_distance = distance
			index = i
	var next_index: int = clampi(index + signi(direction), 0, steps.size() - 1)
	return float(steps[next_index])
