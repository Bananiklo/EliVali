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

## Ordner der Gebäude-Stimmen (HT-206). Ihre Definitionen sind ganz gewöhnliche
## `SoundData` und landen im selben Katalog – der Ordner trennt sie nur, damit
## man beim Suchen nicht zwischen zwanzig UI-Klängen blättern muss.
const BUILDING_DIR: String = "res://Data/Audio/Buildings"

## Ordner der Musikschichten.
const MUSIC_DIR: String = "res://Data/Audio/Music"

## Ordner des Umgebungs-Klangbetts (HT-207): Schichten, die immer laufen und
## sich nach der Einwohnerzahl mischen.
const AMBIENCE_DIR: String = "res://Data/Audio/Ambience"

## Ordner der angehefteten Schleifen (HT-202, HT-208): Baustelle und die Stimmen
## der Gebäudetypen in der Welt. Sie hängen an einem Ort, nicht am Spielstand.
const LOOP_DIR: String = "res://Data/Audio/Loops"

# id -> SoundData
var _sounds: Dictionary = {}

# Die Teilmenge davon, die aus `BUILDING_DIR` stammt. Gebraucht wird sie nur an
# einer Stelle: `Tools/GenerateAudio.gd` muss wissen, in welchen Ordner eine
# Datei gehört, und die Herkunft ist die ehrlichere Antwort darauf als ein
# Namenspräfix.
var _building_sounds: Dictionary = {}

# id -> MusicLayerData, zusätzlich in `_layers` nach `sort_order` geordnet.
var _music: Dictionary = {}
var _layers: Array[MusicLayerData] = []

# id -> AmbienceData des Klangbetts, zusätzlich geordnet in `_ambience_layers`.
var _ambience: Dictionary = {}
var _ambience_layers: Array[AmbienceData] = []

# id -> AmbienceData einer angehefteten Schleife.
var _loops: Dictionary = {}


func _init() -> void:
	reload()


## Liest beide Ordner neu ein. Ein fehlender Ordner ist eine Warnung, kein
## Fehler: das Spiel soll auch dann starten, wenn jemand die Daten verlegt hat —
## es ist dann eben stumm.
func reload() -> void:
	_sounds.clear()
	_building_sounds.clear()
	_music.clear()
	_layers.clear()
	_ambience.clear()
	_ambience_layers.clear()
	_loops.clear()

	var sfx_paths := _resource_paths(SFX_DIR)
	var building_paths := _resource_paths(BUILDING_DIR)
	sfx_paths.append_array(building_paths)
	for path in sfx_paths:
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
		if building_paths.has(path):
			_building_sounds[id] = true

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

	_load_ambience(AMBIENCE_DIR, _ambience, _ambience_layers)
	_load_ambience(LOOP_DIR, _loops, [])

	_ambience_layers.sort_custom(func(a: AmbienceData, b: AmbienceData) -> bool:
		if a.sort_order != b.sort_order:
			return a.sort_order < b.sort_order
		return String(a.id) < String(b.id)
	)


## Liest einen Ordner voller `AmbienceData` ein. Beide Sorten – Klangbett und
## angeheftete Schleifen – gehen denselben Weg; sie unterscheiden sich nur
## darin, ob sie zusätzlich in eine geordnete Liste wandern.
func _load_ambience(directory: String, into: Dictionary, ordered: Array) -> void:
	for path in _resource_paths(directory):
		var data := load(path) as AmbienceData
		if data == null:
			push_warning("SoundBank: '%s' ist keine AmbienceData – übersprungen." % path)
			continue
		var id := _id_of(data.id, path)
		data.id = id
		if into.has(id):
			push_warning("SoundBank: doppelte Schleifen-id '%s' ('%s') – übersprungen." % [id, path])
			continue
		into[id] = data
		ordered.append(data)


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


## Eine Schicht des Klangbetts (HT-207), oder `null`.
func ambience(id: StringName) -> AmbienceData:
	return _ambience.get(id) as AmbienceData


## Alle Schichten des Klangbetts, nach `sort_order` geordnet.
func ambience_layers() -> Array[AmbienceData]:
	return _ambience_layers


## Eine angeheftete Schleife (HT-202 Baustelle, HT-208 Gebäude), oder `null`.
func loop(id: StringName) -> AmbienceData:
	return _loops.get(id) as AmbienceData


## Alle ids angehefteter Schleifen. Für die Deckungs-Prüfung (HT-209).
func loop_ids() -> Array:
	return _loops.keys()


## Alle ids des Klangbetts. Für die Deckungs-Prüfung (HT-209).
func ambience_ids() -> Array:
	return _ambience.keys()


## Alle Klang-ids. Für die Vollzähligkeits-Prüfung im Test.
func sound_ids() -> Array:
	return _sounds.keys()


## Gibt es zu dieser id eine Definition?
func has_sound(id: StringName) -> bool:
	return _sounds.has(id)


## Stammt dieser Klang aus dem Gebäude-Ordner (HT-206)? Entscheidet, wohin
## `Tools/GenerateAudio.gd` die erzeugte Datei legt.
func is_building_sound(id: StringName) -> bool:
	return _building_sounds.has(id)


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
