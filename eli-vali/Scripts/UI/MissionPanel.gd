extends CanvasLayer
class_name MissionPanel
## Auftragskarten-Panel (HT-128, Epic HT-E32 – Säule "Progression").
##
## Modal wie Erfolge-, Steuer- und Leaderboard-Panel (gleiche Ebene 20):
## abdunkelnde Fläche + zentrierte `SheetPanel`-Karte, ein Tipp daneben, das
## Kreuz oder Escape schließen. Erreichbar über den HUD-Knopf.
##
## Eine Karte je laufendem Auftrag, Tages- vor Wochen-Aufträgen. Jede zeigt
## Name, Bedingung, Belohnung und den Fortschritt; ein erfüllter Auftrag tauscht
## den Balken gegen den **Abhol-Knopf** – erst das Abholen bucht die Belohnung
## (`MissionManager.claim()`), damit der Gewinn ein sichtbarer Moment ist und
## nicht nebenbei durchläuft.
##
## In der Kopfzeile steht der Streak (HT-127) mit seinem Belohnungs-Faktor: er
## ist der Grund, morgen wiederzukommen, und gehört deshalb an die
## auffälligste Stelle des Panels.
##
## Die Karten werden bei jeder Rotation neu gebaut (es sind eine Handvoll), die
## Fortschritts-Werte dagegen nur nachgezogen – sie ändern sich im Sekundentakt.

## CanvasLayer-Ebene: wie die anderen Modals – es ist nie mehr als eines offen.
const LAYER: int = 20

## Mindestbreite der Dialogfläche (gleiche Größe wie die anderen Modals).
const MIN_WIDTH: int = 460

## Höhe, ab der die Liste scrollt statt weiter zu wachsen.
const LIST_MAX_HEIGHT: int = 420

var _missions: MissionLedger

var _streak_label: Label
var _rows: VBoxContainer

# id (StringName) -> die veränderlichen Knoten einer Karte.
var _row_nodes: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	visible = false

	_missions = get_node_or_null("/root/MissionManager") as MissionLedger

	_build_ui()
	_rebuild_rows()

	if _missions != null:
		_missions.missions_changed.connect(_on_missions_changed)
		_missions.mission_progress_changed.connect(_on_mission_changed)
		_missions.mission_completed.connect(_on_mission_changed)
		_missions.mission_claimed.connect(_on_mission_changed)

	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	close()
	# Sonst würde derselbe Druck durchfallen und das Pause-Menü aufmachen.
	get_viewport().set_input_as_handled()


# --- Öffnen / Schließen -----------------------------------------------------

## Öffnet das Panel.
func open() -> void:
	visible = true
	refresh()


## Schließt das Panel.
func close() -> void:
	visible = false


## Schaltet zwischen offen und geschlossen um (HUD-Knopf).
func toggle() -> void:
	if visible:
		close()
	else:
		open()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var backdrop := Panel.new()
	backdrop.theme_type_variation = &"OverlayBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.gui_input.connect(_on_backdrop_input)
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := UiBuild.panel(&"SheetPanel")
	panel.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	center.add_child(panel)

	var content := UiBuild.vbox(UiTokens.SPACE_LG)
	panel.add_child(content)

	content.add_child(_build_header())
	content.add_child(UiBuild.divider())

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_MAX_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)

	_rows = UiBuild.vbox(UiTokens.SPACE_LG)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)
	head.add_child(UiBuild.icon(&"check", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Aufträge", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	_streak_label = UiBuild.label("", &"ValueLabel")
	_streak_label.name = "Streak"
	head.add_child(_streak_label)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


## Baut die Karten der laufenden Aufträge neu. Läuft bei jeder Rotation – es
## sind eine Handvoll Karten, ein Neuaufbau ist billiger als eine Diff-Logik.
func _rebuild_rows() -> void:
	_row_nodes.clear()
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()

	if _missions == null:
		return

	var active: Array[StringName] = _missions.get_active()
	if active.is_empty():
		_rows.add_child(UiBuild.wrapped_label(
			"Gerade laufen keine Aufträge. Morgen liegen neue bereit.", MIN_WIDTH - 80
		))
		return

	for id in active:
		var data := _missions.get_data(id)
		if data != null:
			_rows.add_child(_build_row(data))


## Eine Karte: Icon + Name/Bedingung links, Belohnung rechts, darunter der
## Balken bzw. – sobald erfüllt – der Abhol-Knopf.
func _build_row(data: MissionData) -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_XS)
	box.name = "Mission_%s" % data.id

	var top := UiBuild.hbox(UiTokens.SPACE_MD)
	box.add_child(top)

	var icon := UiBuild.icon(data.icon, 24, UiTokens.COLOR_TEXT_MUTED)
	top.add_child(icon)

	var texts := UiBuild.vbox(0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(texts)

	var name_label := UiBuild.label(_title_of(data))
	name_label.name = "Name"
	texts.add_child(name_label)

	var description_label := UiBuild.label(data.description, &"MutedLabel")
	description_label.name = "Description"
	texts.add_child(description_label)

	var reward_label := UiBuild.label(data.reward_text(), &"AccentLabel")
	reward_label.name = "Reward"
	top.add_child(reward_label)

	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, UiTokens.SPACE_XS)
	box.add_child(bar)

	var claim_button := UiBuild.primary_button("Belohnung abholen")
	claim_button.name = "Claim"
	claim_button.visible = false
	claim_button.pressed.connect(_on_claim_pressed.bind(data.id))
	box.add_child(claim_button)

	_row_nodes[data.id] = {
		"icon": icon,
		"name": name_label,
		"description": description_label,
		"reward": reward_label,
		"bar": bar,
		"claim": claim_button,
	}
	return box


## Der Kartentitel: der Name, bei einem Wochen-Auftrag mit seinem Zeitfenster
## davor – die längere Laufzeit ist der Grund für die höhere Belohnung.
func _title_of(data: MissionData) -> String:
	return "Woche: %s" % data.display_name if data.is_weekly() else data.display_name


# --- Zustand ---------------------------------------------------------------

func _on_missions_changed() -> void:
	_rebuild_rows()
	refresh()


func _on_mission_changed(_id: StringName) -> void:
	refresh()


func _on_claim_pressed(id: StringName) -> void:
	if _missions != null:
		_missions.claim(id)
	refresh()


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


## Zieht Kopfzeile und alle Karten am aktuellen Stand nach. Läuft auch im
## geschlossenen Zustand mit, damit beim Öffnen nichts nachflackert (gleiches
## Muster wie `AchievementPanel.refresh()`).
func refresh() -> void:
	if _missions == null:
		return

	_streak_label.text = _streak_text()

	var stats := _missions.collect_stats()
	for id in _missions.get_active():
		var data := _missions.get_data(id)
		if data != null:
			_refresh_row(data, stats)


## Der Streak als kurzer Text ("Streak 5 Tage · ×1,25"). Ohne Streak steht dort
## der Hinweis, wie er entsteht – eine leere Stelle erklärt nichts.
func _streak_text() -> String:
	var streak: int = _missions.get_streak()
	if streak <= 0:
		return "Noch kein Streak"
	var factor: float = _missions.get_streak_multiplier()
	var days: String = "%d Tag" % streak if streak == 1 else "%d Tage" % streak
	if is_equal_approx(factor, 1.0):
		return "Streak %s" % days
	return "Streak %s · %s" % [days, UiFormat.multiplier(factor)]


func _refresh_row(data: MissionData, stats: Dictionary) -> void:
	var nodes: Dictionary = _row_nodes.get(data.id, {})
	if nodes.is_empty():
		return

	var icon := nodes["icon"] as TextureRect
	var name_label := nodes["name"] as Label
	var description_label := nodes["description"] as Label
	var reward_label := nodes["reward"] as Label
	var bar := nodes["bar"] as ProgressBar
	var claim_button := nodes["claim"] as Button

	var completed: bool = _missions.is_completed(data.id)
	var claimable: bool = _missions.is_claimable(data.id)

	icon.modulate = UiTokens.COLOR_ACCENT if completed else UiTokens.COLOR_TEXT_MUTED
	name_label.add_theme_color_override(
		"font_color", UiTokens.COLOR_ACCENT if completed else UiTokens.COLOR_TEXT
	)
	name_label.text = _title_of(data)

	# Solange der Auftrag läuft, zählt der Stand gegen das Ziel; danach steht
	# dort, was er eingebracht hat.
	description_label.text = _progress_text(data, stats, completed)
	reward_label.text = data.reward_text()

	claim_button.visible = claimable
	# Ein voller Balken neben „abgeholt" sagt dasselbe zweimal.
	bar.visible = not completed
	bar.value = _missions.progress_of(data.id)


## Die zweite Zeile einer Karte: die Bedingung mit Stand, solange der Auftrag
## offen ist – sonst „Erfüllt" bzw. „Abgeholt".
func _progress_text(data: MissionData, stats: Dictionary, completed: bool) -> String:
	if completed:
		return "Abgeholt" if _missions.is_claimed(data.id) else "Erfüllt"

	var condition: String = data.condition_text()
	if data.hold_seconds > 0.0 and MissionData.is_holding(data, stats):
		var left: float = maxf(0.0, data.hold_seconds - _missions.held_seconds(data.id))
		return "%s · noch %s" % [condition, UiFormat.duration(left)]
	if condition.is_empty():
		return data.description
	return "%s · %s" % [
		condition, UiFormat.ratio(MissionData.measure(data, stats), data.threshold)
	]
