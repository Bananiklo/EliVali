extends RefCounted
class_name BuildTimes
## Bauzeit jedes Bauschritts (Epic HT-E33 – Säule "Bauen").
##
## Vorher war Fortschritt sofort: platzieren, bezahlen, fertig. Damit war die
## einzige Grenze das Geld – und wer genug hatte, konnte einen halben Staat in
## zehn Sekunden hinstellen. Eine Bauzeit macht aus jedem Schritt eine
## **Entscheidung mit Wartezeit**: was baue ich jetzt, was danach? Genau das ist
## der Takt, den ein zeitbasiertes Spiel braucht.
##
## Die Kurve steht hier und **nur** hier – eine Regel statt einer Zahl je
## `.tres` (gleiches Muster wie die Kostenkurve des Skill-Baums, HT-166). Wer
## die Bremse anders dosieren will, ändert diese Liste; kein Gebäudetyp hat eine
## eigene Meinung dazu.
##
## Die einzige Ausnahme sind die Großprojekte: sie tragen ihre Bauzeit selbst
## (`WonderData.build_time_minutes`), weil sie als Fern-Ziel bewusst in einer
## anderen Größenordnung liegen. Welche der beiden Quellen gilt, entscheidet
## `seconds_for()` – damit gibt es auch dafür genau eine Stelle.
##
## Reine Konstanten- und Funktionssammlung – wird nie instanziiert.

## Bauzeit je erreichter Stufe in Sekunden. Index 0 = das Platzieren auf Stufe 1,
## Index 1 = der Ausbau auf Stufe 2 und so weiter. Stufen über der Liste behalten
## den letzten Wert – ein siebtes Level bräuchte also keine Code-Änderung, nur
## einen weiteren Eintrag, wenn es anders lange dauern soll.
##
## Die Werte wachsen bewusst schneller als die Kennwerte: die ersten Stufen
## sollen im Fluss laufen, die späten sind Tagesziele.
const SECONDS_PER_LEVEL: Array[float] = [30.0, 60.0, 180.0, 300.0, 600.0, 600.0]

## Wie viele Bauten gleichzeitig laufen dürfen – die „Bauarbeiter" des Staates.
## Die zweite Hälfte der Bremse: ohne sie wäre eine Bauzeit nur eine
## Verzögerung, mit ihr wird sie zu einer Reihenfolge-Entscheidung.
##
## Steht hier neben der Kurve, weil beides dasselbe dosiert. Der
## `ConstructionManager` liest den Wert und zählt die belegten Plätze.
const BUILDER_COUNT: int = 3


## Bauzeit in Sekunden für den Schritt, der **auf** `level` führt: 1 ist das
## Platzieren, 2 der erste Ausbau. Auf die Liste geklemmt; ein Level unter 1
## zählt wie 1.
static func seconds_for_level(level: int) -> float:
	return SECONDS_PER_LEVEL[clampi(level - 1, 0, SECONDS_PER_LEVEL.size() - 1)]


## Bauzeit des Schritts auf `level` für einen konkreten Gebäudetyp. Ein
## Großprojekt bringt seine eigene mit (`WonderData.build_time_minutes`), jeder
## andere Typ folgt der Kurve.
static func seconds_for(data: BuildingData, level: int) -> float:
	var wonder := data as WonderData
	if wonder != null:
		return wonder.build_seconds()
	return seconds_for_level(level)


## Fertigstellungs-Zeitpunkt eines jetzt begonnenen Schritts als Unix-Zeit.
## Bewusst der **absolute** Zeitpunkt und nicht die Restzeit: nur so läuft ein
## Bau auch weiter, während das Spiel geschlossen ist (HT-92), ohne dass
## irgendwer etwas nachrechnen müsste.
static func completion_time(data: BuildingData, level: int, now: float) -> float:
	var seconds: float = seconds_for(data, level)
	return now + seconds if seconds > 0.0 else 0.0
