extends Node
class_name ConstructionLedger
## Die Bauarbeiter des Staates (Epic HT-E33 – Säule "Bauen").
##
## Als Autoload trägt dieser Knoten den Namen `ConstructionManager`; die Klasse
## heißt bewusst anders (`ConstructionLedger`), gleiches Muster wie
## GameState/GameManager.
##
## Eine Bauzeit allein bremst nur den einzelnen Bau – wer genug Geld hat, fängt
## eben zwanzig auf einmal an und wartet einmal. Erst die begrenzte Zahl an
## Bauarbeitern macht daraus eine **Reihenfolge-Entscheidung**: was zuerst?
## Genau das ist der Puzzle-Anteil an der Bremse.
##
## Der Ledger führt bewusst **keine eigene Liste**: er zählt bei Bedarf die
## Gebäude im Grid, an denen gerade gebaut wird. Damit kann sein Stand nie von
## der Welt abweichen, es gibt nichts zu speichern und nichts, was nach einem
## Absturz mitten im Bau hängen bliebe (gleiches Muster wie die Neuableitung der
## Kennwerte in den Fach-Managern).

## Wie viele Bauarbeiter gerade frei sind (`free`) und wie viele es insgesamt
## gibt (`total`). Andockpunkt fürs HUD; feuert nur bei echter Änderung.
signal builders_changed(free: int, total: int)

# Zuletzt gemeldete Zahl belegter Bauarbeiter – damit das Signal nicht bei jedem
# Zellwechsel dasselbe noch einmal sagt.
var _busy: int = -1

@onready var _grid: GridState = get_node("/root/GridManager")


func _ready() -> void:
	# Bauen und Abreißen ändern die Belegung; die Fertigstellung meldet der
	# `BuildController` über `refresh()` – sie ist keine Grid-Änderung.
	_grid.cell_changed.connect(_on_cell_changed)
	refresh()


# --- Bauarbeiter ------------------------------------------------------------

## Wie viele Bauarbeiter der Staat hat. Die Zahl steht bei der Bauzeit-Kurve
## (`BuildTimes.BUILDER_COUNT`), weil beides dieselbe Bremse dosiert.
func total_builders() -> int:
	return BuildTimes.BUILDER_COUNT


## Wie viele gerade gebunden sind: ein Bauarbeiter je Gebäude, an dem gebaut
## wird – Neubau wie Ausbau.
func busy_builders() -> int:
	var busy: int = 0
	for node in _grid.get_all_buildings():
		var building := node as Building
		if building != null and building.is_under_construction():
			busy += 1
	return busy


## Wie viele gerade frei sind (nie negativ).
func free_builders() -> int:
	return maxi(total_builders() - busy_builders(), 0)


## Ist noch ein Bauarbeiter frei? Die Frage, die der `BuildController` vor jedem
## Bauschritt stellt.
func has_free_builder() -> bool:
	return free_builders() > 0


## Zählt neu durch und meldet eine Änderung. Öffentlich, weil eine
## Fertigstellung nichts am Grid ändert – der `BuildController` sagt Bescheid.
func refresh() -> void:
	var busy: int = busy_builders()
	if busy == _busy:
		return
	_busy = busy
	builders_changed.emit(maxi(total_builders() - busy, 0), total_builders())


# --- Zeitraffer --------------------------------------------------------------
# Eine Bauzeit hängt an der **Echtzeit**-Uhr, damit sie auch läuft, während das
# Spiel geschlossen ist (HT-92). Damit wäre sie aber als Einzige im Spiel immun
# gegen einen Zeitraffer: alle Ticks (Einkommen, Zuzug, Wissen) laufen über
# Timer und damit über die skalierte Zeit, ein Bau liefe stur in Echtzeit weiter
# – beim Testen unbrauchbar und im Spiel inkonsistent.
#
# Wie schnell das Spiel gerade läuft, wird hier **gemessen** und nicht geglaubt:
# `delta` ist die skalierte Frame-Zeit, `Time.get_ticks_usec()` die echte. Ihr
# Verhältnis ist der tatsächliche Faktor – egal, wer ihn gesetzt hat
# (`Engine.time_scale`, der Zeitraffer im Godot-Spielfenster, ein Debug-Werkzeug).
# Ein Blick allein auf `Engine.time_scale` hätte den Zeitraffer des Editors
# nicht mitbekommen.
#
# Die Differenz beider Zeiten ist die geschenkte Zeit; um genau die zieht jeder
# laufende Bau vor. Bei halber Geschwindigkeit ist sie negativ und schiebt ihn
# nach hinten – die Rechnung gilt in beide Richtungen.

## Ab dieser Abweichung von der Echtzeit gilt das Spiel als gerafft. Darunter
## bleibt alles unangetastet: gemessene Frame-Zeiten schwanken (Godot glättet
## `delta` zusätzlich), und dieses Rauschen darf sich nicht aufsummieren.
const TIME_SCALE_DEADBAND: float = 0.05

# Echtzeit-Stempel des letzten Frames in Mikrosekunden (monoton, unskaliert).
var _last_real_usec: int = 0


func _process(delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var previous: int = _last_real_usec
	_last_real_usec = now_usec
	if previous <= 0:
		return # erster Frame: es gibt noch keine Spanne zu vergleichen

	var real: float = float(now_usec - previous) / 1_000_000.0
	if real <= 0.0:
		return

	var scale: float = delta / real
	if absf(scale - 1.0) < TIME_SCALE_DEADBAND:
		return

	var extra: float = time_scale_bonus(delta, scale)
	if is_zero_approx(extra):
		return

	for node in _grid.get_all_buildings():
		var building := node as Building
		if building != null and building.is_under_construction():
			building.shift_construction(extra)


## Schließt jeden laufenden Bauschritt sofort ab. Für Tests: eine Bauzeit ließe
## sich sonst nur durch Warten prüfen (gleicher Gedanke wie
## `SkillLedger.complete_due_research()`). Im Spiel ruft das niemand.
func finish_all() -> void:
	for node in _grid.get_all_buildings():
		var building := node as Building
		if building != null and building.is_under_construction():
			building.finish_construction()
	refresh()


func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	refresh()


# --- Reine Helfer (statisch, seiteneffektfrei – unit-testbar) -----------------

## Die Zeit, die ein Frame dem Zeitraffer verdankt: `delta` kommt bereits
## skaliert an, `delta / scale` wäre die echte Zeit – die Differenz ist geschenkt
## und zieht jeden laufenden Bau um genau so viel vor.
##
## Bei einfacher Geschwindigkeit 0, bei halber negativ (der Bau dauert dann in
## Echtzeit doppelt so lange). Eine Geschwindigkeit von 0 oder darunter (Pause)
## verschiebt nichts.
static func time_scale_bonus(delta: float, scale: float) -> float:
	if scale <= 0.0:
		return 0.0
	return delta * (1.0 - 1.0 / scale)
