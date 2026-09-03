extends Node
## Autoload-Skelett für die Säule "Bevölkerung".
##
## Zuständig wird später: Zuzug, Wohnkapazität, Aufteilung in Arbeitskräfte.
## Aktuell nur die Signal-Verdrahtung zum GameManager – noch keine Berechnung.
## Kommunikation läuft ausschließlich über Signale, nie über harte Knoten-Pfade.

# Der GameState-Singleton (Autoload-Name "GameManager").
@onready var _game_state: GameState = get_node("/root/GameManager")


func _ready() -> void:
	# Der Zuzug wird später über die Zufriedenheit moduliert.
	_game_state.happiness_changed.connect(_on_happiness_changed)


func _on_happiness_changed(_value: float) -> void:
	# TODO(HT-E9): Zuzugsrate anhand der Zufriedenheit anpassen.
	pass
