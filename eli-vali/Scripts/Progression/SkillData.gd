extends Resource
class_name SkillData
## Reine Datenbeschreibung eines Skill-Tree-Eintrags (Säule "Wissen" × Progression, HT-E12).
##
## Enthält bewusst KEINE Kauf- oder Effekt-Logik – nur konfigurierbare
## Kennwerte, die vom `SkillManager` (HT-42) ausgewertet werden. Jeder Skill
## ist eine `.tres` in `Data/Skills/` (gleiches Muster wie `BuildingData` in
## `Data/Buildings/`, geladen über einen künftigen Katalog nach Vorbild von
## `BuildingRegistry`).

## Stabiler Schlüssel des Skills (z. B. &"research_basics"). Bleibt leer, füllt
## ein künftiger Katalog ihn aus dem Dateinamen (gleiches Muster wie
## `BuildingData.id`).
@export var id: StringName = &""

## Anzeigename im Skill-Tree-UI (HT-43).
@export var display_name: String = "Skill"

## Kurzbeschreibung des Effekts fürs UI (HT-43).
@export_multiline var description: String = ""

## Wissenskosten für den Kauf.
@export var cost_knowledge: float = 0.0

## Geldkosten für den Kauf.
@export var cost_money: float = 0.0

## Art des Effekts (z. B. &"income_multiplier", &"knowledge_multiplier",
## &"growth_multiplier"). Der SkillManager (HT-42) wertet diesen Schlüssel aus
## und wendet `effect_value` auf das passende System an. Bewusst ein freier
## Schlüssel statt eines Enums, damit neue Effekttypen ergänzt werden können,
## ohne diese Resource-Klasse zu ändern.
@export var effect_type: StringName = &""

## Stärke des Effekts, Bedeutung abhängig von `effect_type` (z. B. 0.05 = +5 %
## bei einem Multiplikator).
@export var effect_value: float = 0.0

## Ids der Skills, die vor diesem gekauft sein müssen (leer = keine
## Voraussetzung). Mehrere Einträge erlauben Skill-Ketten und -Bäume.
@export var requires: Array[StringName] = []
