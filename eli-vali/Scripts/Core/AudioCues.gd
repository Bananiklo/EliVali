extends Node
class_name AudioCueBoard
## Die Zuordnung von Spielereignis zu Klang (HT-224; Epics HT-E44 und HT-E50).
##
## Als Autoload heißt dieser Knoten `AudioCues`; die Klasse heißt bewusst anders
## (`AudioCueBoard`) — gleiches Muster wie `Settings`/`SettingsStore`.
##
## **Warum es diese Datei gibt.** Das Ticket verlangt ausdrücklich: „Die Aufrufe
## stehen an den bestehenden Signal-Stellen, nicht verstreut in der UI." Der
## naheliegende Weg wäre, in jeden Button-Handler ein `play_sfx` zu schreiben —
## und genau der endet nach einem halben Jahr damit, dass niemand mehr sagen
## kann, welche Klänge das Spiel eigentlich hat, und dass die Hälfte der
## Ereignisse doppelt klingt, weil zwei Stellen dasselbe auslösen.
##
## Stattdessen: eine Tafel. Hier steht die **vollständige** Liste dessen, was im
## Spiel klingt, und daneben, woran es hängt. Wer einen Klang sucht, sucht in
## einer Datei. Wer einen hinzufügt, fügt eine Zeile hinzu.
##
## **Die Arbeitsteilung dahinter:**
## - `AudioDirector` weiß, *wie* etwas klingt — Bus, Pegel, Stimmen, Entprellung,
##   Budget der Welt-Schleifen. Er kennt kein einziges Spielereignis.
## - `AudioCueBoard` weiß, *wann* etwas klingt. Es kennt keine Klangparameter.
## - Die UI weiß von beidem nichts.
##
## **Vier Andockwege**, weil es vier Arten von Quellen gibt:
##  1. Autoloads (`SkillManager`, `ProgressionManager`, …) — die gibt es beim
##     Start, sie werden in `_ready()` verbunden.
##  2. Die Welt (`BuildController`) — die entsteht mit der Szene und meldet sich
##     über [method register_world] selbst an. Gleiches Muster wie
##     `SaveManager.register_world()`.
##  3. Die Panels — sie melden sich über [method register_panel] aus `GameUi`,
##     der ohnehin einzigen Stelle, an der die UI verdrahtet wird.
##  4. **Jeder Knopf und jeder Regler im Spiel** (HT-205) — automatisch, über
##     `SceneTree.node_added`. Siehe [method _arm_control]: fünfzig Knöpfe
##     einzeln zu verkabeln wäre fünfzig Gelegenheiten, einen zu vergessen.
##
## Ein fehlender Manager ist nie ein Fehler: dann klingt dieses eine Ereignis
## eben nicht. Ton ist Beiwerk und darf nichts anhalten.

# --- Der Katalog (HT-209) ----------------------------------------------------
# Ein `const` je Klang statt loser Zeichenketten: ein Tippfehler fällt so beim
# Parsen auf und nicht erst als stille Warnung im laufenden Spiel. Die Werte
# entsprechen den Dateinamen in `Data/Audio/`.
#
# Darunter stehen vier Tabellen — Einmal-Klänge, Gebäude-Stimmen, angeheftete
# Schleifen, Klangbett —, und in ihnen steht **alles**, was das Spiel an Klang
# kennt, je mit einer Zeile Beschreibung. `Tests/AudioCoverageTest.gd` liest
# genau diese Tabellen: jede Kennung braucht eine Definition, und jede
# Definition braucht eine Kennung. Eine verwaiste Datei fällt damit auf, und ein
# neues Feature kann nicht mehr stumm ins Spiel kommen.

## Gebäude gesetzt (der Moment des Setzens, nicht der Fertigstellung).
const SFX_BUILD_PLACE: StringName = &"build_place"
## Ein Neubau ist fertig geworden.
const SFX_BUILD_DONE: StringName = &"build_done"
## Ein Ausbau ist fertig geworden.
const SFX_UPGRADE_DONE: StringName = &"upgrade_done"
## Gebäude abgerissen.
const SFX_DEMOLISH: StringName = &"demolish"
## Skill gekauft (sofort wirksam).
const SFX_SKILL_BOUGHT: StringName = &"skill_bought"
## Ein Forschungsprojekt hat begonnen.
const SFX_RESEARCH_START: StringName = &"research_start"
## Forschungsprojekt abgelaufen.
const SFX_RESEARCH_DONE: StringName = &"research_done"
## Staatslevel-Aufstieg.
const SFX_LEVEL_UP: StringName = &"level_up"
## Auszeichnung freigeschaltet.
const SFX_ACHIEVEMENT: StringName = &"achievement"
## Neuer Bestwert in einer Rangliste.
const SFX_RECORD: StringName = &"record"
## Ein Weltwunder wurde gesetzt und beginnt zu entstehen.
const SFX_WONDER_START: StringName = &"wonder_start"
## Ein Weltwunder ist fertig — der größte Moment im Spiel.
const SFX_WONDER_DONE: StringName = &"wonder_done"
## Eine Aktion hat nicht stattgefunden.
const SFX_BLOCKED: StringName = &"blocked"
## Ein Panel geht auf.
const SFX_MENU_OPEN: StringName = &"menu_open"
## Ein Panel geht zu.
const SFX_MENU_CLOSE: StringName = &"menu_close"
## Eine Bau-Karte wurde angetippt.
const SFX_CARD_TAP: StringName = &"card_tap"
## Irgendein Knopf im Spiel.
const SFX_UI_TAP: StringName = &"ui_tap"
## Reiter, Filter, Schalter — die leisere Sorte Knopf.
const SFX_UI_TOGGLE: StringName = &"ui_toggle"
## Eine Meldung im Benachrichtigungs-Zentrum.
const SFX_UI_NOTICE: StringName = &"ui_notice"
## Die Auswahl eines Gebäudes wurde aufgehoben.
const SFX_UI_DESELECT: StringName = &"ui_deselect"
## Ein Tipp ist auf eine leere Zelle gegangen.
const SFX_UI_BLIP: StringName = &"ui_blip"

## Der Baustellen-Klang, der am Gebäude hängt (HT-202). Er wird nicht von diesem
## Board ausgelöst, sondern von `Building` selbst — er gehört zu einem Zustand
## und nicht zu einem Ereignis. Er steht trotzdem im Katalog, weil „alle
## Kennungen an einer Stelle" sonst eine Lüge wäre.
const LOOP_CONSTRUCTION: StringName = &"loop_construction"

## Alle Einmal-Klänge mit einer Zeile, wofür sie stehen.
const CATALOG: Dictionary = {
	SFX_BUILD_PLACE: "Gebäude gesetzt – satt und kurz, mit Tonhöhen-Streuung",
	SFX_BUILD_DONE: "Neubau fertig – kurzer, positiver Abschluss",
	SFX_UPGRADE_DONE: "Ausbau fertig – steigt in der Tonhöhe mit der Stufe",
	SFX_DEMOLISH: "Abriss – Planierraupe und Einsturz",
	SFX_SKILL_BOUGHT: "Skill gekauft – hell und freischaltend",
	SFX_RESEARCH_START: "Forschung gestartet – kurzer Anlauf",
	SFX_RESEARCH_DONE: "Forschung fertig – eigener Abschluss",
	SFX_LEVEL_UP: "Staatslevel-Aufstieg – kurze Fanfare",
	SFX_ACHIEVEMENT: "Auszeichnung freigeschaltet",
	SFX_RECORD: "Neuer Bestwert – dezent, leiser als eine Auszeichnung",
	SFX_WONDER_START: "Weltwunder begonnen – tief und anhebend",
	SFX_WONDER_DONE: "Weltwunder fertig – der größte Moment im Spiel",
	SFX_BLOCKED: "Eine Aktion hat nicht stattgefunden – dumpf, nie schrill",
	SFX_MENU_OPEN: "Ein Panel geht auf",
	SFX_MENU_CLOSE: "Ein Panel geht zu",
	SFX_CARD_TAP: "Bau-Karte angetippt",
	SFX_UI_TAP: "Irgendein Knopf – sehr leise, liegt unter allem",
	SFX_UI_TOGGLE: "Reiter, Filter, Schalter – kürzer und leiser als ein Knopf",
	SFX_UI_NOTICE: "Meldung im Benachrichtigungs-Zentrum",
	SFX_UI_DESELECT: "Auswahl aufgehoben",
	SFX_UI_BLIP: "Tipp auf eine leere Zelle",
}

## Die Stimmen der Gebäudetypen (HT-206). Welche davon ein Gebäude bekommt,
## entscheidet `BuildingData.sound_id` — **Daten, kein Code**: hier steht nur,
## welche Stimmen es gibt.
const VOICES: Dictionary = {
	&"building_default": "Gebäude ohne eigene Stimme – neutral",
	&"building_house": "Haus – häusliches Klopfen, warm",
	&"building_office": "Büro – Tastatur und ein Telefonklick",
	&"building_school": "Schule – Pausenhof, zwei Rufe",
	&"building_factory": "Fabrik – Maschinentakt und Zischen",
	&"building_hospital": "Krankenhaus – gedämpftes Piepen",
	&"building_town_hall": "Rathaus – Papier und Stimmen",
	&"building_park": "Großer Park – Blätter und ein Vogel",
	&"building_library": "Große Bibliothek – Seitenblättern in einem stillen Raum",
	&"building_exchange": "Handelsbörse – Ticker und Gemurmel",
}

## Die angehefteten Dauerschleifen (HT-202, HT-208). Sie hängen an einem Ort in
## der Welt und werden nicht von einem Ereignis ausgelöst, sondern von einem
## Zustand: „hier wird gebaut", „hier steht eine Fabrik".
const LOOPS: Dictionary = {
	LOOP_CONSTRUCTION: "Baustelle – Hämmern und Werkzeug, solange gebaut wird",
	&"loop_house": "Wohnhaus in der Landschaft",
	&"loop_office": "Büro in der Landschaft – Tastaturen",
	&"loop_school": "Schule in der Landschaft – Pausenhof",
	&"loop_factory": "Fabrik in der Landschaft – Maschinen",
	&"loop_hospital": "Krankenhaus in der Landschaft – gedämpftes Piepen",
	&"loop_town_hall": "Rathaus in der Landschaft – Stimmen und Papier",
	&"loop_park": "Großer Park in der Landschaft",
	&"loop_library": "Große Bibliothek in der Landschaft",
	&"loop_exchange": "Handelsbörse in der Landschaft",
}

## Das Umgebungs-Klangbett (HT-207). Was davon zu hören ist, entscheidet die
## Einwohnerzahl — siehe `AudioDirector.layers_for_population()`.
const AMBIENCE: Dictionary = {
	&"wind": "Windrauschen – von Anfang an, das Bett unter allem",
	&"birds": "Vogelzwitschern – in unregelmäßigen Abständen",
	&"city": "Stadt – Gemurmel und ferner Verkehr, ab genug Einwohnern",
}

# --- Stufen-Klang (HT-203 / HT-206) ------------------------------------------

## Wie viele Halbtöne der Ausbau-Klang auf der **höchsten** Stufe über dem der
## ersten liegt. Eine Quinte: hörbar höher, ohne dass es nach einem anderen
## Klang klingt.
const UPGRADE_TOP_SEMITONES: float = 7.0

## Wie viele Halbtöne die Stimme eines Gebäudes auf der höchsten Stufe **unter**
## der ersten liegt. Nach unten und nicht nach oben, weil „größer" tiefer klingt:
## eine ausgebaute Fabrik soll voller wirken, nicht piepsiger.
const VOICE_TOP_SEMITONES: float = -2.5

var _audio: AudioDirector

# Welche Forschung in welchem Frame fertig geworden ist. Siehe
# `_on_skill_purchased` – ohne diese zwei Felder klänge eine fertige Forschung
# zweimal.
var _research_id: StringName = &""
var _research_frame: int = -1

# In welchem Frame ein Weltwunder fertig geworden ist. Ohne die Prüfung klänge
# es zweimal: einmal als Weltwunder, einmal als ganz gewöhnlicher fertiger Bau.
var _wonder_frame: int = -1

# Der Knopf-Klang wartet bis zum Ende des Frames — siehe `_flush_ui_tap()`.
var _ui_tap_pending: StringName = &""


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält: von dort kommen
	# Menü-Klänge, und ein angehaltenes Board würde sie schlucken.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_audio = get_node_or_null(^"/root/AudioManager") as AudioDirector
	if _audio == null:
		push_warning("AudioCueBoard: kein AudioManager – das Spiel bleibt stumm.")
		return

	_connect_global_signals()
	_install_ui_layer()


## Verbindet die Ereignisse, deren Quellen Autoloads sind. Dieses Board steht in
## `project.godot` als **letztes** Autoload, damit sie hier alle schon existieren.
func _connect_global_signals() -> void:
	var skills := get_node_or_null(^"/root/SkillManager") as SkillLedger
	if skills != null:
		skills.skill_purchased.connect(_on_skill_purchased)
		skills.research_started.connect(_on_research_started)
		skills.research_completed.connect(_on_research_completed)
		skills.purchase_blocked.connect(_on_purchase_blocked)

	var progression := get_node_or_null(^"/root/ProgressionManager")
	if progression != null and progression.has_signal(&"state_level_up"):
		progression.state_level_up.connect(_on_state_level_up)

	var achievements := get_node_or_null(^"/root/AchievementManager")
	if achievements != null and achievements.has_signal(&"achievement_unlocked"):
		achievements.achievement_unlocked.connect(_on_achievement_unlocked)

	var leaderboard := get_node_or_null(^"/root/LeaderboardManager")
	if leaderboard != null and leaderboard.has_signal(&"new_record"):
		leaderboard.new_record.connect(_on_new_record)

	var wonders := get_node_or_null(^"/root/WonderManager")
	if wonders != null and wonders.has_signal(&"wonder_started"):
		wonders.wonder_started.connect(_on_wonder_started)
		wonders.wonder_completed.connect(_on_wonder_completed)

	# Die Musik hängt an `state_level_changed` und nicht an `state_level_up`:
	# Ersteres feuert auch beim **Laden** eines Spielstands. Ein Staat auf Stufe 8
	# soll sofort nach Stufe 8 klingen und nicht erst nach dem nächsten Aufstieg.
	var game := get_node_or_null(^"/root/GameManager") as GameState
	if game != null:
		game.state_level_changed.connect(_on_state_level_changed)
		# Dasselbe für das Klangbett, nur an der Einwohnerzahl (HT-207): ein
		# geladener Großstaat soll nicht erst nach dem nächsten Zuzug nach Stadt
		# klingen.
		game.population_changed.connect(_on_population_changed)
		_audio.set_music_level(game.state_level, true)
		_audio.set_ambience_population(game.population)

	# Die Panels, die es schon beim Start gibt (die anderen meldet `GameUi` an).
	for path in [^"/root/SkillTree", ^"/root/PauseMenu", ^"/root/MetaPerkPanel"]:
		register_panel(get_node_or_null(path))

	var toast := get_node_or_null(^"/root/Toast") as ToastLayer
	if toast != null:
		toast.notice_shown.connect(_on_notice_shown)

	# Das Klangbett **zuerst**: beide Stapel entstehen auf Arbeitsfäden, und wenn
	# nur einer frei ist, soll der Wind gewinnen. Eine Landschaft ohne Musik ist
	# eine Landschaft; Musik über einer stummen Fläche ist ein Menü.
	_audio.start_ambience()
	_audio.start_music()

	# Die Baustellen-Schleife vorwärmen: sie wird beim allerersten Bau gebraucht,
	# und sie dann erst zu rechnen hieße, dass ausgerechnet der erste Bau des
	# Spielers stumm anfängt.
	_audio.request_loop(LOOP_CONSTRUCTION)


# --- Anmeldung aus der Szene ------------------------------------------------

## Meldet den `BuildController` an. Aufgerufen aus dessen `_ready()` — gleiches
## Muster wie `SaveManager.register_world()`: die Welt kennt den Ton nicht, sie
## sagt nur einmal Bescheid, dass es sie gibt.
func register_world(controller: BuildController) -> void:
	if controller == null:
		return
	controller.building_placed.connect(_on_building_placed)
	controller.building_demolished.connect(_on_building_demolished)
	controller.construction_finished.connect(_on_construction_finished)
	controller.action_blocked.connect(_on_action_blocked)
	controller.selection_changed.connect(_on_selection_changed)
	controller.empty_cell_tapped.connect(_on_empty_cell_tapped)


## Meldet ein Panel an: auf/zu gibt einen Klang.
##
## Über `visibility_changed` und nicht über die einzelnen `toggle()`-Methoden,
## weil ein Panel auf mehreren Wegen zugeht (Knopf, Escape, ein anderes Panel,
## das es verdrängt) — und alle sollen gleich klingen.
##
## Der Sonderfall `building_selected` hängt mit dran, weil der Bau-Katalog das
## einzige Panel ist, in dem einzelne Karten angetippt werden.
##
## `Node` und nicht `Control`, weil die Panels beides sind: die Schublade und
## der Bau-Katalog liegen als `CanvasLayer` über der Welt, die kleineren Blätter
## sind `Control`. Beide kennen `visible` und `visibility_changed` – geprüft wird
## deshalb die Fähigkeit, nicht die Klasse.
func register_panel(panel: Node) -> void:
	if panel == null or not panel.has_signal(&"visibility_changed"):
		return
	# **Mit** `bind`: eine gebundene Callable ist eine andere als die nackte, und
	# ohne den Zusatz meldete die Prüfung immer „nicht verbunden" – das zweite
	# `register_panel` desselben Panels wäre dann ein Fehler in der Konsole und
	# ein doppelter Klang.
	if panel.visibility_changed.is_connected(_on_panel_visibility_changed.bind(panel)):
		return
	panel.visibility_changed.connect(_on_panel_visibility_changed.bind(panel))
	if panel.has_signal(&"building_selected"):
		panel.building_selected.connect(_on_card_tapped)


# --- Die UI-Klangschicht (HT-205) -------------------------------------------

## Hängt sich an **jeden** Knopf und **jeden** Regler des Spiels — den, den es
## schon gibt, und den, den jemand nächstes Jahr baut.
##
## Warum über `node_added` und nicht über das Theme? Weil ein Godot-Theme
## Aussehen beschreibt und kein Verhalten: es gibt keinen Weg, dort ein Signal
## zu verdrahten. Die Alternative wäre, in fünfzig Skripten je eine Zeile
## `pressed.connect(...)` zu schreiben — und der erste neue Knopf, den jemand
## vergisst, macht das Versprechen „keine Interaktion ist mehr stumm" kaputt.
##
## Der Preis ist ein Aufruf je erzeugtem Knoten. Er besteht aus zwei
## Typ-Prüfungen und einem `return`; gemessen an dem, was das Instanziieren eines
## Knotens ohnehin kostet, ist das nichts.
func _install_ui_layer() -> void:
	get_tree().node_added.connect(_arm_control)
	# Was schon steht, nachtragen: `node_added` gilt nur für die Zukunft, und
	# dieses Board ist das letzte Autoload — die anderen stehen längst.
	_arm_branch(get_tree().root)


func _arm_branch(node: Node) -> void:
	_arm_control(node)
	for child in node.get_children():
		_arm_branch(child)


## Verkabelt einen einzelnen Knoten, falls er ein Bedienelement ist.
##
## Drei Regeln, und alle drei stehen im Ticket:
##  - Ein **Umschalter** (Reiter, Filter, Häkchen) klingt leiser und kürzer als
##    ein gewöhnlicher Knopf. `toggle_mode` ist dafür genau das richtige
##    Kriterium: die Reiter und Filter im Skill-Baum sind Umschalter, die
##    Aktionsknöpfe nicht.
##  - Ein **gesperrter** Knopf gibt den einheitlichen Fehl-Klang. Er feuert kein
##    `pressed` — deshalb hängt die Prüfung an `gui_input`, das ein `Control`
##    auch dann noch als Signal ausgibt, wenn der Knopf selbst nicht mehr
##    reagiert.
##  - Ein **Regler** klingt beim Loslassen, nicht bei jedem Pixel.
func _arm_control(node: Node) -> void:
	var button := node as BaseButton
	if button != null:
		# Die Prüfung muss dieselbe **gebundene** Callable nennen wie das
		# Verbinden: `x.bind(a)` ist nicht `x`. Sonst gilt jeder Knopf als
		# unverbunden, und ein Knoten, der den Baum verlässt und wiederkommt,
		# klänge doppelt.
		if not button.pressed.is_connected(_on_button_pressed.bind(button)):
			button.pressed.connect(_on_button_pressed.bind(button))
		if not button.gui_input.is_connected(_on_button_input.bind(button)):
			button.gui_input.connect(_on_button_input.bind(button))
		return

	var slider := node as Slider
	if slider != null and not slider.drag_ended.is_connected(_on_slider_released):
		slider.drag_ended.connect(_on_slider_released)


func _on_button_pressed(button: BaseButton) -> void:
	# **Aufgeschoben**, und das ist der ganze Trick an dieser Schicht: der
	# Knopf-Klang soll nur dann kommen, wenn der Knopf nichts Besseres ausgelöst
	# hat. Ein Knopf, der ein Panel öffnet, hat seinen eigenen Klang; ein Klick
	# davor wäre ein Doppelschlag. Da `visibility_changed` noch im selben Frame
	# feuert, löscht der Panel-Klang das Wartende, bevor es an der Reihe ist.
	_ui_tap_pending = SFX_UI_TOGGLE if button.toggle_mode else SFX_UI_TAP
	_flush_ui_tap.call_deferred()


func _flush_ui_tap() -> void:
	if _ui_tap_pending == &"":
		return
	var id: StringName = _ui_tap_pending
	_ui_tap_pending = &""
	_play(id)


func _on_button_input(event: InputEvent, button: BaseButton) -> void:
	if button.disabled and UiBuild.is_primary_press(event):
		_play(SFX_BLOCKED)


func _on_slider_released(_value_changed: bool) -> void:
	_play(SFX_UI_TAP)


# --- Ereignisse: Bauen (HT-202) ---------------------------------------------

func _on_building_placed(data: BuildingData, _cell: Vector2i) -> void:
	# Ein Weltwunder hat seinen eigenen Anfang (HT-203) und ist kein Haus, das
	# man hinstellt. Den Klang dafür löst `wonder_started` aus.
	if data is WonderData:
		return
	_play(SFX_BUILD_PLACE)


func _on_building_demolished(_data: BuildingData, _cell: Vector2i) -> void:
	_play(SFX_DEMOLISH)


func _on_construction_finished(was_upgrade: bool, building: Building) -> void:
	# Ein fertiges Weltwunder hat sich eine Zeile vorher schon gemeldet
	# (`WonderLedger.complete()` läuft **vor** diesem Signal). Ohne die Prüfung
	# klänge der größte Moment des Spiels zusammen mit dem Klang eines
	# gewöhnlichen fertigen Hauses.
	if _wonder_frame == Engine.get_process_frames():
		return

	if not was_upgrade:
		_play(SFX_BUILD_DONE)
		return

	# Die Stufe ist hörbar (HT-203): der Ausbau auf die Maximalstufe klingt eine
	# Quinte über dem ersten. Ohne Gebäude – etwa aus einem Test – bleibt es bei
	# der Grundstimmung.
	var level: int = 1
	var top: int = 1
	if is_instance_valid(building) and building.data != null:
		level = building.data.level
		top = building.data.effective_max_level()
	_moment(SFX_UPGRADE_DONE, step_semitones(level, top, UPGRADE_TOP_SEMITONES))


func _on_action_blocked(_reason: StringName) -> void:
	# Alle Blockade-Gründe klingen gleich. Der Grund steht im Toast; der Klang
	# beantwortet nur die eine Frage, die sofort zählt: „ist etwas passiert?"
	_play(SFX_BLOCKED)


# --- Ereignisse: Wissen (HT-204) --------------------------------------------

func _on_skill_purchased(id: StringName) -> void:
	# `SkillLedger._complete_research()` feuert **beide** Signale: erst
	# `research_completed`, dann `skill_purchased`. Die Entprellung im Direktor
	# hilft hier nicht — sie greift je id, und das sind zwei verschiedene Klänge.
	# Ohne diese Prüfung klänge eine fertige Forschung als Doppelschlag.
	#
	# Vorrang hat der spezifischere Klang: „fertig geworden" ist etwas anderes
	# als „gerade gekauft", und nur Ersteres ist hier passiert.
	if id == _research_id and _research_frame == Engine.get_process_frames():
		return
	_play(SFX_SKILL_BOUGHT)


func _on_research_started(_id: StringName) -> void:
	_play(SFX_RESEARCH_START)


func _on_research_completed(id: StringName) -> void:
	_research_id = id
	_research_frame = Engine.get_process_frames()
	# Ein Moment und kein Klick: eine fertige Forschung fällt regelmäßig mit
	# einem Staatslevel oder einer Auszeichnung zusammen.
	_moment(SFX_RESEARCH_DONE)


## Der Kauf hat nicht stattgefunden. Derselbe Klang wie eine blockierte
## Platzierung – das Ticket verlangt es ausdrücklich: „der Spieler soll ein Nein
## am Klang erkennen, egal wo im Spiel."
func _on_purchase_blocked(_id: StringName) -> void:
	_play(SFX_BLOCKED)


# --- Ereignisse: Fortschritt (HT-203) ---------------------------------------

func _on_state_level_up(_level: int, _display_name: String) -> void:
	_moment(SFX_LEVEL_UP)


func _on_achievement_unlocked(_id: StringName) -> void:
	_moment(SFX_ACHIEVEMENT)


func _on_new_record(_category: StringName, _value: float) -> void:
	_moment(SFX_RECORD)


func _on_wonder_started(_id: StringName) -> void:
	_moment(SFX_WONDER_START)


func _on_wonder_completed(_id: StringName) -> void:
	_wonder_frame = Engine.get_process_frames()
	_moment(SFX_WONDER_DONE)


# --- Ereignisse: Auswahl und Gebäude-Stimmen (HT-206) -----------------------

## Ein Gebäude wurde ausgewählt – oder die Auswahl aufgehoben.
##
## Genau **ein** Klang je Auswahl: `selection_changed` ist der einzige Weg, auf
## dem eine Auswahl zustande kommt (Tipp in der Welt wie Kontextmenü gehen beide
## durch `select_building_at`). Die Sperrzeit gegen das Stakkato beim schnellen
## Hin- und Herklicken steht in der `SoundData` (`retrigger_seconds`) und nicht
## hier: sie ist eine Eigenschaft des Klangs, keine des Ereignisses.
func _on_selection_changed(building: Building) -> void:
	if building == null:
		_play(SFX_UI_DESELECT)
		return
	if building.data == null:
		return
	# Ein Gebäude im Bau spielt seine Stimme nicht – dort läuft die Baustelle.
	if not building.is_operational():
		return

	_play(
		building.data.voice_sound_id(),
		step_semitones(
			building.data.level, building.data.effective_max_level(), VOICE_TOP_SEMITONES
		)
	)


func _on_empty_cell_tapped(_cell: Vector2i) -> void:
	_play(SFX_UI_BLIP)


# --- Ereignisse: Oberfläche (HT-205) ----------------------------------------

func _on_card_tapped(data: BuildingData) -> void:
	# `null` heißt „Auswahl aufgehoben" (der Katalog nutzt dasselbe Signal, um
	# den Platzier-Modus zu beenden) — das ist kein Antippen einer Karte.
	if data != null:
		_play(SFX_CARD_TAP)


func _on_panel_visibility_changed(panel: Node) -> void:
	_play(SFX_MENU_OPEN if bool(panel.get(&"visible")) else SFX_MENU_CLOSE)


func _on_notice_shown() -> void:
	_play(SFX_UI_NOTICE)


# --- Hintergrund ------------------------------------------------------------

func _on_state_level_changed(value: int) -> void:
	_audio.set_music_level(value)


func _on_population_changed(value: int) -> void:
	_audio.set_ambience_population(value)


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) ---------------

## Der Halbton-Versatz einer Ausbaustufe: `0` auf Stufe 1, `top_semitones` auf
## der höchsten, linear dazwischen.
##
## Warum linear und nicht in Tonleiter-Schritten? Weil die Stufenzahl je
## Gebäudetyp verschieden ist (drei beim einen, sechs beim anderen) und eine
## feste Tonfolge dann bei jedem Typ woanders endete. Linear endet sie überall
## am selben Punkt – und genau das ist die Aussage: „das ist die letzte Stufe".
static func step_semitones(level: int, max_level: int, top_semitones: float) -> float:
	var top: int = maxi(max_level, 1)
	if top <= 1:
		return 0.0
	var step: int = clampi(level, 1, top) - 1
	return top_semitones * float(step) / float(top - 1)


# --- Ausgabe ----------------------------------------------------------------

func _play(id: StringName, semitones: float = 0.0) -> void:
	# Ein Klang, der etwas Bestimmtes bedeutet, hebt den wartenden Knopf-Klang
	# auf: der Knopf hat ja offensichtlich etwas ausgelöst. Siehe
	# `_on_button_pressed()`.
	if id != SFX_UI_TAP and id != SFX_UI_TOGGLE:
		_ui_tap_pending = &""
	if _audio != null:
		_audio.play_sfx(id, semitones)


## Ein **großer** Klang. Anders als [method _play] wartet er, bis der vorige
## Moment vorbei ist – siehe `AudioDirector.play_moment()`.
func _moment(id: StringName, semitones: float = 0.0) -> void:
	_ui_tap_pending = &""
	if _audio != null:
		_audio.play_moment(id, semitones)
