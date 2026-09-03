extends Node
class_name EconomyLedger
## Fach-Manager der Säule "Wirtschaft" (Autoload-Name "EconomyManager").
##
## Verantwortlich für den Geld-Kreislauf (HT-E6). Aktuell: die Kauf-/
## Erstattungs-API (`can_afford`, `spend`, `earn`) – der einzige Schreiber von
## `GameManager.money` außerhalb von Debug-Werkzeugen.
##
## Die Klasse heißt bewusst anders als der Autoload (gleiches Muster wie
## GameState/GameManager), damit andere Systeme sie typisiert über
## `get_node("/root/EconomyManager") as EconomyLedger` ansprechen können, ohne
## beim Parsen von der Autoload-Reihenfolge abzuhängen.

# Der GameState-Singleton (Autoload-Name "GameManager"). Über den /root-Pfad
# geholt, damit der Parser nicht von der Autoload-Reihenfolge abhängt.
@onready var _game_state: GameState = get_node("/root/GameManager")


# --- Kauf- / Erstattungs-API ---------------------------------------------------

## Reicht das aktuelle Geld für `amount`?
func can_afford(amount: float) -> bool:
	return amount <= _game_state.money


## Zieht `amount` vom Geld ab, wenn es reicht. Gibt `true` bei Erfolg zurück,
## `false` (ohne jede Änderung) bei zu wenig Geld oder negativem Betrag.
func spend(amount: float) -> bool:
	if amount < 0.0 or not can_afford(amount):
		return false
	_game_state.money -= amount
	return true


## Schreibt `amount` dem Geld gut (Abriss-Erstattung, später Einnahmen-Tick und
## Steuereinnahmen). Beträge <= 0 werden ignoriert.
func earn(amount: float) -> void:
	if amount <= 0.0:
		return
	_game_state.money += amount
