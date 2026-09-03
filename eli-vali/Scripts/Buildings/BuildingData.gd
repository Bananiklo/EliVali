extends Resource
class_name BuildingData
## Reine Datenbeschreibung eines Gebäudetyps (Säule "Bauen").
##
## Enthält bewusst KEINE Logik – nur konfigurierbare Kennwerte, die von den
## Fach-Systemen ausgewertet werden (BuildController fürs Platzieren/Abreißen,
## später EconomyManager/PopulationManager/ProgressionManager fürs Balancing).
## Jeder Gebäudetyp ist eine `.tres` in `Data/Buildings/` und wird vom
## `BuildingRegistry`-Autoload geladen.

## Stabiler Schlüssel des Gebäudetyps (z. B. &"house"). Wird für den Zugriff
## über den BuildingRegistry genutzt. Bleibt leer, füllt der Registry ihn aus
## dem Dateinamen und meldet eine Warnung.
@export var id: StringName = &""

## Anzeigename im Bau-Menü und in Tooltips.
@export var display_name: String = "Gebäude"

## Reihenfolge im Bau-Menü (aufsteigend). Erlaubt eine bewusste Progression
## unabhängig von Dateinamen oder Anzeigenamen.
@export var sort_order: int = 0

# --- Wirtschaft (HT-E6) --------------------------------------------------------

## Einmalige Baukosten. Der BuildController zieht sie ab bzw. erstattet beim
## Abreißen einen Anteil.
@export var cost: float = 0.0

## Aktuelle Ausbaustufe. Startet bei 1, wird durch Upgrades (HT-E16) erhöht.
@export var level: int = 1

## Kosten für den nächsten Upgrade-Schritt.
@export var upgrade_cost: float = 0.0

## Laufendes Einkommen pro Wirtschafts-Tick.
@export var income: float = 0.0

# --- Bevölkerung (HT-E7 / HT-E10) -------------------------------------------

## Zusätzliche Wohnkapazität (nur Wohngebäude > 0).
@export var population_capacity: int = 0

## Bereitgestellte Arbeitsplätze.
@export var jobs: int = 0

# --- Zufriedenheit & Wissen (HT-E9 / HT-E11) --------------------------------

## Beitrag zur globalen Zufriedenheit (kann negativ sein, z. B. Fabrik).
@export var happiness: float = 0.0

## Wissensproduktion pro Tick (nur Bildungsgebäude > 0).
@export var knowledge: float = 0.0

# --- Staat (HT-E13 / HT-E15) -----------------------------------------------

## Beitrag zur maximalen Staatskapazität (nur Regierungsgebäude > 0).
@export var state_capacity: int = 0

## Mindest-Staatslevel, ab dem dieser Gebäudetyp gebaut werden darf.
@export var unlock_level: int = 1

# --- Darstellung ---------------------------------------------------------------

## Optionale Modell-Szene (z. B. `HausLvl1.glb`) mit eigenen Materialien. Ist
## sie gesetzt, instanziiert `Building` sie statt des Platzhalter-Meshes und
## ignoriert `mesh`/`mesh_color` komplett.
@export var model_scene: PackedScene = null

## Einheitliche Skalierung von `model_scene` auf die Grid-Zelle. Modelle sind
## meist in realen Metern modelliert und damit größer als eine 1×1-Zelle.
@export_range(0.01, 5.0, 0.01) var model_scale: float = 1.0

## Optionales Mesh. Fehlt es (und ist kein `model_scene` gesetzt), nutzt die
## Building-Szene einen Platzhalter-Würfel.
@export var mesh: Mesh = null

## Einfärbung des Platzhalter-Meshes, damit die Gebäudetypen unterscheidbar sind.
@export var mesh_color: Color = Color(0.62, 0.62, 0.66)
