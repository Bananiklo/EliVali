extends Node
class_name MainMenuScreen
## Startbildschirm (HT-172, Epic HT-E43).
##
## Bis hierher startete das Spiel in der Weltszene: Bild an, Rathaus da. Ein
## Spiel ohne Startbildschirm hat aber keinen ersten Eindruck, sondern einen
## Ladevorgang – und es hat keine Stelle, an der „Weiterspielen" und „Neues
## Spiel" sauber auseinandergehen (der Reset steckte im Pause-Menü, zwischen
## „Jetzt speichern" und „Beenden").
##
## Der Bildschirm ist darum die neue `run/main_scene`. Er hält:
##  - den **Hintergrund**: die Spielwelt als `MenuBackdrop` mit langsamer
##    Drehung – dieselbe Plattform, kein Standbild, aber ohne Spiel-Logik,
##  - die **Auswahl**: Weiterspielen, Neues Spiel, Bestenliste, Einstellungen,
##    Beenden, unten links und in Daumenreichweite,
##  - die **Zustandszeile** am Weiterspielen: Staatslevel, Bevölkerung und wie
##    lange das letzte Mal her ist. Sie kommt aus der Spielstand-Datei, ohne sie
##    zu laden (`SaveLedger.read_payload()`).
##
## Der Bildschirm spielt selbst nichts: er stellt den Zustand für ein neues Spiel
## her (`SaveLedger.prepare_new_game()`) und wechselt dann in die Weltszene. Was
## dort passiert, entscheidet wie bisher der `BuildController` – gibt es einen
## Spielstand, wird er geladen, sonst beginnt ein frischer Staat.

## Die Weltszene, in die beide Wege führen.
const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

## Der Startbildschirm selbst – der Weg zurück aus dem Pause-Menü.
const MAIN_MENU_SCENE: String = "res://Scenes/UI/MainMenu.tscn"

## Breite der Menü-Spalte. Schmal genug, dass der Staat dahinter sichtbar
## bleibt, breit genug für die Zustandszeile.
const COLUMN_WIDTH: int = 340

## Breite der Erklärzeilen (bestimmt den Zeilenumbruch).
const TEXT_WIDTH: int = 300

@onready var _leaderboard: LeaderboardPanel = $LeaderboardPanel

var _content: VBoxContainer

# Der Spielstand, wie er auf der Platte liegt – einmal beim Öffnen gelesen.
var _payload: Dictionary = {}


func _ready() -> void:
	# Wer aus einem pausierten Spiel hierher zurückkommt, soll kein angehaltenes
	# Menü vorfinden.
	get_tree().paused = false

	_payload = _save_ledger().read_payload() if _save_ledger() != null else {}
	_build_ui()
	_show_root()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	# Escape ist hier der Rückweg aus einer Unteransicht – nie das Beenden.
	if _leaderboard.visible:
		_leaderboard.close()
	else:
		_show_root()
	get_viewport().set_input_as_handled()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Ui"
	add_child(layer)

	var root := UiBuild.overlay_root()
	layer.add_child(root)

	var margin := UiBuild.screen_margin(UiTokens.SPACE_XL)
	root.add_child(margin)

	# Unten links: auf dem Handy die Ecke, die der Daumen ohne Umgreifen
	# erreicht. Der Staat dahinter bleibt rechts frei.
	var column := UiBuild.vbox(UiTokens.SPACE_MD)
	column.alignment = BoxContainer.ALIGNMENT_END
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	margin.add_child(column)

	column.add_child(_build_title())
	column.add_child(UiBuild.spacer(true))

	var panel := UiBuild.panel(&"SheetPanel")
	panel.name = "MenuPanel"
	panel.custom_minimum_size = Vector2(COLUMN_WIDTH, 0)
	column.add_child(panel)

	_content = UiBuild.vbox(UiTokens.SPACE_SM)
	panel.add_child(_content)


## Der Titel steht über dem hellen Himmel und braucht darum wie jede Kennzahl im
## HUD seine eigene Glasfläche – heller Text auf hellem Hintergrund wäre sonst
## nur bei jeder zweiten Drehung des Staates lesbar.
func _build_title() -> PanelContainer:
	var panel := UiBuild.panel(&"GlassPanel")
	panel.name = "TitlePanel"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN

	var box := UiBuild.vbox(UiTokens.SPACE_XS)
	panel.add_child(box)

	var title := UiBuild.label("Eli-Vali", &"TitleLabel")
	title.add_theme_font_size_override("font_size", UiTokens.FONT_XL)
	box.add_child(title)
	box.add_child(UiBuild.label("Bauen, verstehen, optimieren", &"MutedLabel"))
	return panel


func _clear_content() -> void:
	for child in _content.get_children():
		_content.remove_child(child)
		child.queue_free()


# --- Hauptansicht -----------------------------------------------------------

## Die Auswahl. „Weiterspielen" steht oben, ist groß und hat den Fokus – wer die
## App öffnet, will fast immer genau das.
func _show_root() -> void:
	_clear_content()

	if not _payload.is_empty():
		_content.add_child(_build_continue())
		_content.add_child(UiBuild.divider())

	var new_game := _menu_button("Neues Spiel", _payload.is_empty())
	new_game.pressed.connect(_on_new_game_pressed)
	_content.add_child(new_game)

	var leaderboard := _menu_button("Bestenliste")
	leaderboard.pressed.connect(_leaderboard.open)
	_content.add_child(leaderboard)

	var settings := _menu_button("Einstellungen")
	settings.pressed.connect(_show_settings)
	_content.add_child(settings)

	var quit := _menu_button("Beenden")
	quit.pressed.connect(_on_quit_pressed)
	_content.add_child(quit)


## Der große Einstieg samt Zustandszeile: Staatslevel, Bevölkerung und wie lange
## das letzte Spiel her ist.
func _build_continue() -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_XS)

	var button := _menu_button("Weiterspielen", true)
	button.pressed.connect(_on_continue_pressed)
	# Die Bau-Buttons des Kits nehmen bewusst keinen Fokus (auf Touch gibt es
	# keinen); hier ist er die Vorauswahl für Tastatur und Gamepad – Enter startet
	# damit sofort das laufende Spiel.
	button.focus_mode = Control.FOCUS_ALL
	box.add_child(button)
	button.call_deferred("grab_focus")

	var line := UiBuild.label(
		summary_text(SaveLedger.save_summary(_payload), Time.get_unix_time_from_system()),
		&"MutedLabel"
	)
	line.name = "SummaryLabel"
	box.add_child(line)
	return box


## Die Zustandszeile als Text. Statisch und seiteneffektfrei, damit sich die
## Formulierung ohne Spielstand-Datei prüfen lässt: „Staatslevel 3 · 128
## Einwohner · vor 2 h". Ohne brauchbaren Zeitstempel (Spielstände vor HT-92)
## fällt der letzte Teil weg, statt „vor 0 s" zu behaupten.
static func summary_text(summary: Dictionary, now_unix: float) -> String:
	var parts: PackedStringArray = PackedStringArray()
	parts.append("Staatslevel %d" % int(summary.get("state_level", 1)))
	parts.append("%d Einwohner" % int(summary.get("population", 0)))

	var saved_at: float = float(summary.get("saved_at_unix", 0.0))
	var elapsed: float = now_unix - saved_at
	if saved_at > 0.0 and elapsed >= 0.0:
		parts.append("vor %s" % UiFormat.duration(elapsed))

	return " · ".join(parts)


# --- Einstellungen ----------------------------------------------------------

func _show_settings() -> void:
	_clear_content()
	_content.add_child(UiBuild.label("Einstellungen", &"TitleLabel"))
	_content.add_child(UiBuild.divider())
	_content.add_child(SettingsSwitches.build(
		get_node_or_null("/root/Settings") as SettingsStore
	))
	_content.add_child(UiBuild.divider())

	var back := _menu_button("Zurück", true)
	back.pressed.connect(_show_root)
	_content.add_child(back)


# --- Neues Spiel ------------------------------------------------------------

## Ohne Spielstand geht es sofort los; gibt es einen, wird gefragt – ein
## versehentlicher Tipp darf keinen Staat kosten.
func _on_new_game_pressed() -> void:
	if _payload.is_empty():
		_start_new_game()
		return
	_show_new_game_confirm()


func _show_new_game_confirm() -> void:
	_clear_content()
	_content.add_child(UiBuild.label("Neues Spiel", &"TitleLabel"))
	_content.add_child(UiBuild.divider())
	_content.add_child(UiBuild.wrapped_label(
		"Dein bisheriger Staat wird gelöscht. Verfassungspunkte und Erfolge "
		+ "bleiben – der Staat selbst fängt bei null an.",
		TEXT_WIDTH
	))

	var cancel := _menu_button("Abbrechen", true)
	cancel.pressed.connect(_show_root)
	_content.add_child(cancel)

	var confirm := UiBuild.danger_button("Löschen & neu starten")
	confirm.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	confirm.pressed.connect(_start_new_game)
	_content.add_child(confirm)


## Setzt den Zustand für einen frischen Staat zurück und wechselt in die Welt.
## Das Rathaus, die Startboni und die Kamerafahrt (HT-173) stellt die Weltszene
## selbst auf.
func _start_new_game() -> void:
	var save := _save_ledger()
	if save != null:
		save.prepare_new_game()

	var game_state := get_node_or_null("/root/GameManager") as GameState
	if game_state != null:
		game_state.pending_intro = true

	_enter_world()


func _on_continue_pressed() -> void:
	_enter_world()


func _enter_world() -> void:
	get_tree().change_scene_to_file(WORLD_SCENE)


func _on_quit_pressed() -> void:
	get_tree().quit()


# --- Bausteine --------------------------------------------------------------

## Ein Menü-Eintrag über die volle Breite der Spalte. `prominent` macht daraus
## die hervorgehobene Hauptaktion – es gibt höchstens eine je Ansicht.
func _menu_button(text: String, prominent: bool = false) -> Button:
	var button := UiBuild.primary_button(text) if prominent else UiBuild.secondary_button(text)
	button.name = "%sButton" % text.replace(" ", "")
	button.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return button


func _save_ledger() -> SaveLedger:
	return get_node_or_null("/root/SaveManager") as SaveLedger
