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

## Höchste erreichbare Ausbaustufe (HT-E16). `can_upgrade()` sperrt den Ausbau
## darüber. Die Versorgungs- und Modell-Listen (`state_capacity_per_level`,
## `model_scene_per_level`) sollten so viele Einträge haben wie es Level gibt.
## Ist `levels` (HT-E19) gefüllt, zählt dessen Länge – siehe `effective_max_level()`.
@export var max_level: int = 3

## Explizite Kennwert-Tabelle je Ausbaustufe (HT-E19). Index 0 = Level 1. Ist die
## Liste gefüllt, lesen die `get_*`-Getter Preis UND Wirkung direkt aus dem zum
## `level` passenden Eintrag – die Wachstumsformel (`level_stat_growth`,
## `upgrade_cost_growth`) wird dann NICHT mehr genutzt. So stehen alle Stufenwerte
## klar im Inspector, statt aus einer Formel zu folgen. Bleibt die Liste leer,
## greift als Rückwärtskompatibilität die Formel (mit einmaliger Warnung).
@export var levels: Array[BuildingLevelData] = []

## Kosten für den nächsten Upgrade-Schritt (Level 1 → 2). Für höhere Stufen
## wächst der Preis über `upgrade_cost_growth` – siehe `get_next_upgrade_cost()`.
@export var upgrade_cost: float = 0.0

## Wachstum der laufenden Kennwerte je Ausbaustufe (HT-E16): Level 2 liefert das
## `1 + level_stat_growth`-fache, Level 3 das `1 + 2·level_stat_growth`-fache der
## Level-1-Basiswerte. Betrifft `income`, `population_capacity`, `jobs`,
## `knowledge` und `state_capacity_cost` (siehe die `get_*`-Getter). `happiness`
## bleibt bewusst unskaliert – die Nachbarschafts-Synergien (HT-E14) sollen
## lesbar bleiben.
@export var level_stat_growth: float = 0.5

## Wachstum der Upgrade-Kosten je bereits erreichter Stufe (HT-E16): der Preis
## fürs nächste Upgrade ist `upgrade_cost · (1 + (level-1)·upgrade_cost_growth)`.
@export var upgrade_cost_growth: float = 0.6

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

## Monochromes Icon des Gebäudetyps (`Assets/Icons/`, HT-61). Wird von der
## Bau-Karte (HT-64) und dem Kopf des Gebäude-Panels (HT-66) gezeigt und über die
## Theme-Farbe eingefärbt. Ohne Icon bleibt die Fläche leer – die UI funktioniert
## weiter, sieht aber unfertig aus.
@export var icon: Texture2D = null

## Optionale Modell-Szene (z. B. `HausLvl1.glb`) mit eigenen Materialien. Ist
## sie gesetzt, instanziiert `Building` sie statt des Platzhalter-Meshes und
## ignoriert `mesh`/`mesh_color` komplett.
@export var model_scene: PackedScene = null

## Optionale Modell-Szenen je Ausbaustufe (HT-E16): Index 0 = Level 1, Index 1 =
## Level 2 usw. Bringt die Liste für das aktuelle Level einen Eintrag mit, nutzt
## `Building` ihn (kleines → größeres Haus); sonst fällt es auf `model_scene`
## und dann den Platzhalter-Würfel zurück. Level über der Listenlänge nutzen den
## letzten Eintrag.
@export var model_scene_per_level: Array[PackedScene] = []

## Einheitliche Skalierung von `model_scene` auf die Grid-Zelle. Modelle sind
## meist in realen Metern modelliert und damit größer als eine 1×1-Zelle.
@export_range(0.01, 5.0, 0.01) var model_scale: float = 1.0

## Sichtbarer Größenzuwachs je Ausbaustufe (HT-E16): jede Stufe über Level 1
## vergrößert die Darstellung um diesen Anteil. Wirkt auch auf Gebäude ohne
## eigenes Level-Modell (Platzhalter-Würfel), damit ein Upgrade immer erkennbar
## ist.
@export_range(0.0, 1.0, 0.01) var level_visual_scale_step: float = 0.1

## Optionales Mesh. Fehlt es (und ist kein `model_scene` gesetzt), nutzt die
## Building-Szene einen Platzhalter-Würfel.
@export var mesh: Mesh = null

## Einfärbung des Platzhalter-Meshes, damit die Gebäudetypen unterscheidbar sind.
@export var mesh_color: Color = Color(0.62, 0.62, 0.66)


# --- Upgrades (HT-E16 / HT-E19) --------------------------------------------
# Die Fach-Systeme lesen die laufenden Kennwerte über diese Getter statt direkt
# aus den Rohfeldern. Ist `levels` (HT-E19) gefüllt, kommt jeder Wert aus dem zum
# `level` passenden Tabelleneintrag; sonst skaliert die Wachstumsformel aus HT-E16
# die Katalog-Basiswerte (Rückwärtskompatibilität).

## Einmalige Warnung, sobald ein Getter mangels `levels`-Tabelle auf die
## Wachstumsformel zurückfällt (HT-E19). Wird pro Resource-Instanz nur einmal
## ausgegeben, damit die Konsole nicht bei jedem Tick zuläuft.
var _formula_fallback_warned: bool = false


## Lineare Level-Kurve: `base · (1 + (level-1) · growth)`. Seiteneffektfrei und
## damit ohne Autoload testbar; `level < 1` zählt wie Level 1.
static func scaled_by_level(base: float, building_level: int, growth: float) -> float:
	return base * (1.0 + float(maxi(building_level, 1) - 1) * growth)


## Höchste erreichbare Stufe: die Länge der `levels`-Tabelle, sonst das
## gepflegte `max_level`-Feld (HT-E19).
func effective_max_level() -> int:
	return levels.size() if not levels.is_empty() else max_level


## Tabelleneintrag für ein 1-basiertes Level, auf die Tabellenlänge geklemmt.
## `null`, wenn keine Tabelle hinterlegt ist – dann greift die Formel.
func level_data(building_level: int) -> BuildingLevelData:
	if levels.is_empty():
		return null
	return levels[clampi(building_level - 1, 0, levels.size() - 1)]


func _warn_formula_fallback() -> void:
	if _formula_fallback_warned:
		return
	_formula_fallback_warned = true
	push_warning(
		"BuildingData '%s': keine levels-Tabelle (HT-E19) – nutze die Wachstumsformel als Fallback."
		% id
	)


## Einmalige Baukosten auf Level 1: aus der Tabelle (`levels[0].build_cost`),
## sonst aus dem `cost`-Feld. Der BuildController zieht den Wert beim Platzieren
## ab und erstattet einen Anteil beim Abriss.
func get_cost() -> float:
	var first := level_data(1)
	return first.build_cost if first != null else cost


## Laufendes Einkommen auf der aktuellen Ausbaustufe.
func get_income() -> float:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.income
	_warn_formula_fallback()
	return scaled_by_level(income, level, level_stat_growth)


## Arbeitsplätze auf der aktuellen Ausbaustufe (kaufmännisch gerundet).
func get_jobs() -> int:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.jobs
	_warn_formula_fallback()
	return int(round(scaled_by_level(jobs, level, level_stat_growth)))


## Wohnkapazität auf der aktuellen Ausbaustufe (kaufmännisch gerundet).
func get_population_capacity() -> int:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.population_capacity
	_warn_formula_fallback()
	return int(round(scaled_by_level(population_capacity, level, level_stat_growth)))


## Wissensproduktion auf der aktuellen Ausbaustufe.
func get_knowledge() -> float:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.knowledge
	_warn_formula_fallback()
	return scaled_by_level(knowledge, level, level_stat_growth)


## Verbrauch an Staatskapazität auf der aktuellen Ausbaustufe (kaufmännisch
## gerundet). Ein Upgrade macht ein Gebäude also nicht nur stärker, sondern auch
## „hungriger" – bewusst ein Teil des Puzzles.
func get_state_capacity_cost() -> int:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.state_capacity_cost
	_warn_formula_fallback()
	return int(round(scaled_by_level(state_capacity_cost, level, level_stat_growth)))


## Gelieferte Staatskapazität auf der aktuellen Ausbaustufe (HT-E19): aus der
## Tabelle (`levels[level-1].state_capacity_supply`), sonst aus der Alt-Liste
## `state_capacity_per_level` (HT-E13). 0 bei Nicht-Versorgungsbauten.
func get_state_capacity_supply() -> int:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.state_capacity_supply
	if state_capacity_per_level.is_empty():
		return 0
	return state_capacity_per_level[clampi(level - 1, 0, state_capacity_per_level.size() - 1)]


## Ist dieses Gebäude ein Versorgungsbau (liefert also überhaupt
## Staatskapazität)? Kriterium für die Regierungssitz-Erkennung (HT-E15).
func is_supply_building() -> bool:
	if not levels.is_empty():
		for lvl in levels:
			if lvl.state_capacity_supply > 0:
				return true
		return false
	return not state_capacity_per_level.is_empty()


## Beitrag zur Zufriedenheit auf der aktuellen Stufe. Wächst bewusst NICHT
## automatisch je Stufe – die Nachbarschafts-Synergien (HT-E14) sollen lesbar
## bleiben; in der Tabelle lässt sich pro Stufe trotzdem ein eigener Wert setzen.
func get_happiness() -> float:
	var lvl := level_data(level)
	if lvl != null:
		return lvl.happiness
	_warn_formula_fallback()
	return happiness


## Kosten fürs nächste Upgrade (von `level` auf `level + 1`). Aus der Tabelle
## (`levels[level].upgrade_cost` = Preis, um AUF die nächste Stufe zu kommen),
## sonst aus der Formel.
func get_next_upgrade_cost() -> float:
	var next := level_data(level + 1)
	if next != null:
		return next.upgrade_cost
	_warn_formula_fallback()
	return scaled_by_level(upgrade_cost, level, upgrade_cost_growth)


## Zusätzlicher Staatskapazitäts-Verbrauch, den das nächste Upgrade auslöst
## (>= 0). Der BuildController prüft damit die freie Kapazität vor dem Ausbau.
func capacity_cost_delta_for_next_level() -> int:
	var next_level_data := level_data(level + 1)
	if next_level_data != null:
		return maxi(0, next_level_data.state_capacity_cost - get_state_capacity_cost())
	_warn_formula_fallback()
	var next: int = int(round(scaled_by_level(state_capacity_cost, level + 1, level_stat_growth)))
	return maxi(0, next - get_state_capacity_cost())


## Lässt sich dieses Gebäude noch ausbauen? Nur bis `effective_max_level()` und
## nur, wenn für die nächste Stufe überhaupt ein Upgrade-Preis hinterlegt ist.
func can_upgrade() -> bool:
	if level >= effective_max_level():
		return false
	return get_next_upgrade_cost() > 0.0


## Modell-Szene für die aktuelle Ausbaustufe: bevorzugt der stufeneigene Eintrag
## aus der `levels`-Tabelle, dann `model_scene_per_level` (auf die Listenlänge
## geklemmt), dann `model_scene`, sonst `null` (Platzhalter).
func model_scene_for_level() -> PackedScene:
	return model_scene_for(level)


## Modell-Szene einer **beliebigen** Ausbaustufe. Die Vorschau (HT-150) und die
## Bau-Karte (HT-193) zeigen immer Stufe 1, arbeiten dabei aber auf der geteilten
## Katalog-Resource – die dürfen `level` nicht anfassen, um an das Modell zu
## kommen.
func model_scene_for(building_level: int) -> PackedScene:
	var lvl := level_data(building_level)
	if lvl != null and lvl.model_scene != null:
		return lvl.model_scene
	if not model_scene_per_level.is_empty():
		var index: int = clampi(building_level - 1, 0, model_scene_per_level.size() - 1)
		var scene: PackedScene = model_scene_per_level[index]
		if scene != null:
			return scene
	return model_scene


## Sichtbarer Skalierungsfaktor der aktuellen Ausbaustufe (Level 1 = 1.0).
func level_visual_scale() -> float:
	return 1.0 + float(maxi(level, 1) - 1) * level_visual_scale_step
