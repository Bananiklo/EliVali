extends CanvasLayer
class_name PauseMenuUI
## Pause-Menü als Vollbild-Overlay (Escape).
##
## Escape hält das Spiel an (`get_tree().paused`) und zeigt eine abgedunkelte
## Fläche mit den Aktionen:
##   - **Einstellungen** – die Schalter, die dem Spieler gehören und nicht dem
##     Staat (HT-153): aktuell „Direkt bauen" (HT-152) und „Reduzierte Bewegung".
##     Dieselbe Einstellung ist in der Platzier-Leiste bedienbar; die Quelle der
##     Wahrheit ist in beiden Fällen das `Settings`-Autoload.
##   - **Weiter** – schließt das Menü, das Spiel läuft weiter.
##   - **Jetzt speichern** – schreibt den Spielstand (`SaveManager`), das Menü
##     bleibt offen (kurze Rückmeldung als Toast).
##   - **Speichern & Beenden** – schreibt den Spielstand und schließt das Spiel.
##   - **Neues Spiel** – nach einer ausdrücklichen Bestätigung: löscht den
##     Spielstand und startet frisch (`SaveManager.new_game()`).
## Ein weiterer Escape-Druck wirkt wie **Weiter**; in der Bestätigung wirkt er
## wie **Abbrechen**.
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
# True, solange die "Neues Spiel"-Bestätigung angezeigt wird.
var _confirming_new_game: bool = false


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
		# In der Bestätigung ist Escape der Rückweg zum Hauptmenü, nicht "Weiter".
		if _confirming_new_game:
			_show_main_menu()
		else:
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
	_show_main_menu()
	visible = true
	get_tree().paused = true


## Schließt das Menü und lässt das Spiel weiterlaufen.
func resume() -> void:
	visible = false
	get_tree().paused = false


func _on_save_now() -> void:
	if _save_game():
		_notify("Spielstand gespeichert")


func _on_save_and_quit() -> void:
	_save_game()
	get_tree().quit()


func _on_new_game_confirmed() -> void:
	var save := _save_manager()
	if save != null:
		save.new_game()
	resume()
	_notify("Neues Spiel gestartet")


func _save_game() -> bool:
	var save := _save_manager()
	return save != null and save.save_game()


func _save_manager() -> SaveLedger:
	return get_node_or_null("/root/SaveManager") as SaveLedger


func _notify(message: String) -> void:
	var toast := get_node_or_null("/root/Toast")
	if toast != null and toast.has_method("show_message"):
		toast.show_message(message)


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

	_show_main_menu()


## Baut die Kopfzeile (Icon + Titel) samt Trennlinie in `_content_box`.
func _add_header(title: String) -> void:
	var header := UiBuild.hbox(UiTokens.SPACE_MD)
	header.add_child(UiBuild.icon(&"menu", 24, UiTokens.COLOR_TEXT_MUTED))
	header.add_child(UiBuild.label(title, &"TitleLabel"))
	_content_box.add_child(header)
	_content_box.add_child(UiBuild.divider())


func _clear_content() -> void:
	for child in _content_box.get_children():
		child.queue_free()
		_content_box.remove_child(child)


## Hauptansicht: Weiter / Jetzt speichern / Speichern & Beenden / Neues Spiel.
func _show_main_menu() -> void:
	_confirming_new_game = false
	_clear_content()
	_add_header("Pause")

	var resume_button := UiBuild.primary_button("Weiter")
	resume_button.pressed.connect(resume)
	_content_box.add_child(resume_button)

	_add_settings_switches()

	var save_button := UiBuild.secondary_button("Jetzt speichern")
	save_button.pressed.connect(_on_save_now)
	_content_box.add_child(save_button)

	var quit_button := UiBuild.secondary_button("Speichern & Beenden")
	quit_button.pressed.connect(_on_save_and_quit)
	_content_box.add_child(quit_button)

	_content_box.add_child(UiBuild.divider())

	# Nur der Einstieg – gefragt wird erst im nächsten Schritt, also hier die
	# zurückhaltende Form mit rotem Text.
	var new_game_button := UiBuild.danger_text_button("Neues Spiel")
	new_game_button.pressed.connect(_show_new_game_confirm)
	_content_box.add_child(new_game_button)


# --- Einstellungen (HT-153) -------------------------------------------------
# Bewusst hier und nicht in einem eigenen Screen: es sind zwei Schalter. Kommen
# später Lautstärke (HT-176) und Haptik (HT-179) dazu, zieht der Block in ein
# eigenes Blatt um – die Quelle der Wahrheit (`Settings`) bleibt dieselbe.

## Hängt für jede bekannte Einstellung einen Schalter unter die Hauptaktionen.
func _add_settings_switches() -> void:
	var settings := _settings()
	if settings == null:
		return

	_content_box.add_child(UiBuild.divider())
	_add_switch(settings, SettingsStore.KEY_QUICK_BUILD, "Direkt bauen",
		"Ein Tipp auf ein freies Feld baut sofort – ohne Bestätigen.")
	_add_switch(settings, SettingsStore.KEY_REDUCE_MOTION, "Reduzierte Bewegung",
		"Übergänge und Effekte werden übersprungen statt animiert.")


func _add_switch(settings: SettingsStore, key: StringName, caption: String, hint: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = caption
	toggle.tooltip_text = hint
	toggle.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.set_pressed_no_signal(settings.get_bool(key))
	toggle.toggled.connect(func(enabled: bool) -> void: settings.set_value(key, enabled))
	_content_box.add_child(toggle)


func _settings() -> SettingsStore:
	return get_node_or_null("/root/Settings") as SettingsStore


## Bestätigungsschritt für "Neues Spiel": zerstörende Aktion, deshalb bewusst als
## zweiter Schritt mit deutlichem Hinweis.
func _show_new_game_confirm() -> void:
	_confirming_new_game = true
	_clear_content()
	_add_header("Neues Spiel")

	_content_box.add_child(UiBuild.wrapped_label(
		"Der aktuelle Spielstand wird dabei gelöscht. Das lässt sich nicht rückgängig machen.",
		320
	))

	var cancel_button := UiBuild.secondary_button("Abbrechen")
	cancel_button.pressed.connect(_show_main_menu)
	_content_box.add_child(cancel_button)

	var confirm_button := UiBuild.danger_button("Spielstand löschen & neu starten")
	confirm_button.pressed.connect(_on_new_game_confirmed)
	_content_box.add_child(confirm_button)
