extends RefCounted
class_name OfflineProgress
## Offline-Fortschritt: Balancing und reine Rechnung (Epic HT-E25).
##
## Das Spiel läuft über zeitbasierte Ticks (EconomyManager, PopulationManager,
## ProgressionManager) und speichert automatisch. Diese Sammlung rechnet den
## Fortschritt für die Zeit nach, in der das Spiel geschlossen war: aus den beim
## Laden abgeleiteten Raten mal der verstrichenen Realzeit, gedeckelt und
## abgeschwächt. Ziel ist ein Wiederkehr-Anreiz, **ohne** dass eine Pause
## bestraft wird – wer zurückkommt, findet Fortschritt vor, wer durchspielt,
## bleibt trotzdem im Vorteil.
##
## Bewusst **kein** Autoload und keine Simulation: hier werden keine Events,
## Level-Aufstiege oder Skill-Käufe nachgeholt, nur die drei laufenden Raten
## hochgerechnet. Alle Funktionen sind statisch und seiteneffektfrei, damit sie
## ohne Szene und ohne Autoloads testbar sind (Muster wie `UiFormat`).
##
## Diese Datei ist zugleich die **einzige** Stelle fürs Offline-Balancing
## (HT-95): die drei Konstanten unten lassen sich anpassen, ohne dass irgendeine
## Logik mitgeändert werden muss. `SaveManager` und die Fach-Manager lesen sie
## von hier.

# --- Balancing (HT-95) -------------------------------------------------------

## Obergrenze der angerechneten Abwesenheit in Sekunden (Default 8 Stunden).
## Alles darüber wird abgeschnitten: eine Woche Pause soll keinen Staat
## verschenken, aber eine Nacht soll sich lohnen. Wirkt auch als Schutz gegen
## eine grob verstellte Systemuhr.
const OFFLINE_SECONDS_CAP: float = 8.0 * 3600.0

## Wirkungsgrad der Offline-Zeit (0..1, Default 0.5): der Staat läuft ohne
## Aufsicht nur mit halber Kraft weiter. Kleiner = aktives Spielen lohnt sich
## mehr, größer = die Pause wird großzügiger belohnt.
const OFFLINE_EFFICIENCY: float = 0.5

## Erst ab dieser Abwesenheit erscheint der „Während du weg warst"-Bericht.
## Darunter bleibt der Start still – ein kurzer Neustart soll kein Modal
## aufmachen. Der Ertrag wird trotzdem gutgeschrieben.
const OFFLINE_REPORT_MIN_SECONDS: float = 60.0

## Sekunden pro Minute – die Raten sind projektweit als „pro Minute" definiert
## (gleiches Muster wie in den Fach-Managern).
const SECONDS_PER_MINUTE: float = 60.0

# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Angerechnete Abwesenheit in Sekunden zwischen zwei Unix-Zeitstempeln (UTC),
## geklemmt auf `[0, cap]`:
##  - kein Zeitstempel (`saved_at <= 0`, neuer oder alter Spielstand) -> 0
##  - negative Differenz (Uhr zurückgestellt) -> 0, nie ein Malus
##  - Differenz über `cap` -> `cap`
static func offline_seconds(saved_at: float, now: float, cap: float) -> float:
	if saved_at <= 0.0:
		return 0.0
	return clampf(now - saved_at, 0.0, maxf(0.0, cap))


## Wirkungsgrad der Offline-Zeit samt Skill-Bonus (HT-164,
## `offline_yield_multiplier`): der Sockel mal `1 + bonus`, gedeckelt auf 1.0.
## Kein Skill soll die Abwesenheit **besser** stellen als aktives Spielen – der
## Bonus schließt den Abstand, er dreht ihn nicht um. Ein negativer Bonus
## (Datenfehler) zählt als keiner.
static func efficiency_with_bonus(bonus: float) -> float:
	return minf(OFFLINE_EFFICIENCY * (1.0 + maxf(bonus, 0.0)), 1.0)


## Ertrag einer Minutenrate über `seconds`, abgeschwächt um `efficiency`.
## Negative Raten oder Zeiten liefern 0 – Offline-Zeit kostet nie etwas.
static func offline_gain(rate_per_minute: float, seconds: float, efficiency: float) -> float:
	if rate_per_minute <= 0.0 or seconds <= 0.0 or efficiency <= 0.0:
		return 0.0
	return rate_per_minute * (seconds / SECONDS_PER_MINUTE) * efficiency


## Lohnt sich ein Bericht? Nur ab `OFFLINE_REPORT_MIN_SECONDS` **und** nur, wenn
## überhaupt etwas dazugekommen ist – ein leeres Modal ist keine Meldung wert
## (etwa nach einer Nacht mit leerem Staat).
static func should_report(seconds: float, money: float, population: int, knowledge: float) -> bool:
	if seconds < OFFLINE_REPORT_MIN_SECONDS:
		return false
	return money > 0.0 or population > 0 or knowledge > 0.0
