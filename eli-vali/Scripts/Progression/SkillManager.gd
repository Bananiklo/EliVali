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
## Ab HT-E41 trägt der Baum Effekte, die weit über die drei Start-Multiplikatoren
## hinausgehen (Baukosten, Kapazität, Forschungstempo, Nachbarschaftsweite …):
##  - **Effekt-Katalog (HT-165)**: welche `effect_type`-Schlüssel es gibt, steht
##    in `SkillEffects`. Ein unbekannter Schlüssel warnt beim Anwenden, statt
##    still wirkungslos zu bleiben.
##  - **Eine Quelle der Modifikatoren (HT-165)**: dieser Manager hält die Summen
##    des Baums (`effect_total()`, `effect_multiplier()`, `has_effect()`) und
##    rechnet sie nirgends selbst aus. Seit HT-132 ist er damit **eine** von
##    mehreren Quellen: die Fach-Manager fragen `StateEffects`, das die Summen
##    aller Quellen zusammenlegt. Die drei ältesten Effekte behalten ihren
##    Push-Weg (`set_income_multiplier()` & Co.) – geschrieben wird dabei immer
##    die Gesamtsumme (`StateEffects.push_multipliers()`), nie der eigene Anteil.
##  - **Kostenkurve (HT-166)**: Kosten und Laufzeit hängen allein an der Tiefe im
##    Baum. `cost_knowledge_for_depth()` & Co. sind die Formel, `SkillBalanceTest`
##    hält die `.tres` dagegen – kein Skill wird mehr einzeln geraten.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager), damit andere Systeme sie typisiert über
## `get_node("/root/SkillManager") as SkillLedger` ansprechen können.

## Ordner mit den Skill-Ressourcen.
const SKILLS_DIR: String = "res://Data/Skills"

## Anzeige-Reihenfolge der Äste (HT-140). Bewusst hier und nicht als Zahl in
## jeder `.tres`: die Reihenfolge ist eine Eigenschaft des Baums, nicht des
## einzelnen Skills. Ein unbekannter Ast landet hinten, alphabetisch.
const BRANCH_ORDER: Array[StringName] = [
	&"knowledge", &"economy", &"population", &"state", &"build"
]

## Anzeigename je Ast (HT-160). Hier und nicht in der UI, damit ein Reiter nicht
## davon abhängt, dass jemand eine zweite Liste pflegt. Ein Ast ohne Eintrag
## zeigt seinen Schlüssel – sichtbar falsch statt unsichtbar fehlend.
const BRANCH_LABELS: Dictionary = {
	&"knowledge": "Wissen",
	&"economy": "Wirtschaft",
	&"population": "Bevölkerung",
	&"state": "Staat",
	&"build": "Bau",
}

## Icon-Schlüssel je Ast (HT-160), aus dem Satz in `Assets/Icons/`. Steht neben
## dem Label, weil beides dasselbe beschreibt: die Identität eines Astes. Die
## Farbe dazu liegt bei den Tokens (`UiTokens.branch_color`), weil Farbe im
## ganzen Spiel von dort kommt.
const BRANCH_ICONS: Dictionary = {
	&"knowledge": &"knowledge",
	&"economy": &"money",
	&"population": &"population",
	&"state": &"state_level",
	&"build": &"house",
}

# --- Kostenkurve & Laufzeiten (HT-166) --------------------------------------
# Eine Regel statt 35 Einzelmeinungen: Kosten und Laufzeit eines Skills hängen
# allein an seiner Tiefe im Baum (`depth_of`). Wer einen Skill hinzufügt, sucht
# sich also keinen Preis aus – er wählt eine Tiefe. `SkillBalanceTest` prüft
# jede `.tres` gegen genau diese Tabelle.

## Wissenskosten der ersten Stufe. Bemessen an der frühen Wissensrate: ein Staat
## mit zwei Schulen macht rund 14 Wissen/min, der erste Skill ist damit nach
## etwa drei Minuten erreichbar (siehe `Docs/Systeme.md`, Balancing-Tabelle).
const COST_KNOWLEDGE_BASE: float = 40.0

## Wachstum der Wissenskosten je Stufe. 2.4 heißt: jede Stufe kostet etwa das
## 2,4-fache der vorigen – der Baum bleibt bis zum Schluss ein Ziel, ohne dass
## die letzte Stufe unerreichbar wird.
const COST_KNOWLEDGE_GROWTH: float = 2.4

## Geldkosten als Vielfaches der Wissenskosten. Die erste Stufe ist bewusst
## gratis: Geld ist am Anfang das knappere Gut und gehört in Gebäude.
const COST_MONEY_PER_KNOWLEDGE: float = 6.0

## Ab dieser Tiefe kostet ein Skill zusätzlich Geld (darunter nur Wissen).
const COST_MONEY_FROM_DEPTH: int = 1

## Ab dieser Tiefe wird aus dem Kauf ein Forschungsprojekt mit Laufzeit
## (HT-142). Früher wäre es eine Bremse ohne Aussage – der Spieler soll die
## ersten Stufen im Fluss kaufen können.
const RESEARCH_FROM_DEPTH: int = 3

## Laufzeit der ersten wartenden Stufe in Sekunden, und was jede weitere
## draufsetzt. Bewusst gedeckelt: keine Laufzeit darf eine Sitzung leer laufen
## lassen.
const RESEARCH_SECONDS_BASE: float = 180.0
const RESEARCH_SECONDS_PER_DEPTH: float = 120.0
const RESEARCH_SECONDS_MAX: float = 420.0

## Auf wie viel die Forschungszeit höchstens gedrückt werden kann (Anteil der
## Grundlaufzeit). Ohne die Grenze könnte eine Kette aus Tempo-Skills die
## Laufzeit auf null bringen und die Forschungsprojekte entwerten.
const RESEARCH_TIME_FACTOR_MIN: float = 0.25

# --- Empfehlung (HT-163) -----------------------------------------------------
# Ein Baum mit 35 Karten braucht einen Einstiegspunkt. Die Regel dafür steht
# hier und nicht in der UI: sie ist eine Spielaussage ("das fehlt deinem Staat
# gerade am meisten"), keine Darstellungsfrage - und so ohne Szene testbar.

## Richtwert je Ast: die Rate, bei der ein Kennwert als "in Ordnung" gilt.
## Verglichen wird nicht absolut (Geld und Einwohner pro Minute sind keine
## vergleichbaren Zahlen), sondern jeder Kennwert als Anteil seines Richtwerts -
## der kleinste Anteil ist der schwächste Kennwert.
const RECOMMENDATION_REFERENCE: Dictionary = {
	&"economy": 120.0,
	&"knowledge": 30.0,
	&"population": 6.0,
}

## Gleichzeitig laufende Forschungsprojekte ohne Skill (HT-164: ein Skill hebt
## das auf zwei). Ein Projekt nach dem anderen ist die Voreinstellung – sonst
## wäre die Laufzeit keine Entscheidung, sondern nur eine Verzögerung.
const RESEARCH_SLOTS_BASE: int = 1

## Abstand zwischen zwei Fortschritts-Prüfungen laufender Forschungsprojekte
## (Sekunden, HT-142). Kleiner = flüssigerer Balken, größer = weniger
## Timer-Aufrufe. Die Fertigstellung selbst hängt **nicht** an diesem Takt: der
## Manager merkt sich den absoluten Fertigstellungs-Zeitpunkt.
const RESEARCH_TICK_SECONDS: float = 1.0

## Anzeige-Status eines Skills fürs UI (HT-43, erweitert in HT-141/HT-142).
##  - `LOCKED`: Voraussetzung fehlt oder die Kasse reicht nicht.
##  - `BLOCKED`: ein gekaufter Skill schließt diesen dauerhaft aus (HT-141).
##  - `BUSY`: alles erfüllt, aber alle Forschungsplätze sind belegt (HT-164).
##  - `PURCHASABLE`: kaufbar – die einzige offene Aktion.
##  - `RESEARCHING`: gekauft und bezahlt, läuft noch (HT-142).
##  - `PURCHASED`: fertig, Effekt aktiv.
enum Status { LOCKED, BLOCKED, BUSY, PURCHASABLE, RESEARCHING, PURCHASED }

## Feuert, wenn ein Skill wirksam geworden ist – bei Skills ohne Laufzeit direkt
## beim Kauf, bei Forschungsprojekten (HT-142) erst nach Ablauf. Andockpunkt
## fürs UI (HT-43), um die Liste neu zu zeichnen.
signal skill_purchased(id: StringName)

## Feuert, wenn ein Forschungsprojekt startet (HT-142): bezahlt, aber noch nicht
## wirksam. Andockpunkt fürs UI, um den Fortschritt anzuzeigen.
## Ein Kauf hat **nicht** stattgefunden: zu wenig Wissen oder Geld, eine
## Vorbedingung fehlt, ein exklusiver Ast ist gesperrt, oder alle
## Forschungsplätze sind belegt (HT-204).
##
## Warum ein Signal und nicht einfach ein `false` an der Aufrufstelle? Weil das
## Ticket verlangt, dass ein „Nein" überall im Spiel gleich klingt – und weil
## `purchase()` von mehreren Stellen gerufen wird (Karte, Empfehlung, Test).
## Jede davon müsste sonst denselben Klang selbst auslösen, und die erste, die
## es vergisst, macht das Versprechen kaputt.
signal purchase_blocked(id: StringName)

signal research_started(id: StringName)

## Feuert, wenn ein Forschungsprojekt **abgelaufen** ist (HT-224) – zusätzlich zu
## `skill_purchased`, nicht statt dessen.
##
## Warum ein zweites Signal? Weil ein sofort wirksamer Kauf und ein nach Minuten
## fertig gewordenes Projekt für den Spieler zwei verschiedene Ereignisse sind:
## das eine hat er gerade ausgelöst, das andere kommt zu ihm. Wer beides gleich
## behandeln will, hört weiter nur auf `skill_purchased`.
signal research_completed(id: StringName)

## Feuert, wenn sich die Summe eines Effekt-Typs geändert hat (HT-165) – beim
## Wirksamwerden eines Skills und beim Laden eines Spielstands. Andockpunkt für
## die Fach-Manager, die ihre Kennwerte daraufhin neu ableiten. Bewusst mit dem
## Schlüssel als Argument, damit ein Manager nur auf seine eigenen Effekte
## reagieren muss.
signal effect_changed(effect_type: StringName)

# id (StringName) -> SkillData
var _by_id: Dictionary = {}

# Alle Skills in Lade-Reihenfolge.
var _ordered: Array[SkillData] = []

# Menge der bereits gekauften ids (id -> true).
var _purchased: Dictionary = {}

# Summe der `effect_value` je `effect_type` über alle gekauften Skills, nach
# Ziel getrennt (Aufbau siehe `EffectTotals`).
#
# Die Skills sind damit **eine** Quelle der aktiven Modifikatoren; seit HT-132
# gibt es mit den Großprojekten eine zweite in derselben Form. Die Fach-Manager
# fragen deshalb nicht mehr hier, sondern `StateEffects` – das legt beide
# zusammen. Die Getter unten bleiben: sie beantworten „was kommt aus dem
# Skill-Baum?" (Skill-Karten, Tests).
var _effect_totals: EffectTotals = EffectTotals.new()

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


## Alle Skills eines Astes in Anzeige-Reihenfolge (HT-160). Leerer Ast -> leere
## Liste; die Zugehörigkeit kommt allein aus `SkillData.branch`.
func get_branch(branch: StringName) -> Array[SkillData]:
	var out: Array[SkillData] = []
	for data in _ordered:
		if data.branch == branch:
			out.append(data)
	return out


## Die Äste, die im geladenen Katalog **tatsächlich vorkommen**, in
## `BRANCH_ORDER`-Reihenfolge (HT-160). Grundlage der Reiter: ein neuer Ast in
## den Daten bekommt seinen Reiter, ohne dass die UI etwas davon wissen muss.
func get_branches() -> Array[StringName]:
	var seen: Dictionary = {}
	var out: Array[StringName] = []
	for data in _ordered:
		if seen.has(data.branch):
			continue
		seen[data.branch] = true
		out.append(data.branch)
	return out


## Platz jedes Skills im Baum-Raster: id -> `Vector2i(spalte, zeile)` (HT-143).
## Bequemer Zugriff auf `layout_slots()` mit dem eigenen Katalog – die UI muss
## den nicht kennen.
func get_layout_slots() -> Dictionary:
	return layout_slots(_ordered, _by_id)


## Dasselbe für eine **Teilmenge** der Skills (HT-160): ein Kategorie-Reiter legt
## nur seinen eigenen Ast aus. Die Tiefe bleibt dabei die im Gesamtbaum – ein
## Skill, dessen Voraussetzung in einem anderen Ast liegt, rückt also nicht
## künstlich nach vorn und behält seinen Platz in der Kette.
func get_layout_slots_for(skills: Array) -> Dictionary:
	return layout_slots(skills, _by_id)


## SkillData zu einer id oder `null`, wenn unbekannt.
func get_data(id: StringName) -> SkillData:
	return _by_id.get(id) as SkillData


## Tiefe eines Skills im Baum (HT-140). Bequemer Zugriff auf `depth_of()` mit
## dem eigenen Katalog – Aufrufer müssen ihn nicht durchreichen.
func get_depth(id: StringName) -> int:
	return depth_of(id, _by_id)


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
## eine exklusive Entscheidung gesperrt, Voraussetzungen erfüllt, Ressourcen
## reichen aus – und, falls es ein Forschungsprojekt ist, ist noch ein
## Forschungsplatz frei (HT-164).
func can_purchase(id: StringName) -> bool:
	if is_purchased(id) or is_researching(id) or is_blocked(id):
		return false
	if not (requirements_met(id) and can_afford(id)):
		return false
	return has_free_research_slot(id)


## Gleichzeitig mögliche Forschungsprojekte (HT-164): der Sockel plus die
## Plätze, die gekaufte Skills dazugeben.
func research_slots() -> int:
	return RESEARCH_SLOTS_BASE + int(effect_total(SkillEffects.RESEARCH_SLOTS))


## Ist für `id` noch ein Forschungsplatz frei? Skills ohne Laufzeit brauchen
## keinen – sie wirken sofort und belegen nichts.
func has_free_research_slot(id: StringName) -> bool:
	var data := get_data(id)
	if data == null or research_duration(data) <= 0.0:
		return true
	return _research.size() < research_slots()


## Tatsächliche Laufzeit eines Forschungsprojekts (HT-164): die Grundlaufzeit aus
## den Daten, gedrückt um `research_time_multiplier` und nie unter
## `RESEARCH_TIME_FACTOR_MIN` der Grundlaufzeit. Ein Skill ohne Laufzeit bleibt
## bei 0 – kein Tempo-Skill macht daraus ein Projekt.
func research_duration(data: SkillData) -> float:
	if data == null or data.research_time <= 0.0:
		return 0.0
	var factor: float = clampf(
		effect_multiplier(SkillEffects.RESEARCH_TIME_MULTIPLIER),
		RESEARCH_TIME_FACTOR_MIN,
		1.0
	)
	return data.research_time * factor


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
	# Alles erfüllt und bezahlbar, nur die Forschungsplätze sind belegt: das ist
	# kein „gesperrt", sondern ein „gleich" – und muss sich auf der Karte auch so
	# lesen (HT-162).
	if requirements_met(id) and can_afford(id) and not has_free_research_slot(id):
		return Status.BUSY
	return Status.LOCKED


## Kauft `id`, wenn möglich: zieht Wissen und Geld ab und macht den Skill
## wirksam. Hat er eine `research_time` (HT-142), startet stattdessen ein
## Forschungsprojekt – bezahlt ist es sofort, wirksam erst nach Ablauf. Gibt
## `true` bei Erfolg zurück, `false` (ohne jede Änderung) sonst.
func purchase(id: StringName) -> bool:
	if not can_purchase(id):
		purchase_blocked.emit(id)
		return false

	var data := get_data(id)
	if not _progression.spend_knowledge(data.cost_knowledge):
		purchase_blocked.emit(id)
		return false
	if not _economy.spend(data.cost_money):
		# Wissen zurückbuchen: der can_purchase-Check oben schließt das
		# eigentlich aus, ein sauberer Rollback ist aber billiger als eine
		# verletzte Invariante.
		_progression.earn_knowledge(data.cost_knowledge)
		purchase_blocked.emit(id)
		return false

	var duration: float = research_duration(data)
	if duration > 0.0:
		_research[id] = Time.get_unix_time_from_system() + duration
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
	return progress_from_remaining(research_remaining_seconds(id), research_duration(data))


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
	# Erst den Effekt anwenden, dann erstatten: ein Skill, der die Erstattung
	# selbst einführt, gilt damit schon für sein eigenes Projekt.
	_apply_effect(data)
	_refund_research(data)
	research_completed.emit(id)
	skill_purchased.emit(id)
	_show_completion_toast(data)


## Zahlt einen Teil der Geldkosten eines abgeschlossenen Projekts zurück
## (HT-164, `research_refund`). Ohne den Skill passiert nichts.
func _refund_research(data: SkillData) -> void:
	var share: float = effect_total(SkillEffects.RESEARCH_REFUND)
	if share <= 0.0 or data.cost_money <= 0.0:
		return
	_economy.earn(data.cost_money * share)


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
	# Zielsysteme auf den Stand ohne Skills zurücksetzen. Bewusst nicht hart auf
	# 1.0: seit HT-132 kann eine zweite Quelle (Großprojekte) denselben
	# Multiplikator heben, und die dürfte ein Spielstand-Ladevorgang des
	# Skill-Baums nicht mit abräumen.
	StateEffects.push_multipliers()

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

	# Beim Laden können Effekte auch **verschwunden** sein (anderer Spielstand,
	# neues Spiel). Ein Reset-Signal mit leerem Schlüssel heißt „alles neu
	# bewerten" – sonst behielte ein Fach-Manager den Wert des vorigen Stands.
	effect_changed.emit(&"")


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


# --- Aktive Effekte (HT-165) ------------------------------------------------
# Dieser Manager ist die **einzige** Quelle der aktiven Modifikatoren. Die
# Fach-Manager fragen hier nach, statt selbst über gekaufte Skills zu laufen –
# so gibt es je Effekt genau eine Summe und genau eine Auswertungsstelle.

## Die Modifikator-Buchhaltung dieser Quelle. `StateEffects` legt sie mit der der
## Großprojekte zusammen (HT-132) – die Fach-Manager fragen dort, nicht hier.
func get_effect_totals() -> EffectTotals:
	return _effect_totals


## Summe aller `effect_value` eines Effekt-Typs über die wirksamen Skills.
## `target` grenzt auf einen Gebäude-Typ ein (z. B. &"office" bei
## `cluster_income_bonus`); der Standard &"" ist der staatsweite Eintrag.
## Nichts gekauft -> 0.0, der Aufrufer muss also nichts prüfen.
func effect_total(effect_type: StringName, target: StringName = &"") -> float:
	return _effect_totals.total(effect_type, target)


## Dieselbe Summe als Multiplikator (`1.0 + Summe`) – die Form, in der die
## Fach-Manager sie meist brauchen. Nichts gekauft -> exakt 1.0.
func effect_multiplier(effect_type: StringName, target: StringName = &"") -> float:
	return 1.0 + effect_total(effect_type, target)


## Ist dieser Effekt überhaupt aktiv? Für Effekte, deren Wirkung im Vorhandensein
## steckt (`SkillEffects.KIND_FLAG`) – dort steht der Wert nur als 1.0 in den
## Daten, damit „vorhanden" und „Summe > 0" dasselbe bedeuten.
func has_effect(effect_type: StringName, target: StringName = &"") -> bool:
	return effect_total(effect_type, target) > 0.0


## Alle Gebäude-Typen, für die ein zielgerichteter Effekt gerade aktiv ist
## (HT-165). Leere Liste, wenn kein Skill dieses Typs gekauft ist.
func effect_targets(effect_type: StringName) -> Array:
	return _effect_totals.targets(effect_type)


## Zusätzliche Wirkungsweite je Gebäude-Typ (HT-165, `synergy_range_bonus`):
## Gebäude-id -> zusätzliche Zellen. Leeres Dictionary, solange kein solcher
## Skill wirkt. Direkt in der Form, die `SynergyCatalog` erwartet – so muss
## keiner der beiden Fach-Manager sie selbst zusammenbauen.
func range_bonus_by_building() -> Dictionary:
	return _effect_totals.cells_by_target(SkillEffects.SYNERGY_RANGE_BONUS)


# --- Empfehlung (HT-163) ----------------------------------------------------

## Was der Spieler als Nächstes kaufen sollte, als fertige Auskunft fürs UI:
##   `id`                – der empfohlene Skill (&"" wenn es keinen gibt)
##   `affordable`        – reicht die Kasse dafür jetzt?
##   `missing_knowledge` – wie viel Wissen noch fehlt (0, wenn es reicht)
##   `missing_money`     – wie viel Geld noch fehlt (0, wenn es reicht)
##
## Die Regel: unter allen Skills, deren Voraussetzungen erfüllt sind, gewinnt der
## **günstigste** aus dem Ast, dessen Kennwert dem Staat gerade am meisten fehlt.
## Ist dort nichts offen, entscheidet allein der Preis. Bezahlbare Skills haben
## Vorrang vor unbezahlbaren – erst wenn gar nichts bezahlbar ist, nennt die
## Empfehlung das nächstliegende Ziel samt Fehlbetrag (HT-163).
func recommendation() -> Dictionary:
	var open: Array[SkillData] = []
	for data in _ordered:
		if is_purchased(data.id) or is_researching(data.id) or is_blocked(data.id):
			continue
		if requirements_met(data.id):
			open.append(data)

	if open.is_empty():
		return {"id": &"", "affordable": false, "missing_knowledge": 0.0, "missing_money": 0.0}

	var weakest: StringName = weakest_branch(current_rates(), RECOMMENDATION_REFERENCE)

	var affordable: Array[SkillData] = []
	for data in open:
		if can_afford(data.id):
			affordable.append(data)

	var pick := cheapest_skill(affordable if not affordable.is_empty() else open, weakest)
	if pick == null:
		return {"id": &"", "affordable": false, "missing_knowledge": 0.0, "missing_money": 0.0}

	return {
		"id": pick.id,
		"affordable": not affordable.is_empty(),
		"missing_knowledge": maxf(pick.cost_knowledge - _game_knowledge(), 0.0),
		"missing_money": maxf(pick.cost_money - _game_money(), 0.0),
	}


## Die aktuellen Raten des Staates je Ast – Grundlage der Empfehlung. Getrennt
## gehalten, damit `weakest_branch()` ohne Autoloads geprüft werden kann.
func current_rates() -> Dictionary:
	return {
		&"economy": _economy.get_total_income_per_minute(),
		&"knowledge": _progression.knowledge_per_minute,
		&"population": _population.get_growth_rate_per_minute(),
	}


func _game_knowledge() -> float:
	var state := get_node_or_null("/root/GameManager") as GameState
	return state.knowledge if state != null else 0.0


func _game_money() -> float:
	var state := get_node_or_null("/root/GameManager") as GameState
	return state.money if state != null else 0.0


func _apply_effect(data: SkillData) -> void:
	if not SkillEffects.is_known(data.effect_type):
		push_warning(
			"SkillLedger: '%s' nennt den unbekannten effect_type '%s' – der Skill bleibt wirkungslos."
				% [data.id, data.effect_type]
		)
		return
	if data.effect_type.is_empty():
		return
	if SkillEffects.needs_target(data.effect_type) and data.effect_target == &"":
		push_warning(
			"SkillLedger: '%s' braucht ein effect_target für '%s' – der Skill bleibt wirkungslos."
				% [data.id, data.effect_type]
		)
		return

	_effect_totals.add(data.effect_type, data.effect_target, data.effect_value)

	StateEffects.push_multipliers()
	effect_changed.emit(data.effect_type)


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


## Anzeigename eines Astes (HT-160). Ein Ast ohne Eintrag in `BRANCH_LABELS`
## zeigt seinen Schlüssel – ein fehlendes Label soll auffallen, nicht verschwinden.
static func branch_label(branch: StringName) -> String:
	return String(BRANCH_LABELS.get(branch, String(branch)))


## Icon-Schlüssel eines Astes (HT-160), sonst das allgemeine Skill-Icon.
static func branch_icon(branch: StringName) -> StringName:
	return StringName(BRANCH_ICONS.get(branch, &"skills"))


# --- Reine Helfer: Empfehlung (HT-163) --------------------------------------

## Der Ast, dessen Kennwert am weitesten hinter seinem Richtwert zurückliegt.
## `rates` und `references` sind Ast -> Zahl. Verglichen wird der **Anteil**
## `rate / reference`, weil Geld, Wissen und Einwohner pro Minute sonst nicht
## vergleichbar wären. Ein Richtwert <= 0 wird übersprungen (kaputte
## Konfiguration), eine leere Schnittmenge liefert &"".
static func weakest_branch(rates: Dictionary, references: Dictionary) -> StringName:
	var worst: StringName = &""
	var worst_share: float = INF
	for branch in references:
		var reference: float = float(references[branch])
		if reference <= 0.0 or not rates.has(branch):
			continue
		var share: float = float(rates[branch]) / reference
		if share < worst_share:
			worst_share = share
			worst = branch
	return worst


## Der günstigste Skill aus `candidates`, bei Gleichstand der aus
## `preferred_branch`. Preis heißt hier: Wissen zuerst, Geld als Stichentscheid –
## Wissen ist die Währung des Baums, Geld nur seine Nebenbedingung.
##
## Skills aus dem bevorzugten Ast gewinnen **vor** dem Preis: die Empfehlung soll
## dem Staat das geben, was ihm fehlt, und nicht das Billigste überhaupt.
## `null`, wenn die Liste leer ist.
static func cheapest_skill(candidates: Array, preferred_branch: StringName) -> SkillData:
	var best: SkillData = null
	for data in candidates:
		if best == null or _is_better_recommendation(data, best, preferred_branch):
			best = data
	return best


## Ist `data` die bessere Empfehlung als `best`? Erst der bevorzugte Ast, dann
## die Wissenskosten, dann die Geldkosten, zuletzt die id – damit die Auswahl bei
## völlig gleichwertigen Karten trotzdem bei jedem Aufruf dieselbe ist.
static func _is_better_recommendation(
	data: SkillData, best: SkillData, preferred_branch: StringName
) -> bool:
	var data_preferred: bool = data.branch == preferred_branch
	var best_preferred: bool = best.branch == preferred_branch
	if data_preferred != best_preferred:
		return data_preferred
	if not is_equal_approx(data.cost_knowledge, best.cost_knowledge):
		return data.cost_knowledge < best.cost_knowledge
	if not is_equal_approx(data.cost_money, best.cost_money):
		return data.cost_money < best.cost_money
	return String(data.id) < String(best.id)


# --- Reine Helfer: Kostenkurve (HT-166) -------------------------------------
# Die Formel, nach der jeder Skill seinen Preis bekommt. Bewusst statisch und
# ohne Katalog-Zugriff: der Balancing-Test rechnet damit gegen die `.tres`, und
# die Doku-Tabelle in `Docs/Systeme.md` ist nichts als ihre Ausgabe.

## Wissenskosten eines Skills auf `depth`: `COST_KNOWLEDGE_BASE` mal
## `COST_KNOWLEDGE_GROWTH` hoch der Tiefe, auf 10 gerundet – runde Preise lesen
## sich auf der Karte besser als 553.
static func cost_knowledge_for_depth(depth: int) -> float:
	var raw: float = COST_KNOWLEDGE_BASE * pow(COST_KNOWLEDGE_GROWTH, float(maxi(depth, 0)))
	return round_to_ten(raw)


## Geldkosten eines Skills auf `depth`: ein festes Vielfaches der Wissenskosten,
## erst ab `COST_MONEY_FROM_DEPTH`. Die erste Stufe kostet nur Wissen.
static func cost_money_for_depth(depth: int) -> float:
	if depth < COST_MONEY_FROM_DEPTH:
		return 0.0
	return round_to_ten(cost_knowledge_for_depth(depth) * COST_MONEY_PER_KNOWLEDGE)


## Laufzeit eines Skills auf `depth` in Sekunden (HT-142 × HT-166): 0 bis
## `RESEARCH_FROM_DEPTH`, darüber linear steigend und bei
## `RESEARCH_SECONDS_MAX` gedeckelt.
static func research_time_for_depth(depth: int) -> float:
	if depth < RESEARCH_FROM_DEPTH:
		return 0.0
	var extra: float = float(depth - RESEARCH_FROM_DEPTH) * RESEARCH_SECONDS_PER_DEPTH
	return minf(RESEARCH_SECONDS_BASE + extra, RESEARCH_SECONDS_MAX)


## Rundet auf volle Zehner. Kleinere Beträge (unter 10) bleiben unverändert,
## damit ein bewusst winziger Preis nicht auf 0 fällt.
static func round_to_ten(value: float) -> float:
	if value < 10.0:
		return value
	return round(value / 10.0) * 10.0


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
