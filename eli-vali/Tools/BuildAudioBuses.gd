extends SceneTree
## Erzeugt `Data/Audio/DefaultBusLayout.tres` (HT-223, Epic HT-E44).
##
## Das Bus-Layout wird – wie das Theme (`Tools/BuildTheme.gd`) – nicht von Hand
## gepflegt, sondern aus Code erzeugt. Grund ist derselbe: ein `.tres` mit
## Effekt-Unterressourcen ist im Diff unlesbar, und die Namen der Busse stehen
## bereits als Konstanten im `AudioDirector`. Zwei Quellen der Wahrheit für
## „welche Busse gibt es" wären eine zu viel.
##
## Ausführen nach jeder Änderung an den Bus-Konstanten:
##   Godot --headless --script res://Tools/BuildAudioBuses.gd
##
## Exit-Code 0 = Layout geschrieben, 1 = Fehler.
##
## ## Aufbau
##   Master
##    ├── Music     (mit Tiefpass, dauerhaft eingehängt)
##    ├── SFX
##    ├── UI
##    └── Ambience  (Klangbett, HT-207)
## Der Tiefpass auf dem Musik-Bus ist der Schalter für den Menü-Kontext
## (HT-225): im Spiel steht seine Grenzfrequenz oben und tut nichts, im Menü
## fährt sie herunter und die Musik rückt hörbar in den Hintergrund. Er wird
## **hier** eingehängt und nicht zur Laufzeit erzeugt, damit der Effekt beim
## Umschalten schon existiert und nicht erst gebaut werden muss.
##
## Sollte der Aufbau in einer Umgebung ohne Audio-Treiber scheitern, ist das
## kein Beinbruch: `AudioDirector._ensure_buses()` legt fehlende Busse zur
## Laufzeit selbst an. Das Layout ist die saubere Form, nicht die Bedingung.

const OUT_DIR: String = "res://Data/Audio"
const OUT_PATH: String = "res://Data/Audio/DefaultBusLayout.tres"

## Die Busse unterhalb des Masters, in dieser Reihenfolge.
const CHILD_BUSES: Array[String] = ["Music", "SFX", "UI", "Ambience"]

## Grenzfrequenz des Musik-Tiefpasses im Ruhezustand: über dem Hörbaren, der
## Effekt ist also hörbar wirkungslos, bis ihn jemand herunterfährt.
const MUSIC_LOWPASS_OPEN_HZ: float = 20000.0


func _initialize() -> void:
	_build_buses()

	var layout: AudioBusLayout = AudioServer.generate_bus_layout()
	if layout == null:
		printerr("BuildAudioBuses: AudioServer liefert kein Bus-Layout.")
		quit(1)
		return

	if not DirAccess.dir_exists_absolute(OUT_DIR):
		var err: int = DirAccess.make_dir_recursive_absolute(OUT_DIR)
		if err != OK:
			printerr("BuildAudioBuses: konnte %s nicht anlegen (Fehler %d)." % [OUT_DIR, err])
			quit(1)
			return

	var save_err: int = ResourceSaver.save(layout, OUT_PATH)
	if save_err != OK:
		printerr("BuildAudioBuses: Speichern nach %s fehlgeschlagen (Fehler %d)." % [OUT_PATH, save_err])
		quit(1)
		return

	print("BuildAudioBuses: %s geschrieben (%d Busse)." % [OUT_PATH, AudioServer.bus_count])
	quit(0)


## Bringt den laufenden `AudioServer` auf genau die gewünschte Form: Master plus
## die drei Kinder, alle auf Master gesendet, keine Altlasten daneben.
func _build_buses() -> void:
	# Auf einen nackten Master zurückschneiden: das Tool soll dasselbe Ergebnis
	# liefern, egal ob der Server frisch startet oder schon ein Layout geladen
	# hat. Von hinten löschen, damit die Indizes nicht wandern.
	for index in range(AudioServer.bus_count - 1, 0, -1):
		AudioServer.remove_bus(index)
	AudioServer.set_bus_name(0, "Master")

	for bus_name in CHILD_BUSES:
		var index: int = AudioServer.bus_count
		AudioServer.add_bus(index)
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, "Master")
		AudioServer.set_bus_volume_db(index, 0.0)
		AudioServer.set_bus_mute(index, false)

		if bus_name == "Music":
			AudioServer.add_bus_effect(index, _music_lowpass())


## Der Tiefpass des Musik-Busses – offen, also zunächst ohne hörbare Wirkung.
func _music_lowpass() -> AudioEffectLowPassFilter:
	var filter := AudioEffectLowPassFilter.new()
	filter.cutoff_hz = MUSIC_LOWPASS_OPEN_HZ
	return filter
