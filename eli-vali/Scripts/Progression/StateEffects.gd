extends RefCounted
class_name StateEffects
## Die aktiven Modifikatoren des Staates – **eine** Auskunft über alle Quellen
## (HT-132, Epic HT-E33).
##
## Bis HT-165 gab es genau eine Quelle: gekaufte Skills. Die Fach-Manager fragten
## darum direkt den `SkillManager`. Mit den Großprojekten (HT-E33) kommt eine
## zweite dazu, die dieselben Effekt-Typen setzt – und ein Fach-Manager soll
## nicht anfangen, seine Modifikatoren aus zwei Töpfen zusammenzusuchen. Genau
## das passiert hier, an einer Stelle:
##
##   Skills  ─┐
##            ├─> StateEffects.total() ─> EconomyLedger / PopulationRegister /
##   Wonders ─┘                            ProgressionCore / BuildingCosts
##
## Jede Quelle führt ihre eigene `EffectTotals`-Buchhaltung und meldet sie über
## `get_effect_totals()`; diese Sammlung legt sie zusammen. Eine dritte Quelle
## (Events, Verfassung …) braucht damit keine Zeile in den Fach-Managern, nur
## einen Eintrag in `SOURCES`.
##
## Reine Funktionssammlung – wird nie instanziiert. Die Knoten werden bei jedem
## Aufruf frisch geholt (Muster wie `BuildingCosts._skills()`): diese Klasse hat
## keinen Zustand und darf keinen Autoload über seine Lebenszeit hinaus
## festhalten. Ohne laufende Szene (Unit-Tests) sind alle Summen 0.

## Autoload-Namen der Quellen, in denen Modifikatoren entstehen. Reihenfolge ist
## bedeutungslos – die Summen addieren sich. Seit HT-123 ist der `MetaManager`
## die dritte Quelle: gekaufte Meta-Perks wirken wie ein Skill oder ein
## Großprojekt, nur über die Neugründung hinweg.
const SOURCES: Array[StringName] = [&"SkillManager", &"WonderManager", &"MetaManager"]


## Summe eines Effekt-Typs über **alle** Quellen. `target` grenzt auf einen
## Gebäude-Typ ein; der Standard &"" ist der staatsweite Eintrag.
static func total(effect_type: StringName, target: StringName = &"") -> float:
	var sum: float = 0.0
	for totals in all_totals():
		sum += totals.total(effect_type, target)
	return sum


## Dieselbe Summe als Multiplikator (`1.0 + Summe`) – die Form, in der die
## Fach-Manager sie meist brauchen. Nichts aktiv -> exakt 1.0.
static func multiplier(effect_type: StringName, target: StringName = &"") -> float:
	return 1.0 + total(effect_type, target)


## Ist dieser Effekt überhaupt aktiv? Für Effekte, deren Wirkung im Vorhandensein
## steckt (`SkillEffects.KIND_FLAG`).
static func has(effect_type: StringName, target: StringName = &"") -> bool:
	return total(effect_type, target) > 0.0


## Alle Gebäude-Typen, für die ein zielgerichteter Effekt gerade wirkt – über
## alle Quellen, ohne Dopplung.
static func targets(effect_type: StringName) -> Array:
	var out: Array = []
	for totals in all_totals():
		for target in totals.targets(effect_type):
			if not out.has(target):
				out.append(target)
	return out


## Zusätzliche Wirkungsweite je Gebäude-Typ (`synergy_range_bonus`, HT-165):
## Gebäude-id -> zusätzliche Zellen, über alle Quellen aufsummiert. Direkt in der
## Form, die `SynergyCatalog` erwartet.
##
## Summiert wird über die **Roh-Summen**, nicht über die schon zu Zellen
## gerundeten Tabellen: zwei Quellen mit je einer halben Zelle sollen zusammen
## eine ganze ergeben und nicht zweimal null.
static func range_bonus_by_building() -> Dictionary:
	var out: Dictionary = {}
	for target in targets(SkillEffects.SYNERGY_RANGE_BONUS):
		var cells: int = int(total(SkillEffects.SYNERGY_RANGE_BONUS, StringName(target)))
		if cells > 0:
			out[target] = cells
	return out


## Schreibt die drei ältesten Effekte (HT-42) in ihre Zielsysteme. Sie gehen als
## einzige einen **Push**-Weg: im Fach-Manager liegt der Multiplikator als
## Zwischenspeicher, statt bei jeder Rechnung erfragt zu werden.
##
## Bewusst alle drei auf einmal und immer aus der Gesamtsumme: sobald es zwei
## Quellen gibt, darf keine von beiden ihren eigenen Wert hineinschreiben – die
## zweite würde die erste überschreiben. Jede Quelle ruft das nach einer
## Änderung, egal welchen Effekt sie gerade gebucht hat.
static func push_multipliers() -> void:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return

	var economy := loop.root.get_node_or_null(^"EconomyManager") as EconomyLedger
	if economy != null:
		economy.set_income_multiplier(multiplier(SkillEffects.INCOME_MULTIPLIER))

	var progression := loop.root.get_node_or_null(^"ProgressionManager") as ProgressionCore
	if progression != null:
		progression.set_knowledge_multiplier(multiplier(SkillEffects.KNOWLEDGE_MULTIPLIER))

	var population := loop.root.get_node_or_null(^"PopulationManager") as PopulationRegister
	if population != null:
		population.set_growth_multiplier(multiplier(SkillEffects.GROWTH_MULTIPLIER))


## Die Buchhaltungen aller vorhandenen Quellen. Leere Liste außerhalb einer
## laufenden Szene – dann gelten überall die unveränderten Grundwerte.
static func all_totals() -> Array[EffectTotals]:
	var out: Array[EffectTotals] = []
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return out
	for source in SOURCES:
		var node := loop.root.get_node_or_null(NodePath(source))
		if node == null or not node.has_method("get_effect_totals"):
			continue
		var totals: EffectTotals = node.call("get_effect_totals")
		if totals != null:
			out.append(totals)
	return out
