extends Resource
class_name AmbienceData
## Ein Klang, der **läuft**, statt zu antworten (Epic HT-E50).
##
## `SoundData` beschreibt eine Rückmeldung: ein Ereignis, ein kurzer Klang, aus.
## Diese Ressource beschreibt das Gegenteil – etwas, das da ist, solange eine
## Bedingung gilt: die Baustelle, solange gebaut wird (HT-202), der Wind,
## solange das Spiel läuft (HT-207), die Fabrik, solange die Kamera über ihr
## steht (HT-208).
##
## Warum eine eigene Ressource und nicht ein `SoundData` mit einem Häkchen?
## Weil eine Schleife andere Fragen beantwortet als ein Effektklang. Sie hat
## keine Tonhöhen-Streuung und keine Vibration (beides ergibt nur beim Einsatz
## Sinn), dafür drei Dinge, die ein Effektklang nie braucht: **ab wann** sie zu
## hören ist, **wie weit** man sie hört und **ob** sie im Menü stehen bleibt.
## Ein gemeinsamer Typ hätte an jedem zweiten Feld eine Fußnote „gilt nur für
## die andere Sorte".
##
## Zwei Ordner, eine Klasse:
##  - `Data/Audio/Ambience/` – das **Klangbett** (HT-207). Alle Schichten laufen
##    gleichzeitig, hörbar sind die, deren [member min_population] erreicht ist.
##  - `Data/Audio/Loops/` – **angeheftete** Schleifen (HT-202, HT-208). Sie
##    hängen an einem Gebäude und klingen aus dessen Richtung.
##
## Der Klang selbst steht wie überall als Rezept in [member recipe] und wird von
## `ToneForge.synth_loop()` gerechnet – nahtlos, weil dort die Schleife
## mathematisch geschlossen wird. Liegt eine Datei unter `res://Audio/Ambience/`
## bzw. `res://Audio/Buildings/`, gewinnt sie (gleicher Datei-Vorrang wie bei
## `SoundData`).

## Schlüssel, unter dem das Spiel diese Schleife anfordert. Zugleich der
## Dateiname des Datei-Vorrangs.
@export var id: StringName = &""

## Auf welchem Bus die Schleife landet. Das Klangbett gehört auf `Ambience` –
## nur so lässt es sich getrennt von den Handlungs-Klängen leiser drehen, was
## HT-207 ausdrücklich verlangt. Angeheftete Schleifen gehören zur Welt und
## damit auf `SFX`.
@export_enum("Ambience", "SFX") var bus: String = "Ambience"

## Pegel, wenn die Schleife voll zu hören ist, in Dezibel.
##
## Die Voreinstellung ist bewusst weit unten: eine Dauerschleife, die man
## bemerkt, ist zu laut. Sie soll auffallen, wenn sie **fehlt**, nicht, wenn sie
## da ist.
@export_range(-48.0, 0.0, 0.5) var base_volume_db: float = -18.0

## Ab welcher Einwohnerzahl diese Schicht des Klangbetts einsetzt (HT-207).
## `0` = von Anfang an; mindestens eine Schicht muss das haben, sonst startet
## das Spiel in völliger Stille.
##
## Der Wert steht hier und nicht als Konstante im `AudioDirector`, weil er
## Balancing ist: wann ein Staat „nach Stadt klingen" soll, verschiebt sich mit
## der Wachstumskurve.
@export var min_population: int = 0

## Bleibt diese Schicht im Pause-Menü hörbar? Das Ticket verlangt: „Im
## Pause-Menü verstummt das Klangbett nicht komplett, wird aber hörbar leiser."
## Umgesetzt als Teilmenge plus Dämpfung – die Natur bleibt, die Stadt geht.
@export var keep_in_menu: bool = true

## Hörweite einer angehefteten Schleife in **Zellen** (HT-208). `0` = nicht
## räumlich (Klangbett).
##
## In Zellen und nicht in Welt-Einheiten, weil das die Einheit ist, in der das
## Spiel denkt: „wenige Zellen weit" aus dem Ticket ist damit direkt eine Zahl
## und keine Umrechnung.
@export_range(0.0, 24.0, 0.5) var world_radius_cells: float = 0.0

## Reihenfolge im Klangbett – nur für die Erzeugung und die Anzeige. Ohne sie
## entschiede die Reihenfolge der Dateinamen im Ordner.
@export var sort_order: int = 0

## Rezept für `ToneForge.synth_loop()` (Aufbau siehe dort).
##
## Anders als bei den Musikschichten müssen die Längen hier **nicht** gleich
## sein – im Gegenteil: unterschiedlich lange Schleifen sind bei einem
## Klangbett das Mittel gegen den hörbaren Takt. Wind und Vögel treffen sich
## erst nach dem kleinsten gemeinsamen Vielfachen wieder.
@export var recipe: Dictionary = {}


## Hörweite in Welt-Einheiten. Die einzige Stelle, an der aus Zellen Meter
## werden – der Rest des Klang-Codes rechnet nie in Zellgrößen.
func world_radius() -> float:
	return world_radius_cells * GridState.CELL_SIZE


## Ist diese Schleife räumlich (hängt sie also an einem Ort in der Welt)?
func is_spatial() -> bool:
	return world_radius_cells > 0.0
