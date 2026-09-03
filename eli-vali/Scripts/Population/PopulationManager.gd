extends Node
## Autoload-Skelett für die Säule "Bevölkerung".
##
## Zuständig wird später: Zuzug, Wohnkapazität, Aufteilung in Arbeitskräfte.
## Aktuell nur die Signal-Verdrahtung zum GameManager – noch keine Berechnung.
## Kommunikation läuft ausschließlich über Signale, nie über harte Knoten-Pfade.

func _ready() -> void:
	# Der Zuzug wird später über die Zufriedenheit moduliert.
	GameManager.happiness_changed.connect(_on_happiness_changed)


func _on_happiness_changed(_value: float) -> void:
	# TODO(HT-E9): Zuzugsrate anhand der Zufriedenheit anpassen.
	pass
