extends RefCounted
class_name EffectTotals
## Buchhaltung der aktiven Modifikatoren **einer** Quelle (HT-132, Epic HT-E33).
##
## Gehalten wird `effect_type -> { effect_target -> Summe }`. Der Ziel-Schlüssel
## &"" steht für „gilt für den ganzen Staat"; nur zielgerichtete Effekte wie
## `cluster_income_bonus` tragen dort einen Gebäude-Typ (HT-165).
##
## Diese Sammlung gab es bisher einmal, direkt im `SkillLedger`. Seit es mit den
## Großprojekten eine **zweite** Quelle derselben Modifikatoren gibt
## (`WonderLedger`), steht sie hier: beide führen dieselbe Buchhaltung, und
## `StateEffects` legt ihre Summen für die Fach-Manager zusammen.
##
## Reine Datenhaltung ohne Spielregeln – wer wann etwas einbucht, entscheidet
## die jeweilige Quelle.

# effect_type (StringName) -> { effect_target (StringName) -> Summe (float) }
var _totals: Dictionary = {}


## Bucht einen Wert auf einen Effekt-Typ (und optional ein Ziel) und liefert die
## **neue** Summe zurück – die Quelle braucht sie meist gleich fürs Signal.
func add(effect_type: StringName, target: StringName, value: float) -> float:
	var per_target: Dictionary = _totals.get(effect_type, {})
	var total: float = float(per_target.get(target, 0.0)) + value
	per_target[target] = total
	_totals[effect_type] = per_target
	return total


## Summe eines Effekt-Typs für ein Ziel. Nichts gebucht -> 0.0, der Aufrufer muss
## also nichts prüfen.
func total(effect_type: StringName, target: StringName = &"") -> float:
	var per_target: Dictionary = _totals.get(effect_type, {})
	return float(per_target.get(target, 0.0))


## Alle Gebäude-Typen, für die ein zielgerichteter Effekt gerade wirkt.
func targets(effect_type: StringName) -> Array:
	var out: Array = []
	var per_target: Dictionary = _totals.get(effect_type, {})
	for target in per_target:
		if target != &"" and float(per_target[target]) > 0.0:
			out.append(target)
	return out


## Ein zielgerichteter Effekt als „Gebäude-id -> ganze Zellen"-Tabelle, wie sie
## der `SynergyCatalog` für die Wirkungsweite erwartet (HT-165). Nur Ziele mit
## mindestens einer vollen Zelle stehen darin.
func cells_by_target(effect_type: StringName) -> Dictionary:
	var out: Dictionary = {}
	var per_target: Dictionary = _totals.get(effect_type, {})
	for target in per_target:
		var cells: int = int(float(per_target[target]))
		if target != &"" and cells > 0:
			out[target] = cells
	return out


## Setzt die Buchhaltung komplett zurück (Spielstand laden, Neustart).
func clear() -> void:
	_totals.clear()


## Ist überhaupt nichts gebucht? Nur für Tests und Debug-Ausgaben.
func is_empty() -> bool:
	return _totals.is_empty()
