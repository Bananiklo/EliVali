extends CanvasLayer
class_name ToastLayer
## Kurzlebige Hinweis-Meldung am unteren Bildschirmrand, knapp über dem Bau-Menü.
##
## Als Autoload registriert (Name "Toast"), damit jedes System ohne feste
## Szenen-Verdrahtung Spieler-Feedback geben kann: `Toast.show_message("...")`.
## Aktuell genutzt von der Wirtschaft für einen fehlgeschlagenen Kauf (HT-E6).

## Wie lange eine Meldung sichtbar bleibt, bevor sie ausgeblendet wird.
const DISPLAY_SECONDS: float = 2.5

# Ebene über dem DebugOverlay (128), damit die Meldung nie verdeckt wird.
const _LAYER: int = 200

var _label: Label
var _timer: Timer


func _ready() -> void:
	layer = _LAYER

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_label = Label.new()
	_label.anchor_left = 0.5
	_label.anchor_right = 0.5
	_label.anchor_top = 1.0
	_label.anchor_bottom = 1.0
	_label.offset_top = -110.0
	_label.offset_bottom = -80.0
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	_label.add_theme_constant_override("outline_size", 6)
	_label.visible = false
	root.add_child(_label)

	_timer = Timer.new()
	_timer.one_shot = true
	_timer.wait_time = DISPLAY_SECONDS
	add_child(_timer)
	_timer.timeout.connect(_on_timeout)


## Zeigt `text` für `DISPLAY_SECONDS` Sekunden an. Eine neue Meldung ersetzt die
## vorherige sofort und startet die Anzeigedauer neu.
func show_message(text: String) -> void:
	_label.text = text
	_label.visible = true
	_timer.start()


func _on_timeout() -> void:
	_label.visible = false
