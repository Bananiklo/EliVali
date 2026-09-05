extends Node
class_name AudioCueBoard
## Die Zuordnung von Spielereignis zu Klang (HT-224, Epic HT-E44).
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
## - `AudioDirector` weiß, *wie* etwas klingt — Bus, Pegel, Stimmen, Entprellung.
##   Er kennt kein einziges Spielereignis.
## - `AudioCueBoard` weiß, *wann* etwas klingt. Es kennt keine Klangparameter.
## - Die UI weiß von beidem nichts.
##
## **Drei Andockwege**, weil es drei Arten von Quellen gibt:
##  1. Autoloads (`SkillManager`, `ProgressionManager`, …) — die gibt es beim
##     Start, sie werden in `_ready()` verbunden.
##  2. Die Welt (`BuildController`) — die entsteht mit der Szene und meldet sich
##     über [method register_world] selbst an. Gleiches Muster wie
##     `SaveManager.register_world()`.
##  3. Die Panels — sie melden sich über [method register_panel] aus `GameUi`,
##     der ohnehin einzigen Stelle, an der die UI verdrahtet wird.
##
## Ein fehlender Manager ist nie ein Fehler: dann klingt dieses eine Ereignis
## eben nicht. Ton ist Beiwerk und darf nichts anhalten.

# --- Klang-Schlüssel ---------------------------------------------------------
# Ein `const` je Klang statt loser Zeichenketten: ein Tippfehler fällt so beim
# Parsen auf und nicht erst als stille Warnung im laufenden Spiel. Die Werte
# entsprechen den Dateinamen in `Data/Audio/SFX/`.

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
## Forschungsprojekt abgelaufen.
const SFX_RESEARCH_DONE: StringName = &"research_done"
## Staatslevel-Aufstieg.
const SFX_LEVEL_UP: StringName = &"level_up"
## Auszeichnung freigeschaltet.
const SFX_ACHIEVEMENT: StringName = &"achievement"
## Eine Aktion hat nicht stattgefunden.
const SFX_BLOCKED: StringName = &"blocked"
## Ein Panel geht auf.
const SFX_MENU_OPEN: StringName = &"menu_open"
## Ein Panel geht zu.
const SFX_MENU_CLOSE: StringName = &"menu_close"
## Eine Bau-Karte wurde angetippt.
const SFX_CARD_TAP: StringName = &"card_tap"

## Alle Klänge, die dieses Board auslöst. Die Vollzähligkeits-Prüfung in
## `Tests/AudioTest.gd` liest genau diese Liste — so kann kein Klang im Katalog
## fehlen, ohne dass ein Test rot wird.
const CUES: Array[StringName] = [
	SFX_BUILD_PLACE,
	SFX_BUILD_DONE,
	SFX_UPGRADE_DONE,
	SFX_DEMOLISH,
	SFX_SKILL_BOUGHT,
	SFX_RESEARCH_DONE,
	SFX_LEVEL_UP,
	SFX_ACHIEVEMENT,
	SFX_BLOCKED,
	SFX_MENU_OPEN,
	SFX_MENU_CLOSE,
	SFX_CARD_TAP,
]

var _audio: AudioDirector

# Welche Forschung in welchem Frame fertig geworden ist. Siehe
# `_on_skill_purchased` – ohne diese zwei Felder klänge eine fertige Forschung
# zweimal.
var _research_id: StringName = &""
var _research_frame: int = -1


func _ready() -> void:
	# Weiterlaufen, während das Pause-Menü den Baum anhält: von dort kommen
	# Menü-Klänge, und ein angehaltenes Board würde sie schlucken.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_audio = get_node_or_null(^"/root/AudioManager") as AudioDirector
	if _audio == null:
		push_warning("AudioCueBoard: kein AudioManager – das Spiel bleibt stumm.")
		return

	_connect_global_signals()


## Verbindet die Ereignisse, deren Quellen Autoloads sind. Dieses Board steht in
## `project.godot` als **letztes** Autoload, damit sie hier alle schon existieren.
func _connect_global_signals() -> void:
	var skills := get_node_or_null(^"/root/SkillManager") as SkillLedger
	if skills != null:
		skills.skill_purchased.connect(_on_skill_purchased)
		skills.research_completed.connect(_on_research_completed)

	var progression := get_node_or_null(^"/root/ProgressionManager")
	if progression != null and progression.has_signal(&"state_level_up"):
		progression.state_level_up.connect(_on_state_level_up)

	var achievements := get_node_or_null(^"/root/AchievementManager")
	if achievements != null and achievements.has_signal(&"achievement_unlocked"):
		achievements.achievement_unlocked.connect(_on_achievement_unlocked)

	# Die Musik hängt an `state_level_changed` und nicht an `state_level_up`:
	# Ersteres feuert auch beim **Laden** eines Spielstands. Ein Staat auf Stufe 8
	# soll sofort nach Stufe 8 klingen und nicht erst nach dem nächsten Aufstieg.
	var game := get_node_or_null(^"/root/GameManager") as GameState
	if game != null:
		game.state_level_changed.connect(_on_state_level_changed)
		_audio.set_music_level(game.state_level, true)

	_audio.start_music()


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
	panel.visibility_changed.connect(_on_panel_visibility_changed.bind(panel))
	if panel.has_signal(&"building_selected"):
		panel.building_selected.connect(_on_card_tapped)


# --- Ereignisse -------------------------------------------------------------

func _on_building_placed(_data: BuildingData, _cell: Vector2i) -> void:
	_play(SFX_BUILD_PLACE)


func _on_building_demolished(_data: BuildingData, _cell: Vector2i) -> void:
	_play(SFX_DEMOLISH)


func _on_construction_finished(was_upgrade: bool) -> void:
	_play(SFX_UPGRADE_DONE if was_upgrade else SFX_BUILD_DONE)


func _on_action_blocked(_reason: StringName) -> void:
	# Alle Blockade-Gründe klingen gleich. Der Grund steht im Toast; der Klang
	# beantwortet nur die eine Frage, die sofort zählt: „ist etwas passiert?"
	_play(SFX_BLOCKED)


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


func _on_research_completed(id: StringName) -> void:
	_research_id = id
	_research_frame = Engine.get_process_frames()
	_play(SFX_RESEARCH_DONE)


func _on_state_level_up(_level: int, _display_name: String) -> void:
	_play(SFX_LEVEL_UP)


func _on_achievement_unlocked(_id: StringName) -> void:
	_play(SFX_ACHIEVEMENT)


func _on_card_tapped(data: BuildingData) -> void:
	# `null` heißt „Auswahl aufgehoben" (der Katalog nutzt dasselbe Signal, um
	# den Platzier-Modus zu beenden) — das ist kein Antippen einer Karte.
	if data != null:
		_play(SFX_CARD_TAP)


func _on_panel_visibility_changed(panel: Node) -> void:
	_play(SFX_MENU_OPEN if bool(panel.get(&"visible")) else SFX_MENU_CLOSE)


func _on_state_level_changed(value: int) -> void:
	_audio.set_music_level(value)


# --- Ausgabe ----------------------------------------------------------------

func _play(id: StringName) -> void:
	if _audio != null:
		_audio.play_sfx(id)
