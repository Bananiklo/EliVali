extends CanvasLayer
class_name MetaPerkPanelUI
## Meta-Perk-Baum (HT-123/HT-124, Epic HT-E31 – Säule "Progression").
##
## Hier werden die Verfassungspunkte ausgegeben, die eine Neugründung einbringt
## (HT-121/HT-122). Aufbau wie die anderen Modals: abdunkelnde Fläche,
## zentrierte `SheetPanel`-Karte, ein Tipp daneben oder Escape schließen.
##
## Autoload wie der Skill-Tree, nicht Teil der `GameUi`: der Einstieg liegt im
## Pause-Menü, und das ist selbst ein Autoload – ein Panel in der Welt-Szene
## käme dort nicht heran. Außerdem ist der Baum Meta-Fortschritt und gehört
## damit nicht dem gerade laufenden Staat.
##
## Eine Zeile je Perk in `sort_order`-Reihenfolge, mit Preis, Wirkung und
## Kauf-Knopf. Gesperrte Perks (Voraussetzung fehlt) zeigen statt des Knopfes,
## was ihnen fehlt – der Baum soll lesbar sein, bevor man ihn sich leisten kann.

## CanvasLayer-Ebene: über dem Pause-Menü (80), aus dem er aufgerufen wird,
## unter Toasts (100) und DebugOverlay (128).
const LAYER: int = 90

## Mindestbreite der Dialogfläche (gleiche Größe wie die anderen Modals).
const MIN_WIDTH: int = 460

## Höhe, ab der die Liste scrollt statt weiter zu wachsen.
const LIST_MAX_HEIGHT: int = 420

var _meta: MetaLedger

var _points_label: Label
var _rows: VBoxContainer

# id (StringName) -> die veränderlichen Knoten einer Zeile.
var _row_nodes: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	visible = false
	# Weiterlaufen, während der Baum pausiert ist: aufgerufen wird das Panel aus
	# dem Pause-Menü, dort steht der Rest des Spiels still.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_meta = get_node_or_null("/root/MetaManager") as MetaLedger

	_build_ui()
	_create_rows()

	if _meta != null:
		_meta.points_changed.connect(_on_meta_changed)
		_meta.perk_purchased.connect(_on_perk_purchased)

	refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	close()
	# Sonst schlösse derselbe Druck auch das Pause-Menü darunter.
	get_viewport().set_input_as_handled()


# --- Öffnen / Schließen -----------------------------------------------------

## Öffnet das Panel.
func open() -> void:
	visible = true
	refresh()


## Schließt das Panel.
func close() -> void:
	visible = false


## Schaltet zwischen offen und geschlossen um.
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
	head.add_child(UiBuild.icon(&"state_level", 24, UiTokens.COLOR_TEXT_MUTED))
	head.add_child(UiBuild.label("Verfassung", &"TitleLabel"))
	head.add_child(UiBuild.spacer())

	_points_label = UiBuild.label("", &"ValueLabel")
	_points_label.name = "Points"
	head.add_child(_points_label)

	var close_button := UiBuild.icon_button(&"close")
	close_button.tooltip_text = "Schließen"
	close_button.pressed.connect(close)
	head.add_child(close_button)

	return head


func _create_rows() -> void:
	if _meta == null:
		return
	var perks: Array[MetaPerkData] = _meta.get_all()
	if perks.is_empty():
		_rows.add_child(UiBuild.wrapped_label(
			"Noch keine Perks verfügbar.", MIN_WIDTH - 80
		))
		return
	for data in perks:
		_rows.add_child(_build_row(data))


## Eine Zeile: Icon + Name/Wirkung links, Preis rechts, darunter der Knopf.
func _build_row(data: MetaPerkData) -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_XS)
	box.name = "Perk_%s" % data.id

	var top := UiBuild.hbox(UiTokens.SPACE_MD)
	box.add_child(top)

	var icon := UiBuild.icon(data.icon, 24, UiTokens.COLOR_TEXT_MUTED)
	top.add_child(icon)

	var texts := UiBuild.vbox(0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(texts)

	var name_label := UiBuild.label(data.display_name)
	name_label.name = "Name"
	texts.add_child(name_label)

	var effect_label := UiBuild.label("", &"MutedLabel")
	effect_label.name = "Effect"
	texts.add_child(effect_label)

	var cost_label := UiBuild.label("", &"ValueLabel")
	cost_label.name = "Cost"
	top.add_child(cost_label)

	var buy_button := UiBuild.secondary_button("Freischalten")
	buy_button.name = "Buy"
	buy_button.pressed.connect(_on_buy_pressed.bind(data.id))
	box.add_child(buy_button)

	_row_nodes[data.id] = {
		"icon": icon,
		"name": name_label,
		"effect": effect_label,
		"cost": cost_label,
		"buy": buy_button,
	}
	return box


# --- Zustand ---------------------------------------------------------------

func _on_meta_changed(_value: int) -> void:
	refresh()


func _on_perk_purchased(_id: StringName) -> void:
	refresh()


func _on_buy_pressed(id: StringName) -> void:
	if _meta != null:
		_meta.purchase(id)
	refresh()


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()


## Zieht Kopfzeile und alle Zeilen am aktuellen Stand nach.
func refresh() -> void:
	if _meta == null:
		return

	_points_label.text = _points_text(_meta.get_points())

	for data in _meta.get_all():
		_refresh_row(data)


## Der Punktestand als Text ("3 Verfassungspunkte").
func _points_text(points: int) -> String:
	return "%d Verfassungspunkt%s" % [points, "" if points == 1 else "e"]


func _refresh_row(data: MetaPerkData) -> void:
	var nodes: Dictionary = _row_nodes.get(data.id, {})
	if nodes.is_empty():
		return

	var icon := nodes["icon"] as TextureRect
	var name_label := nodes["name"] as Label
	var effect_label := nodes["effect"] as Label
	var cost_label := nodes["cost"] as Label
	var buy_button := nodes["buy"] as Button

	var purchased: bool = _meta.is_purchased(data.id)
	var available: bool = _meta.is_available(data.id)

	icon.modulate = UiTokens.COLOR_ACCENT if purchased else UiTokens.COLOR_TEXT_MUTED
	name_label.text = data.display_name
	name_label.add_theme_color_override(
		"font_color", UiTokens.COLOR_ACCENT if purchased else UiTokens.COLOR_TEXT
	)

	var effect: String = data.effect_text()
	effect_label.text = effect if not effect.is_empty() else data.description

	if purchased:
		cost_label.text = "Freigeschaltet"
		buy_button.visible = false
		return

	cost_label.text = "%d P" % data.cost
	buy_button.visible = true
	buy_button.disabled = not _meta.can_purchase(data.id)
	# Ein gesperrter Perk sagt, was ihm fehlt – „Freischalten" ohne Erklärung
	# wäre eine Sackgasse.
	buy_button.text = "Freischalten" if available else _requirement_text(data)


## Was einem gesperrten Perk noch fehlt ("Braucht: Gründungskapital").
func _requirement_text(data: MetaPerkData) -> String:
	var names: PackedStringArray = PackedStringArray()
	for required in data.requires:
		if _meta.is_purchased(required):
			continue
		var other := _meta.get_data(required)
		names.append(other.display_name if other != null else String(required))
	if names.is_empty():
		return "Freischalten"
	return "Braucht: %s" % ", ".join(names)
