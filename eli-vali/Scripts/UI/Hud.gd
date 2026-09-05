extends CanvasLayer
class_name GameHud
## Ressourcen-HUD am oberen Bildschirmrand (HT-62, Epic HT-E18).
##
## Die ständig sichtbare Kopfzeile des Spiels: links die beiden Kernressourcen
## (Geld, Bevölkerung) groß und kontrastreich, rechts die Sekundärwerte
## (Staatslevel, Wissen, Zufriedenheit, Staatskapazität) klein und gedämpft, dazu
## die Einstiege in Steuern (HT-69), Skill-Tree (HT-70), Bestenliste (HT-88),
## Erfolge (HT-146), Großprojekte (HT-131) und Aufträge (HT-128). Darunter hängt
## die Raten-Anzeige (`RateStrip`, HT-63).
##
## Die Hierarchie ist Absicht: der Spieler soll im Vorbeischauen Geld und
## Bevölkerung lesen können; alles andere holt er sich, wenn er es sucht.
##
## Seit dem UI-Rework steht **kein Balken** mehr hinter den Werten: jede Kennzahl
## ist eine eigene schwebende Glas-Pille, jede Aktion ein runder Glas-Knopf. Der
## Blick auf den Staat bleibt dadurch frei, und die Kopfzeile wirkt wie die
## Statusleiste einer App statt wie eine Werkzeugleiste.
##
## Neben der Einwohnerzahl steht zusätzlich ein **Test-Knopf**, der jede laufende
## Bauzeit sofort abschließt (`skip_construction_pressed`). Kein Spielinhalt –
## ein Werkzeug, damit sich eine Bauzeit nicht nur durch Warten prüfen lässt.
##
## Das HUD schreibt nichts – es liest den `GameManager` und die Fach-Manager und
## hängt sich an deren `*_changed`-Signale. Werte kommen ausschließlich über
## `UiFormat` in den Text, Farben ausschließlich aus den `UiTokens`.

## Öffnet das Steuer-Panel (HT-69).
signal tax_pressed()

## Öffnet den Skill-Tree (HT-70).
signal skills_pressed()

## Öffnet das Leaderboard-Panel (HT-88).
signal leaderboard_pressed()

## Öffnet das Erfolge-Panel (HT-146).
signal achievements_pressed()

## Öffnet das Großprojekt-Panel (HT-131).
signal wonders_pressed()

## Öffnet das Auftrags-Panel (HT-128).
signal missions_pressed()

## Schließt jeden laufenden Bau sofort ab – **Test-Knopf**, kein Spielinhalt.
## Der Weg über ein Signal statt über einen Griff zum `ConstructionManager` ist
## Absicht: das HUD schreibt nichts (siehe Kopf der Datei), `GameUi` verteilt.
signal skip_construction_pressed()

## Schreibt Testgeld gut – **Test-Knopf**, kein Spielinhalt. Gleicher Weg und
## gleicher Grund wie `skip_construction_pressed`.
signal cheat_money_pressed()

## CanvasLayer-Ebene: über der 3D-Welt, unter Panels (11), Modals (20),
## Skill-Tree (50), Toasts (100) und dem DebugOverlay (128).
const LAYER: int = 10

## Ab diesem Auslastungsgrad wird die Staatskapazität als Warnung eingefärbt.
const CAPACITY_WARN_RATIO: float = 0.9

## Betrag, den der Test-Knopf gutschreibt.
const CHEAT_MONEY: float = 100_000.0

## Sicherheitsabstand des HUD zum Bildschirmrand. Einmal benannt, weil
## `set_right_inset()` ihn mitrechnen muss: der Abstand hält schon einen Teil des
## Randes frei, den die Schublade meldet.
const SCREEN_MARGIN: int = UiTokens.SPACE_MD

const RATE_STRIP_SCENE: PackedScene = preload("res://Scenes/UI/RateStrip.tscn")

var _game_state: GameState
var _population: PopulationRegister
var _rate_strip: RateStrip

var _money_chip: KitStatChip
var _population_chip: KitStatChip
var _level_chip: KitStatChip
var _knowledge_chip: KitStatChip
var _happiness_chip: KitStatChip
var _capacity_chip: KitStatChip
var _builder_chip: KitStatChip

# Test-Knöpfe neben der Einwohnerzahl (siehe `skip_construction_pressed` und
# `cheat_money_pressed`).
var _skip_build_button: KitIconButton
var _cheat_money_button: KitIconButton

var _construction: ConstructionLedger

# Platzhalter rechts neben der Sekundär-Spalte. Seine Breite ist der Rand, den
# die Baukatalog-Schublade gerade belegt (HT-196).
var _right_inset: Control


func _ready() -> void:
	layer = LAYER

	_game_state = get_node("/root/GameManager") as GameState
	_population = get_node("/root/PopulationManager") as PopulationRegister

	_build_ui()
	_connect_signals()
	refresh()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := UiBuild.overlay_root()
	add_child(root)

	var margin := UiBuild.screen_margin(SCREEN_MARGIN)
	root.add_child(margin)

	# Eine Reihe über die volle Breite: links die Kernressourcen, rechts die
	# Sekundärwerte. Beide Spalten hängen oben (SHRINK_BEGIN), der Rest der
	# Fläche bleibt klick-transparent für die Bau-Interaktion.
	var columns := UiBuild.hbox(UiTokens.SPACE_MD)
	margin.add_child(columns)

	columns.add_child(_build_left_column())
	columns.add_child(UiBuild.spacer())
	columns.add_child(_build_right_column())

	# Ganz rechts ein Platzhalter ohne Inhalt: solange er breit ist, rückt die
	# Sekundär-Spalte nach links – siehe `set_right_inset()`.
	_right_inset = Control.new()
	_right_inset.name = "RightInset"
	_right_inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	columns.add_child(_right_inset)


## Hält den rechten Bildschirmrand über `pixels` Breite frei (HT-196): die
## Sekundärwerte und die Einstiege in Steuern, Skill-Tree, Bestenliste und
## Erfolge rücken um genau diesen Betrag nach links.
##
## Der Baukatalog (HT-E48) legt sich als Schublade über das rechte Zehntel des
## Bildschirms und meldet beim Gleiten laufend, wie viel davon er gerade belegt.
## Die Kernressourcen links und die Raten-Anzeige bleiben unberührt – sie stehen
## nicht im Weg und sollen beim Öffnen nicht wandern.
func set_right_inset(pixels: float) -> void:
	if _right_inset == null:
		return
	# Der Sicherheitsabstand des HUD zählt schon zur gemeldeten Breite; nur was
	# darüber hinausgeht, muss die Spalte zusätzlich ausweichen.
	var extra: float = maxf(0.0, pixels - SCREEN_MARGIN)
	_right_inset.custom_minimum_size = Vector2(extra, 0.0)


func _build_left_column() -> VBoxContainer:
	var column := UiBuild.vbox(UiTokens.SPACE_SM)
	column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	column.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN

	# Kein Menüband mehr um die beiden Werte (UI-Rework): jede Kennzahl ist eine
	# eigene Glas-Pille, die für sich über der Welt steht. Zwei Pillen
	# nebeneinander lesen sich schneller als zwei Werte in einem Kasten – und die
	# Welt bleibt zwischen ihnen sichtbar.
	var row := UiBuild.hbox(UiTokens.SPACE_SM)
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(row)

	_money_chip = UiBuild.chip(&"money", "0", true)
	_money_chip.name = "MoneyChip"
	_population_chip = UiBuild.chip(&"population", "0 / 0", true)
	_population_chip.name = "PopulationChip"
	row.add_child(_money_chip)
	row.add_child(_population_chip)

	# Test-Knöpfe: Bauzeiten überspringen und Geld gutschreiben. Bewusst hier
	# oben neben den Kernressourcen und nicht im Debug-Overlay (F3), weil man
	# beim Ausprobieren die Welt im Blick behalten will – sie müssen ohne Umweg
	# erreichbar sein. Kein Spielinhalt; sie stehen darum am Ende der Reihe,
	# hinter den beiden Werten, die wirklich zum Spiel gehören.
	#
	# Der Bau-Knopf ist grau, solange nichts gebaut wird: so sagt er von selbst,
	# ob es gerade etwas zu überspringen gibt. Der Geld-Knopf kann immer.
	_skip_build_button = UiBuild.icon_button(&"builder")
	_skip_build_button.name = "SkipBuildButton"
	_skip_build_button.tooltip_text = "Test: alle Bauzeiten sofort abschließen"
	_skip_build_button.disabled = true
	_skip_build_button.pressed.connect(func() -> void: skip_construction_pressed.emit())
	row.add_child(_skip_build_button)

	_cheat_money_button = UiBuild.icon_button(&"money")
	_cheat_money_button.name = "CheatMoneyButton"
	_cheat_money_button.tooltip_text = "Test: %s Geld gutschreiben" % UiFormat.compact_number(CHEAT_MONEY)
	_cheat_money_button.pressed.connect(func() -> void: cheat_money_pressed.emit())
	row.add_child(_cheat_money_button)

	# Raten-Anzeige (HT-63) direkt unter den Kernressourcen – dieselbe Spalte,
	# damit der Blick nicht springt.
	_rate_strip = RATE_STRIP_SCENE.instantiate()
	_rate_strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(_rate_strip)

	return column


func _build_right_column() -> VBoxContainer:
	var column := UiBuild.vbox(UiTokens.SPACE_SM)
	column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	column.size_flags_horizontal = Control.SIZE_SHRINK_END

	# Auch hier ohne Leiste: vier einzelne Pillen, rechtsbündig.
	var row := UiBuild.hbox(UiTokens.SPACE_SM)
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	row.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(row)

	_level_chip = UiBuild.chip(&"state_level", "1")
	_level_chip.name = "LevelChip"
	_level_chip.set_value_color(UiTokens.COLOR_ACCENT)
	_knowledge_chip = UiBuild.chip(&"knowledge", "0")
	_knowledge_chip.name = "KnowledgeChip"
	_happiness_chip = UiBuild.chip(&"happiness", "0")
	_happiness_chip.name = "HappinessChip"
	_capacity_chip = UiBuild.chip(&"state_capacity", "0 / 0")
	_capacity_chip.name = "CapacityChip"
	# Bauarbeiter (HT-E33): klein neben den anderen Werten, weil er dieselbe Art
	# Auskunft gibt – „wie viel geht gerade noch?". Ohne ihn wäre die Bau-Sperre
	# eine Überraschung statt einer Planungsgröße.
	_builder_chip = UiBuild.chip(&"builder", "0 / 0")
	_builder_chip.name = "BuilderChip"
	_builder_chip.tooltip_text = "Freie Bauarbeiter"
	for chip in [
		_level_chip, _knowledge_chip, _happiness_chip, _capacity_chip, _builder_chip
	]:
		row.add_child(chip)

	var actions := UiBuild.hbox(UiTokens.SPACE_SM)
	actions.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(actions)

	var tax_button := UiBuild.icon_button(&"tax")
	tax_button.tooltip_text = "Steuern"
	tax_button.pressed.connect(func() -> void: tax_pressed.emit())
	actions.add_child(tax_button)

	var skills_button := UiBuild.icon_button(&"skills")
	skills_button.tooltip_text = "Wissen & Skills"
	skills_button.pressed.connect(func() -> void: skills_pressed.emit())
	actions.add_child(skills_button)

	var leaderboard_button := UiBuild.icon_button(&"leaderboard")
	leaderboard_button.tooltip_text = "Bestenliste"
	leaderboard_button.pressed.connect(func() -> void: leaderboard_pressed.emit())
	actions.add_child(leaderboard_button)

	var achievements_button := UiBuild.icon_button(&"achievement")
	achievements_button.tooltip_text = "Erfolge"
	achievements_button.pressed.connect(func() -> void: achievements_pressed.emit())
	actions.add_child(achievements_button)

	var wonders_button := UiBuild.icon_button(&"wonder")
	wonders_button.tooltip_text = "Großprojekte"
	wonders_button.pressed.connect(func() -> void: wonders_pressed.emit())
	actions.add_child(wonders_button)

	# Aufträge (HT-128) stehen als letzter Einstieg in der Reihe: sie sind das
	# Tagesziel und werden am häufigsten geöffnet.
	var missions_button := UiBuild.icon_button(&"check")
	missions_button.name = "MissionsButton"
	missions_button.tooltip_text = "Aufträge"
	missions_button.pressed.connect(func() -> void: missions_pressed.emit())
	actions.add_child(missions_button)

	return column


# --- Verdrahtung -----------------------------------------------------------

func _connect_signals() -> void:
	_game_state.money_changed.connect(_on_money_changed)
	_game_state.population_changed.connect(_on_population_changed)
	_game_state.knowledge_changed.connect(_on_knowledge_changed)
	_game_state.happiness_changed.connect(_on_happiness_changed)
	_game_state.state_level_changed.connect(_on_state_level_changed)
	_game_state.state_capacity_used_changed.connect(_on_state_capacity_changed)
	_game_state.state_capacity_max_changed.connect(_on_state_capacity_changed)
	_population.housing_capacity_changed.connect(_on_housing_capacity_changed)

	_construction = get_node_or_null("/root/ConstructionManager") as ConstructionLedger
	if _construction != null:
		_construction.builders_changed.connect(_on_builders_changed)


## Liest jeden angezeigten Wert einmal frisch aus den Managern. Wird beim Start
## gebraucht, weil das HUD sich erst nach der ersten Berechnung verbindet.
func refresh() -> void:
	_on_money_changed(_game_state.money)
	_update_population()
	_on_knowledge_changed(_game_state.knowledge)
	_on_happiness_changed(_game_state.happiness)
	_on_state_level_changed(_game_state.state_level)
	_on_state_capacity_changed(0)
	if _construction != null:
		_on_builders_changed(_construction.free_builders(), _construction.total_builders())


# --- Werte -----------------------------------------------------------------

## Alle Zahlen im HUD laufen seit HT-147 über `set_number()` statt `set_value()`:
## der Chip kennt dadurch den vorherigen Stand und zählt sichtbar dorthin, statt
## zu springen. Die Schreibweise bleibt hier – jeder Aufruf gibt dem Chip die
## `UiFormat`-Funktion mit, die aus dem laufenden Zwischenwert Text macht.
func _on_money_changed(value: float) -> void:
	_money_chip.set_number(value, _compact)


func _on_population_changed(_value: int) -> void:
	_update_population()


func _on_housing_capacity_changed(_value: int) -> void:
	_update_population()


## Bevölkerung immer als „Einwohner / Wohnraum" – die Lücke dazwischen ist die
## eigentliche Aussage (Zuzug läuft nur, solange Wohnraum frei ist).
func _update_population() -> void:
	var capacity: int = _population.housing_capacity
	# Getickt wird der Einwohnerstand; der Wohnraum dahinter steckt in der
	# Closure und steht sofort. Wächst nur die Kapazität, ändert sich der Text
	# ohne Tick – das ist kein Zuzug, sondern ein Bau.
	_population_chip.set_number(
		float(_game_state.population),
		func(shown: float) -> String: return UiFormat.ratio(shown, capacity)
	)
	if capacity > 0 and _game_state.population >= capacity:
		_population_chip.set_value_color(UiTokens.COLOR_WARNING)
	else:
		_population_chip.clear_value_color()


func _on_knowledge_changed(value: float) -> void:
	_knowledge_chip.set_number(value, _compact)


## Die Zufriedenheit ist die einzige Zahl mit drei Zuständen: unter der
## Stagnationsschwelle steht der Zuzug still (negativ), unter dem Referenzwert
## wächst er gebremst (Warnung), darüber ist alles gut.
func _on_happiness_changed(value: float) -> void:
	_happiness_chip.set_number(
		value, func(shown: float) -> String: return "%.0f" % shown
	)
	if value <= PopulationRegister.HAPPINESS_STAGNATION_THRESHOLD:
		_happiness_chip.set_value_color(UiTokens.COLOR_NEGATIVE)
	elif value < PopulationRegister.HAPPINESS_GROWTH_REFERENCE:
		_happiness_chip.set_value_color(UiTokens.COLOR_WARNING)
	else:
		_happiness_chip.clear_value_color()


## Standard-Schreibweise für die getickten Chips. Als benannte Funktion und
## nicht als Lambda: so entsteht nicht bei jedem Geld-Tick eine neue Closure.
func _compact(value: float) -> String:
	return UiFormat.compact_number(value)


## Das Staatslevel bleibt bewusst beim String-Eingang: es springt um genau eine
## Stufe, und ein Tick von 4 auf 5 wäre keine Bewegung, sondern ein Zucken. Den
## Moment trägt die Zelebrierung (HT-149), nicht die Pille.
## Freie Bauarbeiter als „frei / gesamt" (HT-E33). Keiner mehr frei heißt: es
## lässt sich gerade nichts anfangen – dieselbe Warnfarbe wie bei voller
## Staatskapazität, denn es ist dieselbe Aussage.
func _on_builders_changed(free: int, total: int) -> void:
	_builder_chip.set_value(UiFormat.ratio(free, total))
	if free <= 0:
		_builder_chip.set_value_color(UiTokens.COLOR_WARNING)
	else:
		_builder_chip.clear_value_color()

	# Ein gebundener Bauarbeiter heißt: irgendwo wird gerade gebaut. Genau dann
	# hat der Test-Knopf etwas zu tun.
	if _skip_build_button != null:
		_skip_build_button.disabled = free >= total


func _on_state_level_changed(value: int) -> void:
	_level_chip.set_value(str(value))


## Staatskapazität als „genutzt / maximal". Voll heißt: es lässt sich nichts
## Verbrauchendes mehr bauen – deshalb schon vorher die Warnfarbe.
func _on_state_capacity_changed(_value: int) -> void:
	var used: int = _game_state.state_capacity_used
	var maximum: int = _game_state.state_capacity_max
	_capacity_chip.set_number(
		float(used),
		func(shown: float) -> String: return UiFormat.ratio(shown, maximum)
	)

	if maximum <= 0 or used >= maximum:
		_capacity_chip.set_value_color(UiTokens.COLOR_NEGATIVE)
	elif float(used) / float(maximum) >= CAPACITY_WARN_RATIO:
		_capacity_chip.set_value_color(UiTokens.COLOR_WARNING)
	else:
		_capacity_chip.clear_value_color()
