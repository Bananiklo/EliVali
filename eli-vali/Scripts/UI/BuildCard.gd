extends Button
class_name BuildCard
## Gebäude-Karte im Baukatalog (HT-64, Epic HT-E18; Schublade seit HT-E48).
##
## Ersetzt den früheren Text-Button: Icon, Name und Baukosten auf einer Kachel in
## Touch-Größe. Die Karte ist ein Umschalt-Button – der gedrückte Zustand ist die
## aktive Auswahl und wird über die Theme-Variation `BuildCard` mit einem
## Akzent-Rahmen hervorgehoben.
##
## Statt eines flachen Symbols steht seit HT-193 das **echte Gebäude** auf der
## Karte: eine kleine 3D-Ansicht des Stufe-1-Modells (`BuildingThumbnail`),
## einmalig gerendert und danach wie jedes andere Icon behandelt.
##
## Drei Zustände über die reine Auswahl hinaus:
##  - **gesperrt** (`unlock_level > state_level`): Schloss statt Kosten, Text
##    „Ab Staatslevel N", nicht wählbar.
##  - **zu teuer**: die Kosten stehen in der Negativ-Farbe. Die Karte bleibt
##    wählbar – der Spieler darf ein Gebäude ansehen und dafür sparen.
##  - **unentdeckt** (HT-193): der Gebäudetyp wurde in diesem Staat noch nie
##    platziert – die Ansicht ist nur eine schwarze Silhouette. Freigeschaltet
##    wird sie nicht vom Staatslevel, sondern vom ersten tatsächlichen Bau: „du
##    darfst" und „du hast" sind zwei verschiedene Dinge. Gesperrt und unentdeckt
##    können gleichzeitig gelten und sind gleichzeitig lesbar.
##
## Die Karte kennt nur ihre `BuildingData`; ob sie gesperrt, bezahlbar oder
## entdeckt ist, entscheidet der `BuildCatalogUI`.

## Kantenmaße der Kachel. Seit HT-E48 stehen **zwei** Karten nebeneinander in
## einer Spalte von rund einem Zehntel Bildschirmbreite – die Kachel ist damit
## etwa halb so breit wie zur Zeit der waagerechten Bau-Leiste. Sie bleibt höher
## als breit: die 3D-Ansicht (HT-193) braucht Fläche, sonst ist die Silhouette
## nicht zu erkennen, und darunter müssen noch Name und Kosten stehen.
##
## Die Breite ist kein frei gewählter Wert: `BuildCatalogUI.MIN_WIDTH` rechnet
## die Spaltenbreite daraus zurück.
const CARD_SIZE: Vector2 = Vector2(54, 88)

## Kantenlänge der Gebäude-Ansicht und der kleinen Fuß-Icons (Münze, Schloss).
const ICON_SIZE: int = 40
const FOOT_ICON_SIZE: int = 11

## Dauer der Überblendung von der Silhouette auf die volle Ansicht (HT-193).
## Über „reduzierte Bewegung" (HT-180) abschaltbar.
const REVEAL_SECONDS: float = 0.35

## Deckkraft der Ansicht auf einer gesperrten Karte. Bewusst nur Alpha und keine
## Einfärbung: eine getönte 3D-Ansicht sähe aus wie ein anderes Gebäude.
const LOCKED_ALPHA: float = 0.45

var _data: BuildingData = null
# Gilt der Gebäudetyp als entdeckt (schon einmal gebaut, HT-193)? Entscheidet
# zwischen Silhouette und voller Ansicht.
var _discovered: bool = false

var _icon_rect: TextureRect
var _name_label: Label
var _foot_icon: TextureRect
var _foot_label: Label
var _footprint_label: Label


func _ready() -> void:
	_build_ui()


## Bestückt die Karte mit einem Gebäudetyp. Darf vor oder nach dem Einhängen in
## den Baum aufgerufen werden.
func setup(data: BuildingData, discovered: bool = true) -> void:
	_data = data
	_discovered = discovered
	_build_ui()

	# Das flache Symbol steht sofort da und wird ersetzt, sobald die 3D-Ansicht
	# gerendert ist. Ohne diesen Zwischenschritt wäre die Karte im ersten Frame
	# leer – und in einer Umgebung ohne Renderer (`--headless`) für immer.
	_icon_rect.texture = data.icon
	_name_label.text = data.display_name
	tooltip_text = data.display_name
	_refresh_footprint(data)
	set_locked(false)
	_refresh_thumbnail()


## Grundfläche als kleine Ecke oben rechts (HT-156) – aber nur, wenn sie größer
## als eine Zelle ist. Auf 54 Pixeln ist jede Zeile teuer, und „1×1" wäre bei
## fast jedem Gebäude nur Rauschen; „2×2" ist dagegen der Grund, warum der
## Spieler vor dem Antippen Platz schaffen muss.
func _refresh_footprint(data: BuildingData) -> void:
	var footprint: Vector2i = data.get_footprint()
	var oversized: bool = footprint != Vector2i.ONE
	_footprint_label.visible = oversized
	if not oversized:
		return
	_footprint_label.text = "%d×%d" % [footprint.x, footprint.y]
	tooltip_text = "%s · Grundfläche %d × %d" % [
		data.display_name, footprint.x, footprint.y
	]


## Der dargestellte Gebäudetyp (`null`, solange `setup` nicht lief).
func get_data() -> BuildingData:
	return _data


## Gilt der Gebäudetyp gerade als entdeckt (HT-193)?
func is_discovered() -> bool:
	return _discovered


## Der erste Bau dieses Typs ist durch: die Karte deckt die volle Ansicht auf.
## Der Moment wird kurz überblendet, damit die Freischaltung sichtbar ist –
## außer „reduzierte Bewegung" (HT-180) ist eingeschaltet.
func reveal() -> void:
	if _discovered:
		return
	_discovered = true
	_refresh_thumbnail(not _reduce_motion())


## Setzt den Entdeckt-Zustand ohne Überblendung (Spielstand geladen, Neustart).
func set_discovered(discovered: bool) -> void:
	if discovered == _discovered:
		return
	_discovered = discovered
	_refresh_thumbnail()


## Holt die 3D-Ansicht passend zum Entdeckt-Zustand und setzt sie ein. Bereits
## gerenderte Ansichten kommen aus dem Cache und stehen sofort; sonst wird einmal
## gerendert. Ohne Renderer (`--headless`, Tests) bleibt das flache Icon stehen.
func _refresh_thumbnail(animate: bool = false) -> void:
	if _data == null or _icon_rect == null:
		return

	var silhouette: bool = not _discovered
	var cached: Texture2D = BuildingThumbnail.get_cached(_data.id, silhouette)
	if cached != null:
		_set_thumbnail(cached, animate)
		return

	var wanted: BuildingData = _data
	var rendered: Texture2D = await BuildingThumbnail.render(self, _data, silhouette)
	# Nach dem Warten kann die Karte längst einen anderen Zustand zeigen.
	if rendered == null or _data != wanted or silhouette != (not _discovered):
		return
	_set_thumbnail(rendered, animate)


func _set_thumbnail(texture: Texture2D, animate: bool) -> void:
	if not animate:
		_icon_rect.texture = texture
		return

	# Kurze Überblendung: ausblenden, tauschen, wieder einblenden. Zwei halbe
	# Schritte statt zweier überlagerter TextureRects – der Wechsel ist kurz
	# genug, dass das als Überblendung liest.
	var target_alpha: float = _icon_rect.modulate.a
	var tween := create_tween()
	tween.tween_property(_icon_rect, "modulate:a", 0.0, REVEAL_SECONDS * 0.5)
	tween.tween_callback(func() -> void: _icon_rect.texture = texture)
	tween.tween_property(_icon_rect, "modulate:a", target_alpha, REVEAL_SECONDS * 0.5)


## Spieler-Einstellung „reduzierte Bewegung" (HT-180). Die Antwort steht seit
## HT-226 an einer Stelle: sechs Kopien derselben zwei Zeilen waren sechs
## Gelegenheiten, sie auseinanderlaufen zu lassen.
func _reduce_motion() -> bool:
	return SettingsStore.motion_reduced()


## Sperrt die Karte, solange das Staatslevel nicht reicht (HT-E15): Schloss statt
## Kosten und kein Zugriff.
func set_locked(locked: bool) -> void:
	if _data == null:
		return

	disabled = locked
	# Nur die Deckkraft senken: eine 3D-Ansicht verträgt keine Einfärbung, und
	# eine unentdeckte Karte kann gleichzeitig gesperrt sein – die Silhouette
	# muss dabei Silhouette bleiben (HT-193).
	_icon_rect.modulate = Color(1.0, 1.0, 1.0, LOCKED_ALPHA) if locked else Color.WHITE
	_name_label.add_theme_color_override(
		"font_color", UiTokens.COLOR_TEXT_MUTED if locked else UiTokens.COLOR_TEXT
	)

	if locked:
		_foot_icon.texture = UiBuild.icon_texture(&"lock")
		var level: int = BuildingCosts.unlock_level(_data)
		# Nur die Zahl neben dem Schloss: auf der halb so breiten Kachel (HT-E48)
		# passt „Ab Level 3" nicht mehr, und die Gruppen-Überschrift der
		# Schublade sagt es ohnehin schon für alle Karten darunter. Der ganze
		# Satz steht weiterhin im Tooltip.
		_foot_label.text = str(level)
		_set_foot_color(UiTokens.COLOR_TEXT_MUTED)
		tooltip_text = "%s – ab Staatslevel %d" % [_data.display_name, level]
	else:
		_foot_icon.texture = UiBuild.icon_texture(&"money")
		_foot_label.text = UiFormat.compact_number(BuildingCosts.build_cost(_data))
		_set_foot_color(UiTokens.COLOR_TEXT_MUTED)
		tooltip_text = _data.display_name


## Färbt die Kosten je nach Kassenlage. Nur wirksam, solange die Karte nicht
## gesperrt ist (dort steht statt der Kosten das Schloss).
func set_affordable(affordable: bool) -> void:
	if _data == null or disabled:
		return
	_set_foot_color(UiTokens.COLOR_TEXT_MUTED if affordable else UiTokens.COLOR_NEGATIVE)


func _set_foot_color(color: Color) -> void:
	_foot_icon.modulate = color
	_foot_label.add_theme_color_override("font_color", color)


## Baut die Kachel-Innerei einmalig auf. Ein `Button` ist kein Container, also
## wird der Inhalt über einen bildschirmfüllenden `MarginContainer` eingepasst;
## alle Kinder sind klick-transparent, damit der Button selbst den Tipp bekommt.
func _build_ui() -> void:
	if _name_label != null:
		return

	custom_minimum_size = CARD_SIZE
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	theme_type_variation = &"BuildCard"
	clip_text = true

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, UiTokens.SPACE_XS)
	add_child(margin)

	var column := UiBuild.vbox(UiTokens.SPACE_XS)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(column)

	_icon_rect = UiBuild.icon(&"", ICON_SIZE)
	_icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_icon_rect)

	_name_label = UiBuild.label("", &"MutedLabel")
	_name_label.add_theme_font_size_override("font_size", UiTokens.FONT_XS)
	_name_label.add_theme_color_override("font_color", UiTokens.COLOR_TEXT)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Auf 54 Pixeln passt „Krankenhaus" nicht mehr: lieber sichtbar gekürzt als
	# hart abgeschnitten – der volle Name steht im Tooltip.
	_name_label.clip_text = true
	_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(_name_label)

	var foot := UiBuild.hbox(UiTokens.SPACE_XS)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(foot)

	_foot_icon = UiBuild.icon(&"money", FOOT_ICON_SIZE, UiTokens.COLOR_TEXT_MUTED)
	foot.add_child(_foot_icon)

	_foot_label = UiBuild.label("", &"MutedLabel")
	_foot_label.add_theme_font_size_override("font_size", UiTokens.FONT_XS)
	foot.add_child(_foot_label)

	# Nicht in die Spalte, sondern in die Ecke: die Grundfläche darf die Höhe
	# der Karte nicht verändern, sonst stünden die Karten unterschiedlich hoch.
	_footprint_label = UiBuild.label("", &"MutedLabel")
	_footprint_label.add_theme_font_size_override("font_size", UiTokens.FONT_XS)
	_footprint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footprint_label.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, UiTokens.SPACE_XS
	)
	_footprint_label.visible = false
	add_child(_footprint_label)
