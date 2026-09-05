extends SceneTree
## Selbsttest der Spiel-UI (Epic HT-E18 / HT-62 bis HT-71).
##
## Ausführen:
##   Godot --headless --script res://Tests/GameUiTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. reine Formatierung (`UiFormat`) und das generierte Theme – ohne Szenenbaum.
##  2. die echte `World.tscn` mit kompletter `GameUi`: HUD-Werte, Bau-Karten,
##     Platzier-Ablauf, Gebäude-Panel, Steuer-Panel, Skill-Tree und Toasts.
##
## Der zweite Teil braucht einen verarbeiteten Frame: in einem `SceneTree`-Skript
## laufen die `_ready`-Aufrufe erst nach `_initialize`. Deshalb wird die Welt in
## `_initialize` eingehängt und ab dem zweiten Frame geprüft.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"
const THEME_PATH: String = "res://Data/UI/MainTheme.tres"

# Neue Szenen dieser Epic – jede muss laden und instanziieren.
const UI_SCENES: Array[String] = [
	"res://Scenes/UI/GameUi.tscn",
	"res://Scenes/UI/Hud.tscn",
	"res://Scenes/UI/RateStrip.tscn",
	"res://Scenes/UI/BuildCatalog.tscn",
	"res://Scenes/UI/BuildCard.tscn",
	"res://Scenes/UI/PlacementBar.tscn",
	"res://Scenes/UI/BuildingPanel.tscn",
	"res://Scenes/UI/ContextMenu.tscn",
	"res://Scenes/UI/TaxPanel.tscn",
	"res://Scenes/UI/SkillTree.tscn",
	"res://Scenes/UI/SkillCard.tscn",
	"res://Scenes/UI/Leaderboard.tscn",
	"res://Scenes/UI/OfflineReport.tscn",
	"res://Scenes/UI/AchievementPanel.tscn",
	"res://Scenes/UI/MissionPanel.tscn",
	"res://Scenes/UI/MetaPerkPanel.tscn",
]

# Eine freie Zelle im Start-Bauland (HT-112), weit weg vom Rathaus (mittig 2×2).
const FREE_CELL: Vector2i = Vector2i(4, 4)
const SECOND_FREE_CELL: Vector2i = Vector2i(5, 4)
const TOWN_HALL_CELL: Vector2i = Vector2i(9, 9)

var _failures: int = 0
var _frames: int = 0

var _world: Node3D
var _controller: BuildController
var _hud: GameHud
var _build_catalog: BuildCatalogUI
var _placement_bar: PlacementBar
var _building_panel: BuildingPanel
var _context_menu: BuildContextMenu
var _tax_panel: TaxPanel
var _leaderboard_panel: LeaderboardPanel
var _offline_report: OfflineReportPanel
var _achievement_panel: AchievementPanel
var _achievements: AchievementLedger
var _mission_panel: MissionPanel
var _missions: MissionLedger

var _game_state: GameState
var _grid: GridState
var _construction: ConstructionLedger
var _registry: BuildingCatalog
var _leaderboard: LeaderboardLedger


func _initialize() -> void:
	_test_ui_format()
	_test_theme_variations()
	_test_scenes_instantiate()
	_test_tax_rate_snapping()

	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_construction = root.get_node("ConstructionManager") as ConstructionLedger
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog
	_leaderboard = root.get_node("LeaderboardManager") as LeaderboardLedger

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false # eine Runde, damit alle `_ready` durch sind

	if _frames == 2:
		_collect_nodes()
		_test_hud_values()
		_test_rate_strip()
		_test_build_catalog()
		_test_placement_flow()
		_test_building_panel()
		_test_context_menu()
		_test_tax_panel()
		_test_leaderboard_panel()
		_test_offline_report()
		_test_achievement_panel()
		_test_mission_panel()
		_test_toasts()
		_test_safe_area()
		_test_skip_build_button()
		_test_cheat_money_button()

		# Der Skill-Tree wird hier nur geoeffnet. Ein Overlay wird erst
		# ausgelegt, wenn es sichtbar ist - seine Zeichenflaeche bekommt ihre
		# Groesse also erst im naechsten Frame, und ohne die laesst sich
		# "passt der Baum hinein?" (HT-161) nicht pruefen.
		_open_skill_tree()
		return false

	_test_skill_tree()

	if _failures == 0:
		print("GameUiTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("GameUiTest: %d Fehler." % _failures)
		quit(1)
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _check_text(actual: String, expected: String, message: String) -> void:
	_check(actual == expected, "%s (erwartet '%s', ist '%s')" % [message, expected, actual])


# --- Teil 1: reine Helfer ---------------------------------------------------

## Zahlen werden kompakt, aber nicht falsch: unter 1000 vollständig, darüber in
## k/M, und eine Nachkommastelle nur, solange sie etwas aussagt.
func _test_ui_format() -> void:
	_check_text(UiFormat.compact_number(0.0), "0", "compact_number(0)")
	_check_text(UiFormat.compact_number(940.0), "940", "compact_number(940)")
	_check_text(UiFormat.compact_number(-30.0), "-30", "compact_number(-30)")
	_check_text(UiFormat.compact_number(1234.0), "1234", "compact_number(1234) bleibt vollstaendig")
	_check_text(UiFormat.compact_number(9999.0), "9999", "compact_number kurz vor der Grenze")
	_check_text(UiFormat.compact_number(12400.0), "12.4k", "compact_number(12400)")
	_check_text(UiFormat.compact_number(12000.0), "12k", "compact_number(12000) ohne .0")
	_check_text(UiFormat.compact_number(124000.0), "124k", "compact_number(124000)")
	_check_text(UiFormat.compact_number(2500000.0), "2.5M", "compact_number(2.5 Mio)")

	_check_text(UiFormat.compact_signed(30.0), "+30", "compact_signed positiv")
	_check_text(UiFormat.compact_signed(-4.0), "-4", "compact_signed negativ")
	_check_text(UiFormat.compact_signed(0.0), "+0", "compact_signed null")

	_check_text(UiFormat.compact_rate(3.44), "3.4", "compact_rate unter 10 mit Nachkommastelle")
	_check_text(UiFormat.compact_rate(12.4), "12", "compact_rate ab 10 ohne Nachkommastelle")
	_check_text(UiFormat.rate_per_minute(124.0), "+124/min", "rate_per_minute")
	_check_text(UiFormat.rate_per_minute(3.44), "+3.4/min", "rate_per_minute klein")
	_check_text(UiFormat.rate_per_minute(-2.0), "-2/min", "rate_per_minute negativ")

	_check_text(UiFormat.ratio(48, 64), "48 / 64", "ratio")
	_check_text(UiFormat.percent(0.15), "15 %", "percent")
	_check_text(UiFormat.multiplier(1.15), "×1.15", "multiplier")

	_check_text(
		UiFormat.skill_effect(&"income_multiplier", 0.05), "+5 % Einkommen",
		"skill_effect Einkommen"
	)
	_check_text(
		UiFormat.skill_effect(&"knowledge_multiplier", 0.1), "+10 % Wissen",
		"skill_effect Wissen"
	)
	_check_text(UiFormat.skill_effect(&"unbekannt", 1.0), "", "skill_effect unbekannter Schluessel")
	_check_text(
		UiFormat.skill_effect(&"build_cost_multiplier", -0.1), "−10 % Baukosten",
		"skill_effect Kostensenkung"
	)
	_check_text(
		UiFormat.skill_effect(&"housing_bonus_per_house", 1.0), "+1 Wohnraum je Wohngebäude",
		"skill_effect absolute Zahl"
	)
	_check_text(
		UiFormat.skill_effect(&"capacity_free_building", 1.0), "",
		"skill_effect ohne Zahl-Aussage"
	)

	# Dauer für den Offline-Bericht (HT-94): grob, aber nie falsch gerundet.
	_check_text(UiFormat.duration(0.0), "0 s", "duration(0)")
	_check_text(UiFormat.duration(45.0), "45 s", "duration unter einer Minute")
	_check_text(UiFormat.duration(-30.0), "0 s", "duration negativ -> 0 s")
	_check_text(UiFormat.duration(60.0), "1 min", "duration exakt eine Minute")
	_check_text(UiFormat.duration(750.0), "12 min", "duration abgerundet auf Minuten")
	_check_text(UiFormat.duration(3600.0), "1 h", "duration exakt eine Stunde ohne Minuten")
	_check_text(UiFormat.duration(11520.0), "3 h 12 min", "duration Stunden und Minuten")
	_check_text(UiFormat.duration(86400.0), "1 d", "duration exakt ein Tag")
	_check_text(UiFormat.duration(190800.0), "2 d 5 h", "duration Tage und Stunden")


## Die Steuersatz-Auswahl rastet auf die konfigurierten Stufen ein.
func _test_tax_rate_snapping() -> void:
	var steps: Array[float] = GameState.TAX_RATE_STEPS
	_check(is_equal_approx(EconomyLedger.snap_tax_rate(0.15, steps), 0.15), "snap auf exakte Stufe")
	_check(is_equal_approx(EconomyLedger.snap_tax_rate(0.13, steps), 0.15), "snap auf naechste Stufe")
	_check(is_equal_approx(EconomyLedger.snap_tax_rate(0.0, steps), 0.05), "snap unter der ersten Stufe")
	_check(is_equal_approx(EconomyLedger.snap_tax_rate(0.9, steps), 0.25), "snap ueber der letzten Stufe")
	_check(is_equal_approx(EconomyLedger.snap_tax_rate(0.13, []), 0.13), "snap ohne Stufen unveraendert")


## Das generierte Theme kennt die Komponenten dieser Epic.
func _test_theme_variations() -> void:
	var theme := load(THEME_PATH) as Theme
	_check(theme != null, "%s laedt als Theme" % THEME_PATH)
	if theme == null:
		return

	var expected := {
		"DangerButton": "Button",
		"BuildCard": "Button",
		"SegmentButton": "Button",
		"HudPanel": "PanelContainer",
		"SheetPanel": "PanelContainer",
		"CardPanel": "PanelContainer",
		"OverlayBackdrop": "Panel",
		"ValueLabel": "Label",
		"AccentLabel": "Label",
	}
	for variation in expected:
		_check(
			theme.get_type_variation_base(variation) == expected[variation],
			"Variation '%s' basiert auf '%s'" % [variation, expected[variation]]
		)

	# Die gewählte Stufe im Segmented Control steht auf der Akzentfläche und
	# braucht dort die dunkle Schrift.
	_check(
		theme.get_color("font_pressed_color", "SegmentButton").is_equal_approx(UiTokens.COLOR_ON_ACCENT),
		"SegmentButton nutzt gedrueckt die Akzent-Schriftfarbe"
	)
	_check(
		(theme.get_stylebox("normal", "DangerButton") as StyleBoxFlat).bg_color.is_equal_approx(UiTokens.COLOR_NEGATIVE),
		"DangerButton nutzt die Negativ-Farbe"
	)


## Jede neue Szene laedt und instanziiert.
func _test_scenes_instantiate() -> void:
	for path in UI_SCENES:
		var packed := load(path) as PackedScene
		_check(packed != null, "%s laedt als PackedScene" % path)
		if packed == null:
			continue
		var instance := packed.instantiate()
		_check(instance != null, "%s instanziiert" % path)
		if instance != null:
			instance.free()


# --- Teil 2: die zusammengebaute UI ----------------------------------------

func _collect_nodes() -> void:
	_controller = _world.get_node("BuildController") as BuildController
	var ui := _world.get_node("GameUi")
	_hud = ui.get_node("Hud") as GameHud
	_build_catalog = ui.get_node("BuildCatalog") as BuildCatalogUI
	_placement_bar = ui.get_node("PlacementBar") as PlacementBar
	_building_panel = ui.get_node("BuildingPanel") as BuildingPanel
	_context_menu = ui.get_node("ContextMenu") as BuildContextMenu
	_tax_panel = ui.get_node("TaxPanel") as TaxPanel
	_leaderboard_panel = ui.get_node("LeaderboardPanel") as LeaderboardPanel
	_offline_report = ui.get_node("OfflineReport") as OfflineReportPanel
	_achievement_panel = ui.get_node("AchievementPanel") as AchievementPanel
	_achievements = root.get_node("AchievementManager") as AchievementLedger
	_mission_panel = ui.get_node("MissionPanel") as MissionPanel
	_missions = root.get_node("MissionManager") as MissionLedger

	_check(_controller != null, "BuildController in der Welt")
	_check(_offline_report != null, "Offline-Bericht in der GameUi")
	_check(
		_achievement_panel != null and _achievements != null,
		"Erfolge-Panel in der GameUi und AchievementManager als Autoload"
	)
	_check(_hud != null and _build_catalog != null, "HUD und Baukatalog in der GameUi")
	_check(
		_placement_bar != null and _building_panel != null and _tax_panel != null,
		"Platzier-Leiste, Gebaeude-Panel und Steuer-Panel in der GameUi"
	)
	_check(_leaderboard_panel != null, "Leaderboard-Panel in der GameUi")


## Ein HUD-Chip, mit abgeschlossenem Zahl-Tick.
##
## Seit HT-147 zählt ein Chip zu seinem neuen Wert, statt zu springen – im
## selben Frame steht dort also noch ein Zwischenwert. Geprüft wird hier, was der
## Spieler am Ende liest, deshalb wird der Tick vorher ans Ziel gebracht.
func _chip(owner_node: Node, chip_name: String) -> KitStatChip:
	var chip := owner_node.find_child(chip_name, true, false) as KitStatChip
	if chip != null:
		chip.settle()
	return chip


## Das HUD zieht bei jeder Zustandsänderung nach – ohne eigenen Timer, nur über
## die Signale des GameManagers.
func _test_hud_values() -> void:
	_game_state.money = 12400.0
	_check_text(_chip(_hud, "MoneyChip").value_text, "12.4k", "HUD zeigt Geld kompakt")

	_game_state.money = 640.0
	_check_text(_chip(_hud, "MoneyChip").value_text, "640", "HUD zieht bei Geldaenderung nach")

	_game_state.knowledge = 76.0
	_check_text(_chip(_hud, "KnowledgeChip").value_text, "76", "HUD zeigt Wissen")

	_game_state.state_level = 3
	_check_text(_chip(_hud, "LevelChip").value_text, "3", "HUD zeigt Staatslevel")
	_game_state.state_level = 1

	var population := root.get_node("PopulationManager") as PopulationRegister
	_check_text(
		_chip(_hud, "PopulationChip").value_text,
		UiFormat.ratio(_game_state.population, population.housing_capacity),
		"HUD zeigt Bevoelkerung als pop / cap"
	)

	# Das Rathaus liefert Kapazität, verbraucht aber keine.
	_check(_game_state.state_capacity_max > 0, "Rathaus liefert Staatskapazitaet")
	_check_text(
		_chip(_hud, "CapacityChip").value_text,
		UiFormat.ratio(_game_state.state_capacity_used, _game_state.state_capacity_max),
		"HUD zeigt Kapazitaet als used / max"
	)

	# Zufriedenheit unter der Stagnationsschwelle ist eine Zustandsaussage und
	# wird eingefärbt.
	_game_state.happiness = 10.0
	var happiness_value := _chip(_hud, "HappinessChip").find_child("Value", true, false) as Label
	_check(
		happiness_value != null
		and happiness_value.get_theme_color("font_color").is_equal_approx(UiTokens.COLOR_NEGATIVE),
		"HUD faerbt Stagnations-Zufriedenheit negativ"
	)
	_game_state.happiness = 70.0


## Die Raten-Leiste zeigt die Summe aus Gebäude- und Steuereinnahmen und lässt
## sich einklappen.
func _test_rate_strip() -> void:
	var strip := _hud.find_child("RateStrip", true, false) as RateStrip
	_check(strip != null, "Raten-Leiste haengt im HUD")
	if strip == null:
		return

	var economy := root.get_node("EconomyManager") as EconomyLedger
	var income_label := strip.find_child("Value*", true, false)
	_check(income_label == null, "Raten-Leiste nutzt keine Stat-Zeilen") # nur Gruppen mit Icon + Wert

	strip.set_collapsed(true)
	_check(strip.is_collapsed(), "Raten-Leiste laesst sich einklappen")
	strip.set_collapsed(false)
	_check(not strip.is_collapsed(), "Raten-Leiste laesst sich wieder ausklappen")

	# Die Summe ist das, was der Spieler liest.
	_check(
		is_equal_approx(
			economy.get_total_income_per_minute(),
			economy.income_per_minute + economy.tax_income_per_minute
		),
		"Gesamteinkommen ist Gebaeude plus Steuern"
	)


## Der Baukatalog (Epic HT-E48): für jeden baubaren Gebäudetyp eine Karte,
## chronologisch nach Freischalt-Level gruppiert; gesperrte Typen bleiben
## sichtbar, aber unantastbar. Die Schublade selbst startet eingeklappt.
func _test_build_catalog() -> void:
	var buildable: int = 0
	for data in _registry.get_all():
		if data.player_buildable:
			buildable += 1
			var card := _build_catalog.find_child("Card_%s" % data.id, true, false) as BuildCard
			_check(card != null, "Karte fuer '%s' vorhanden" % data.id)
			if card == null:
				continue
			_check(card.get_data() == data, "Karte '%s' traegt ihre BuildingData" % data.id)
			_check(
				card.custom_minimum_size.x >= UiTokens.TOUCH_MIN
				and card.custom_minimum_size.y >= UiTokens.TOUCH_MIN,
				"Karte '%s' ist fingertauglich" % data.id
			)

	_check(buildable > 0, "es gibt baubare Gebaeude")
	_check(
		_build_catalog.find_child("Card_town_hall", true, false) == null,
		"das Rathaus taucht nicht im Baukatalog auf"
	)

	# Die Fabrik braucht Staatslevel 2 und ist auf Stufe 1 gesperrt – sie steht
	# aber trotzdem im Katalog: er zeigt den ganzen Weg, nicht nur das Jetzt.
	var factory := _build_catalog.find_child("Card_factory", true, false) as BuildCard
	_check(factory != null and factory.disabled, "gesperrte Karte ist nicht waehlbar")

	var house := _build_catalog.find_child("Card_house", true, false) as BuildCard
	_check(house != null and not house.disabled, "freigeschaltete Karte ist waehlbar")

	_test_catalog_groups()
	_test_catalog_drawer()


## HT-195: Gruppen aufsteigend nach Freischalt-Level, spürbarer Abstand
## dazwischen, jede Gruppe ab der zweiten mit ihrer Beschriftung.
func _test_catalog_groups() -> void:
	var column := _build_catalog.find_child("CatalogColumn", true, false) as VBoxContainer
	_check(column != null, "der Katalog hat seine Spalte")
	if column == null:
		return

	_check(
		column.get_theme_constant("separation") > BuildCatalogUI.CARD_SPACING,
		"zwischen zwei Stufen liegt mehr Luft als zwischen zwei Karten (%d vs %d)"
			% [column.get_theme_constant("separation"), BuildCatalogUI.CARD_SPACING]
	)

	var groups: Array[Node] = column.get_children()
	_check(groups.size() >= 2, "es gibt mehr als eine Freischalt-Stufe (sind %d)" % groups.size())

	var previous_level: int = 0
	for index in groups.size():
		var group := groups[index] as VBoxContainer
		_check(group != null, "Gruppe %d ist eine Spalte" % index)
		if group == null:
			continue

		# Die Stufe steht im Namen ("Group_2") und muss aufsteigen.
		var level: int = int(String(group.name).trim_prefix("Group_"))
		_check(level > previous_level, "Gruppe %d liegt ueber der vorigen (%d > %d)" % [index, level, previous_level])
		previous_level = level

		var label := group.find_child("GroupLabel_%d" % level, true, false) as Label
		if index == 0:
			_check(label == null, "die Start-Gruppe braucht keine Beschriftung")
		else:
			_check(
				label != null and label.text == BuildCatalogUI.group_label_text(level),
				"Gruppe %d sagt, ab wann sie gilt" % index
			)

		# Jede Karte in der Gruppe traegt auch wirklich diese Stufe.
		for card in group.find_children("Card_*", "BuildCard", true, false):
			_check(
				BuildCatalogUI.card_unlock_level(card as BuildCard) == level,
				"'%s' steht in der Gruppe seiner Stufe" % card.name
			)


## HT-194/HT-196: die Schublade startet eingeklappt, klappt auf etwa ein Zehntel
## der Breite aus und meldet dabei, wie viel Rand sie belegt – daran haengen HUD
## und Kamera.
func _test_catalog_drawer() -> void:
	_check(not _build_catalog.is_open(), "die Schublade startet eingeklappt")

	var toggle := _build_catalog.find_child("CatalogToggle", true, false) as Button
	_check(toggle != null, "der Ein-/Ausklapp-Knopf ist da")
	if toggle == null:
		return
	_check(
		toggle.custom_minimum_size.x >= UiTokens.TOUCH_MIN
		and toggle.custom_minimum_size.y >= UiTokens.TOUCH_MIN,
		"der Knopf ist fingertauglich"
	)

	var scroll := _build_catalog.find_child("CatalogScroll", true, false) as ScrollContainer
	_check(scroll != null, "die Spalte ist senkrecht scrollbar")
	if scroll != null:
		_check(
			scroll.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED
			and scroll.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED,
			"und zwar nur senkrecht"
		)

	# Ein Zehntel der Breite, aber nie schmaler als eine Karte.
	_check(
		is_equal_approx(BuildCatalogUI.drawer_width(4000.0), 4000.0 * BuildCatalogUI.WIDTH_RATIO),
		"auf einem breiten Bildschirm ist die Schublade ein Zehntel breit"
	)
	_check(
		is_equal_approx(BuildCatalogUI.drawer_width(200.0), float(BuildCatalogUI.MIN_WIDTH)),
		"auf einem schmalen bleibt sie so breit wie eine Karte"
	)
	_check(
		BuildCatalogUI.MIN_WIDTH > int(BuildCard.CARD_SIZE.x),
		"und damit breiter als die Karte selbst"
	)

	# Der gemeldete Rand ist der, dem HUD und Kamera ausweichen (HT-196). Fuer den
	# Test „reduzierte Bewegung" (HT-180) einschalten: dann setzt die Schublade
	# ihren Zustand sofort statt ueber eine Tween – und damit ist genau das
	# Akzeptanzkriterium „Uebergang abschaltbar" mitgeprueft.
	var settings := root.get_node("Settings") as SettingsStore
	var motion_before: bool = settings.get_bool(SettingsStore.KEY_REDUCE_MOTION)
	settings.set_value(SettingsStore.KEY_REDUCE_MOTION, true)

	var reported: Array[float] = []
	_build_catalog.inset_changed.connect(func(pixels: float) -> void: reported.append(pixels))

	toggle.pressed.emit()
	_check(_build_catalog.is_open(), "der Knopf klappt die Schublade aus")
	_check(
		reported.size() > 0 and reported[reported.size() - 1] > 0.0,
		"sie meldet den belegten Rand sofort (reduzierte Bewegung)"
	)
	var open_inset: float = reported[reported.size() - 1] if reported.size() > 0 else 0.0

	# Das HUD raeumt genau diesen Rand: die Sekundaer-Spalte rueckt nach links,
	# die Kernressourcen links bleiben stehen.
	var inset_node := _hud.find_child("RightInset", true, false) as Control
	_check(inset_node != null, "das HUD hat seinen Platzhalter fuer die Schublade")
	if inset_node != null:
		_check(
			inset_node.custom_minimum_size.x > 0.0,
			"und macht bei offener Schublade Platz (%.0f px)" % inset_node.custom_minimum_size.x
		)

	# Die Kamera bleibt fix – die geoeffnete Schublade legt sich nur ueber das
	# Bild, sie darf die Perspektive nicht verschieben.
	var rig := _world.get_node("CameraRig") as CameraRig
	_check(rig != null, "die Kamera haengt in der Welt")
	if rig != null:
		_check(
			is_zero_approx(rig.get_node("Camera3D").position.x),
			"die Kamera bleibt bei offener Schublade an ihrem Platz"
		)

	toggle.pressed.emit()
	_check(not _build_catalog.is_open(), "und wieder ein")
	_check(
		reported.size() > 0 and is_zero_approx(reported[reported.size() - 1]),
		"eingeklappt gibt sie den Rand wieder frei"
	)
	if inset_node != null:
		_check(
			is_zero_approx(inset_node.custom_minimum_size.x),
			"das HUD rueckt zurueck"
		)
	_check(open_inset > 0.0, "die offene Schublade belegte ueberhaupt einen Rand")

	settings.set_value(SettingsStore.KEY_REDUCE_MOTION, motion_before)


## Der komplette Bau-Ablauf: Karte wählen, Zelle markieren, bestätigen.
func _test_placement_flow() -> void:
	_game_state.money = 5000.0
	var house_card := _build_catalog.find_child("Card_house", true, false) as BuildCard
	if house_card == null:
		return

	# Aus der offenen Schublade heraus wird platziert (HT-197).
	_build_catalog.open()
	house_card.button_pressed = true
	_check(_controller.get_placement_data() == house_card.get_data(), "Karte startet den Platzier-Modus")
	_check(_placement_bar.visible, "Platzier-Leiste ist offen")
	_check(not _build_catalog.is_open(), "die Schublade klappt fuers Platzieren ein")

	var confirm := _placement_bar.find_child("ConfirmButton", true, false) as Button
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_NO_TARGET,
		"ohne Zielzelle fehlt das Ziel"
	)
	_check(confirm != null and confirm.disabled, "ohne Zielzelle ist 'Bauen' gesperrt")

	# Belegte Zelle (Rathaus).
	_controller.set_target_cell(TOWN_HALL_CELL)
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_OCCUPIED,
		"belegte Zielzelle wird erkannt"
	)

	# Freie Zelle.
	_controller.set_target_cell(FREE_CELL)
	_check(_controller.get_placement_status() == BuildController.PLACEMENT_OK, "freie Zielzelle ist baubar")
	_check(confirm != null and not confirm.disabled, "mit gueltigem Ziel ist 'Bauen' frei")

	# Die Hinweiszeile uebersetzt den Zustand – jeder Schluessel hat seinen
	# eigenen Satz (und faellt nicht auf den Standardtext zurueck).
	var hint := _placement_bar.find_child("Hint", true, false) as Label
	_check(hint != null, "Platzier-Leiste hat eine Hinweiszeile")
	var ok_hint: String = hint.text if hint != null else ""
	_controller.set_target_cell(TOWN_HALL_CELL)
	var occupied_hint: String = hint.text if hint != null else ""
	_controller.set_target_cell(FREE_CELL)
	_check(
		not ok_hint.is_empty() and ok_hint != occupied_hint,
		"jeder Platzier-Zustand hat seinen eigenen Hinweis (ok='%s', belegt='%s')" % [ok_hint, occupied_hint]
	)

	# Zu wenig Geld sperrt den Bau, ohne dass der Spieler tippen muss.
	_game_state.money = 1.0
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_NO_MONEY,
		"fehlendes Geld wird erkannt"
	)
	_check(confirm != null and confirm.disabled, "ohne Geld ist 'Bauen' gesperrt")
	_check(
		not _controller.confirm_placement(),
		"Bestaetigen ohne Geld baut nichts"
	)
	_check(_grid.is_free(FREE_CELL), "die Zelle bleibt frei")

	# Mit Geld wird gebaut.
	_game_state.money = 5000.0
	_check(_controller.confirm_placement(), "Bestaetigen baut das Gebaeude")
	_check(not _grid.is_free(FREE_CELL), "die Zelle ist jetzt belegt")
	_check(
		is_equal_approx(_game_state.money, 5000.0 - house_card.get_data().get_cost()),
		"die Baukosten wurden abgebucht"
	)
	_check(_controller.get_placement_data() != null, "der Platzier-Modus bleibt fuer den naechsten Bau aktiv")
	_check(
		_controller.get_placement_status() == BuildController.PLACEMENT_NO_TARGET,
		"nach dem Bauen ist die Zielmarkierung wieder frei"
	)

	# Abbrechen raeumt den unteren Rand und hebt die Karten-Auswahl auf.
	_controller.cancel_placement()
	_check(_controller.get_placement_data() == null, "Abbrechen beendet den Platzier-Modus")
	_check(not _placement_bar.visible, "Platzier-Leiste ist zu")
	_check(_build_catalog.get_selected_data() == null, "die Karten-Auswahl ist aufgehoben")

	# Ein zweiter Tipp auf dieselbe Karte hebt die Auswahl wieder auf (HT-197).
	house_card.button_pressed = true
	_check(_controller.get_placement_data() != null, "die Karte startet den Modus erneut")
	house_card.button_pressed = false
	_check(
		_controller.get_placement_data() == null,
		"ein zweiter Tipp auf die aktive Karte beendet ihn wieder"
	)


## Das Gebäude-Panel zeigt nur belegte Kennwerte und schaltet seine beiden
## Aktionen am Zustand des Gebäudes.
func _test_building_panel() -> void:
	_controller.select_building_at(FREE_CELL)
	_check(_building_panel.visible, "Auswahl oeffnet das Gebaeude-Panel")

	var building := _building_panel.get_building()
	_check(building != null, "das Panel kennt sein Gebaeude")
	if building == null:
		return

	# Frisch gesetzt ist das Haus eine Baustelle (HT-E33): erst fertigstellen,
	# sonst nennt der Ausbau-Button die Restzeit statt eines Preises.
	_construction.finish_all()
	_building_panel.refresh()

	var captions := _stat_captions()
	_check(captions.has("Wohnraum"), "Haus zeigt seinen Wohnraum")
	_check(captions.has("Kapazitaetsbedarf") or captions.has("Kapazitätsbedarf"), "Haus zeigt seinen Kapazitaetsbedarf")
	_check(not captions.has("Arbeitsplätze"), "Haus zeigt keine Nullzeile fuer Arbeitsplaetze")
	_check(not captions.has("Einkommen"), "Haus zeigt keine Nullzeile fuer Einkommen")

	var upgrade := _building_panel.find_child("UpgradeButton", true, false) as Button
	var demolish := _building_panel.find_child("DemolishButton", true, false) as Button
	_check(upgrade != null and demolish != null, "Panel hat Ausbau- und Abriss-Button")
	if upgrade == null or demolish == null:
		return

	_check(demolish.visible, "abreissbares Gebaeude zeigt den Abriss-Button")

	_game_state.money = 100000.0
	_building_panel.refresh()
	_check(not upgrade.disabled, "mit genug Geld ist der Ausbau frei")
	_check(
		upgrade.text.contains(UiFormat.compact_number(building.data.get_next_upgrade_cost())),
		"der Ausbau-Button nennt den Preis"
	)

	_game_state.money = 1.0
	_building_panel.refresh()
	_check(upgrade.disabled, "ohne Geld ist der Ausbau gesperrt")

	_test_upgrade_preview(building)

	# Ausbau über das Panel geht denselben Weg wie die Taste U.
	_game_state.money = 100000.0
	var level_before: int = building.data.level
	_check(_controller.upgrade_selected(), "Ausbau ueber den Controller gelingt")
	_check(building.data.level == level_before, "die Stufe steigt erst nach der Bauzeit")
	_construction.finish_all()
	_check(building.data.level == level_before + 1, "danach ist die Stufe gestiegen")
	_building_panel.refresh()
	_check(
		_stat_captions().has("Wohnraum"),
		"das Panel zeigt nach dem Ausbau weiter die Kennwerte"
	)

	# Das Rathaus lässt sich nicht abreißen und sagt das auch.
	_controller.select_building_at(TOWN_HALL_CELL)
	var town_hall := _building_panel.get_building()
	_check(town_hall != null and not town_hall.data.demolishable, "Rathaus ist nicht abreissbar")
	_check(not demolish.visible, "beim Rathaus fehlt der Abriss-Button")
	_check(_stat_captions().has("Staatskapazität"), "Rathaus zeigt die gelieferte Kapazitaet")

	# Abwählen schließt das Panel und räumt den unteren Rand.
	_controller.deselect()
	_check(not _building_panel.visible, "Abwaehlen schliesst das Panel")


## Das Kontextmenü am Finger (HT-83): Long-Press meldet sich über
## `context_requested`, die GameUi öffnet das Menü und reicht Ausbauen/Abreißen
## denselben Controller-Weg entlang wie Panel und Tastatur.
func _test_context_menu() -> void:
	_controller.select_building_at(FREE_CELL)
	var building := _controller.get_selected_building()
	_check(building != null, "Gebaeude fuer das Kontextmenue vorhanden")
	if building == null:
		return

	_check(not _context_menu.visible, "das Kontextmenue startet geschlossen")
	_controller.context_requested.emit(building, Vector2(200, 200))
	_check(_context_menu.visible, "Long-Press oeffnet das Kontextmenue")
	_check(not _building_panel.visible, "das Kontextmenue verdraengt das Gebaeude-Panel")

	var upgrade := _context_menu.find_child("UpgradeButton", true, false) as Button
	var demolish := _context_menu.find_child("DemolishButton", true, false) as Button
	_check(upgrade != null and demolish != null, "Kontextmenue hat Ausbau- und Abriss-Aktion")
	if upgrade == null or demolish == null:
		return
	_check(demolish.visible, "abreissbares Gebaeude zeigt Abreissen im Kontextmenue")

	_game_state.money = 100000.0
	var level_before: int = building.data.level
	upgrade.pressed.emit()
	_construction.finish_all()
	_check(building.data.level == level_before + 1, "Kontextmenue baut das Gebaeude aus")
	_check(not _context_menu.visible, "das Kontextmenue schliesst nach der Aktion")
	_check(_building_panel.visible, "danach ist das Gebaeude-Panel zurueck")

	_controller.context_requested.emit(building, Vector2(200, 200))
	demolish.pressed.emit()
	_check(_grid.is_free(FREE_CELL), "Kontextmenue reisst das Gebaeude ab")
	_check(not _context_menu.visible, "das Kontextmenue schliesst nach dem Abriss")
	_check(not _building_panel.visible, "und der Abriss laesst kein Panel stehen")
	_controller.deselect()


## Der Test-Knopf neben der Einwohnerzahl: schließt jede laufende Bauzeit sofort
## ab (kein Spielinhalt, sondern Werkzeug).
##
## Geprüft wird beides – dass er wirklich fertigstellt **und** dass er grau
## bleibt, solange es nichts zu überspringen gibt. Ein Knopf, der immer klickbar
## aussieht und meistens nichts tut, wäre beim Testen die schlechtere Auskunft.
func _test_skip_build_button() -> void:
	var button := _hud.find_child("SkipBuildButton", true, false) as Button
	_check(button != null, "das HUD hat den Test-Knopf neben der Einwohnerzahl")
	if button == null:
		return

	_construction.finish_all()
	_check(button.disabled, "ohne Baustelle ist der Knopf gesperrt")

	# Das Rathaus steht immer und laesst sich immer ausbauen – anders als das
	# Testhaus, das das Kontextmenue vorher abgerissen hat.
	_controller.select_building_at(TOWN_HALL_CELL)
	var building := _controller.get_selected_building()
	_check(building != null, "das Rathaus steht fuer den Ausbau bereit")
	if building == null:
		return

	_game_state.money = 100000.0
	var level_before: int = building.data.level
	_check(_controller.upgrade_selected(), "der Ausbau des Rathauses startet")
	_check(building.is_under_construction(), "und ist eine Baustelle")
	_check(not button.disabled, "waehrend des Baus ist der Knopf frei")

	button.pressed.emit()
	_check(not building.is_under_construction(), "der Knopf schliesst den Bau sofort ab")
	_check(building.data.level == level_before + 1, "die Stufe ist danach gestiegen")
	_check(button.disabled, "und der Knopf ist wieder gesperrt")

	_controller.deselect()


## Der Geld-Knopf daneben schreibt genau `GameHud.CHEAT_MONEY` gut.
func _test_cheat_money_button() -> void:
	var button := _hud.find_child("CheatMoneyButton", true, false) as Button
	_check(button != null, "das HUD hat den Geld-Knopf")
	if button == null:
		return

	_check(not button.disabled, "der Geld-Knopf ist immer frei")

	_game_state.money = 1000.0
	button.pressed.emit()
	_check(
		is_equal_approx(_game_state.money, 1000.0 + GameHud.CHEAT_MONEY),
		"ein Druck schreibt %s gut (ist %.0f)"
			% [UiFormat.compact_number(GameHud.CHEAT_MONEY), _game_state.money]
	)


## Die Beschriftungen der aktuell gezeigten Stat-Zeilen.
func _stat_captions() -> PackedStringArray:
	var captions := PackedStringArray()
	var stats := _building_panel.find_child("Stats", true, false)
	if stats == null:
		return captions
	for row in stats.get_children():
		var caption := row.get_child(1) as Label
		if caption != null:
			captions.append(caption.text)
	return captions


## Das Steuer-Panel setzt den Satz über die Stufen und zeigt die Wirkung.
func _test_tax_panel() -> void:
	_tax_panel.open()
	_check(_tax_panel.visible, "Steuer-Panel oeffnet")

	var steps: Array[float] = GameState.TAX_RATE_STEPS
	for i in steps.size():
		_check(
			_tax_panel.find_child("Segment_%d" % i, true, false) != null,
			"Segment %d vorhanden" % i
		)

	var last := _tax_panel.find_child("Segment_%d" % (steps.size() - 1), true, false) as Button
	_check(last != null, "letztes Segment gefunden")
	if last != null:
		last.button_pressed = true
		_check(
			is_equal_approx(_game_state.tax_rate, steps[steps.size() - 1]),
			"Segment setzt den Steuersatz"
		)
		# Ein höherer Satz bremst den Zuzug – genau das soll das Panel zeigen.
		_check(
			PopulationRegister.tax_growth_factor(_game_state.tax_rate) < 1.0,
			"hoher Steuersatz bremst den Zuzug"
		)

	var first := _tax_panel.find_child("Segment_0", true, false) as Button
	if first != null:
		first.button_pressed = true
		_check(is_equal_approx(_game_state.tax_rate, steps[0]), "Segment-Wechsel wirkt sofort")

	_tax_panel.close()
	_check(not _tax_panel.visible, "Steuer-Panel schliesst")
	_game_state.tax_rate = GameState.START_TAX_RATE


## Drueckt einen Knopf im Skill-Tree, falls es ihn gibt.
func _press(skill_tree: SkillTreeUI, button_name: String) -> void:
	var button := skill_tree.find_child(button_name, true, false) as Button
	if button != null:
		button.pressed.emit()


## Oeffnet den Skill-Tree einen Frame vor den eigentlichen Pruefungen.
func _open_skill_tree() -> void:
	var skill_tree := root.get_node("SkillTree") as SkillTreeUI
	if skill_tree == null:
		return
	_check(not skill_tree.visible, "der Skill-Tree startet geschlossen")
	skill_tree.open()
	_check(skill_tree.visible, "der Skill-Tree oeffnet")


## Der Skill-Tree zeigt jede Karte mit ihrem Status und kauft über den Manager.
func _test_skill_tree() -> void:
	var skill_tree := root.get_node("SkillTree") as SkillTreeUI
	var skills := root.get_node("SkillManager") as SkillLedger
	_check(skill_tree != null and skills != null, "Skill-Tree und SkillManager vorhanden")
	if skill_tree == null or skills == null:
		return

	# Bekannter Ausgangszustand: Reiter und Filter kommen aus den `Settings` und
	# haengen sonst am Ergebnis des vorigen Laufs.
	_press(skill_tree, "Tab_all")
	_press(skill_tree, "Filter_%d" % int(SkillTreeUI.Filter.ALL))

	var all := skills.get_all()
	_check(all.size() > 0, "es gibt Skills")
	for data in all:
		var card := skill_tree.find_child("Card_%s" % data.id, true, false) as SkillCard
		_check(card != null, "Karte fuer Skill '%s'" % data.id)

	var first: SkillData = all[0]
	var card := skill_tree.find_child("Card_%s" % first.id, true, false) as SkillCard
	var buy := card.find_child("BuyButton", true, false) as Button if card != null else null
	_check(buy != null, "Skill-Karte hat einen Kaufen-Button")
	if buy == null:
		return

	_game_state.knowledge = 0.0
	_game_state.money = 0.0
	_check(buy.disabled, "ohne Ressourcen ist 'Kaufen' gesperrt")

	_game_state.knowledge = 10000.0
	_game_state.money = 10000.0
	_check(not buy.disabled, "mit genug Ressourcen wird 'Kaufen' frei")

	_check(skills.purchase(first.id), "Kauf ueber den SkillManager gelingt")
	_check(buy.disabled and buy.text == "Gekauft", "gekaufte Karte zeigt ihren Zustand")

	_test_skill_tree_layout(skill_tree, skills)
	_test_skill_tree_navigation(skill_tree)
	_test_skill_tree_tabs(skill_tree, skills)
	_test_skill_tree_states(skill_tree, skills)

	skill_tree.close()
	_check(not skill_tree.visible, "der Skill-Tree schliesst")


## Baum-Layout (HT-143): jede Karte sitzt auf ihrem Rasterplatz, die Spalten
## liegen nebeneinander, die Äste untereinander – und die Kanten sind gezeichnet.
func _test_skill_tree_layout(skill_tree: SkillTreeUI, skills: SkillLedger) -> void:
	var slots: Dictionary = skills.get_layout_slots()

	var root_card := skill_tree.find_child("Card_research_basics", true, false) as SkillCard
	var second_card := skill_tree.find_child("Card_scientific_method", true, false) as SkillCard
	_check(root_card != null and second_card != null, "beide Karten der Wissens-Kette gefunden")
	if root_card == null or second_card == null:
		return

	_check(
		second_card.position.x > root_card.position.x,
		"die naechste Stufe steht rechts von ihrer Voraussetzung (%.0f vs %.0f)"
			% [second_card.position.x, root_card.position.x]
	)
	_check(
		is_equal_approx(second_card.position.y, root_card.position.y),
		"eine gerade Kette bleibt in derselben Zeile"
	)

	# Die beiden Seiten der Weiche: gleiche Spalte, verschiedene Zeilen.
	var industry := skill_tree.find_child("Card_heavy_industry", true, false) as SkillCard
	var green := skill_tree.find_child("Card_green_economy", true, false) as SkillCard
	if industry != null and green != null:
		_check(
			is_equal_approx(industry.position.x, green.position.x),
			"die Weichen-Karten stehen in derselben Spalte"
		)
		_check(
			not is_equal_approx(industry.position.y, green.position.y),
			"aber auf verschiedenen Zeilen"
		)

	# Ein anderer Ast liegt tiefer als der Wissens-Ast.
	var economy_root := skill_tree.find_child("Card_trade_efficiency", true, false) as SkillCard
	if economy_root != null:
		_check(
			economy_root.position.y > root_card.position.y,
			"der Wirtschafts-Ast liegt unter dem Wissens-Ast"
		)

	# Karten ueberlappen sich nicht.
	var cards: Array = []
	for id in slots:
		var card := skill_tree.find_child("Card_%s" % id, true, false) as SkillCard
		if card != null:
			cards.append(card)
	for i in cards.size():
		for j in range(i + 1, cards.size()):
			var a: SkillCard = cards[i]
			var b: SkillCard = cards[j]
			_check(
				not Rect2(a.position, a.size).intersects(Rect2(b.position, b.size)),
				"'%s' und '%s' ueberlappen sich nicht" % [a.name, b.name]
			)

	var edges := skill_tree.find_child("Edges", true, false) as SkillTreeEdges
	_check(edges != null, "die Kanten-Flaeche liegt im Baum")
	if edges != null:
		_check(edges.size.x > 0.0 and edges.size.y > 0.0, "sie ist auf den Baum aufgespannt")


## Navigation (HT-161): Zoom geklemmt, Einpassen holt den ganzen Baum auf den
## Bildschirm, und die Karten schalten bei kleinem Zoom auf die Übersicht um.
func _test_skill_tree_navigation(skill_tree: SkillTreeUI) -> void:
	skill_tree.set_zoom(1.0)
	_check(is_equal_approx(skill_tree.get_zoom(), 1.0), "Zoom laesst sich setzen")

	skill_tree.set_zoom(10.0)
	_check(
		is_equal_approx(skill_tree.get_zoom(), SkillTreeUI.MAX_ZOOM),
		"nach oben geklemmt (ist %.2f)" % skill_tree.get_zoom()
	)
	skill_tree.set_zoom(0.01)
	_check(
		is_equal_approx(skill_tree.get_zoom(), SkillTreeUI.MIN_ZOOM),
		"nach unten geklemmt (ist %.2f)" % skill_tree.get_zoom()
	)

	# Der Einpassen-Knopf holt den ganzen Baum zurueck auf den Bildschirm.
	var fit_button := skill_tree.find_child("FitButton", true, false) as Button
	_check(fit_button != null, "der Einpassen-Knopf ist da")
	var viewport := skill_tree.find_child("TreeViewport", true, false) as Control
	_check(viewport != null, "die Zeichenflaeche ist da")
	if fit_button == null or viewport == null:
		return

	_check(viewport.clip_contents, "die Zeichenflaeche schneidet zu")

	skill_tree.set_zoom(SkillTreeUI.MAX_ZOOM)
	fit_button.pressed.emit()
	var bounds: Rect2 = skill_tree.visible_bounds()
	var zoom: float = skill_tree.get_zoom()
	_check(
		bounds.size.x * zoom <= viewport.size.x + 1.0
		and bounds.size.y * zoom <= viewport.size.y + 1.0,
		"nach dem Einpassen passt der Baum in die Flaeche (%.0fx%.0f in %.0fx%.0f)"
			% [bounds.size.x * zoom, bounds.size.y * zoom, viewport.size.x, viewport.size.y]
	)

	# Auf jedem der geforderten Seitenverhaeltnisse passt der Baum hinein.
	for ratio in [Vector2(4, 3), Vector2(16, 9), Vector2(19.5, 9), Vector2(20, 9)]:
		var available := Vector2(1000.0, 1000.0 * ratio.y / ratio.x)
		var fitted: float = SkillTreeUI.fit_zoom(
			bounds.size, available, SkillTreeUI.MIN_ZOOM, SkillTreeUI.MAX_ZOOM
		)
		_check(
			bounds.size.x * fitted <= available.x + 1.0
			and bounds.size.y * fitted <= available.y + 1.0,
			"eingepasst auf %.1f:%.0f" % [ratio.x, ratio.y]
		)

	# Bei kleinem Zoom bleibt nur noch Icon, Name und Ast-Farbe stehen (HT-161).
	var card := skill_tree.find_child("Card_research_basics", true, false) as SkillCard
	if card != null:
		var buy := card.find_child("BuyButton", true, false) as Button
		skill_tree.set_zoom(SkillTreeUI.MIN_ZOOM)
		_check(buy != null and not buy.visible, "bei kleinem Zoom verschwindet der Kaufen-Knopf")
		skill_tree.set_zoom(1.0)
		_check(buy != null and buy.visible, "bei vollem Zoom ist er wieder da")

	skill_tree.set_zoom(1.0)


## Reiter, Filter und Empfehlung (HT-160 / HT-163).
func _test_skill_tree_tabs(skill_tree: SkillTreeUI, skills: SkillLedger) -> void:
	# Je Ast ein Reiter, dazu die Gesamtsicht - und die Aeste kommen aus den Daten.
	var all_tab := skill_tree.find_child("Tab_all", true, false) as Button
	_check(all_tab != null, "der Reiter 'Alle' ist da")
	for branch in skills.get_branches():
		var tab := skill_tree.find_child("Tab_%s" % branch, true, false) as Button
		_check(tab != null, "Reiter fuer den Ast '%s'" % branch)
		if tab != null:
			_check(
				tab.text.contains("/"),
				"der Reiter '%s' zaehlt gekauft/gesamt (ist '%s')" % [branch, tab.text]
			)

	# Ein Ast-Reiter zeigt nur seine eigenen Karten.
	var knowledge_tab := skill_tree.find_child("Tab_knowledge", true, false) as Button
	if knowledge_tab != null:
		knowledge_tab.pressed.emit()
		var foreign := skill_tree.find_child("Card_trade_efficiency", true, false) as SkillCard
		var own := skill_tree.find_child("Card_research_basics", true, false) as SkillCard
		_check(own != null and own.visible, "der Wissens-Reiter zeigt seine eigenen Karten")
		_check(foreign != null and not foreign.visible, "und keine aus anderen Aesten")

	# Zurueck auf die Gesamtsicht.
	if all_tab != null:
		all_tab.pressed.emit()
		var foreign := skill_tree.find_child("Card_trade_efficiency", true, false) as SkillCard
		_check(foreign != null and foreign.visible, "'Alle' zeigt wieder alles")

	# Der Filter 'nur bezahlbar' laesst nur kaufbare Karten stehen.
	var affordable_filter := skill_tree.find_child(
		"Filter_%d" % int(SkillTreeUI.Filter.AFFORDABLE), true, false
	) as Button
	_check(affordable_filter != null, "der Filter 'Nur bezahlbar' ist da")
	if affordable_filter != null:
		affordable_filter.pressed.emit()
		var wrong: int = 0
		for data in skills.get_all():
			var card := skill_tree.find_child("Card_%s" % data.id, true, false) as SkillCard
			if card == null:
				continue
			var purchasable: bool = (
				skills.get_status(data.id) == SkillLedger.Status.PURCHASABLE
			)
			if card.visible != purchasable:
				wrong += 1
		_check(wrong == 0, "der Filter laesst genau die bezahlbaren stehen (%d falsch)" % wrong)

		var all_filter := skill_tree.find_child(
			"Filter_%d" % int(SkillTreeUI.Filter.ALL), true, false
		) as Button
		if all_filter != null:
			all_filter.pressed.emit()

	# Die Empfehlung nennt einen Skill, den es wirklich gibt.
	var suggestion: Dictionary = skills.recommendation()
	var id: StringName = StringName(suggestion.get("id", &""))
	_check(id == &"" or skills.get_data(id) != null, "die Empfehlung nennt einen bekannten Skill")
	if id != &"":
		_check(
			not skills.is_purchased(id) and skills.requirements_met(id),
			"und einen, der ueberhaupt offen ist"
		)


## Die Karte zeigt die neuen Zustände: Ausschluss mit Grund (HT-141) und ein
## laufendes Forschungsprojekt mit Balken (HT-142).
func _test_skill_tree_states(skill_tree: SkillTreeUI, skills: SkillLedger) -> void:
	_game_state.knowledge = 100000.0
	_game_state.money = 100000.0

	for id in [&"trade_efficiency", &"logistics"]:
		if not skills.is_purchased(id):
			_check(skills.purchase(id), "'%s' fuer die Weiche gekauft" % id)

	_check(skills.purchase(&"heavy_industry"), "Schwerindustrie gekauft (Weiche gestellt)")
	skill_tree.refresh()

	var green := skill_tree.find_child("Card_green_economy", true, false) as SkillCard
	_check(green != null, "Karte der Gegenseite gefunden")
	if green != null:
		var green_buy := green.find_child("BuyButton", true, false) as Button
		_check(
			green_buy != null and green_buy.disabled and green_buy.text == "Ausgeschlossen",
			"die gesperrte Gegenseite sagt 'Ausgeschlossen'"
		)
		var reason_shown := false
		for node in green.find_children("", "Label", true, false):
			if (node as Label).text.begins_with("Ausgeschlossen durch:"):
				reason_shown = true
		_check(reason_shown, "und nennt den Grund im Klartext")

	# Forschungsprojekt starten: Balken und Restzeit erscheinen.
	_check(skills.purchase(&"stock_exchange"), "Forschungsprojekt gestartet")
	skill_tree.refresh()

	var project := skill_tree.find_child("Card_stock_exchange", true, false) as SkillCard
	_check(project != null, "Karte des Projekts gefunden")
	if project != null:
		var bar := project.find_child("ResearchBar", true, false) as ProgressBar
		_check(bar != null and bar.visible, "der Fortschrittsbalken ist sichtbar")
		var buy_button := project.find_child("BuyButton", true, false) as Button
		_check(
			buy_button != null and buy_button.disabled and buy_button.text == "Läuft …",
			"der Button zeigt das laufende Projekt"
		)
		var remaining_shown := false
		for node in project.find_children("", "Label", true, false):
			if (node as Label).text.begins_with("Läuft noch"):
				remaining_shown = true
		_check(remaining_shown, "und die Restzeit steht daneben")


## Das Leaderboard-Panel zeigt je Kategorie "aktueller Wert / Bestwert" und
## meldet einen neuen Bestwert per Toast – auch während es offen ist.
func _test_leaderboard_panel() -> void:
	_leaderboard_panel.open()
	_check(_leaderboard_panel.visible, "Leaderboard-Panel oeffnet")

	_game_state.money = 500.0
	var money_row := _leaderboard_panel.find_child("Row_money", true, false)
	_check(money_row != null, "Geld-Zeile im Leaderboard vorhanden")
	var money_value := money_row.find_child("Value", true, false) as Label if money_row != null else null
	if money_value != null:
		_check(
			money_value.text
				== UiFormat.ratio(
					_leaderboard.get_current(LeaderboardLedger.MONEY), _leaderboard.get_best(LeaderboardLedger.MONEY)
				),
			"Geld-Zeile zeigt aktuellen Wert und Bestwert (ist '%s')" % money_value.text
		)

	# Ein Sprung über die nächste Meldestufe meldet sich; die laufenden kleinen
	# Verbesserungen davor tun es nicht (sonst stünde dauerhaft eine
	# Benachrichtigung im Bild – der Grund für die Meldestufen).
	var toast := root.get_node("Toast") as ToastLayer
	_game_state.money = 999999.0 # deutlich neuer Bestwert
	var has_record_notice := false
	for title in toast.get_titles():
		if title.begins_with("Neuer Bestwert: Wirtschaft"):
			has_record_notice = true
	_check(has_record_notice, "ein neuer Bestwert meldet sich im Benachrichtigungs-Zentrum")

	_leaderboard_panel.close()
	_check(not _leaderboard_panel.visible, "Leaderboard-Panel schliesst")


## Der Offline-Bericht (HT-94): startet still, erscheint nur oberhalb der
## Schwelle, zeigt Dauer und die drei Zuwächse und schließt über „Weiter".
func _test_offline_report() -> void:
	_check(not _offline_report.visible, "Offline-Bericht startet unsichtbar (kein Spielstand im Test)")

	# Unter der Schwelle bleibt es still – auch wenn Ertrag da wäre.
	var too_short := {
		"seconds": OfflineProgress.OFFLINE_REPORT_MIN_SECONDS - 1.0,
		"money": 500.0,
		"population": 4,
		"knowledge": 20.0,
	}
	_check(
		not _offline_report.maybe_show(too_short),
		"kurze Pause -> maybe_show meldet 'nicht gezeigt'"
	)
	_check(not _offline_report.visible, "kurze Pause -> Bericht bleibt zu")

	# Lange weg, aber nichts verdient: ebenfalls kein leeres Modal.
	var nothing_earned := {
		"seconds": 11520.0, "money": 0.0, "population": 0, "knowledge": 0.0
	}
	_check(not _offline_report.maybe_show(nothing_earned), "ohne Ertrag kein Bericht")
	_check(not _offline_report.visible, "ohne Ertrag bleibt der Bericht zu")

	# Der echte Fall: 3 h 12 min weg, alle drei Ressourcen gewachsen.
	var report := {"seconds": 11520.0, "money": 1250.0, "population": 12, "knowledge": 84.0}
	_check(_offline_report.maybe_show(report), "langer Ertrag -> maybe_show meldet 'gezeigt'")
	_check(_offline_report.visible, "Offline-Bericht oeffnet")

	_check_offline_row("money", UiFormat.compact_signed(1250.0))
	_check_offline_row("population", UiFormat.compact_signed(12.0))
	_check_offline_row("knowledge", UiFormat.compact_signed(84.0))

	var duration_shown := false
	for node in _offline_report.find_children("", "Label", true, false):
		if (node as Label).text == UiFormat.duration(11520.0):
			duration_shown = true
	_check(duration_shown, "Bericht zeigt die Abwesenheitsdauer '%s'" % UiFormat.duration(11520.0))

	var button := _offline_report.find_child("ContinueButton", true, false) as Button
	_check(button != null, "Weiter-Button vorhanden")
	if button != null:
		_check(
			button.custom_minimum_size.y >= UiTokens.TOUCH_MIN,
			"Weiter-Button in Touch-Groesse"
		)
		button.pressed.emit()
	_check(not _offline_report.visible, "Weiter schliesst den Bericht")


## Prüft den Wert einer Ertragszeile im Offline-Bericht.
func _check_offline_row(key: String, expected: String) -> void:
	var row := _offline_report.find_child("Row_%s" % key, true, false)
	_check(row != null, "Zeile '%s' im Offline-Bericht vorhanden" % key)
	if row == null:
		return
	var value := row.find_child("Value", true, false) as Label
	_check(value != null, "Wert-Label der Zeile '%s'" % key)
	if value != null:
		_check_text(value.text, expected, "Zeile '%s' zeigt den Zuwachs" % key)


## Das Erfolge-Panel (HT-146): Fortschritt je Erfolg, versteckte bleiben vor der
## Freischaltung anonym, und der Freischalt-Pfad zieht Zeile, Zähler und Toast
## nach.
func _test_achievement_panel() -> void:
	_achievement_panel.open()
	_check(_achievement_panel.visible, "Erfolge-Panel oeffnet")

	var open_id: StringName = &"growing_state"
	var hidden_id: StringName = &"dense_city"

	# Eine offene Zeile zeigt „aktuell / Ziel" und einen Fortschrittsbalken.
	var open_row := _achievement_panel.find_child("Row_%s" % open_id, true, false)
	_check(open_row != null, "Zeile fuer '%s' vorhanden" % open_id)
	if open_row != null:
		var data := _achievements.get_data(open_id)
		var name_label := open_row.find_child("Name", true, false) as Label
		_check(
			name_label != null and name_label.text == data.display_name,
			"offene Zeile zeigt ihren Namen"
		)
		var bar := open_row.find_child("Progress", true, false) as ProgressBar
		_check(bar != null, "offene Zeile hat einen Fortschrittsbalken")
		if bar != null:
			_check(
				bar.value < 1.0,
				"der Balken eines offenen Erfolgs ist nicht voll (ist %.2f)" % bar.value
			)

	# Ein versteckter Erfolg verrät vorher nichts.
	var hidden_row := _achievement_panel.find_child("Row_%s" % hidden_id, true, false)
	_check(hidden_row != null, "Zeile fuer den versteckten Erfolg vorhanden")
	if hidden_row != null:
		var hidden_name := hidden_row.find_child("Name", true, false) as Label
		_check(
			hidden_name != null and hidden_name.text == AchievementPanel.HIDDEN_NAME,
			"versteckter Erfolg zeigt statt des Namens den Platzhalter"
		)
		var hidden_value := hidden_row.find_child("Value", true, false) as Label
		_check(
			hidden_value != null and hidden_value.text.is_empty(),
			"versteckter Erfolg zeigt keinen Fortschritt"
		)

	# Freischalt-Pfad: Zähler, Zeile und Toast ziehen nach.
	var before: int = _achievements.unlocked_count()
	var toast := root.get_node("Toast") as ToastLayer
	_check(_achievements.unlock(open_id), "'%s' laesst sich freischalten" % open_id)
	_check(
		_achievements.unlocked_count() == before + 1,
		"der Zaehler steigt um eins (ist %d)" % _achievements.unlocked_count()
	)

	if open_row != null:
		var value_label := open_row.find_child("Value", true, false) as Label
		_check_text(value_label.text, "Erreicht", "freigeschaltete Zeile zeigt 'Erreicht'")
		var bar := open_row.find_child("Progress", true, false) as ProgressBar
		_check(is_equal_approx(bar.value, 1.0), "der Balken ist voll")

	var expected_toast: String = "Erfolg: %s" % _achievements.get_data(open_id).display_name
	var has_toast := false
	for node in toast.find_children("", "Label", true, false):
		if (node as Label).text == expected_toast:
			has_toast = true
	_check(has_toast, "die Freischaltung meldet sich per Toast ('%s')" % expected_toast)

	# Kein Doppel-Auslösen aus der UI heraus.
	_check(not _achievements.unlock(open_id), "ein zweiter unlock() tut nichts")
	_check(
		_achievements.unlocked_count() == before + 1,
		"und laesst den Zaehler unveraendert"
	)

	_achievement_panel.close()
	_check(not _achievement_panel.visible, "Erfolge-Panel schliesst")


## Das Benachrichtigungs-Zentrum zeigt immer nur **eine** Haupt-Meldung, hält die
## älteren dahinter und gibt sie erst aufgeklappt preis (HT-71 nach dem
## UI-Rework).
func _test_toasts() -> void:
	var toast := root.get_node("Toast") as ToastLayer
	_check(toast != null, "Toast-Autoload vorhanden")
	if toast == null:
		return

	toast.set_expanded(false)

	# Mehr Meldungen als Plätze: die neueste ist die Haupt-Meldung, die älteste
	# fällt hinten heraus. Vorher können schon Meldungen aus den Bau-Tests stehen
	# – der Stapel wird durch die Menge hier ohnehin komplett ausgetauscht.
	var texts: Array[String] = []
	for i in ToastLayer.MAX_ENTRIES + 2:
		texts.append("Testmeldung %d" % i)
	for text in texts:
		toast.show_message(text)

	_check(
		toast.get_message_count() == ToastLayer.MAX_ENTRIES,
		"hoechstens %d Meldungen gehalten (sind %d)" % [ToastLayer.MAX_ENTRIES, toast.get_message_count()]
	)
	_check_text(toast.get_main_title(), texts[texts.size() - 1], "die neueste Meldung steht oben")
	_check(not toast.get_titles().has(texts[0]), "die aelteste Meldung ist gewichen")

	# Zugeklappt steht genau eine Meldung im Bild – das war der Grund für den
	# Umbau: drei gleichzeitige Toasts haben den Staat verdeckt.
	var collapsed := _visible_label_texts(toast)
	_check(
		collapsed.has(texts[texts.size() - 1]),
		"die Haupt-Meldung ist zugeklappt sichtbar"
	)
	_check(
		not collapsed.has(texts[texts.size() - 2]),
		"die vorherige Meldung ist zugeklappt verborgen"
	)

	# Aufgeklappt (Hover bzw. Tipp) steht der ganze Stapel im Klartext.
	toast.set_expanded(true)
	var expanded := _visible_label_texts(toast)
	_check(
		expanded.has(texts[texts.size() - 2]),
		"aufgeklappt steht auch die vorherige Meldung da"
	)
	toast.set_expanded(false)

	# Ein Ereignis (Aufstieg) tritt an dieselbe Stelle, mit Stufe und Stufenname.
	toast.show_level_up(2, "Aufstrebende Gemeinde")
	_check_text(toast.get_main_title(), "Staatslevel 2", "der Aufstieg wird zur Haupt-Meldung")
	var after_level_up := _visible_label_texts(toast)
	_check(after_level_up.has("Aufstrebende Gemeinde"), "der Aufstieg nennt den Stufennamen")


## Die Texte aller sichtbaren Labels unterhalb von `node` – „sichtbar" im Sinne
## von: kein Vorfahr ist ausgeblendet.
func _visible_label_texts(node: Node) -> PackedStringArray:
	var out := PackedStringArray()
	for child in node.find_children("", "Label", true, false):
		var label := child as Label
		if label.is_visible_in_tree():
			out.append(label.text)
	return out


## HUD, Baukatalog, Platzier-Leiste, Gebäude-Panel und Skill-Tree bauen ihren
## Rand über `UiBuild.screen_margin()` – der muss seit HT-84 ein
## `SafeAreaContainer` sein, kein einfacher `MarginContainer` mehr.
func _test_safe_area() -> void:
	var skill_tree := root.get_node("SkillTree")

	var carriers := {
		"Hud": _hud,
		"BuildCatalog": _build_catalog,
		"PlacementBar": _placement_bar,
		"BuildingPanel": _building_panel,
		"SkillTree": skill_tree,
	}
	for label in carriers:
		var node: Node = carriers[label]
		_check(
			node != null and _find_safe_area_container(node) != null,
			"%s nutzt einen SafeAreaContainer" % label
		)


## Erster `SafeAreaContainer` in der Kindhierarchie von `node`, `null` wenn
## keiner drinsteckt.
func _find_safe_area_container(node: Node) -> SafeAreaContainer:
	if node is SafeAreaContainer:
		return node
	for child in node.get_children():
		var found := _find_safe_area_container(child)
		if found != null:
			return found
	return null


## Auftragskarten (HT-128): dass die laufenden Auftraege als Karten dastehen,
## dass ein offener Auftrag seinen Balken zeigt – und dass ein erfuellter
## Auftrag den Abhol-Knopf bekommt, dessen Druck die Belohnung bucht.
func _test_mission_panel() -> void:
	_mission_panel.open()
	_check(_mission_panel.visible, "Auftrags-Panel oeffnet")

	var active: Array[StringName] = _missions.get_active()
	_check(not active.is_empty(), "es laufen Auftraege")
	if active.is_empty():
		_mission_panel.close()
		return

	# Jeder laufende Auftrag hat seine Karte, mit Name und Belohnung.
	for id in active:
		var row := _mission_panel.find_child("Mission_%s" % id, true, false)
		_check(row != null, "Karte fuer '%s' vorhanden" % id)
		if row == null:
			continue
		var data := _missions.get_data(id)
		var name_label := row.find_child("Name", true, false) as Label
		_check(
			name_label != null and name_label.text.contains(data.display_name),
			"die Karte '%s' zeigt ihren Namen" % id
		)
		var reward_label := row.find_child("Reward", true, false) as Label
		_check(
			reward_label != null and reward_label.text == data.reward_text(),
			"die Karte '%s' zeigt ihre Belohnung" % id
		)

	# Ein offener Auftrag: Balken sichtbar, Abhol-Knopf nicht.
	var open_id: StringName = active[0]
	var open_row := _mission_panel.find_child("Mission_%s" % open_id, true, false)
	var open_bar := open_row.find_child("Progress", true, false) as ProgressBar
	var open_claim := open_row.find_child("Claim", true, false) as Button
	_check(open_bar != null and open_bar.visible, "ein offener Auftrag zeigt seinen Balken")
	_check(
		open_claim != null and not open_claim.visible,
		"ein offener Auftrag hat noch keinen Abhol-Knopf"
	)

	_test_mission_claim()
	_mission_panel.close()
	_check(not _mission_panel.visible, "Auftrags-Panel schliesst")


## Der Abhol-Weg: einen Auftrag ueber seine Bedingung erfuellen, den Knopf
## druecken und pruefen, dass die Belohnung genau einmal gebucht wird.
func _test_mission_claim() -> void:
	var money_id := _find_money_mission()
	_check(money_id != &"", "es gibt einen Auftrag, der ueber das Geld laeuft")
	if money_id == &"":
		return

	var data := _missions.get_data(money_id)
	# Die Bedingung erfuellen: reichlich Geld, dann eine Runde pruefen lassen.
	_game_state.money = maxf(_game_state.money, data.threshold + 1000.0)
	_missions.check_all(data.hold_seconds + 1.0)
	_check(_missions.is_completed(money_id), "der erfuellte Auftrag '%s' schliesst ab" % money_id)
	_check(_missions.is_claimable(money_id), "die Belohnung liegt zum Abholen bereit")

	_mission_panel.refresh()
	var row := _mission_panel.find_child("Mission_%s" % money_id, true, false)
	var claim := row.find_child("Claim", true, false) as Button
	_check(claim != null and claim.visible, "der erfuellte Auftrag zeigt den Abhol-Knopf")
	var bar := row.find_child("Progress", true, false) as ProgressBar
	_check(bar != null and not bar.visible, "der erfuellte Auftrag zeigt keinen Balken mehr")

	var before: float = _game_state.money
	claim.pressed.emit()
	_check(_missions.is_claimed(money_id), "der Auftrag gilt als abgeholt")
	_check(_game_state.money > before, "die Belohnung wurde gebucht")

	var after: float = _game_state.money
	_check(not _missions.claim(money_id), "ein zweites Abholen tut nichts")
	_check(
		is_equal_approx(_game_state.money, after),
		"die Belohnung wird nicht doppelt gebucht"
	)
	_check(not claim.visible, "nach dem Abholen ist der Knopf weg")


## Die id eines laufenden Auftrags, der sich ueber das Geld erfuellen laesst –
## die einzige Bedingung, die der Test von aussen setzen kann, ohne die halbe
## Welt umzubauen.
##
## Steht heute keiner im Satz, dreht der Test die Rotation so lange auf spaetere
## Tage weiter, bis einer dabei ist: der Abhol-Weg soll an jedem Kalendertag
## geprueft werden und nicht nur an den passenden.
func _find_money_mission() -> StringName:
	var today: int = MissionLedger.day_key(Time.get_unix_time_from_system())
	for offset in range(0, 400):
		_missions.refresh_rotation(float(today + offset) * float(MissionLedger.SECONDS_PER_DAY))
		for id in _missions.get_active():
			var data := _missions.get_data(id)
			if data != null and data.condition == AchievementLedger.CONDITION_MONEY:
				return id
	return &""


## Die Ausbau-Vorschau im Gebaeude-Panel: hinter jedem Kennwert, den die
## naechste Stufe aendert, steht sein kuenftiger Wert. Auf der Hoechststufe gibt
## es nichts vorherzusagen, dort verschwindet sie wieder.
func _test_upgrade_preview(building: Building) -> void:
	var data := building.data
	if not data.can_upgrade():
		_check(false, "das Testgebaeude laesst sich ausbauen (fuer die Vorschau)")
		return

	# Das Haus liefert Wohnraum, und der waechst mit der Stufe – also muss genau
	# diese Zeile die Vorschau tragen.
	var next_housing: int = data.population_capacity_at(data.level + 1)
	_check(
		next_housing != data.get_population_capacity(),
		"der Ausbau aendert den Wohnraum (%d -> %d)"
			% [data.get_population_capacity(), next_housing]
	)

	var preview: String = _stat_preview("Wohnraum")
	_check(not preview.is_empty(), "die Wohnraum-Zeile zeigt eine Ausbau-Vorschau")
	_check(
		preview.contains(str(next_housing)),
		"die Vorschau nennt den Wert der naechsten Stufe (ist '%s')" % preview
	)
	_check(
		preview.contains(BuildingPanel.PREVIEW_ARROW),
		"die Vorschau steht als Pfeil hinter dem heutigen Wert (ist '%s')" % preview
	)

	# Auf der Hoechststufe gibt es keine naechste Stufe – und damit auch keine
	# Vorschau mehr.
	var level_before: int = data.level
	data.level = data.effective_max_level()
	_building_panel.refresh()
	_check(
		_stat_preview("Wohnraum").is_empty(),
		"auf der Hoechststufe steht keine Vorschau mehr da"
	)
	data.level = level_before
	_building_panel.refresh()


## Der Vorschau-Text einer Kennwert-Zeile ("→ 18"), leer wenn die Zeile keine
## traegt oder es sie nicht gibt.
func _stat_preview(caption: String) -> String:
	var stats := _building_panel.find_child("Stats", true, false)
	if stats == null:
		return ""
	for row in stats.get_children():
		var label := row.get_child(1) as Label
		if label == null or label.text != caption:
			continue
		var next_label := row.get_node_or_null(^"Next") as Label
		return next_label.text if next_label != null else ""
	return ""
