extends CanvasLayer
class_name FloatingTextLayer
## Kurzlebige Zahlen an einer Stelle **in der Welt** (HT-148, Epic HT-E38).
##
## Der Unterschied zum Benachrichtigungs-Zentrum (`Toast`) ist der Ort: ein Toast
## sagt „irgendwo ist etwas passiert", ein Floater sagt „**hier** ist etwas
## passiert". Deshalb hängt er an einer Weltposition und nicht am
## Bildschirmrand – wer eine Fabrik neben ein Krankenhaus setzt, soll das Minus
## an der Zelle sehen, auf die er gerade getippt hat.
##
## Die Schicht kennt keinen Anlass und keine Spielregel. Sie bekommt fertige
## Zeilen (Text plus Farbe) und stellt sie dar; welche Zahl eine Zeile wert ist,
## entscheidet der Aufrufer (`GameUi`).
##
## Bewegung ist bewusst knapp gehalten (Style-Guide): ein kurzer Weg nach oben
## und ein Ausblenden, sonst nichts. Bei „reduzierter Bewegung" (HT-153) bleibt
## der Weg weg und nur das Ausblenden übrig – die Zahl ist Information und darf
## deshalb nicht ganz verschwinden.

## Ebene: über HUD (10) und Panels (11), unter Modals (20). Der Floater gehört
## optisch zur Welt, darf aber nie ein Panel verdecken.
const LAYER: int = 12

## Weg, den ein Floater nach oben zurücklegt, bevor er verschwindet.
const RISE_PIXELS: float = 46.0

## Lebensdauer inklusive Ausblenden.
const SECONDS: float = 1.4

## Anteil der Lebensdauer, den der Floater voll sichtbar steht, bevor er
## ausblendet. Ohne diese Standzeit wäre die Zahl beim Lesen schon halb weg.
const HOLD_RATIO: float = 0.45

## So viele Floater dürfen gleichzeitig stehen. Wer im Schnellbau zwanzig Häuser
## setzt, soll keine Textwand bekommen – der älteste weicht.
const MAX_FLOATERS: int = 6

## Schriftgröße der Zeilen. Etwas größer als die Sekundär-Info im HUD: der
## Floater steht nur kurz und muss im Vorbeischauen lesbar sein.
const FONT_SIZE: int = UiTokens.FONT_MD


## Ein einzelner Floater. Eigene Klasse, damit `rise` eine echte, tweenbare
## Eigenschaft ist: die Bildschirmlage wird jeden Frame neu aus der Weltposition
## berechnet, ein getweentes `position` würde davon überschrieben.
class Floater extends VBoxContainer:
	var world_position: Vector3 = Vector3.ZERO
	var rise: float = 0.0
	## Fach, in dem dieser Floater steht (leer = eigenständig, siehe `show_at_world`).
	var slot: StringName = &""


var _root: Control


func _ready() -> void:
	layer = LAYER
	_root = UiBuild.overlay_root()
	add_child(_root)


## Zeigt eine oder mehrere Zeilen an `world_position` an. Jede Zeile ist ein
## Dictionary `{text: String, color: Color}`; eine leere Liste tut nichts.
##
## `slot` ist ein **Fach** (HT-186): ein neuer Floater mit demselben, nicht leeren
## Fach löst den vorigen sofort ab. Damit bleibt von einer Sorte Meldung immer
## höchstens eine im Bild – schnelle Mehrfach-Tipps auf dieselbe gesperrte Zelle
## erzeugen keine Hinweis-Kaskade. Ohne Fach (Standard) stapeln sich Floater wie
## bisher bis `MAX_FLOATERS`; zwei Synergie-Zahlen an zwei Zellen sind ja zwei
## Aussagen und nicht dieselbe zweimal.
func show_at_world(
	world_position: Vector3, lines: Array[Dictionary], slot: StringName = &""
) -> void:
	if lines.is_empty() or _root == null:
		return

	_clear_slot(slot)
	_trim_to_limit()

	var floater := Floater.new()
	floater.world_position = world_position
	floater.slot = slot
	floater.mouse_filter = Control.MOUSE_FILTER_IGNORE
	floater.add_theme_constant_override("separation", 0)
	# Bis zur ersten Projektion im nächsten Frame steht der Floater sonst kurz
	# in der linken oberen Ecke.
	floater.modulate.a = 0.0

	for line in lines:
		floater.add_child(_build_line(line))

	_root.add_child(floater)
	_animate(floater)


## Anzahl der gerade stehenden Floater – für Tests und Debug-Ausgaben.
func get_floater_count() -> int:
	return _root.get_child_count() if _root != null else 0


func _build_line(entry: Dictionary) -> Label:
	var label := UiBuild.label(String(entry.get("text", "")))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override(
		"font_color", entry.get("color", UiTokens.COLOR_TEXT) as Color
	)
	# Über der 3D-Welt steht der Text auf allem Möglichen – ein dunkler Umriss
	# hält ihn auch auf einem hellen Dach lesbar.
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", UiTokens.COLOR_BG)
	return label


## Einblenden, Weg nach oben, Ausblenden – und danach weg. Der Knoten räumt sich
## selbst ab; die Schicht führt keine Liste, die auseinanderlaufen könnte.
func _animate(floater: Floater) -> void:
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(floater, "modulate:a", 1.0, UiTokens.ANIM_FAST)

	if not _reduce_motion():
		tween.tween_property(floater, "rise", RISE_PIXELS, SECONDS)

	tween.chain().tween_interval(SECONDS * HOLD_RATIO)
	tween.chain().tween_property(floater, "modulate:a", 0.0, SECONDS * (1.0 - HOLD_RATIO))
	tween.chain().tween_callback(floater.queue_free)


## Räumt das Fach `slot` (siehe `show_at_world`), bevor ein neuer Floater
## hineinkommt. Ein leeres Fach heißt „kein Fach" und räumt nichts.
func _clear_slot(slot: StringName) -> void:
	if slot.is_empty():
		return
	for child in _root.get_children():
		var floater := child as Floater
		if floater != null and floater.slot == slot:
			_root.remove_child(floater)
			floater.queue_free()


## Anzahl der gerade stehenden Floater im Fach `slot` – für Tests.
func get_slot_count(slot: StringName) -> int:
	var total: int = 0
	if _root == null:
		return total
	for child in _root.get_children():
		var floater := child as Floater
		if floater != null and floater.slot == slot:
			total += 1
	return total


## Hält die Zahl der gleichzeitig stehenden Floater unter der Grenze, indem der
## älteste sofort geht.
func _trim_to_limit() -> void:
	while _root.get_child_count() >= MAX_FLOATERS:
		var oldest := _root.get_child(0)
		_root.remove_child(oldest)
		oldest.queue_free()


## Die Bildschirmlage folgt der Kamera: dreht oder zoomt der Spieler während der
## anderthalb Sekunden, bleibt der Floater an seiner Zelle statt mitzuwandern.
func _process(_delta: float) -> void:
	if _root == null or _root.get_child_count() == 0:
		return

	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return

	for child in _root.get_children():
		var floater := child as Floater
		if floater == null:
			continue
		# Hinter der Kamera gibt es keine sinnvolle Projektion – dort würde der
		# Floater gespiegelt am falschen Ende auftauchen.
		if camera.is_position_behind(floater.world_position):
			floater.visible = false
			continue
		floater.visible = true
		var screen: Vector2 = camera.unproject_position(floater.world_position)
		floater.position = Vector2(
			screen.x - floater.size.x * 0.5,
			screen.y - floater.size.y - floater.rise
		)


## Spieler-Einstellung „reduzierte Bewegung" (HT-180). Die Antwort steht seit
## HT-226 an einer Stelle: sechs Kopien derselben zwei Zeilen waren sechs
## Gelegenheiten, sie auseinanderlaufen zu lassen.
func _reduce_motion() -> bool:
	return SettingsStore.motion_reduced()
