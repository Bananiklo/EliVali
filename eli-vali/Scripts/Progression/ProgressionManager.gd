extends Node
## Autoload-Skelett für die Säule "Progression" (Wissen, Staatslevel, Kapazität).
##
## Zuständig wird später: Skill-Tree, Staatslevel-Aufstieg, Kapazitätsprüfung.
## Aktuell nur die Signal-Verdrahtung zum GameManager – noch keine Berechnung.
## Kommunikation läuft ausschließlich über Signale, nie über harte Knoten-Pfade.

# Der GameState-Singleton (Autoload-Name "GameManager").
@onready var _game_state: GameState = get_node("/root/GameManager")


func _ready() -> void:
	# Progression reagiert auf verfügbares Wissen und die Auslastung der
	# Staatskapazität.
	_game_state.knowledge_changed.connect(_on_knowledge_changed)
	_game_state.state_capacity_used_changed.connect(_on_state_capacity_changed)
	_game_state.state_capacity_max_changed.connect(_on_state_capacity_changed)


func _on_knowledge_changed(_value: float) -> void:
	# TODO(HT-E12): Freischaltbare Skills / Aufstiegsbedingungen prüfen.
	pass


func _on_state_capacity_changed(_value: int) -> void:
	# TODO(HT-E13/E15): Staatslevel-Aufstieg anhand der Kapazität prüfen.
	pass
