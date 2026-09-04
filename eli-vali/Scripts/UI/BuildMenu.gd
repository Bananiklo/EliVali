extends CanvasLayer
class_name BuildMenu
## Bau-Leiste am unteren Bildschirmrand (HT-64, Epic HT-E18; Säule "Bauen").
##
## Zeigt jeden vom Spieler baubaren Gebäudetyp aus dem `BuildingRegistry` als
## Karte (`BuildCard`) mit Icon, Name und Baukosten – waagerecht scrollbar, damit
## auch ein wachsender Katalog auf einen Handy-Bildschirm passt. Die Karten
## hängen in einer `ButtonGroup`: die gedrückte Karte ist das aktive Gebäude.
##
## Seit dem UI-Rework liegt **kein Balken** hinter den Karten: jede Karte ist eine
## eigene schwebende Glas-Kachel, die aktive trägt den Akzent-Rahmen. Der untere
## Bildschirmrand bleibt dadurch durchsichtig – wichtig auf dem Handy, wo die
## Bau-Leiste sonst ein Viertel des Bildes verdeckt.
##
## Die Auswahl startet den Platzier-Modus (HT-65); ein zweiter Tipp auf dieselbe
## Karte beendet ihn wieder (`allow_unpress`). Deshalb trägt `building_selected`
## auch `null` – „nichts mehr ausgewählt".
##
## Gesperrte Gebäude (`unlock_level > GameManager.state_level`, HT-E15) bleiben
## als Schloss-Karte sichtbar: der Spieler soll sehen, worauf er hinarbeitet. Ein
## Staatslevel-Aufstieg schaltet sie sofort frei.
##
## Davon unabhängig ist der **Entdeckt-Zustand** (HT-193): ein Typ, der in diesem
## Staat noch nie gebaut wurde, zeigt statt der 3D-Ansicht nur seine schwarze
## Silhouette. Aus der Bau-Leiste wird damit eine Sammlung, die sich beim Spielen
## füllt – und ein Grund, den nächsten Gebäudetyp überhaupt einmal auszuprobieren.

## Feuert, wenn der Spieler einen anderen Gebäudetyp wählt oder die Auswahl
## aufhebt (`null`).
signal building_selected(data: BuildingData)

## CanvasLayer-Ebene: gleiche Ebene wie das HUD, darüber liegen Platzier-Leiste
## und Gebäude-Panel (11).
const LAYER: int = 10

## Höhe des scrollbaren Kartenbereichs (Karte plus Luft für Schatten und
## Scrollleiste – die Karten werfen seit dem UI-Rework einen weichen Schatten,
## der sonst am Rand abgeschnitten würde). Wächst mit `BuildCard.CARD_SIZE`, statt
## die Höhe ein zweites Mal von Hand zu pflegen.
const SCROLL_PADDING: int = 20
const SCROLL_HEIGHT: int = int(BuildCard.CARD_SIZE.y) + SCROLL_PADDING

const CARD_SCENE: PackedScene = preload("res://Scenes/UI/BuildCard.tscn")

var _game_state: GameState
var _economy: EconomyLedger

var _card_row: HBoxContainer
var _cards: Array[BuildCard] = []
var _button_group: ButtonGroup = ButtonGroup.new()
var _selected_data: BuildingData = null

# Verhindert, dass ein programmgesteuertes Zurücksetzen der Karten (z. B. beim
# Verlassen des Platzier-Modus) wieder ein `building_selected` auslöst.
var _suppress_toggle: bool = false


func _ready() -> void:
	layer = LAYER
	_button_group.allow_unpress = true

	_game_state = get_node("/root/GameManager") as GameState
	_economy = get_node("/root/EconomyManager") as EconomyLedger

	_build_ui()
	_create_cards()

	_game_state.state_level_changed.connect(_on_state_level_changed)
	_game_state.money_changed.connect(_on_money_changed)
	# Erster Bau eines Typs (HT-193): die Karte deckt ihre 3D-Ansicht auf.
	_game_state.building_discovered.connect(_on_building_discovered)

	_refresh_locks()
	_refresh_affordability()


## Zieht den Entdeckt-Zustand aller Karten nach (Spielstand geladen, „Neues
## Spiel"). Öffentlich, weil der Ladevorgang erst nach dem Aufbau der Leiste
## durch sein kann.
func refresh_discovery() -> void:
	for card in _cards:
		card.set_discovered(_game_state.is_building_discovered(card.get_data().id))


## Das aktuell gewählte Gebäude (`null`, wenn keins gewählt ist).
func get_selected_data() -> BuildingData:
	return _selected_data


## Hebt die Auswahl auf, ohne `building_selected` zu feuern. Wird von der
## `GameUi` gerufen, wenn der Platzier-Modus von außen endet (Abbrechen-Button,
## Gebäude-Auswahl in der Welt).
func clear_selection() -> void:
	var pressed: BaseButton = _button_group.get_pressed_button()
	if pressed == null:
		_selected_data = null
		return

	_suppress_toggle = true
	pressed.button_pressed = false
	_suppress_toggle = false
	_selected_data = null


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	var root := UiBuild.overlay_root()
	add_child(root)

	var margin := UiBuild.screen_margin(UiTokens.SPACE_MD)
	root.add_child(margin)

	# Die Leiste hängt am unteren Rand: eine bildschirmhohe Spalte, deren Inhalt
	# ans Ende ausgerichtet ist. Der leere Bereich darüber bleibt klick-transparent.
	var column := UiBuild.vbox()
	column.alignment = BoxContainer.ALIGNMENT_END
	margin.add_child(column)

	# Kein umschließendes Menüband mehr (UI-Rework): die Karten schweben einzeln
	# über der Welt, dazwischen sieht man den Staat. Ein durchgehender Balken hat
	# auf dem Handy das untere Viertel des Bildes gekostet, ohne etwas zu sagen.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, SCROLL_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	column.add_child(scroll)

	# Reichlich Luft zwischen den Karten: eng gesetzt lesen sie sich trotz
	# einzelner Flächen wieder wie ein Balken.
	_card_row = UiBuild.hbox(UiTokens.SPACE_MD)
	_card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_row.size_flags_vertical = Control.SIZE_SHRINK_END
	scroll.add_child(_card_row)


func _create_cards() -> void:
	var registry := get_node_or_null("/root/BuildingRegistry") as BuildingCatalog
	if registry == null:
		push_warning("BuildMenu: Autoload 'BuildingRegistry' fehlt – keine Karten.")
		return

	for data in registry.get_all():
		# Einzigartige Startgebäude (Rathaus, HT-E17) stehen schon und tauchen
		# nicht als baubarer Typ auf.
		if data.player_buildable:
			_add_card(data)


func _add_card(data: BuildingData) -> void:
	var card: BuildCard = CARD_SCENE.instantiate()
	card.name = "Card_%s" % data.id
	card.button_group = _button_group
	_card_row.add_child(card)
	card.setup(data, _game_state.is_building_discovered(data.id))
	card.toggled.connect(_on_card_toggled.bind(card))
	_cards.append(card)


# --- Auswahl ---------------------------------------------------------------

func _on_card_toggled(pressed: bool, card: BuildCard) -> void:
	if _suppress_toggle:
		return

	if pressed:
		_selected_data = card.get_data()
		building_selected.emit(_selected_data)
	elif card.get_data() == _selected_data:
		# Erneuter Tipp auf die aktive Karte: Auswahl aufheben.
		_selected_data = null
		building_selected.emit(null)


# --- Zustände --------------------------------------------------------------

func _on_state_level_changed(_value: int) -> void:
	_refresh_locks()
	_refresh_affordability()


func _on_money_changed(_value: float) -> void:
	_refresh_affordability()


## Der Gebäudetyp wurde gerade zum ersten Mal gebaut (HT-193): seine Karte
## blendet von der Silhouette auf die volle Ansicht über.
func _on_building_discovered(id: StringName) -> void:
	for card in _cards:
		if card.get_data().id == id:
			card.reveal()
			return


## Sperrt jede Karte, deren Gebäudetyp das aktuelle Staatslevel übersteigt. Eine
## gerade aktive Karte, die dabei gesperrt wird, verliert ihre Auswahl.
func _refresh_locks() -> void:
	for card in _cards:
		var data := card.get_data()
		var locked: bool = BuildingCosts.unlock_level(data) > _game_state.state_level
		if locked and data == _selected_data:
			clear_selection()
			building_selected.emit(null)
		card.set_locked(locked)


func _refresh_affordability() -> void:
	for card in _cards:
		card.set_affordable(_economy.can_afford(BuildingCosts.build_cost(card.get_data())))
