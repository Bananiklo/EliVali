extends Node
class_name SynergyCatalog
## Zentraler Katalog aller Nachbarschafts-Synergien (Säule "Bauen", HT-E14).
##
## Als Autoload trägt dieser Knoten den Namen `SynergyRegistry`. Die Klasse heißt
## bewusst anders (`SynergyCatalog`), damit andere Systeme den Singleton
## typisiert über `get_node("/root/SynergyRegistry") as SynergyCatalog`
## ansprechen können, ohne von der Autoload-Reihenfolge abzuhängen (gleiches
## Muster wie `GridManager`/`GridState` und `BuildingRegistry`/`BuildingCatalog`).
##
## Beim Start werden alle `SynergyRuleData`-Ressourcen aus `Data/Synergies/`
## geladen. Der Katalog enthält keine Anwendungslogik – er liefert nur die Regeln
## und zwei reine Rechenhelfer; die eigentliche Auswertung (welche Gebäude gerade
## nebeneinander stehen, wie das auf die Zufriedenheit wirkt) macht der
## `PopulationManager` (HT-49/#65).

## Ordner mit den Synergie-Ressourcen.
const SYNERGIES_DIR: String = "res://Data/Synergies"

## Reichweite einer Synergie in Zellen ohne jeden Skill: die direkte
## Nachbarschaft. `synergy_range_bonus` (HT-165) legt darauf drauf.
const BASE_RANGE: int = 1

# id (StringName) -> SynergyRuleData
var _by_id: Dictionary = {}

# Alle Regeln in Lade-Reihenfolge.
var _ordered: Array[SynergyRuleData] = []


func _ready() -> void:
	reload()


## Lädt den Ordner neu ein. Öffentlich, damit Tests den Katalog ohne
## Autoload-Umgebung befüllen können (gleiches Muster wie `BuildingCatalog`).
func reload() -> void:
	_by_id.clear()
	_ordered.clear()

	var dir := DirAccess.open(SYNERGIES_DIR)
	if dir == null:
		push_warning("SynergyCatalog: Ordner '%s' nicht gefunden." % SYNERGIES_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [SYNERGIES_DIR, resource_name])


func _load_entry(path: String) -> void:
	var rule := load(path) as SynergyRuleData
	if rule == null:
		push_warning("SynergyCatalog: '%s' ist keine SynergyRuleData – übersprungen." % path)
		return

	var id := rule.id
	if id == &"":
		id = StringName(path.get_file().get_basename())
		push_warning("SynergyCatalog: '%s' hat keine id, nutze Dateinamen '%s'." % [path, id])
		rule.id = id

	if _by_id.has(id):
		push_warning("SynergyCatalog: doppelte id '%s' ('%s') – übersprungen." % [id, path])
		return

	if rule.type_a == &"" or rule.type_b == &"":
		push_warning("SynergyCatalog: Regel '%s' hat unvollständige Typen – übersprungen." % id)
		return

	_by_id[id] = rule
	_ordered.append(rule)


## Alle Regeln in Lade-Reihenfolge (Kopie – der Aufrufer darf sie gefahrlos
## umsortieren oder filtern).
func get_all() -> Array[SynergyRuleData]:
	return _ordered.duplicate()


## SynergyRuleData zu einer id oder `null`, wenn unbekannt.
func get_rule(id: StringName) -> SynergyRuleData:
	return _by_id.get(id) as SynergyRuleData


## Ist eine Regel mit dieser id bekannt?
func has(id: StringName) -> bool:
	return _by_id.has(id)


## Anzahl geladener Regeln.
func count() -> int:
	return _ordered.size()


## Summiert den Effekt aller passenden Regeln über eine Liste benachbarter
## Gebäudepaare. `adjacent_pairs` ist ein `Array` von `[id_x, id_y]`-Paaren
## (StringName-Gebäude-ids), jedes benachbarte Paar genau einmal. Gezählt wird
## `value` jeder Regel, deren `effect` gleich `effect_name` ist und deren beide
## Typen (ungeordnet) zum Paar passen. Ein Paar kann mehrere Regeln auslösen.
func sum_effect_for_pairs(adjacent_pairs: Array, effect_name: StringName) -> float:
	var total: float = 0.0
	for pair in adjacent_pairs:
		var id_x: StringName = pair[0]
		var id_y: StringName = pair[1]
		for rule in _ordered:
			if rule.effect == effect_name and rule.involves(id_x, id_y):
				total += rule.value
	return total


# --- Reine Helfer (statisch, seiteneffektfrei) ------------------------------

## Sammelt aus dem Grid jedes benachbarte Gebäudepaar genau einmal als
## `[id_x, id_y]` (Gebäude-ids). Standard-Reichweite ist die direkte
## Nachbarschaft; entdoppelt wird über die beiden Zellen (A–B und B–A sind
## dasselbe Paar). Knoten ohne `Building`/`BuildingData` werden übersprungen.
##
## `range_bonus` (HT-165) vergrößert die Reichweite **einzelner Gebäudetypen**:
## `{&"hospital": 1}` lässt jedes Krankenhaus eine Zelle weiter wirken. Die
## Reichweite ist damit eine Eigenschaft des ausgehenden Gebäudes – ein
## Krankenhaus erreicht ein Haus zwei Zellen weit, das Haus von sich aus aber
## nicht. Weil beide Richtungen denselben Zellen-Schlüssel ergeben, entsteht das
## Paar trotzdem nur einmal.
##
## Getrennt vom `PopulationManager` gehalten, damit die Nachbarschafts-Iteration
## an einer Stelle liegt und ohne Autoloads testbar bleibt.
static func collect_adjacent_type_pairs(grid: GridState, range_bonus: Dictionary = {}) -> Array:
	var pairs: Array = []
	var seen: Dictionary = {}

	for cell in grid.get_occupied_cells():
		var building_a := grid.get_building(cell) as Building
		# Eine frische Baustelle ist noch kein Nachbar (HT-E33): sie steht auf
		# ihren Zellen, wirkt aber noch nicht.
		if building_a == null or building_a.data == null or not building_a.is_operational():
			continue

		var radius: int = BASE_RANGE + maxi(int(range_bonus.get(building_a.data.id, 0)), 0)
		for other_cell in cells_within(cell, radius):
			var building_b := grid.get_building(other_cell) as Building
			# Ein Mehrfeld-Gebäude (Rathaus, HT-E17) ist über seine eigenen Zellen
			# sein eigener Nachbar – das ist kein Synergie-Paar.
			if building_b == null or building_b == building_a:
				continue

			var key := _cell_pair_key(cell, other_cell)
			if seen.has(key):
				continue
			seen[key] = true

			if building_b.data == null or not building_b.is_operational():
				continue
			pairs.append([building_a.data.id, building_b.data.id])

	return pairs


## Alle gültigen Zellen im Quadrat mit `radius` um `cell`, ohne `cell` selbst.
## Bei `radius == 1` ist das genau die Acht-Nachbarschaft – die Reichweiten-Boni
## aus HT-165 sind also nur eine Vergrößerung desselben Musters, keine zweite
## Nachbarschafts-Definition. Rein rechnerisch (ohne Grid-Zugriff), damit die
## Reichweite ohne Szene prüfbar ist.
static func cells_within(cell: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			if dx == 0 and dy == 0:
				continue
			var other := cell + Vector2i(dx, dy)
			if GridState.is_valid_cell(other):
				out.append(other)
	return out


## Die Nachbarschafts-Paare, die entstünden, wenn `id` auf `cell` gebaut würde
## (HT-154, Wirkungs-Vorschau). Liefert `[[id, nachbar_id], ...]` – ein Eintrag je
## belegtem Nachbarn, im selben Format wie `collect_adjacent_type_pairs()` und
## damit direkt für `sum_effect_for_pairs()` verwendbar.
##
## Rein hypothetisch: das Grid wird nicht angefasst. Eine belegte oder ungültige
## `cell` liefert eine leere Liste – dort ist ohnehin kein Bau möglich.
static func pairs_for_candidate(grid: GridState, cell: Vector2i, id: StringName) -> Array:
	var pairs: Array = []
	if not grid.is_free(cell) or id.is_empty():
		return pairs

	# Ein Mehrfeld-Nachbar (Rathaus, HT-E17) grenzt über mehrere seiner Zellen an
	# und wäre sonst mehrfach im Ergebnis – gezählt wird er wie ein Nachbar.
	var seen: Dictionary = {}
	for neighbour in grid.get_neighbours(cell, GridState.DEFAULT_NEIGHBOUR_MODE):
		if seen.has(neighbour.building):
			continue
		seen[neighbour.building] = true
		var building := neighbour.building as Building
		if building == null or building.data == null or not building.is_operational():
			continue
		pairs.append([id, building.data.id])
	return pairs


## Reihenfolge-unabhängiger Schlüssel für ein Zellenpaar (A–B == B–A).
static func _cell_pair_key(a: Vector2i, b: Vector2i) -> String:
	if a.x < b.x or (a.x == b.x and a.y <= b.y):
		return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]
	return "%d,%d|%d,%d" % [b.x, b.y, a.x, a.y]
