extends Node
class_name SkillLedger
## Fach-Manager der Skill-Tree-Käufe (Säule "Progression", HT-E12).
##
## Lädt beim Start alle `SkillData`-Ressourcen aus `Data/Skills/` (gleiches
## Muster wie `BuildingCatalog`) und verwaltet, welche davon bereits gekauft
## sind. Vor jedem Kauf prüft er Voraussetzungen (`requires`) und Ressourcen
## (`knowledge`/`money`), zieht sie über `ProgressionManager`/`EconomyManager`
## ab und wendet den Effekt sofort als globalen Multiplikator auf das
## Zielsystem an: `income_multiplier` -> EconomyManager, `knowledge_multiplier`
## -> ProgressionManager, `growth_multiplier` -> PopulationManager.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager), damit andere Systeme sie typisiert über
## `get_node("/root/SkillManager") as SkillLedger` ansprechen können.

## Ordner mit den Skill-Ressourcen.
const SKILLS_DIR: String = "res://Data/Skills"

## Anzeige-Status eines Skills fürs UI (HT-43).
enum Status { LOCKED, PURCHASABLE, PURCHASED }

## Feuert, wenn ein Skill gekauft wurde. Andockpunkt fürs UI (HT-43), um die
## Liste neu zu zeichnen.
signal skill_purchased(id: StringName)

# id (StringName) -> SkillData
var _by_id: Dictionary = {}

# Alle Skills in Lade-Reihenfolge.
var _ordered: Array[SkillData] = []

# Menge der bereits gekauften ids (id -> true).
var _purchased: Dictionary = {}

# Summe der `effect_value` je `effect_type` über alle gekauften Skills.
# Grundlage der an die Ziel-Manager geschriebenen Multiplikatoren (1.0 + Summe).
var _effect_totals: Dictionary = {}

@onready var _progression: ProgressionCore = get_node("/root/ProgressionManager")
@onready var _economy: EconomyLedger = get_node("/root/EconomyManager")
@onready var _population: PopulationRegister = get_node("/root/PopulationManager")


func _ready() -> void:
	reload()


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


## Alle Skills in Anzeige-Reihenfolge (Kopie – der Aufrufer darf sie gefahrlos
## umsortieren oder filtern).
func get_all() -> Array[SkillData]:
	return _ordered.duplicate()


## SkillData zu einer id oder `null`, wenn unbekannt.
func get_data(id: StringName) -> SkillData:
	return _by_id.get(id) as SkillData


## Ist der Skill bereits gekauft?
func is_purchased(id: StringName) -> bool:
	return _purchased.has(id)


## Sind alle Voraussetzungen von `id` bereits gekauft? Unbekannte id -> false.
func requirements_met(id: StringName) -> bool:
	var data := get_data(id)
	if data == null:
		return false
	return prerequisites_met(data.requires, _purchased)


## Reichen Wissen und Geld aktuell für `id`? Unbekannte id -> false.
func can_afford(id: StringName) -> bool:
	var data := get_data(id)
	if data == null:
		return false
	return (
		_progression.can_afford_knowledge(data.cost_knowledge)
		and _economy.can_afford(data.cost_money)
	)


## Kann `id` jetzt gekauft werden: noch nicht gekauft, Voraussetzungen erfüllt
## und Ressourcen reichen aus.
func can_purchase(id: StringName) -> bool:
	if is_purchased(id):
		return false
	return requirements_met(id) and can_afford(id)


## Anzeige-Status eines Skills fürs UI (HT-43): gesperrt / kaufbar / gekauft.
func get_status(id: StringName) -> Status:
	if is_purchased(id):
		return Status.PURCHASED
	if can_purchase(id):
		return Status.PURCHASABLE
	return Status.LOCKED


## Kauft `id`, wenn möglich: zieht Wissen und Geld ab, markiert den Skill als
## gekauft und wendet seinen Effekt sofort auf das Zielsystem an. Gibt `true`
## bei Erfolg zurück, `false` (ohne jede Änderung) sonst.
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

	_purchased[id] = true
	_apply_effect(data)
	skill_purchased.emit(id)
	return true


## Setzt die gekauften Skills aus einem Spielstand (`SaveManager`). Anders als
## `purchase()` werden dabei KEINE Ressourcen abgezogen und keine
## Voraussetzungen geprüft – der Spielstand gilt als gültig. Die Effekt-Summen
## und die daraus abgeleiteten Multiplikatoren werden komplett neu aufgebaut,
## damit ein wiederholtes Laden nichts doppelt zählt.
func restore_purchased(ids: Array) -> void:
	_purchased.clear()
	_effect_totals.clear()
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
		_purchased[id] = true
		_apply_effect(data)
		skill_purchased.emit(id)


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
