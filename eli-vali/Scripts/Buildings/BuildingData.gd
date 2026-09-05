extends Resource
class_name BuildingData
## Reine Datenbeschreibung eines Gebäudetyps (Säule "Bauen").
##
## Enthält bewusst KEINE Logik – nur konfigurierbare Kennwerte, die von den
## Fach-Systemen ausgewertet werden (BuildController fürs Platzieren/Abreißen,
## später EconomyManager/PopulationManager/ProgressionManager fürs Balancing).
## Jeder Gebäudetyp ist eine `.tres` in `Data/Buildings/` und wird vom
## `BuildingRegistry`-Autoload geladen.

# --- Zell-normierte Größe (HT-155) -------------------------------------------
# Wie groß ein Gebäude aussieht, ist keine von Hand gepflegte Zahl mehr, sondern
# eine Regel: `Building` misst die Bounding-Box des Level-Modells und skaliert
# sie auf diesen Anteil der belegten Grundfläche. Die beiden Grenzwerte stehen
# nur hier – sie gelten für jedes Gebäude, jedes Modell und den Platzhalter.

## Klang eines Gebäudetyps ohne eigene Kennung (HT-206). Er liegt im selben
## Katalog wie alle anderen, damit „kein Klang gesetzt" trotzdem etwas ergibt
## und nicht in Stille endet.
const VOICE_DEFAULT: StringName = &"building_default"

## Anteil der Grundfläche, den ein Gebäude auf Stufe 1 einnimmt. Kleiner als 1:
## ein frisch gebautes Haus soll sichtbar Luft in seiner Kachel haben, damit der
## Ausbau überhaupt etwas zu füllen hat.
const FILL_MIN: float = 0.80

## Anteil der Grundfläche auf der Maximalstufe. 1,00 heißt: die Kachel ist
## ausgereizt: das Gebäude berührt die Zellgrenze, überschreitet sie aber nie.
const FILL_MAX: float = 1.00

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

# --- Grundfläche (HT-156) ------------------------------------------------------

## Belegte Zellen dieses Gebäudetyps (Breite × Tiefe). Eigenschaft des **Typs**,
## nicht der Stufe: ein Ausbau ändert die Grundfläche nie (HT-E40). Sonst würde
## ein bezahltes Upgrade in einem dicht gebauten Staat regelmäßig am Nachbarn
## scheitern – und genau das dichte Bauen bestrafen, das das Spiel belohnen will.
## Größer als 1×1 ist damit eine bewusste Entscheidung einzelner Sonderbauten
## (Rathaus 2×2), keine Nebenwirkung.
@export var footprint: Vector2i = Vector2i.ONE

## Darf sich dieses Gebäude von Bau zu Bau leicht unterscheiden (HT-159)? Zehn
## gleich ausgerichtete Häuser wirken wie ein Raster, nicht wie ein Ort. Für
## einzigartige Bauten (Rathaus) aus, damit das Wahrzeichen gerade steht.
@export var allow_variation: bool = true

# --- Klang (HT-206, Epic HT-E50) ---------------------------------------------

## Klang-Kennung des Gebäudetyps. Leer = neutraler Standard-Klang, **ohne**
## Warnung: ein neues Gebäude soll spielbar sein, bevor jemand einen Klang
## dafür erfunden hat.
##
## Aus dieser einen Kennung folgen zwei Klänge, und beide sind Daten:
##  - `building_<kennung>` – die **Stimme**: was man hört, wenn man das Gebäude
##    antippt (`Data/Audio/Buildings/`).
##  - `loop_<kennung>` – die **Dauerschleife**: was man hört, wenn die Kamera
##    darüber steht (`Data/Audio/Loops/`, HT-208). Fehlt sie, bleibt das
##    Gebäude in der Welt still – die Stimme gibt es trotzdem.
##
## Ein neuer Gebäudetyp bekommt seinen Klang damit durch **ein Feld in seiner
## `.tres`** und zwei neue Ressourcen; keine Zeile Code entscheidet mit, welches
## Gebäude wie klingt.
@export var sound_id: StringName = &""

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

## Alt-Feld: Modell-Szenen je Ausbaustufe (HT-E16), Index 0 = Level 1. Seit
## HT-157 trägt jede Stufe ihr Modell in ihrer eigenen Zeile der `levels`-Tabelle
## (`BuildingLevelData.model_scene`); keine `.tres` im Projekt füllt diese Liste
## noch. Sie bleibt als Zwischenstufe der Auflösung erhalten: Tabellen-Eintrag →
## diese Liste (Level über der Listenlänge nutzen den letzten Eintrag) →
## `model_scene` → Platzhalter-Würfel.
@export var model_scene_per_level: Array[PackedScene] = []

## Optionaler Feinkorrektur-Faktor auf die automatisch ermittelte Größe
## (HT-155). Seit der zell-normierten Skalierung misst `Building` das Modell
## selbst und passt es an die Kachel an – ein neues Modell braucht diesen Wert
## also **nicht** mehr, um zu passen. Er bleibt für den Fall, dass ein Export
## viel leeren Raum mitbringt und das Gebäude bewusst etwas größer oder kleiner
## stehen soll. 1.0 = keine Korrektur.
@export_range(0.01, 5.0, 0.01) var model_scale: float = 1.0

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
	return income_at(level)


## Arbeitsplätze auf der aktuellen Ausbaustufe (kaufmännisch gerundet).
func get_jobs() -> int:
	return jobs_at(level)


## Wohnkapazität auf der aktuellen Ausbaustufe (kaufmännisch gerundet).
func get_population_capacity() -> int:
	return population_capacity_at(level)


## Wissensproduktion auf der aktuellen Ausbaustufe.
func get_knowledge() -> float:
	return knowledge_at(level)


## Verbrauch an Staatskapazität auf der aktuellen Ausbaustufe (kaufmännisch
## gerundet). Ein Upgrade macht ein Gebäude also nicht nur stärker, sondern auch
## „hungriger" – bewusst ein Teil des Puzzles.
func get_state_capacity_cost() -> int:
	return state_capacity_cost_at(level)


## Gelieferte Staatskapazität auf der aktuellen Ausbaustufe (HT-E19): aus der
## Tabelle (`levels[level-1].state_capacity_supply`), sonst aus der Alt-Liste
## `state_capacity_per_level` (HT-E13). 0 bei Nicht-Versorgungsbauten.
func get_state_capacity_supply() -> int:
	return state_capacity_supply_at(level)


# --- Kennwerte einer **beliebigen** Ausbaustufe (HT-E16) --------------------
# Dieselben Werte wie die `get_*`-Getter oben, nur für eine frei genannte Stufe.
# Gebraucht werden sie für die Ausbau-Vorschau im Gebäude-Panel („was bringt die
# nächste Stufe?"): sie darf `level` nicht kurz hochsetzen, um die Antwort zu
# bekommen – dieselbe Überlegung wie bei `model_scene_for()`.
#
# Eine Stufe über der Tabelle liefert deren letzten Eintrag (`level_data()`
# klemmt), die Vorschau zeigt dann also keinen Unterschied mehr – richtig so,
# denn über der Höchststufe gibt es keinen Ausbau.

## Laufendes Einkommen auf einer beliebigen Ausbaustufe.
func income_at(building_level: int) -> float:
	var lvl := level_data(building_level)
	if lvl != null:
		return lvl.income
	_warn_formula_fallback()
	return scaled_by_level(income, building_level, level_stat_growth)


## Arbeitsplätze auf einer beliebigen Ausbaustufe (kaufmännisch gerundet).
func jobs_at(building_level: int) -> int:
	var lvl := level_data(building_level)
	if lvl != null:
		return lvl.jobs
	_warn_formula_fallback()
	return int(round(scaled_by_level(jobs, building_level, level_stat_growth)))


## Wohnkapazität auf einer beliebigen Ausbaustufe (kaufmännisch gerundet).
func population_capacity_at(building_level: int) -> int:
	var lvl := level_data(building_level)
	if lvl != null:
		return lvl.population_capacity
	_warn_formula_fallback()
	return int(round(scaled_by_level(population_capacity, building_level, level_stat_growth)))


## Wissensproduktion auf einer beliebigen Ausbaustufe.
func knowledge_at(building_level: int) -> float:
	var lvl := level_data(building_level)
	if lvl != null:
		return lvl.knowledge
	_warn_formula_fallback()
	return scaled_by_level(knowledge, building_level, level_stat_growth)


## Verbrauch an Staatskapazität auf einer beliebigen Ausbaustufe.
func state_capacity_cost_at(building_level: int) -> int:
	var lvl := level_data(building_level)
	if lvl != null:
		return lvl.state_capacity_cost
	_warn_formula_fallback()
	return int(round(scaled_by_level(state_capacity_cost, building_level, level_stat_growth)))


## Gelieferte Staatskapazität auf einer beliebigen Ausbaustufe.
func state_capacity_supply_at(building_level: int) -> int:
	var lvl := level_data(building_level)
	if lvl != null:
		return lvl.state_capacity_supply
	if state_capacity_per_level.is_empty():
		return 0
	return state_capacity_per_level[
		clampi(building_level - 1, 0, state_capacity_per_level.size() - 1)
	]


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
	return happiness_at(level)


## Beitrag zur Zufriedenheit auf einer beliebigen Ausbaustufe (Ausbau-Vorschau).
func happiness_at(building_level: int) -> float:
	var lvl := level_data(building_level)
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


## Die Klang-id der **Stimme** dieses Gebäudetyps (HT-206). Ohne eigene Kennung
## der neutrale Standard – hörbar bleibt jedes Gebäude.
func voice_sound_id() -> StringName:
	return StringName("building_" + String(sound_id)) if sound_id != &"" else VOICE_DEFAULT


## Die Klang-id der **Dauerschleife** in der Welt (HT-208), oder leer. Leer
## heißt: dieses Gebäude ist in der Landschaft still. Kein Standard-Ersatz –
## eine Schleife, die niemand gemeint hat, liefe für immer.
func world_loop_id() -> StringName:
	return StringName("loop_" + String(sound_id)) if sound_id != &"" else &""


## Grundfläche in Zellen, gegen Unsinn abgesichert (HT-156). Jede Bau-Regel und
## jede Darstellung fragt hier – es gibt keinen zweiten Ort, an dem steht, wie
## viel Platz ein Gebäudetyp braucht.
func get_footprint() -> Vector2i:
	return Vector2i(maxi(footprint.x, 1), maxi(footprint.y, 1))


## Füllgrad der Kachel für eine **beliebige** Stufe (HT-155): linear von
## `FILL_MIN` auf Stufe 1 bis `FILL_MAX` auf der Maximalstufe. Der Ausbau ist
## dadurch immer sichtbar, ohne dass je etwas überlappt.
##
## Statisch und seiteneffektfrei, weil Vorschau (HT-150) und Bau-Karte (HT-193)
## dieselbe Rechnung für Stufe 1 brauchen, ohne dafür `level` der geteilten
## Katalog-Resource anzufassen.
##
## Ein Gebäude mit nur einer Stufe steht sofort auf `FILL_MAX`: es kann nicht
## mehr wachsen, also gibt es auch nichts anzudeuten.
static func cell_fill_for(building_level: int, max_building_level: int) -> float:
	var top: int = maxi(max_building_level, 1)
	if top <= 1:
		return FILL_MAX
	var step: int = clampi(building_level, 1, top) - 1
	return FILL_MIN + (FILL_MAX - FILL_MIN) * float(step) / float(top - 1)


## Füllgrad der Kachel auf der aktuellen Ausbaustufe.
func cell_fill() -> float:
	return cell_fill_for(level, effective_max_level())
