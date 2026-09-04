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


func _on_cell_changed(_cell: Vector2i, _state: GridState.CellState) -> void:
	refresh()
