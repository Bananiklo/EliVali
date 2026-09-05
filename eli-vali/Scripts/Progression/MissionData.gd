extends Resource
class_name MissionData
## Ein Auftrag / eine Auftragskarte (HT-125, Epic HT-E32 – Säule "Progression").
##
## Ein Auftrag ist ein **kurzfristiges Ziel für diese Sitzung**: „bring 300
## Einwohner unter", „halte die Zufriedenheit fünf Minuten über 75", „stell drei
## Schulen hin". Er rotiert täglich bzw. wöchentlich (`MissionManager`), bringt
## eine Belohnung und speist über den Streak (HT-127) die Langzeit-Motivation.
##
## Die Bedingung nutzt bewusst dieselbe Sprache wie Erfolge und Großprojekte
## (`AchievementLedger.CONDITION_*`): dieselbe Frage („erreiche X von Y") gibt es
## im Spiel schon, sie soll nicht dreimal beantwortet werden. Der einzige
## Zusatz ist `hold_seconds` – manche Aufträge wollen nicht, dass ein Wert
## einmal kurz anspringt, sondern dass er sich **hält**.
##
## Enthält wie `AchievementData` KEINE Prüf-Logik über den reinen Evaluator
## hinaus – wer wann rotiert und ausschüttet, entscheidet der `MissionManager`.
## Jeder Auftrag ist eine `.tres` in `Data/Missions/`.

## Zeitfenster: täglicher Auftrag (rotiert zum Tageswechsel).
const PERIOD_DAILY: StringName = &"daily"
## Zeitfenster: wöchentlicher Auftrag (rotiert zum Wochenwechsel, größer und
## besser bezahlt).
const PERIOD_WEEKLY: StringName = &"weekly"

## Stabiler Schlüssel des Auftrags (z. B. &"daily_population"). Bleibt er leer,
## füllt der `MissionManager` ihn aus dem Dateinamen und meldet eine Warnung.
@export var id: StringName = &""

## Anzeigename auf der Auftragskarte.
@export var display_name: String = "Auftrag"

## Kurzbeschreibung fürs UI – was zu tun ist.
@export_multiline var description: String = ""

## Icon-Schlüssel aus dem Satz (`Assets/Icons/<id>.svg`). Leer = kein Icon.
@export var icon: StringName = &""

## Anzeige-Reihenfolge innerhalb eines Zeitfensters (aufsteigend).
@export var sort_order: int = 0

## Zeitfenster (`PERIOD_DAILY` / `PERIOD_WEEKLY`). Ein unbekannter Wert wird wie
## `PERIOD_DAILY` behandelt und beim Laden gemeldet.
@export var period: StringName = PERIOD_DAILY

# --- Bedingung ---------------------------------------------------------------

## Was gemessen wird – ein Schlüssel aus `AchievementLedger.CONDITIONS`
## (Bevölkerung, Geld, Wissen, Staatslevel, Gebäude, Gebäudetyp, Zufriedenheit,
## Einkommen je Minute).
@export var condition: StringName = &""

## Gebäude-id für `condition == &"building_type"` (z. B. &"school"). Bei allen
## anderen Bedingungen bedeutungslos.
@export var target: StringName = &""

## Zu erreichender Wert (`>=` gilt als erfüllt).
@export var threshold: float = 0.0

## Wie lange die Bedingung **gehalten** werden muss (Sekunden). 0 = sie muss nur
## einmal zutreffen. Für Aufträge wie „halte die Zufriedenheit über 75": der
## `MissionManager` zählt die Sekunden, in denen die Bedingung greift, und setzt
## den Zähler zurück, sobald sie reißt.
@export var hold_seconds: float = 0.0

# --- Belohnung ---------------------------------------------------------------

## Art der Belohnung: &"money", &"knowledge" oder &"constitution" (Meta-Währung,
## HT-121). Ein leerer Schlüssel bedeutet „keine Belohnung".
@export var reward_type: StringName = &""

## Höhe der Belohnung, Bedeutung abhängig von `reward_type`. <= 0 bucht nichts.
@export var reward_value: float = 0.0


## Das Zeitfenster, auf `PERIOD_DAILY` / `PERIOD_WEEKLY` normiert.
func normalized_period() -> StringName:
	return PERIOD_WEEKLY if period == PERIOD_WEEKLY else PERIOD_DAILY


## Ist dies ein wöchentlicher Auftrag?
func is_weekly() -> bool:
	return normalized_period() == PERIOD_WEEKLY


## Die Bedingung als kurzer Satz fürs UI ("300 Einwohner", "3 × Schule").
## Braucht der Auftrag Ausdauer, hängt die Haltedauer hinten an.
func condition_text() -> String:
	var text: String = AchievementLedger.condition_text(condition, target, threshold)
	if hold_seconds > 0.0 and not text.is_empty():
		return "%s für %s" % [text, UiFormat.duration(hold_seconds)]
	return text


## Die Belohnung als kurzer Satzteil fürs UI ("+2.5k Geld", "+1 Verfassungspunkt").
## Ohne Belohnung ein leerer String.
func reward_text() -> String:
	return reward_label(reward_type, reward_value)


# --- Reiner Evaluator (statisch, seiteneffektfrei – unit-testbar) -------------

## Der gemessene Wert im Zustand `stats` (Aufbau siehe
## `AchievementLedger.collect_stats()`). Eine unbekannte Bedingung misst 0 – der
## Auftrag ist dann nie erfüllt, statt zu krachen.
static func measure(data: MissionData, stats: Dictionary) -> float:
	return AchievementLedger.measure_condition(data.condition, data.target, stats)


## Greift die Bedingung **gerade**? Das ist noch nicht die Erfüllung: ein
## Auftrag mit `hold_seconds` verlangt zusätzlich Ausdauer (siehe `is_met`).
static func is_holding(data: MissionData, stats: Dictionary) -> bool:
	return measure(data, stats) >= data.threshold


## Ist der Auftrag erfüllt? `held_seconds` ist die bisher am Stück gehaltene
## Zeit; ohne `hold_seconds` spielt sie keine Rolle.
static func is_met(data: MissionData, stats: Dictionary, held_seconds: float = 0.0) -> bool:
	if not is_holding(data, stats):
		return false
	return held_seconds >= data.hold_seconds


## Fortschritt als Anteil 0..1. Zwei Abschnitte, die nacheinander laufen:
## erst der Weg zur Schwelle, dann – bei einem Ausdauer-Auftrag – die gehaltene
## Zeit. Solange die Schwelle nicht steht, zeigt der Balken den Weg dorthin;
## steht sie, füllt er sich mit der Haltedauer.
static func progress_ratio(
	data: MissionData, stats: Dictionary, held_seconds: float = 0.0
) -> float:
	if data.hold_seconds > 0.0:
		if not is_holding(data, stats):
			return clampf(_value_ratio(data, stats), 0.0, 0.99)
		return clampf(held_seconds / data.hold_seconds, 0.0, 1.0)
	return clampf(_value_ratio(data, stats), 0.0, 1.0)


## Der Anteil des Messwerts an der Schwelle. Eine Schwelle <= 0 gilt als
## erreicht, damit die Anzeige nicht durch null teilt.
static func _value_ratio(data: MissionData, stats: Dictionary) -> float:
	if data.threshold <= 0.0:
		return 1.0
	return measure(data, stats) / data.threshold


## Eine Belohnung als kurzer Satzteil. Getrennt von `reward_text()`, weil der
## `MissionManager` denselben Satz auch für die **angehobene** Belohnung eines
## Streaks braucht (HT-127) – dort gibt es keine `MissionData` mit dem Wert.
static func reward_label(reward_type_key: StringName, value: float) -> String:
	if value <= 0.0:
		return ""
	match reward_type_key:
		&"money":
			return "+%s Geld" % UiFormat.compact_number(value)
		&"knowledge":
			return "+%s Wissen" % UiFormat.compact_number(value)
		&"constitution":
			var points: int = int(value)
			return "+%d Verfassungspunkt%s" % [points, "" if points == 1 else "e"]
		_:
			return ""
