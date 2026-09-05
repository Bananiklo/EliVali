extends Node
class_name GameUi
## Zusammenbau und Verdrahtung der Spiel-UI (Epic HT-E18).
##
## Eine einzige Stelle, an der HUD (HT-62/63), Baukatalog (HT-E48),
## Großprojekt-Panel (HT-131),
## Platzier-Leiste (HT-65), Gebäude-Panel (HT-66/67/68), Steuer-Panel (HT-69),
## Leaderboard-Panel (HT-88), der Offline-Bericht (HT-94), das Erfolge-Panel
## (HT-146) und das Auftrags-Panel (HT-128) zusammenkommen und
## mit dem `BuildController` verbunden werden. Die Panels
## kennen einander dadurch nicht – sie melden Wünsche, die `GameUi` verteilt sie.
##
## Der wichtigste Job ist die Belegung des unteren Bildschirmrands: dort liegen
## zwei Zustände übereinander, und höchstens einer ist sichtbar.
##  - **Platzier-Leiste** – solange ein Gebäudetyp gewählt ist.
##  - **Gebäude-Panel** – solange ein gebautes Gebäude ausgewählt ist.
##
## Im Grundzustand bleibt der untere Rand leer: die Auswahl eines Gebäudetyps
## kommt seit HT-197 aus der Baukatalog-Schublade am rechten Rand (HT-E48), die
## die waagerechte Bau-Leiste (HT-64) abgelöst hat.
##
## Ohne diese Arbeitsteilung müsste jedes Panel die anderen kennen; so bleibt der
## Zustandswechsel an einer Stelle nachlesbar.

## Der `BuildController` in der Welt (Regeln fürs Bauen, Ausbauen, Abreißen).
@export var build_controller_path: NodePath

## Fach der Text-Schicht, in dem der Grund für einen abgeprallten Bau-Versuch
## steht (HT-186). Ein eigenes Fach, damit ein neuer Hinweis den vorigen ablöst
## statt sich danebenzustellen – die Synergie-Zahlen daneben bleiben unberührt.
const REJECT_SLOT: StringName = &"placement_reject"

@onready var _hud: GameHud = $Hud
@onready var _build_catalog: BuildCatalogUI = $BuildCatalog
@onready var _placement_bar: PlacementBar = $PlacementBar
@onready var _building_panel: BuildingPanel = $BuildingPanel
@onready var _tax_panel: TaxPanel = $TaxPanel
@onready var _context_menu: BuildContextMenu = $ContextMenu
@onready var _leaderboard_panel: LeaderboardPanel = $LeaderboardPanel
@onready var _offline_report: OfflineReportPanel = $OfflineReport
@onready var _achievement_panel: AchievementPanel = $AchievementPanel
@onready var _wonder_panel: WonderPanel = $WonderPanel
@onready var _mission_panel: MissionPanel = $MissionPanel
@onready var _floating_text: FloatingTextLayer = $FloatingText

var _controller: BuildController
var _skill_tree: SkillTreeUI
var _land_stages: LandStageLedger


func _ready() -> void:
	_skill_tree = get_node_or_null("/root/SkillTree") as SkillTreeUI
	_land_stages = get_node_or_null("/root/LandStageManager") as LandStageLedger
	if _land_stages != null:
		_land_stages.stage_reached.connect(_on_land_stage_reached)

	# Klang der Panels (HT-224). Verdrahtet über `visibility_changed` und nicht
	# über die `toggle()`-Methoden, weil ein Panel auf mehreren Wegen zugeht
	# (Knopf, Escape, ein anderes Panel, das es verdrängt) – und alle sollen
	# gleich klingen. Hier und nicht in den Panels selbst, weil `GameUi` laut
	# eigenem Kopfkommentar die eine Stelle ist, an der die UI verdrahtet wird.
	_register_panel_sounds()

	_hud.tax_pressed.connect(_tax_panel.toggle)
	_hud.skills_pressed.connect(_on_skills_pressed)
	_hud.leaderboard_pressed.connect(_leaderboard_panel.toggle)
	_hud.achievements_pressed.connect(_achievement_panel.toggle)
	_hud.wonders_pressed.connect(_wonder_panel.toggle)
	_hud.missions_pressed.connect(_mission_panel.toggle)
	_hud.skip_construction_pressed.connect(_on_skip_construction_pressed)
	_hud.cheat_money_pressed.connect(_on_cheat_money_pressed)

	# Platz für die Schublade (HT-196): die Kopfzeile rückt nach links, damit die
	# Schublade sie nicht verdeckt. Die Kamera bleibt dabei bewusst fix – die
	# Spielfläche darf sich beim Ausklappen nicht unter dem Spieler wegdrehen.
	_build_catalog.inset_changed.connect(_on_catalog_inset_changed)

	_controller = get_node_or_null(build_controller_path) as BuildController
	if _controller == null:
		push_warning("GameUi: build_controller_path zeigt auf keinen BuildController – Bau-UI ohne Funktion.")
		return

	# Die Karten-Auswahl startet den Platzier-Modus (HT-197). Verdrahtet wird das
	# hier, damit der `BuildController` nicht weiß, aus welcher UI die Auswahl
	# kommt – `start_placement(null)` beendet den Modus wieder.
	_build_catalog.building_selected.connect(_controller.start_placement)

	# Ein Großprojekt (HT-131) geht denselben Weg wie jedes andere Gebäude: die
	# Auswahl startet den Platzier-Modus. Nur die Liste, aus der sie kommt, ist
	# eine andere – der `BuildController` merkt davon nichts.
	_wonder_panel.wonder_selected.connect(_controller.start_placement)

	_controller.placement_changed.connect(_on_placement_changed)
	_controller.placement_status_changed.connect(_placement_bar.set_status)
	_controller.placement_impact_changed.connect(_placement_bar.set_impact)
	_controller.selection_changed.connect(_on_selection_changed)
	_controller.context_requested.connect(_on_context_requested)
	_controller.synergy_applied.connect(_on_synergy_applied)
	_controller.placement_rejected.connect(_on_placement_rejected)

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
	# dem Aufbau des Katalogs kommt. Aufgeschoben stimmen die Karten sicher.
	_build_catalog.refresh_discovery.call_deferred()

	# Offline-Bericht (HT-94) erst am Ende des Frames: der `BuildController` lädt
	# den Spielstand in seinem eigenen `_ready()`, und je nach Knoten-Reihenfolge
	# ist das hier noch nicht passiert. Aufgeschoben steht der Bericht sicher.
	show_offline_report.call_deferred()


# --- Klang der Panels (HT-224) ----------------------------------------------

## Meldet jedes Panel bei der Klang-Zuordnung an.
##
## Bewusst nur die Panels, die auf- und zugehen: HUD, Platzier-Leiste und die
## Text-Schicht sind dauerhaft da und hätten nichts zu melden. Der Bau-Katalog
## steht zuerst, weil an ihm zusätzlich das Antippen einer Karte hängt.
func _register_panel_sounds() -> void:
	var cues := get_node_or_null("/root/AudioCues") as AudioCueBoard
	if cues == null:
		return
	for panel: Node in [
		_build_catalog,
		_building_panel,
		_tax_panel,
		_context_menu,
		_leaderboard_panel,
		_offline_report,
		_achievement_panel,
		_wonder_panel,
		_mission_panel,
	]:
		cues.register_panel(panel)


# --- Platz für die Schublade (HT-196) --------------------------------------

## Die Schublade belegt gerade `pixels` des rechten Randes. Nur die Kopfzeile
## weicht dem aus – die Kamera bleibt fix (siehe `_ready()`).
func _on_catalog_inset_changed(pixels: float) -> void:
	_hud.set_right_inset(pixels)


# --- Unterer Bildschirmrand -------------------------------------------------

func _on_placement_changed(data: BuildingData) -> void:
	if data != null:
		_building_panel.close()
		# Die Schublade klappt fürs Platzieren ein (HT-197): gebaut wird auf der
		# vollen Fläche, nicht neben einem offenen Katalog.
		_build_catalog.close()
		_placement_bar.show_for(data)
		# Der Schnellbau-Schalter zeigt beim Öffnen den Zustand, den der
		# Controller aus den Einstellungen hat – eine Quelle der Wahrheit.
		_placement_bar.set_quick_build(_controller.is_quick_build())
		return

	_placement_bar.close()
	_build_catalog.clear_selection()


func _on_selection_changed(building: Building) -> void:
	if building != null:
		_building_panel.show_for(building)
		return

	_building_panel.close()
	_context_menu.close()


# --- Synergie-Rückmeldung an der Zelle (HT-148) ----------------------------

## Der Controller meldet, **dass** die Nachbarschaft etwas beigetragen hat; die
## Formulierung steht hier. Höchstens zwei Zeilen: Zufriedenheit zuerst, weil
## sie im Puzzle die Ursache ist – das Einkommen ist ihre Folge.
##
## Beide Zeilen tragen ihre eigene Farbe: eine Fabrik neben einem Krankenhaus
## kann die Nachbarn unglücklich machen und trotzdem Geld bringen, und genau
## dieser Zielkonflikt ist die Aussage.
func _on_synergy_applied(world_position: Vector3, happiness: float, income: float) -> void:
	var lines: Array[Dictionary] = []

	if absf(happiness) >= BuildController.SYNERGY_EPSILON:
		lines.append({
			"text": "%s Zufriedenheit" % UiFormat.compact_signed(happiness),
			"color": _effect_color(happiness),
		})

	if absf(income) >= BuildController.SYNERGY_EPSILON:
		lines.append({
			"text": UiFormat.rate_per_minute(income),
			"color": _effect_color(income),
		})

	_floating_text.show_at_world(world_position, lines)


## Grün für einen Beitrag, der dem Staat hilft, Rot für einen, der ihm schadet.
func _effect_color(value: float) -> Color:
	return UiTokens.COLOR_POSITIVE if value >= 0.0 else UiTokens.COLOR_NEGATIVE


# --- Grund an der Zelle (HT-186) --------------------------------------------

## Der Bau-Versuch auf einer Zelle ist abgeprallt. Der `BuildController` sagt
## **warum** und **wie viel fehlt**, die Formulierung steht hier – dieselbe
## Arbeitsteilung wie bei der Synergie-Zahl darüber.
##
## Der Hinweis geht in ein eigenes Fach der Text-Schicht: von dieser Sorte steht
## immer nur einer im Bild, egal wie oft der Finger tippt.
func _on_placement_rejected(
	world_position: Vector3, status: StringName, detail: Dictionary
) -> void:
	var lines: Array[Dictionary] = []
	lines.append({
		"text": rejection_text(status, detail),
		# Dieselbe Farbe wie die Vorschau auf der Zelle (HT-151) und die
		# Platzier-Leiste (HT-65): drei Stellen, eine Aussage.
		"color": PlacementGhost.color_for_status(status),
	})
	_floating_text.show_at_world(world_position, lines, REJECT_SLOT)


## Der Grund in Worten. Statisch und seiteneffektfrei, damit die Formulierung
## ohne Szenenbaum prüfbar bleibt (gleiches Muster wie
## `PlacementBar.synergy_text`).
##
## Wo eine Zahl fehlt, bleibt der Satz allgemein statt falsch: `detail` trägt
## einen Schlüssel nur, wenn er zum Grund etwas beiträgt.
static func rejection_text(status: StringName, detail: Dictionary) -> String:
	match status:
		BuildController.PLACEMENT_OCCUPIED:
			# Der Name dessen, was im Weg steht, statt eines allgemeinen „belegt":
			# zusammen mit dem kurzen Aufleuchten des Gebäudes ist das die
			# vollständige Antwort auf „warum geht das nicht?".
			var blocker: String = String(detail.get("blocker", ""))
			if blocker.is_empty():
				return "Dieses Feld ist belegt"
			return "Belegt: %s" % blocker
		BuildController.PLACEMENT_LOCKED_LAND:
			# Kein „geht nicht", sondern der Weg dorthin (HT-114): das Feld ist
			# frei, es gehört nur noch nicht zum Staat.
			return "Hier endet der Staat – Rathaus ausbauen"
		BuildController.PLACEMENT_LOCKED:
			var unlock_text: String = String(detail.get("unlock_text", ""))
			if not unlock_text.is_empty():
				return "Noch gesperrt: %s" % unlock_text
			return "Erst ab Staatslevel %d" % int(detail.get("level", 0))
		BuildController.PLACEMENT_BUILT:
			var built: String = String(detail.get("building", ""))
			if built.is_empty():
				return "Gibt es nur einmal"
			return "%s steht schon" % built
		BuildController.PLACEMENT_NO_MONEY:
			return "Es fehlen %s Geld" % UiFormat.compact_number(
				float(detail.get("missing", 0.0))
			)
		BuildController.PLACEMENT_NO_CAPACITY:
			return "Es fehlen %d Staatskapazität" % int(detail.get("missing", 0))
		BuildController.PLACEMENT_NO_BUILDER:
			return "Alle %d Bauarbeiter sind beschäftigt" % int(detail.get("builders", 0))
		_:
			return "Freies Feld antippen"


# --- Kontextmenü am Finger (HT-83) ----------------------------------------
# Long-Press wählt das Gebäude (öffnet also über `_on_selection_changed` das
# Gebäude-Panel) und bittet dann hier um das Kontextmenü. Solange das Menü
# offen ist, tritt es an die Stelle des Panels; danach wird der passende
# Zustand des unteren Randes wiederhergestellt.

func _on_context_requested(building: Building, screen_position: Vector2) -> void:
	if building == null or building.data == null:
		return
	_building_panel.close()
	_context_menu.open_for(building.data, screen_position)


func _on_context_upgrade() -> void:
	_controller.upgrade_selected()
	_restore_after_context()


func _on_context_demolish() -> void:
	_controller.demolish_selected()
	_restore_after_context()


## Nach einer Kontextmenü-Aktion: Ist noch ein Gebäude ausgewählt (Ausbauen),
## kommt sein Panel zurück; sonst (Abriss hebt die Auswahl auf) bleibt der untere
## Rand leer – der Katalog steht seit HT-197 unabhängig davon am rechten Rand.
func _restore_after_context() -> void:
	var selected := _controller.get_selected_building()
	if selected != null:
		_building_panel.show_for(selected)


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


# --- Test-Werkzeug ----------------------------------------------------------

## Test-Knopf im HUD: schließt jeden laufenden Bau sofort ab.
##
## Kein Spielinhalt, sondern ein Werkzeug – eine Bauzeit ließe sich sonst nur
## durch Warten prüfen. Die Arbeit macht `ConstructionLedger.finish_all()`, das
## es für die Selbsttests ohnehin schon gibt; die Fertigstellung läuft dabei über
## denselben Weg wie im Spiel (`construction_finished` je Gebäude), es bleibt
## also nichts aus: die Fach-Manager rechnen neu, Großprojekte werden wirksam,
## der Klang spielt.
func _on_skip_construction_pressed() -> void:
	var construction := get_node_or_null("/root/ConstructionManager") as ConstructionLedger
	if construction == null:
		return

	var busy: int = construction.busy_builders()
	if busy <= 0:
		return

	construction.finish_all()

	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast != null:
		toast.show_notice(
			&"builder",
			"Bauzeit übersprungen",
			"%d %s sofort fertiggestellt" % [busy, "Bau" if busy == 1 else "Bauten"]
		)


## Test-Knopf im HUD: schreibt Testgeld gut.
##
## Kein Spielinhalt, sondern ein Werkzeug – sonst kostet jeder Versuch, etwas
## Teures auszuprobieren (eine hohe Rathaus-Stufe, ein Großprojekt), erst eine
## Viertelstunde Einnahmen-Tick. Der Weg führt über `EconomyLedger.earn()` und
## nicht über `GameManager.money`, damit auch das Testgeld dieselbe eine Stelle
## nimmt wie jede andere Einnahme.
func _on_cheat_money_pressed() -> void:
	var economy := get_node_or_null("/root/EconomyManager") as EconomyLedger
	if economy == null:
		return

	economy.earn(GameHud.CHEAT_MONEY)

	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast != null:
		toast.show_notice(
			&"money",
			"Testgeld gutgeschrieben",
			"+%s" % UiFormat.compact_number(GameHud.CHEAT_MONEY)
		)


# --- Bauland-Expansion (Epic HT-E29) ---------------------------------------

## Der Staat ist gewachsen: das Rathaus hat eine Stufe erreicht, die mehr Fläche
## bringt. Das ist ein Moment und keine Randnotiz – er bekommt darum denselben
## Vollbild-Akzent wie ein Level-Aufstieg (HT-149) und dazu eine Karte im
## Benachrichtigungs-Zentrum, die sagt, was jetzt anders ist.
##
## Die Fläche selbst hat der `LandStageManager` längst gesetzt; hier steht nur,
## was der Spieler davon zu sehen bekommt.
func _on_land_stage_reached(stage: LandStageData) -> void:
	if stage == null:
		return

	var celebration := get_node_or_null("/root/Celebration") as CelebrationLayer
	if celebration != null:
		celebration.celebrate(CelebrationLayer.KIND_STATE_LEVEL)

	var toast := get_node_or_null("/root/Toast") as ToastLayer
	if toast != null:
		toast.show_notice(
			&"state_capacity",
			"Neues Bauland",
			"%s · %d × %d Felder" % [stage.display_name, stage.area_size, stage.area_size]
		)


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
