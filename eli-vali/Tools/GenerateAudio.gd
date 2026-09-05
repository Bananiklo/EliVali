extends SceneTree
## Erzeugt die Klangbibliothek unter `Audio/` aus den Rezepten (HT-201, HT-E50).
##
## Ausführen:
##   Godot --headless --script res://Tools/GenerateAudio.gd
##
## Exit-Code 0 = alles geschrieben, 1 = mindestens eine Datei ist gescheitert.
##
## ## Wie man einen neuen Klang hinzufügt
## Eine `.tres` in den passenden Ordner unter `Data/Audio/` legen (`SFX/` für
## Einmal-Klänge, `Buildings/` für Gebäude-Stimmen, `Ambience/` fürs Klangbett,
## `Loops/` für angeheftete Schleifen, `Music/` für Musikschichten), ihr eine
## `id` und ein `recipe` geben – und dieses Werkzeug laufen lassen. Der Aufbau
## eines Rezepts steht in `Scripts/Core/Audio/ToneForge.gd`; jeder Wert darin hat
## einen Namen (`notes`, `attack`, `lowpass`, `gain`), damit ein Klang durch das
## Ändern **einer Zahl** umgestimmt werden kann.
##
## ## Warum es dieses Werkzeug gibt, obwohl das Spiel schon klingt
## Das Spiel rechnet seine Klänge zur Laufzeit (HT-E44) und braucht dafür keine
## einzige Datei. Dieses Werkzeug ändert daran nichts – es macht die Rezepte
## **anfassbar**:
##  - Man kann die Klänge anhören, ohne das Spiel zu starten, und sie in einem
##    Audio-Editor beurteilen.
##  - Eine erzeugte Datei gewinnt gegen ihr Rezept (Datei-Vorrang im
##    `AudioDirector`). Wer einen Klang von Hand nachbearbeiten will, tut das
##    also an der erzeugten Datei – ohne eine Zeile Code.
##  - Ein späterer Export kann die Dateien mitnehmen und spart sich damit die
##    Synthese beim Spielstart.
##
## **Die erzeugten `.wav` gehören nicht ins Repo.** `.gitignore` hält sie
## draußen, und das ist Absicht: sie sind reproduzierbares Ergebnis, keine
## Quelle. Die Quelle sind die Rezepte, und die sind Text. Ein knappes Dutzend
## Megabyte Schleifen einzuchecken, die jeder in zehn Sekunden neu erzeugen kann,
## wäre der teuerste Weg, dieselbe Information zu speichern.
##
## ## Zusagen dieses Werkzeugs
##  - **Deterministisch.** Jedes Rezept trägt seinen eigenen `seed`; zweimal
##    laufen lassen ergibt Byte für Byte dieselben Dateien.
##  - **Einheitliches Format.** Alles wird mono, 16 Bit und mit
##    [constant ToneForge.EXPORT_RATE] geschrieben.
##  - **Einheitliche Lautheit.** Jedes Ergebnis ist auf denselben Spitzenpegel
##    normiert; die Feinabstimmung *zwischen* den Klängen läuft danach über
##    `gain_db` bzw. `base_volume_db` in der jeweiligen `.tres` und nicht über
##    zufällig unterschiedlich laute Rezepte.
##  - **Vollständige Herkunft.** `Audio/CREDITS.md` wird mitgeschrieben und
##    listet jede erzeugte Datei mit ihrem Rezept.

## Wohin die vier Sorten geschrieben werden. Dieselben vier Ordner, die der
## `AudioDirector` beim Datei-Vorrang absucht – gäbe es hier einen fünften,
## würde er ihn nie finden.
const DIR_SFX: String = "res://Audio/SFX"
const DIR_MUSIC: String = "res://Audio/Music"
const DIR_AMBIENCE: String = "res://Audio/Ambience"
const DIR_BUILDINGS: String = "res://Audio/Buildings"

## Die Herkunfts-Liste. Sie wird **erzeugt** und nicht gepflegt: eine von Hand
## geführte Liste ist genau so lange vollständig, bis jemand sie vergisst.
const CREDITS_PATH: String = "res://Audio/CREDITS.md"

## Zwischen diesen beiden Zeilen schreibt das Werkzeug; alles davor und dahinter
## ist von Hand geschriebener Text und bleibt unangetastet. So kann in derselben
## Datei die Regel stehen (Prosa) und die Tatsache (Tabelle).
const CREDITS_BEGIN: String = "<!-- GenerateAudio: Anfang -->"
const CREDITS_END: String = "<!-- GenerateAudio: Ende -->"

var _failures: int = 0

# Zeilen der Herkunfts-Tabelle, in Schreibreihenfolge.
var _rows: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	var bank := SoundBank.new()

	for directory in [DIR_SFX, DIR_MUSIC, DIR_AMBIENCE, DIR_BUILDINGS]:
		_ensure_dir(directory)

	# Einmal-Klänge und Gebäude-Stimmen: dieselbe Sorte Ressource, zwei Ordner.
	# Wohin eine Datei gehört, sagt ihre Herkunft und nicht ihr Name.
	for id in _sorted(bank.sound_ids()):
		var data: SoundData = bank.sound(id)
		var directory: String = DIR_BUILDINGS if bank.is_building_sound(id) else DIR_SFX
		_write(directory, id, ToneForge.synth(data.recipe, ToneForge.EXPORT_RATE), data.recipe)

	for layer in bank.layers():
		_write(
			DIR_MUSIC, layer.id,
			ToneForge.synth_loop(layer.recipe, ToneForge.EXPORT_RATE), layer.recipe
		)

	for layer in bank.ambience_layers():
		_write(
			DIR_AMBIENCE, layer.id,
			ToneForge.synth_loop(layer.recipe, ToneForge.EXPORT_RATE), layer.recipe
		)

	for id in _sorted(bank.loop_ids()):
		var loop: AmbienceData = bank.loop(id)
		_write(
			DIR_BUILDINGS, id,
			ToneForge.synth_loop(loop.recipe, ToneForge.EXPORT_RATE), loop.recipe
		)

	_write_credits()

	if _failures == 0:
		print("GenerateAudio: %d Dateien geschrieben." % _rows.size())
	else:
		printerr("GenerateAudio: %d Fehler." % _failures)
	quit(0 if _failures == 0 else 1)


## Schreibt einen Stream und merkt sich seine Zeile für die Herkunfts-Liste.
func _write(directory: String, id: StringName, stream: AudioStreamWAV, recipe: Dictionary) -> void:
	if stream == null:
		printerr("GenerateAudio: '%s' ergibt keinen Stream." % id)
		_failures += 1
		return

	var path: String = "%s/%s.wav" % [directory, id]
	var err: int = stream.save_to_wav(ProjectSettings.globalize_path(path))
	if err != OK:
		printerr("GenerateAudio: %s nicht schreibbar (Fehler %d)." % [path, err])
		_failures += 1
		return

	var frames: int = stream.data.size() / 2
	_rows.append("| `%s` | `%s` | selbst erzeugt (Rezept `seed = %d`) | %.2f s | %s |" % [
		path.trim_prefix("res://"),
		id,
		int(recipe.get("seed", ToneForge.DEFAULT_SEED)),
		float(frames) / float(stream.mix_rate),
		"Schleife" if stream.loop_mode != AudioStreamWAV.LOOP_DISABLED else "einmalig",
	])


## Ersetzt den erzeugten Teil von `CREDITS.md`. Fehlt die Datei oder die
## Markierung, wird das gemeldet statt stillschweigend nichts zu tun – eine
## unvollständige Herkunfts-Liste ist genau der Fehler, den HT-201 abstellen will.
func _write_credits() -> void:
	var file := FileAccess.open(CREDITS_PATH, FileAccess.READ)
	if file == null:
		printerr("GenerateAudio: %s fehlt – Herkunft nicht eingetragen." % CREDITS_PATH)
		_failures += 1
		return
	var text: String = file.get_as_text()
	file.close()

	var begin: int = text.find(CREDITS_BEGIN)
	var end: int = text.find(CREDITS_END)
	if begin < 0 or end < begin:
		printerr("GenerateAudio: Markierung in %s nicht gefunden." % CREDITS_PATH)
		_failures += 1
		return

	var table := PackedStringArray([
		CREDITS_BEGIN,
		"",
		"_Erzeugt von `Tools/GenerateAudio.gd` – nicht von Hand ändern._",
		"",
		"| Datei | id | Herkunft | Länge | Art |",
		"|---|---|---|---|---|",
	])
	table.append_array(_rows)
	table.append("")

	var merged: String = (
		text.substr(0, begin) + "\n".join(table) + text.substr(end)
	)

	var out := FileAccess.open(CREDITS_PATH, FileAccess.WRITE)
	if out == null:
		printerr("GenerateAudio: %s nicht schreibbar." % CREDITS_PATH)
		_failures += 1
		return
	out.store_string(merged)
	out.close()


func _ensure_dir(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		return
	var err: int = DirAccess.make_dir_recursive_absolute(path)
	if err != OK:
		printerr("GenerateAudio: konnte %s nicht anlegen (Fehler %d)." % [path, err])
		_failures += 1


## Stabile Reihenfolge. Ohne sie entschiede die Ordner-Reihenfolge des
## Dateisystems über die Zeilen in `CREDITS.md` – und die ist zwischen zwei
## Rechnern nicht dieselbe, was jeden Lauf zu einer Änderung machte.
func _sorted(ids: Array) -> Array:
	var names: Array = []
	for id in ids:
		names.append(String(id))
	names.sort()
	var result: Array = []
	for name in names:
		result.append(StringName(name))
	return result
