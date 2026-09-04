extends CanvasLayer
class_name BuildContextMenu
## Kontextmenü am Finger für ein gebautes Gebäude (HT-83, Epic HT-E21).
##
## Auf Touch gibt es kein Rechtsklick-Menü. Ein langer Druck auf ein Gebäude
## (`BuildController.context_requested`) öffnet stattdessen dieses kleine Overlay
## direkt an der Fingerposition. Es bietet genau die zwei Aktionen, die sonst im
## Gebäude-Panel stehen – Ausbauen (HT-67) und Abreißen (HT-68) – und meldet sie
## per Signal an die `GameUi`, die sie wie jede andere Bau-UI an den
## `BuildController` weiterreicht.
##
## Das Menü kennt keine Bau-Regeln: ob Ausbauen möglich ist, entscheidet die
## übergebene `BuildingData` (`can_upgrade()`); ein nicht abreißbares Gebäude
## (Rathaus, HT-E17) blendet den Abriss-Button aus.

## Der Spieler will das ausgewählte Gebäude ausbauen.
signal upgrade_requested()

## Der Spieler will das ausgewählte Gebäude abreißen.
signal demolish_requested()

## CanvasLayer-Ebene: über HUD/Leisten/Panel (10/11), unter echten Modals (20).
const LAYER: int = 15

## Mindestbreite, damit Button-Text plus Preis nebeneinander passen.
const MIN_WIDTH: int = 220

var _dismiss_layer: Control
var _panel: PanelContainer
var _upgrade_button: Button
var _demolish_button: Button


func _ready() -> void:
	layer = LAYER
	visible = false
	_build_ui()


# --- Aufbau --------------------------------------------------------------

func _build_ui() -> void:
	# Ganzflächige, fangende Ebene hinter dem Panel: ein Tipp daneben schließt.
	_dismiss_layer = Control.new()
	_dismiss_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dismiss_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	_dismiss_layer.gui_input.connect(_on_dismiss_input)
	add_child(_dismiss_layer)

	# Glas statt Sheet: das Menü sitzt am Finger mitten auf der Welt und soll sie
	# nicht wegnehmen – es ist ein schwebendes Bedienelement, kein Dialog.
	_panel = UiBuild.panel(&"GlassPanel")
	_panel.custom_minimum_size = Vector2(MIN_WIDTH, 0)
	_dismiss_layer.add_child(_panel)

	var content := UiBuild.vbox(UiTokens.SPACE_SM)
	_panel.add_child(content)

	_upgrade_button = UiBuild.primary_button("Ausbauen", &"upgrade")
	_upgrade_button.name = "UpgradeButton"
	_upgrade_button.pressed.connect(_on_upgrade_pressed)
	content.add_child(_upgrade_button)

	_demolish_button = UiBuild.secondary_button("Abreißen", &"demolish")
	_demolish_button.name = "DemolishButton"
	_demolish_button.pressed.connect(_on_demolish_pressed)
	content.add_child(_demolish_button)


# --- Anzeige ------------------------------------------------------------

## Öffnet das Menü für ein Gebäude an einer Bildschirmposition. Der Preis am
## Ausbauen-Button und der sichtbare Abriss-Button richten sich nach der `data`.
func open_for(data: BuildingData, screen_position: Vector2) -> void:
	if data == null:
		close()
		return

	if data.can_upgrade():
		_upgrade_button.disabled = false
		_upgrade_button.text = "Ausbauen · %s" % UiFormat.compact_number(BuildingCosts.upgrade_cost(data))
	else:
		_upgrade_button.disabled = true
		_upgrade_button.text = "Höchste Stufe"

	_demolish_button.visible = data.demolishable

	visible = true
	_panel.reset_size()
	_place_at(screen_position)


## Schließt das Menü.
func close() -> void:
	visible = false


# --- Platzierung -------------------------------------------------------

## Setzt das Panel an den Finger, aber vollständig im sichtbaren Bereich.
func _place_at(screen_position: Vector2) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_size := _panel.size
	var margin := float(UiTokens.SPACE_MD)
	var pos := screen_position
	pos.x = clampf(pos.x, margin, maxf(margin, viewport_size.x - panel_size.x - margin))
	pos.y = clampf(pos.y, margin, maxf(margin, viewport_size.y - panel_size.y - margin))
	_panel.position = pos


# --- Bedienung --------------------------------------------------------

func _on_dismiss_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()
		_dismiss_layer.accept_event()


func _on_upgrade_pressed() -> void:
	upgrade_requested.emit()
	close()


func _on_demolish_pressed() -> void:
	demolish_requested.emit()
	close()
