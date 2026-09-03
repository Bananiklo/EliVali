extends Node
## Autoload-Skelett für die Säule "Wirtschaft".
##
## Zuständig wird später: Einkommen pro Minute, Steuereinnahmen, Baukosten.
## Aktuell nur die Signal-Verdrahtung zum GameManager – noch keine Berechnung.
## Kommunikation läuft ausschließlich über Signale, nie über harte Knoten-Pfade.

# Der GameState-Singleton (Autoload-Name "GameManager"). Über den /root-Pfad
# geholt, damit der Parser nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")


func _ready() -> void:
	# Die Wirtschaft hängt an Bevölkerung (Arbeitskräfte / Steuerzahler) und am
	# eingestellten Steuersatz.
	_game_state.population_changed.connect(_on_population_changed)
	_game_state.tax_rate_changed.connect(_on_tax_rate_changed)


func _on_population_changed(_value: int) -> void:
	# TODO(HT-E6): Einkommen aus der Bevölkerung neu berechnen.
	pass


func _on_tax_rate_changed(_value: float) -> void:
	# TODO(HT-E8): Steuereinnahmen an den neuen Satz anpassen.
	pass
