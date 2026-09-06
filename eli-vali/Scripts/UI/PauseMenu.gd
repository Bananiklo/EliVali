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

	# Ohne laufende Welt gibt es nichts zu pausieren (HT-172): im
	# Startbildschirm gehört Escape dem Startbildschirm.
	if not _in_game():
		return

	open()
	get_viewport().set_input_as_handled()


## Läuft gerade eine Welt? Der `SaveManager` weiß es, weil sich der
## `BuildController` bei ihm an- und abmeldet.
func _in_game() -> bool:
	var save := _save_manager()
	return save != null and save.has_world()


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


## Zurück in den Startbildschirm (HT-172). Vorher wird gespeichert – der Weg
## zurück ins Menü darf keinen Fortschritt kosten, und von dort führt
## „Weiterspielen" wieder genau hierher.
func _on_main_menu() -> void:
	_save_game()
	resume()
	get_tree().change_scene_to_file(MainMenuScreen.MAIN_MENU_SCENE)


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

	var menu_button := UiBuild.secondary_button("Hauptmenü")
	menu_button.pressed.connect(_on_main_menu)
	_content_box.add_child(menu_button)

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


# --- Einstellungen (HT-153) -------------------------------------------------
# Bewusst hier und nicht in einem eigenen Screen: es sind zwei Schalter. Kommen
# später Lautstärke (HT-176) und Haptik (HT-179) dazu, zieht der Block in ein
# eigenes Blatt um – die Quelle der Wahrheit (`Settings`) bleibt dieselbe.

## Hängt die Einstellungs-Schalter unter die Hauptaktionen. Gebaut werden sie von
## `SettingsSwitches` – dieselbe Reihe steht im Startbildschirm (HT-172).
func _add_settings_switches() -> void:
	var settings := _settings()
	if settings == null:
		return

	_content_box.add_child(UiBuild.divider())
	_content_box.add_child(SettingsSwitches.build(settings))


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
	_confirming_new_game = true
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
	_confirming_new_game = false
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
