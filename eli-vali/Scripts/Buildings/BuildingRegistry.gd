extends Node
class_name BuildingCatalog
## Zentraler Katalog aller Gebäudetypen (Säule "Bauen").
##
## Als Autoload trägt dieser Knoten den Namen `BuildingRegistry`. Die Klasse
## heißt bewusst anders (`BuildingCatalog`), damit andere Systeme den Singleton
## typisiert über `get_node("/root/BuildingRegistry") as BuildingCatalog`
## ansprechen können, ohne von der Autoload-Reihenfolge abzuhängen (gleiches
## Muster wie `GridManager`/`GridState`).
##
## Beim Start werden alle `BuildingData`-Ressourcen aus `Data/Buildings/`
## geladen und über `id` bzw. als sortierte Liste bereitgestellt. Der Katalog
## enthält keine Bau-Logik.

## Ordner mit den Gebäude-Ressourcen.
const BUILDINGS_DIR: String = "res://Data/Buildings"

# id (StringName) -> BuildingData
var _by_id: Dictionary = {}

# Alle Gebäude in Menü-Reihenfolge (nach sort_order aufsteigend).
var _ordered: Array[BuildingData] = []


func _ready() -> void:
	reload()


## Lädt den Ordner neu ein. Öffentlich, damit Tests den Katalog ohne
## Autoload-Umgebung befüllen können.
func reload() -> void:
	_by_id.clear()
	_ordered.clear()

	var dir := DirAccess.open(BUILDINGS_DIR)
	if dir == null:
		push_warning("BuildingCatalog: Ordner '%s' nicht gefunden." % BUILDINGS_DIR)
		return

	for file_name in dir.get_files():
		# In exportierten Builds heißen Ressourcen "<name>.tres.remap".
		var resource_name := file_name.trim_suffix(".remap")
		if not resource_name.ends_with(".tres"):
			continue
		_load_entry("%s/%s" % [BUILDINGS_DIR, resource_name])

	_ordered.sort_custom(func(a: BuildingData, b: BuildingData) -> bool:
		return a.sort_order < b.sort_order)


func _load_entry(path: String) -> void:
	var data := load(path) as BuildingData
	if data == null:
		push_warning("BuildingCatalog: '%s' ist keine BuildingData – übersprungen." % path)
		return

	var id := data.id
	if id == &"":
		id = StringName(path.get_file().get_basename())
		push_warning("BuildingCatalog: '%s' hat keine id, nutze Dateinamen '%s'." % [path, id])
		data.id = id

	if _by_id.has(id):
		push_warning("BuildingCatalog: doppelte id '%s' ('%s') – übersprungen." % [id, path])
		return

	_by_id[id] = data
	_ordered.append(data)


## BuildingData zu einer id oder `null` (mit Warnung), wenn unbekannt.
## (`get_data` statt `get`, weil `Object.get` sonst überschrieben würde –
## gleiches Muster wie `GridState.free_cell` statt `free`.)
func get_data(id: StringName) -> BuildingData:
	var data := _by_id.get(id) as BuildingData
	if data == null:
		push_warning("BuildingCatalog: keine BuildingData mit id '%s'." % id)
	return data


## Alle Gebäudetypen in Menü-Reihenfolge (Kopie – der Aufrufer darf sie
## gefahrlos umsortieren oder filtern).
func get_all() -> Array[BuildingData]:
	return _ordered.duplicate()


## Ist ein Gebäudetyp mit dieser id bekannt?
func has(id: StringName) -> bool:
	return _by_id.has(id)


## Anzahl geladener Gebäudetypen.
func count() -> int:
	return _ordered.size()
