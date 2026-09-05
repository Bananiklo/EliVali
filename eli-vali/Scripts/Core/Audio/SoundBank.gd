extends RefCounted
class_name SoundBank
## Der Katalog aller Klänge und Musikschichten (HT-224 / HT-225, Epic HT-E44).
##
## Liest `Data/Audio/SFX/` und `Data/Audio/Music/` ein und beantwortet danach die
## einzige Frage, die der `AudioDirector` an die Daten hat: „was gehört zu dieser
## id?". Gleiches Muster wie `BuildingCatalog` und `SkillLedger` — ein Ordner,
## eine `reload()`, eine Nachschlagetabelle.
##
## Bewusst ein `RefCounted` und kein Autoload: der Katalog gehört dem
## `AudioDirector` und hat außerhalb von ihm nichts zu entscheiden. Ein weiteres
## Autoload in einer bereits 24 Einträge langen Liste wäre Ballast — und Tests
## können sich so einen eigenen Katalog bauen, ohne die Spielumgebung zu starten.

## Ordner der Klang-Definitionen.
const SFX_DIR: String = "res://Data/Audio/SFX"

## Ordner der Musikschichten.
const MUSIC_DIR: String = "res://Data/Audio/Music"

# id -> SoundData
var _sounds: Dictionary = {}

# id -> MusicLayerData, zusätzlich in `_layers` nach `sort_order` geordnet.
var _music: Dictionary = {}
var _layers: Array[MusicLayerData] = []


func _init() -> void:
	reload()


## Liest beide Ordner neu ein. Ein fehlender Ordner ist eine Warnung, kein
## Fehler: das Spiel soll auch dann starten, wenn jemand die Daten verlegt hat —
## es ist dann eben stumm.
func reload() -> void:
	_sounds.clear()
	_music.clear()
	_layers.clear()

	for path in _resource_paths(SFX_DIR):
		var data := load(path) as SoundData
		if data == null:
			push_warning("SoundBank: '%s' ist keine SoundData – übersprungen." % path)
			continue
		var id := _id_of(data.id, path)
		data.id = id
		if _sounds.has(id):
			push_warning("SoundBank: doppelte Klang-id '%s' ('%s') – übersprungen." % [id, path])
			continue
		_sounds[id] = data

	for path in _resource_paths(MUSIC_DIR):
		var layer := load(path) as MusicLayerData
		if layer == null:
			push_warning("SoundBank: '%s' ist keine MusicLayerData – übersprungen." % path)
			continue
		var id := _id_of(layer.id, path)
		layer.id = id
		if _music.has(id):
			push_warning("SoundBank: doppelte Musik-id '%s' ('%s') – übersprungen." % [id, path])
			continue
		_music[id] = layer
		_layers.append(layer)

	# Stabile Reihenfolge: ohne sie entschiede die Ordner-Reihenfolge des
	# Dateisystems, und die ist zwischen zwei Rechnern nicht dieselbe.
	_layers.sort_custom(func(a: MusicLayerData, b: MusicLayerData) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return String(a.id) < String(b.id)
	)


## Klang-Definition zu einer id, oder `null`. `null` ist ein zulässiges Ergebnis
## und kein Fehler — der Direktor macht daraus eine Warnung und Stille.
func sound(id: StringName) -> SoundData:
	return _sounds.get(id) as SoundData


## Musikschicht zu einer id, oder `null`.
func music(id: StringName) -> MusicLayerData:
	return _music.get(id) as MusicLayerData


## Alle Musikschichten, nach `sort_order` geordnet.
func layers() -> Array[MusicLayerData]:
	return _layers


## Alle Klang-ids. Für die Vollzähligkeits-Prüfung im Test.
func sound_ids() -> Array:
	return _sounds.keys()


## Gibt es zu dieser id eine Definition?
func has_sound(id: StringName) -> bool:
	return _sounds.has(id)


# --- Helfer -----------------------------------------------------------------

## Alle `.tres` eines Ordners als Pfade. Der `.remap`-Schwanz kommt aus
## exportierten Builds, in denen Ressourcen umbenannt vorliegen — dieselbe
## Behandlung wie in `SkillLedger.reload()`.
func _resource_paths(directory: String) -> PackedStringArray:
	var result := PackedStringArray()
	var dir := DirAccess.open(directory)
	if dir == null:
		push_warning("SoundBank: Ordner '%s' nicht gefunden." % directory)
		return result

	for file_name in dir.get_files():
		var resource_name := file_name.trim_suffix(".remap")
		if resource_name.ends_with(".tres"):
			result.append("%s/%s" % [directory, resource_name])
	return result


## Die id einer Ressource, notfalls aus dem Dateinamen. Eine vergessene id soll
## den Katalog nicht um einen Eintrag ärmer machen, sondern auffallen.
func _id_of(declared: StringName, path: String) -> StringName:
	if declared != &"":
		return declared
	var fallback := StringName(path.get_file().get_basename().to_snake_case())
	push_warning("SoundBank: '%s' hat keine id, nutze Dateinamen '%s'." % [path, fallback])
	return fallback
