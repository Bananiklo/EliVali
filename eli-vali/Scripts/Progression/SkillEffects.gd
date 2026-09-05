extends RefCounted
class_name SkillEffects
## Katalog aller Skill-Effekt-Typen (HT-165, Epic HT-E41).
##
## `SkillData.effect_type` ist bewusst ein freier `StringName` – neue Effekte
## sollen ohne Änderung an der Resource-Klasse dazukommen können. Genau deshalb
## braucht es diese Liste: sie ist die **einzige Stelle**, an der steht, welche
## Schlüssel das Spiel kennt, was sie bedeuten und wie ihr Wert zu lesen ist.
##
## Zwei Konsumenten:
##   1. `SkillLedger` prüft beim Anwenden gegen `is_known()` und warnt bei einem
##      Tippfehler in einer `.tres` – statt still wirkungslos zu bleiben.
##   2. `UiFormat.skill_effect()` baut daraus den kurzen Wirkungs-Satzteil auf
##      der Skill-Karte ("+10 % Einkommen", "−15 % Ausbaukosten").
##
## Wo der Effekt **ausgewertet** wird, steht nicht hier, sondern im zuständigen
## Fach-Manager – der `SkillLedger` hält nur die Summen (`effect_total()`), die
## Fach-Manager fragen ihn. Der Eintrag "where" in der Tabelle unten nennt die
## Stelle, damit man sie nicht suchen muss.
##
## Reine Konstanten- und Funktionssammlung – wird nie instanziiert.

# --- Art des Werts ----------------------------------------------------------
# Bestimmt allein, wie `effect_value` **geschrieben** wird. Die Rechnung selbst
# macht der jeweilige Fach-Manager.

## Anteil: 0.1 -> "+10 %", -0.15 -> "−15 %".
const KIND_PERCENT: StringName = &"percent"
## Absolute Zahl: 1.0 -> "+1".
const KIND_FLAT: StringName = &"flat"
## Zufriedenheits-Punkte auf der 0..100-Skala: 15.0 -> "+15 Punkte".
const KIND_POINTS: StringName = &"points"
## Der Wert selbst sagt nichts – die Wirkung steckt allein im Vorhandensein
## (z. B. "Schulen kosten keine Staatskapazität"). Die Karte zeigt dann nur die
## Beschreibung aus der `SkillData`.
const KIND_FLAG: StringName = &"flag"

# --- Bestehende Multiplikatoren (HT-42) -------------------------------------
const INCOME_MULTIPLIER: StringName = &"income_multiplier"
const KNOWLEDGE_MULTIPLIER: StringName = &"knowledge_multiplier"
const GROWTH_MULTIPLIER: StringName = &"growth_multiplier"

# --- Bau (HT-164/HT-165) ----------------------------------------------------
const BUILD_COST_MULTIPLIER: StringName = &"build_cost_multiplier"
const UPGRADE_COST_MULTIPLIER: StringName = &"upgrade_cost_multiplier"
const DEMOLISH_REFUND_BONUS: StringName = &"demolish_refund_bonus"
const FIRST_UPGRADE_DISCOUNT: StringName = &"first_upgrade_discount"

# --- Wirtschaft -------------------------------------------------------------
const TAX_TOLERANCE_BONUS: StringName = &"tax_tolerance_bonus"
const CLUSTER_INCOME_BONUS: StringName = &"cluster_income_bonus"
const OFFLINE_YIELD_MULTIPLIER: StringName = &"offline_yield_multiplier"
const INCOME_PER_STATE_LEVEL: StringName = &"income_per_state_level"

# --- Bevölkerung ------------------------------------------------------------
const GROWTH_HAPPINESS_TOLERANCE: StringName = &"growth_happiness_tolerance"
const HOUSING_BONUS_PER_HOUSE: StringName = &"housing_bonus_per_house"
const SYNERGY_RANGE_BONUS: StringName = &"synergy_range_bonus"
const OVERCROWDING_GROWTH: StringName = &"overcrowding_growth"

# --- Wissen -----------------------------------------------------------------
const RESEARCH_TIME_MULTIPLIER: StringName = &"research_time_multiplier"
const RESEARCH_SLOTS: StringName = &"research_slots"
const KNOWLEDGE_FROM_POPULATION: StringName = &"knowledge_from_population"
const RESEARCH_REFUND: StringName = &"research_refund"

# --- Staat ------------------------------------------------------------------
const STATE_CAPACITY_MULTIPLIER: StringName = &"state_capacity_multiplier"
const CAPACITY_FREE_BUILDING: StringName = &"capacity_free_building"
const LEVEL_THRESHOLD_MULTIPLIER: StringName = &"level_threshold_multiplier"
const UNLOCK_LEVEL_BONUS: StringName = &"unlock_level_bonus"

# --- Neugründung / Meta-Perks (HT-123) --------------------------------------
# Diese beiden wirken nicht laufend, sondern **einmal beim Start eines frischen
# Staates**: der `MetaLedger` bucht sie in `apply_start_bonuses()` auf das
# Startguthaben. Sie stehen trotzdem in diesem Katalog und nicht in einem
# eigenen, weil es genau einen Effekt-Katalog geben soll – ein Meta-Perk nutzt
# dieselbe `EffectData` wie ein Großprojekt.

## Zusätzliches Startgeld einer Neugründung (absolute Summe).
const START_MONEY: StringName = &"start_money"
## Zusätzliches Startwissen einer Neugründung (absolute Summe).
const START_KNOWLEDGE: StringName = &"start_knowledge"


## Alle bekannten Effekt-Typen mit ihrer Lesart.
##  - `label`: der Kennwert, auf den der Effekt wirkt (Karten-Text).
##  - `kind`: wie `effect_value` zu schreiben ist (siehe `KIND_*`).
##  - `target`: braucht der Effekt einen Gebäude-Typ in `SkillData.effect_target`?
##  - `where`: der Fach-Manager, der ihn auswertet – nur Doku, nie Logik.
const TYPES: Dictionary = {
	INCOME_MULTIPLIER: {
		"label": "Einkommen", "kind": KIND_PERCENT, "target": false,
		"where": "EconomyLedger._recompute_income",
	},
	KNOWLEDGE_MULTIPLIER: {
		"label": "Wissen", "kind": KIND_PERCENT, "target": false,
		"where": "ProgressionCore._recompute_knowledge_per_minute",
	},
	GROWTH_MULTIPLIER: {
		"label": "Zuzug", "kind": KIND_PERCENT, "target": false,
		"where": "PopulationRegister.get_growth_rate_per_minute",
	},
	BUILD_COST_MULTIPLIER: {
		"label": "Baukosten", "kind": KIND_PERCENT, "target": false,
		"where": "BuildingCosts.build_cost",
	},
	UPGRADE_COST_MULTIPLIER: {
		"label": "Ausbaukosten", "kind": KIND_PERCENT, "target": false,
		"where": "BuildingCosts.upgrade_cost",
	},
	DEMOLISH_REFUND_BONUS: {
		"label": "Abriss-Erstattung", "kind": KIND_PERCENT, "target": false,
		"where": "BuildingCosts.refund_ratio",
	},
	FIRST_UPGRADE_DISCOUNT: {
		"label": "Rabatt auf die erste Ausbaustufe", "kind": KIND_PERCENT, "target": false,
		"where": "BuildingCosts.upgrade_cost",
	},
	TAX_TOLERANCE_BONUS: {
		"label": "steuerfreie Spanne", "kind": KIND_PERCENT, "target": false,
		"where": "PopulationRegister.tax_happiness_malus",
	},
	CLUSTER_INCOME_BONUS: {
		"label": "Einkommen im Verbund", "kind": KIND_PERCENT, "target": true,
		"where": "EconomyLedger._recompute_income",
	},
	OFFLINE_YIELD_MULTIPLIER: {
		"label": "Offline-Ertrag", "kind": KIND_PERCENT, "target": false,
		"where": "SaveLedger._apply_offline_progress",
	},
	INCOME_PER_STATE_LEVEL: {
		"label": "Einkommen je Staatsstufe", "kind": KIND_PERCENT, "target": false,
		"where": "EconomyLedger._recompute_income",
	},
	GROWTH_HAPPINESS_TOLERANCE: {
		"label": "Punkte Zuzugs-Toleranz", "kind": KIND_POINTS, "target": false,
		"where": "PopulationRegister.happiness_growth_factor",
	},
	HOUSING_BONUS_PER_HOUSE: {
		"label": "Wohnraum je Wohngebäude", "kind": KIND_FLAT, "target": false,
		"where": "PopulationRegister.sum_population_capacity",
	},
	SYNERGY_RANGE_BONUS: {
		"label": "Zelle Wirkungsweite", "kind": KIND_FLAT, "target": true,
		"where": "SynergyCatalog.collect_adjacent_type_pairs",
	},
	OVERCROWDING_GROWTH: {
		"label": "Zuzug bei voller Auslastung", "kind": KIND_PERCENT, "target": false,
		"where": "PopulationRegister._on_growth_tick",
	},
	RESEARCH_TIME_MULTIPLIER: {
		"label": "Forschungszeit", "kind": KIND_PERCENT, "target": false,
		"where": "SkillLedger.research_duration",
	},
	RESEARCH_SLOTS: {
		"label": "Forschungsplatz", "kind": KIND_FLAT, "target": false,
		"where": "SkillLedger.research_slots",
	},
	KNOWLEDGE_FROM_POPULATION: {
		"label": "Wissen je Einwohner", "kind": KIND_FLAT, "target": false,
		"where": "ProgressionCore._recompute_knowledge_per_minute",
	},
	RESEARCH_REFUND: {
		"label": "Forschungs-Erstattung", "kind": KIND_PERCENT, "target": false,
		"where": "SkillLedger._complete_research",
	},
	STATE_CAPACITY_MULTIPLIER: {
		"label": "Staatskapazität", "kind": KIND_PERCENT, "target": false,
		"where": "ProgressionCore._recompute_state_capacity",
	},
	CAPACITY_FREE_BUILDING: {
		"label": "kapazitätsfrei", "kind": KIND_FLAG, "target": true,
		"where": "BuildingCosts.capacity_cost",
	},
	LEVEL_THRESHOLD_MULTIPLIER: {
		"label": "Staatslevel-Schwellen", "kind": KIND_PERCENT, "target": false,
		"where": "ProgressionCore._recompute_state_level",
	},
	UNLOCK_LEVEL_BONUS: {
		"label": "Staatsstufe früher freigeschaltet", "kind": KIND_FLAT, "target": false,
		"where": "BuildingCosts.unlock_level",
	},
	START_MONEY: {
		"label": "Startgeld", "kind": KIND_FLAT, "target": false,
		"where": "MetaLedger.apply_start_bonuses",
	},
	START_KNOWLEDGE: {
		"label": "Startwissen", "kind": KIND_FLAT, "target": false,
		"where": "MetaLedger.apply_start_bonuses",
	},
}


## Ist der Schlüssel ein bekannter Effekt-Typ? Ein leerer Schlüssel gilt als
## bekannt: ein Skill ohne Effekt ist erlaubt (reiner Baum-Knoten).
static func is_known(effect_type: StringName) -> bool:
	return effect_type.is_empty() or TYPES.has(effect_type)


## Kennwert, auf den der Effekt wirkt ("Einkommen"). Unbekannt -> leerer String.
static func label(effect_type: StringName) -> String:
	var entry: Dictionary = TYPES.get(effect_type, {})
	return String(entry.get("label", ""))


## Lesart des Werts (`KIND_*`). Unbekannt -> `KIND_FLAG` (nur Beschreibung).
static func kind(effect_type: StringName) -> StringName:
	var entry: Dictionary = TYPES.get(effect_type, {})
	return StringName(entry.get("kind", KIND_FLAG))


## Braucht der Effekt einen Gebäude-Typ in `SkillData.effect_target`?
static func needs_target(effect_type: StringName) -> bool:
	var entry: Dictionary = TYPES.get(effect_type, {})
	return bool(entry.get("target", false))


## Alle bekannten Schlüssel – für Tests und Debug-Ausgaben.
static func all_types() -> Array:
	return TYPES.keys()
