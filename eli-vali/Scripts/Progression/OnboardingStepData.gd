extends Resource
class_name OnboardingStepData
## Ein Schritt des geführten Einstiegs (HT-174, Epic HT-E43).
##
## Der Core-Loop – bauen, Bevölkerung, Wissen und Wirtschaft, optimieren,
## investieren – ist die Stärke des Spiels, aber niemand entdeckt ihn von allein
## aus einer Leiste mit sechs Karten. Eine kurze Kette zeigt ihn einmal komplett.
##
## Ein Schritt besteht aus drei Dingen und sonst nichts:
##  1. **einem Satz** (`text`): was zu tun ist und warum es dem Staat hilft. Nie
##     mehr als einer – zwei Sätze liest im Spiel niemand.
##  2. **einem Ziel** (`highlight`): welches Element gemeint ist. Der Schritt
##     zeigt darauf, statt es zu beschreiben.
##  3. **einer Bedingung** (`condition`, `target`, `threshold`): woran man merkt,
##     dass er erledigt ist.
##
## Erzwungen wird nichts: die Kette wartet, während der Spieler etwas anderes
## tut, und ein Schritt gilt auch dann als erledigt, wenn er nebenbei passiert
## ist. Deshalb sind die Bedingungen **Zustände** („ein Haus steht") und keine
## Ereignisse („du hast gerade geklickt") – wer schon drei Häuser gebaut hat,
## soll nicht aufgefordert werden, eins zu bauen.
##
## Die Schritte sind Daten (`Data/Onboarding/*.tres`), keine `if`-Kette: die
## Reihenfolge, die Sätze und die Schwellen ändert man dort.

# --- Bedingungs-Vokabular ----------------------------------------------------
# Bewusst ein eigenes, kleines: die Erfolge (HT-145) messen den Staat als
# Ganzes, hier geht es um die ersten Handgriffe. Gemeinsam ist beiden, dass die
# Messung eine **reine** Funktion auf einem Zustands-Abbild ist.

## So viele Gebäude eines Typs stehen (`target` = Gebäude-id).
const CONDITION_BUILDING: StringName = &"building"
## So viele Einwohner leben im Staat.
const CONDITION_POPULATION: StringName = &"population"
## Das Rathaus steht auf mindestens dieser Stufe.
const CONDITION_TOWN_HALL_LEVEL: StringName = &"town_hall_level"
## So viele Skills sind gekauft.
const CONDITION_SKILLS: StringName = &"skills"
## Der Spieler hat etwas in der Oberfläche getan (`target` = Aktions-Schlüssel,
## gemeldet über `OnboardingLedger.report_action`). Für Schritte, die kein
## Ergebnis im Staat hinterlassen – „sieh dir den Steuersatz an".
const CONDITION_ACTION: StringName = &"action"

## Stabiler Schlüssel des Schritts (steht so im Spielstand).
@export var id: StringName = &""

## Reihenfolge in der Kette: kleiner zuerst.
@export var sort_order: int = 0

## Der eine Satz: was zu tun ist **und** warum.
@export_multiline var text: String = ""

## Das Element, auf das der Schritt zeigt. Schlüssel, die die `GameUi` auflöst:
## `build_card:<id>`, `hud:<name>`, `catalog`. Leer = kein Ziel, nur der Satz.
@export var highlight: StringName = &""

## Woran der Schritt als erledigt gilt (`CONDITION_*`).
@export var condition: StringName = &""

## Gegenstand der Bedingung: Gebäude-id oder Aktions-Schlüssel.
@export var target: StringName = &""

## Zu erreichender Wert. Bei `CONDITION_ACTION` ohne Bedeutung.
@export var threshold: float = 1.0


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Ein leeres Zustands-Abbild – zugleich die Beschreibung seines Aufbaus. Der
## `OnboardingLedger` füllt es aus Grid, Bevölkerung und Skills.
static func empty_context() -> Dictionary:
	return {
		"building_counts": {},
		"population": 0,
		"town_hall_level": 0,
		"skills": 0,
		"actions": {},
	}


## Der gemessene Wert der Bedingung im Zustand `context`. Für
## `CONDITION_ACTION` 1, wenn die Aktion gemeldet wurde, sonst 0 – so misst sich
## auch sie über dieselbe Schwelle wie alles andere.
static func measure(step: OnboardingStepData, context: Dictionary) -> float:
	if step == null:
		return 0.0
	match step.condition:
		CONDITION_BUILDING:
			var counts: Dictionary = context.get("building_counts", {})
			return float(int(counts.get(step.target, 0)))
		CONDITION_POPULATION:
			return float(int(context.get("population", 0)))
		CONDITION_TOWN_HALL_LEVEL:
			return float(int(context.get("town_hall_level", 0)))
		CONDITION_SKILLS:
			return float(int(context.get("skills", 0)))
		CONDITION_ACTION:
			var actions: Dictionary = context.get("actions", {})
			return 1.0 if actions.has(step.target) else 0.0
		_:
			return 0.0


## Ist der Schritt in diesem Zustand erledigt? Ein Schritt ohne Bedingung gilt
## als erledigt – sonst bliebe die Kette an einer unvollständigen `.tres` hängen.
static func is_met(step: OnboardingStepData, context: Dictionary) -> bool:
	if step == null:
		return true
	if step.condition.is_empty():
		return true
	return measure(step, context) >= step.threshold
