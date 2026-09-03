extends Resource
class_name SynergyRuleData
## Reine Datenbeschreibung einer Nachbarschafts-Synergie (Säule "Bauen", HT-E14).
##
## Enthält bewusst KEINE Logik – nur die konfigurierbaren Kennwerte einer Regel.
## Der `SynergyRegistry`-Autoload lädt alle `.tres` aus `Data/Synergies/`, die
## Auswertung (welche Gebäude gerade nebeneinander stehen, wie viel Effekt daraus
## folgt) übernimmt der `PopulationManager` (HT-49/#65).
##
## Eine Regel beschreibt: "steht ein Gebäude vom Typ `type_a` neben einem vom Typ
## `type_b`, ändert sich `effect` um `value`" – einmal pro benachbartem Paar. Die
## Reihenfolge der Typen spielt keine Rolle (`involves()` prüft ungeordnet).

## Stabiler Schlüssel der Regel (z. B. &"house_school"). Wird für den Zugriff
## über den SynergyRegistry genutzt. Bleibt er leer, füllt der Registry ihn aus
## dem Dateinamen und meldet eine Warnung (gleiches Muster wie `BuildingData`).
@export var id: StringName = &""

## Anzeigename für UI und Tooltips (z. B. "Wohnen neben Schule").
@export var display_name: String = "Synergie"

## Die beiden beteiligten Gebäudetypen (ids aus `BuildingData.id`, z. B.
## &"house" / &"school"). Die Reihenfolge ist bedeutungslos.
@export var type_a: StringName = &""
@export var type_b: StringName = &""

## Zielgröße des Effekts als freier Schlüssel (Muster wie `SkillData.effect_type`),
## damit später weitere Ziele (&"productivity" …) ohne Enum-Änderung dazukommen.
## Aktuell wertet nur der `PopulationManager` &"happiness" aus.
@export var effect: StringName = &"happiness"

## Betrag, um den sich `effect` je benachbartem Paar ändert. Darf negativ sein
## (z. B. Fabrik neben Wohngebiet).
@export var value: float = 0.0


## Sind `id_x` und `id_y` – in beliebiger Reihenfolge – genau die beiden Typen
## dieser Regel? Zwei gleiche Typen (`type_a == type_b`) erfordern entsprechend
## `id_x == id_y == type_a`.
func involves(id_x: StringName, id_y: StringName) -> bool:
	return (id_x == type_a and id_y == type_b) or (id_x == type_b and id_y == type_a)
