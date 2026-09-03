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

## Darf der Spieler diesen Typ selbst im Bau-Menü wählen und platzieren? Das
## Rathaus (HT-E17) steht z. B. von Anfang an und ist `false` – es taucht nicht
## im Menü auf.
@export var player_buildable: bool = true

## Darf dieses Gebäude wieder abgerissen werden? Das Rathaus ist `false`
## (einzigartig, nur upgradebar – TODO(HT-E16): Upgrade-Aktion).
@export var demolishable: bool = true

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
# Die Staatskapazität fasst Energie, Wasser, Infrastruktur und Verwaltung
# abstrakt zusammen (HT-E13). Fast jedes Gebäude *verbraucht* Kapazität
# (`state_capacity_cost`), nur Versorgungsbauten *liefern* sie
# (`state_capacity_per_level`). Ist die genutzte Kapazität ausgeschöpft, sperrt
# der BuildController weitere Bauten.

## Verbrauch an Staatskapazität, sobald dieses Gebäude steht (HT-45/#61). Der
## ProgressionManager summiert den Wert über alle Gebäude zu
## `GameManager.state_capacity_used`.
@export var state_capacity_cost: int = 0

## Gelieferte Staatskapazität je Ausbaustufe (HT-46/#62): Index 0 = Level 1,
## Index 1 = Level 2 usw. Leer = dieses Gebäude liefert keine Kapazität. Nur
## Versorgungsbauten (Rathaus, HT-E17) füllen die Liste; die Werte sind damit pro
## Gebäudetyp konfigurierbar. Der ProgressionManager summiert den zum
## jeweiligen `level` passenden Eintrag zu `GameManager.state_capacity_max`.
@export var state_capacity_per_level: PackedInt32Array = PackedInt32Array()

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
