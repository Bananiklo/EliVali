extends Node3D
class_name BuildingPlaceholder
## Grauer Platzhalter-Würfel – steht vorläufig für ein Wohnhaus, bis es
## datengetriebene Gebäude über `BuildingData` gibt (HT-E5).
##
## Enthält bewusst keine Logik, nur die Kennwerte, die der BuildController
## schon jetzt braucht.

## Baukosten dieses Gebäudes. Aktuell 0 (Platzieren ist kostenlos, bis das
## Wirtschaftssystem greift); der BuildController liest den Wert für die
## Abriss-Rückerstattung.
@export var cost: float = 0.0
