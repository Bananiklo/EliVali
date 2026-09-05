extends Resource
class_name MusicLayerData
## Eine Musikschicht (HT-225, Epic HT-E44).
##
## Die Musik ist **kein** Stück, das gewechselt wird, sondern ein Stapel aus
## Schichten, die alle gleichzeitig und synchron laufen. Die Intensität ist
## deshalb keine Auswahl, sondern eine Lautstärke: eine Schicht wird ein- oder
## ausgeblendet, die Wiedergabeposition bleibt unangetastet.
##
## Warum so? Weil das Ticket „Wechsel per Überblendung, nie als Schnitt"
## verlangt. Zwischen zwei getrennten Stücken ist ein sauberer Wechsel Glücksache
## — er trifft die Taktgrenze nicht und die Tonart selten. Bei Schichten
## desselben Stücks gibt es die Frage gar nicht: es läuft weiter, es kommt nur
## etwas dazu.
##
## Daraus folgt eine Bedingung, die jede neue Schicht erfüllen muss: **gleiches
## Tempo, gleiche Taktzahl, gleiche Tonart** wie alle anderen. Sonst laufen sie
## auseinander, und aus der Überblendung wird ein Nebeneinander.

## Schlüssel der Schicht (`pad`, `pulse`, `lift`). Zugleich der Name, unter dem
## der Datei-Vorrang unter `res://Audio/Music/<id>.wav` sucht.
@export var id: StringName = &""

## Ab welchem Staatslevel diese Schicht zu hören ist.
##
## Der Wert steht hier und nicht als Konstante im `AudioDirector`, weil er
## Balancing ist: wann sich der Staat „größer anhören" soll, verschiebt sich mit
## der Levelkurve. `1` heißt „von Anfang an" — mindestens eine Schicht muss das
## haben, sonst startet das Spiel stumm.
@export_range(1, 20, 1) var min_state_level: int = 1

## Pegel dieser Schicht, wenn sie voll zu hören ist, in Dezibel. Die Begleitung
## soll die Grundfläche stützen und nicht übertönen — deshalb liegen `pulse` und
## `lift` unter `pad`.
@export_range(-30.0, 0.0, 0.5) var base_volume_db: float = 0.0

## Bleibt diese Schicht auch im Menü-Kontext hörbar (Pause, Startbildschirm)?
##
## Das Ticket verlangt für Menüs „eine eigene, ruhigere Stufe". Umgesetzt ist das
## als Teilmenge: die Grundfläche bleibt, alles Treibende geht weg, und der
## Tiefpass auf dem Musik-Bus legt sich darüber.
@export var keep_in_menu: bool = false

## Reihenfolge im Stapel — nur für die Anzeige und die Erzeugung, hörbar ist sie
## nicht. Ohne sie entschiede die Reihenfolge der Dateinamen im Ordner.
@export var sort_order: int = 0

## Das Rezept für `ToneForge.synth_loop()` (Aufbau siehe dort). Es muss `bpm`,
## `bars` und `beats_per_bar` enthalten — daraus ergibt sich die Länge, und nur
## wenn die bei allen Schichten gleich herauskommt, bleiben sie synchron.
@export var recipe: Dictionary = {}
