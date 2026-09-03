extends Resource
class_name BuildingLevelData
## Kennwerte GENAU EINER Ausbaustufe eines Gebäudetyps (Säule "Bauen", HT-E19).
##
## Enthält bewusst KEINE Logik – nur `@export`-Felder, damit Preis UND Wirkung
## jeder Stufe direkt im Godot-Inspector ablesbar und einstellbar sind, ohne die
## tatsächlichen Werte erst aus einer Wachstumsformel ausrechnen zu müssen.
## Gleiches Muster wie `BuildingData` / `SkillData`.
##
## Ein `BuildingData` trägt seine Stufen als `levels: Array[BuildingLevelData]`
## (Index 0 = Level 1). Die `get_*`-Getter von `BuildingData` lesen den zum
## aktuellen `level` passenden Eintrag aus.

# --- Kosten ------------------------------------------------------------------

## Einmalige Baukosten, um dieses Gebäude auf DIESER Stufe neu zu platzieren.
## Nur der Eintrag von Level 1 wird tatsächlich fürs Platzieren genutzt
## (`BuildingData.get_cost()`); höhere Stufen erreicht man über Upgrades.
@export var build_cost: float = 0.0

## Kosten für den Ausbau-Schritt, der AUF diese Stufe führt. Beim Eintrag von
## Level 1 bleibt der Wert 0 (Level 1 wird gebaut, nicht ausgebaut).
## `BuildingData.get_next_upgrade_cost()` liefert den `upgrade_cost` der jeweils
## nächsten Stufe.
@export var upgrade_cost: float = 0.0

# --- Wirtschaft (HT-E6) ----------------------------------------------------

## Laufendes Einkommen pro Wirtschafts-Tick auf dieser Stufe.
@export var income: float = 0.0

# --- Bevölkerung (HT-E7 / HT-E10) ----------------------------------------

## Zusätzliche Wohnkapazität auf dieser Stufe (nur Wohngebäude > 0).
@export var population_capacity: int = 0

## Bereitgestellte Arbeitsplätze auf dieser Stufe.
@export var jobs: int = 0

# --- Zufriedenheit & Wissen (HT-E9 / HT-E11) ---------------------------

## Wissensproduktion pro Tick auf dieser Stufe (nur Bildungsgebäude > 0).
@export var knowledge: float = 0.0

## Beitrag zur globalen Zufriedenheit auf dieser Stufe (kann negativ sein,
## z. B. Fabrik). Muss NICHT je Stufe wachsen – die Nachbarschafts-Synergien
## (HT-E14) sollen lesbar bleiben.
@export var happiness: float = 0.0

# --- Staat (HT-E13 / HT-E15) --------------------------------------------

## Verbrauch an Staatskapazität, sobald dieses Gebäude auf dieser Stufe steht.
@export var state_capacity_cost: int = 0

## Gelieferte Staatskapazität auf dieser Stufe. Nur Versorgungsbauten (Rathaus,
## HT-E17) tragen hier Werte > 0 ein; sie lösen `state_capacity_per_level` auf
## `BuildingData` ab.
@export var state_capacity_supply: int = 0

# --- Darstellung -----------------------------------------------------------

## Optionale Modell-Szene für genau diese Stufe (z. B. `HausLvl2.glb`). Ist sie
## gesetzt, nutzt `Building` sie; sonst greift `BuildingData.model_scene_per_level`
## bzw. `model_scene`.
@export var model_scene: PackedScene = null
