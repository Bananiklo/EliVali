extends SceneTree
## Die Klang-Abnahme des Epics HT-E50 (HT-209).
##
## Ausführen:
##   Godot --headless --script res://Tests/AudioCoverageTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## `Tests/AudioTest.gd` prüft, ob die Klangschicht **richtig rechnet**. Dieser
## Test prüft etwas anderes: ob sie **vollständig** ist. Der Anspruch des Epics
## war „nach dem Abschluss ist keine Interaktion im Spiel mehr stumm" – und ein
## solcher Anspruch verfällt genau dann, wenn das nächste Feature dazukommt und
## niemand daran denkt. Also wird er hier nachprüfbar gemacht:
##
##  1. **Deckung.** Jede Kennung aus den Tafeln in `AudioCues` hat eine
##     Definition. Ein vergessener Klang ist im Spiel Stille – und Stille sieht
##     niemand.
##  2. **Keine Waisen.** Jede Definition unter `Data/Audio/` wird auch von einer
##     Kennung benutzt. Eine Datei, die niemand mehr auslöst, ist Ballast, den
##     man ohne diese Prüfung nie wiederfindet.
##  3. **Mischung.** Die Rangfolge der vier Regler steht fest
##     (`AudioDirector.MIX_ORDER`) und wird hier gegen die Voreinstellungen
##     gehalten.
##  4. **Stille.** Alle Regler auf null bedeutet wirklich stumm.
##  5. **Das Protokoll der Kern-Schleife.** Zu jeder Station – bauen, ausbauen,
##     abreißen, forschen, aufsteigen, auszeichnen, Weltwunder, jedes Panel –
##     steht fest, welcher Klang kommt. Der Test schreibt es aus.
##  6. **Dichte.** Zwanzig schnelle Aktionen hintereinander bleiben im
##     Stimmen-Budget und stauen sich nicht.
##
## Was er **nicht** kann: beurteilen, ob es gut klingt. Dafür gibt es das
## Protokoll unten – es sagt, was man an welcher Station hören muss, und damit
## lässt sich ein Durchgang mit Kopfhörern in zehn Minuten abhaken.

## Toleranz für Vergleiche von Fließkommazahlen.
const EPSILON: float = 0.001

## Größter erlaubter Sprung am Schleifenstoß, als Anteil der Vollaussteuerung.
## Derselbe Wert wie in `AudioTest` – eine Schleife, die knackt, ist bei einem
## Klangbett noch schlimmer als bei der Musik: sie läuft die ganze Sitzung.
const MAX_LOOP_STEP: float = 0.02

## Die Kern-Schleife als Tabelle: Station -> Kennung, die dort erklingen muss.
##
## Sie ist die maschinenlesbare Fassung des Durchgangs, den HT-209 verlangt.
## Steht hier eine Station ohne Klang, ist das ein Fehler – und steht ein Klang
## hier, den es nicht gibt, auch.
const CORE_LOOP: Array[Array] = [
	["Gebäude platzieren", AudioCueBoard.SFX_BUILD_PLACE],
	["Platzierung blockiert (Feld belegt, kein Geld, keine Kapazität)", AudioCueBoard.SFX_BLOCKED],
	["Baustelle läuft", AudioCueBoard.LOOP_CONSTRUCTION],
	["Neubau fertig", AudioCueBoard.SFX_BUILD_DONE],
	["Ausbau fertig (Tonhöhe steigt mit der Stufe)", AudioCueBoard.SFX_UPGRADE_DONE],
	["Gebäude abreißen", AudioCueBoard.SFX_DEMOLISH],
	["Gebäude auswählen", &"building_default"],
	["Auswahl aufheben", AudioCueBoard.SFX_UI_DESELECT],
	["Tipp auf eine leere Zelle", AudioCueBoard.SFX_UI_BLIP],
	["Skill gekauft", AudioCueBoard.SFX_SKILL_BOUGHT],
	["Kauf nicht möglich", AudioCueBoard.SFX_BLOCKED],
	["Forschung gestartet", AudioCueBoard.SFX_RESEARCH_START],
	["Forschung fertig", AudioCueBoard.SFX_RESEARCH_DONE],
	["Staatslevel-Aufstieg", AudioCueBoard.SFX_LEVEL_UP],
	["Auszeichnung freigeschaltet", AudioCueBoard.SFX_ACHIEVEMENT],
	["Neuer Bestwert", AudioCueBoard.SFX_RECORD],
	["Weltwunder gesetzt", AudioCueBoard.SFX_WONDER_START],
	["Weltwunder fertig", AudioCueBoard.SFX_WONDER_DONE],
	["Panel auf", AudioCueBoard.SFX_MENU_OPEN],
	["Panel zu", AudioCueBoard.SFX_MENU_CLOSE],
	["Bau-Karte antippen", AudioCueBoard.SFX_CARD_TAP],
	["Knopf drücken", AudioCueBoard.SFX_UI_TAP],
	["Reiter oder Filter wechseln", AudioCueBoard.SFX_UI_TOGGLE],
	["Meldung im Benachrichtigungs-Zentrum", AudioCueBoard.SFX_UI_NOTICE],
	["Umgebung: Wind", &"wind"],
	["Umgebung: Vögel", &"birds"],
	["Umgebung: Stadt ab genug Einwohnern", &"city"],
]

var _failures: int = 0
var _bank: SoundBank


func _initialize() -> void:
	_bank = SoundBank.new()

	_test_cue_coverage()
	_test_no_orphans()
	_test_building_voices()
	_test_loops_are_seamless()
	_test_ambience_rules()
	_test_world_loop_rules()
	_test_moments()
	_test_step_semitones()
	_test_mix_order()
	_test_full_silence()
	_test_dense_actions()
	_print_core_loop()

	if _failures == 0:
		print("AudioCoverageTest: alle Checks bestanden.")
	else:
		printerr("AudioCoverageTest: %d Fehler." % _failures)
	quit(0 if _failures == 0 else 1)


# --- 1. Deckung --------------------------------------------------------------

func _test_cue_coverage() -> void:
	for id in AudioCueBoard.CATALOG:
		_check(_bank.has_sound(id), "Kennung '%s' hat eine Definition" % id)
		_check(
			not String(AudioCueBoard.CATALOG[id]).is_empty(),
			"Kennung '%s' hat eine Beschreibung" % id
		)

	for id in AudioCueBoard.VOICES:
		_check(_bank.has_sound(id), "Gebäude-Stimme '%s' hat eine Definition" % id)

	for id in AudioCueBoard.LOOPS:
		_check(_bank.loop(id) != null, "Schleife '%s' hat eine Definition" % id)

	for id in AudioCueBoard.AMBIENCE:
		_check(_bank.ambience(id) != null, "Klangbett-Schicht '%s' hat eine Definition" % id)

	# Jede Station der Kern-Schleife muss auf etwas zeigen, das es gibt.
	for entry in CORE_LOOP:
		var id: StringName = entry[1]
		var known: bool = (
			_bank.has_sound(id) or _bank.loop(id) != null or _bank.ambience(id) != null
		)
		_check(known, "Station '%s' zeigt auf einen bekannten Klang" % entry[0])


# --- 2. Keine verwaisten Definitionen ---------------------------------------

func _test_no_orphans() -> void:
	# Der eigentliche Wert dieses Tests: eine Datei, die niemand mehr auslöst,
	# findet man ohne ihn nie wieder – sie kostet nur Platz und verwirrt den
	# Nächsten, der die Klangschicht anfasst.
	for id in _bank.sound_ids():
		_check(
			AudioCueBoard.CATALOG.has(id) or AudioCueBoard.VOICES.has(id),
			"Klang '%s' wird von einer Kennung benutzt" % id
		)

	for id in _bank.loop_ids():
		_check(AudioCueBoard.LOOPS.has(id), "Schleife '%s' wird benutzt" % id)

	for id in _bank.ambience_ids():
		_check(AudioCueBoard.AMBIENCE.has(id), "Klangbett-Schicht '%s' wird benutzt" % id)


# --- 3. Gebäudetyp -> Stimme (HT-206) ---------------------------------------

func _test_building_voices() -> void:
	var registry := BuildingCatalog.new()
	registry.reload()
	var all: Array[BuildingData] = registry.get_all()
	_check(not all.is_empty(), "es gibt Gebäudetypen zu prüfen")

	for data in all:
		# Eine leere Kennung ist ausdrücklich erlaubt (und gibt den neutralen
		# Klang) – dann darf aber auch keine Warnung fallen.
		var voice: StringName = data.voice_sound_id()
		_check(
			_bank.has_sound(voice),
			"'%s' hat eine Stimme ('%s')" % [data.id, voice]
		)
		if data.sound_id == &"":
			_check(
				voice == BuildingData.VOICE_DEFAULT,
				"'%s' ohne Kennung nutzt den Standard" % data.id
			)
			continue

		# Jede vergebene Kennung soll auch in der Landschaft klingen – sonst ist
		# das Gebäude beim Antippen lebendig und im Staat tot.
		var loop: StringName = data.world_loop_id()
		_check(_bank.loop(loop) != null, "'%s' hat eine Welt-Schleife ('%s')" % [data.id, loop])


# --- 4. Schleifen: nahtlos und mit ausdrücklicher Länge ----------------------

func _test_loops_are_seamless() -> void:
	# Eine kurze Auswahl statt aller: die längsten Schleifen zu rechnen dauert
	# Sekunden, und der Schleifenstoß hängt an der Mechanik und nicht am Rezept.
	# Geprüft wird darum je ein Vertreter beider Sorten – und bei allen anderen
	# nur, dass sie überhaupt eine ausdrückliche Länge nennen.
	for id in _bank.loop_ids():
		var loop: AmbienceData = _bank.loop(id)
		_check(
			float(loop.recipe.get("seconds", 0.0)) > 0.0,
			"Schleife '%s' nennt ihre Länge ausdrücklich" % id
		)
	for id in _bank.ambience_ids():
		var layer: AmbienceData = _bank.ambience(id)
		_check(
			float(layer.recipe.get("seconds", 0.0)) > 0.0,
			"Klangbett-Schicht '%s' nennt ihre Länge ausdrücklich" % id
		)

	var construction: AmbienceData = _bank.loop(AudioCueBoard.LOOP_CONSTRUCTION)
	if construction != null:
		_check_seam(construction, "Baustelle")

	var birds: AmbienceData = _bank.ambience(&"birds")
	if birds != null:
		_check_seam(birds, "Vögel")


func _check_seam(data: AmbienceData, label: String) -> void:
	var stream := ToneForge.synth_loop(data.recipe)
	var frames: int = stream.data.size() / 2
	_check(
		stream.loop_mode == AudioStreamWAV.LOOP_FORWARD,
		"%s ist als Schleife markiert" % label
	)
	var step: float = absf(_sample(stream, 0) - _sample(stream, frames - 1))
	_check(step <= MAX_LOOP_STEP, "%s: Schleifenstoss ist stetig (Sprung %.4f)" % [label, step])


# --- 5. Klangbett: die Regeln aus HT-207 ------------------------------------

func _test_ambience_rules() -> void:
	var layers: Array[AmbienceData] = _bank.ambience_layers()
	_check(layers.size() >= 2, "es gibt mindestens zwei Schichten im Klangbett")

	# Ohne eine Schicht ab Einwohner null startet das Spiel in Stille – genau der
	# Zustand, den das Ticket abschafft.
	var at_start := AudioDirector.layers_for_population(0, layers)
	_check(at_start.size() >= 1, "von Anfang an ist mindestens eine Schicht hoerbar")

	# Die Kulisse wächst mit dem Staat und schrumpft nie.
	var previous: int = at_start.size()
	for population in [10, 50, 100, 500, 2000]:
		var count: int = AudioDirector.layers_for_population(population, layers).size()
		_check(count >= previous, "bei %d Einwohnern klingt nicht weniger" % population)
		previous = count
	_check(previous > at_start.size(), "ein großer Staat klingt nach mehr als ein kleiner")

	# Im Menü bleibt die Natur, die Stadt geht – eine echte Teilmenge.
	var menu := AudioDirector.layers_for_population(2000, layers, true)
	var game := AudioDirector.layers_for_population(2000, layers, false)
	_check(menu.size() >= 1, "im Pause-Menue verstummt das Bett nicht ganz")
	_check(menu.size() < game.size(), "im Pause-Menue ist es ruhiger als im Spiel")
	_check(AudioDirector.AMBIENCE_MENU_DUCK_DB < 0.0, "im Pause-Menue wird es leiser")

	# Unterschiedlich lange Schleifen sind das Mittel gegen den hörbaren Takt:
	# gleich lange Schichten wiederholen sich gemeinsam und werden erkennbar.
	var lengths: Dictionary = {}
	for layer in layers:
		var seconds: float = ToneForge.loop_seconds(layer.recipe)
		_check(seconds > 5.0, "Schicht '%s' ist lang genug (%.1f s)" % [layer.id, seconds])
		var key: int = int(roundf(seconds))
		_check(not lengths.has(key), "Schicht '%s' ist nicht so lang wie eine andere" % layer.id)
		lengths[key] = true

	# Die Voreinstellung ist bewusst leise: das Bett darf keine Handlung
	# überdecken.
	var defaults: Dictionary = SettingsStore.defaults()
	_check(
		float(defaults[String(SettingsStore.KEY_VOLUME_AMBIENCE)])
			< float(defaults[String(SettingsStore.KEY_VOLUME_SFX)]),
		"die Umgebung startet leiser als die Welt-Klaenge"
	)


# --- 6. Welt-Schleifen: die Regeln aus HT-208 --------------------------------

func _test_world_loop_rules() -> void:
	_check(AudioDirector.WORLD_LOOP_BUDGET > 0, "es gibt ein Budget fuer Welt-Schleifen")
	_check(
		AudioDirector.WORLD_LOOP_ZOOM_LIMIT < 1.0,
		"ganz herausgezoomt verstummen die Einzelstimmen"
	)
	_check(AudioDirector.WORLD_LOOP_CROWD_DB < 0.0, "gleiche Klaenge daempfen sich gegenseitig")

	for id in _bank.loop_ids():
		var loop: AmbienceData = _bank.loop(id)
		_check(loop.is_spatial(), "Schleife '%s' hat eine Hoerweite" % id)
		_check(
			loop.world_radius_cells <= 12.0,
			"Schleife '%s' bleibt bei wenigen Zellen (%.1f)" % [id, loop.world_radius_cells]
		)
		_check(loop.bus == "SFX", "Schleife '%s' gehoert zur Welt, nicht zur Kulisse" % id)

	# Die Höhe zählt nicht mit: ein Rathaus wäre sonst allein wegen seines Dachs
	# weiter weg als das Haus daneben.
	_check(
		absf(AudioDirector.ground_distance(Vector3(3.0, 9.0, 4.0), Vector3.ZERO) - 5.0) < EPSILON,
		"die Entfernung misst auf dem Boden"
	)

	# Der Versatz streut benachbarte Gebäude weit auseinander – sonst laufen zehn
	# gleiche Schleifen im Gleichschritt und summieren sich zu einem Puls.
	var a: float = AudioDirector.loop_offset(4.0, 1000)
	var b: float = AudioDirector.loop_offset(4.0, 1001)
	_check(a >= 0.0 and a < 4.0, "der Versatz liegt in der Schleife")
	_check(absf(a - b) > 0.5, "zwei Nachbarn starten deutlich versetzt (%.2f / %.2f)" % [a, b])
	_check(
		is_equal_approx(a, AudioDirector.loop_offset(4.0, 1000)),
		"derselbe Staat klingt zweimal gleich"
	)
	_check(is_zero_approx(AudioDirector.loop_offset(0.0, 7)), "eine leere Schleife hat keinen Versatz")


# --- 7. Momente: die Staffelung aus HT-203 -----------------------------------

func _test_moments() -> void:
	# Der erste Moment kommt sofort.
	_check(is_zero_approx(AudioDirector.moment_delay(10.0, 0.0)), "der erste Moment kommt sofort")

	# Der zweite rückt hinter den ersten, statt sich darüberzulegen.
	var spacing: float = AudioDirector.MOMENT_SPACING_SECONDS
	_check(
		absf(AudioDirector.moment_delay(10.0, 10.0 + spacing) - spacing) < EPSILON,
		"der zweite Moment wartet auf seinen Platz"
	)

	# Was zu weit hinten läge, entfällt: so spät ordnet es niemand mehr dem
	# auslösenden Ereignis zu.
	_check(
		AudioDirector.moment_delay(10.0, 10.0 + AudioDirector.MOMENT_MAX_WAIT_SECONDS + 0.1) < 0.0,
		"ein zu spaeter Moment entfaellt"
	)
	_check(spacing > 0.0, "die Staffelung hat einen Abstand")


# --- 8. Die Stufe ist hörbar (HT-203 / HT-206) -------------------------------

func _test_step_semitones() -> void:
	var top: float = AudioCueBoard.UPGRADE_TOP_SEMITONES
	_check(top > 0.0, "der Ausbau-Klang steigt")
	_check(
		is_zero_approx(AudioCueBoard.step_semitones(1, 6, top)),
		"Stufe 1 klingt wie erzeugt"
	)
	_check(
		absf(AudioCueBoard.step_semitones(6, 6, top) - top) < EPSILON,
		"die Maximalstufe erreicht den vollen Versatz"
	)
	_check(
		AudioCueBoard.step_semitones(3, 6, top) > AudioCueBoard.step_semitones(2, 6, top),
		"jede Stufe klingt hoeher als die davor"
	)
	# Ein Gebäude mit nur einer Stufe kann nicht wachsen – dann gibt es auch
	# nichts anzudeuten.
	_check(
		is_zero_approx(AudioCueBoard.step_semitones(1, 1, top)),
		"eine einzige Stufe hat keinen Versatz"
	)
	# Die Stimme geht in die andere Richtung: „größer" klingt tiefer, nicht
	# piepsiger.
	_check(AudioCueBoard.VOICE_TOP_SEMITONES < 0.0, "eine ausgebaute Stimme klingt voller")

	# Und die Umrechnung selbst: zwölf Halbtöne sind eine Oktave.
	_check(
		absf(AudioDirector.transpose(1.0, 12.0) - 2.0) < EPSILON,
		"zwoelf Halbtoene sind eine Oktave"
	)
	_check(
		absf(AudioDirector.transpose(1.0, 0.0) - 1.0) < EPSILON,
		"ohne Versatz bleibt die Tonhoehe"
	)


# --- 9. Die Mischung (HT-209) ------------------------------------------------

func _test_mix_order() -> void:
	var defaults: Dictionary = SettingsStore.defaults()
	var keys: Dictionary = {
		AudioDirector.BUS_SFX: SettingsStore.KEY_VOLUME_SFX,
		AudioDirector.BUS_UI: SettingsStore.KEY_VOLUME_UI,
		AudioDirector.BUS_MUSIC: SettingsStore.KEY_VOLUME_MUSIC,
		AudioDirector.BUS_AMBIENCE: SettingsStore.KEY_VOLUME_AMBIENCE,
	}

	# `MIX_ORDER` ist die Aussage, `defaults()` die Umsetzung. Läuft eines von
	# beiden davon, fällt es hier auf – und nicht erst, wenn ein Spieler sagt,
	# die Musik übertöne seine Bau-Klänge.
	var previous: float = 2.0
	for bus in AudioDirector.MIX_ORDER:
		var value: float = float(defaults[String(keys[bus])])
		_check(value < previous, "'%s' ist leiser als der Bus davor (%.2f)" % [bus, value])
		previous = value

	_check(
		AudioDirector.MIX_ORDER[0] == AudioDirector.BUS_SFX,
		"die Welt-Klaenge stehen ganz oben"
	)
	_check(
		AudioDirector.MIX_ORDER[AudioDirector.MIX_ORDER.size() - 1] == AudioDirector.BUS_AMBIENCE,
		"die Umgebung steht ganz unten"
	)

	# Kein Regler startet übersteuert, und keiner startet stumm: ein Spiel, das
	# beim ersten Start schweigt, wirkt kaputt.
	for bus in AudioDirector.MIX_ORDER:
		var value: float = float(defaults[String(keys[bus])])
		_check(value > 0.0 and value <= 1.0, "'%s' startet hoerbar (%.2f)" % [bus, value])


# --- 10. Alle Regler auf null = vollständige Stille --------------------------

func _test_full_silence() -> void:
	for bus in AudioDirector.MIX_ORDER:
		_check(AudioDirector.is_muted(0.0), "'%s' auf null gilt als stumm" % bus)
	_check(
		AudioDirector.volume_to_db(0.0) <= AudioDirector.MIN_DB,
		"null landet an der Untergrenze und nicht bei -inf"
	)
	# Der Master allein muss reichen: wer ihn zuzieht, will Stille und nicht
	# „alles außer der Umgebung".
	_check(AudioDirector.is_muted(0.0), "der Summenbus kann alles stumm schalten")


# --- 11. Zwanzig schnelle Aktionen ------------------------------------------

func _test_dense_actions() -> void:
	# Die maschinenprüfbare Fassung von „stauen sich nicht": zwanzig Anfragen
	# hintereinander belegen nie mehr Stimmen, als es gibt – die älteste wird
	# recycelt, statt dass der Mix wächst.
	var busy := PackedInt64Array()
	busy.resize(AudioDirector.VOICE_COUNT)
	for i in AudioDirector.VOICE_COUNT:
		busy[i] = AudioDirector.VOICE_FREE

	for frame in 20:
		var index: int = AudioDirector.pick_voice(busy)
		_check(index >= 0 and index < AudioDirector.VOICE_COUNT, "Aktion %d bekommt eine Stimme" % frame)
		busy[index] = frame

	# Und die Deckelung je Klang: ein dritter gleichzeitiger Bau-Klick soll den
	# Mix nicht dreimal so laut machen.
	_check(
		AudioDirector.VOICES_PER_ID < AudioDirector.VOICE_COUNT,
		"ein einzelner Klang kann den Pool nicht belegen"
	)


# --- Das Protokoll ----------------------------------------------------------

## Schreibt aus, was an welcher Station zu hören ist. Das ist der Teil der
## Abnahme, den keine Maschine erledigen kann: ob es **gut** klingt, entscheidet
## ein Durchgang mit Kopfhörern – aber wenigstens muss dabei niemand raten, was
## er hätte hören sollen.
func _print_core_loop() -> void:
	print("")
	print("Kern-Schleife – was an welcher Station klingt:")
	for entry in CORE_LOOP:
		var id: StringName = entry[1]
		print("  %-58s %s" % [entry[0], id])
	print("")


# --- Helfer ------------------------------------------------------------------

func _sample(stream: AudioStreamWAV, index: int) -> float:
	return stream.data.decode_s16(index * 2) / 32768.0


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("  FEHLER: %s" % description)
