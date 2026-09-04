extends Node
class_name SkillLedger
## Fach-Manager der Skill-Tree-Käufe (Säule "Progression", HT-E12).
##
## Lädt beim Start alle `SkillData`-Ressourcen aus `Data/Skills/` (gleiches
## Muster wie `BuildingCatalog`) und verwaltet, welche davon bereits gekauft
## sind. Vor jedem Kauf prüft er Voraussetzungen (`requires`) und Ressourcen
## (`knowledge`/`money`), zieht sie über `ProgressionManager`/`EconomyManager`
## ab und wendet den Effekt als globalen Multiplikator auf das
## Zielsystem an: `income_multiplier` -> EconomyManager, `knowledge_multiplier`
## -> ProgressionManager, `growth_multiplier` -> PopulationManager.
##
## Ab HT-E36 ist der Baum echt verzweigt:
##  - **Äste & Tiefe (HT-140)**: `SkillData.branch` nennt den Ast, die Tiefe
##    leitet `depth_of()` aus `requires` ab. `BRANCH_ORDER` und
##    `SkillData.sort_order` legen die Reihenfolge fest, damit Anzeige und
##    Layout nicht von der Ordner-Reihenfolge abhängen.
##  - **Exklusive Äste (HT-141)**: `SkillData.excludes` sperrt Gegen-Skills
##    dauerhaft. `blocked_by()` wertet die Beziehung in beide Richtungen aus,
##    sie muss also nur auf einer Seite in den Daten stehen. Erzwungen wird sie
##    beim Kauf **und** beim Laden eines Spielstands.
##  - **Forschungsprojekte (HT-142)**: `SkillData.research_time > 0` macht aus
##    dem Kauf ein Projekt – sofort bezahlt, wirksam erst nach Ablauf. Gemerkt
##    wird der **absolute** Fertigstellungs-Zeitpunkt, darum laufen Projekte
##    auch weiter, während das Spiel geschlossen ist (offline-tauglich, HT-92).
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager), damit andere Systeme sie typisiert über
## `get_node("/root/SkillManager") as SkillLedger` ansprechen können.

## Ordner mit den Skill-Ressourcen.
const SKILLS_DIR: String = "res://Data/Skills"

## Anzeige-Reihenfolge der Äste (HT-140). Bewusst hier und nicht als Zahl in
## jeder `.tres`: die Reihenfolge ist eine Eigenschaft des Baums, nicht des
## einzelnen Skills. Ein unbekannter Ast landet hinten, alphabetisch.
const BRANCH_ORDER: Array[StringName] = [&"knowledge", &"economy", &"population", &"state"]

## Abstand zwischen zwei Fortschritts-Prüfungen laufender Forschungsprojekte
## (Sekunden, HT-142). Kleiner = flüssigerer Balken, größer = weniger
## Timer-Aufrufe. Die Fertigstellung selbst hängt **nicht** an diesem Takt: der
## Manager merkt sich den absoluten Fertigstellungs-Zeitpunkt.
const RESEARCH_TICK_SECONDS: float = 1.0

## Anzeige-Status eines Skills fürs UI (HT-43, erweitert in HT-141/HT-142).
##  - `LOCKED`: Voraussetzung fehlt oder die Kasse reicht nicht.
##  - `BLOCKED`: ein gekaufter Skill schließt diesen dauerhaft aus (HT-141).
##  - `PURCHASABLE`: kaufbar – die einzige offene Aktion.
##  - `RESEARCHING`: gekauft und bezahlt, läuft noch (HT-142).
##  - `PURCHASED`: fertig, Effekt aktiv.
enum Status { LOCKED, BLOCKED, PURCHASABLE, RESEARCHING, PURCHASED }

## Feuert, wenn ein Skill wirksam geworden ist – bei Skills ohne Laufzeit direkt
## beim Kauf, bei Forschungsprojekten (HT-142) erst nach Ablauf. Andockpunkt
## fürs UI (HT-43), um die Liste neu zu zeichnen.
signal skill_purchased(id: StringName)

## Feuert, wenn ein Forschungsprojekt startet (HT-142): bezahlt, aber noch nicht
## wirksam. Andockpunkt fürs UI, um den Fortschritt anzuzeigen.
signal research_started(id: StringName)

# id (StringName) -> SkillData
var _by_id: Dictionary = {}

# Alle Skills in Lade-Reihenfolge.
var _ordered: Array[SkillData] = []

# Menge der bereits gekauften ids (id -> true).
var _purchased: Dictionary = {}

# Summe der `effect_value` je `effect_type` über alle gekauften Skills.
# Grundlage der an die Ziel-Manager geschriebenen Multiplikatoren (1.0 + Summe).
var _effect_totals: Dictionary = {}

# Laufende Forschungsprojekte (HT-142): id -> Fertigstellungs-Zeitpunkt als
# Unix-Zeit (UTC). Bewusst der **absolute** Zeitpunkt und nicht die Restzeit –
# so läuft ein Projekt auch weiter, während das Spiel geschlossen ist, ohne dass
# der Offline-Fortschritt (HT-92) etwas nachrechnen müsste.
var _research: Dictionary = {}

var _research_timer: Timer

@onready var _progression: ProgressionCore = get_node("/root/ProgressionManager")
@onready var _economy: EconomyLedger = get_node("/root/EconomyManager")
@onready var _population: PopulationRegister = get_node("/root/PopulationManager")


func _ready() -> void:
	reload()

	_research_timer = Timer.new()
	_research_timer.name = "ResearchTick"
	_research_timer.wait_time = RESEARCH_TICK_SECONDS
	_research_timer.autostart = true
	add_child(_research_timer)
	_research_timer.timeout.connect(_on_research_tick)


## Lädt den Ordner neu ein. Öffentlich, damit Tests den Katalog ohne
## Autoload-Umgebung befüllen können (gleiches Muster wie `BuildingCatalog`).
## Gekaufte Skills und bereits angewandte Effekte bleiben dabei erhalten.
func reload() -> void:
	_by_id.clear()
	_ordered.clear()

	var dir := DirAccess.open(SKILLS_DIR)
	if dir == null:
		push_warning("SkillLedger: Ordner '%s' nicht gefunden." % SKILLS_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [SKILLS_DIR, resource_name])

	_sort_skills()


func _load_entry(path: String) -> void:
	var data := load(path) as SkillData
	if data == null:
		push_warning("SkillLedger: '%s' ist keine SkillData – übersprungen." % path)
		return

	var id := data.id
	if id == &"":
		id = StringName(path.get_file().get_basename())
		push_warning("SkillLedger: '%s' hat keine id, nutze Dateinamen '%s'." % [path, id])
		data.id = id

	if _by_id.has(id):
		push_warning("SkillLedger: doppelte id '%s' ('%s') – übersprungen." % [id, path])
		return

	_by_id[id] = data
	_ordered.append(data)


## Sortiert die Skills stabil nach Ast und `sort_order`. Ohne das entscheidet die
## Ordner-Reihenfolge über Anzeige und Baum-Layout – und die ist nicht garantiert.
## Ein Ast, der nicht in `BRANCH_ORDER` steht, landet hinten (alphabetisch).
func _sort_skills() -> void:
	_ordered.sort_custom(
		func(a: SkillData, b: SkillData) -> bool:
			var rank_a: int = branch_rank(a.branch)
			var rank_b: int = branch_rank(b.branch)
			if rank_a != rank_b:
				return rank_a < rank_b
			if a.branch != b.branch:
				return String(a.branch) < String(b.branch)
			return a.sort_order < b.sort_order
	)


## Alle Skills in Anzeige-Reihenfolge (Kopie – der Aufrufer darf sie gefahrlos
## umsortieren oder filtern).
func get_all() -> Array[SkillData]:
	return _ordered.duplicate()


## Platz jedes Skills im Baum-Raster: id -> `Vector2i(spalte, zeile)` (HT-143).
## Bequemer Zugriff auf `layout_slots()` mit dem eigenen Katalog – die UI muss
## den nicht kennen.
func get_layout_slots() -> Dictionary:
	return layout_slots(_ordered, _by_id)


## SkillData zu einer id oder `null`, wenn unbekannt.
func get_data(id: StringName) -> SkillData:
	return _by_id.get(id) as SkillData


## Ist der Skill bereits gekauft?
func is_purchased(id: StringName) -> bool:
	return _purchased.has(id)


## Sind alle Voraussetzungen von `id` bereits gekauft? Unbekannte id -> false.
## Ein noch laufendes Forschungsprojekt zählt **nicht** als Voraussetzung – erst
## der fertige Effekt schaltet die nächste Stufe frei (HT-142).
func requirements_met(id: StringName) -> bool:
	var data := get_data(id)
	if data == null:
		return false
	return prerequisites_met(data.requires, _purchased)


# Alle ids, die eine exklusive Entscheidung schon getroffen haben: gekauft
# **oder** in Arbeit. Ein laufendes Projekt ist bezahlt, seine Weiche ist also
# gestellt (HT-141 × HT-142).
func _committed() -> Dictionary:
	var out: Dictionary = _purchased.duplicate()
	for id in _research:
		out[id] = true
	return out


## Reichen Wissen und Geld aktuell für `id`? Unbekannte id -> false.
func can_afford(id: StringName) -> bool:
	var data := get_data(id)
	if data == null:
		return false
	return (
		_progression.can_afford_knowledge(data.cost_knowledge)
		and _economy.can_afford(data.cost_money)
	)


## Welcher **gekaufte oder laufende** Skill sperrt `id` dauerhaft (HT-141)?
## Liefert dessen id, sonst `&""`. Nicht rückgängig machbar – genau das ist der
## Sinn der exklusiven Äste.
func blocking_skill(id: StringName) -> StringName:
	return blocked_by(id, _by_id, _committed())


## Ist `id` durch eine exklusive Entscheidung gesperrt (HT-141)?
func is_blocked(id: StringName) -> bool:
	return blocking_skill(id) != &""


## Kann `id` jetzt gekauft werden: noch nicht gekauft, nicht laufend, nicht durch
## eine exklusive Entscheidung gesperrt, Voraussetzungen erfüllt und Ressourcen
## reichen aus.
func can_purchase(id: StringName) -> bool:
	if is_purchased(id) or is_researching(id) or is_blocked(id):
		return false
	return requirements_met(id) and can_afford(id)


## Anzeige-Status eines Skills fürs UI (HT-43/HT-141/HT-142).
func get_status(id: StringName) -> Status:
	if is_purchased(id):
		return Status.PURCHASED
	if is_researching(id):
		return Status.RESEARCHING
	if is_blocked(id):
		return Status.BLOCKED
	if can_purchase(id):
		return Status.PURCHASABLE
	return Status.LOCKED


## Kauft `id`, wenn möglich: zieht Wissen und Geld ab und macht den Skill
## wirksam. Hat er eine `research_time` (HT-142), startet stattdessen ein
## Forschungsprojekt – bezahlt ist es sofort, wirksam erst nach Ablauf. Gibt
## `true` bei Erfolg zurück, `false` (ohne jede Änderung) sonst.
func purchase(id: StringName) -> bool:
	if not can_purchase(id):
		return false

	var data := get_data(id)
	if not _progression.spend_knowledge(data.cost_knowledge):
		return false
	if not _economy.spend(data.cost_money):
		# Wissen zurückbuchen: der can_purchase-Check oben schließt das
		# eigentlich aus, ein sauberer Rollback ist aber billiger als eine
		# verletzte Invariante.
		_progression.earn_knowledge(data.cost_knowledge)
		return false

	if data.research_time > 0.0:
		_research[id] = Time.get_unix_time_from_system() + data.research_time
		research_started.emit(id)
		return true

	_purchased[id] = true
	_apply_effect(data)
	skill_purchased.emit(id)
	return true


# --- Forschungsprojekte (HT-142) --------------------------------------------

## Läuft für `id` gerade ein Forschungsprojekt?
func is_researching(id: StringName) -> bool:
	return _research.has(id)


## Restlaufzeit von `id` in Sekunden, 0 wenn nichts läuft (oder es fertig ist).
func research_remaining_seconds(id: StringName) -> float:
	if not _research.has(id):
		return 0.0
	return maxf(0.0, float(_research[id]) - Time.get_unix_time_from_system())


## Fortschritt eines laufenden Projekts als Anteil 0..1 (HT-142). Nichts am
## Laufen -> 0.0. Grundlage der Fortschrittsanzeige im Skill-Tree.
func research_progress(id: StringName) -> float:
	var data := get_data(id)
	if data == null or not _research.has(id):
		return 0.0
	return progress_from_remaining(research_remaining_seconds(id), data.research_time)


## Prüft alle laufenden Projekte und macht die abgelaufenen wirksam. Öffentlich,
## damit der Ladevorgang (und ein Test) die Runde von außen anstoßen kann – so
## sind Projekte, die während der Abwesenheit fertig geworden sind, direkt beim
## Start da (offline-tauglich, HT-92).
func complete_due_research() -> void:
	var now: float = Time.get_unix_time_from_system()
	# Über eine Kopie laufen: `_complete_research()` verändert `_research`.
	for id in _research.keys():
		if float(_research[id]) <= now:
			_complete_research(id)


func _on_research_tick() -> void:
	complete_due_research()


func _complete_research(id: StringName) -> void:
	var data := get_data(id)
	_research.erase(id)
	if data == null:
		return
	_purchased[id] = true
	_apply_effect(data)
	skill_purchased.emit(id)
	_show_completion_toast(data)


## Meldet die Fertigstellung in der Ereignis-Form (HT-71) – ein abgeschlossenes
## Forschungsprojekt ist der Lohn für Minuten Wartezeit, kein Randhinweis.
## Fehlt der Toast-Autoload, passiert nichts.
func _show_completion_toast(data: SkillData) -> void:
	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast == null:
		return
	toast.show_research_done(
		data.display_name, UiFormat.skill_effect(data.effect_type, data.effect_value)
	)


## Setzt die gekauften Skills aus einem Spielstand (`SaveManager`). Anders als
## `purchase()` werden dabei KEINE Ressourcen abgezogen und keine
## Voraussetzungen geprüft – der Spielstand gilt als gültig. Die Effekt-Summen
## und die daraus abgeleiteten Multiplikatoren werden komplett neu aufgebaut,
## damit ein wiederholtes Laden nichts doppelt zählt.
func restore_purchased(ids: Array) -> void:
	_purchased.clear()
	_effect_totals.clear()
	# Auch laufende Projekte gehören zum Skill-Zustand: `restore_research()`
	# setzt sie danach aus dem Spielstand wieder auf.
	_research.clear()
	# Zielsysteme auf den neutralen Ausgangswert zurücksetzen.
	_economy.set_income_multiplier(1.0)
	_progression.set_knowledge_multiplier(1.0)
	_population.set_growth_multiplier(1.0)

	for raw_id in ids:
		var id := StringName(raw_id)
		var data := get_data(id)
		if data == null:
			push_warning("SkillLedger: Spielstand nennt unbekannten Skill '%s' – übersprungen." % id)
			continue
		# Exklusive Äste auch beim Laden erzwingen (HT-141): ein Spielstand mit
		# beiden Seiten einer Weiche darf nicht beide Effekte bekommen. Passiert
		# nur bei einem von Hand bearbeiteten Spielstand oder nach einer
		# Datenänderung – dann gilt der zuerst genannte Skill.
		var blocker := blocked_by(id, _by_id, _purchased)
		if blocker != &"":
			push_warning(
				"SkillLedger: Spielstand nennt '%s', obwohl '%s' ihn ausschließt – übersprungen."
					% [id, blocker]
			)
			continue
		_purchased[id] = true
		_apply_effect(data)
		skill_purchased.emit(id)


## Setzt die laufenden Forschungsprojekte aus einem Spielstand (`SaveManager`,
## HT-142). Erwartet id -> Fertigstellungs-Zeitpunkt (Unix-Zeit). **Nach**
## `restore_purchased()` aufzurufen, das den Skill-Zustand komplett leert.
##
## Weil im Spielstand der absolute Zeitpunkt steht, sind Projekte, die während
## der Abwesenheit abgelaufen sind, sofort fertig – der Offline-Fortschritt muss
## dafür nichts nachrechnen (HT-92).
func restore_research(data: Dictionary) -> void:
	_research.clear()
	for raw_id in data:
		var id := StringName(raw_id)
		if not _by_id.has(id):
			push_warning("SkillLedger: Spielstand nennt unbekanntes Projekt '%s' – übersprungen." % id)
			continue
		if _purchased.has(id):
			continue # längst fertig, der Effekt steckt schon in den gekauften
		_research[id] = float(data[raw_id])
	complete_due_research()


## Laufende Forschungsprojekte als Spielstand-Dictionary (JSON-taugliche
## String-Schlüssel wie bei `LeaderboardLedger.capture_bests()`).
func capture_research() -> Dictionary:
	var out: Dictionary = {}
	for id in _research:
		out[String(id)] = float(_research[id])
	return out


func _apply_effect(data: SkillData) -> void:
	var total: float = float(_effect_totals.get(data.effect_type, 0.0)) + data.effect_value
	_effect_totals[data.effect_type] = total
	_dispatch_multiplier(data.effect_type, 1.0 + total)


## Schreibt einen aktualisierten Effekt-Multiplikator ins passende Zielsystem.
## Unbekannte `effect_type`-Schlüssel werden nur gewarnt, damit ein Tippfehler
## in einer `.tres` das Spiel nicht zum Absturz bringt.
func _dispatch_multiplier(effect_type: StringName, multiplier: float) -> void:
	match effect_type:
		&"income_multiplier":
			_economy.set_income_multiplier(multiplier)
		&"knowledge_multiplier":
			_progression.set_knowledge_multiplier(multiplier)
		&"growth_multiplier":
			_population.set_growth_multiplier(multiplier)
		_:
			push_warning("SkillLedger: unbekannter effect_type '%s'." % effect_type)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Sind alle ids aus `requires` in `purchased` enthalten? Leere Liste -> true.
static func prerequisites_met(requires: Array[StringName], purchased: Dictionary) -> bool:
	for req in requires:
		if not purchased.has(req):
			return false
	return true


## Rang eines Astes in `BRANCH_ORDER`; ein unbekannter Ast landet dahinter.
static func branch_rank(branch: StringName) -> int:
	var index: int = BRANCH_ORDER.find(branch)
	return index if index >= 0 else BRANCH_ORDER.size()


## Welcher bereits entschiedene Skill sperrt `id` (HT-141)? Liefert dessen id,
## sonst `&""`. `by_id` ist der Katalog (id -> SkillData), `committed` die Menge
## der gekauften und laufenden ids.
##
## Die Prüfung läuft in **beide** Richtungen, damit eine Weiche nur auf einer
## Seite in den Daten stehen muss:
##  - ein entschiedener Skill nennt `id` in seinem `excludes`, oder
##  - `id` nennt einen entschiedenen Skill in seinem eigenen `excludes`.
##
## Ein schon entschiedener Skill sperrt sich selbst nicht.
static func blocked_by(id: StringName, by_id: Dictionary, committed: Dictionary) -> StringName:
	if committed.has(id):
		return &""

	var data := by_id.get(id) as SkillData
	if data != null:
		for other_id in data.excludes:
			if committed.has(other_id):
				return other_id

	for other_id in committed:
		var other := by_id.get(other_id) as SkillData
		if other != null and other.excludes.has(id):
			return other_id

	return &""


## Tiefe eines Skills im Baum: 0 ohne Voraussetzung, sonst eine Stufe hinter der
## tiefsten Voraussetzung (HT-140/HT-143). `by_id` ist der Katalog.
##
## `_seen` bricht Zyklen ab (eine fehlerhafte `.tres` könnte sich im Kreis
## voraussetzen) – ein Zyklus liefert dann 0 statt einer Endlosschleife.
static func depth_of(id: StringName, by_id: Dictionary, _seen: Dictionary = {}) -> int:
	var data := by_id.get(id) as SkillData
	if data == null or data.requires.is_empty() or _seen.has(id):
		return 0

	_seen[id] = true
	var deepest: int = 0
	for required_id in data.requires:
		deepest = maxi(deepest, depth_of(required_id, by_id, _seen) + 1)
	_seen.erase(id)
	return deepest


## Fortschritt eines Forschungsprojekts aus Restzeit und Gesamtlaufzeit (0..1,
## HT-142). Ohne Laufzeit (`total <= 0`) gilt es als fertig -> 1.0.
static func progress_from_remaining(remaining: float, total: float) -> float:
	if total <= 0.0:
		return 1.0
	return clampf(1.0 - remaining / total, 0.0, 1.0)


## Platz jedes Skills im Baum-Raster (HT-143): id -> `Vector2i(spalte, zeile)`.
## Spalte ist die Tiefe (`depth_of`), Zeile eine Bahn – jeder Ast bekommt einen
## eigenen Block untereinander, und innerhalb eines Astes stapeln sich Skills
## derselben Tiefe (die beiden Seiten einer exklusiven Weiche etwa).
##
## `skills` muss nach Ast und `sort_order` sortiert sein (macht `_sort_skills()`),
## damit das Raster bei jedem Start gleich aussieht. Rein rechnerisch, damit das
## Layout ohne Szene testbar ist.
static func layout_slots(skills: Array, by_id: Dictionary) -> Dictionary:
	var slots: Dictionary = {}
	var branch_base_row: int = 0
	var current_branch: Variant = null
	# Spalte -> nächste freie Zeile innerhalb des aktuellen Ast-Blocks.
	var next_row_in_column: Dictionary = {}

	for data in skills:
		if current_branch == null or data.branch != current_branch:
			if current_branch != null:
				branch_base_row += _block_height(next_row_in_column)
			current_branch = data.branch
			next_row_in_column = {}

		var column: int = depth_of(data.id, by_id)
		var offset: int = int(next_row_in_column.get(column, 0))
		next_row_in_column[column] = offset + 1
		slots[data.id] = Vector2i(column, branch_base_row + offset)

	return slots


## Höhe eines Ast-Blocks in Zeilen: die am dichtesten belegte Spalte bestimmt sie.
static func _block_height(next_row_in_column: Dictionary) -> int:
	var height: int = 1
	for column in next_row_in_column:
		height = maxi(height, int(next_row_in_column[column]))
	return height
