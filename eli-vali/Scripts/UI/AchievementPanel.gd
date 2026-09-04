extends CanvasLayer
class_name AchievementPanel
## Erfolge-Panel (HT-146, Epic HT-E37 – Säule "Progression").
##
## Modal wie Steuer- und Leaderboard-Panel (HT-69/HT-88, gleiche Ebene 20):
## abdunkelnde Fläche + zentrierte `SheetPanel`-Karte, ein Tipp daneben, das
## Kreuz oder Escape schließen. Eine Zeile je Erfolg, in `sort_order`-Reihenfolge
## aus dem `AchievementManager`.
##
## Jede Zeile zeigt Name, Beschreibung, Belohnung und den Fortschritt – erreichte
## mit Häkchen und Akzentfarbe, offene mit Balken und „aktuell / Ziel". Ohne die
## Fortschrittsanzeige wäre ein Erfolg nur eine Ja/Nein-Liste; so sieht der
## Spieler, was in Reichweite ist.
##
## **Versteckte Erfolge** (`AchievementData.hidden`) erscheinen vor der
## Freischaltung als anonyme Zeile ohne Name, Beschreibung und Fortschritt – sie
## sollen überraschen, nicht abgearbeitet werden. Nach der Freischaltung sind sie
## normale Zeilen.
##
## Die Liste scrollt, weil der Erfolgs-Pool wachsen soll, ohne dass das Panel
## über den Bildschirm hinausläuft.

## CanvasLayer-Ebene: wie Steuer- und Leaderboard-Panel – unabhängige Modals,
## es ist nie mehr als eines offen.
const LAYER: int = 20

## Mindestbreite der Dialogfläche (gleiche Größe wie die anderen Modals).
const MIN_WIDTH: int = 460

## Höhe, ab der die Liste scrollt statt weiter zu wachsen.
const LIST_MAX_HEIGHT: int = 420

## Platzhaltertext einer noch versteckten Zeile.
const HIDDEN_NAME: String = "Versteckter Erfolg"
const HIDDEN_DESCRIPTION: String = "Wird sichtbar, sobald du ihn freischaltest."

var _achievements: AchievementLedger

var _summary_label: Label
var _rows: VBoxContainer

# id (StringName) -> die zur Zeile gehörenden Knoten, damit `refresh()` sie
# nachziehen kann, ohne die Liste neu zu bauen.
var _row_nodes: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	visible = false

	_achievements = get_node("/root/AchievementManager") as AchievementLedger

	_build_ui()
	_create_rows()

	_achievements.achievement_unlocked.connect(_on_achievement_unlocked)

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


## Schaltet zwischen offen und geschlossen um (HUD-Button).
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

	# Abdunkelnde Fläche: fängt jeden Tipp daneben ab und schließt.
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

	_rows = UiBuild.vbox(UiTokens.SPACE_MD)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)


func _build_header() -> HBoxContainer:
	var head := UiBuild.hbox(UiTokens.SPACE_MD)
	head.add_child(UiBuild.icon(&"achievement", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Erfolge", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	_summary_label = UiBuild.label("", &"ValueLabel")
	head.add_child(_summary_label)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


func _create_rows() -> void:
	for data in _achievements.get_all():
		_rows.add_child(_build_row(data))


## Eine Zeile: Icon + Name/Beschreibung links, Fortschritt rechts, darunter der
## Balken. Die veränderlichen Knoten landen in `_row_nodes`, damit `refresh()`
## nur Texte und Werte tauscht.
func _build_row(data: AchievementData) -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_XS)
	box.name = "Row_%s" % data.id

	var top := UiBuild.hbox(UiTokens.SPACE_MD)
	box.add_child(top)

	var icon := UiBuild.icon(data.icon, 24, UiTokens.COLOR_TEXT_MUTED)
	top.add_child(icon)

	var texts := UiBuild.vbox(0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(texts)

	var name_label := UiBuild.label("", &"")
	name_label.name = "Name"
	texts.add_child(name_label)

	var description_label := UiBuild.label("", &"MutedLabel")
	description_label.name = "Description"
	texts.add_child(description_label)

	var value_label := UiBuild.label("", &"ValueLabel")
	value_label.name = "Value"
	top.add_child(value_label)

	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, UiTokens.SPACE_XS)
	box.add_child(bar)

	_row_nodes[data.id] = {
		"icon": icon,
		"name": name_label,
		"description": description_label,
		"value": value_label,
		"bar": bar,
	}
	return box


# --- Zustand ---------------------------------------------------------------

func _on_achievement_unlocked(_id: StringName) -> void:
	refresh()


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


## Zieht Kopfzeile und alle Zeilen am aktuellen Stand nach. Läuft auch im
## geschlossenen Zustand mit, damit beim Öffnen nichts nachflackert (gleiches
## Muster wie `LeaderboardPanel.refresh()` und `SkillTreeUI.refresh()`).
func refresh() -> void:
	_summary_label.text = UiFormat.ratio(_achievements.unlocked_count(), _achievements.count())

	var stats := _achievements.collect_stats()
	for data in _achievements.get_all():
		_refresh_row(data, stats)


func _refresh_row(data: AchievementData, stats: Dictionary) -> void:
	var nodes: Dictionary = _row_nodes.get(data.id, {})
	if nodes.is_empty():
		return

	var unlocked: bool = _achievements.is_unlocked(data.id)
	var concealed: bool = data.hidden and not unlocked

	var icon := nodes["icon"] as TextureRect
	var name_label := nodes["name"] as Label
	var description_label := nodes["description"] as Label
	var value_label := nodes["value"] as Label
	var bar := nodes["bar"] as ProgressBar

	if concealed:
		# Kein Name, keine Beschreibung, kein Fortschritt – sonst wäre der
		# Erfolg keine Überraschung mehr, sondern eine Aufgabe.
		icon.texture = UiBuild.icon_texture(&"lock")
		icon.modulate = UiTokens.COLOR_TEXT_MUTED
		name_label.text = HIDDEN_NAME
		description_label.text = HIDDEN_DESCRIPTION
		value_label.text = ""
		bar.value = 0.0
		bar.visible = false
		return

	icon.texture = UiBuild.icon_texture(&"achievement" if data.icon.is_empty() else data.icon)
	icon.modulate = UiTokens.COLOR_ACCENT if unlocked else UiTokens.COLOR_TEXT_MUTED
	name_label.text = data.display_name
	name_label.add_theme_color_override(
		"font_color", UiTokens.COLOR_ACCENT if unlocked else UiTokens.COLOR_TEXT
	)
	description_label.text = _description_of(data, unlocked)

	if unlocked:
		value_label.text = "Erreicht"
		# Ein voller Balken neben „Erreicht" sagt dasselbe zweimal und zieht als
		# durchgehender Strich mehr Aufmerksamkeit auf sich als die Zeile selbst.
		bar.value = 1.0
		bar.visible = false
		return

	bar.visible = true
	value_label.text = UiFormat.ratio(
		AchievementLedger.measure(data, stats), data.threshold
	)
	bar.value = AchievementLedger.progress_ratio(data, stats)


## Beschreibung einer sichtbaren Zeile: die Aufgabe, solange sie offen ist – nach
## der Freischaltung stattdessen die Belohnung, denn die Aufgabe ist erledigt.
## Ein Erfolg ohne Belohnung behält seine Beschreibung.
func _description_of(data: AchievementData, unlocked: bool) -> String:
	if not unlocked:
		return data.description
	var reward: String = AchievementLedger.reward_text(data)
	return reward if not reward.is_empty() else data.description
