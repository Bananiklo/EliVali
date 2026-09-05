extends PanelContainer
class_name KitStatChip
## Kompakte Info-Kachel aus dem UI-Kit (HT-60, Epic HT-E18): ein Icon plus ein
## Wert.
##
## Baustein der Ressourcen-Anzeige im HUD (HT-62) und der Kosten-Anzeigen in den
## Panels. Der Wert wird zur Laufzeit über `set_value()` aktualisiert; Icon,
## Startwert und Gewichtung lassen sich im Inspector setzen.
##
## Zwei Gewichtungen (HT-62): `prominent = false` ist die kompakte Sekundär-Info
## (kleine, gedämpfte Schrift), `prominent = true` die Kernressource, die den
## Blick führen soll (große Schrift, volle Textfarbe).

## Icon-Kantenlänge in der kompakten bzw. der prominenten Variante.
const ICON_SIZE_COMPACT: int = 20
const ICON_SIZE_PROMINENT: int = 26

## Monochromes Icon links neben dem Wert (`Assets/Icons/`, HT-61).
@export var icon_texture: Texture2D:
	set(value):
		icon_texture = value
		_sync()

## Angezeigter Wert. Reiner Anzeige-String – die Formatierung (z. B. "12.4k")
## übernimmt der Aufrufer (`UiFormat`).
@export var value_text: String = "0":
	set(value):
		value_text = value
		_sync()

## Kernressource statt Sekundär-Info: größere Schrift, volle Textfarbe.
@export var prominent: bool = false:
	set(value):
		prominent = value
		_sync()

# Farbe des Wertes. `null` (= Standard) folgt der Gewichtung, ein gesetzter Wert
# überschreibt sie (Warnung, Fehler, Akzent).
var _value_color: Color = Color(0, 0, 0, 0)
var _has_value_color: bool = false


func _ready() -> void:
	_sync()


## Aktualisiert den angezeigten Wert als fertigen Text.
##
## Der Gegenpol zu `set_number()` (HT-147): wer hier schreibt, will genau diesen
## Text sehen. Ein laufender Zahl-Tick wird deshalb abgebrochen und der Chip
## vergisst seinen Zahlen-Stand – sonst zählte der nächste `set_number()` von
## einem Wert los, der längst nicht mehr dasteht.
func set_value(text: String) -> void:
	_stop_tick()
	_has_number = false
	value_text = text


## Färbt den Wert abweichend ein – für Zustandsaussagen (Kapazität fast voll,
## Zufriedenheit im Stagnationsbereich). Ohne Aufruf folgt die Farbe der
## Gewichtung.
func set_value_color(color: Color) -> void:
	_value_color = color
	_has_value_color = true
	_sync()


## Nimmt eine zuvor gesetzte Sonderfarbe zurück.
func clear_value_color() -> void:
	_has_value_color = false
	_sync()


## Spiegelt Icon, Wert und Gewichtung auf die Kindknoten. No-op, solange die
## Kindknoten noch nicht existieren (z. B. während ein Setter beim Aufbau der
## Szene feuert) – `_ready()` holt die Synchronisation dann nach.
func _sync() -> void:
	var icon_rect := get_node_or_null(^"%Icon") as TextureRect
	var value_label := get_node_or_null(^"%Value") as Label
	if icon_rect == null or value_label == null:
		return

	icon_rect.texture = icon_texture
	value_label.text = value_text

	var icon_size: int = ICON_SIZE_PROMINENT if prominent else ICON_SIZE_COMPACT
	icon_rect.custom_minimum_size = Vector2(icon_size, icon_size)

	var base_color: Color = UiTokens.COLOR_TEXT if prominent else UiTokens.COLOR_TEXT_MUTED
	icon_rect.modulate = base_color
	value_label.add_theme_font_size_override(
		"font_size", UiTokens.FONT_LG if prominent else UiTokens.FONT_SM
	)
	value_label.add_theme_color_override(
		"font_color", _value_color if _has_value_color else base_color
	)


# --- Zahl-Tick (HT-147, Epic HT-E38) ---------------------------------------
# Eine Kennzahl, die von 1200 auf 700 springt, liest sich wie ein Fehler; eine,
# die dorthin zählt, liest sich wie eine Folge der eigenen Handlung. Der Chip
# bekommt deshalb einen zweiten, **zahlenden** Eingang: `set_number()` kennt den
# vorherigen Wert und darf deshalb dazwischen interpolieren. Der String-Eingang
# `set_value()` bleibt unverändert für alles, was keine Zahl ist.
#
# Die Schwellen stehen hier als benannte Konstanten und nicht als Zahlen im
# Code: ob ein Schritt eine Animation wert ist, ist eine Geschmacksfrage, die
# man beim Spielen nachjustiert.

## Ein Schritt muss mindestens so groß sein, damit überhaupt animiert wird.
## Darunter (Wissens-Tick, Zufriedenheits-Nachkommastelle) wird der neue Wert
## direkt hingeschrieben – sonst liefe im HUD dauerhaft ein Tween.
const TICK_MIN_DELTA: float = 1.0

## ... und er muss zusätzlich diesen Anteil des bisherigen Werts ausmachen. Bei
## 50.000 Geld ist ein Schritt von 20 keine sichtbare Änderung mehr.
const TICK_MIN_RATIO: float = 0.002

## Ab diesem Anteil gilt der Sprung als groß: er läuft länger und bekommt den
## Farb-Flash. Ein Hausbau (−500 von 2000) liegt darüber, der Einkommens-Tick
## nicht.
const FLASH_MIN_RATIO: float = 0.05

## Wie lange der Farb-Flash zurück auf die normale Textfarbe braucht.
const FLASH_SECONDS: float = 0.45

# Zuletzt gesetzter **Ziel**wert und ob überhaupt schon einer gesetzt wurde.
# Ohne Vorgängerwert gibt es nichts zu interpolieren – der erste Wert steht
# sofort da.
var _target_number: float = 0.0
var _has_number: bool = false

# Der gerade angezeigte Wert. Weicht während des Tweens vom Ziel ab.
var _shown_number: float = 0.0

# Wie aus der Zahl der Anzeigetext wird. Leer = `UiFormat.compact_number`.
var _formatter: Callable = Callable()

var _tick_tween: Tween = null
var _flash_tween: Tween = null


## Setzt den Wert als **Zahl**: der Chip zählt vom bisherigen Stand dorthin und
## blitzt bei großen Sprüngen kurz in der Richtungsfarbe auf (grün hoch, rot
## runter).
##
## `formatter` macht aus dem laufenden Zwischenwert den Anzeigetext. Damit
## bleibt die Schreibweise beim Aufrufer (`UiFormat`), und auch zusammengesetzte
## Anzeigen wie „12 / 64" lassen sich ticken – animiert wird die erste Zahl, die
## zweite steckt in der Closure.
func set_number(value: float, formatter: Callable = Callable()) -> void:
	_formatter = formatter

	var previous: float = _target_number
	var known: bool = _has_number
	_target_number = value
	_has_number = true

	# Erster Wert, Chip nicht im Baum (Aufbau) oder zu kleiner Schritt: direkt
	# hinschreiben. `is_tick_worthy` hält die Dauerlast aus dem HUD heraus.
	if not known or not is_inside_tree() or not is_tick_worthy(previous, value):
		_stop_tick()
		_apply_number(value)
		return

	var big: bool = is_flash_step(previous, value)
	if big:
		_flash(value >= previous)

	if _reduce_motion():
		_stop_tick()
		_apply_number(value)
		return

	_stop_tick()
	_tick_tween = create_tween()
	_tick_tween.tween_method(
		_apply_number, _shown_number, value,
		UiTokens.ANIM_MED if big else UiTokens.ANIM_FAST
	)


## Bringt einen laufenden Zahl-Tick sofort ans Ziel.
##
## Für jede Stelle, an der der Wert **jetzt** stimmen muss und niemand zusehen
## kann, wie er dorthin zählt: ein Chip, der gerade wieder sichtbar wird,
## ein Bildschirmfoto, ein Test. Ohne laufenden Tick passiert nichts.
func settle() -> void:
	if not _has_number:
		return
	_stop_tick()
	_apply_number(_target_number)


## Ist der Schritt von `previous` nach `next` groß genug, um ihn zu zeigen?
## Statisch und seiteneffektfrei, damit die Schwelle ohne Szene prüfbar ist.
static func is_tick_worthy(previous: float, next: float) -> bool:
	var delta: float = absf(next - previous)
	if delta < TICK_MIN_DELTA:
		return false
	return delta >= TICK_MIN_RATIO * maxf(1.0, absf(previous))


## Ist der Schritt groß genug für den Farb-Flash? Immer eine Teilmenge von
## `is_tick_worthy` – was nicht tickt, blitzt auch nicht.
static func is_flash_step(previous: float, next: float) -> bool:
	if not is_tick_worthy(previous, next):
		return false
	return absf(next - previous) >= FLASH_MIN_RATIO * maxf(1.0, absf(previous))


# Schreibt einen Zwischen- oder Endwert in den Text. Einziger Weg, auf dem der
# Zahl-Eingang die Anzeige berührt.
func _apply_number(value: float) -> void:
	_shown_number = value
	value_text = _format_number(value)


func _format_number(value: float) -> String:
	if _formatter.is_valid():
		return String(_formatter.call(value))
	return UiFormat.compact_number(value)


# Kurzes Aufblitzen in der Richtungsfarbe. Bewusst über `modulate` des
# Wert-Labels und nicht über die Schriftfarbe: `set_value_color()` (Kapazität
# fast voll, Zufriedenheit im Stagnationsbereich) sagt einen **Zustand** aus und
# darf davon nicht überschrieben werden. Die Tönung legt sich darüber und läuft
# wieder heraus.
func _flash(positive: bool) -> void:
	if _reduce_motion():
		return
	var value_label := get_node_or_null(^"%Value") as Label
	if value_label == null:
		return

	if _flash_tween != null and _flash_tween.is_valid():
		_flash_tween.kill()

	value_label.modulate = UiTokens.COLOR_POSITIVE if positive else UiTokens.COLOR_NEGATIVE
	_flash_tween = create_tween()
	_flash_tween.tween_property(value_label, "modulate", Color.WHITE, FLASH_SECONDS)


func _stop_tick() -> void:
	if _tick_tween != null and _tick_tween.is_valid():
		_tick_tween.kill()
	_tick_tween = null


## Spieler-Einstellung „reduzierte Bewegung" (HT-153): dann steht der Wert
## sofort da und blitzt nicht. Ohne Autoload (Tests) gilt sie als aus.
func _reduce_motion() -> bool:
	var settings := get_node_or_null(^"/root/Settings") as SettingsStore
	return settings != null and settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)
