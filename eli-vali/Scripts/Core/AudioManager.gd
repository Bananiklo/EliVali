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
##
## ## Was Epic HT-E50 dazugelegt hat
## Bis dahin kannte der Direktor genau eine Art Klang: den kurzen, der auf eine
## Handlung antwortet. Dazugekommen sind drei Dinge, die alle daran hängen, dass
## ein Klang auch **laufen** kann:
##  - **Klangbett** (HT-207) – ein zweiter Stapel neben der Musik, auf einem
##    eigenen Bus und mit eigenem Regler, dessen Mischung nicht am Staatslevel
##    hängt, sondern an der Einwohnerzahl.
##  - **Angeheftete Schleifen** (HT-202, HT-208) – Baustelle und Gebäude-Stimmen
##    klingen aus einer Richtung. Sie gehören der Welt, deshalb hängt der
##    `AudioStreamPlayer3D` am Gebäude; der Direktor entscheidet nur, **welche**
##    davon gerade laufen dürfen ([constant WORLD_LOOP_BUDGET]).
##  - **Momente** (HT-203) – Level-Aufstieg, Achievement und Weltwunder fallen
##    im Spiel regelmäßig in denselben Frame. [method play_moment] staffelt sie,
##    statt sie übereinanderzulegen.
##
## Die Trennung bleibt: auch das Klangbett kennt keine Spielereignisse. Es
## bekommt eine Einwohnerzahl gesagt und macht daraus eine Mischung; **wer** sie
## sagt, steht in `AudioCues`.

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

## Das Umgebungs-Klangbett (HT-207): Wind, Vögel, Stadt.
##
## Ein **eigener** Bus und kein Anhängsel der Musik, weil das Ticket einen
## eigenen Regler verlangt – und weil beides Verschiedenes ist: die Musik ist
## Begleitung, das Klangbett ist der Ort. Wer die Musik abschaltet, will
## meistens trotzdem nicht in absoluter Stille bauen.
const BUS_AMBIENCE: StringName = &"Ambience"

## Die Mischung des Spiels als **eine** Aussage (HT-209).
##
## Die Voreinstellungen der vier Regler stehen in `SettingsStore.defaults()`;
## hier steht, welches Verhältnis sie herstellen sollen, damit eine spätere
## Änderung nicht versehentlich die Rangfolge umdreht:
##
##   Welt-Klänge (SFX)  – am lautesten: sie antworten auf eine Handlung.
##   Oberfläche (UI)    – deutlich darunter: sie begleitet nur das Tippen.
##   Musik              – darunter: sie läuft dauernd.
##   Umgebung           – am leisesten: sie darf nie eine Handlung überdecken.
##
## `Tests/AudioCoverageTest.gd` prüft genau diese Rangfolge.
const MIX_ORDER: Array[StringName] = [BUS_SFX, BUS_UI, BUS_MUSIC, BUS_AMBIENCE]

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

## Datei-Vorrang des Klangbetts (HT-207).
const AMBIENCE_DIR: String = "res://Audio/Ambience/"

## Datei-Vorrang der angehefteten Schleifen (HT-202, HT-208). Der Ordner heißt
## nach seinem häufigsten Inhalt – die Baustelle liegt mit darin, weil sie
## derselben Sorte angehört: eine Schleife an einem Ort.
const LOOP_DIR: String = "res://Audio/Buildings/"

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

# --- Klangbett (HT-207) ------------------------------------------------------

## Überblendung des Klangbetts. Deutlich länger als bei der Musik: die Stadt
## soll sich nicht „einschalten", sondern dazukommen, ohne dass man sagen kann,
## wann. Ein Übergang, den man bemerkt, ist hier ein Fehler.
const AMBIENCE_FADE_SECONDS: float = 6.0

## Wie viel leiser das Klangbett im Pause-Menü wird. Bewusst nicht stumm – das
## Ticket verlangt „verstummt nicht komplett, wird aber hörbar leiser".
const AMBIENCE_MENU_DUCK_DB: float = -9.0

# --- Momente (HT-203) --------------------------------------------------------

## Mindestabstand zwischen zwei „großen" Klängen. Level-Aufstieg, Achievement
## und ein fertiges Weltwunder fallen im Spiel regelmäßig in denselben Frame –
## übereinandergelegt ergibt das Krach statt zwei Belohnungen.
const MOMENT_SPACING_SECONDS: float = 0.45

## Wie lange ein Moment höchstens auf seinen Platz wartet. Was länger anstünde,
## käme so spät, dass niemand es mehr dem auslösenden Ereignis zuordnet – dann
## ist Weglassen die ehrlichere Antwort als eine Warteschlange.
const MOMENT_MAX_WAIT_SECONDS: float = 1.6

# --- Welt-Schleifen (HT-208) -------------------------------------------------

## Wie viele räumliche Gebäude-Schleifen höchstens gleichzeitig laufen.
##
## Ein hartes Budget und keine Empfehlung: auf dem Handy ist die Zahl der
## gleichzeitig gemischten Stimmen die Größe, die die Bildrate kostet. Wird es
## überschritten, gewinnen die nächstgelegenen – wer weiter weg ist, wäre ohnehin
## kaum zu hören.
const WORLD_LOOP_BUDGET: int = 6

## Ab diesem Anteil des Zoom-Bereichs (0 = ganz nah, 1 = ganz weit) verstummen
## die Einzelstimmen. Dann sieht man den Staat und nicht mehr das Viertel – und
## fünfzig Gebäude gleichzeitig zu hören wäre keine Landschaft, sondern Rauschen.
const WORLD_LOOP_ZOOM_LIMIT: float = 0.55

## Takt, in dem die Auswahl der laufenden Welt-Schleifen neu bestimmt wird. Eine
## halbe Sekunde ist unter der Schwelle, ab der ein Wechsel auffällt, und kostet
## ein Zwanzigstel der Arbeit einer Prüfung je Frame.
const WORLD_LOOP_INTERVAL: float = 0.5

## Ein- und Ausblenddauer einer Welt-Schleife. Ohne sie wäre jeder Kameraschwenk
## eine Folge von Ein- und Ausschaltgeräuschen.
const WORLD_LOOP_FADE_SECONDS: float = 0.8

## Dämpfung je weiterer gleichzeitig laufender Schleife **derselben** Art.
## Zehn Fabriken nebeneinander sollen sich nicht zu einer Wand summieren.
const WORLD_LOOP_CROWD_DB: float = -2.5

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

# --- Klangbett (HT-207) ------------------------------------------------------
# Derselbe Aufbau wie beim Musikstapel: alle Schichten laufen gleichzeitig, die
# Mischung entscheidet, was man hört. Nur die Frage ist eine andere – nicht „wie
# weit ist der Staat", sondern „wie viele Leute wohnen darin".

var _ambience_players: Dictionary = {}
var _ambience_tweens: Dictionary = {}
var _ambience_streams: Dictionary = {}
var _ambience_task: int = -1
var _ambience_started: bool = false

# Schichten, die der Arbeitsfaden noch rechnen muss.
var _ambience_pending: Array[AmbienceData] = []

# --- Angeheftete Schleifen (HT-202, HT-208) ----------------------------------
# id -> fertiger Stream, und daneben die ids, die gerade gerechnet werden. Eine
# Schleife ist Sekunden lang; sie im Frame zu rechnen, in dem ein Gebäude in
# Hörweite kommt, wäre ein sichtbarer Ruckler. Also: beim ersten Bedarf anstoßen,
# beim übernächsten Takt einhängen.
var _loop_streams: Dictionary = {}
var _loop_tasks: Dictionary = {}

# Einwohnerzahl, nach der sich das Bett gerade richtet.
var _ambience_population: int = 0

# --- Momente (HT-203) --------------------------------------------------------
# Zeitpunkt (in Sekunden seit Programmstart), ab dem der nächste Moment klingen
# darf. Steht er in der Zukunft, wartet der nächste genau so lange.
var _moment_free_at: float = 0.0

# --- Welt-Schleifen (HT-208) -------------------------------------------------
# instance_id -> { "node": Node3D, "id": StringName, "player": AudioStreamPlayer3D }
# Der Direktor hält bewusst **keine** Referenz auf `Building`: er kennt einen
# Knoten in der Welt und eine Schleifen-id, sonst nichts.
var _world_loops: Dictionary = {}

# Restzeit bis zur nächsten Auswahl.
var _world_clock: float = 0.0

# Wo die Kamera gerade hinschaut (Bodenpunkt) und wie weit sie herausgezoomt ist
# (0 = ganz nah, 1 = ganz weit). Der `CameraRig` meldet beides – der Direktor
# fragt die Welt nie von sich aus.
var _world_focus: Vector3 = Vector3.ZERO
var _world_zoom: float = 0.0
var _world_focus_known: bool = false

# instance_id -> laufender Lautstärke-Tween einer Welt-Schleife.
var _world_tweens: Dictionary = {}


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
	# Die Auswahl der Welt-Schleifen läuft im Takt von `WORLD_LOOP_INTERVAL`;
	# ohne laufende Schleifen kostet der Frame nur eine Addition.
	set_process(true)


# --- Abspielen --------------------------------------------------------------

## Spielt den Klang `id`. Unbekannte ids, ein laufender Ladevorgang und der
## kopflose Betrieb sind kein Fehler, sondern schlicht Stille.
##
## Mehrfach im selben Frame gerufen erklingt der Klang **einmal** – das ist die
## Entprellung aus HT-223 und schützt später zugleich die Vibration (HT-226),
## die am selben Weg hängt.
##
## `semitones` stimmt dieses eine Abspielen um (HT-203): der Ausbau-Klang steigt
## damit mit der erreichten Stufe, ohne dass es je Stufe eine eigene Datei
## bräuchte. Der Versatz kommt **auf** die Grundstimmung und die Streuung aus der
## `SoundData` – die Rolle des Klangs bleibt, nur seine Höhe ändert sich.
func play_sfx(id: StringName, semitones: float = 0.0) -> void:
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
	voice.pitch_scale = transpose(pitch_for(data, randf()), semitones)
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
	if _ambience_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_ambience_task)
		_ambience_task = -1
	for task in _loop_tasks.values():
		WorkerThreadPool.wait_for_task_completion(int(task))
	_loop_tasks.clear()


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
		_fade_layer(_music_tweens, id, player, MIN_DB, fade_seconds)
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
	_apply_ambience_mix(false)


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
	return _load_file(id, SFX_DIR) != null or _load_file(id, LOOP_DIR) != null


## Der Katalog, aus dem der Direktor liest. Für die Deckungs-Prüfung (HT-209)
## und für Tests, die eine Definition nachschlagen wollen, ohne sie zu hören.
func bank() -> SoundBank:
	return _bank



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
	for bus_name in [BUS_MUSIC, BUS_SFX, BUS_UI, BUS_AMBIENCE]:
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
	_apply_volume(SettingsStore.KEY_VOLUME_AMBIENCE, BUS_AMBIENCE)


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
		SettingsStore.KEY_VOLUME_AMBIENCE:
			_set_bus_volume(BUS_AMBIENCE, float(value))
			# „Bei komplett heruntergeregelter Umgebung laufen keine Streams im
			# Hintergrund weiter" (HT-207). Ein gemuteter Bus wäre nicht zu
			# hören, würde aber weiter gemischt – auf dem Handy ist genau das
			# der Unterschied, den man in der Laufzeit merkt.
			if is_muted(float(value)):
				stop_ambience()
			else:
				start_ambience()
		SettingsStore.KEY_WORLD_SOUNDS:
			if not bool(value):
				_silence_world_loops()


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
	if stream == null:
		# Die Gebäude-Stimmen (HT-206) liegen bei ihren Schleifen und nicht bei
		# den UI-Klängen: wer den Klang eines Büros austauschen will, sucht ihn
		# unter `Audio/Buildings/` und nirgends sonst.
		stream = _load_file(id, LOOP_DIR)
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
		_fade_layer(_music_tweens, layer.id, player, target, fade)

	_set_music_lowpass(MUSIC_LOWPASS_MENU_HZ if menu else MUSIC_LOWPASS_OPEN_HZ)


## Fährt eine Schicht auf `target_db`. `seconds <= 0` setzt sofort.
##
## Ein laufender Tween derselben Schicht wird vorher abgeräumt: sonst zerren
## zwei Überblendungen an derselben Lautstärke, und welche gewinnt, hängt an der
## Reihenfolge der Frames.
##
## `tweens` ist die Ablage der laufenden Überblendungen – Musik und Klangbett
## führen je eine eigene. Sie teilen sich die Mechanik, aber nicht den Zustand:
## eine Schicht, die in beiden Stapeln denselben Namen trüge, würde sich sonst
## selbst abwürgen.
func _fade_layer(
	tweens: Dictionary, id: StringName, player: AudioStreamPlayer, target_db: float, seconds: float
) -> void:
	var running: Tween = tweens.get(id) as Tween
	if running != null and running.is_valid():
		running.kill()
	tweens.erase(id)

	if seconds <= 0.0:
		player.volume_db = target_db
		return

	var tween := create_tween()
	tween.tween_property(player, ^"volume_db", target_db, seconds)
	tweens[id] = tween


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



# --- Momente (HT-203) --------------------------------------------------------

## Spielt einen **großen** Klang: Ausbau, Staatslevel, Achievement, Bestwert,
## Weltwunder.
##
## Der Unterschied zu [method play_sfx] ist nicht die Lautstärke, sondern die
## Zeit. Diese Ereignisse hängen im Spiel aneinander: ein Ausbau hebt die
## Kennwerte, die Kennwerte heben das Staatslevel, das Staatslevel schaltet ein
## Achievement frei – und alles drei feuert im selben Frame. Übereinandergelegt
## ergibt das einen Knall, in dem keines der drei zu erkennen ist.
##
## Deshalb bekommt jeder Moment seinen eigenen Platz, [constant
## MOMENT_SPACING_SECONDS] hinter dem vorigen. Was länger als [constant
## MOMENT_MAX_WAIT_SECONDS] anstünde, entfällt: so spät ordnet es niemand mehr
## dem auslösenden Ereignis zu, und eine Warteschlange, die sich abarbeitet,
## während der Spieler schon weiterbaut, ist schlimmer als ein fehlender Klang.
func play_moment(id: StringName, semitones: float = 0.0) -> void:
	if _headless or _suspended or id.is_empty():
		return

	var now: float = Time.get_ticks_msec() / 1000.0
	var delay: float = moment_delay(now, _moment_free_at)
	if delay < 0.0:
		return
	_moment_free_at = now + delay + MOMENT_SPACING_SECONDS
	if delay <= 0.0:
		play_sfx(id, semitones)
		return

	# `process_always`, damit ein Moment auch dann ankommt, wenn der Spieler im
	# selben Atemzug das Pause-Menü öffnet.
	var timer := get_tree().create_timer(delay, true)
	timer.timeout.connect(play_sfx.bind(id, semitones))


# --- Klangbett (HT-207) ------------------------------------------------------

## Startet das Umgebungs-Klangbett. Mehrfach aufzurufen ist gefahrlos.
##
## Wie bei der Musik entsteht der Klang auf einem Arbeitsfaden – knapp anderthalb
## Minuten Schleifen zu rechnen wäre auf dem Hauptfaden ein stehender Spielstart.
## Anders als bei der Musik startet das Bett **gar nicht**, wenn sein Regler auf
## null steht: ein Stream, den niemand hört, soll auch nicht gemischt werden.
func start_ambience() -> void:
	if _headless or _bank == null or _ambience_started:
		return
	if is_muted(_volume_of(SettingsStore.KEY_VOLUME_AMBIENCE)):
		return
	_ambience_started = true

	# Schon einmal erzeugt (nach einem `stop_ambience()`): dieselben Schichten
	# wieder anwerfen, statt sie neu zu rechnen.
	if not _ambience_players.is_empty():
		for id in _ambience_players:
			(_ambience_players[id] as AudioStreamPlayer).play()
		_apply_ambience_mix(false)
		return

	_ambience_pending.clear()
	for layer in _bank.ambience_layers():
		var file: AudioStream = _load_file(layer.id, AMBIENCE_DIR)
		if file != null:
			_ambience_streams[layer.id] = file
		else:
			_ambience_pending.append(layer)

	if _ambience_pending.is_empty():
		_install_ambience()
		return

	_ambience_task = WorkerThreadPool.add_task(_synth_ambience_task, true, "Klangbett erzeugen")


## Läuft auf dem Arbeitsfaden.
func _synth_ambience_task() -> void:
	for layer in _ambience_pending:
		_ambience_streams[layer.id] = ToneForge.synth_loop(layer.recipe)
	_install_ambience.call_deferred()


func _install_ambience() -> void:
	if _headless or _bank == null:
		return
	for layer in _bank.ambience_layers():
		var stream: AudioStream = _ambience_streams.get(layer.id) as AudioStream
		if stream == null:
			push_warning("AudioDirector: Klangbett-Schicht '%s' fehlt – übersprungen." % layer.id)
			continue
		var player := AudioStreamPlayer.new()
		player.bus = String(BUS_AMBIENCE)
		player.stream = stream
		# Stumm starten und aufblenden – sonst stünde am Spielbeginn ein Schlag.
		player.volume_db = MIN_DB
		# Das Klangbett läuft im Pause-Menü weiter (leiser, siehe
		# `AMBIENCE_MENU_DUCK_DB`) – ein Menü in völliger Stille wirkt wie ein
		# abgestürztes Spiel.
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(player)
		player.play()
		_ambience_players[layer.id] = player

	_ambience_task = -1
	_ambience_pending.clear()
	_apply_ambience_mix(false)


## Hält das Klangbett an. Die erzeugten Schichten bleiben erhalten – ein
## versehentlich auf null gezogener Regler soll nicht anderthalb Minuten Synthese
## kosten, wenn er zurückwandert.
func stop_ambience() -> void:
	_ambience_started = false
	for id in _ambience_players:
		var player: AudioStreamPlayer = _ambience_players[id]
		_fade_layer(_ambience_tweens, id, player, MIN_DB, 0.0)
		player.stop()


## Stellt das Bett auf eine Einwohnerzahl (HT-207). Ein unveränderter Wert tut
## nichts: `population_changed` feuert im Sekundentakt, und jedes Mal eine neue
## Überblendung zu starten hieße, dass keine davon ankommt.
func set_ambience_population(value: int) -> void:
	if value == _ambience_population:
		return
	_ambience_population = value
	_apply_ambience_mix(false)


## Die Einwohnerzahl, nach der sich das Bett gerade richtet.
func get_ambience_population() -> int:
	return _ambience_population


## Läuft das Klangbett gerade?
func is_ambience_running() -> bool:
	return _ambience_started


func _apply_ambience_mix(immediate: bool) -> void:
	if _headless or _bank == null or _ambience_players.is_empty():
		return

	var menu: bool = _music_context == CONTEXT_MENU
	var audible := layers_for_population(_ambience_population, _bank.ambience_layers(), menu)
	var fade: float = 0.0 if immediate else AMBIENCE_FADE_SECONDS

	for layer in _bank.ambience_layers():
		var player: AudioStreamPlayer = _ambience_players.get(layer.id) as AudioStreamPlayer
		if player == null:
			continue
		var target: float = MIN_DB
		if audible.has(String(layer.id)):
			target = layer.base_volume_db + (AMBIENCE_MENU_DUCK_DB if menu else 0.0)
		_fade_layer(_ambience_tweens, layer.id, player, target, fade)


## Welche Schichten des Klangbetts sind bei dieser Einwohnerzahl zu hören?
##
## Rein und statisch – dasselbe Muster wie [method layers_for_level], und aus
## demselben Grund: die einzige Regel des Klangbetts soll ohne Audiogerät
## nachrechenbar sein.
static func layers_for_population(
	population: int, layers: Array, menu_only: bool = false
) -> PackedStringArray:
	var result := PackedStringArray()
	for entry in layers:
		var layer := entry as AmbienceData
		if layer == null:
			continue
		if layer.min_population > population:
			continue
		if menu_only and not layer.keep_in_menu:
			continue
		result.append(String(layer.id))
	return result


# --- Angeheftete Schleifen (HT-202, HT-208) ----------------------------------

## Die Definition einer angehefteten Schleife, oder `null`.
func loop_data(id: StringName) -> AmbienceData:
	return null if _bank == null else _bank.loop(id)


## Gibt es zu dieser id eine Schleife? Für die Deckungs-Prüfung (HT-209).
func has_loop(id: StringName) -> bool:
	return loop_data(id) != null


## Der Stream einer Schleife – oder `null`, **solange er noch nicht fertig ist**.
##
## Das `null` ist hier kein Fehler, sondern die halbe Absicht: eine Schleife ist
## Sekunden lang, und sie in dem Frame zu rechnen, in dem ein Gebäude in Hörweite
## kommt, wäre ein Ruckler genau beim Kameraschwenk. Also wird beim ersten Bedarf
## ein Arbeitsfaden angestoßen und der Aufrufer geht leer aus; beim nächsten Takt
## ([constant WORLD_LOOP_INTERVAL]) liegt der Stream da.
func request_loop(id: StringName) -> AudioStream:
	if _loop_streams.has(id):
		return _loop_streams[id] as AudioStream
	if _loop_tasks.has(id):
		return null

	var data: AmbienceData = loop_data(id)
	if data == null:
		return null

	# Der Datei-Vorrang bleibt auf dem Hauptfaden: Laden ist billig, und am
	# Ressourcen-Cache sollen nicht zwei Fäden gleichzeitig ziehen.
	var file: AudioStream = _load_file(id, LOOP_DIR)
	if file != null:
		_loop_streams[id] = file
		return file

	if _headless:
		return null

	_loop_tasks[id] = WorkerThreadPool.add_task(
		_synth_loop_task.bind(id), true, "Schleife '%s' erzeugen" % id
	)
	return null


func _synth_loop_task(id: StringName) -> void:
	var data: AmbienceData = loop_data(id)
	if data == null:
		return
	_finish_loop_task.call_deferred(id, ToneForge.synth_loop(data.recipe))


func _finish_loop_task(id: StringName, stream: AudioStream) -> void:
	_loop_streams[id] = stream
	_loop_tasks.erase(id)


# --- Welt-Schleifen: wer darf klingen? (HT-208) ------------------------------

## Meldet einen Ort in der Welt an, der eine Dauerschleife tragen kann.
##
## Der Direktor kennt bewusst **kein** `Building`: er bekommt einen Knoten und
## eine Schleifen-id. Damit bleibt die Abhängigkeit in der Richtung, in der sie
## im ganzen Projekt läuft – die Welt meldet sich beim Kern an, nie umgekehrt.
func register_world_loop(node: Node3D, id: StringName) -> void:
	if _headless or node == null or id.is_empty():
		return
	var key: int = node.get_instance_id()
	# Schon angemeldet und unverändert: nichts tun. Der Eintrag hält den
	# laufenden Spieler – ihn zu überschreiben hieße, ein zweites Mal denselben
	# Klang an dasselbe Gebäude zu hängen. `_apply_data()` läuft bei jedem
	# Ausbau, das wäre also der Regelfall und nicht der Sonderfall.
	if _world_loops.has(key) and _world_loops[key]["id"] == id:
		return
	_world_loops[key] = {"node": node, "id": id, "player": null, "on": false}


## Meldet einen Ort wieder ab. Der Spieler stirbt mit dem Knoten – abzuräumen
## bleibt nur der Eintrag und ein etwaiger laufender Tween.
func unregister_world_loop(node: Node3D) -> void:
	if node == null:
		return
	var key: int = node.get_instance_id()
	_kill_world_tween(key)
	_world_loops.erase(key)


## Der `CameraRig` meldet, **wohin** die Kamera schaut (Bodenpunkt) und **wie
## weit** sie herausgezoomt ist (0 = ganz nah, 1 = ganz weit).
##
## Warum der Bodenpunkt und nicht die Kamera selbst? Weil die Kamera auf einem
## Ausleger von acht bis knapp dreißig Einheiten sitzt: gemessen an ihr wäre
## jedes Gebäude immer „weit weg", und eine Hörweite von wenigen Zellen ließe
## sich gar nicht ausdrücken. Gehört wird von dort, wo man hinsieht.
func set_world_listener(focus: Vector3, zoom_ratio: float) -> void:
	_world_focus = focus
	_world_zoom = clampf(zoom_ratio, 0.0, 1.0)
	_world_focus_known = true


func _process(delta: float) -> void:
	if _headless or _world_loops.is_empty():
		return
	_world_clock -= delta
	if _world_clock > 0.0:
		return
	_world_clock = WORLD_LOOP_INTERVAL
	_update_world_loops()


## Bestimmt neu, welche Welt-Schleifen laufen dürfen: erst abschalten, was nicht
## mehr dran ist (das gibt das Budget frei), dann anschalten, was gewonnen hat.
func _update_world_loops() -> void:
	_prune_world_loops()
	var wanted := _pick_world_loops() if _world_loops_enabled() else PackedInt64Array()

	for key in _world_loops:
		if not wanted.has(key):
			_stop_world_loop(key)

	# Gleiche Klänge dämpfen sich gegenseitig: der zweite Nachbar derselben Art
	# kommt leiser, der dritte noch leiser. Zehn Fabriken nebeneinander bleiben
	# damit ein Viertel und werden keine Wand.
	var crowd: Dictionary = {}
	for key in wanted:
		var id: StringName = _world_loops[key]["id"]
		var seen: int = int(crowd.get(id, 0))
		crowd[id] = seen + 1
		_start_world_loop(key, seen)


## Räumt Einträge ab, deren Knoten es nicht mehr gibt (abgerissenes Gebäude,
## „Neues Spiel"). Getrennt und **vor** der Auswahl, weil man ein Dictionary
## nicht kürzen darf, während man darüber läuft.
func _prune_world_loops() -> void:
	var stale: Array[int] = []
	for key in _world_loops:
		var node := _world_loops[key]["node"] as Node3D
		# `is_inside_tree` und nicht nur `is_instance_valid`: ein Gebäude, das
		# noch nicht eingehängt ist, hat keine `global_position` – die Auswahl
		# unten würde daran scheitern.
		if not is_instance_valid(node) or not node.is_inside_tree():
			stale.append(key)
	for key in stale:
		_kill_world_tween(key)
		_world_loops.erase(key)


## Dürfen Welt-Schleifen überhaupt laufen? Drei Bedingungen, und jede einzelne
## reicht zum Schweigen: keine Kamera-Meldung, zu weit herausgezoomt, oder der
## Spieler hat die Gebäude-Geräusche abgeschaltet.
func _world_loops_enabled() -> bool:
	if not _world_focus_known:
		return false
	if _world_zoom > WORLD_LOOP_ZOOM_LIMIT:
		return false
	var settings := _settings()
	return settings == null or settings.get_bool(SettingsStore.KEY_WORLD_SOUNDS)


## Die Gewinner: alles in Hörweite, nach Entfernung sortiert, auf das Budget
## gekürzt.
func _pick_world_loops() -> PackedInt64Array:
	var candidates: Array = []
	for key in _world_loops:
		var entry: Dictionary = _world_loops[key]
		var node := entry["node"] as Node3D
		var data: AmbienceData = loop_data(entry["id"])
		if node == null or data == null or not data.is_spatial():
			continue
		var distance: float = ground_distance(node.global_position, _world_focus)
		if distance > data.world_radius():
			continue
		candidates.append({"key": key, "distance": distance})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["distance"]) < float(b["distance"])
	)

	var result := PackedInt64Array()
	for i in mini(candidates.size(), WORLD_LOOP_BUDGET):
		result.append(int(candidates[i]["key"]))
	return result


func _start_world_loop(key: int, crowd_index: int) -> void:
	var entry: Dictionary = _world_loops[key]
	var data: AmbienceData = loop_data(entry["id"])
	if data == null:
		return

	var player := entry["player"] as AudioStreamPlayer3D
	if not is_instance_valid(player):
		var stream: AudioStream = request_loop(entry["id"])
		if stream == null:
			return # wird noch gerechnet – beim nächsten Takt steht er da
		var node := entry["node"] as Node3D
		if not is_instance_valid(node):
			return
		player = make_world_player(data, stream)
		node.add_child(player)
		entry["player"] = player
		# Versetzt starten: zehn gleiche Gebäude sollen nicht im Gleichschritt
		# laufen, sonst addieren sich ihre Einsätze zu einem Puls.
		player.play(loop_offset(stream.get_length(), key))

	entry["on"] = true
	_world_loops[key] = entry
	_fade_world_player(key, player, data.base_volume_db + float(crowd_index) * WORLD_LOOP_CROWD_DB)


func _stop_world_loop(key: int) -> void:
	var entry: Dictionary = _world_loops[key]
	if not bool(entry["on"]):
		return
	entry["on"] = false
	_world_loops[key] = entry

	var player := entry["player"] as AudioStreamPlayer3D
	if not is_instance_valid(player):
		return
	var tween := _fade_world_player(key, player, MIN_DB)
	if tween != null:
		tween.tween_callback(_release_world_player.bind(key))


## Hält den Spieler an, sofern er inzwischen nicht wieder gebraucht wird. Der
## Knoten bleibt stehen: ihn wegzuwerfen und beim nächsten Schwenk neu zu bauen
## wäre teurer als ein angehaltener Spieler, der nichts mischt.
func _release_world_player(key: int) -> void:
	if not _world_loops.has(key):
		return
	var entry: Dictionary = _world_loops[key]
	if bool(entry["on"]):
		return
	var player := entry["player"] as AudioStreamPlayer3D
	if is_instance_valid(player):
		player.stop()


func _fade_world_player(key: int, player: AudioStreamPlayer3D, target_db: float) -> Tween:
	_kill_world_tween(key)
	if not player.playing:
		player.play(loop_offset(player.stream.get_length(), key))
		player.volume_db = MIN_DB
	var tween := create_tween()
	tween.tween_property(player, ^"volume_db", target_db, WORLD_LOOP_FADE_SECONDS)
	_world_tweens[key] = tween
	return tween


func _kill_world_tween(key: int) -> void:
	var running: Tween = _world_tweens.get(key) as Tween
	if running != null and running.is_valid():
		running.kill()
	_world_tweens.erase(key)


## Schaltet alle Welt-Schleifen ab (Einstellung aus). Der nächste Takt lässt sie
## wieder anlaufen, sobald die Einstellung zurückkommt.
func _silence_world_loops() -> void:
	for key in _world_loops:
		_stop_world_loop(key)


# --- Reine Helfer der Welt-Schleifen (statisch, unit-testbar) ----------------

## Entfernung zweier Punkte **auf dem Boden** – die Höhe zählt nicht mit.
##
## Gebäude stehen unterschiedlich hoch, und ein Rathaus wäre sonst allein wegen
## seines Dachs weiter weg als das Haus daneben.
static func ground_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


## Startversatz einer Schleife innerhalb ihrer Länge, aus `seed_value`.
##
## Der goldene Schnitt als Schrittweite streut aufeinanderfolgende Werte
## gleichmäßig über die Länge – zwei benachbarte Gebäude bekommen damit
## garantiert weit auseinanderliegende Einsätze und nicht zufällig denselben.
## Deterministisch, damit derselbe Staat zweimal gleich klingt.
static func loop_offset(length_seconds: float, seed_value: int) -> float:
	if length_seconds <= 0.0:
		return 0.0
	return fposmod(float(absi(seed_value)) * 0.6180339887498949, 1.0) * length_seconds


## Tonhöhe nach einem Halbton-Versatz. Zwölf Halbtöne sind eine Oktave.
static func transpose(pitch: float, semitones: float) -> float:
	if is_zero_approx(semitones):
		return pitch
	return maxf(0.01, pitch * pow(2.0, semitones / 12.0))


## Wie lange ein Moment auf seinen Platz wartet – oder `-1`, wenn er entfällt.
##
## Statisch und seiteneffektfrei, weil das die ganze Regel der Staffelung ist:
## der erste Moment kommt sofort, jeder weitere rückt hinter den vorigen, und was
## zu weit hinten läge, kommt gar nicht. Ohne Uhr prüfbar.
static func moment_delay(now: float, free_at: float) -> float:
	var wait: float = maxf(0.0, free_at - now)
	return -1.0 if wait > MOMENT_MAX_WAIT_SECONDS else wait


## Der Spieler einer Welt-Schleife.
##
## `unit_size` ist die Entfernung, bis zu der der Klang unvermindert steht, und
## `max_distance` der harte Schnitt. Beide hängen an der Hörweite aus den Daten:
## so entscheidet die `.tres` über die Reichweite und nicht eine Konstante im
## Code – ein leiseres Gebäude ist damit eine Zahl in einer Datei.
static func make_world_player(data: AmbienceData, stream: AudioStream) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.bus = String(BUS_SFX if data.bus == "SFX" else BUS_AMBIENCE)
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.unit_size = maxf(data.world_radius() * 0.5, 1.0)
	player.max_distance = maxf(data.world_radius() * 1.6, 1.0)
	player.volume_db = MIN_DB
	return player


# --- Zugriff ----------------------------------------------------------------

func _settings() -> SettingsStore:
	return get_node_or_null(^"/root/Settings") as SettingsStore


## Der gespeicherte Wert eines Lautstärke-Reglers (0..1), notfalls sein
## Standardwert. Ohne `Settings`-Autoload gilt die Voreinstellung – ein Test soll
## nicht in Stille laufen, nur weil er kein Autoload gestellt hat.
func _volume_of(key: StringName) -> float:
	var settings := _settings()
	var fallback: Variant = SettingsStore.defaults().get(String(key), 1.0)
	if settings == null:
		return float(fallback)
	return float(settings.get_value(key, fallback))
