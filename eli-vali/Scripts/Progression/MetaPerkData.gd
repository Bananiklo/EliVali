extends Resource
class_name MetaPerkData
## Ein Perk des Meta-Baums (HT-123, Epic HT-E31 – Säule "Progression").
##
## Meta-Perks werden mit **Verfassungspunkten** gekauft (der Währung, die eine
## Neugründung einbringt, HT-121/HT-122) und wirken ab dem **nächsten** Staat:
## sie heben das Startguthaben an oder legen dauerhafte Multiplikatoren auf die
## Fach-Manager. Genau das macht die Kern-Schleife endlos – ein Neuanfang ist
## danach stärker als der vorige.
##
## Die Wirkung ist bewusst dieselbe `EffectData`-Liste, die auch ein Großprojekt
## trägt (HT-132): es gibt einen Effekt-Katalog (`SkillEffects`) und eine
## Buchhaltung (`EffectTotals`), egal aus welcher Quelle ein Modifikator kommt.
## Neu für die Perks sind nur `SkillEffects.START_MONEY` und
## `SkillEffects.START_KNOWLEDGE`, die einmalig beim Start gebucht werden.
##
## Enthält wie `AchievementData` KEINE Logik – nur die konfigurierbaren
## Kennwerte. Jeder Perk ist eine `.tres` in `Data/MetaPerks/`; wer wann kaufen
## darf, entscheidet der `MetaManager`.

## Stabiler Schlüssel des Perks (z. B. &"founding_capital"). Bleibt er leer,
## füllt der `MetaManager` ihn aus dem Dateinamen und meldet eine Warnung
## (gleiches Muster wie `AchievementData.id`).
@export var id: StringName = &""

## Anzeigename im Perk-Panel.
@export var display_name: String = "Perk"

## Kurzbeschreibung fürs UI – was der Perk dem nächsten Staat bringt.
@export_multiline var description: String = ""

## Icon-Schlüssel aus dem Satz (`Assets/Icons/<id>.svg`). Leer = kein Icon.
@export var icon: StringName = &""

## Anzeige-Reihenfolge im Panel (aufsteigend).
@export var sort_order: int = 0

## Preis in Verfassungspunkten. <= 0 wäre ein Geschenk – erlaubt, aber dann
## gehört der Effekt eher in die Startwerte des Spiels.
@export var cost: int = 1

## Vorausgesetzte Perks (ids). Alle müssen gekauft sein, sonst ist dieser Perk
## gesperrt – so entstehen Ketten, ohne dass der Baum eine eigene Struktur
## braucht (gleiches Muster wie `SkillData.requires`).
@export var requires: Array[StringName] = []

## Die Modifikatoren, die mit dem Kauf dauerhaft gelten. Leere Liste = der Perk
## ist wirkungslos (erlaubt, aber sinnlos – die Warnung kommt beim Laden).
@export var effects: Array[EffectData] = []


## Sind alle Voraussetzungen in `purchased` erfüllt? `purchased` ist ein
## Dictionary `id -> true` (die Form, in der der `MetaLedger` die Käufe hält).
## Ohne Voraussetzungen immer `true`.
func requirements_met(purchased: Dictionary) -> bool:
	for required in requires:
		if not purchased.has(required):
			return false
	return true


## Die Wirkung als kurzer Satz fürs UI ("+500 Startgeld, +10 % Einkommen").
## Jeder Teil kommt aus `UiFormat.skill_effect()`, damit derselbe Effekt überall
## im Spiel gleich geschrieben wird (Muster wie `WonderData.effect_text()`).
func effect_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for effect in effects:
		if effect == null:
			continue
		var text: String = UiFormat.skill_effect(effect.effect_type, effect.effect_value)
		if not text.is_empty():
			parts.append(text)
	return ", ".join(parts)
