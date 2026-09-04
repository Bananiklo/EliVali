extends Resource
class_name EffectData
## Ein einzelner globaler Modifikator (HT-132, Epic HT-E33).
##
## Ein Skill trägt seinen Effekt direkt in seinen eigenen Feldern
## (`SkillData.effect_type` / `effect_value` / `effect_target`) – ein Skill, ein
## Effekt. Ein Großprojekt (`WonderData`) wirkt dagegen bewusst auf **mehrere**
## Kennwerte zugleich; genau das macht es zum Fern-Ziel und nicht zum teuren
## Gebäude. Dafür braucht es den Effekt als eigene, listenfähige Resource.
##
## Die Bedeutung der drei Felder ist **exakt dieselbe** wie beim Skill – der
## Katalog dazu steht in `SkillEffects` und gilt für beide Quellen. Es gibt
## keinen zweiten Satz Wonder-Effekte: was ein Skill kann, kann ein Wonder auch,
## und beide landen über `StateEffects` in derselben Summe.
##
## Enthält bewusst KEINE Logik – nur `@export`-Felder für den Inspector.

## Art des Effekts, ein Schlüssel aus dem `SkillEffects`-Katalog (z. B.
## &"income_multiplier"). Ein unbekannter Schlüssel warnt beim Anwenden, statt
## still wirkungslos zu bleiben.
@export var effect_type: StringName = &""

## Stärke des Effekts; wie der Wert zu lesen ist, sagt
## `SkillEffects.kind()` (Anteil, absolute Zahl, Punkte, reines Vorhandensein).
@export var effect_value: float = 0.0

## Gebäude-Typ, auf den der Effekt zielt (z. B. &"school"). Bleibt leer bei allen
## Effekten, die den ganzen Staat betreffen; `SkillEffects.needs_target()` sagt,
## welche einen brauchen.
@export var effect_target: StringName = &""
