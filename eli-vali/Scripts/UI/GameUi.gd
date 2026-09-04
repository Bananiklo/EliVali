extends Node
class_name GameUi
## Zusammenbau und Verdrahtung der Spiel-UI (Epic HT-E18).
##
## Eine einzige Stelle, an der HUD (HT-62/63), Bau-Leiste (HT-64),
## Platzier-Leiste (HT-65), Gebäude-Panel (HT-66/67/68), Steuer-Panel (HT-69),
## Leaderboard-Panel (HT-88), der Offline-Bericht (HT-94) und das Erfolge-Panel
## (HT-146) zusammenkommen und
## mit dem `BuildController` verbunden werden. Die Panels
## kennen einander dadurch nicht – sie melden Wünsche, die `GameUi` verteilt sie.
##
## Der wichtigste Job ist die Belegung des unteren Bildschirmrands: dort liegen
## drei Zustände übereinander, und immer genau einer ist sichtbar.
##  - **Bau-Leiste** – Grundzustand.
##  - **Platzier-Leiste** – solange ein Gebäudetyp gewählt ist.
##  - **Gebäude-Panel** – solange ein gebautes Gebäude ausgewählt ist.
##
## Ohne diese Arbeitsteilung müsste jedes Panel die anderen kennen; so bleibt der
## Zustandswechsel an einer Stelle nachlesbar.

## Der `BuildController` in der Welt (Regeln fürs Bauen, Ausbauen, Abreißen).
@export var build_controller_path: NodePath

@onready var _hud: GameHud = $Hud
@onready var _build_menu: BuildMenu = $BuildMenu
@onready var _placement_bar: PlacementBar = $PlacementBar
@onready var _building_panel: BuildingPanel = $BuildingPanel
@onready var _tax_panel: TaxPanel = $TaxPanel
@onready var _context_menu: BuildContextMenu = $ContextMenu
@onready var _leaderboard_panel: LeaderboardPanel = $LeaderboardPanel
@onready var _offline_report: OfflineReportPanel = $OfflineReport
@onready var _achievement_panel: AchievementPanel = $AchievementPanel

var _controller: BuildController
var _skill_tree: SkillTreeUI


func _ready() -> void:
	_skill_tree = get_node_or_null("/root/SkillTree") as SkillTreeUI

	_hud.tax_pressed.connect(_tax_panel.toggle)
	_hud.skills_pressed.connect(_on_skills_pressed)
	_hud.leaderboard_pressed.connect(_leaderboard_panel.toggle)
	_hud.achievements_pressed.connect(_achievement_panel.toggle)

	_controller = get_node_or_null(build_controller_path) as BuildController
	if _controller == null:
		push_warning("GameUi: build_controller_path zeigt auf keinen BuildController – Bau-UI ohne Funktion.")
		return

	_controller.placement_changed.connect(_on_placement_changed)
	_controller.placement_status_changed.connect(_placement_bar.set_status)
	_controller.placement_impact_changed.connect(_placement_bar.set_impact)
	_controller.selection_changed.connect(_on_selection_changed)
	_controller.context_requested.connect(_on_context_requested)

	_placement_bar.confirmed.connect(_on_placement_confirmed)
	_placement_bar.cancelled.connect(_controller.cancel_placement)
	_placement_bar.quick_build_toggled.connect(_on_quick_build_toggled)

	_context_menu.upgrade_requested.connect(_on_context_upgrade)
	_context_menu.demolish_requested.connect(_on_context_demolish)

	_building_panel.set_refund_ratio(_controller.refund_ratio)
	_building_panel.upgrade_requested.connect(_on_upgrade_requested)
	_building_panel.demolish_requested.connect(_on_demolish_requested)
	_building_panel.close_requested.connect(_controller.deselect)

	# Der Controller stellt beim Start das Rathaus auf; je nach Knoten-Reihenfolge
	# war das HUD dabei schon fertig. Ein Nachziehen kostet nichts.
	_hud.refresh()

	# Entdeckte Gebäudetypen (HT-193) aus dem Spielstand: der `BuildController`
	# lädt ihn in seinem eigenen `_ready()`, das je nach Knoten-Reihenfolge nach
	# dem Aufbau der Bau-Leiste kommt. Aufgeschoben stimmen die Karten sicher.
	_build_menu.refresh_discovery.call_deferred()

	# Offline-Bericht (HT-94) erst am Ende des Frames: der `BuildController` lädt
	# den Spielstand in seinem eigenen `_ready()`, und je nach Knoten-Reihenfolge
	# ist das hier noch nicht passiert. Aufgeschoben steht der Bericht sicher.
	show_offline_report.call_deferred()


# --- Unterer Bildschirmrand -------------------------------------------------

func _on_placement_changed(data: BuildingData) -> void:
	if data != null:
		_building_panel.close()
		_build_menu.visible = false
		_placement_bar.show_for(data)
		# Der Schnellbau-Schalter zeigt beim Öffnen den Zustand, den der
		# Controller aus den Einstellungen hat – eine Quelle der Wahrheit.
		_placement_bar.set_quick_build(_controller.is_quick_build())
		return

	_placement_bar.close()
	_build_menu.clear_selection()
	_build_menu.visible = true


func _on_selection_changed(building: Building) -> void:
	if building != null:
		_build_menu.visible = false
		_building_panel.show_for(building)
		return

	_building_panel.close()
	_context_menu.close()
	# Nach dem Abwählen kommt die Bau-Leiste zurück – außer der Spieler ist
	# gerade dabei, ein neues Gebäude zu setzen.
	_build_menu.visible = _controller.get_placement_data() == null


# --- Kontextmenü am Finger (HT-83) ----------------------------------------
# Long-Press wählt das Gebäude (öffnet also über `_on_selection_changed` das
# Gebäude-Panel) und bittet dann hier um das Kontextmenü. Solange das Menü
# offen ist, tritt es an die Stelle des Panels; danach wird der passende
# Zustand des unteren Randes wiederhergestellt.

func _on_context_requested(building: Building, screen_position: Vector2) -> void:
	if building == null or building.data == null:
		return
	_building_panel.close()
	_build_menu.visible = false
	_context_menu.open_for(building.data, screen_position)


func _on_context_upgrade() -> void:
	_controller.upgrade_selected()
	_restore_after_context()


func _on_context_demolish() -> void:
	_controller.demolish_selected()
	_restore_after_context()


## Nach einer Kontextmenü-Aktion: Ist noch ein Gebäude ausgewählt (Ausbauen),
## kommt sein Panel zurück; sonst (Abriss hebt die Auswahl auf) die Bau-Leiste.
func _restore_after_context() -> void:
	var selected := _controller.get_selected_building()
	if selected != null:
		_building_panel.show_for(selected)
	else:
		_build_menu.visible = _controller.get_placement_data() == null


# --- Weitergereichte Wünsche ------------------------------------------------

func _on_placement_confirmed() -> void:
	_controller.confirm_placement()


## Der Schnellbau-Schalter (HT-152) wurde in der Platzier-Leiste umgelegt: der
## Controller übernimmt ihn sofort, die Einstellungen merken ihn dauerhaft
## (HT-153). Über `Settings.changed` erreicht die Änderung auch das Pause-Menü.
func _on_quick_build_toggled(enabled: bool) -> void:
	_controller.set_quick_build(enabled)
	var settings := get_node_or_null("/root/Settings") as SettingsStore
	if settings != null:
		settings.set_value(SettingsStore.KEY_QUICK_BUILD, enabled)


func _on_upgrade_requested() -> void:
	_controller.upgrade_selected()
	_building_panel.refresh()


func _on_demolish_requested() -> void:
	_controller.demolish_selected()


func _on_skills_pressed() -> void:
	if _skill_tree != null:
		_skill_tree.toggle()


# --- Offline-Bericht (HT-94) ------------------------------------------------

## Fragt den `SaveManager` nach dem Ertrag der letzten Abwesenheit und lässt das
## Modal selbst entscheiden, ob er einen Bericht wert ist. Ohne Spielstand oder
## nach kurzer Pause passiert nichts. Gibt zurück, ob der Bericht aufgegangen ist.
##
## Öffentlich, weil der Aufruf beim Start aufgeschoben ist und sich sonst nicht
## prüfen ließe (`OfflineProgressTest`).
func show_offline_report() -> bool:
	var save := get_node_or_null("/root/SaveManager") as SaveLedger
	if save == null:
		return false
	return _offline_report.maybe_show(save.get_last_offline_report())
