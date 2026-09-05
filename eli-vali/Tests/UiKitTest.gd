extends SceneTree
## Selbsttest des UI-Kits (HT-59 Tokens/Theme, HT-60 Komponenten, Epic HT-E18).
##
## Ausführen:
##   Godot --headless --script res://Tests/UiKitTest.gd
## Exit-Code 0 = alle Checks bestanden, 1 = mindestens ein Fehler.
##
## Geprüft werden die Token-Invarianten (`UiTokens`), das generierte Theme
## (`Data/UI/MainTheme.tres`) inkl. der Komponenten-Variationen und dass jede
## Kit-Szene instanziierbar ist. Der Icon-Satz (HT-61) wird auf Vollzähligkeit
## und Ladbarkeit geprüft.

const THEME_PATH: String = "res://Data/UI/MainTheme.tres"
const KIT_DIR: String = "res://Scenes/UI/Kit/"
const ICON_DIR: String = "res://Assets/Icons/"

const KIT_SCENES: Array[String] = [
	"Panel", "PrimaryButton", "SecondaryButton", "IconButton", "StatChip", "Divider",
]
const ICONS: Array[String] = [
	# Ressourcen und Zustände (HT-61)
	"money", "population", "knowledge", "happiness", "state_capacity",
	"state_level", "jobs",
	# Aktionen und Navigation
	"upgrade", "demolish", "lock", "menu", "close", "check", "tax", "skills",
	"chevron_up", "chevron_down", "leaderboard", "achievement", "wonder", "builder",
	# Gebäudetypen – der Dateiname ist die `BuildingData.id` (HT-64)
	"house", "office", "factory", "hospital", "school", "town_hall",
]

var _failures: int = 0


func _initialize() -> void:
	_test_token_invariants()
	_test_theme()
	_test_primary_dominates_secondary()
	_test_floating_surfaces_are_glass()
	_test_kit_scenes_instantiate()
	_test_stat_chip_set_value()
	_test_icons()

	if _failures == 0:
		print("UiKitTest: alle Checks bestanden.")
		quit(0)
	else:
		printerr("UiKitTest: %d Fehler." % _failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("  FEHLGESCHLAGEN: ", message)


## Die Skalen sind streng aufsteigend, die Touch-Größe finger-tauglich und die
## fünf Kernfarben unterscheidbar.
func _test_token_invariants() -> void:
	var spacing := UiTokens.spacing_scale()
	for i in range(1, spacing.size()):
		_check(spacing[i] > spacing[i - 1], "Spacing-Skala streng aufsteigend an Index %d" % i)

	_check(UiTokens.TOUCH_MIN >= 44, "TOUCH_MIN >= 44 (ist %d)" % UiTokens.TOUCH_MIN)

	var fonts := [UiTokens.FONT_SM, UiTokens.FONT_MD, UiTokens.FONT_LG, UiTokens.FONT_XL]
	for i in range(1, fonts.size()):
		_check(fonts[i] > fonts[i - 1], "Font-Skala streng aufsteigend an Index %d" % i)

	var palette := UiTokens.core_palette()
	_check(palette.size() == 5, "genau 5 Kernfarben (ist %d)" % palette.size())
	for i in palette.size():
		for j in range(i + 1, palette.size()):
			_check(not palette[i].is_equal_approx(palette[j]), "Kernfarbe %d != %d" % [i, j])


## Das Theme lädt, hat eine Basis-Schriftgröße und alle Komponenten-Variationen.
func _test_theme() -> void:
	var theme := load(THEME_PATH) as Theme
	_check(theme != null, "%s laedt als Theme" % THEME_PATH)
	if theme == null:
		return

	_check(theme.default_font_size > 0, "default_font_size gesetzt")

	var expected_variations := {
		"PrimaryButton": "Button",
		"SecondaryButton": "Button",
		"DangerButton": "Button",
		"DangerTextButton": "Button",
		"IconButton": "Button",
		"BuildCard": "Button",
		"SegmentButton": "Button",
		"StatChip": "PanelContainer",
		"HudPanel": "PanelContainer",
		"GlassPanel": "PanelContainer",
		"SheetPanel": "PanelContainer",
		"CardPanel": "PanelContainer",
		"SegmentTrack": "PanelContainer",
		"MutedLabel": "Label",
		"TitleLabel": "Label",
		"ValueLabel": "Label",
		"AccentLabel": "Label",
	}
	for variation in expected_variations:
		_check(
			theme.get_type_variation_base(variation) == expected_variations[variation],
			"Variation '%s' basiert auf '%s'" % [variation, expected_variations[variation]]
		)

	_check(theme.has_stylebox("panel", "PanelContainer"), "PanelContainer hat einen Panel-Stylebox")
	for state in ["normal", "hover", "pressed", "disabled"]:
		_check(theme.has_stylebox(state, "PrimaryButton"), "PrimaryButton hat Stylebox '%s'" % state)
		_check(theme.has_stylebox(state, "SecondaryButton"), "SecondaryButton hat Stylebox '%s'" % state)

	# Die Fortschrittsbalken (Forschung HT-142, Erfolge HT-146) standen früher als
	# einziges Element auf Godots Default-Stil.
	for slot in ["background", "fill"]:
		_check(theme.has_stylebox(slot, "ProgressBar"), "ProgressBar hat Stylebox '%s'" % slot)

	# Die System-Schrift ist der halbe iOS-Look – ohne sie fällt die UI auf
	# Godots Standardschrift zurück.
	_check(theme.default_font != null, "Theme setzt eine Default-Schrift")


## Der PrimaryButton ist sichtbar dominanter: gefüllte Akzentfläche gegen den
## nur umrandeten SecondaryButton.
func _test_primary_dominates_secondary() -> void:
	var theme := load(THEME_PATH) as Theme
	if theme == null:
		return

	var primary := theme.get_stylebox("normal", "PrimaryButton") as StyleBoxFlat
	var secondary := theme.get_stylebox("normal", "SecondaryButton") as StyleBoxFlat
	_check(primary != null and secondary != null, "beide Buttons nutzen StyleBoxFlat")
	if primary == null or secondary == null:
		return

	_check(
		primary.bg_color.a > secondary.bg_color.a,
		"PrimaryButton-Fläche deckender als SecondaryButton (%.2f vs %.2f)" % [primary.bg_color.a, secondary.bg_color.a]
	)
	_check(
		primary.bg_color.is_equal_approx(UiTokens.COLOR_ACCENT),
		"PrimaryButton nutzt die Akzentfarbe"
	)


## Was über der Welt schwebt, steht auf Glas: durchscheinende Fläche plus
## Schatten. Genau daran hängt der Look ohne Menübänder – ein deckender
## Hintergrund hier wäre der alte Balken in klein.
func _test_floating_surfaces_are_glass() -> void:
	var theme := load(THEME_PATH) as Theme
	if theme == null:
		return

	for entry in [["StatChip", "panel"], ["HudPanel", "panel"], ["GlassPanel", "panel"], ["IconButton", "normal"], ["BuildCard", "normal"]]:
		var type_name: String = entry[0]
		var box := theme.get_stylebox(entry[1], type_name) as StyleBoxFlat
		_check(box != null, "%s nutzt eine StyleBoxFlat" % type_name)
		if box == null:
			continue
		_check(
			box.bg_color.a > 0.0 and box.bg_color.a < 1.0,
			"%s ist durchscheinend (Alpha %.2f)" % [type_name, box.bg_color.a]
		)
		_check(box.shadow_size > 0, "%s wirft einen Schatten" % type_name)

	# Das Sheet ist die Gegenprobe: ein Dialog darf die Welt verdecken.
	var sheet := theme.get_stylebox("panel", "SheetPanel") as StyleBoxFlat
	_check(
		sheet != null and is_equal_approx(sheet.bg_color.a, 1.0),
		"SheetPanel bleibt deckend"
	)


## Jede Kit-Szene laedt und instanziiert ohne Fehler; die Buttons halten die
## Touch-Mindesthöhe.
func _test_kit_scenes_instantiate() -> void:
	for scene_name in KIT_SCENES:
		var path := KIT_DIR + scene_name + ".tscn"
		var packed := load(path) as PackedScene
		_check(packed != null, "%s laedt als PackedScene" % path)
		if packed == null:
			continue
		var instance := packed.instantiate()
		_check(instance != null, "%s instanziiert" % scene_name)
		if instance == null:
			continue
		if instance is Button:
			_check(
				(instance as Button).custom_minimum_size.y >= UiTokens.TOUCH_MIN,
				"%s hoch genug fuer Touch (ist %d)" % [scene_name, int((instance as Button).custom_minimum_size.y)]
			)
		instance.free()


## StatChip spiegelt Icon und Wert auf seine Kindknoten; `set_value` aktualisiert
## das Label.
func _test_stat_chip_set_value() -> void:
	var packed := load(KIT_DIR + "StatChip.tscn") as PackedScene
	if packed == null:
		return
	var chip: KitStatChip = packed.instantiate()
	root.add_child(chip)

	chip.set_value("42")
	var value_label := chip.get_node("%Value") as Label
	_check(value_label != null and value_label.text == "42", "StatChip.set_value aktualisiert das Label")

	var icon := load(ICON_DIR + "money.svg") as Texture2D
	chip.icon_texture = icon
	var icon_rect := chip.get_node("%Icon") as TextureRect
	_check(icon_rect != null and icon_rect.texture == icon, "StatChip.icon_texture setzt die TextureRect")

	chip.free()


## Der komplette Icon-Satz ist vorhanden und laedt als Texture2D.
func _test_icons() -> void:
	for id in ICONS:
		var path := ICON_DIR + id + ".svg"
		_check(ResourceLoader.exists(path), "Icon '%s' existiert" % id)
		if ResourceLoader.exists(path):
			_check(load(path) is Texture2D, "Icon '%s' laedt als Texture2D" % id)
