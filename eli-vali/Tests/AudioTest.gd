extends SceneTree
## Selbsttest der Klang- und Haptik-Schicht (Epic HT-E44 / HT-223 bis HT-226).
##
## Ausführen:
##   Godot --headless --script res://Tests/AudioTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Der Test braucht **kein Audiogerät**. Das ist keine Einschränkung, sondern der
## Grund, warum die Rechenteile der Klangschicht statisch und seiteneffektfrei
## gebaut sind: was man nicht hören kann, soll man wenigstens nachrechnen können.
##
## Vier Teile:
##  1. Die reinen Entscheidungen: Lautstärke-Kurve, Entprellung, Stimmenvergabe,
##     Tonhöhen-Streuung, Intensitätsstufen, Haptik-Dauern.
##  2. `ToneForge`: Format, Länge, Pegel – und der Schleifenstoß, die
##     maschinenprüfbare Fassung von „läuft nicht hörbar in eine Wiederholung".
##  3. Der Katalog: zu jedem Ereignis, das `AudioCues` auslöst, muss es eine
##     Definition geben. Ein vergessener Klang fällt hier auf und nicht im Spiel.
##  4. Die Einstellungen: die fünf neuen Schlüssel und ihre Voreinstellungen.

## Toleranz für Vergleiche von Fließkommazahlen.
const EPSILON: float = 0.001

## Größter erlaubter Sprung am Schleifenstoß, als Anteil der Vollaussteuerung.
## 2 % sind unterhalb der Hörschwelle für einen Knacks; ein sauber eingekreuzter
## Schwanz liegt deutlich darunter.
const MAX_LOOP_STEP: float = 0.02

var _failures: int = 0
var _frames: int = 0

# Erst im zweiten Frame benutzbar (siehe `_initialize`).
var _settings_store: SettingsStore
var _pause_menu: PauseMenuUI


func _initialize() -> void:
	_test_volume()
	_test_debounce()
	_test_voice_pool()
	_test_pitch()
	_test_music_layers()
	_test_haptics()
	_test_tone_forge()
	_test_loop_seam()
	_test_catalog()
	_test_settings()

	# Das Pause-Menue baut seine Oberflaeche in `_ready()`, und in einem
	# `SceneTree`-Skript laufen die `_ready`-Aufrufe erst nach `_initialize`.
	# Deshalb wird es hier nur eingehaengt und ab dem zweiten Frame geprueft --
	# dasselbe Vorgehen wie in `Tests/GameUiTest.gd`.
	_mount_pause_menu()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false

	_test_pause_menu()

	if _failures == 0:
		print("AudioTest: alle Checks bestanden.")
	else:
		printerr("AudioTest: %d Fehler." % _failures)
	quit(0 if _failures == 0 else 1)
	return true


# --- HT-223: Lautstärke ------------------------------------------------------

func _test_volume() -> void:
	# Voll aufgedreht heißt „unverändert" und nicht „lauter": ein Regler ganz
	# rechts darf den Mix nicht übersteuern.
	_check(
		absf(AudioDirector.volume_to_db(1.0)) < EPSILON,
		"volle Lautstaerke ist 0 dB"
	)
	# Monoton: leiser gedreht muss leiser werden, sonst ist der Regler kaputt.
	_check(
		AudioDirector.volume_to_db(0.5) < AudioDirector.volume_to_db(1.0),
		"halbe Lautstaerke ist leiser als volle"
	)
	_check(
		AudioDirector.volume_to_db(0.1) < AudioDirector.volume_to_db(0.5),
		"Kurve faellt durchgehend"
	)
	# Kein `-inf` in der Rechnung: das wäre in jeder Weiterverarbeitung ein
	# Sonderfall, den irgendwer vergisst.
	_check(
		AudioDirector.volume_to_db(0.0) >= AudioDirector.MIN_DB,
		"Null bleibt bei der Untergrenze und wird nicht -inf"
	)
	# Ein Regler ganz links soll wirklich stumm sein, nicht „sehr leise".
	_check(AudioDirector.is_muted(0.0), "Null gilt als stumm")
	_check(AudioDirector.is_muted(0.004), "Fast-Null gilt als stumm")
	_check(not AudioDirector.is_muted(0.05), "Leise ist nicht stumm")


# --- HT-223: Entprellung -----------------------------------------------------

func _test_debounce() -> void:
	# Der eigentliche Fall: ein Mehrfeld-Gebäude meldet sich mehrfach im selben
	# Frame und soll trotzdem einmal klingen.
	_check(not AudioDirector.should_play(120, 120), "derselbe Frame spielt nicht doppelt")
	_check(AudioDirector.should_play(119, 120), "der naechste Frame spielt wieder")
	_check(AudioDirector.should_play(-1, 0), "noch nie gespielt spielt immer")


# --- HT-223: Stimmen-Pool ----------------------------------------------------

func _test_voice_pool() -> void:
	# Freie Stimmen sind mit VOICE_FREE markiert und damit kleiner als jeder
	# echte Frame – ein Suchlauf beantwortet beide Fragen.
	var pool := PackedInt64Array([50, AudioDirector.VOICE_FREE, 30])
	_check(AudioDirector.pick_voice(pool) == 1, "eine freie Stimme gewinnt")

	# Alles belegt: die älteste wird gestohlen, nicht die erstbeste.
	var busy := PackedInt64Array([90, 40, 70])
	_check(AudioDirector.pick_voice(busy) == 1, "sonst wird die aelteste gestohlen")

	# Ein leerer Pool darf keinen Index erfinden.
	_check(AudioDirector.pick_voice(PackedInt64Array()) == -1, "leerer Pool liefert -1")


# --- HT-224: Tonhöhen-Streuung -----------------------------------------------

func _test_pitch() -> void:
	_check(absf(AudioDirector.pitch_for(null, 0.5) - 1.0) < EPSILON, "ohne Daten Tonhoehe 1.0")

	var plain := SoundData.new()
	plain.pitch = 1.2
	plain.pitch_jitter = 0.0
	_check(
		absf(AudioDirector.pitch_for(plain, 0.9) - 1.2) < EPSILON,
		"ohne Streuung bleibt die Grundstimmung"
	)

	var jittered := SoundData.new()
	jittered.pitch = 1.0
	jittered.pitch_jitter = 0.1
	# Die Streuung geht in **beide** Richtungen. Ginge sie nur nach oben, klänge
	# jede Wiederholung im Mittel höher als die Vorlage.
	_check(AudioDirector.pitch_for(jittered, 0.0) < 1.0, "Wurf 0 stimmt herunter")
	_check(AudioDirector.pitch_for(jittered, 1.0) > 1.0, "Wurf 1 stimmt herauf")
	_check(
		absf(AudioDirector.pitch_for(jittered, 0.5) - 1.0) < EPSILON,
		"Wurf in der Mitte laesst die Tonhoehe stehen"
	)
	_check(AudioDirector.pitch_for(jittered, 0.0) > 0.0, "Tonhoehe bleibt positiv")


# --- HT-225: Intensitätsstufen -----------------------------------------------

func _test_music_layers() -> void:
	var bank := SoundBank.new()
	var layers: Array[MusicLayerData] = bank.layers()
	_check(layers.size() >= 2, "es gibt mindestens zwei Musikschichten")

	# Ohne eine Schicht ab Stufe 1 startet das Spiel stumm – das wäre genau der
	# Zustand, den dieses Epic abschafft.
	var at_start := AudioDirector.layers_for_level(1, layers)
	_check(at_start.size() >= 1, "auf Stufe 1 ist mindestens eine Schicht hoerbar")

	# Die Intensität wächst mit dem Staat und schrumpft nie.
	var previous: int = at_start.size()
	for level in range(2, 11):
		var count: int = AudioDirector.layers_for_level(level, layers).size()
		_check(count >= previous, "Stufe %d hat nicht weniger Schichten als davor" % level)
		previous = count
	_check(previous > at_start.size(), "auf hoher Stufe klingt mehr als am Anfang")

	# Der Menü-Kontext ist eine echte Teilmenge – dieselbe Musik, weniger davon.
	var menu := AudioDirector.layers_for_level(10, layers, true)
	var game := AudioDirector.layers_for_level(10, layers, false)
	_check(menu.size() >= 1, "auch im Menue bleibt eine Schicht stehen")
	_check(menu.size() < game.size(), "das Menue ist ruhiger als das Spiel")
	for id in menu:
		_check(game.has(id), "Menue-Schicht '%s' kommt auch im Spiel vor" % id)

	# Alle Schichten müssen exakt gleich lang sein, sonst laufen sie im Lauf
	# einer Sitzung auseinander und die Überblendung wird zum Nebeneinander.
	var length: float = -1.0
	for layer in layers:
		var seconds: float = ToneForge.loop_seconds(layer.recipe)
		if length < 0.0:
			length = seconds
		_check(
			absf(seconds - length) < EPSILON,
			"Schicht '%s' ist so lang wie die anderen" % layer.id
		)
	_check(length > 30.0, "die Schleife ist laenger als eine halbe Minute")


# --- HT-226: Haptik ----------------------------------------------------------

func _test_haptics() -> void:
	# Das Ticket verlangt ausdrücklich unterschiedliche Längen für Erfolg und
	# Fehler – der Daumen erkennt den Unterschied schneller als das Auge den Text.
	_check(Haptics.MS_ERROR != Haptics.MS_LIGHT, "Fehler fuehlt sich anders an als Erfolg")
	_check(Haptics.MS_ERROR > Haptics.MS_MEDIUM, "Fehler ist laenger als jeder Erfolg")
	_check(Haptics.MS_LIGHT < Haptics.MS_MEDIUM, "Setzen ist kuerzer als Fertigwerden")
	_check(Haptics.MS_LIGHT > 0, "auch der kuerzeste Impuls ist spuerbar")

	# Auf dem Desktop wirkungslos **und ohne Warnung**: der Aufruf darf hier
	# einfach durchlaufen.
	_check(not Haptics.is_supported(), "Desktop meldet keine Vibration")
	Haptics.pulse(Haptics.MS_ERROR)
	Haptics.pulse(0)
	Haptics.pulse(-5)
	_check(true, "pulse() laeuft ohne Geraet fehlerfrei durch")


# --- ToneForge: Format, Länge, Pegel -----------------------------------------

func _test_tone_forge() -> void:
	var stream := ToneForge.synth({
		"seconds": 0.25,
		"layers": [{"wave": "sine", "notes": [440.0], "curve": 2.0}],
	})
	_check(stream != null, "synth liefert einen Stream")

	var frames: int = stream.data.size() / 2
	_check(
		frames == ToneForge.frame_count(0.25),
		"Rahmenzahl passt zur gewuenschten Laenge"
	)
	_check(stream.format == AudioStreamWAV.FORMAT_16_BITS, "16 Bit")
	_check(not stream.stereo, "mono")
	_check(stream.mix_rate == ToneForge.MIX_RATE, "gemeinsame Abtastrate")
	_check(stream.loop_mode == AudioStreamWAV.LOOP_DISABLED, "ein Effektklang schleift nicht")

	# Gemeinsame Lautheit: der Zielpegel ist eine Eigenschaft des Generators und
	# nicht die Summe zufällig unterschiedlich lauter Rezepte.
	var peak: float = _peak_of(stream)
	_check(
		absf(peak - ToneForge.TARGET_PEAK) < 0.02,
		"Pegel ist auf den Zielwert normiert (%.3f)" % peak
	)

	# Ein leeres Rezept ist ein Datenfehler und darf trotzdem nicht abstürzen.
	var empty := ToneForge.synth({})
	_check(empty != null, "leeres Rezept liefert einen gueltigen Stream")
	_check(_peak_of(empty) < EPSILON, "leeres Rezept ist stumm")

	# Ein zu langer Klang wird gekürzt, nicht durchgelassen. Die Warnung im
	# Testlauf ist erwartet – sie ist genau das geprüfte Verhalten.
	var long_stream := ToneForge.synth({
		"seconds": ToneForge.MAX_SFX_SECONDS * 3.0,
		"layers": [{"wave": "sine", "notes": [220.0]}],
	})
	_check(
		long_stream.data.size() / 2 <= ToneForge.frame_count(ToneForge.MAX_SFX_SECONDS),
		"ein zu langer Klang wird auf die Obergrenze gekuerzt"
	)

	# Die Quantisierung ist die Grundlage der nahtlosen Schleife: eine
	# quantisierte Frequenz vollendet in der Schleifenlänge ganze Schwingungen.
	var quantized: float = ToneForge.quantize_frequency(437.3, 2.0)
	_check(
		absf(quantized * 2.0 - roundf(quantized * 2.0)) < EPSILON,
		"quantisierte Frequenz passt in ganze Zyklen"
	)


# --- HT-225: der Schleifenstoß -----------------------------------------------

func _test_loop_seam() -> void:
	# Eine kurze Schleife mit denselben Regeln wie die echten Musikschichten –
	# eine Minute zu rechnen würde den Test um Sekunden verlängern, ohne mehr
	# zu zeigen.
	var stream := ToneForge.synth_loop({
		"bpm": 120.0,
		"bars": 1,
		"beats_per_bar": 4,
		"layers": [
			{"wave": "triangle", "notes": [220.0, 330.0], "attack": 0.05, "sustain": 0.6, "curve": 1.2},
			{"wave": "sine", "notes": [110.0], "attack": 0.05, "sustain": 0.8, "curve": 1.0},
		],
	})
	var frames: int = stream.data.size() / 2

	_check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "die Schleife ist als solche markiert")
	_check(stream.loop_begin == 0, "die Schleife beginnt am Anfang")
	_check(stream.loop_end == frames, "die Schleife endet am Ende")
	_check(
		frames == ToneForge.frame_count(2.0),
		"1 Takt zu 4 Schlaegen bei 120 BPM sind 2 Sekunden"
	)

	# Der eigentliche Punkt: der Übergang vom letzten zum ersten Sample ist
	# stetig. Ein Sprung hier ist im Spiel ein Knacken, alle zwei Minuten, für
	# immer – der Fehler, den man beim Hören zuerst überhört und dann nicht mehr.
	var first: float = _sample(stream, 0)
	var last: float = _sample(stream, frames - 1)
	_check(
		absf(first - last) <= MAX_LOOP_STEP,
		"Schleifenstoss ist stetig (Sprung %.4f)" % absf(first - last)
	)


# --- HT-224: Vollzähligkeit des Klang-Sets -----------------------------------

func _test_catalog() -> void:
	var bank := SoundBank.new()

	# Jedes Ereignis, das `AudioCues` auslöst, braucht eine Definition. Ohne
	# diese Prüfung fällt ein vergessener Klang erst im Spiel auf – als Stille,
	# die niemand als Fehler erkennt.
	for id in AudioCueBoard.CATALOG:
		_check(bank.has_sound(id), "Klang '%s' ist im Katalog" % id)

	# Genau die Ereignisse, die man auch im Daumen spüren soll: die eigene
	# Handlung (setzen), ihr Ergebnis (Ausbau), ihr Ausbleiben (blockiert) und
	# die drei Höhepunkte. Alles andere vibriert nicht – eine Vibration je Klick
	# wäre keine Rückmeldung mehr, sondern ein Dauerzustand.
	var haptic_ids: Array[StringName] = [
		AudioCueBoard.SFX_BUILD_PLACE,
		AudioCueBoard.SFX_UPGRADE_DONE,
		AudioCueBoard.SFX_BLOCKED,
		AudioCueBoard.SFX_LEVEL_UP,
		AudioCueBoard.SFX_WONDER_START,
		AudioCueBoard.SFX_WONDER_DONE,
	]

	for id in bank.sound_ids():
		var data: SoundData = bank.sound(id)
		_check(data.bus == "SFX" or data.bus == "UI", "'%s' liegt auf einem gueltigen Bus" % id)
		_check(data.pitch_jitter >= 0.0 and data.pitch_jitter <= 0.25, "'%s': Streuung im Rahmen" % id)
		_check(not data.recipe.is_empty(), "'%s' hat ein Rezept" % id)

		var seconds: float = float(data.recipe.get("seconds", 0.0))
		_check(
			seconds > 0.0 and seconds <= ToneForge.MAX_SFX_SECONDS,
			"'%s' ist nicht laenger als noetig (%.2f s)" % [id, seconds]
		)

		# Die Haptik hängt an denselben Daten wie der Klang – genau die vier
		# Ereignisse aus dem Ticket vibrieren, und sonst keines.
		if haptic_ids.has(id):
			_check(data.haptic_ms > 0, "'%s' vibriert" % id)
		else:
			_check(data.haptic_ms == 0, "'%s' vibriert nicht" % id)

	# Der Fehlerklang ist die halbe Miete des Tickets: er muss sich vom Erfolg
	# unterscheiden, ohne unangenehm zu sein. Nachprüfbar ist davon, dass er
	# leiser ist als der Erfolgsklang und eine eigene Vibration hat.
	var blocked: SoundData = bank.sound(AudioCueBoard.SFX_BLOCKED)
	var placed: SoundData = bank.sound(AudioCueBoard.SFX_BUILD_PLACE)
	_check(blocked != null and placed != null, "Fehler- und Erfolgsklang gibt es beide")
	if blocked != null and placed != null:
		_check(blocked.gain_db < placed.gain_db, "der Fehlerklang ist zurueckgenommen")
		_check(blocked.haptic_ms > placed.haptic_ms, "der Fehler fuehlt sich laenger an")

	# Der Bau-Klang ist der häufigste im Spiel: ohne Streuung klängen zehn
	# Häuser hintereinander wie zehnmal dieselbe Datei.
	_check(placed != null and placed.pitch_jitter > 0.0, "der Bau-Klang streut in der Tonhoehe")


# --- HT-223 / HT-226: Einstellungen ------------------------------------------

func _test_settings() -> void:
	var defaults: Dictionary = SettingsStore.defaults()
	var keys: Array[StringName] = [
		SettingsStore.KEY_VOLUME_MASTER,
		SettingsStore.KEY_VOLUME_MUSIC,
		SettingsStore.KEY_VOLUME_SFX,
		SettingsStore.KEY_VOLUME_UI,
		SettingsStore.KEY_VOLUME_AMBIENCE,
		SettingsStore.KEY_HAPTICS,
		SettingsStore.KEY_WORLD_SOUNDS,
	]
	for key in keys:
		_check(defaults.has(String(key)), "'%s' steht in den Voreinstellungen" % key)

	# Voreinstellung an: die Gebäude-Geräusche sind der Grund, warum ein Viertel
	# nach Viertel klingt – wer sie nicht will, schaltet sie ab (HT-208).
	_check(
		defaults[String(SettingsStore.KEY_WORLD_SOUNDS)] == true,
		"Gebaeude-Geraeusche sind voreingestellt an"
	)

	for key in keys.slice(0, 5):
		var value: float = float(defaults[String(key)])
		_check(value > 0.0 and value <= 1.0, "'%s' startet hoerbar (%.2f)" % [key, value])

	# Voreinstellung an: die Rückmeldung im Daumen ist Bedienung, kein Effekt.
	_check(defaults[String(SettingsStore.KEY_HAPTICS)] == true, "Vibration ist voreingestellt an")

	# Eine neue Einstellung darf ein altes Einstellungs-JSON nicht entwerten.
	var merged: Dictionary = SettingsStore.merge_with_defaults({
		String(SettingsStore.KEY_QUICK_BUILD): true,
	})
	_check(
		merged.has(String(SettingsStore.KEY_VOLUME_MASTER)),
		"eine alte Datei bekommt die neuen Schluessel dazu"
	)

	# Ohne laufendes Autoload gilt „nein" – eine Animation zu zeigen ist der
	# harmlosere Fehler als eine zu unterdrücken, die jemand sehen will.
	_check(not SettingsStore.motion_reduced(), "ohne Autoload gilt reduzierte Bewegung als aus")


# --- HT-223 / HT-226: die Regler im Pause-Menü -------------------------------

## Haengt Einstellungen und Pause-Menue ein. Geprueft wird erst einen Frame
## spaeter, wenn beide ihr `_ready()` hinter sich haben.
func _mount_pause_menu() -> void:
	# Ohne `Settings`-Autoload zeigt das Menü nur einen Hinweis – also wird eines
	# von Hand gestellt. Es liest beim Start nur, geschrieben wird erst, wenn
	# jemand einen Regler anfasst.
	_settings_store = SettingsStore.new()
	_settings_store.name = "Settings"
	root.add_child(_settings_store)

	_pause_menu = load("res://Scenes/UI/PauseMenu.tscn").instantiate() as PauseMenuUI
	if _pause_menu != null:
		root.add_child(_pause_menu)


func _test_pause_menu() -> void:
	var menu: PauseMenuUI = _pause_menu
	_check(menu != null, "das Pause-Menue laedt")
	if menu == null:
		return

	menu.call(&"_show_settings")

	var sliders: int = 0
	var switches: int = 0
	for node in _descendants(menu):
		if node is HSlider:
			sliders += 1
		elif node is CheckButton:
			switches += 1

	# Fünf Busse, fünf Regler: Gesamt, Musik, Effekte, Oberfläche, Umgebung.
	_check(sliders == 5, "die Einstellungen zeigen fuenf Lautstaerke-Regler (%d)" % sliders)
	# Direkt bauen, Reduzierte Bewegung, Vibration, Gebäude-Geräusche.
	_check(switches == 4, "die Einstellungen zeigen vier Schalter (%d)" % switches)

	# Der Regler steht dort, wo die Einstellung steht – nicht auf einem
	# Vorgabewert, den die UI sich selbst ausgedacht hat.
	var expected: float = float(SettingsStore.defaults()[String(SettingsStore.KEY_VOLUME_MASTER)])
	var first: HSlider = null
	for node in _descendants(menu):
		if node is HSlider:
			first = node
			break
	_check(
		first != null and absf(first.value - expected) < EPSILON,
		"der erste Regler zeigt den gespeicherten Wert"
	)


## Alle Nachfahren eines Knotens, flach.
func _descendants(node: Node) -> Array[Node]:
	var result: Array[Node] = []
	for child in node.get_children():
		result.append(child)
		result.append_array(_descendants(child))
	return result


# --- Helfer ------------------------------------------------------------------

## Ein einzelnes Sample eines 16-Bit-Mono-Streams als -1..1.
func _sample(stream: AudioStreamWAV, index: int) -> float:
	return stream.data.decode_s16(index * 2) / 32768.0


## Die größte Auslenkung eines Streams.
func _peak_of(stream: AudioStreamWAV) -> float:
	var loudest: float = 0.0
	for i in stream.data.size() / 2:
		loudest = maxf(loudest, absf(_sample(stream, i)))
	return loudest


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("  FEHLER: %s" % description)
