extends SceneTree
## Selbsttest der Bau-Vorschau und des Platzier-Komforts (Epic HT-E39 /
## HT-150 bis HT-154, HT-193 und HT-186).
##
## Ausführen:
##   Godot --headless --script res://Tests/PlacementPreviewTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Zwei Teile:
##  1. reine Helfer ohne Szenenbaum – Einstellungs-Ablage (HT-153),
##     Zustandsfarben und -symbole der Vorschau (HT-151), die
##     Schnellbau-Entscheidung (HT-152), der Nachbarschafts-Satz (HT-154), der
##     Entdeckt-Zustand im GameState und im Spielstand (HT-193).
##  2. die echte `World.tscn`: Vorschau in der Welt, erster Bau deckt einen
##     Gebäudetyp auf, die Wirkungs-Vorschau rechnet mit der Nachbarschaft.
##
## Die 3D-Ansicht der Bau-Karten (HT-193) lässt sich hier nur bis zur Grenze
## prüfen: `--headless` hat keinen Renderer, also fällt jede Karte auf ihr flaches
## Icon zurück. Geprüft wird deshalb, dass genau das passiert (und nichts
## abstürzt) – das Bild selbst gehört in den Screenshot unter
## `Docs/Screenshots/HT-193/`.

const WORLD_SCENE: String = "res://Scenes/World/World.tscn"

# Freie Zellen im Start-Bauland (HT-112), weit weg vom Rathaus (das mittig 2×2
# belegt) und dicht genug beieinander, um Nachbarn zu sein (8er-Nachbarschaft).
const FREE_CELL: Vector2i = Vector2i(4, 4)
const NEIGHBOUR_CELL: Vector2i = Vector2i(5, 4)
const FAR_CELL: Vector2i = Vector2i(4, 11)
const TOWN_HALL_CELL: Vector2i = Vector2i(9, 9)

var _failures: int = 0
var _frames: int = 0

var _world: Node3D
var _controller: BuildController
var _build_catalog: BuildCatalogUI
var _placement_bar: PlacementBar
var _game_state: GameState
var _grid: GridState
var _registry: BuildingCatalog


func _initialize() -> void:
	_test_settings_store()
	_test_ghost_status_mapping()
	_test_quick_build_decision()
	_test_synergy_text()
	_test_rejection_text()
	_test_thumbnail_keys()
	_test_discovery_state()
	_test_save_payload()

	_world = (load(WORLD_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false # ein paar Runden für `_ready` und die aufgeschobenen Aufrufe

	_collect_nodes()
	if _controller != null:
		_test_ghost_in_world()
		_test_first_build_reveals()
		_test_impact_preview()
		_test_rejection_hint()
		_test_quick_build_setting()

	if _failures == 0:
		print("PlacementPreviewTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("PlacementPreviewTest: %d Fehler." % _failures)
		quit(1)
	return true


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


func _check_text(actual: String, expected: String, message: String) -> void:
	_check(actual == expected, "%s (erwartet '%s', ist '%s')" % [message, expected, actual])


# --- Teil 1: reine Helfer ---------------------------------------------------

## Die Einstellungs-Ablage (HT-153) ist erweiterbar und verzeiht kaputte Dateien:
## fehlende Schlüssel bekommen ihren Standard, unbekannte bleiben stehen.
func _test_settings_store() -> void:
	var defaults: Dictionary = SettingsStore.defaults()
	_check(
		defaults.has(String(SettingsStore.KEY_QUICK_BUILD)),
		"Schnellbau steht in den Voreinstellungen"
	)
	_check(
		defaults[String(SettingsStore.KEY_QUICK_BUILD)] == false,
		"Schnellbau ist voreingestellt aus"
	)

	var merged: Dictionary = SettingsStore.merge_with_defaults({})
	_check(
		merged.size() == defaults.size(),
		"leere Datei -> alle Voreinstellungen"
	)

	merged = SettingsStore.merge_with_defaults({String(SettingsStore.KEY_QUICK_BUILD): true})
	_check(
		merged[String(SettingsStore.KEY_QUICK_BUILD)] == true,
		"gespeicherter Wert schlaegt die Voreinstellung"
	)
	_check(
		merged.has(String(SettingsStore.KEY_REDUCE_MOTION)),
		"fehlender Schluessel bekommt seine Voreinstellung"
	)

	# Eine Einstellung aus einer neueren Version darf nicht verloren gehen –
	# sonst würde ein Versionswechsel hin und zurück sie stillschweigend löschen.
	merged = SettingsStore.merge_with_defaults({"kuenftige_option": 42})
	_check(merged.get("kuenftige_option") == 42, "unbekannter Schluessel bleibt erhalten")

	# Kaputte Datei = keine Datei, kein Fehler.
	_check(SettingsStore.decode("").is_empty(), "leerer Text -> leere Einstellungen")
	_check(SettingsStore.decode("{ kaputt").is_empty(), "kaputtes JSON -> leere Einstellungen")
	_check(SettingsStore.decode("[1,2,3]").is_empty(), "JSON-Array ist kein Einstellungs-Objekt")

	var round_trip: Dictionary = SettingsStore.decode(
		SettingsStore.encode({String(SettingsStore.KEY_QUICK_BUILD): true})
	)
	_check(
		round_trip.get(String(SettingsStore.KEY_QUICK_BUILD)) == true,
		"Einstellungen ueberstehen Schreiben und Lesen"
	)


## Jeder Platzier-Zustand hat seine Farbe und – wo es etwas zu erklären gibt –
## sein Symbol (HT-151). Das Symbol ist die Rückfallebene für alle, die Rot und
## Grün nicht unterscheiden können.
func _test_ghost_status_mapping() -> void:
	_check(
		PlacementGhost.color_for_status(BuildController.PLACEMENT_OK).is_equal_approx(UiTokens.COLOR_ACCENT),
		"bereit -> Akzentfarbe"
	)
	_check(
		PlacementGhost.color_for_status(BuildController.PLACEMENT_OCCUPIED).is_equal_approx(UiTokens.COLOR_NEGATIVE),
		"belegt -> Negativfarbe"
	)
	_check(
		PlacementGhost.color_for_status(BuildController.PLACEMENT_NO_MONEY).is_equal_approx(UiTokens.COLOR_WARNING),
		"kein Geld -> Warnfarbe"
	)
	_check(
		not PlacementGhost.color_for_status(BuildController.PLACEMENT_OK).is_equal_approx(
			PlacementGhost.color_for_status(BuildController.PLACEMENT_OCCUPIED)
		),
		"geht und geht-nicht sind verschiedene Farben"
	)

	_check(
		PlacementGhost.icon_for_status(BuildController.PLACEMENT_LOCKED) == &"lock",
		"gesperrt -> Schloss"
	)
	_check(
		PlacementGhost.icon_for_status(BuildController.PLACEMENT_NO_MONEY) == &"money",
		"kein Geld -> Muenze"
	)
	_check(
		PlacementGhost.icon_for_status(BuildController.PLACEMENT_NO_CAPACITY) == &"state_capacity",
		"keine Kapazitaet -> Kapazitaets-Symbol"
	)
	_check(
		PlacementGhost.icon_for_status(BuildController.PLACEMENT_OK).is_empty(),
		"bereit braucht kein Symbol"
	)
	_check(
		PlacementGhost.icon_for_status(BuildController.PLACEMENT_NO_TARGET).is_empty(),
		"ohne Ziel gibt es nichts zu erklaeren"
	)


## Der Schnellbau (HT-152) baut nur auf einer gültigen Zelle – jeder andere
## Zustand bleibt folgenlos, damit ein danebengegangener Tipp nichts kostet.
func _test_quick_build_decision() -> void:
	_check(
		BuildController.should_build_immediately(true, BuildController.PLACEMENT_OK),
		"Schnellbau an + gueltige Zelle -> sofort bauen"
	)
	_check(
		not BuildController.should_build_immediately(true, BuildController.PLACEMENT_OCCUPIED),
		"Schnellbau an + belegte Zelle -> nicht bauen"
	)
	_check(
		not BuildController.should_build_immediately(true, BuildController.PLACEMENT_NO_MONEY),
		"Schnellbau an + kein Geld -> nicht bauen"
	)
	_check(
		not BuildController.should_build_immediately(false, BuildController.PLACEMENT_OK),
		"Schnellbau aus -> erst bestaetigen"
	)


## Der Nachbarschafts-Anteil steht als eigener Satz da – und ein negativer
## Beitrag genauso deutlich wie ein positiver (HT-154).
func _test_synergy_text() -> void:
	_check(
		PlacementBar.synergy_text(0.0, 0.0).is_empty(),
		"ohne Nachbarschafts-Wirkung kein Satz"
	)
	var positive: String = PlacementBar.synergy_text(3.0, 0.0)
	_check(
		positive.contains("+3") and positive.contains("Nachbarschaft"),
		"positiver Beitrag wird als Nachbarschaft ausgewiesen (ist '%s')" % positive
	)
	var negative: String = PlacementBar.synergy_text(-5.0, 0.0)
	_check(
		negative.contains("-5"),
		"negativer Beitrag steht mit Vorzeichen da (ist '%s')" % negative
	)
	var both: String = PlacementBar.synergy_text(3.0, 2.0)
	_check(
		both.contains("Zufriedenheit") and both.contains("Einkommen"),
		"beide Wirkungen stehen im selben Satz (ist '%s')" % both
	)


## Der Grund für einen abgeprallten Bau-Versuch steht als Klartext da – und wo
## eine Zahl dazugehört, nennt er sie (HT-186).
func _test_rejection_text() -> void:
	_check_text(
		GameUi.rejection_text(BuildController.PLACEMENT_OCCUPIED, {"blocker": "Haus"}),
		"Belegt: Haus",
		"belegt nennt, was im Weg steht"
	)
	_check_text(
		GameUi.rejection_text(BuildController.PLACEMENT_OCCUPIED, {}),
		"Dieses Feld ist belegt",
		"ohne bekannten Blocker bleibt der Satz allgemein"
	)
	var locked: String = GameUi.rejection_text(
		BuildController.PLACEMENT_LOCKED, {"level": 4}
	)
	_check(
		locked.contains("4"),
		"gesperrt nennt das benoetigte Staatslevel (ist '%s')" % locked
	)
	_check_text(
		GameUi.rejection_text(BuildController.PLACEMENT_LOCKED, {"unlock_text": "3 Schulen"}),
		"Noch gesperrt: 3 Schulen",
		"ein Grossprojekt nennt seine eigene Bedingung"
	)
	var money: String = GameUi.rejection_text(
		BuildController.PLACEMENT_NO_MONEY, {"missing": 250.0}
	)
	_check(
		money.contains("250"),
		"kein Geld nennt den Fehlbetrag (ist '%s')" % money
	)
	var capacity: String = GameUi.rejection_text(
		BuildController.PLACEMENT_NO_CAPACITY, {"missing": 7}
	)
	_check(
		capacity.contains("7"),
		"keine Kapazitaet nennt den Fehlbetrag (ist '%s')" % capacity
	)
	var builders: String = GameUi.rejection_text(
		BuildController.PLACEMENT_NO_BUILDER, {"builders": BuildTimes.BUILDER_COUNT}
	)
	_check(
		builders.contains(str(BuildTimes.BUILDER_COUNT)),
		"kein Bauarbeiter nennt ihre Zahl (ist '%s')" % builders
	)


## Silhouette und volle Ansicht sind zwei verschiedene Bilder desselben Gebäudes
## (HT-193) – sonst würde der Freischalt-Moment am Cache scheitern.
func _test_thumbnail_keys() -> void:
	_check(
		BuildingThumbnail.cache_key(&"house", true) != BuildingThumbnail.cache_key(&"house", false),
		"Silhouette und Ansicht haben verschiedene Cache-Schluessel"
	)
	_check(
		BuildingThumbnail.cache_key(&"house", false) != BuildingThumbnail.cache_key(&"office", false),
		"verschiedene Gebaeude haben verschiedene Cache-Schluessel"
	)
	# Ohne Renderer wird gar nicht erst ein Viewport aufgemacht.
	_check(not BuildingThumbnail.can_render(), "headless rendert keine Ansicht")
	_check(
		BuildingThumbnail.get_cached(&"house", false) == null,
		"ohne Render gibt es nichts im Cache"
	)


## Der Entdeckt-Zustand (HT-193) merkt sich jeden Typ genau einmal, meldet nur
## den ersten Bau und wird von „Neues Spiel" geleert.
func _test_discovery_state() -> void:
	var state := GameState.new()

	_check(not state.is_building_discovered(&"house"), "frischer Staat kennt kein Haus")

	var seen: Array[StringName] = []
	state.building_discovered.connect(func(id: StringName) -> void: seen.append(id))

	_check(state.discover_building(&"house"), "erster Bau meldet die Entdeckung")
	_check(state.is_building_discovered(&"house"), "danach gilt der Typ als entdeckt")
	_check(not state.discover_building(&"house"), "der zweite Bau meldet nichts mehr")
	_check(seen.size() == 1, "das Signal feuert genau einmal je Typ")

	_check(not state.discover_building(&""), "eine leere id ist kein Gebaeudetyp")

	state.discover_building(&"school")
	var ids: Array = state.get_discovered_buildings()
	_check(ids.size() == 2 and ids.has("house") and ids.has("school"), "alle Typen kommen als Liste zurueck")

	# Wiederherstellen ersetzt den Stand vollständig und feiert nichts.
	state.set_discovered_buildings(["factory"])
	_check(
		state.is_building_discovered(&"factory") and not state.is_building_discovered(&"house"),
		"Wiederherstellen ersetzt den bisherigen Stand"
	)
	_check(seen.size() == 2, "Wiederherstellen feuert kein Entdeckt-Signal")

	state.reset_state()
	_check(
		not state.is_building_discovered(&"factory"),
		"'Neues Spiel' setzt die Sammlung zurueck"
	)

	state.free()


## Der Spielstand trägt die entdeckten Typen (HT-193) – und ein Spielstand ohne
## das Feld bleibt lesbar.
func _test_save_payload() -> void:
	var payload: Dictionary = SaveLedger.build_payload(
		{}, [], [], {}, 0.0, [], {}, ["house", "school"]
	)
	_check(payload.has("discovered"), "der Spielstand hat ein Feld fuer die Entdeckungen")
	_check(
		(payload["discovered"] as Array).has("house"),
		"die entdeckten Typen stehen im Spielstand"
	)

	var round_trip: Dictionary = SaveLedger.decode_payload(SaveLedger.encode_payload(payload))
	_check(
		(round_trip.get("discovered", []) as Array).size() == 2,
		"die Entdeckungen ueberstehen Schreiben und Lesen"
	)

	# Ein Spielstand vor HT-193 kennt das Feld nicht – und muss trotzdem laden.
	var legacy: Dictionary = SaveLedger.build_payload({}, [], [], {}, 0.0)
	legacy.erase("discovered")
	_check(not legacy.has("discovered"), "Alt-Spielstand ohne Entdeckungen ist vorstellbar")
	_check(
		SaveLedger.decode_payload(SaveLedger.encode_payload(legacy)).has("game"),
		"Alt-Spielstand bleibt lesbar"
	)


# --- Teil 2: die echte Welt -------------------------------------------------

func _collect_nodes() -> void:
	_controller = _world.get_node("BuildController") as BuildController
	var ui := _world.get_node("GameUi")
	_build_catalog = ui.get_node("BuildCatalog") as BuildCatalogUI
	_placement_bar = ui.get_node("PlacementBar") as PlacementBar
	_game_state = root.get_node("GameManager") as GameState
	_grid = root.get_node("GridManager") as GridState
	_registry = root.get_node("BuildingRegistry") as BuildingCatalog

	_check(_controller != null, "BuildController in der Welt")
	_check(_build_catalog != null and _placement_bar != null, "Baukatalog und Platzier-Leiste in der GameUi")


func _ghost() -> PlacementGhost:
	return _controller.find_child("PlacementGhost", true, false) as PlacementGhost


## Die Vorschau (HT-150) steht erst im Platzier-Modus da, sitzt auf der Zielzelle
## und verschwindet beim Abbrechen. Die alten Marker gibt es nicht mehr.
func _test_ghost_in_world() -> void:
	var ghost := _ghost()
	_check(ghost != null, "die Platzier-Vorschau haengt am BuildController")
	if ghost == null:
		return

	_check(
		_controller.find_child("HoverMarker", true, false) == null
		and _controller.find_child("TargetMarker", true, false) == null,
		"kein doppeltes Markierungs-System mehr (HT-151)"
	)

	_check(not ghost.visible, "ohne Platzier-Modus ist die Vorschau unsichtbar")

	_game_state.money = 50000.0
	var house: BuildingData = _registry.get_data(&"house")
	_controller.start_placement(house)
	_check(ghost.get_data() == house, "die Vorschau zeigt den gewaehlten Gebaeudetyp")
	_check(
		ghost.is_silhouette(),
		"ein noch nie gebauter Typ ist eine schwarze Silhouette (HT-193)"
	)

	_controller.set_target_cell(FREE_CELL)
	_check(ghost.visible, "mit Zielzelle steht die Vorschau in der Welt")
	_check(
		ghost.global_position.is_equal_approx(GridState.cell_to_world(FREE_CELL)),
		"die Vorschau sitzt genau auf der Zielzelle"
	)

	# Außerhalb des Grids gibt es nichts vorzuschauen.
	_controller.set_target_cell(GridState.INVALID_CELL)
	_check(not ghost.visible, "ausserhalb des Grids ist die Vorschau unsichtbar")

	# Ein Kartenwechsel tauscht das Modell, ohne die Vorschau abzuräumen.
	_controller.set_target_cell(FREE_CELL)
	var school: BuildingData = _registry.get_data(&"school")
	_controller.start_placement(school)
	_controller.set_target_cell(FREE_CELL)
	_check(ghost.get_data() == school, "ein Kartenwechsel tauscht die Vorschau")
	_check(ghost.visible, "die Vorschau bleibt dabei sichtbar")

	_controller.cancel_placement()
	_check(not ghost.visible, "Abbrechen raeumt die Vorschau ab")
	_check(ghost.get_data() == null, "nach dem Abbrechen zeigt die Vorschau nichts mehr")


## Der erste tatsächliche Bau eines Typs schaltet seine Ansicht frei – nicht das
## Auswählen der Karte und nicht das Staatslevel (HT-193).
func _test_first_build_reveals() -> void:
	var house: BuildingData = _registry.get_data(&"house")
	var card := _build_catalog.find_child("Card_house", true, false) as BuildCard

	_check(
		_game_state.is_building_discovered(&"town_hall"),
		"das Rathaus ist von Beginn an entdeckt"
	)
	_check(
		not _game_state.is_building_discovered(&"house"),
		"ein noch nie gebauter Typ ist unentdeckt"
	)
	_check(card != null and not card.is_discovered(), "die Karte weiss das auch")

	_game_state.money = 50000.0
	_controller.start_placement(house)
	_controller.set_target_cell(FREE_CELL)
	_check(
		not _game_state.is_building_discovered(&"house"),
		"der Platzier-Modus allein entdeckt nichts"
	)

	_check(_controller.confirm_placement(), "das Haus laesst sich bauen")
	_check(
		_game_state.is_building_discovered(&"house"),
		"der erste Bau schaltet den Typ frei"
	)
	_check(card != null and card.is_discovered(), "die Karte deckt ihre Ansicht auf")
	_check(
		not _ghost().is_silhouette(),
		"auch die Vorschau zeigt den Typ danach nicht mehr als Silhouette"
	)

	# Entdeckt bleibt entdeckt: ein Abriss nimmt die Freischaltung nicht zurück.
	_controller.cancel_placement()
	_controller.select_building_at(FREE_CELL)
	_check(_controller.demolish_selected(), "das Haus laesst sich wieder abreissen")
	_check(
		_game_state.is_building_discovered(&"house"),
		"ein Abriss nimmt die Freischaltung nicht zurueck"
	)


## Die Wirkungs-Vorschau (HT-154) rechnet die Nachbarschaft *dieser* Zelle ein und
## nutzt dafür die vorhandenen Regeln.
func _test_impact_preview() -> void:
	_game_state.money = 50000.0
	var school: BuildingData = _registry.get_data(&"school")
	var house: BuildingData = _registry.get_data(&"house")

	# Ein Haus weit weg von allem: nur sein eigener Beitrag.
	_controller.start_placement(house)
	_controller.set_target_cell(FAR_CELL)
	var alone: Dictionary = _controller.get_placement_impact()
	_check(bool(alone.get("valid", false)), "auf einer freien Zelle gibt es eine Wirkung zu zeigen")
	_check(
		int(alone.get("housing", 0)) == house.get_population_capacity(),
		"der Wohnraum kommt aus der Gebaeude-Resource"
	)
	_check(
		is_zero_approx(float(alone.get("synergy_happiness", 0.0))),
		"ohne Nachbarn gibt es keinen Nachbarschafts-Beitrag"
	)

	# Auf einer belegten Zelle gibt es nichts zu versprechen.
	_controller.set_target_cell(TOWN_HALL_CELL)
	_check(
		not bool(_controller.get_placement_impact().get("valid", false)),
		"auf einer belegten Zelle gibt es keine Wirkung"
	)

	# Eine Schule neben das Haus: die Regel `house_school` hebt die Zufriedenheit.
	_controller.start_placement(house)
	_controller.set_target_cell(FREE_CELL)
	_check(_controller.confirm_placement(), "Haus fuer den Nachbarschafts-Test gebaut")
	# Eine Baustelle ist noch kein Nachbar (HT-E33) – erst das fertige Haus
	# bildet ein Synergie-Paar. Im Test auf Zuruf statt nach 30 Sekunden.
	var construction := root.get_node_or_null("ConstructionManager") as ConstructionLedger
	if construction != null:
		construction.finish_all()

	_controller.start_placement(school)
	_controller.set_target_cell(NEIGHBOUR_CELL)
	var beside: Dictionary = _controller.get_placement_impact()
	var synergy := root.get_node("SynergyRegistry") as SynergyCatalog
	var expected: float = synergy.sum_effect_for_pairs([[&"school", &"house"]], &"happiness")
	_check(
		is_equal_approx(float(beside.get("synergy_happiness", 0.0)), expected),
		"der Nachbarschafts-Beitrag stammt aus den Synergie-Regeln (erwartet %.1f, ist %.1f)"
		% [expected, float(beside.get("synergy_happiness", 0.0))]
	)
	_check(expected > 0.0, "Schule neben Wohnen ist eine positive Regel")

	# Die Anzeige zieht mit: die Leiste zeigt den Beitrag als Nachbarschaft aus.
	var synergy_label := _placement_bar.find_child("Synergy", true, false) as Label
	_check(synergy_label != null, "die Platzier-Leiste hat eine Nachbarschafts-Zeile")
	if synergy_label != null:
		_placement_bar.set_impact(beside)
		_check(
			synergy_label.text.contains("Nachbarschaft"),
			"die Nachbarschafts-Zeile weist den Beitrag aus (ist '%s')" % synergy_label.text
		)

	_controller.cancel_placement()


## Ein abgeprallter Bau-Versuch erklärt sich an der Zelle (HT-186): mit Grund,
## mit Fehlbetrag, mit einem kurzen Aufleuchten dessen, was im Weg steht – und
## höchstens einmal, egal wie oft der Finger tippt.
func _test_rejection_hint() -> void:
	var floating := _world.get_node("GameUi").get_node("FloatingText") as FloatingTextLayer
	_check(floating != null, "die Text-Schicht haengt in der GameUi")

	var seen: Array[Dictionary] = []
	var record := func(_position: Vector3, status: StringName, detail: Dictionary) -> void:
		seen.append({"status": status, "detail": detail})
	_controller.placement_rejected.connect(record)

	# Auf FREE_CELL steht seit dem Nachbarschafts-Test ein fertiges Haus.
	var blocker := _grid.get_building(FREE_CELL) as Building
	_check(blocker != null, "auf der belegten Zelle steht ein Gebaeude")

	_game_state.money = 50000.0
	_controller.start_placement(_registry.get_data(&"house"))
	_controller.set_target_cell(FREE_CELL)
	_check(not _controller.confirm_placement(), "auf einer belegten Zelle wird nicht gebaut")
	_check(seen.size() == 1, "der Fehlversuch meldet genau einen Grund")
	if not seen.is_empty():
		_check(
			StringName(seen[0]["status"]) == BuildController.PLACEMENT_OCCUPIED,
			"der gemeldete Grund ist 'belegt'"
		)
		_check_text(
			String((seen[0]["detail"] as Dictionary).get("blocker", "")),
			"Haus",
			"der Grund nennt das Gebaeude, das im Weg steht"
		)
	_check(
		blocker == null or blocker.is_flashing_blocked(),
		"das Gebaeude im Weg leuchtet kurz auf"
	)

	# Zweiter Versuch im selben Augenblick: derselbe Wunsch, dieselbe Antwort –
	# keine zweite Meldung (Sperre `REJECT_REPEAT_SECONDS`).
	_check(not _controller.confirm_placement(), "der zweite Versuch scheitert genauso")
	_check(seen.size() == 1, "ein schneller zweiter Versuch erzeugt keine zweite Meldung")
	_check(
		floating == null or floating.get_slot_count(GameUi.REJECT_SLOT) <= 1,
		"es steht hoechstens ein Hinweis dieser Sorte im Bild"
	)

	# Anderer Grund, andere Zelle: der Fehlbetrag steht im Detail.
	var house: BuildingData = _registry.get_data(&"house")
	_game_state.money = 0.0
	_controller.set_target_cell(FAR_CELL)
	_check(not _controller.confirm_placement(), "ohne Geld wird nicht gebaut")
	_check(seen.size() == 2, "ein anderer Grund an einer anderen Zelle meldet sich")
	if seen.size() >= 2:
		_check(
			StringName(seen[1]["status"]) == BuildController.PLACEMENT_NO_MONEY,
			"der gemeldete Grund ist 'kein Geld'"
		)
		_check(
			is_equal_approx(
				float((seen[1]["detail"] as Dictionary).get("missing", 0.0)),
				BuildingCosts.build_cost(house)
			),
			"ohne einen Cent fehlen genau die Baukosten"
		)

	_controller.placement_rejected.disconnect(record)
	_controller.cancel_placement()
	_game_state.money = 50000.0


## Der Schnellbau-Schalter (HT-152) hängt an den Einstellungen (HT-153) und
## verwirft beim Umschalten keine gewählte Zielzelle.
func _test_quick_build_setting() -> void:
	var settings := root.get_node_or_null("Settings") as SettingsStore
	_check(settings != null, "das Settings-Autoload ist registriert")
	if settings == null:
		return

	var toggle := _placement_bar.find_child("QuickBuildToggle", true, false) as CheckButton
	_check(toggle != null, "die Platzier-Leiste hat einen Schnellbau-Schalter")
	_check(
		toggle == null or toggle.custom_minimum_size.y >= UiTokens.TOUCH_MIN,
		"der Schalter ist fingertauglich gross"
	)

	var before: bool = settings.get_bool(SettingsStore.KEY_QUICK_BUILD)

	_game_state.money = 50000.0
	_controller.start_placement(_registry.get_data(&"office"))
	_controller.set_target_cell(FAR_CELL)

	# Die Einstellung ist eine Quelle der Wahrheit: wer sie schreibt, erreicht
	# auch den Controller – egal ob das die Platzier-Leiste oder das Pause-Menue
	# war.
	settings.set_value(SettingsStore.KEY_QUICK_BUILD, true)
	_check(_controller.is_quick_build(), "eine Aenderung an den Einstellungen erreicht den Controller")

	# Umschalten mitten im Platzieren darf die Zielzelle nicht verwerfen.
	_check(
		_controller.get_target_cell() == FAR_CELL,
		"das Umschalten verwirft die gewaehlte Zielzelle nicht"
	)

	settings.set_value(SettingsStore.KEY_QUICK_BUILD, false)
	_check(not _controller.is_quick_build(), "das Ausschalten kommt genauso an")

	settings.set_value(SettingsStore.KEY_QUICK_BUILD, before)
	_controller.cancel_placement()
