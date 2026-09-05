extends RefCounted
class_name ToneForge
## Klang-Synthese zur Laufzeit (Epic HT-E44).
##
## Warum überhaupt selbst rechnen? Weil das Projekt keine Audiodateien mitbringt
## und auch keine mitbringen soll: `.gitattributes` steht auf `* text=auto`,
## Binärdaten gehören hier nicht ins Repo, und jede fremde Datei zöge eine
## Lizenzfrage nach sich. Ein Rezept-Dictionary ist Text, versionierbar,
## nachvollziehbar – und eine Schleife lässt sich mathematisch nahtlos machen,
## statt sie in einem Editor „gut genug" zu schneiden.
##
## Der `AudioDirector` sucht zu jeder Klang-id trotzdem **zuerst** eine Datei
## unter `res://Audio/`. Diese Klasse ist also der Rückfall, nicht die Sperre:
## wird später ein gekaufter Klangsatz abgelegt, ändert sich keine Zeile Code.
##
## Alles hier ist **statisch und seiteneffektfrei** – gleiches Rezept, gleiche
## Bytes. Das macht die Synthese im Headless-Test prüfbar (Rahmenzahl, Format,
## Spitzenpegel, Schleifenstoß) und erlaubt es, Ergebnisse bedenkenlos zu cachen.
##
## ## Aufbau eines Rezepts
## Ein Rezept ist ein `Dictionary`, damit es unverändert in einer `.tres` liegen
## kann (`SoundData.recipe`, `MusicLayerData.recipe`) – ohne dass für jeden
## Klangparameter eine eigene `@export`-Zeile nötig wäre.
## [codeblock]
## {
##     "seconds": 0.26,          # Gesamtlänge; bei synth_loop aus bpm/bars
##     "peak": 0.7,              # Zielpegel nach der Normierung (optional)
##     "seed": 12345,            # Startwert des Rauschens (optional, deterministisch)
##     "layers": [
##         {
##             "wave": "sine",          # sine | triangle | square | saw | noise
##             "notes": [440.0, 550.0], # Tonfolge; eine Zahl = ein Ton
##             "glide": false,          # true = gleiten statt springen
##             "note_seconds": 0.0,     # Länge je Ton (0 = gleichmäßig aufteilen)
##             "gain": 1.0,             # Mischpegel dieser Schicht
##             "delay": 0.0,            # Einsatz nach so vielen Sekunden
##             "seconds": 0.0,          # Eigene Länge (0 = bis zum Schluss)
##             "attack": 0.005,         # Einschwingen
##             "sustain": 0.0,          # Anteil der Länge auf vollem Pegel
##             "curve": 2.0,            # Abkling-Exponent (1 = linear, >1 = perkussiv)
##             "lowpass": 0.0,          # Grenzfrequenz in Hz (0 = aus)
##             "highpass": 0.0,         # Grenzfrequenz in Hz (0 = aus)
##             "quantize": true,        # nur synth_loop: auf ganze Zyklen runden
##         },
##     ],
## }
## [/codeblock]
## Fehlende Schlüssel haben Voreinstellungen; ein leeres Rezept liefert einen
## kurzen stummen Klang statt `null`. Ein Rezept darf also unvollständig sein –
## es soll nie ein Grund für einen Absturz werden.

## Abtastrate der **zur Laufzeit** gerechneten Klänge. Bewusst niedrig: die
## Klänge sind kurz und weich, 22 kHz spart die Hälfte an Speicher und – was auf
## dem Handy mehr zählt – die Hälfte der Rechenzeit beim Spielstart. **Ein** Wert
## für alles, damit Klänge und Musikschichten nie unterschiedliche Formate haben.
const MIX_RATE: int = 22050

## Abtastrate der **abgelegten** Klangdateien (HT-201). `Tools/GenerateAudio.gd`
## rechnet mit ihr, weil eine Datei einmal entsteht und danach nur noch gelesen
## wird: dort kostet die höhere Auflösung keine Spielzeit und nimmt den naiven
## Wellenformen einen Teil ihres Aliasings.
##
## Die Rate ist deshalb ein **Parameter** und keine zweite Konstante: jede
## Rechnung unten nimmt sie entgegen und fällt auf [constant MIX_RATE] zurück.
## Ohne das gäbe es zwei Sätze Formeln, die auseinanderlaufen können.
const EXPORT_RATE: int = 44100

## Spitzenpegel, auf den jedes Ergebnis normiert wird. Die einheitliche Lautheit
## ist ein ausdrückliches Ziel des Epics: die Feinabstimmung zwischen den Klängen
## läuft danach über `gain_db` in der jeweiligen `.tres`, nicht über zufällig
## unterschiedlich laute Rezepte.
const TARGET_PEAK: float = 0.7

## Harte Obergrenze für einen Effektklang. Ein Klang, der länger dauert, ist kein
## Feedback mehr, sondern eine Unterbrechung – deshalb wird er gekürzt und die
## Ursache gemeldet, statt sie durchzulassen.
const MAX_SFX_SECONDS: float = 1.2

## Überblendung am Schleifenstoß. ~30 ms sind lang genug, damit kein Knacken
## bleibt, und kurz genug, dass die Musik nicht hörbar „atmet".
const CROSSFADE_SECONDS: float = 0.03

## Voreinstellung, wenn ein Rezept keine Länge nennt.
const DEFAULT_SECONDS: float = 0.2

## Voreinstellung des Rauschens, damit dieselbe Ressource immer gleich klingt.
const DEFAULT_SEED: int = 20_251_105


## Erzeugt einen einmaligen Klang aus einem Rezept.
##
## Das Ergebnis ist immer 16 Bit, mono, [constant MIX_RATE] und auf den
## Zielpegel normiert – ohne Schleife. Ein Rezept ohne Schichten liefert einen
## stummen, aber gültigen Stream: der `AudioDirector` soll an fehlerhaften Daten
## nicht scheitern.
static func synth(recipe: Dictionary, rate: int = MIX_RATE) -> AudioStreamWAV:
	var seconds: float = _seconds_of(recipe)
	if seconds > MAX_SFX_SECONDS:
		push_warning(
			"ToneForge: Rezept ist %.2f s lang – auf %.2f s gekürzt."
				% [seconds, MAX_SFX_SECONDS]
		)
		seconds = MAX_SFX_SECONDS

	var frames: int = frame_count(seconds, rate)
	var samples: PackedFloat32Array = _render(recipe, frames, 0.0, rate)
	normalize(samples, _peak_of(recipe))
	return _to_stream(samples, false, frames, rate)


## Erzeugt eine nahtlos schleifende Tonspur (Musikschicht, HT-225).
##
## Nahtlos heißt hier nicht „ungefähr": die Länge ergibt sich aus `bpm`, `bars`
## und `beats_per_bar` und wird auf ganze Rahmen gerundet; Frequenzen werden auf
## ganze Zyklen je Schleife gerundet (abschaltbar je Schicht); und über den
## Schleifenstoß wird ein zusätzlich erzeugter Schwanz mit einer
## Gleichleistungs-Rampe eingemischt. Ein Stoß ist damit strukturell
## ausgeschlossen und nicht bloß unwahrscheinlich.
static func synth_loop(recipe: Dictionary, rate: int = MIX_RATE) -> AudioStreamWAV:
	var seconds: float = loop_seconds(recipe)
	var frames: int = frame_count(seconds, rate)
	var tail: int = mini(frame_count(CROSSFADE_SECONDS, rate), frames)

	# Die Quantisierung braucht die **tatsächliche** Schleifenlänge in Sekunden,
	# nicht die gewünschte: gerundet wird auf Rahmen, und ein halber Rahmen
	# Abweichung reicht für ein hörbares Knacken nach ein paar Durchläufen.
	var exact_seconds: float = float(frames) / float(rate)
	var samples: PackedFloat32Array = _render(recipe, frames + tail, exact_seconds, rate)
	_fold_tail(samples, frames, tail)
	samples.resize(frames)

	normalize(samples, _peak_of(recipe))
	return _to_stream(samples, true, frames, rate)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) ---------------

## Rahmenzahl einer Dauer bei `rate`. Mindestens 1, damit ein versehentliches
## `seconds = 0` keinen leeren Stream erzeugt.
static func frame_count(seconds: float, rate: int = MIX_RATE) -> int:
	return maxi(1, int(roundf(maxf(seconds, 0.0) * float(rate))))


## Länge einer Schleife aus dem Rezept: entweder ausdrücklich (`seconds`) oder
## musikalisch aus `bpm`, `bars` und `beats_per_bar`. Die musikalische Form hat
## Vorrang – sie ist die, die drei Schichten garantiert gleich lang macht.
static func loop_seconds(recipe: Dictionary) -> float:
	var bpm: float = float(recipe.get("bpm", 0.0))
	if bpm > 0.0:
		var bars: float = maxf(1.0, float(recipe.get("bars", 4)))
		var beats: float = maxf(1.0, float(recipe.get("beats_per_bar", 4)))
		return bars * beats * 60.0 / bpm
	return _seconds_of(recipe)


## Rundet eine Frequenz so, dass sie in `seconds` ganze Schwingungen vollendet.
## Genau das macht den Schleifenstoß für diese Stimme unhörbar – der Ton steht
## am Ende wieder auf derselben Phase wie am Anfang. Sehr tiefe Frequenzen
## bleiben unangetastet, dort verschöbe das Runden die Tonhöhe hörbar.
static func quantize_frequency(freq: float, seconds: float) -> float:
	if freq <= 0.0 or seconds <= 0.0:
		return freq
	var cycles: float = roundf(freq * seconds)
	if cycles < 1.0:
		return freq
	return cycles / seconds


## Skaliert die Probenwerte so, dass die größte Auslenkung genau `peak` ist.
## Eine stumme Spur bleibt stumm (kein Teilen durch null, kein Aufblasen von
## Rundungsresten zu Rauschen). Verändert `samples` an Ort und Stelle.
static func normalize(samples: PackedFloat32Array, peak: float = TARGET_PEAK) -> void:
	var loudest: float = 0.0
	for value in samples:
		loudest = maxf(loudest, absf(value))
	if loudest <= 0.00001:
		return
	var factor: float = peak / loudest
	for i in samples.size():
		samples[i] = samples[i] * factor


# --- Synthese ---------------------------------------------------------------

## Mischt alle Schichten eines Rezepts in einen Puffer von `frames` Rahmen.
## `loop_seconds` > 0 schaltet die Frequenz-Quantisierung ein (Schleifenbetrieb).
static func _render(
	recipe: Dictionary, frames: int, loop_length: float, rate: int = MIX_RATE
) -> PackedFloat32Array:
	var samples := PackedFloat32Array()
	samples.resize(frames)

	var layers: Array = recipe.get("layers", []) as Array
	var rng := RandomNumberGenerator.new()
	rng.seed = int(recipe.get("seed", DEFAULT_SEED))

	for entry in layers:
		var layer := entry as Dictionary
		if layer == null:
			continue
		_render_layer(layer, samples, frames, loop_length, rng, rate)

	return samples


## Eine einzelne Stimme: Tonfolge, Hüllkurve, Filter – additiv in `samples`.
static func _render_layer(
	layer: Dictionary,
	samples: PackedFloat32Array,
	frames: int,
	loop_length: float,
	rng: RandomNumberGenerator,
	rate: int = MIX_RATE
) -> void:
	var gain: float = float(layer.get("gain", 1.0))
	if is_zero_approx(gain):
		return

	var start: int = clampi(frame_count_floor(float(layer.get("delay", 0.0)), rate), 0, frames)
	var own_seconds: float = float(layer.get("seconds", 0.0))
	var length: int = frames - start
	if own_seconds > 0.0:
		length = mini(length, frame_count(own_seconds, rate))
	if length <= 0:
		return

	var notes: PackedFloat32Array = _notes_of(layer, loop_length)
	var glide: bool = bool(layer.get("glide", false))
	var wave: String = String(layer.get("wave", "sine"))
	var attack: float = maxf(0.0, float(layer.get("attack", 0.005)))
	var sustain: float = clampf(float(layer.get("sustain", 0.0)), 0.0, 1.0)
	var curve: float = maxf(0.05, float(layer.get("curve", 2.0)))

	# Länge eines Tons in Rahmen. Ohne eigene Angabe teilt sich die Stimme
	# gleichmäßig auf ihre Töne auf – so wird aus `notes` ohne weiteres Zutun
	# ein Arpeggio oder ein Dreiklang.
	var note_frames: int = length
	if not glide and notes.size() > 1:
		var note_seconds: float = float(layer.get("note_seconds", 0.0))
		note_frames = (
			frame_count(note_seconds, rate) if note_seconds > 0.0
			else maxi(1, int(length / notes.size()))
		)

	# Einpolige Filter: ein Zustand je Richtung, über die ganze Stimme geführt.
	var lowpass: float = float(layer.get("lowpass", 0.0))
	var highpass: float = float(layer.get("highpass", 0.0))
	var lp_coeff: float = _filter_coefficient(lowpass, rate)
	var hp_coeff: float = _filter_coefficient(highpass, rate)
	var lp_state: float = 0.0
	var hp_state: float = 0.0

	var phase: float = 0.0
	for i in length:
		var progress: float = float(i) / float(length)
		var freq: float = 0.0
		var envelope: float = 0.0

		if glide or notes.size() == 1:
			freq = _glide_frequency(notes, progress)
			envelope = _envelope(
				float(i) / float(length), attack / _to_seconds(length, rate), sustain, curve
			)
		else:
			var note_index: int = mini(int(i / note_frames), notes.size() - 1)
			var in_note: int = i - note_index * note_frames
			var note_length: int = mini(note_frames, length - note_index * note_frames)
			freq = notes[note_index]
			envelope = _envelope(
				float(in_note) / float(maxi(note_length, 1)),
				attack / _to_seconds(note_length, rate),
				sustain,
				curve
			)

		phase = fmod(phase + freq / float(rate), 1.0)
		var value: float = _wave(wave, phase, rng) * envelope * gain

		if lp_coeff > 0.0:
			lp_state += (value - lp_state) * lp_coeff
			value = lp_state
		if hp_coeff > 0.0:
			hp_state += (value - hp_state) * hp_coeff
			value -= hp_state

		samples[start + i] = samples[start + i] + value


## Grundwellenformen. Unbekannte Namen fallen auf den Sinus zurück – ein
## Tippfehler im Rezept soll leiser klingen, nicht lauter krachen.
static func _wave(kind: String, phase: float, rng: RandomNumberGenerator) -> float:
	match kind:
		"noise":
			return rng.randf_range(-1.0, 1.0)
		"square":
			return 1.0 if phase < 0.5 else -1.0
		"saw":
			return 2.0 * phase - 1.0
		"triangle":
			return 1.0 - 4.0 * absf(phase - 0.5)
		_:
			return sin(TAU * phase)


## Hüllkurve über einen Ton, `progress` läuft 0..1.
## Erst linear einschwingen (gegen das Knacken am Einsatz), dann optional halten,
## dann mit `curve` abklingen: >1 klingt perkussiv, 1 linear, <1 lange stehend.
static func _envelope(progress: float, attack: float, sustain: float, curve: float) -> float:
	if progress < attack and attack > 0.0:
		return progress / attack
	var tail_start: float = attack + (1.0 - attack) * sustain
	if progress < tail_start:
		return 1.0
	var tail: float = 1.0 - tail_start
	if tail <= 0.0:
		return 0.0
	return pow(1.0 - (progress - tail_start) / tail, curve)


## Tonhöhe beim Gleiten: linear zwischen erstem und letztem Ton der Folge.
static func _glide_frequency(notes: PackedFloat32Array, progress: float) -> float:
	if notes.is_empty():
		return 0.0
	if notes.size() == 1:
		return notes[0]
	return lerpf(notes[0], notes[notes.size() - 1], clampf(progress, 0.0, 1.0))


## Die Tonfolge einer Schicht als Frequenzen. `notes` (Liste) hat Vorrang vor
## `freq` (Einzelwert); im Schleifenbetrieb wird jeder Ton auf ganze Zyklen
## gerundet, sofern die Schicht das nicht abbestellt.
static func _notes_of(layer: Dictionary, loop_length: float) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	var raw: Variant = layer.get("notes", layer.get("freq", 0.0))
	if raw is Array or raw is PackedFloat32Array:
		for value in raw:
			result.append(float(value))
	else:
		result.append(float(raw))
	if result.is_empty():
		result.append(0.0)

	if loop_length > 0.0 and bool(layer.get("quantize", true)):
		for i in result.size():
			result[i] = quantize_frequency(result[i], loop_length)
	return result


## Beiwerk der Filter: Koeffizient eines einpoligen Tiefpasses. 0 = Filter aus.
static func _filter_coefficient(cutoff_hz: float, rate: int = MIX_RATE) -> float:
	if cutoff_hz <= 0.0:
		return 0.0
	return clampf(1.0 - exp(-TAU * cutoff_hz / float(rate)), 0.0, 1.0)


## Blendet den über die Schleifenlänge hinaus erzeugten Schwanz in den Kopf.
## Gleichleistungs-Rampe (Wurzel statt linear), damit der Pegel über den Stoß
## hinweg konstant bleibt – linear überblendet fiele er in der Mitte hörbar ab.
static func _fold_tail(samples: PackedFloat32Array, frames: int, tail: int) -> void:
	for i in tail:
		var t: float = float(i) / float(tail)
		var head_gain: float = sqrt(t)
		var tail_gain: float = sqrt(1.0 - t)
		samples[i] = samples[i] * head_gain + samples[frames + i] * tail_gain


## Puffer -> `AudioStreamWAV` (16 Bit, mono). Die Schleifenmarken werden hier
## gesetzt und nirgends sonst, damit „Schleife" und „Rahmenzahl" nicht
## auseinanderlaufen können.
static func _to_stream(
	samples: PackedFloat32Array, looping: bool, frames: int, rate: int = MIX_RATE
) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(frames * 2)
	for i in frames:
		var value: int = clampi(int(roundf(samples[i] * 32767.0)), -32768, 32767)
		bytes.encode_s16(i * 2, value)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = bytes
	if looping:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = frames
	return stream


## Länge aus dem Rezept, mit Voreinstellung.
static func _seconds_of(recipe: Dictionary) -> float:
	return maxf(0.01, float(recipe.get("seconds", DEFAULT_SECONDS)))


## Zielpegel aus dem Rezept, mit Voreinstellung.
static func _peak_of(recipe: Dictionary) -> float:
	return clampf(float(recipe.get("peak", TARGET_PEAK)), 0.0, 1.0)


## Rahmen -> Sekunden. Gegenstück zu [method frame_count], für die Hüllkurve.
static func _to_seconds(frames: int, rate: int = MIX_RATE) -> float:
	return maxf(float(frames) / float(rate), 0.0001)


## Rahmenzahl einer Verzögerung – abgerundet, damit ein Einsatz nie über das
## Ende hinausrutscht.
static func frame_count_floor(seconds: float, rate: int = MIX_RATE) -> int:
	return maxi(0, int(floorf(maxf(seconds, 0.0) * float(rate))))
