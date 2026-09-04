extends BuildingData
class_name WonderData
## Ein Großprojekt / Wonder (HT-129, Epic HT-E33 – Säule "Bauen", Wirkung auf alle).
##
## Ein Wonder ist ein Gebäude und wird darum auch als eines beschrieben: es erbt
## Grundfläche, Modell, Icon, Baukosten und Kapazitätsverbrauch von
## `BuildingData` und läuft durch denselben Platzier-Weg wie ein Haus. Drei Dinge
## kommen dazu, und nur die stehen hier:
##
##  1. **Einzigartigkeit** (`unique`): es gibt je Staat höchstens eines. Der
##     `WonderManager` merkt sich, welche schon stehen; der `BuildController`
##     weist einen zweiten Bau ab.
##  2. **Bauzeit** (`build_time_minutes`): nach dem Platzieren steht erst eine
##     Baustelle. Gemerkt wird der **absolute** Fertigstellungs-Zeitpunkt (wie
##     bei den Forschungsprojekten, HT-142) – deshalb läuft der Bau auch weiter,
##     während das Spiel geschlossen ist (HT-92).
##  3. **Wirkung** (`effects`): eine Liste globaler Modifikatoren aus demselben
##     Katalog, den auch die Skills nutzen (`SkillEffects`). Ein Wonder wirkt
##     bewusst auf mehrere Kennwerte – sonst wäre es ein teures Gebäude und kein
##     Fern-Ziel.
##
## Die Freischalt-Bedingung nutzt die Bedingungs-Sprache der Erfolge
## (`AchievementLedger.CONDITION_*`): dieselbe Frage („erreiche X von Y") gibt es
## im Spiel schon, sie soll nicht zweimal beantwortet werden.
##
## Enthält wie `BuildingData` nur Daten und **reine** Helfer – wer wann baut,
## entscheidet der `WonderManager`. Jedes Wonder ist eine `.tres` in
## `Data/Wonders/`.

## Nur ein Exemplar je Staat. Bewusst ein Feld und keine feste Regel: ein
## späteres „davon darf es mehrere geben"-Großprojekt braucht dann keinen
## Sonderweg im Controller, nur ein Häkchen weniger.
@export var unique: bool = true

## Bauzeit in Minuten. 0 baut sofort fertig – erlaubt, aber dann ist es kein
## Großprojekt mehr, sondern ein teures Gebäude.
@export var build_time_minutes: float = 10.0

## Die globalen Modifikatoren, die mit der Fertigstellung dauerhaft gelten.
## Leere Liste = das Wonder ist reine Zierde (erlaubt, siehe `effect_text()`).
@export var effects: Array[EffectData] = []

# --- Freischalt-Bedingung ----------------------------------------------------
# Vokabular wie bei den Erfolgen (`AchievementLedger.CONDITION_*`): population,
# money, knowledge, state_level, buildings, building_type. Ein leerer Schlüssel
# heißt „von Anfang an offen"; `unlock_level` (geerbt) gilt zusätzlich.

## Was gemessen wird. Leer = keine zusätzliche Bedingung.
@export var unlock_condition: StringName = &""

## Gebäude-id für `unlock_condition == &"building_type"`.
@export var unlock_target: StringName = &""

## Zu erreichender Wert der Bedingung.
@export var unlock_threshold: float = 0.0


## Bauzeit in Sekunden – die Form, in der der `WonderManager` rechnet. Nie
## negativ: eine unglücklich gepflegte `.tres` baut dann sofort, statt einen
## Fertigstellungs-Zeitpunkt in der Vergangenheit zu erzeugen.
func build_seconds() -> float:
	return maxf(build_time_minutes, 0.0) * SECONDS_PER_MINUTE


## Ist die Freischalt-Bedingung im Zustand `stats` erfüllt (Aufbau siehe
## `AchievementLedger.collect_stats()`)? Ohne Bedingung immer `true`. Das
## Staatslevel prüft der `BuildController` getrennt über `unlock_level` – es ist
## eine Eigenschaft **jedes** Gebäudetyps und nicht der Wonder.
func condition_met(stats: Dictionary) -> bool:
	if unlock_condition.is_empty():
		return true
	return AchievementLedger.measure_condition(
		unlock_condition, unlock_target, stats
	) >= unlock_threshold


## Fortschritt zur Freischalt-Bedingung als Anteil 0..1 – für den Balken im
## Wonder-Panel. Ohne Bedingung (oder ohne sinnvolle Schwelle) voll.
func condition_progress(stats: Dictionary) -> float:
	if unlock_condition.is_empty() or unlock_threshold <= 0.0:
		return 1.0
	var value: float = AchievementLedger.measure_condition(
		unlock_condition, unlock_target, stats
	)
	return clampf(value / unlock_threshold, 0.0, 1.0)


## Die Freischalt-Bedingung als kurzer Satz fürs UI ("250 Einwohner",
## "Staatslevel 3"). Enthält immer auch das Mindest-Staatslevel, wenn es über
## dem Spielstart liegt – beides zusammen ist die Bedingung, die der Spieler
## liest. Leerer String, wenn nichts zu erfüllen ist.
func unlock_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	if unlock_level > 1:
		parts.append(
			AchievementLedger.condition_text(
				AchievementLedger.CONDITION_STATE_LEVEL, &"", float(unlock_level)
			)
		)
	if not unlock_condition.is_empty():
		parts.append(
			AchievementLedger.condition_text(unlock_condition, unlock_target, unlock_threshold)
		)
	return ", ".join(parts)


## Die Wirkung als kurzer Satz fürs UI ("+25 % Wissen, −15 % Forschungszeit").
## Jeder Teil kommt aus `UiFormat.skill_effect()`, damit ein Wonder-Effekt
## genauso geschrieben wird wie derselbe Effekt auf einer Skill-Karte. Effekte,
## deren Wirkung sich nicht als Zahl sagen lässt (`SkillEffects.KIND_FLAG`),
## fallen dabei heraus – für die steht die Beschreibung im Namen der `.tres`.
func effect_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for effect in effects:
		if effect == null:
			continue
		var text: String = UiFormat.skill_effect(effect.effect_type, effect.effect_value)
		if not text.is_empty():
			parts.append(text)
	return ", ".join(parts)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Sekunden pro Minute. Wie überall im Projekt sind Zeiten in Minuten gepflegt
## und in Sekunden gerechnet.
const SECONDS_PER_MINUTE: float = 60.0


## Restzeit eines laufenden Baus in Sekunden, nie negativ. `completes_at` ist der
## **absolute** Fertigstellungs-Zeitpunkt als Unix-Zeit; genau deshalb stimmt die
## Restzeit auch nach einer Pause, in der das Spiel geschlossen war.
static func remaining_seconds(completes_at: float, now: float) -> float:
	return maxf(0.0, completes_at - now)


## Ist ein Bau mit diesem Fertigstellungs-Zeitpunkt durch? Ein Zeitpunkt <= 0
## (nie gestartet) zählt **nicht** als fertig – sonst wäre ein nie gebautes
## Wonder von Anfang an vollendet.
static func is_complete(completes_at: float, now: float) -> bool:
	return completes_at > 0.0 and now >= completes_at
