extends PanelContainer
class_name SkillCard
## Karte eines Skills im Skill-Tree (HT-162, Epic HT-E41).
##
## Eine Karte muss in einer Sekunde drei Fragen beantworten: **Was bringt mir
## das, was kostet es, kann ich es jetzt?** Danach ist sie gebaut:
##  - **Ast-Farbe** als linke Kante, dazu das Ast-Icon – Zugehörigkeit, ohne zu
##    lesen (HT-160).
##  - **Wirkung im Klartext** aus `SkillData.description`, darunter der kurze
##    Kennwert-Satzteil ("+18 % Einkommen"). Der Text steht in den Daten, nicht
##    in einer Tabelle hier.
##  - **Kosten** als Chips, rot eingefärbt, sobald sie nicht gedeckt sind.
##  - **Zustand** als Icon, Rahmen, Hinweiszeile und Button-Text.
##
## Die Zustände sind bewusst klar unterscheidbar (HT-162):
##  - **gekauft**: Haken, Akzent-Rahmen, Button aus.
##  - **läuft** (HT-142): Akzent-Rahmen, Fortschrittsbalken und Restzeit.
##  - **bezahlbar**: kräftiger Akzent-Rahmen – die einzige Karte mit einer
##    offenen Aktion, und die einzige, die leuchtet.
##  - **zu teuer**: die Hinweiszeile sagt, **wie viel** fehlt, nicht nur *dass*
##    etwas fehlt.
##  - **gesperrt**: die Hinweiszeile nennt genau die **fehlenden**
##    Voraussetzungen im Klartext – schon gekaufte stehen nicht mehr da.
##  - **wartet** (HT-164): alles erfüllt, aber die Forschungsplätze sind belegt.
##  - **ausgeschlossen** (HT-141): rotes Schloss und der Gegen-Skill im Klartext –
##    eine getroffene Weiche ist endgültig.
##
## Bei kleinem Zoom (Übersicht, HT-161) schaltet `set_compact()` auf Icon, Name
## und Ast-Farbe zurück: unleserlicher Kleintext ist schlechter als kein Text.
##
## Die Karte fragt ihren Zustand beim `SkillManager` ab und meldet nur den
## Kaufwunsch zurück; gekauft wird im Manager.

## Der Spieler will diesen Skill kaufen.
signal buy_pressed(id: StringName)

## Feste Kartenbreite. Das Baum-Layout (HT-143) rechnet seine Spalten daraus.
const CARD_WIDTH: int = 300

## Innenbreite für die umbrechenden Texte (Beschreibung, Hinweiszeile).
const TEXT_WIDTH: int = 252

## Kantenlänge des Ast- und des Status-Icons.
const ICON_SIZE: int = 20

## Breite der farbigen Ast-Kante links und des Zustands-Rahmens ringsum.
## Die Ast-Kante ist immer da, der Zustands-Rahmen nur, wenn es etwas zu sagen
## gibt – eine bezahlbare Karte fällt so auch im Augenwinkel auf.
const BRANCH_EDGE_WIDTH: int = 5
const STATE_BORDER_WIDTH: int = 2

var _data: SkillData = null
var _skills: SkillLedger = null
var _game_state: GameState = null
var _progression: ProgressionCore = null
var _economy: EconomyLedger = null

# Der Karten-Stil aus dem Theme, einmal gemerkt. Nötig, weil ab dem ersten
# `add_theme_stylebox_override()` nur noch die eigene Kopie zurückkäme - der
# Rahmen würde sich sonst bei jedem Zustandswechsel selbst aufaddieren.
var _base_style: StyleBoxFlat = null

# Zuletzt gesetzter Rahmen (Farbe, Breite). `refresh()` läuft im Sekundentakt für
# jede Karte; ohne diesen Vergleich entstünde dabei jedes Mal eine neue
# `StyleBoxFlat`, obwohl sich nichts geändert hat.
var _frame_color: Color = Color(0, 0, 0, 0)
var _frame_width: int = -1

# Kleinzoom-Darstellung: nur Icon, Name und Ast-Farbe.
var _compact: bool = false

var _branch_icon: TextureRect
var _name_label: Label
var _status_icon: TextureRect
var _description_label: Label
var _effect_label: Label
var _hint_label: Label
var _research_box: VBoxContainer
var _research_label: Label
var _research_bar: ProgressBar
var _cost_row: HBoxContainer
var _knowledge_chip: KitStatChip
var _money_chip: KitStatChip
var _buy_button: Button


## Bestückt die Karte. `skills` bleibt als Quelle für Status und
## Voraussetzungs-Namen gespeichert.
func setup(data: SkillData, skills: SkillLedger) -> void:
	_data = data
	_skills = skills
	_game_state = get_node_or_null("/root/GameManager") as GameState
	_progression = get_node_or_null("/root/ProgressionManager") as ProgressionCore
	_economy = get_node_or_null("/root/EconomyManager") as EconomyLedger

	_build_ui()

	_branch_icon.texture = UiBuild.icon_texture(SkillLedger.branch_icon(data.branch))
	_branch_icon.modulate = UiTokens.branch_color(data.branch)
	_name_label.text = data.display_name
	# Die Wirkung steht als Satz in den Daten (HT-162) – hier wird sie nur
	# gezeigt, nirgends nachgebaut.
	_description_label.text = data.description
	_description_label.visible = not data.description.is_empty()
	_effect_label.text = UiFormat.skill_effect(data.effect_type, data.effect_value)
	_effect_label.visible = not _effect_label.text.is_empty()
	_knowledge_chip.set_value(UiFormat.compact_number(data.cost_knowledge))
	_knowledge_chip.visible = data.cost_knowledge > 0.0
	_money_chip.set_value(UiFormat.compact_number(data.cost_money))
	_money_chip.visible = data.cost_money > 0.0

	refresh()


## Der dargestellte Skill (`null`, solange `setup` nicht lief).
func get_data() -> SkillData:
	return _data


## Schaltet auf die Übersichts-Darstellung um (HT-161): bei kleinem Zoom bleiben
## nur Ast-Farbe, Icon und Name stehen. Ein erneuter Aufruf mit demselben Wert
## kostet nichts.
func set_compact(compact: bool) -> void:
	if compact == _compact:
		return
	_compact = compact
	refresh()


# --- Aufbau ----------------------------------------------------------------

func _build_ui() -> void:
	if _name_label != null:
		return

	theme_type_variation = &"CardPanel"
	custom_minimum_size = Vector2(CARD_WIDTH, UiTokens.TOUCH_MIN)
	# Die Karte selbst hat keine Aktion - nur ihr Knopf hat eine. Sie lässt
	# Gesten deshalb durch, damit Ziehen und Pinch (HT-161) auch über den Karten
	# funktionieren und nicht nur in den Lücken dazwischen.
	mouse_filter = Control.MOUSE_FILTER_PASS

	var content := UiBuild.vbox(UiTokens.SPACE_SM)
	add_child(content)

	var head := UiBuild.hbox(UiTokens.SPACE_SM)
	content.add_child(head)

	_branch_icon = UiBuild.icon(&"", ICON_SIZE)
	head.add_child(_branch_icon)

	_name_label = UiBuild.label("")
	head.add_child(_name_label)
	head.add_child(UiBuild.spacer())

	_status_icon = UiBuild.icon(&"", ICON_SIZE, UiTokens.COLOR_TEXT_MUTED)
	head.add_child(_status_icon)

	_description_label = UiBuild.wrapped_label("", TEXT_WIDTH)
	content.add_child(_description_label)

	_effect_label = UiBuild.label("", &"AccentLabel")
	content.add_child(_effect_label)

	# Eine Zeile für alles, was erklärt, warum hier gerade nichts geht: fehlende
	# Voraussetzung, fehlender Betrag, belegter Forschungsplatz, getroffene
	# Weiche. Bewusst dieselbe Zeile – der Blick sucht sie dann nur an einer Stelle.
	_hint_label = UiBuild.wrapped_label("", TEXT_WIDTH)
	content.add_child(_hint_label)

	# Forschungs-Fortschritt (HT-142): Balken plus Restzeit, nur solange etwas läuft.
	_research_box = UiBuild.vbox(UiTokens.SPACE_XS)
	_research_box.visible = false
	content.add_child(_research_box)

	_research_label = UiBuild.label("", &"MutedLabel")
	_research_box.add_child(_research_label)

	_research_bar = ProgressBar.new()
	_research_bar.name = "ResearchBar"
	_research_bar.min_value = 0.0
	_research_bar.max_value = 1.0
	_research_bar.show_percentage = false
	_research_bar.custom_minimum_size = Vector2(0, UiTokens.SPACE_XS)
	_research_box.add_child(_research_bar)

	# Drückt den Button ans untere Ende: die Karten einer Reihe sind gleich hoch,
	# ihre Texte aber unterschiedlich lang – so stehen die Aktionen auf einer Linie.
	content.add_child(UiBuild.spacer(true))

	_cost_row = UiBuild.hbox(UiTokens.SPACE_SM)
	content.add_child(_cost_row)

	_knowledge_chip = UiBuild.chip(&"knowledge", "0")
	_knowledge_chip.tooltip_text = "Kosten in Wissen"
	_money_chip = UiBuild.chip(&"money", "0")
	_money_chip.tooltip_text = "Kosten in Geld"
	_cost_row.add_child(_knowledge_chip)
	_cost_row.add_child(_money_chip)

	_buy_button = UiBuild.primary_button("Kaufen")
	_buy_button.name = "BuyButton"
	_buy_button.pressed.connect(_on_buy_pressed)
	content.add_child(_buy_button)


func _on_buy_pressed() -> void:
	if _data != null:
		buy_pressed.emit(_data.id)


# --- Zustand ---------------------------------------------------------------

## Liest Status, Voraussetzungen und Kassenlage neu und stellt die Karte darauf
## ein. Wird nach jedem Kauf und bei jeder Geld-/Wissensänderung gerufen.
func refresh() -> void:
	if _data == null or _skills == null:
		return

	var status: SkillLedger.Status = _skills.get_status(_data.id)
	var committed: bool = (
		status == SkillLedger.Status.PURCHASED or status == SkillLedger.Status.RESEARCHING
	)

	_apply_detail_visibility(status)
	_refresh_costs(committed)
	_refresh_research(status == SkillLedger.Status.RESEARCHING)
	_refresh_hint(status)
	_apply_state(status)


## Blendet in der Übersichts-Darstellung (HT-161) alles aus, was zu klein zum
## Lesen wäre. Der Fortschrittsbalken bleibt eine Ausnahme: dass etwas läuft,
## ist auch von weitem eine Information.
func _apply_detail_visibility(status: SkillLedger.Status) -> void:
	var detailed: bool = not _compact
	_description_label.visible = detailed and not _data.description.is_empty()
	_effect_label.visible = detailed and not _effect_label.text.is_empty()
	_cost_row.visible = detailed
	_buy_button.visible = detailed
	# Die Hinweiszeile schaltet `_refresh_hint()` – sie kennt als Einzige, ob es
	# überhaupt etwas zu erklären gibt.
	if not detailed:
		_research_box.visible = status == SkillLedger.Status.RESEARCHING


## Balken und Restzeit eines laufenden Forschungsprojekts (HT-142).
func _refresh_research(researching: bool) -> void:
	_research_box.visible = researching
	if not researching:
		return
	_research_bar.value = _skills.research_progress(_data.id)
	_research_label.text = "Läuft noch %s" % UiFormat.duration(
		_skills.research_remaining_seconds(_data.id)
	)


## Setzt Status-Icon, Rahmen und Button passend zum Zustand. Genau ein Ort für
## die Zuordnung Zustand -> Aussehen, damit sich kein Zustand still an einem
## anderen vorbeimogelt.
func _apply_state(status: SkillLedger.Status) -> void:
	match status:
		SkillLedger.Status.PURCHASED:
			_set_state_visuals(&"check", UiTokens.COLOR_ACCENT, "Gekauft", true, true)
		SkillLedger.Status.RESEARCHING:
			_set_state_visuals(&"skills", UiTokens.COLOR_ACCENT, "Läuft …", true, true)
		SkillLedger.Status.BLOCKED:
			# Eine getroffene Weiche ist endgültig – hier gibt es nichts mehr zu
			# holen, das sagt der Button auch so.
			_set_state_visuals(&"lock", UiTokens.COLOR_NEGATIVE, "Ausgeschlossen", true, true)
		SkillLedger.Status.PURCHASABLE:
			_set_state_visuals(&"", UiTokens.COLOR_ACCENT, "Kaufen", false, true)
		SkillLedger.Status.BUSY:
			_set_state_visuals(&"skills", UiTokens.COLOR_WARNING, "Wartet", true, false)
		_:
			if not _skills.requirements_met(_data.id):
				_set_state_visuals(&"lock", UiTokens.COLOR_TEXT_MUTED, "Gesperrt", true, false)
			else:
				_set_state_visuals(&"", UiTokens.COLOR_TEXT_MUTED, "Zu teuer", true, false)


func _set_state_visuals(
	icon_id: StringName, color: Color, button_text: String, disabled: bool, framed: bool
) -> void:
	_status_icon.texture = UiBuild.icon_texture(icon_id)
	_status_icon.modulate = color
	_buy_button.text = button_text
	_buy_button.disabled = disabled
	_apply_frame(color if framed else UiTokens.COLOR_BORDER, framed)


## Die Hinweiszeile beantwortet genau eine Frage: **warum geht hier gerade
## nichts?** Sie bleibt leer, wenn es nichts zu erklären gibt.
func _refresh_hint(status: SkillLedger.Status) -> void:
	var text: String = ""
	var color: Color = UiTokens.COLOR_WARNING

	match status:
		SkillLedger.Status.BLOCKED:
			var blocker := _skills.get_data(_skills.blocking_skill(_data.id))
			text = "Ausgeschlossen durch: %s" % (
				blocker.display_name if blocker != null else "einen anderen Skill"
			)
			color = UiTokens.COLOR_NEGATIVE
		SkillLedger.Status.BUSY:
			text = "Erst frei, wenn ein laufendes Forschungsprojekt fertig ist."
		SkillLedger.Status.LOCKED:
			if not _skills.requirements_met(_data.id):
				text = "Benötigt: %s" % ", ".join(_missing_requirement_names())
			else:
				text = _shortfall_text()
				color = UiTokens.COLOR_NEGATIVE

	_hint_label.text = text
	_hint_label.add_theme_color_override("font_color", color)
	_hint_label.visible = not _compact and not text.is_empty()


## Nur die **noch offenen** Voraussetzungen, im Klartext (HT-162). Schon
## gekaufte gehören nicht in eine Zeile, die sagt, was fehlt.
func _missing_requirement_names() -> PackedStringArray:
	var names := PackedStringArray()
	for required_id in _data.requires:
		if _skills.is_purchased(required_id):
			continue
		var required := _skills.get_data(required_id)
		names.append(required.display_name if required != null else String(required_id))
	return names


## Was genau noch fehlt, in Zahlen (HT-162): "Es fehlen 120 Wissen und 400 Geld."
## Nur *dass* etwas fehlt, weiß der Spieler schon vom grauen Button.
func _shortfall_text() -> String:
	var parts := PackedStringArray()

	var knowledge_short: float = _data.cost_knowledge - _available_knowledge()
	if knowledge_short > 0.0:
		parts.append("%s Wissen" % UiFormat.compact_number(ceilf(knowledge_short)))

	var money_short: float = _data.cost_money - _available_money()
	if money_short > 0.0:
		parts.append("%s Geld" % UiFormat.compact_number(ceilf(money_short)))

	if parts.is_empty():
		return ""
	return "Es fehlen %s." % " und ".join(parts)


func _available_knowledge() -> float:
	return _game_state.knowledge if _game_state != null else 0.0


func _available_money() -> float:
	return _game_state.money if _game_state != null else 0.0


## Kosten, die gerade nicht gedeckt sind, stehen in der Negativ-Farbe – so sieht
## der Spieler, woran es hängt, ohne den Button anzutippen.
func _refresh_costs(purchased: bool) -> void:
	var knowledge_ok: bool = (
		purchased
		or _progression == null
		or _progression.can_afford_knowledge(_data.cost_knowledge)
	)
	var money_ok: bool = purchased or _economy == null or _economy.can_afford(_data.cost_money)

	if knowledge_ok:
		_knowledge_chip.clear_value_color()
	else:
		_knowledge_chip.set_value_color(UiTokens.COLOR_NEGATIVE)

	if money_ok:
		_money_chip.clear_value_color()
	else:
		_money_chip.set_value_color(UiTokens.COLOR_NEGATIVE)


## Rahmen der Karte: ringsum die Zustands-Farbe, sobald es etwas zu melden gibt
## (HT-162). Der Stil wird aus dem Theme kopiert, damit Radius und Innenabstand
## nicht auseinanderlaufen.
func _apply_frame(state_color: Color, framed: bool) -> void:
	if _base_style == null:
		_base_style = get_theme_stylebox(&"panel") as StyleBoxFlat
	if _base_style == null:
		return

	var width: int = STATE_BORDER_WIDTH if framed else _base_style.border_width_top
	if width == _frame_width and state_color == _frame_color:
		return
	_frame_width = width
	_frame_color = state_color

	var style: StyleBoxFlat = _base_style.duplicate()
	style.border_color = state_color
	style.border_width_top = width
	style.border_width_right = width
	style.border_width_bottom = width
	style.border_width_left = width
	add_theme_stylebox_override(&"panel", style)
	queue_redraw()


## Die Ast-Kante wird gezeichnet statt als Rahmenbreite gesetzt: ein
## `StyleBoxFlat`-Rahmen kann nur **eine** Farbe tragen, und die braucht der
## Zustand. Der Balken bleibt zwischen den runden Ecken, damit er nicht über den
## Kartenrand hinausläuft.
func _draw() -> void:
	if _data == null:
		return
	var inset: float = float(_base_style.corner_radius_top_left) if _base_style != null else 0.0
	var height: float = size.y - inset * 2.0
	if height <= 0.0:
		return
	draw_rect(
		Rect2(0.0, inset, float(BRANCH_EDGE_WIDTH), height),
		UiTokens.branch_color(_data.branch)
	)
