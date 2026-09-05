extends CanvasLayer
class_name PauseMenuUI
## Pause-Menü als Vollbild-Overlay (Escape).
##
## Escape hält das Spiel an (`get_tree().paused`) und zeigt eine abgedunkelte
## Fläche mit den Aktionen:
##   - **Einstellungen** – eine eigene Ansicht (HT-177) mit dem, was dem Spieler
##     gehört und nicht dem Staat (HT-153): fünf Lautstärke-Regler – Gesamt,
##     Musik, Effekte, Oberfläche und Umgebung (HT-207) – sowie die Schalter
##     „Direkt bauen" (HT-152), „Reduzierte Bewegung", „Vibration" (HT-180) und
##     „Gebäude-Geräusche" (HT-208). Dieselben Einstellungen sind zum Teil auch in der
##     Platzier-Leiste bedienbar; die Quelle der Wahrheit ist in jedem Fall das
##     `Settings`-Autoload – das Pause-Menü kennt weder Mischer noch Gerät.
##   - **Weiter** – schließt das Menü, das Spiel läuft weiter.
##   - **Jetzt speichern** – schreibt den Spielstand (`SaveManager`), das Menü
##     bleibt offen (kurze Rückmeldung als Toast).
##   - **Speichern & Beenden** – schreibt den Spielstand und schließt das Spiel.
##   - **Neues Spiel** – nach einer ausdrücklichen Bestätigung: löscht den
##     Spielstand und startet frisch (`SaveManager.new_game()`).
##   - **Staat neu gründen** (HT-124) – der Prestige-Weg: zeigt erst, wie viele
##     Verfassungspunkte der Staat einbringt, danach dieselbe zweistufige
##     Bestätigung wie oben, dann Reset samt Gutschrift und ein direkter
##     Einstieg in den Meta-Perk-Baum (`MetaPerkPanel`).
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
# True, solange eine Unteransicht (Einstellungen, Bestätigung) statt des
# Hauptmenüs im Blatt steht. Escape ist dann der Rückweg dorthin und nicht
# „Weiter" – ein Druck soll nie zwei Schritte auf einmal machen.
var _in_subview: bool = false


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
		# In einer Unteransicht ist Escape der Rückweg zum Hauptmenü, nicht "Weiter".
		if _in_subview:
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
	_set_music_context(AudioDirector.CONTEXT_MENU)


## Schließt das Menü und lässt das Spiel weiterlaufen.
func resume() -> void:
	visible = false
	get_tree().paused = false
	_set_music_context(AudioDirector.CONTEXT_GAME)


## Sagt der Musik, dass jetzt Menü ist (oder wieder Spiel) – HT-225.
##
## Das Pause-Menü hält das Spiel an; die Musik läuft weiter, rückt aber hinter
## Glas. Genau das ist die „eigene, ruhigere Stufe" für Menüs: nicht Stille, denn
## eine Pause soll kein Abbruch sein.
func _set_music_context(context: StringName) -> void:
	var audio := get_node_or_null(^"/root/AudioManager") as AudioDirector
	if audio != null:
		audio.set_music_context(context)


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
	_in_subview = false
	_clear_content()
	_add_header("Pause")

	var resume_button := UiBuild.primary_button("Weiter")
	resume_button.pressed.connect(resume)
	_content_box.add_child(resume_button)

	var settings_button := UiBuild.secondary_button("Einstellungen")
	settings_button.pressed.connect(_show_settings)
	_content_box.add_child(settings_button)

	var save_button := UiBuild.secondary_button("Jetzt speichern")
	save_button.pressed.connect(_on_save_now)
	_content_box.add_child(save_button)

	var quit_button := UiBuild.secondary_button("Speichern & Beenden")
	quit_button.pressed.connect(_on_save_and_quit)
	_content_box.add_child(quit_button)

	_content_box.add_child(UiBuild.divider())

	# Nur der Einstieg – gefragt wird erst im nächsten Schritt, also hier die
	# zurückhaltende Form mit rotem Text.
	# Neugründung (HT-124) vor "Neues Spiel": sie ist der Weg, den der Spieler
	# nehmen soll – ein Reset mit Gegenwert. Das rohe "Neues Spiel" bleibt
	# darunter für alle, die wirklich nur löschen wollen.
	_add_founding_entry()

	var new_game_button := UiBuild.danger_text_button("Neues Spiel")
	new_game_button.pressed.connect(_show_new_game_confirm)
	_content_box.add_child(new_game_button)


# --- Einstellungen (HT-153 / HT-177 / HT-180) --------------------------------
# Bis HT-177 hingen die zwei Schalter direkt unter den Hauptaktionen. Mit vier
# Lautstärke-Reglern dazu wäre das Hauptmenü eine Liste aus zehn Zeilen gewesen,
# in der die eine wichtige Aktion („Weiter") untergeht – deshalb jetzt eine
# eigene Ansicht, aufgebaut wie die Bestätigungen: Kopf, Inhalt, Rückweg.
#
# Das Menü kennt weder `AudioServer` noch `Input.vibrate_handheld`. Es schreibt
# ausschließlich nach `Settings`; wer darauf hört (`AudioDirector`, `Haptics`,
# `BuildController`), ist seine Sache. Genau deshalb wirkt ein Regler auch dann,
# wenn dieselbe Einstellung woanders bedient wird.

## Ansicht „Ton & Bedienung": erst hören, dann sehen, dann fühlen.
func _show_settings() -> void:
	_in_subview = true
	_clear_content()
	_add_header("Einstellungen")

	var settings := _settings()
	if settings == null:
		# Ohne `Settings`-Autoload (Unit-Test ohne Autoloads) gibt es nichts zu
		# stellen – dann bleibt nur der Rückweg stehen.
		_content_box.add_child(UiBuild.wrapped_label(
			"Einstellungen sind gerade nicht verfügbar.", 320
		))
		_add_settings_back_button()
		return

	_content_box.add_child(UiBuild.label("Ton", &"AccentLabel"))
	_add_slider(settings, SettingsStore.KEY_VOLUME_MASTER, "Gesamt")
	_add_slider(settings, SettingsStore.KEY_VOLUME_MUSIC, "Musik")
	_add_slider(settings, SettingsStore.KEY_VOLUME_SFX, "Effekte")
	_add_slider(settings, SettingsStore.KEY_VOLUME_UI, "Oberfläche")
	_add_slider(settings, SettingsStore.KEY_VOLUME_AMBIENCE, "Umgebung")

	_content_box.add_child(UiBuild.divider())
	_content_box.add_child(UiBuild.label("Bedienung", &"AccentLabel"))
	_add_switch(settings, SettingsStore.KEY_QUICK_BUILD, "Direkt bauen",
		"Ein Tipp auf ein freies Feld baut sofort – ohne Bestätigen.")
	_add_switch(settings, SettingsStore.KEY_REDUCE_MOTION, "Reduzierte Bewegung",
		"Übergänge und Effekte werden übersprungen statt animiert.")
	_add_switch(settings, SettingsStore.KEY_HAPTICS, "Vibration",
		"Kurze Rückmeldung im Gerät. Auf Geräten ohne Vibration folgenlos.")
	_add_switch(settings, SettingsStore.KEY_WORLD_SOUNDS, "Gebäude-Geräusche",
		"Gebäude in der Nähe der Kamera klingen. Auf schwachen Geräten zuerst abschalten.")

	_add_settings_back_button()


func _add_settings_back_button() -> void:
	_content_box.add_child(UiBuild.divider())
	var back_button := UiBuild.secondary_button("Zurück")
	back_button.pressed.connect(_show_main_menu)
	_content_box.add_child(back_button)


## Ein Lautstärke-Regler. Der Wert geht ungefiltert nach `Settings` – gehört
## wird die Änderung sofort, weil der `AudioDirector` am selben Signal hängt.
func _add_slider(settings: SettingsStore, key: StringName, caption: String) -> void:
	var current: float = float(settings.get_value(key, SettingsStore.defaults().get(String(key), 1.0)))
	_content_box.add_child(UiBuild.slider_row(
		caption, current,
		func(value: float) -> void: settings.set_value(key, value)
	))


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
	_in_subview = true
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


# --- Neugründung / Prestige (HT-124, Epic HT-E31) ---------------------------
# Der zweite Weg aus einem Staat heraus: statt ihn nur zu löschen, gibt man ihn
# ab und bekommt Verfassungspunkte dafür (HT-121/HT-122). Der Ablauf ist
# absichtlich derselbe wie bei "Neues Spiel" – Einstieg, Bestätigung, Aktion –,
# nur dass die Bestätigung zeigt, was der Staat einbringt.

## Hängt den Einstieg in die Neugründung unter die Hauptaktionen: der aktuelle
## Punktestand plus der Gewinn, den eine Neugründung jetzt brächte. Ohne
## `MetaManager` (Unit-Test ohne Autoloads) entfällt der Block.
func _add_founding_entry() -> void:
	var meta := _meta()
	if meta == null:
		return

	_content_box.add_child(UiBuild.divider())

	var status := UiBuild.stat_row(
		&"state_level", "Verfassungspunkte", str(meta.get_points()), UiTokens.COLOR_ACCENT
	)
	_content_box.add_child(status)

	var found_button := UiBuild.secondary_button("Staat neu gründen")
	found_button.pressed.connect(_show_founding_confirm)
	_content_box.add_child(found_button)

	var perks_button := UiBuild.secondary_button("Verfassung & Perks")
	perks_button.pressed.connect(_open_perks)
	_content_box.add_child(perks_button)


## Bestätigungsschritt der Neugründung: was sie einbringt, was sie kostet. Wie
## bei "Neues Spiel" ist das der zweite Schritt – gefragt wird erst hier.
func _show_founding_confirm() -> void:
	_in_subview = true
	_clear_content()
	_add_header("Staat neu gründen")

	var meta := _meta()
	var gain: int = meta.preview_gain() if meta != null else 0

	_content_box.add_child(UiBuild.stat_row(
		&"state_level", "Du erhältst", "%d Punkte" % gain,
		UiTokens.COLOR_ACCENT if gain > 0 else UiTokens.COLOR_TEXT_MUTED
	))
	_content_box.add_child(UiBuild.stat_row(
		&"state_level", "Danach insgesamt",
		str((meta.get_points() if meta != null else 0) + gain)
	))

	_content_box.add_child(UiBuild.wrapped_label(
		"Dein Staat wird dabei aufgegeben: Gebäude, Geld, Wissen und Skills fangen "
		+ "von vorne an. Verfassungspunkte, Perks, Erfolge und Bestwerte bleiben.",
		320
	))

	# Ein Staat, der noch nichts einbringt, ist eine reine Löschung – dann sagt
	# das Panel das auch, statt einen Gewinn vorzugaukeln.
	if gain <= 0:
		_content_box.add_child(UiBuild.wrapped_label(
			"Dieser Staat ist noch zu klein für einen Verfassungspunkt. "
			+ "Bau ihn weiter aus, bevor du ihn abgibst.",
			320
		))

	var cancel_button := UiBuild.secondary_button("Abbrechen")
	cancel_button.pressed.connect(_show_main_menu)
	_content_box.add_child(cancel_button)

	var confirm_button := UiBuild.danger_button("Staat abgeben & neu gründen")
	confirm_button.pressed.connect(_on_founding_confirmed)
	_content_box.add_child(confirm_button)


## Führt die Neugründung aus und meldet den Gewinn. Danach bleibt das Menü offen
## mit dem Einstieg in den Perk-Baum – dort will der Spieler als Nächstes hin.
func _on_founding_confirmed() -> void:
	var meta := _meta()
	if meta == null:
		return
	var gain: int = meta.found_new_state()
	_show_founding_done(gain)
	_notify("Staat neu gegründet: +%d Verfassungspunkte" % gain)


## Abschluss-Blatt: was es gab und der direkte Weg in den Perk-Baum.
func _show_founding_done(gain: int) -> void:
	_in_subview = false
	_clear_content()
	_add_header("Neu gegründet")

	var meta := _meta()
	_content_box.add_child(UiBuild.stat_row(
		&"state_level", "Erhalten", "%d Punkte" % gain, UiTokens.COLOR_ACCENT
	))
	_content_box.add_child(UiBuild.stat_row(
		&"state_level", "Verfügbar", str(meta.get_points() if meta != null else 0)
	))

	var perks_button := UiBuild.primary_button("Perks freischalten")
	perks_button.pressed.connect(_open_perks)
	_content_box.add_child(perks_button)

	var resume_button := UiBuild.secondary_button("Weiter")
	resume_button.pressed.connect(resume)
	_content_box.add_child(resume_button)


## Öffnet den Meta-Perk-Baum (eigenes Autoload, HT-123) über dem Pause-Menü.
func _open_perks() -> void:
	var panel := get_node_or_null("/root/MetaPerkPanel") as MetaPerkPanelUI
	if panel != null:
		panel.open()


func _meta() -> MetaLedger:
	return get_node_or_null("/root/MetaManager") as MetaLedger
