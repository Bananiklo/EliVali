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

## Ast, zu dem dieser Skill gehört (z. B. &"knowledge", &"economy",
## &"population", &"state"). Das Baum-Layout (HT-143) legt daraus die Zeilen an;
## die Tiefe leitet es dagegen aus `requires` ab. Bewusst ein freier Schlüssel,
## damit ein neuer Ast ohne Änderung an dieser Klasse dazukommt.
@export var branch: StringName = &""

## Anzeige- und Layout-Reihenfolge innerhalb eines Astes (aufsteigend). Nötig,
## weil die Lade-Reihenfolge aus dem Ordner nicht garantiert ist – ohne diesen
## Wert könnten zwei Skills derselben Tiefe bei jedem Start die Plätze tauschen
## (gleiches Muster wie `BuildingData.sort_order`).
@export var sort_order: int = 0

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
## bei einem Multiplikator). Wie der Wert zu lesen ist, steht im
## `SkillEffects`-Katalog (`KIND_PERCENT`, `KIND_FLAT`, `KIND_POINTS`).
@export var effect_value: float = 0.0

## Gebäude-Typ, auf den der Effekt zielt (HT-165) – z. B. &"office" bei
## "drei Bürogebäude nebeneinander" oder &"school" bei "kostet keine
## Staatskapazität". Bleibt leer bei allen Effekten, die den ganzen Staat
## betreffen; `SkillEffects.needs_target()` sagt, welche einen brauchen.
@export var effect_target: StringName = &""

## Ids der Skills, die vor diesem gekauft sein müssen (leer = keine
## Voraussetzung). Mehrere Einträge erlauben Skill-Ketten und -Bäume; sie dürfen
## auch aus einem anderen Ast kommen.
@export var requires: Array[StringName] = []

## Ids der Skills, die dieser Skill dauerhaft ausschließt (HT-141). Der Kauf
## sperrt sie unwiderruflich – echte Weichenstellungen (z. B. Industrie gegen
## Ökologie) statt „alles irgendwann".
##
## Die Beziehung wirkt **in beide Richtungen** und muss deshalb nur auf einer
## Seite stehen: `SkillLedger.blocked_by()` prüft sowohl „ein gekaufter Skill
## schließt mich aus" als auch „ich schließe einen gekauften aus".
@export var excludes: Array[StringName] = []

## Laufzeit des Forschungsprojekts in Sekunden (HT-142). 0 = der Effekt greift
## sofort beim Kauf. Darüber werden die Kosten sofort abgebucht, der Effekt
## setzt aber erst nach Ablauf ein – auch, wenn das Spiel dazwischen geschlossen
## war (der `SkillManager` merkt sich den Fertigstellungs-Zeitpunkt, nicht die
## Restzeit).
@export var research_time: float = 0.0
