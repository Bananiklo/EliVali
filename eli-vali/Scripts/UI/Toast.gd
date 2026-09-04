extends CanvasLayer
class_name ToastLayer
## Kurzlebige Meldungen (HT-71, Epic HT-E18).
##
## Als Autoload registriert (Name "Toast"), damit jedes System ohne feste
## Szenen-Verdrahtung Spieler-Feedback geben kann: `Toast.show_message("...")`.
## Genutzt von Wirtschaft, Bau-Regeln und Progression.
##
## Zwei Formen:
##  - **Meldung** – schmale Pille unten mittig, über der Bau-Leiste. Mehrere
##    Meldungen stapeln sich nach oben, statt sich zu überschreiben; die älteste
##    weicht, wenn es zu viele werden. Das ist der Unterschied zum Provisorium
##    aus HT-E6, das jede Meldung durch die nächste ersetzt hat.
##  - **Ereignis** (`show_level_up`, `show_achievement`, `show_research_done`) –
##    größere Karte oben mittig mit Akzent-Rahmen. Ein Staatslevel, ein
##    dauerhafter Erfolg (HT-146) oder ein fertiges Forschungsprojekt (HT-142)
##    ist ein Ereignis, kein Hinweis, und darf deshalb aus der Reihe fallen. Alle
##    drei nutzen dieselbe Karte (`_show_event`), und es steht immer nur eine.
##
## Animiert wird nur die Deckkraft (Ein-/Ausblenden) – sparsam, wie im
## Style-Guide vorgesehen.

## Wie lange eine Meldung steht, bevor sie ausgeblendet wird.
const DISPLAY_SECONDS: float = 2.5

## Ein Aufstieg steht länger – er ist die Belohnung für viele Minuten Spiel.
const LEVEL_UP_SECONDS: float = 4.0

## So viele Meldungen sind gleichzeitig sichtbar; darüber weicht die älteste.
const MAX_MESSAGES: int = 3

## Icon-Kantenlänge auf der Ereignis-Karte – größer als in der Meldungs-Pille.
const EVENT_ICON_SIZE: int = 28

## Abstand des Meldungs-Stapels vom unteren Rand – hoch genug, damit die
## Bau-Leiste (HT-64) frei bleibt.
const BOTTOM_OFFSET: float = 200.0

## Abstand der Aufstiegs-Karte vom oberen Rand – unter dem HUD (HT-62).
const TOP_OFFSET: float = 160.0

# Ebene über der Spiel-UI (10/11/20) und dem Skill-Tree (50), aber unter dem
# DebugOverlay (128) – das Entwickler-Werkzeug bleibt immer lesbar.
const _LAYER: int = 100

var _messages: VBoxContainer
var _events: VBoxContainer


func _ready() -> void:
	layer = _LAYER

	var root := UiBuild.overlay_root()
	add_child(root)

	_messages = _make_stack(true)
	root.add_child(_messages)

	_events = _make_stack(false)
	root.add_child(_events)

	# Kein MarginContainer wie beim Rest der UI (HT-84) – die Stapel hängen an
	# festen Offsets, darum hier direkt an der Safe-Area nachziehen.
	get_window().size_changed.connect(_on_window_resized)
	_apply_safe_area()


## Zeigt `text` für `DISPLAY_SECONDS` Sekunden unten mittig an. Mehrere Aufrufe
## stapeln sich.
func show_message(text: String) -> void:
	while _messages.get_child_count() >= MAX_MESSAGES:
		var oldest: Node = _messages.get_child(0)
		_messages.remove_child(oldest)
		oldest.queue_free()

	var toast := _make_panel(UiTokens.COLOR_BORDER)
	toast.add_child(UiBuild.label(text))
	_messages.add_child(toast)
	_fade(toast, DISPLAY_SECONDS)


## Zeigt einen Staatslevel-Aufstieg hervorgehoben an (HT-E15). `display_name`
## darf leer sein – dann steht nur die Stufe da.
func show_level_up(level: int, display_name: String) -> void:
	_show_event(&"state_level", "Staatslevel %d" % level, display_name)


## Zeigt eine Erfolgs-Freischaltung hervorgehoben an (HT-146). Nutzt dieselbe
## Ereignis-Form wie der Staatslevel-Aufstieg – ein dauerhafter Erfolg ist kein
## Hinweis. `reward` darf leer sein (Erfolg ohne Bonus), dann steht nur der Name.
func show_achievement(display_name: String, reward: String) -> void:
	_show_event(&"achievement", "Erfolg: %s" % display_name, reward)


## Zeigt ein abgeschlossenes Forschungsprojekt hervorgehoben an (HT-142). Wieder
## die Ereignis-Form: der Spieler hat darauf Minuten gewartet. `effect` darf leer
## sein, dann steht nur der Name.
func show_research_done(display_name: String, effect: String) -> void:
	_show_event(&"skills", "Forschung fertig: %s" % display_name, effect)


## Anzahl der gerade sichtbaren Meldungen (ohne Aufstiegs-Karte). Für Tests.
func get_message_count() -> int:
	return _messages.get_child_count()


# --- Aufbau ----------------------------------------------------------------

## Gemeinsame Ereignis-Karte für Aufstieg, Erfolg und Forschung: Akzent-Rahmen,
## Icon links, Titel und optionaler Zusatz rechts. Es steht immer nur **eine**
## Ereignis-Karte – zwei gleichzeitig wären keine Ereignisse mehr.
func _show_event(icon_id: StringName, title: String, subtitle: String) -> void:
	for child in _events.get_children():
		_events.remove_child(child)
		child.queue_free()

	var card := _make_panel(UiTokens.COLOR_ACCENT)
	var row := UiBuild.hbox(UiTokens.SPACE_MD)
	card.add_child(row)

	row.add_child(UiBuild.icon(icon_id, EVENT_ICON_SIZE, UiTokens.COLOR_ACCENT))

	var texts := UiBuild.vbox(UiTokens.SPACE_XS)
	row.add_child(texts)
	texts.add_child(UiBuild.label(title, &"TitleLabel"))
	if not subtitle.is_empty():
		texts.add_child(UiBuild.label(subtitle, &"MutedLabel"))

	_events.add_child(card)
	_fade(card, LEVEL_UP_SECONDS)


## Stapel für Meldungen: unten mittig und nach oben wachsend, bzw. oben mittig
## und nach unten wachsend.
func _make_stack(at_bottom: bool) -> VBoxContainer:
	var stack := VBoxContainer.new()
	stack.anchor_left = 0.5
	stack.anchor_right = 0.5
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", UiTokens.SPACE_SM)

	if at_bottom:
		stack.anchor_top = 1.0
		stack.anchor_bottom = 1.0
		stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
		stack.alignment = BoxContainer.ALIGNMENT_END
	else:
		stack.grow_vertical = Control.GROW_DIRECTION_END
		stack.alignment = BoxContainer.ALIGNMENT_BEGIN

	return stack


func _on_window_resized() -> void:
	_apply_safe_area()


## Zieht die festen Abstände (`BOTTOM_OFFSET` / `TOP_OFFSET`) um das nach, was
## die Safe-Area des Geräts zusätzlich verlangt (HT-84) – ohne Safe-Area-Info
## (Desktop) bleibt es bei den festen Werten.
func _apply_safe_area() -> void:
	var insets := SafeAreaContainer.get_insets(get_window())

	var bottom: float = BOTTOM_OFFSET + insets.w
	_messages.offset_top = -bottom
	_messages.offset_bottom = -bottom

	var top: float = TOP_OFFSET + insets.y
	_events.offset_top = top
	_events.offset_bottom = top


## Meldungsfläche: dunkle Pille mit feinem Rahmen. Der Stil steht hier im Code,
## weil er nur an dieser Stelle vorkommt – die Werte kommen trotzdem
## ausschließlich aus den `UiTokens`.
func _make_panel(border_color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiTokens.COLOR_SURFACE, 0.96)
	style.set_corner_radius_all(UiTokens.RADIUS_LG)
	style.content_margin_left = UiTokens.SPACE_LG
	style.content_margin_right = UiTokens.SPACE_LG
	style.content_margin_top = UiTokens.SPACE_MD
	style.content_margin_bottom = UiTokens.SPACE_MD
	style.set_border_width_all(2)
	style.border_color = border_color
	panel.add_theme_stylebox_override("panel", style)

	return panel


## Einblenden, stehen lassen, ausblenden, entfernen – die einzige Animation der
## Meldungen.
func _fade(node: Control, seconds: float) -> void:
	node.modulate.a = 0.0
	var tween := node.create_tween()
	tween.tween_property(node, "modulate:a", 1.0, UiTokens.ANIM_FAST)
	tween.tween_interval(seconds)
	tween.tween_property(node, "modulate:a", 0.0, UiTokens.ANIM_MED)
	tween.tween_callback(node.queue_free)
