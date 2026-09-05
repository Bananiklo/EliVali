extends Node
class_name AudioDirector
## Zentrale Klang-Ausgabe (HT-223, Epic HT-E44).
##
## Als Autoload heißt dieser Knoten `AudioManager`; die Klasse heißt bewusst
## anders (`AudioDirector`) – gleiches Muster wie `Settings`/`SettingsStore` und
## `SaveManager`/`SaveLedger`.
##
## Der Direktor kennt **keine Spielereignisse**. Er weiß, wie ein Klang klingt,
## auf welchem Bus er landet und wie viele gleichzeitig laufen dürfen; *wann*
## etwas erklingt, entscheidet die Zuordnungstafel `AudioCues` (HT-224). Diese
## Trennung ist der Grund, warum in der UI keine `play_sfx`-Aufrufe verstreut
## liegen müssen und warum ein neuer Klang eine Datenzeile ist, kein Umbau.
##
## Vier Dinge löst er, die sonst jede Aufrufstelle einzeln lösen müsste:
##  1. **Doppelklang.** Zwei Ereignisse derselben id im selben Frame ergeben
##     einen Klang, nicht zwei – sonst klingt jeder Mehrfeld-Bau doppelt so laut
##     wie ein normaler.
##  2. **Stimmen.** Ein fester Pool aus [constant VOICE_COUNT] Stimmen; ist keine
##     frei, wird die älteste gestohlen. Zwanzig schnelle Aktionen ergeben damit
##     einen dichten Mix, aber niemals wachsende Verzerrung.
##  3. **Fehlende Klänge.** Eine unbekannte id ist eine Warnung und Stille, nie
##     ein Absturz. Dasselbe gilt für eine fehlende Audiodatei.
##  4. **Fehlende Busse.** Wenn das Bus-Layout nicht geladen wurde, legt der
##     Direktor Music/SFX/UI selbst an.
##
## **Woher der Ton kommt:** zu jeder id sucht `_stream_for()` zuerst eine Datei
## unter `res://Audio/SFX/<id>.wav|.ogg`. Gibt es sie, gewinnt sie. Sonst wird
## der Klang mit `ToneForge` gerechnet. Ein später gekaufter Klangsatz ist damit
## ein reiner Datei-Drop ohne Code-Änderung – und das Repo bleibt frei von
## Binärdaten und Fremdlizenzen.
##
## **Kopfloser Betrieb** (`--headless`, alle Tests): kein Stimmenpool, keine
## Synthese, keine Musik. `play_sfx()` ist dann ein No-op, damit ein Test weder
## Zeit noch ein Audiogerät braucht.

# --- Busse ------------------------------------------------------------------
# Vier statt einem: der Spieler soll Musik leiser drehen können, ohne die
# Rückmeldung auf seine eigenen Aktionen zu verlieren.

## Der Summenbus – existiert immer, auch ohne Bus-Layout.
const BUS_MASTER: StringName = &"Master"
## Musikschichten (HT-225).
const BUS_MUSIC: StringName = &"Music"
## Klänge der Spielwelt: bauen, abreißen, fertig werden.
const BUS_SFX: StringName = &"SFX"
## Klänge der Oberfläche: Menüs, Karten, Skills.
const BUS_UI: StringName = &"UI"

## Stimmen im Pool. 12 reicht für „zwanzig schnelle Aktionen", ohne dass der
## Mix zumatscht – darüber wird recycelt, nicht addiert.
const VOICE_COUNT: int = 12

## Wie viele Stimmen dieselbe id gleichzeitig belegen darf. Ein dritter
## gleichzeitiger Bau-Klick soll den Mix nicht dreimal so laut machen.
const VOICES_PER_ID: int = 3

## Stummschwelle: darunter wird der Bus gemutet statt auf -inf dB gezogen.
## Ein Regler ganz links soll wirklich stumm sein und nicht „sehr leise".
const MUTE_THRESHOLD: float = 0.005

## Untergrenze der dB-Umrechnung. -60 dB ist praktisch unhörbar, und ein
## endlicher Wert erspart jeder Rechnung damit den Sonderfall `-inf`.
const MIN_DB: float = -60.0

## Ordner des Datei-Vorrangs. Existiert `res://Audio/SFX/<id>.wav`, gewinnt sie
## gegen jedes Rezept.
const SFX_DIR: String = "res://Audio/SFX/"
const MUSIC_DIR: String = "res://Audio/Music/"

## Endungen, die der Datei-Vorrang akzeptiert – in dieser Reihenfolge.
const FILE_EXTENSIONS: Array[String] = [".wav", ".ogg"]

## Markierung einer freien Stimme in `_voice_since`. Kleiner als jeder echte
## Frame, damit [method pick_voice] mit einem einzigen Minimum-Suchlauf sowohl
## „nimm eine freie" als auch „stiehl die älteste" beantwortet.
const VOICE_FREE: int = -1

# --- Musik (HT-225) ---------------------------------------------------------

## Dauer jeder Überblendung zwischen zwei Intensitätsstufen.
##
## Bewusst lang. Das Ticket verlangt „Wechsel per Überblendung, nie als Schnitt";
## bei einer halben Sekunde wäre das formal erfüllt und trotzdem ein Ereignis.
## Bei zweieinhalb bemerkt der Spieler nicht den Wechsel, sondern nur, dass es
## irgendwann voller klingt – und genau das ist gemeint.
const MUSIC_FADE_SECONDS: float = 2.5

## Der Stapel richtet sich nach dem Spielgeschehen.
const CONTEXT_GAME: StringName = &"game"

## Pause-Menü und Startbildschirm: nur die Grundfläche, gedämpft.
const CONTEXT_MENU: StringName = &"menu"

## Wie viel leiser die Musik im Menü-Kontext wird.
const MENU_DUCK_DB: float = -6.0

## Grenzfrequenz des Musik-Tiefpasses im Spiel – über dem Hörbaren, also ohne
## Wirkung. Muss zu `Tools/BuildAudioBuses.gd` passen.
const MUSIC_LOWPASS_OPEN_HZ: float = 20000.0

## Grenzfrequenz im Menü. Dieselbe Fläche, aber hinter Glas: das ist der
## Unterschied zwischen „leiser gedreht" und „im Nebenraum".
const MUSIC_LOWPASS_MENU_HZ: float = 900.0

# Der Stimmenpool. Parallele Arrays statt einer Dictionary-Liste: der Pool wird
# bei jedem Klang durchlaufen, und das ist die Form, die dabei nichts anlegt.
var _voices: Array[AudioStreamPlayer] = []
var _voice_since: PackedInt64Array = PackedInt64Array()
var _voice_id: Array[StringName] = []

# id -> Frame, in dem sie zuletzt gespielt hat (Entprellung im selben Frame).
var _last_frame: Dictionary = {}

# id -> Zeitstempel des letzten Abspielens in Sekunden (`SoundData.retrigger_
# seconds`). Getrennt von `_last_frame`, weil das zwei verschiedene Fragen sind:
# „schon in diesem Frame?" schützt vor der Doppelmeldung, „schon vor 20 ms?"
# vor dem Rattern beim Wischen.
var _last_time: Dictionary = {}

# id -> AudioStream. Ein synthetisierter Klang wird genau einmal gerechnet.
var _streams: Dictionary = {}

# Der Katalog aus `Data/Audio/`. Kein Autoload: er gehört dem Direktor.
var _bank: SoundBank

# Bus-Name -> Index. `AudioServer.get_bus_index()` ist eine lineare Suche über
# Strings; bei zwanzig Klängen pro Sekunde ist das unnötige Arbeit.
var _bus_index: Dictionary = {}

# Solange gesetzt, bleibt alles stumm (Ladevorgang, siehe `set_suspended`).
var _suspended: bool = false

# Ohne Bildschirm gibt es kein Audiogerät – und in den Tests soll es auch keins
# geben.
var _headless: bool = false

# --- Musik (HT-225) ---------------------------------------------------------
# Kein Stück, das gewechselt wird, sondern ein Stapel: alle Schichten laufen von
# Anfang an gleichzeitig und synchron, die Intensität ist ihre Lautstärke.

# id -> AudioStreamPlayer, alle gleichzeitig gestartet.
var _music_players: Dictionary = {}

# id -> laufender Lautstärke-Tween, damit zwei schnelle Wechsel sich nicht
# gegenseitig überfahren.
var _music_tweens: Dictionary = {}

# Das Staatslevel, nach dem sich der Stapel gerade richtet.
var _music_level: int = 1

# `CONTEXT_GAME` oder `CONTEXT_MENU`.
var _music_context: StringName = CONTEXT_GAME

# Schichten, die `play_music()` von Hand erzwungen hat – zusätzlich zu denen,
# die das Staatslevel ohnehin freigibt.
var _forced_layers: Dictionary = {}

# Läuft der Stapel schon? `start_music()` ist damit gefahrlos mehrfach aufrufbar.
var _music_started: bool = false

# id -> fertiger Stream. Wird vom Arbeitsfaden gefüllt und erst danach vom
# Hauptfaden gelesen – die beiden fassen es nie gleichzeitig an.
var _music_streams: Dictionary = {}

# Schichten, die der Arbeitsfaden noch rechnen muss.
var _pending_layers: Array[MusicLayerData] = []

# Kennung der laufenden Synthese-Aufgabe, `-1` = keine.
var _music_task: int = -1


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält: dort werden die
	# Lautstärke-Regler bedient, und ein Menü-Klang im pausierten Spiel ist
	# ausdrücklich erwünscht.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"

	_ensure_buses()
	_apply_all_volumes()

	# Der Katalog wird auch kopflos geladen: er ist reines Lesen von `.tres` und
	# ist das, was `Tests/AudioTest.gd` auf Vollzähligkeit prüft.
	_bank = SoundBank.new()

	var settings := _settings()
	if settings != null:
		settings.changed.connect(_on_setting_changed)

	if _headless:
		return

	_build_voices()


# --- Abspielen --------------------------------------------------------------

## Spielt den Klang `id`. Unbekannte ids, ein laufender Ladevorgang und der
## kopflose Betrieb sind kein Fehler, sondern schlicht Stille.
##
## Mehrfach im selben Frame gerufen erklingt der Klang **einmal** – das ist die
## Entprellung aus HT-223 und schützt später zugleich die Vibration (HT-226),
## die am selben Weg hängt.
func play_sfx(id: StringName) -> void:
	if _headless or _suspended or id.is_empty():
		return

	var now: int = Engine.get_process_frames()
	if not should_play(int(_last_frame.get(id, -1)), now):
		return

	var data: SoundData = _sound_data(id)

	# Wiederhol-Sperre über Zeit (Wischen über die Bau-Leiste). Die Frame-Regel
	# oben greift hier nicht: die Tipp-Ereignisse kommen über viele Frames.
	var seconds: float = Time.get_ticks_msec() / 1000.0
	if data != null and data.retrigger_seconds > 0.0:
		if seconds - float(_last_time.get(id, -1000.0)) < data.retrigger_seconds:
			return

	var stream: AudioStream = _stream_for(id)
	if stream == null:
		push_warning("AudioDirector: Klang '%s' unbekannt – bleibt stumm." % id)
		return

	if _voices_of(id) >= VOICES_PER_ID:
		return

	var index: int = pick_voice(_voice_since)
	if index < 0:
		return

	_last_frame[id] = now
	_last_time[id] = seconds
	_voice_since[index] = now
	_voice_id[index] = id

	var voice: AudioStreamPlayer = _voices[index]
	voice.bus = String(_bus_for(id))
	voice.stream = stream
	voice.volume_db = data.gain_db if data != null else 0.0
	voice.pitch_scale = pitch_for(data, randf())
	voice.play()

	# Die Vibration hängt am Klang und nicht an einem zweiten Satz Signale
	# (HT-226): so steht die Liste der Ereignisse, die sich „anfühlen" sollen,
	# genau einmal im Projekt – und die Entprellung oben schützt beides.
	if data != null:
		Haptics.pulse(data.haptic_ms)


## Startet den Musikstapel: alle Schichten laufen ab dann **gleichzeitig und
## synchron**, hörbar sind nur die, die das aktuelle Staatslevel freigibt
## (HT-225).
##
## **Die Musik setzt einige Sekunden nach dem Start ein**, und das ist Absicht.
## Eine Minute Klang zu rechnen kostet gemessene ~7 Sekunden – auf dem Hauptfaden
## wäre das ein eingefrorener Spielstart. Also läuft die Synthese auf einem
## Arbeitsfaden, und der Stapel wird eingehängt, wenn er fertig ist. Ein Spiel,
## das nach fünf Sekunden zu klingen beginnt, fällt niemandem auf; eines, das
## fünf Sekunden steht, jedem.
##
## Warum das gefahrlos geht: `ToneForge` ist statisch und seiteneffektfrei, und
## der Arbeitsfaden fasst nichts an, was der Rest des Spiels benutzt – der
## Datei-Vorrang wird vorher hier geklärt, das Einhängen danach wieder hier.
##
## Mehrfach aufzurufen ist gefahrlos – der Stapel startet genau einmal.
func start_music() -> void:
	if _headless or _music_started or _bank == null:
		return
	_music_started = true

	# Schon einmal erzeugt (nach einem `stop_music()`): dieselben Schichten
	# wieder gemeinsam anwerfen, statt eine Minute Klang neu zu rechnen.
	if not _music_players.is_empty():
		for id in _music_players:
			(_music_players[id] as AudioStreamPlayer).play()
		# Sie stehen nach `stop_music()` auf stumm – von dort blenden sie auf.
		_apply_music_mix(false)
		return

	# Der Datei-Vorrang bleibt auf dem Hauptfaden: Laden ist billig, und der
	# Ressourcen-Cache ist nichts, woran zwei Fäden gleichzeitig ziehen sollen.
	_pending_layers.clear()
	for layer in _bank.layers():
		var file: AudioStream = _load_file(layer.id, MUSIC_DIR)
		if file != null:
			_music_streams[layer.id] = file
		else:
			_pending_layers.append(layer)

	if _pending_layers.is_empty():
		_install_music()
		return

	_music_task = WorkerThreadPool.add_task(_synth_music_task, true, "Musikschichten erzeugen")


## Läuft auf dem Arbeitsfaden: rechnet jede noch fehlende Schicht und hängt den
## fertigen Stapel danach auf dem Hauptfaden ein.
func _synth_music_task() -> void:
	for layer in _pending_layers:
		_music_streams[layer.id] = ToneForge.synth_loop(layer.recipe)
	_install_music.call_deferred()


## Hängt die fertigen Schichten ein und startet sie **im selben Aufruf** – nur
## dann laufen sie synchron, und nur dann ist die Intensität eine Lautstärke und
## kein Versatz.
func _install_music() -> void:
	if _headless:
		return
	for layer in _bank.layers():
		var stream: AudioStream = _music_streams.get(layer.id) as AudioStream
		if stream == null:
			push_warning("AudioDirector: Musikschicht '%s' fehlt – übersprungen." % layer.id)
			continue
		var player := AudioStreamPlayer.new()
		player.bus = String(BUS_MUSIC)
		player.stream = stream
		# Stumm starten und erst danach einblenden: sonst setzte der erste
		# `_apply_music_mix()` einen hörbaren Schlag an den Anfang.
		player.volume_db = MIN_DB
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		player.play()
		_music_players[layer.id] = player

	_music_task = -1
	_pending_layers.clear()
	# Alle Schichten stehen auf stumm; was hörbar sein soll, blendet von dort
	# auf. Genau deshalb **keine** sofortige Mischung: der Einsatz der Musik ist
	# der eine Moment, in dem eine Überblendung immer richtig ist.
	_apply_music_mix(false)


func _exit_tree() -> void:
	# Beim Beenden nicht mitten in der Synthese aussteigen: der Faden hält sonst
	# eine Referenz auf einen Knoten, den der Baum gerade abräumt.
	if _music_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_music_task)
		_music_task = -1


## Erzwingt eine Musikschicht zusätzlich zu denen, die das Staatslevel freigibt.
##
## Der direkte Griff aus HT-223 („die Aufrufer sagen `play_music(id)` und kennen
## keine Dateipfade"). Der Regelfall ist trotzdem [method set_music_level] – dort
## entscheidet der Fortschritt, was zu hören ist, und niemand muss eine id
## kennen. [method stop_music] nimmt eine so erzwungene Schicht wieder zurück.
func play_music(id: StringName) -> void:
	if id.is_empty():
		return
	if not _music_started:
		start_music()
	if not _music_players.has(id):
		push_warning("AudioDirector: Musik '%s' unbekannt – bleibt stumm." % id)
		return
	_forced_layers[id] = true
	_apply_music_mix(false)


## Blendet die gesamte Musik über `fade_seconds` aus und hält sie an. `0` stoppt
## sofort. Die Klangeffekte sind davon nicht berührt – sie hängen an anderen
## Bussen.
func stop_music(fade_seconds: float = MUSIC_FADE_SECONDS) -> void:
	_forced_layers.clear()
	_music_started = false
	for id in _music_players:
		var player: AudioStreamPlayer = _music_players[id]
		_fade_layer(id, player, MIN_DB, fade_seconds)
		if fade_seconds <= 0.0:
			player.stop()
		else:
			var tween: Tween = _music_tweens.get(id) as Tween
			if tween != null:
				tween.tween_callback(player.stop)


## Stellt die Intensität auf `state_level` (HT-225).
##
## `immediate` überspringt die Überblendung – gedacht für den Ladevorgang: ein
## Staat auf Stufe 8 soll sofort nach Stufe 8 klingen und nicht zweieinhalb
## Sekunden lang aufblühen, während noch der Ladebildschirm steht.
##
## Ein unveränderter Wert tut nichts. Das ist wichtiger, als es aussieht:
## `state_level_changed` feuert beim Laden mehrfach, und jedes Mal einen neuen
## Tween zu starten hieße, dass keiner davon ankommt.
func set_music_level(state_level: int, immediate: bool = false) -> void:
	if state_level == _music_level and not immediate:
		return
	_music_level = state_level
	_apply_music_mix(immediate)


## Das Staatslevel, nach dem sich der Stapel gerade richtet.
func get_music_level() -> int:
	return _music_level


## Wechselt zwischen Spiel- und Menü-Kontext (HT-225).
##
## Im Menü bleibt nur die Grundfläche, sie wird leiser, und der Tiefpass des
## Musik-Busses fährt herunter: dieselbe Musik, aber hinter Glas. Das ist die
## „eigene, ruhigere Stufe", die das Ticket für Pause-Menü und Startbildschirm
## verlangt – und es ist derselbe laufende Stapel, also wieder kein Schnitt.
func set_music_context(context: StringName) -> void:
	if context == _music_context:
		return
	_music_context = context
	_apply_music_mix(false)


## Welcher Kontext gilt gerade?
func get_music_context() -> StringName:
	return _music_context


## Schaltet die Ausgabe stumm, ohne den Zustand zu verlieren.
##
## Gedacht für den Ladevorgang: ein Spielstand mit vierzig Gebäuden baut die
## Welt in einem Rutsch wieder auf und feuerte sonst vierzig
## Fertigstellungs-Klänge in denselben Frame. Der Ladevorgang klammert sich
## deshalb in `set_suspended(true)` … `set_suspended(false)`.
func set_suspended(value: bool) -> void:
	if _suspended == value:
		return
	_suspended = value
	if not value:
		# Nach dem Ladevorgang mit sauberer Entprellung weitermachen: die Frames
		# von vorhin sind vorbei, ihre Sperre soll den ersten echten Klang nicht
		# schlucken.
		_last_frame.clear()
		_last_time.clear()


## Läuft gerade eine Sperre (Ladevorgang)?
func is_suspended() -> bool:
	return _suspended


## Gibt es zu `id` überhaupt etwas zu hören? Für Tests und für die
## Vollzähligkeits-Prüfung des Klang-Sets (HT-224).
##
## Fragt bewusst nur Katalog und Dateien und rechnet **nichts**: die Prüfung soll
## billig sein und darf nicht die halbe Klangbibliothek erzeugen.
func has_sound(id: StringName) -> bool:
	if _bank != null and _bank.has_sound(id):
		return true
	return _load_file(id, SFX_DIR) != null



# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) ---------------

## Lautstärke 0..1 -> Dezibel. `1.0` ergibt genau `0 dB` (keine Änderung),
## alles darunter fällt monoton bis [constant MIN_DB].
##
## Gespeichert wird linear, weil ein Regler linear zu bedienen ist; gerechnet
## wird in dB, weil der Mischer nichts anderes kennt. Die Umrechnung steht
## deshalb genau hier und nicht in der UI.
static func volume_to_db(linear: float) -> float:
	var value: float = clampf(linear, 0.0, 1.0)
	if value <= 0.0:
		return MIN_DB
	return maxf(linear_to_db(value), MIN_DB)


## Gilt diese Lautstärke als „aus"? Ein Regler ganz links soll wirklich stumm
## sein – bei -60 dB bliebe sonst ein Rest hörbar, wenn der Master oben steht.
static func is_muted(linear: float) -> bool:
	return linear < MUTE_THRESHOLD


## Darf ein Klang jetzt erklingen? Nur, wenn er nicht schon in diesem Frame
## erklungen ist. `last_frame = -1` (noch nie) ist immer erlaubt.
static func should_play(last_frame: int, now_frame: int) -> bool:
	return last_frame != now_frame


## Wählt die Stimme, die den nächsten Klang bekommt: den Eintrag mit dem
## kleinsten Startframe.
##
## Ein einziger Suchlauf beantwortet beide Fälle, weil eine freie Stimme mit
## [constant VOICE_FREE] markiert ist und damit kleiner ist als jeder echte
## Frame: gibt es eine freie, gewinnt sie; sonst wird die älteste gestohlen.
## Ein leerer Pool liefert `-1`.
static func pick_voice(busy_since: PackedInt64Array) -> int:
	var best: int = -1
	var oldest: int = 0
	for i in busy_since.size():
		if best < 0 or busy_since[i] < oldest:
			best = i
			oldest = busy_since[i]
	return best


## Die Tonhöhe eines Abspielens: Grundstimmung plus Streuung (HT-224).
##
## `roll` ist ein Zufallswert 0..1 und wird hereingereicht statt hier gewürfelt –
## nur so ist die Rechnung im Test überprüfbar. Ohne Daten oder ohne Streuung
## kommt genau `1.0` bzw. die Grundstimmung heraus.
static func pitch_for(data: SoundData, roll: float) -> float:
	if data == null:
		return 1.0
	if data.pitch_jitter <= 0.0:
		return data.pitch
	# `roll` 0..1 auf -1..+1 abbilden: die Streuung geht in beide Richtungen,
	# sonst würde jede Wiederholung im Mittel höher klingen als die Vorlage.
	var offset: float = (clampf(roll, 0.0, 1.0) * 2.0 - 1.0) * data.pitch_jitter
	return maxf(0.01, data.pitch * (1.0 + offset))


## Welche Musikschichten sind bei diesem Staatslevel zu hören?
##
## Rein und statisch, weil das die einzige Regel der Intensitätsstufen ist und
## sie ohne Audiogerät prüfbar sein soll. `menu_only` liefert die Teilmenge für
## Pause-Menü und Startbildschirm.
static func layers_for_level(
	state_level: int, layers: Array, menu_only: bool = false
) -> PackedStringArray:
	var result := PackedStringArray()
	for entry in layers:
		var layer := entry as MusicLayerData
		if layer == null:
			continue
		if layer.min_state_level > state_level:
			continue
		if menu_only and not layer.keep_in_menu:
			continue
		result.append(String(layer.id))
	return result


# --- Busse ------------------------------------------------------------------

## Legt fehlende Busse an und routet sie auf den Master.
##
## Der Regelfall ist das Bus-Layout aus `Data/Audio/DefaultBusLayout.tres`. Diese
## Methode ist die Rückfallebene für alles, was daran vorbeigeht: ein Test ohne
## Layout, ein Export ohne die Datei, ein von Hand kaputt gemachtes Projekt. Die
## Lautstärke-Regelung darf daran nicht scheitern.
func _ensure_buses() -> void:
	_bus_index.clear()
	for bus_name in [BUS_MUSIC, BUS_SFX, BUS_UI]:
		var index: int = AudioServer.get_bus_index(String(bus_name))
		if index < 0:
			index = AudioServer.bus_count
			AudioServer.add_bus(index)
			AudioServer.set_bus_name(index, String(bus_name))
			AudioServer.set_bus_send(index, String(BUS_MASTER))
		_bus_index[bus_name] = index
	_bus_index[BUS_MASTER] = maxi(AudioServer.get_bus_index(String(BUS_MASTER)), 0)


## Bus-Index eines Bus-Namens (0 = Master, wenn er unbekannt ist).
func _index_of(bus_name: StringName) -> int:
	return int(_bus_index.get(bus_name, 0))


## Auf welchem Bus landet `id`? Steht in der `SoundData`; ohne Eintrag auf SFX,
## weil ein unbekannter Klang eher aus der Welt als aus der Oberfläche kommt.
func _bus_for(id: StringName) -> StringName:
	var data: SoundData = _sound_data(id)
	if data == null:
		return BUS_SFX
	return BUS_UI if data.bus == "UI" else BUS_SFX


# --- Lautstärke -------------------------------------------------------------

## Überträgt alle vier Regler in den Mischer. Einmal beim Start und danach bei
## jeder Änderung – die Einstellung bleibt die einzige Quelle der Wahrheit, der
## Mischer nur ihr Abbild.
func _apply_all_volumes() -> void:
	_apply_volume(SettingsStore.KEY_VOLUME_MASTER, BUS_MASTER)
	_apply_volume(SettingsStore.KEY_VOLUME_MUSIC, BUS_MUSIC)
	_apply_volume(SettingsStore.KEY_VOLUME_SFX, BUS_SFX)
	_apply_volume(SettingsStore.KEY_VOLUME_UI, BUS_UI)


func _apply_volume(key: StringName, bus_name: StringName) -> void:
	var settings := _settings()
	var stored: Variant = (
		settings.get_value(key, SettingsStore.defaults().get(String(key), 1.0))
		if settings != null
		else SettingsStore.defaults().get(String(key), 1.0)
	)
	_set_bus_volume(bus_name, float(stored))


func _set_bus_volume(bus_name: StringName, linear: float) -> void:
	var index: int = _index_of(bus_name)
	AudioServer.set_bus_mute(index, is_muted(linear))
	AudioServer.set_bus_volume_db(index, volume_to_db(linear))


## Eine Einstellung hat sich geändert. Nur die vier Lautstärke-Schlüssel gehen
## den Direktor etwas an; alles andere lässt er in Ruhe.
func _on_setting_changed(key: StringName, value: Variant) -> void:
	match key:
		SettingsStore.KEY_VOLUME_MASTER:
			_set_bus_volume(BUS_MASTER, float(value))
		SettingsStore.KEY_VOLUME_MUSIC:
			_set_bus_volume(BUS_MUSIC, float(value))
		SettingsStore.KEY_VOLUME_SFX:
			_set_bus_volume(BUS_SFX, float(value))
		SettingsStore.KEY_VOLUME_UI:
			_set_bus_volume(BUS_UI, float(value))


# --- Stimmen ----------------------------------------------------------------

func _build_voices() -> void:
	_voice_since.resize(VOICE_COUNT)
	_voice_id.resize(VOICE_COUNT)
	for i in VOICE_COUNT:
		var voice := AudioStreamPlayer.new()
		voice.bus = String(BUS_SFX)
		# Ein Klang, der im Pause-Menü ausgelöst wird, soll auch dort erklingen.
		voice.process_mode = Node.PROCESS_MODE_ALWAYS
		voice.finished.connect(_on_voice_finished.bind(i))
		add_child(voice)
		_voices.append(voice)
		_voice_since[i] = VOICE_FREE
		_voice_id[i] = &""


func _on_voice_finished(index: int) -> void:
	_voice_since[index] = VOICE_FREE
	_voice_id[index] = &""


## Wie viele Stimmen spielen gerade `id`? Grundlage der Deckelung auf
## [constant VOICES_PER_ID].
func _voices_of(id: StringName) -> int:
	var count: int = 0
	for i in _voice_id.size():
		if _voice_id[i] == id and _voice_since[i] != VOICE_FREE:
			count += 1
	return count


# --- Klang-Quellen ----------------------------------------------------------

## Der Effektklang zu einer id: erst die Datei, dann die Synthese, sonst `null`.
##
## Das Ergebnis wird gemerkt – ein `null` aber **nicht**, damit eine unbekannte
## id ihre Warnung bei jedem Versuch wiederholt, bis sie behoben ist.
##
## Nur für Effektklänge: die Musikschichten gehen ihren eigenen Weg über
## [method start_music], weil sie auf einem Arbeitsfaden entstehen und nicht
## einzeln, sondern als Stapel gebraucht werden.
func _stream_for(id: StringName) -> AudioStream:
	if _streams.has(id):
		return _streams[id] as AudioStream

	var stream: AudioStream = _load_file(id, SFX_DIR)
	if stream == null and not _headless:
		stream = _synth_stream(id)
	if stream == null:
		return null

	_streams[id] = stream
	return stream


## Datei-Vorrang: `<directory><id>.wav`, sonst `.ogg`, sonst `null`.
func _load_file(id: StringName, directory: String) -> AudioStream:
	for extension in FILE_EXTENSIONS:
		var path: String = directory + String(id) + extension
		if ResourceLoader.exists(path):
			var stream := load(path) as AudioStream
			if stream != null:
				return stream
			push_warning("AudioDirector: '%s' ist keine Audiodatei – ignoriert." % path)
	return null


## Der synthetisierte Klang zu einer id — der Weg, den das Spiel im Regelfall
## geht, weil das Repo keine Audiodateien mitbringt.
##
## Ohne Eintrag im Katalog gibt es nichts zu rechnen: dann liefert die Methode
## `null`, und der Aufrufer macht daraus eine Warnung. Ein unbekannter Klang
## soll auffallen und nicht durch einen Ersatzton verdeckt werden.
func _synth_stream(id: StringName) -> AudioStream:
	if _bank == null:
		return null
	var data: SoundData = _bank.sound(id)
	return null if data == null else ToneForge.synth(data.recipe)


## Die Klang-Definition zu einer id, oder `null`.
func _sound_data(id: StringName) -> SoundData:
	return null if _bank == null else _bank.sound(id)


# --- Musik-Mischung (HT-225) ------------------------------------------------

## Stellt jede Schicht auf den Pegel, der zu Staatslevel und Kontext gehört.
##
## Das ist die einzige Stelle, die Musik lauter oder leiser macht — Aufstieg,
## Menüwechsel und der Start gehen alle hier durch. Ein Wechsel ist damit immer
## eine Überblendung derselben laufenden Schichten und nie ein Umschalten.
func _apply_music_mix(immediate: bool) -> void:
	if _headless or _music_players.is_empty() or _bank == null:
		return

	var menu: bool = _music_context == CONTEXT_MENU
	var audible := layers_for_level(_music_level, _bank.layers(), menu)
	var fade: float = 0.0 if immediate else MUSIC_FADE_SECONDS

	for layer in _bank.layers():
		var player: AudioStreamPlayer = _music_players.get(layer.id) as AudioStreamPlayer
		if player == null:
			continue
		var on: bool = audible.has(String(layer.id)) or _forced_layers.has(layer.id)
		var target: float = MIN_DB
		if on:
			target = layer.base_volume_db + (MENU_DUCK_DB if menu else 0.0)
		_fade_layer(layer.id, player, target, fade)

	_set_music_lowpass(MUSIC_LOWPASS_MENU_HZ if menu else MUSIC_LOWPASS_OPEN_HZ)


## Fährt eine Schicht auf `target_db`. `seconds <= 0` setzt sofort.
##
## Ein laufender Tween derselben Schicht wird vorher abgeräumt: sonst zerren
## zwei Überblendungen an derselben Lautstärke, und welche gewinnt, hängt an der
## Reihenfolge der Frames.
func _fade_layer(id: StringName, player: AudioStreamPlayer, target_db: float, seconds: float) -> void:
	var running: Tween = _music_tweens.get(id) as Tween
	if running != null and running.is_valid():
		running.kill()
	_music_tweens.erase(id)

	if seconds <= 0.0:
		player.volume_db = target_db
		return

	var tween := create_tween()
	tween.tween_property(player, ^"volume_db", target_db, seconds)
	_music_tweens[id] = tween


## Setzt die Grenzfrequenz des Musik-Tiefpasses. Fehlt der Effekt (Bus zur
## Laufzeit angelegt, siehe `_ensure_buses`), passiert nichts — die Dämpfung ist
## eine Verfeinerung, kein Erfordernis.
func _set_music_lowpass(cutoff_hz: float) -> void:
	var index: int = _index_of(BUS_MUSIC)
	for slot in AudioServer.get_bus_effect_count(index):
		var filter := AudioServer.get_bus_effect(index, slot) as AudioEffectLowPassFilter
		if filter != null:
			filter.cutoff_hz = cutoff_hz
			return


# --- Zugriff ----------------------------------------------------------------

func _settings() -> SettingsStore:
	return get_node_or_null(^"/root/Settings") as SettingsStore
