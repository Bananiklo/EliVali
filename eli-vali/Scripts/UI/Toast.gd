extends CanvasLayer
class_name ToastLayer
## Benachrichtigungs-Zentrum (HT-71, Epic HT-E18).
##
## Als Autoload registriert (Name "Toast"), damit jedes System ohne feste
## Szenen-Verdrahtung Spieler-Feedback geben kann: `Toast.show_message("...")`.
## Genutzt von Wirtschaft, Bau-Regeln, Bestenliste und Progression.
##
## **Eine** Karte am oberen Bildschirmrand, mittig zwischen den beiden
## HUD-Ecken – nicht mehr ein Stapel mitten im Bild. Der frühere Aufbau hat drei
## Meldungen gleichzeitig über den Staat gelegt; bei laufenden Bestwerten
## (Geld und Einwohner steigen ja ständig) stand dauerhaft etwas im Weg.
##
## Das Modell dahinter ist das eines Handy-Sperrbildschirms:
##  - Es ist immer nur **eine Haupt-Benachrichtigung** zu sehen: die neueste.
##  - Ältere verschwinden nicht, sie stapeln sich dahinter. Wie viele es sind,
##    sagt die Zähler-Pille rechts („+2").
##  - Zeigt der Spieler auf die Karte (oder tippt sie auf dem Handy an), klappt
##    sie auf und zeigt alle gehaltenen Meldungen im Klartext.
##  - Ohne Nachschub blendet die Karte nach ein paar Sekunden aus und vergisst
##    ihren Inhalt. Solange der Zeiger auf ihr steht oder sie aufgeklappt ist,
##    bleibt sie stehen.
##
## Zwei Gewichtungen:
##  - **Meldung** (`show_message`, `show_notice`) – ein Hinweis, kurze Standzeit.
##  - **Ereignis** (`show_level_up`, `show_achievement`, `show_research_done`) –
##    ein Staatslevel, ein dauerhafter Erfolg (HT-146) oder ein fertiges
##    Forschungsprojekt (HT-142). Steht länger und färbt Rahmen und Icon im
##    Akzent. Ein Ereignis ist kein Hinweis, aber es braucht dafür keine zweite
##    Fläche mehr – es ist einfach die wichtigere Karte im selben Feld.
##
## Animiert wird nur Deckkraft und ein kurzer Weg von oben – sparsam, wie im
## Style-Guide vorgesehen.

## Eine **Meldung** ist eingegangen (HT-205) – ein Hinweis, kein Ereignis.
##
## Nur die leise Sorte meldet sich hier. Ein Staatslevel, ein Erfolg oder eine
## fertige Forschung haben längst ihren eigenen, großen Klang (HT-203/HT-204);
## sie zusätzlich anzupingen hieße, jeden Höhepunkt mit einem Nebengeräusch zu
## garnieren.
signal notice_shown()

## Wie lange eine Meldung steht, bevor die Karte ausblendet.
const DISPLAY_SECONDS: float = 3.0

## Ein Ereignis steht länger – es ist die Belohnung für viele Minuten Spiel.
const EVENT_SECONDS: float = 5.0

## Nachlauf, nachdem der Zeiger die Karte verlassen hat.
const HOVER_GRACE_SECONDS: float = 1.5

## So lange bleibt eine **angetippte** Karte aufgeklappt stehen, bevor sie sich
## von selbst wieder schließt. Ohne diese Grenze bliebe auf dem Handy – wo es
## kein „Zeiger weg" gibt – eine einmal aufgeklappte Karte für immer im Bild.
const PINNED_SECONDS: float = 8.0

## So viele Meldungen hält das Zentrum gleichzeitig; die älteste weicht.
const MAX_ENTRIES: int = 5

## Feste Breite der Karte. Zwischen den beiden HUD-Ecken ist Platz für genau
## dieses Maß; eine mitwachsende Karte würde je nach Textlänge wandern.
const CARD_WIDTH: int = 400

## Icon-Kantenlänge auf der Haupt-Zeile bzw. in der aufgeklappten Liste.
const ICON_SIZE: int = 22
const DETAIL_ICON_SIZE: int = 16

## Abstand der Karte vom oberen Rand. Sie steht auf einer Höhe mit den
## HUD-Pillen, in der freien Mitte dazwischen.
const TOP_OFFSET: float = 12.0

## Weg, den die Karte beim Einblenden von oben hereinfährt.
const SLIDE_DISTANCE: float = 18.0

# Ebene über der Spiel-UI (10/11/20) und dem Skill-Tree (50), aber unter dem
# DebugOverlay (128) – das Entwickler-Werkzeug bleibt immer lesbar.
const _LAYER: int = 100

# Gehaltene Meldungen, neueste zuerst. Je Eintrag:
# {icon: StringName, title: String, subtitle: String, event: bool}
var _entries: Array[Dictionary] = []

var _center: VBoxContainer
var _card: PanelContainer
var _icon: TextureRect
var _title_label: Label
var _subtitle_label: Label
var _badge: PanelContainer
var _badge_label: Label
var _chevron: TextureRect
var _detail_box: VBoxContainer

# Zeitpunkt (Ticks in ms), ab dem die Karte ausblenden darf.
var _hide_at_msec: int = 0
# Läuft die Ausblend-Animation gerade? Ein neuer Eintrag bricht sie ab.
var _fading: bool = false
# Der laufende Ein-/Ausblend-Übergang; ein neuer bricht ihn ab.
var _tween: Tween = null
var _hovered: bool = false
# Auf dem Handy gibt es kein Hover: ein Tipp klappt die Karte fest auf.
var _pinned: bool = false
# Zeitpunkt (Ticks in ms), zu dem das Antippen geschah.
var _pinned_at_msec: int = 0
# Grundabstand nach oben inklusive Safe-Area, ohne die Einfahr-Animation.
var _base_top: float = TOP_OFFSET


func _ready() -> void:
	layer = _LAYER
	# Benachrichtigungen müssen auch im Pause-Menü noch aus- und einblenden
	# können – dort meldet das Speichern seinen Erfolg (`PauseMenuUI`).
	process_mode = Node.PROCESS_MODE_ALWAYS

	var root := UiBuild.overlay_root()
	add_child(root)

	_build_card()
	root.add_child(_center)

	# Kein MarginContainer wie beim Rest der UI (HT-84) – die Karte hängt an
	# einem festen Offset, darum hier direkt an der Safe-Area nachziehen.
	get_window().size_changed.connect(_on_window_resized)
	_apply_safe_area()


## Zeigt einen kurzen Hinweis ohne Icon an (Bau-Regeln, Speichern-Rückmeldung).
func show_message(text: String) -> void:
	_push(&"", text, "", false, DISPLAY_SECONDS)


## Zeigt einen Hinweis mit Icon und Zusatzzeile an – etwa einen neuen Bestwert
## (HT-88). Wie `show_message` eine Meldung, keine Feier.
func show_notice(icon_id: StringName, title: String, subtitle: String = "") -> void:
	_push(icon_id, title, subtitle, false, DISPLAY_SECONDS)


## Zeigt einen Staatslevel-Aufstieg hervorgehoben an (HT-E15). `display_name`
## darf leer sein – dann steht nur die Stufe da.
func show_level_up(level: int, display_name: String) -> void:
	_push(&"state_level", "Staatslevel %d" % level, display_name, true, EVENT_SECONDS)


## Zeigt eine Erfolgs-Freischaltung hervorgehoben an (HT-146). `reward` darf leer
## sein (Erfolg ohne Bonus), dann steht nur der Name.
func show_achievement(display_name: String, reward: String) -> void:
	_push(&"achievement", "Erfolg: %s" % display_name, reward, true, EVENT_SECONDS)


## Zeigt ein abgeschlossenes Forschungsprojekt hervorgehoben an (HT-142).
## `effect` darf leer sein, dann steht nur der Name.
func show_research_done(display_name: String, effect: String) -> void:
	_push(&"skills", "Forschung fertig: %s" % display_name, effect, true, EVENT_SECONDS)


# --- Abfragen (UI-Zustand, auch für Tests) ---------------------------------

## Anzahl der gerade gehaltenen Meldungen (sichtbare Haupt-Meldung plus die
## dahinter gestapelten).
func get_message_count() -> int:
	return _entries.size()


## Titel der Haupt-Benachrichtigung (leer, wenn keine steht).
func get_main_title() -> String:
	return String(_entries[0]["title"]) if not _entries.is_empty() else ""


## Alle gehaltenen Titel, neueste zuerst. Für Tests und Debug-Ausgaben.
func get_titles() -> PackedStringArray:
	var out := PackedStringArray()
	for entry in _entries:
		out.append(String(entry["title"]))
	return out


## Ist die Karte gerade aufgeklappt (Zeiger darauf oder angetippt)?
func is_expanded() -> bool:
	return _hovered or _pinned


## Klappt die Karte von außen auf oder zu – denselben Weg nimmt der Tipp auf dem
## Handy.
func set_expanded(value: bool) -> void:
	_pinned = value
	_pinned_at_msec = Time.get_ticks_msec()
	_refresh_card()


# --- Aufbau ----------------------------------------------------------------

## Baut die eine Karte des Zentrums: Haupt-Zeile (Icon, Titel/Zusatz, Zähler,
## Pfeil) und darunter die Liste der älteren Meldungen, die nur aufgeklappt
## sichtbar ist.
func _build_card() -> void:
	_center = VBoxContainer.new()
	_center.name = "NotificationCenter"
	_center.anchor_left = 0.5
	_center.anchor_right = 0.5
	_center.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_center.grow_vertical = Control.GROW_DIRECTION_END
	_center.alignment = BoxContainer.ALIGNMENT_BEGIN
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.visible = false
	_center.modulate.a = 0.0

	_card = UiBuild.panel(&"GlassPanel")
	_card.name = "NotificationCard"
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# Die Karte ist die einzige Fläche des Zentrums, die Eingaben annimmt –
	# darüber laufen Hover und Antippen.
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.mouse_entered.connect(_on_card_mouse_entered)
	_card.mouse_exited.connect(_on_card_mouse_exited)
	_card.gui_input.connect(_on_card_gui_input)
	_center.add_child(_card)

	var content := UiBuild.vbox(UiTokens.SPACE_SM)
	_card.add_child(content)
	content.add_child(_build_main_row())

	_detail_box = UiBuild.vbox(UiTokens.SPACE_SM)
	_detail_box.name = "Details"
	_detail_box.visible = false
	content.add_child(_detail_box)


func _build_main_row() -> HBoxContainer:
	var row := UiBuild.hbox(UiTokens.SPACE_MD)

	_icon = UiBuild.icon(&"", ICON_SIZE, UiTokens.COLOR_TEXT)
	row.add_child(_icon)

	var texts := UiBuild.vbox(0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(texts)

	_title_label = UiBuild.label("", &"")
	_title_label.name = "Title"
	_title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(_title_label)

	_subtitle_label = UiBuild.label("", &"MutedLabel")
	_subtitle_label.name = "Subtitle"
	_subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	texts.add_child(_subtitle_label)

	_badge = _build_badge()
	row.add_child(_badge)

	_chevron = UiBuild.icon(&"chevron_down", DETAIL_ICON_SIZE, UiTokens.COLOR_TEXT_MUTED)
	row.add_child(_chevron)

	return row


## Zähler-Pille „+2" für die Meldungen hinter der Haupt-Meldung. Der Stil steht
## hier im Code, weil er nur an dieser Stelle vorkommt – die Werte kommen
## trotzdem ausschließlich aus den `UiTokens`.
func _build_badge() -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "Badge"
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.visible = false

	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiTokens.COLOR_TEXT, 0.14)
	style.set_corner_radius_all(UiTokens.RADIUS_PILL)
	style.content_margin_left = UiTokens.SPACE_SM
	style.content_margin_right = UiTokens.SPACE_SM
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", style)

	_badge_label = UiBuild.label("", &"MutedLabel")
	_badge_label.add_theme_color_override("font_color", UiTokens.COLOR_TEXT)
	badge.add_child(_badge_label)

	return badge


# --- Eingang ---------------------------------------------------------------

## Nimmt eine Meldung auf: sie wird zur Haupt-Benachrichtigung, die bisherige
## rutscht in den Stapel dahinter, und die Standzeit beginnt von vorn.
func _push(icon_id: StringName, title: String, subtitle: String, is_event: bool, seconds: float) -> void:
	_entries.push_front({
		"icon": icon_id, "title": title, "subtitle": subtitle, "event": is_event,
	})
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_back()

	_hide_at_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	_refresh_card()
	_show_card()

	if not is_event:
		notice_shown.emit()


## Verteilt den aktuellen Stand auf die Karte: Icon, Texte, Zähler, Pfeil und –
## sofern aufgeklappt – die Liste der älteren Meldungen.
func _refresh_card() -> void:
	if _entries.is_empty():
		return

	var main: Dictionary = _entries[0]
	var is_event: bool = bool(main["event"])

	var icon_id: StringName = StringName(main["icon"])
	_icon.texture = UiBuild.icon_texture(icon_id)
	_icon.visible = _icon.texture != null
	_icon.modulate = UiTokens.COLOR_ACCENT if is_event else UiTokens.COLOR_TEXT

	_title_label.text = String(main["title"])
	_subtitle_label.text = String(main["subtitle"])
	_subtitle_label.visible = not _subtitle_label.text.is_empty()

	var expanded: bool = is_expanded()
	var hidden_count: int = _entries.size() - 1

	_badge.visible = hidden_count > 0 and not expanded
	_badge_label.text = "+%d" % hidden_count

	_chevron.visible = hidden_count > 0
	_chevron.texture = UiBuild.icon_texture(&"chevron_up" if expanded else &"chevron_down")

	_apply_accent(is_event)
	_rebuild_details(expanded)


## Ein Ereignis bekommt den Akzent-Rahmen der Karte; eine Meldung behält die
## Haarlinie. Der Stil wird aus dem Theme kopiert, damit Radius, Innenabstand und
## Schatten nicht auseinanderlaufen.
func _apply_accent(active: bool) -> void:
	if not active:
		_card.remove_theme_stylebox_override(&"panel")
		return

	var base := _card.get_theme_stylebox(&"panel") as StyleBoxFlat
	if base == null:
		return
	var style: StyleBoxFlat = base.duplicate()
	style.set_border_width_all(2)
	style.border_color = UiTokens.COLOR_ACCENT
	_card.add_theme_stylebox_override(&"panel", style)


## Baut die aufgeklappte Liste neu: alle Meldungen **hinter** der oben stehenden,
## neueste zuerst. Die Haupt-Meldung selbst steht schon in der Kopfzeile – sie
## noch einmal aufzuführen sähe aus wie ein Fehler.
func _rebuild_details(expanded: bool) -> void:
	for child in _detail_box.get_children():
		_detail_box.remove_child(child)
		child.queue_free()

	_detail_box.visible = expanded and _entries.size() > 1
	if not _detail_box.visible:
		return

	_detail_box.add_child(UiBuild.divider())
	for i in range(1, _entries.size()):
		_detail_box.add_child(_build_detail_row(_entries[i]))


## Eine Zeile der aufgeklappten Liste: kleines Icon, Titel, Zusatz rechts.
## Einzeilig – die Liste ist eine Übersicht, kein Fließtext. Der Titel darf
## abgeschnitten werden (Auslassungspunkte), der kurze Zusatz nie: er trägt die
## Zahl.
func _build_detail_row(entry: Dictionary) -> HBoxContainer:
	var row := UiBuild.hbox(UiTokens.SPACE_SM)

	var is_event: bool = bool(entry["event"])
	# Auch ohne Icon bleibt der Platz stehen, damit die Titel aller Zeilen auf
	# einer Fluchtlinie beginnen.
	row.add_child(UiBuild.icon(
		StringName(entry["icon"]), DETAIL_ICON_SIZE,
		UiTokens.COLOR_ACCENT if is_event else UiTokens.COLOR_TEXT_MUTED
	))

	var title := UiBuild.label(String(entry["title"]), &"MutedLabel")
	title.add_theme_color_override("font_color", UiTokens.COLOR_TEXT)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	# Kürzbarer Text meldet in Godot die Mindestbreite 0. Ohne dieses Flag würde
	# die Zeile ihn deshalb auf nichts zusammenschieben.
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)

	var subtitle_text: String = String(entry["subtitle"])
	if not subtitle_text.is_empty():
		row.add_child(UiBuild.label(subtitle_text, &"MutedLabel"))

	return row


# --- Ein- und Ausblenden ----------------------------------------------------

## Zeigt die Karte an bzw. holt eine gerade ausblendende zurück. Der kurze Weg
## von oben ist die einzige Bewegung des Zentrums.
func _show_card() -> void:
	# Eine Karte, die schon vollständig steht, braucht keine zweite Animation –
	# sonst würde jede Folgemeldung sie neu einfahren lassen.
	if _center.visible and not _fading:
		return

	# Aus dem Nichts fährt sie von oben herein; eine gerade ausblendende wird
	# einfach zurückgeholt, ohne den Weg noch einmal zu fahren.
	var from_scratch: bool = not _center.visible
	_fading = false
	_center.visible = true
	if from_scratch:
		_center.modulate.a = 0.0
		_set_slide(SLIDE_DISTANCE)

	_animate(1.0, 0.0)


## Blendet die Karte aus und vergisst ihren Inhalt – der Verlauf ist keine
## Archivfunktion, sondern nur der Stapel des Augenblicks.
func _hide_card() -> void:
	if _fading or not _center.visible:
		return
	_fading = true
	_animate(0.0, SLIDE_DISTANCE).tween_callback(_on_hidden)


## Fährt Deckkraft und Weg gemeinsam auf die Zielwerte. Ein laufender Übergang
## wird dabei abgebrochen, damit sich zwei Animationen nicht um dieselbe
## Eigenschaft streiten. Gibt den Tween zurück, damit der Aufrufer etwas
## anhängen kann.
func _animate(target_alpha: float, target_slide: float) -> Tween:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	# „Reduzierte Bewegung" (HT-180/HT-226): die Meldung steht sofort da statt
	# hereinzugleiten. Der Tween wird trotzdem gebaut – die Aufrufer hängen ihre
	# Wartezeit daran, und ein `null` hier hieße, jeden von ihnen anzufassen.
	var seconds: float = 0.0 if SettingsStore.motion_reduced() else UiTokens.ANIM_MED

	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(_center, "modulate:a", target_alpha, seconds)
	_tween.tween_method(_set_slide, _current_slide(), target_slide, seconds)
	return _tween.chain()


## Der Weg, den die Karte gerade zurückgelegt hat – aus ihrer Lage
## zurückgerechnet, damit ein abgebrochener Übergang nicht springt.
func _current_slide() -> float:
	return _base_top - _center.offset_top


func _on_hidden() -> void:
	if not _fading:
		return # zwischendurch kam doch noch etwas
	_fading = false
	_center.visible = false
	_pinned = false
	_entries.clear()


## Standzeit prüfen. Bewusst über die Wanduhr (`Time.get_ticks_msec()`) statt
## über `delta`: das Zentrum läuft auch im pausierten Spiel weiter.
func _process(_delta: float) -> void:
	if not _center.visible or _fading or _entries.is_empty():
		return

	var now: int = Time.get_ticks_msec()

	# Eine angetippte Karte klappt nach einer Weile von selbst wieder zu und
	# nimmt danach den normalen Weg nach draußen.
	if _pinned and now >= _pinned_at_msec + int(PINNED_SECONDS * 1000.0):
		_pinned = false
		_refresh_card()
		_hide_at_msec = now + int(HOVER_GRACE_SECONDS * 1000.0)

	if is_expanded():
		return
	if now >= _hide_at_msec:
		_hide_card()


# --- Bedienung -------------------------------------------------------------

func _on_card_mouse_entered() -> void:
	_hovered = true
	# Eine gerade ausblendende Karte kommt zurück, wenn man sie greift.
	_show_card()
	_refresh_card()


func _on_card_mouse_exited() -> void:
	_hovered = false
	_refresh_card()
	# Nach dem Verlassen bleibt die Karte kurz stehen, statt sofort zu gehen.
	_hide_at_msec = maxi(_hide_at_msec, Time.get_ticks_msec() + int(HOVER_GRACE_SECONDS * 1000.0))


## Auf dem Handy gibt es kein Hover: ein Tipp klappt auf, der nächste wieder zu.
func _on_card_gui_input(event: InputEvent) -> void:
	if not UiBuild.is_primary_press(event):
		return
	_pinned = not _pinned
	_pinned_at_msec = Time.get_ticks_msec()
	_refresh_card()
	if not _pinned:
		_hide_at_msec = Time.get_ticks_msec() + int(HOVER_GRACE_SECONDS * 1000.0)
	_card.accept_event()


# --- Lage -------------------------------------------------------------------

func _on_window_resized() -> void:
	_apply_safe_area()


## Zieht den festen Abstand (`TOP_OFFSET`) um das nach, was die Safe-Area des
## Geräts zusätzlich verlangt (HT-84) – ohne Safe-Area-Info (Desktop) bleibt es
## beim festen Wert.
func _apply_safe_area() -> void:
	var insets := SafeAreaContainer.get_insets(get_window())
	_base_top = TOP_OFFSET + insets.y
	_set_slide(0.0)


## Setzt die Karte auf ihren Grundabstand plus `offset` – der Weg, den die
## Ein-/Ausblend-Animation fährt.
func _set_slide(offset: float) -> void:
	var top: float = _base_top - offset
	_center.offset_top = top
	_center.offset_bottom = top
