extends Resource
class_name AchievementData
## Reine Datenbeschreibung eines Erfolgs (Säule "Progression", HT-144, Epic HT-E37).
##
## Enthält bewusst KEINE Prüf- oder Belohnungs-Logik – nur die konfigurierbaren
## Kennwerte, die der `AchievementManager` (HT-145) auswertet. Jeder Erfolg ist
## eine `.tres` in `Data/Achievements/` (gleiches Muster wie `BuildingData`,
## `SkillData` und `SynergyRuleData`).
##
## Ein Erfolg ist immer **eine** Bedingung mit **einer** Schwelle: „erreiche X
## von Y". Das reicht für Meilensteine und hält die Daten lesbar; verkettete
## Bedingungen sind Sache der `LevelData` (Staatslevel, HT-E15).
##
## Sowohl `condition` als auch `reward_type` sind freie `StringName`-Schlüssel
## (Muster wie `SkillData.effect_type` und `SynergyRuleData.effect`), damit neue
## Bedingungs- und Belohnungsarten dazukommen können, ohne diese Resource-Klasse
## zu ändern. Welche Schlüssel der Manager kennt, steht dort als Konstanten.

## Stabiler Schlüssel des Erfolgs (z. B. &"first_thousand"). Bleibt er leer,
## füllt der `AchievementManager` ihn aus dem Dateinamen und meldet eine Warnung
## (gleiches Muster wie `BuildingData.id`).
@export var id: StringName = &""

## Anzeigename im Erfolge-Panel und im Freischalt-Toast (HT-146).
@export var display_name: String = "Erfolg"

## Kurzbeschreibung fürs UI – was der Spieler tun muss.
@export_multiline var description: String = ""

## Icon-Schlüssel aus dem Satz (`Assets/Icons/<id>.svg`, HT-61). Leer = kein
## Icon; das Panel bleibt auch dann benutzbar.
@export var icon: StringName = &""

## Anzeige-Reihenfolge im Panel (aufsteigend). Gleiche Werte behalten die
## Lade-Reihenfolge.
@export var sort_order: int = 0

# --- Bedingung ---------------------------------------------------------------

## Was gemessen wird. Der `AchievementManager` kennt die Schlüssel
## `&"population"`, `&"money"`, `&"knowledge"`, `&"state_level"`,
## `&"buildings"` (Gesamtzahl) und `&"building_type"` (Anzahl eines Typs, dann
## zählt `target`). Ein unbekannter Schlüssel wird als 0 gemessen, der Erfolg ist
## also nie erfüllt – kein Absturz, nur eine Warnung beim Laden.
@export var condition: StringName = &""

## Gebäude-id für `condition == &"building_type"` (z. B. &"school"). Bei allen
## anderen Bedingungen bedeutungslos.
@export var target: StringName = &""

## Zu erreichender Wert. Der Erfolg schaltet frei, sobald der gemessene Wert
## diese Schwelle erreicht (`>=`).
@export var threshold: float = 0.0

# --- Belohnung ---------------------------------------------------------------

## Art der Belohnung. Der `AchievementManager` bucht `&"knowledge"` und
## `&"money"`; ein leerer Schlüssel bedeutet „kein Bonus, nur die Auszeichnung".
## Weitere Arten (z. B. Verfassungspunkte) lassen sich hier ergänzen, sobald es
## die Ressource gibt.
@export var reward_type: StringName = &""

## Höhe der Belohnung, Bedeutung abhängig von `reward_type`. <= 0 bucht nichts.
@export var reward_value: float = 0.0

# --- Sichtbarkeit ------------------------------------------------------------

## Versteckt: erscheint im Panel erst nach der Freischaltung, vorher nur als
## anonyme Zeile. Für Überraschungen, die man nicht abarbeiten soll.
@export var hidden: bool = false
