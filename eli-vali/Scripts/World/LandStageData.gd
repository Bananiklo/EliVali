extends Resource
class_name LandStageData
## Eine Ausbaustufe des Staatsgebiets (Epic HT-E29 – Säulen "Bauen" und
## "Progression").
##
## Der Staat fängt auf der ganzen Startplattform an; größer wird sie nicht durch
## einen Kauf, sondern durch das **Rathaus**: ab einer bestimmten Ausbaustufe des
## Rathauses wächst das Staatsgebiet, und die Karte wird gegen eine größere
## Plattform getauscht. Neues Bauland ist damit kein Posten auf der Rechnung,
## sondern die sichtbare Folge davon, dass der Staat selbst gewachsen ist.
##
## Eine Stufe beschreibt genau drei Dinge:
##  1. **ab wann** sie gilt (`required_town_hall_level`),
##  2. **wie groß** die bebaubare Fläche dann ist (`area_size`, mittiges Quadrat
##     im Grid),
##  3. **wie sie aussieht** (`map_scene` – die Plattform dieser Stufe).
##
## Bewusst reine Daten mit expliziten Werten: jede Stufe ist eine `.tres` in
## `Data/LandStages/` und lässt sich dort ohne Code-Änderung nachjustieren. Es
## gibt keine Wachstumsformel – drei Stufen, drei Dateien, drei ablesbare Zahlen.
##
## Welche Stufe gerade gilt, entscheidet der `LandStageManager`; hier stehen nur
## die Werte und **reine** Helfer darauf.

## Stabiler Schlüssel der Stufe (nur für Meldungen und Fehlersuche).
@export var id: StringName = &""

## Anzeigename für die Meldung beim Wachsen ("Größeres Staatsgebiet").
@export var display_name: String = ""

## Ab dieser Rathaus-Stufe gilt das Gebiet. 1 = die Startfläche.
@export var required_town_hall_level: int = 1

## Kantenlänge der bebaubaren Fläche in Zellen – ein mittiges Quadrat im Grid.
## Darf `GridState.GRID_SIZE` nicht überschreiten; der Manager klemmt darauf.
@export var area_size: int = 12

## Die Plattform dieser Stufe. Leer = die Optik der vorigen Stufe bleibt stehen
## und der `StateGround` zeigt ersatzweise seine eigene, schlichte Fläche in der
## neuen Größe. Hier trägt man die größere `.glb` ein, sobald es sie gibt.
@export var map_scene: PackedScene = null


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Die Stufe, die bei diesem Rathaus-Level gilt: die letzte, deren Bedingung
## erfüllt ist. `stages` muss nach `required_town_hall_level` aufsteigend
## sortiert sein (dafür sorgt der Manager beim Laden).
##
## Ohne erfüllte Stufe (leerer Katalog, oder alle verlangen mehr) ist das
## Ergebnis `null` – der Aufrufer bleibt dann beim Start-Bauland des Grids.
static func stage_for_level(stages: Array[LandStageData], town_hall_level: int) -> LandStageData:
	var current: LandStageData = null
	for stage in stages:
		if stage == null or stage.required_town_hall_level > town_hall_level:
			continue
		current = stage
	return current


## Die bebaubare Kantenlänge bei diesem Rathaus-Level – geklemmt auf das Grid.
## `fallback` gilt, solange keine Stufe erfüllt ist.
static func area_for_level(
	stages: Array[LandStageData], town_hall_level: int, fallback: int
) -> int:
	var stage: LandStageData = stage_for_level(stages, town_hall_level)
	if stage == null:
		return fallback
	return clampi(stage.area_size, 1, GridState.GRID_SIZE)
