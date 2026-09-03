extends CanvasLayer
class_name PauseMenuUI
## Pause-Menü als Vollbild-Overlay (Escape).
##
## Escape hält das Spiel an (`get_tree().paused`) und zeigt eine abgedunkelte
## Fläche mit zwei Aktionen:
##   - **Weiter** – schließt das Menü, das Spiel läuft weiter.
##   - **Speichern & Beenden** – schreibt den Spielstand (`SaveManager`) und
##     schließt das Spiel.
## Ein weiterer Escape-Druck wirkt wie **Weiter**.
##
## Der Skill-Tree (F4) fängt Escape selbst ab, solange er offen ist; das
## Pause-Menü öffnet in dem Fall nicht, sondern lässt den Skill-Tree zuerst
## schließen.
##
## Aufbau wie beim Skill-Tree: code-gebaut aus `UiBuild`/`UiTokens`, damit der
## Style-Guide (dunkel, aufgeräumt, Touch-Größen, keine Emojis) automatisch gilt.

## CanvasLayer-Ebene: über den Spiel-Panels und dem Skill-Tree (50), unter den
## Toasts (100) und dem DebugOverlay (128).
const LAYER: int = 80

var _content_box: VBoxContainer


func _ready() -> void:
	layer = LAYER
	visible = false
	# Weiterlaufen, während der Rest des Baums pausiert ist – sonst reagieren
	# weder Escape noch die Buttons im pausierten Zustand.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return

	if visible:
		resume()
		get_viewport().set_input_as_handled()
		return

	# Ein offener Skill-Tree hat auf Escape Vorrang – nicht das Pause-Menü
	# darüberlegen, sondern ihn zuerst schließen lassen.
	if _skill_tree_open():
		return

	open()
	get_viewport().set_input_as_handled()


## Öffnet das Menü und hält das Spiel an.
func open() -> void:
	visible = true
	get_tree().paused = true


## Schließt das Menü und lässt das Spiel weiterlaufen.
func resume() -> void:
	visible = false
	get_tree().paused = false


func _on_save_and_quit() -> void:
	var save := get_node_or_null("/root/SaveManager") as SaveLedger
	if save != null:
		save.save_game()
	get_tree().quit()


func _skill_tree_open() -> bool:
	var tree := get_node_or_null("/root/SkillTree") as SkillTreeUI
	return tree != null and tree.visible


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var backdrop := Panel.new()
	backdrop.theme_type_variation = &"OverlayBackdrop"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Klicks neben dem Fenster schlucken, aber nichts damit tun – im Pause-Menü
	# soll eine bewusste Wahl getroffen werden.
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var sheet := UiBuild.panel(&"SheetPanel")
	sheet.custom_minimum_size = Vector2(360, 0)
	center.add_child(sheet)

	_content_box = UiBuild.vbox(UiTokens.SPACE_LG)
	sheet.add_child(_content_box)

	var header := UiBuild.hbox(UiTokens.SPACE_MD)
	header.add_child(UiBuild.icon(&"menu", 24, UiTokens.COLOR_TEXT_MUTED))
	header.add_child(UiBuild.label("Pause", &"TitleLabel"))
	_content_box.add_child(header)

	_content_box.add_child(UiBuild.divider())

	var resume_button := UiBuild.primary_button("Weiter")
	resume_button.pressed.connect(resume)
	_content_box.add_child(resume_button)

	var quit_button := UiBuild.secondary_button("Speichern & Beenden")
	quit_button.pressed.connect(_on_save_and_quit)
	_content_box.add_child(quit_button)
