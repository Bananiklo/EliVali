extends RefCounted
class_name UiFormat
## Zahlen- und Text-Formatierung der Spiel-UI (HT-62, Epic HT-E18).
##
## Gegenstück zu den `UiTokens` (Aussehen): hier steht, wie Werte im HUD, in den
## Panels und auf den Karten **geschrieben** werden. Alle Funktionen sind rein
## und seiteneffektfrei – damit sind sie ohne Szene testbar
## (`Tests/GameUiTest.gd`).
##
## Grundregel: kompakt statt vollständig. Im HUD ist Platz knapp, und der Spieler
## braucht die Größenordnung, nicht die Nachkommastelle. Das Dezimaltrennzeichen
## ist wie im übrigen Projekt der Punkt.
##
## Reine Konstanten- und Funktionssammlung – wird nie instanziiert.

## Ein Tausender – Teiler für die `k`-Schreibweise.
const THOUSAND: float = 1000.0
## Ab diesem Betrag wird in Millionen (`M`) geschrieben.
const MILLION: float = 1000000.0
## Erst ab diesem Betrag wird abgekürzt. Darunter steht die volle Zahl: im
## frühen Spiel sind 900 und 950 Geld ein Unterschied, "0.9k" wäre keiner.
const COMPACT_FROM: float = 10000.0
## Bis zu diesem Kurzwert bleibt eine Nachkommastelle stehen (12.4k, aber 124k).
const DECIMAL_LIMIT: float = 100.0

## Zeit-Stufen für `duration()`. Bewusst benannt, damit die Umrechnung im Code
## nicht als nackte 60/24 dasteht.
const SECONDS_PER_MINUTE: int = 60
const MINUTES_PER_HOUR: int = 60
const HOURS_PER_DAY: int = 24

# Effekt-Schlüssel der Skills (`SkillData.effect_type`) -> lesbare Wirkung. Der
# Wert wird als Prozentsatz eingesetzt, weil alle bisherigen Effekte
# Multiplikatoren sind.
const _EFFECT_LABELS: Dictionary = {
	&"income_multiplier": "Einkommen",
	&"knowledge_multiplier": "Wissen",
	&"growth_multiplier": "Zuzug",
}


## Kompakte Zahl ohne Vorzeichen-Zwang: 940 -> "940", 1234 -> "1234",
## 12400 -> "12.4k", 124000 -> "124k", 2500000 -> "2.5M". Negative Werte behalten
## ihr Minus.
static func compact_number(value: float) -> String:
	var magnitude: float = absf(value)
	if magnitude < COMPACT_FROM:
		return "%.0f" % value
	if magnitude < MILLION:
		return _short_unit(value / THOUSAND, "k")
	return _short_unit(value / MILLION, "M")


## Kompakte Zahl mit erzwungenem Vorzeichen ("+12.4k", "-30"). Für Werte, bei
## denen die Richtung die eigentliche Aussage ist (Zufriedenheits-Beiträge,
## Synergien).
static func compact_signed(value: float) -> String:
	var text: String = compact_number(value)
	return text if text.begins_with("-") else "+" + text


## Wie `compact_number`, hält aber unter 10 eine Nachkommastelle. Für Raten, bei
## denen der Unterschied zwischen 3.4 und 3.9 pro Minute die Aussage ist.
static func compact_rate(value: float) -> String:
	if absf(value) < 10.0:
		return _trim_zero("%.1f" % value)
	return compact_number(value)


## Rate pro Minute mit Vorzeichen: "+124/min", "+3.4/min".
static func rate_per_minute(value: float) -> String:
	var text: String = compact_rate(value)
	if not text.begins_with("-"):
		text = "+" + text
	return "%s/min" % text


## Zwei zusammengehörende Werte als "12 / 64" (Bevölkerung/Wohnraum,
## Kapazität, Ausbaustufe).
static func ratio(current: float, maximum: float) -> String:
	return "%s / %s" % [compact_number(current), compact_number(maximum)]


## Anteil (0..1) als Prozent mit deutschem Leerzeichen: 0.15 -> "15 %".
static func percent(ratio_value: float) -> String:
	return "%.0f %%" % (ratio_value * 100.0)


## Multiplikator als "×1.15". Für den Zuzugs-Faktor im Steuer-Panel.
static func multiplier(value: float) -> String:
	return "×%.2f" % value


## Zeitspanne in Sekunden als grobe Dauer: "45 s", "12 min", "3 h 12 min",
## "2 d 5 h". Für den „Während du weg warst"-Bericht (HT-94), wo die
## Größenordnung zählt und nicht die Sekunde. Die jeweils kleinste Einheit fällt
## weg, sobald eine größere da ist – "3 h 12 min 07 s" liest niemand.
## Negative Werte gelten als 0.
static func duration(seconds: float) -> String:
	var total: int = maxi(0, int(seconds))
	if total < SECONDS_PER_MINUTE:
		return "%d s" % total

	var minutes: int = total / SECONDS_PER_MINUTE
	if minutes < MINUTES_PER_HOUR:
		return "%d min" % minutes

	var hours: int = minutes / MINUTES_PER_HOUR
	var rest_minutes: int = minutes % MINUTES_PER_HOUR
	if hours < HOURS_PER_DAY:
		if rest_minutes == 0:
			return "%d h" % hours
		return "%d h %d min" % [hours, rest_minutes]

	var days: int = hours / HOURS_PER_DAY
	var rest_hours: int = hours % HOURS_PER_DAY
	if rest_hours == 0:
		return "%d d" % days
	return "%d d %d h" % [days, rest_hours]


## Wirkung eines Skills als kurzer Satzteil: "+10 % Einkommen". Unbekannte
## Effekt-Schlüssel liefern einen leeren String – der Aufrufer zeigt dann nur die
## Beschreibung aus der `SkillData`.
static func skill_effect(effect_type: StringName, value: float) -> String:
	var label: String = _EFFECT_LABELS.get(effect_type, "")
	if label.is_empty():
		return ""
	var sign_prefix: String = "+" if value >= 0.0 else "−"
	return "%s%.0f %% %s" % [sign_prefix, absf(value) * 100.0, label]


## Kurzwert mit Einheit, ohne überflüssige ".0" ("12.4k", "124k", "2M").
static func _short_unit(value: float, unit: String) -> String:
	if absf(value) >= DECIMAL_LIMIT:
		return "%.0f%s" % [value, unit]
	return _trim_zero("%.1f" % value) + unit


## Entfernt eine überflüssige Null-Nachkommastelle ("12.0" -> "12").
static func _trim_zero(text: String) -> String:
	if text.ends_with(".0"):
		return text.substr(0, text.length() - 2)
	return text
