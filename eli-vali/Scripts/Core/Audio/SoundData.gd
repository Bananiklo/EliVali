extends Resource
class_name SoundData
## Ein Klang des Spiels als Datei, nicht als Codezeile (HT-224, Epic HT-E44).
##
## Dasselbe Muster wie `BuildingData`, `SkillData` oder `SynergyRuleData`: was
## sich beim Feinschliff ändert, liegt in `Data/`, nicht im Skript. Ein Klang
## lauter zu drehen, tiefer zu stimmen oder aus dem Spiel zu nehmen ist damit
## eine Änderung an einer `.tres` — ohne dass jemand `AudioManager.gd` aufmacht.
##
## Der Klang selbst steht in [member recipe] als Rezept für `ToneForge`. Warum
## ein `Dictionary` und keine zwei Dutzend `@export`-Zeilen? Weil die Rezepte
## sehr verschieden aussehen: ein Bau-Klick ist eine Schicht mit zwei Tönen, eine
## Fanfare sind drei Schichten mit Versatz. Als Felder ausbuchstabiert wären das
## lauter Zeilen, die bei jedem zweiten Klang leer stehen.
##
## Liegt eine echte Audiodatei unter `res://Audio/SFX/<id>.wav`, gewinnt sie
## gegen das Rezept (siehe `AudioDirector`). Alles andere in dieser Ressource —
## Bus, Pegel, Tonhöhen-Streuung, Wiederhol-Sperre, Vibration — gilt dann
## trotzdem weiter: die Datei ersetzt den Klang, nicht seine Rolle im Spiel.

## Der Schlüssel, unter dem das Spiel diesen Klang anfordert
## (`AudioManager.play_sfx(&"build_place")`). Aufrufer kennen nur diese id, nie
## einen Dateipfad — genau das ist die Trennung, die HT-223 verlangt.
@export var id: StringName = &""

## Auf welchem Bus der Klang landet. Weltklänge (bauen, abreißen, fertig werden)
## gehören auf `SFX`, Oberflächen-Klänge (Menü, Karten, Skills) auf `UI` — sonst
## könnte der Spieler das eine nicht ohne das andere leiser drehen.
@export_enum("SFX", "UI") var bus: String = "SFX"

## Feinabstimmung gegenüber den anderen Klängen, in Dezibel. Die grobe Lautheit
## macht `ToneForge` schon (jedes Rezept wird auf denselben Spitzenpegel
## normiert); hier steht nur noch, was ein Klang *im Verhältnis* leiser oder
## lauter sein soll. Der Fehlerklang etwa ist bewusst zurückgenommen.
@export_range(-24.0, 6.0, 0.5) var gain_db: float = 0.0

## Grundstimmung des Klangs. 1.0 = wie erzeugt, 2.0 = eine Oktave höher.
@export_range(0.25, 4.0, 0.01) var pitch: float = 1.0

## Zufällige Streuung der Tonhöhe je Abspielen, als Anteil von [member pitch]
## (0.06 = ±6 %).
##
## Der Grund steht ausdrücklich im Ticket: zehn Häuser hintereinander sollen
## nicht klingen wie zehnmal dieselbe Datei. Ein paar Prozent reichen dafür —
## mehr klingt verstimmt, nicht lebendig.
@export_range(0.0, 0.25, 0.01) var pitch_jitter: float = 0.0

## Kürzeste Zeit zwischen zwei Ausgaben dieses Klangs, in Sekunden.
##
## Die Entprellung im `AudioDirector` verhindert nur den doppelten Klang im
## *selben Frame*. Beim Wischen über die Bau-Leiste kommen die Tipp-Ereignisse
## aber über viele Frames verteilt und würden rattern. `0` heißt: nur die
## Frame-Regel gilt.
@export_range(0.0, 1.0, 0.01) var retrigger_seconds: float = 0.0

## Länge der Vibration, die dieser Klang auslöst, in Millisekunden (HT-226).
## `0` = keine.
##
## Die Haptik hängt bewusst hier und nicht an einem zweiten Satz Signale: sonst
## stünde die Liste der wichtigen Spielereignisse zweimal im Projekt und liefe
## irgendwann auseinander. Wer den Klang bekommt, bekommt auch den Impuls —
## einschließlich der Entprellung, die beides schützt.
@export_range(0, 120, 1) var haptic_ms: int = 0

## Das Rezept für `ToneForge` (Aufbau siehe dort). Leer = stumm, aber gültig.
@export var recipe: Dictionary = {}
