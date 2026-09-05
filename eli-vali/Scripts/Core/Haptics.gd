extends RefCounted
class_name Haptics
## Vibration als Rückmeldung (HT-226, Epic HT-E44).
##
## Auf dem Handy ersetzt ein kurzer Impuls das, was am Schreibtisch der
## Klick-Widerstand einer Maustaste ist: die Bestätigung, dass die Eingabe
## angekommen ist. Ohne ihn bleibt zwischen „getippt" und „passiert" eine Lücke,
## die der Spieler mit Unsicherheit füllt.
##
## **Rein statisch und kein Autoload.** Es gibt keinen Zustand zu halten außer
## der Frage, ob das Gerät überhaupt vibrieren kann — und die ändert sich zur
## Laufzeit nicht. Ein weiteres Autoload in einer 24 Einträge langen Liste wäre
## Ballast für eine einzige Funktion.
##
## **Auf dem Desktop passiert nichts, und zwar geräuschlos.** [method pulse]
## erreicht `Input.vibrate_handheld()` dort gar nicht erst: [method is_supported]
## fragt vorher `OS.has_feature("mobile")`. Das ist der Unterschied zwischen
## „wirkungslos" und „wirkungslos ohne Warnungen", und Letzteres verlangt das
## Ticket ausdrücklich.
##
## **Ausgelöst wird nicht hier.** Die Vibration hängt an `SoundData.haptic_ms`
## und läuft mit dem Klang los (siehe `AudioDirector.play_sfx`). So steht die
## Liste der Ereignisse, die sich „anfühlen" sollen, genau einmal im Projekt —
## und die Entprellung aus HT-223 schützt automatisch auch den Impuls.

## Gebäude gesetzt. Der häufigste Impuls im Spiel und deshalb der kürzeste:
## alles, was man hundertmal spürt, muss knapp sein.
const MS_LIGHT: int = 10

## Ausbau fertig. Ein Schritt, der Geld gekostet hat und auf sich warten ließ —
## er darf deutlicher ankommen als ein Setzen.
const MS_MEDIUM: int = 22

## Blockierte Aktion. **Länger als jeder Erfolg**, und das ist der ganze Punkt:
## das Ticket verlangt unterschiedliche Längen für Erfolg und Fehler, weil der
## Daumen den Unterschied schneller erkennt als das Auge den Toast liest.
const MS_ERROR: int = 45

## Staatslevel-Aufstieg. Das seltenste der vier Ereignisse und das größte.
const MS_TRIUMPH: int = 60

# Ob das Gerät vibrieren kann. Einmal ermittelt: `OS.has_feature` ist ein
# Zeichenketten-Vergleich, und diese Frage kommt bei jedem gesetzten Gebäude.
# `-1` = noch nicht ermittelt, sonst 0/1.
static var _supported: int = -1


## Vibriert für `duration_ms` Millisekunden — wenn das Gerät es kann und der
## Spieler es eingeschaltet gelassen hat.
##
## Die Reihenfolge der Prüfungen ist Absicht: erst die billigste (`0` = gar
## nichts gewollt), dann das Gerät, dann die Einstellung. Auf dem Desktop endet
## der Aufruf damit nach zwei Vergleichen und erreicht weder die Einstellung noch
## die Engine.
static func pulse(duration_ms: int) -> void:
	if duration_ms <= 0:
		return
	if not is_supported():
		return
	if not enabled():
		return
	Input.vibrate_handheld(duration_ms)


## Kann dieses Gerät überhaupt vibrieren? Auf Desktop und im kopflosen Betrieb
## immer `false`.
static func is_supported() -> bool:
	if _supported < 0:
		_supported = 1 if OS.has_feature("mobile") else 0
	return _supported == 1


## Will der Spieler Vibration? Voreinstellung ist **an** — die Rückmeldung im
## Daumen ist auf dem Handy Teil der Bedienung, kein Effekt, und wer sie nicht
## mag, schaltet sie im Pause-Menü ab.
##
## Ohne laufendes `Settings`-Autoload (Unit-Test) gilt die Voreinstellung.
static func enabled() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return true
	var settings := tree.root.get_node_or_null(^"Settings") as SettingsStore
	if settings == null:
		return true
	return settings.get_bool(SettingsStore.KEY_HAPTICS)
