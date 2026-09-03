extends Resource
class_name LevelData
## Aufstiegs-Bedingungen für ein Staatslevel (Säule "Progression", HT-E15).
##
## Enthält bewusst KEINE Logik – nur die datengetriebenen Voraussetzungen, unter
## denen der Staat `level` erreicht. Der `ProgressionManager` lädt alle `.tres`
## aus `Data/Levels/`, prüft die Bedingungen laufend und hebt `GameManager.state_level`
## (nie fallend – kein Rück-Level).
##
## Level 1 ist der Startzustand und braucht keine `LevelData`; die Dateien
## beschreiben den Aufstieg auf Level 2, 3, …

## Das Staatslevel, das mit diesen Bedingungen erreicht wird (>= 2).
@export var level: int = 2

## Anzeigename fürs UI / die Level-Up-Meldung.
@export var display_name: String = "Staatslevel"

## Mindest-Bevölkerung (`GameManager.population`).
@export var min_population: int = 0

## Mindest-Geld (`GameManager.money`).
@export var min_money: float = 0.0

## Mindest-Wissen (`GameManager.knowledge`).
@export var min_knowledge: float = 0.0

## Benötigte Gebäude als `id (StringName) -> Mindestanzahl (int)`. Leer = keine
## Gebäude-Bedingung. Beispiel in der `.tres`: `{ &"house": 4, &"school": 1 }`.
@export var required_buildings: Dictionary = {}
