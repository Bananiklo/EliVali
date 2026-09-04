extends CanvasLayer
class_name OfflineReportPanel
## „Während du weg warst"-Bericht (HT-94, Epic HT-E25).
##
## Erste Meldung nach dem Start, wenn das Spiel eine Weile zu war: die
## Abwesenheitsdauer plus je eine Zeile mit dem Zuwachs für Geld, Bevölkerung und
## Wissen. Gutgeschrieben hat den Ertrag schon der `SaveManager` (HT-93) – dieses
## Modal erklärt nur, wo die Zahlen herkommen. Ohne diese Erklärung wirkt der
## Sprung im HUD wie ein Fehler.
##
## Modal im selben Stil wie Steuer- und Leaderboard-Panel (HT-69/HT-88):
## abdunkelnde Fläche + zentrierte `SheetPanel`-Karte, code-gebaut aus `UiBuild`
## und `UiTokens`. Geschlossen wird über „Weiter", einen Tipp daneben oder
## Escape.
##
## Bei kurzer Abwesenheit bleibt der Start bewusst still (Schwelle
## `OfflineProgress.OFFLINE_REPORT_MIN_SECONDS`) – ein Neustart nach zehn
## Sekunden soll kein Modal aufmachen.

## CanvasLayer-Ebene: über HUD und Panels (10/11), unter Skill-Tree (50),
## Pause-Menü (80) und Toasts (100). Der Bericht ist eine Startmeldung, kein
## Werkzeug – er darf sich nicht über eine bewusst geöffnete Fläche legen.
const LAYER: int = 30

## Mindestbreite der Dialogfläche (gleiche Größe wie Steuer- und
## Leaderboard-Panel).
const MIN_WIDTH: int = 460

## Breite der Hinweiszeile am Fuß (bestimmt den Zeilenumbruch).
const HINT_WIDTH: int = 420

# Die drei Ertragszeilen: Schlüssel im Bericht -> Icon und Beschriftung. Reine
# Präsentation, deshalb hier und nicht im `OfflineProgress` (das bleibt UI-frei).
const _ROWS: Array[Dictionary] = [
	{"key": "money", "icon": &"money", "label": "Geld"},
	{"key": "population", "icon": &"population", "label": "Bevölkerung"},
	{"key": "knowledge", "icon": &"knowledge", "label": "Wissen"},
]

var _duration_label: Label

# Berichts-Schlüssel -> Wert-Label der Zeile.
var _value_labels: Dictionary = {}


func _ready() -> void:
	layer = LAYER
	visible = false
	_build_ui()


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

## Zeigt den Bericht nur, wenn er sich lohnt (`OfflineProgress.should_report()`):
## lange genug weg **und** überhaupt etwas dazugekommen. Gibt zurück, ob das
## Modal aufgegangen ist – der Aufrufer muss die Schwelle also nicht kennen.
func maybe_show(report: Dictionary) -> bool:
	if not OfflineProgress.should_report(
		float(report.get("seconds", 0.0)),
		float(report.get("money", 0.0)),
		int(report.get("population", 0)),
		float(report.get("knowledge", 0.0))
	):
		return false
	show_report(report)
	return true


## Füllt die Zeilen und öffnet das Modal – ohne Schwellenprüfung, damit sich der
## Bericht auch von Hand (Test, Debug) zeigen lässt.
func show_report(report: Dictionary) -> void:
	_duration_label.text = UiFormat.duration(float(report.get("seconds", 0.0)))

	for row in _ROWS:
		var label := _value_labels.get(row["key"]) as Label
		if label == null:
			continue
		label.text = UiFormat.compact_signed(float(report.get(row["key"], 0.0)))

	visible = true


## Schließt den Bericht. Er kommt in dieser Sitzung nicht wieder – der Ertrag ist
## längst gutgeschrieben.
func close() -> void:
	visible = false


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
	content.add_child(_build_rows())
	content.add_child(UiBuild.wrapped_label(
		"Dein Staat läuft auch ohne dich weiter – abgeschwächt und bis zu "
		+ "%s am Stück." % UiFormat.duration(OfflineProgress.OFFLINE_SECONDS_CAP),
		HINT_WIDTH
	))
	content.add_child(_build_footer())


## Kopfzeile: Titel plus die Abwesenheitsdauer als Wert rechts – die Dauer ist
## die eigentliche Überschrift des Berichts.
func _build_header() -> VBoxContainer:
	var box := UiBuild.vbox(UiTokens.SPACE_XS)

	var head := UiBuild.hbox(UiTokens.SPACE_MD)
	head.add_child(UiBuild.label("Während du weg warst", &"TitleLabel"))
	head.add_child(UiBuild.spacer())
	box.add_child(head)

	var away := UiBuild.hbox(UiTokens.SPACE_SM)
	away.add_child(UiBuild.label("Abwesend", &"MutedLabel"))
	away.add_child(UiBuild.spacer())
	_duration_label = UiBuild.label("", &"ValueLabel")
	away.add_child(_duration_label)
	box.add_child(away)

	return box


func _build_rows() -> VBoxContainer:
	var rows := UiBuild.vbox(UiTokens.SPACE_SM)
	for row in _ROWS:
		var line := UiBuild.stat_row(row["icon"], row["label"], "", UiTokens.COLOR_POSITIVE)
		line.name = "Row_%s" % row["key"]
		rows.add_child(line)
		_value_labels[row["key"]] = UiBuild.stat_row_value(line)
	return rows


## Die eine Aktion des Berichts, über die volle Breite – so sitzt sie auf dem
## Handy da, wo der Daumen sie erwartet.
func _build_footer() -> HBoxContainer:
	var foot := UiBuild.hbox(UiTokens.SPACE_MD)

	var button := UiBuild.primary_button("Weiter")
	button.name = "ContinueButton"
	button.custom_minimum_size = Vector2(0, UiTokens.TOUCH_MIN)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(close)
	foot.add_child(button)

	return foot


func _on_backdrop_input(event: InputEvent) -> void:
	if UiBuild.is_primary_press(event):
		close()
