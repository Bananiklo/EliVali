extends RefCounted
class_name BuildingCosts
## Preise und Kapazitätskosten eines Gebäudes **mit** den aktiven Skill-Effekten
## (HT-165, Epic HT-E41).
##
## `BuildingData` liefert den Listenpreis: was ein Gebäude auf seiner Stufe laut
## Daten kostet. Was der Spieler tatsächlich zahlt, hängt zusätzlich am
## Skill-Baum (Baukosten −10 %, Ausbaukosten −15 %, erste Ausbaustufe zum halben
## Preis, Schulen ohne Kapazitätskosten …). Diese Sammlung ist die **einzige**
## Stelle, an der beides zusammenkommt – Bau-Leiste, Bau-Menü, Gebäude-Panel,
## Kontextmenü und `BuildController` fragen alle hier, statt jeder für sich
## denselben Abzug zu rechnen (HT-165, Akzeptanzkriterium „an einer Stelle").
##
## Die Modifikatoren kommen dabei nicht aus einer eigenen Buchhaltung, sondern
## vom `SkillManager` – er bleibt die einzige Quelle der aktiven Effekte. Fehlt
## der Autoload (Unit-Tests ohne Szene), gelten die Listenpreise unverändert;
## genau deshalb sind die reinen Rechenschritte unten noch einmal als statische
## Helfer ohne Katalog-Zugriff da.
##
## Reine Funktionssammlung – wird nie instanziiert.

## Untergrenze jedes Kosten-Faktors. Auch eine unglücklich gestapelte
## Skill-Kette darf ein Gebäude nicht verschenken – der Baum soll verbilligen,
## nicht abschaffen.
const MIN_COST_FACTOR: float = 0.2

## Höchste Abriss-Erstattung. Über 1.0 wäre der Abriss ein Geschäft und der
## Bau-Loop eine Geldmaschine.
const MAX_REFUND_RATIO: float = 1.0

## Kleinstes Staatslevel, auf das ein Gebäude vorgezogen werden kann. Level 1
## ist der Spielstart – früher gibt es nichts.
const MIN_UNLOCK_LEVEL: int = 1


## Baukosten eines Gebäudes mit allen aktiven Skill-Effekten.
static func build_cost(data: BuildingData) -> float:
	if data == null:
		return 0.0
	var skills := _skills()
	if skills == null:
		return data.get_cost()
	return scaled_cost(
		data.get_cost(), skills.effect_multiplier(SkillEffects.BUILD_COST_MULTIPLIER)
	)


## Kosten der nächsten Ausbaustufe mit allen aktiven Skill-Effekten. Die erste
## Ausbaustufe (Level 1 -> 2) kann zusätzlich vergünstigt sein – der Skill soll
## den Einstieg ins Ausbauen öffnen, nicht den Endausbau verschenken.
static func upgrade_cost(data: BuildingData) -> float:
	if data == null:
		return 0.0
	var skills := _skills()
	if skills == null:
		return data.get_next_upgrade_cost()

	var factor: float = skills.effect_multiplier(SkillEffects.UPGRADE_COST_MULTIPLIER)
	if data.level <= 1:
		factor *= 1.0 - skills.effect_total(SkillEffects.FIRST_UPGRADE_DISCOUNT)
	return scaled_cost(data.get_next_upgrade_cost(), factor)


## Staatskapazität, die ein Gebäude verbraucht. Ein Skill kann einen ganzen
## Gebäudetyp davon befreien (`capacity_free_building`).
static func capacity_cost(data: BuildingData) -> int:
	if data == null:
		return 0
	var skills := _skills()
	if skills != null and skills.has_effect(SkillEffects.CAPACITY_FREE_BUILDING, data.id):
		return 0
	return data.get_state_capacity_cost()


## Anteil der Baukosten, den ein Abriss erstattet: der im `BuildController`
## eingestellte Sockel plus die Skill-Boni, gedeckelt auf `MAX_REFUND_RATIO`.
static func refund_ratio(base_ratio: float) -> float:
	var skills := _skills()
	if skills == null:
		return clampf(base_ratio, 0.0, MAX_REFUND_RATIO)
	return clamped_refund(base_ratio + skills.effect_total(SkillEffects.DEMOLISH_REFUND_BONUS))


## Staatslevel, ab dem ein Gebäude gebaut werden darf – gegebenenfalls um die
## Stufen vorgezogen, die `unlock_level_bonus` freikauft.
static func unlock_level(data: BuildingData) -> int:
	if data == null:
		return MIN_UNLOCK_LEVEL
	var skills := _skills()
	if skills == null:
		return data.unlock_level
	var bonus: int = int(skills.effect_total(SkillEffects.UNLOCK_LEVEL_BONUS))
	return maxi(data.unlock_level - bonus, MIN_UNLOCK_LEVEL)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Listenpreis mal Kosten-Faktor, nie unter `MIN_COST_FACTOR` des Listenpreises
## und nie negativ. Getrennt vom Katalog-Zugriff, damit die Klemmung ohne
## Autoload prüfbar ist.
static func scaled_cost(base: float, factor: float) -> float:
	return maxf(0.0, base * maxf(factor, MIN_COST_FACTOR))


## Erstattungsanteil auf `[0, MAX_REFUND_RATIO]` geklemmt.
static func clamped_refund(ratio: float) -> float:
	return clampf(ratio, 0.0, MAX_REFUND_RATIO)


## Der `SkillManager`-Autoload, oder `null` außerhalb einer laufenden Szene
## (Unit-Tests, Editor-Werkzeuge). Bewusst bei jedem Aufruf frisch geholt: diese
## Klasse hat keinen Zustand und darf keinen Knoten über seine Lebenszeit hinaus
## festhalten.
static func _skills() -> SkillLedger:
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null or loop.root == null:
		return null
	return loop.root.get_node_or_null(^"SkillManager") as SkillLedger
