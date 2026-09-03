extends SceneTree
## Generiert `Data/UI/MainTheme.tres` aus den `UiTokens` (HT-59, Epic HT-E18).
##
## Das Default-Theme der Spiel-UI wird NICHT von Hand gepflegt, sondern aus den
## zentralen Design-Tokens erzeugt – so können Theme (für `.tscn`-Szenen) und
## Token-Konstanten (für code-gebautes UI) nie auseinanderlaufen.
##
## Ausführen nach jeder Token-Änderung:
##   Godot --headless --script res://Tools/BuildTheme.gd
##
## Exit-Code 0 = Theme geschrieben, 1 = Fehler.

const OUT_DIR: String = "res://Data/UI"
const OUT_PATH: String = "res://Data/UI/MainTheme.tres"


func _initialize() -> void:
	var theme: Theme = _build_theme()

	if not DirAccess.dir_exists_absolute(OUT_DIR):
		var err: int = DirAccess.make_dir_recursive_absolute(OUT_DIR)
		if err != OK:
			printerr("BuildTheme: konnte %s nicht anlegen (Fehler %d)." % [OUT_DIR, err])
			quit(1)
			return

	var save_err: int = ResourceSaver.save(theme, OUT_PATH)
	if save_err != OK:
		printerr("BuildTheme: Speichern nach %s fehlgeschlagen (Fehler %d)." % [OUT_PATH, save_err])
		quit(1)
		return

	print("BuildTheme: %s geschrieben." % OUT_PATH)
	quit(0)


func _build_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font_size = UiTokens.FONT_MD

	# --- Panel / PanelContainer ------------------------------------------
	var panel_sb := _flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_MD, UiTokens.SPACE_MD, UiTokens.SPACE_MD)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)
	theme.set_stylebox("panel", "Panel", panel_sb)

	# --- Label ------------------------------------------------------------
	theme.set_color("font_color", "Label", UiTokens.COLOR_TEXT)
	theme.set_font_size("font_size", "Label", UiTokens.FONT_MD)

	theme.set_type_variation("MutedLabel", "Label")
	theme.set_color("font_color", "MutedLabel", UiTokens.COLOR_TEXT_MUTED)
	theme.set_font_size("font_size", "MutedLabel", UiTokens.FONT_SM)

	theme.set_type_variation("TitleLabel", "Label")
	theme.set_color("font_color", "TitleLabel", UiTokens.COLOR_TEXT)
	theme.set_font_size("font_size", "TitleLabel", UiTokens.FONT_LG)

	# Große Kennzahl im HUD (Geld, Bevölkerung) – die Werte, die den Blick führen.
	theme.set_type_variation("ValueLabel", "Label")
	theme.set_color("font_color", "ValueLabel", UiTokens.COLOR_TEXT)
	theme.set_font_size("font_size", "ValueLabel", UiTokens.FONT_LG)

	# Hervorgehobene Kleinigkeit (Skill-Effekt, Staatslevel) – sparsam einsetzen.
	theme.set_type_variation("AccentLabel", "Label")
	theme.set_color("font_color", "AccentLabel", UiTokens.COLOR_ACCENT)
	theme.set_font_size("font_size", "AccentLabel", UiTokens.FONT_MD)

	# --- Button (neutrale Basis) ---------------------------------------
	_apply_button(
		theme, "Button", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, UiTokens.COLOR_TEXT_MUTED,
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_SURFACE_ALT.lightened(0.06), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_SURFACE_ALT.darkened(0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD)
	)

	# --- PrimaryButton – die dominante Aktion eines Screens --------------
	theme.set_type_variation("PrimaryButton", "Button")
	# Gesperrt steht helle Schrift auf der abgedunkelten Akzentfläche – die
	# dunkle Akzent-Schrift wäre dort nicht mehr lesbar.
	_apply_button(
		theme, "PrimaryButton", UiTokens.FONT_MD,
		UiTokens.COLOR_ON_ACCENT, Color(UiTokens.COLOR_TEXT, 0.45),
		_flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_ACCENT.lightened(0.08), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_ACCENT_PRESSED, UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_ACCENT.darkened(0.45), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD)
	)

	# --- SecondaryButton – zurückgenommen, nur Umriss -------------------
	var border_col := Color(UiTokens.COLOR_TEXT_MUTED, 0.45)
	var sec_normal := _flat(Color(0, 0, 0, 0), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, 2, border_col)
	var sec_hover := _flat(Color(UiTokens.COLOR_TEXT, 0.06), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, 2, Color(UiTokens.COLOR_TEXT_MUTED, 0.7))
	var sec_pressed := _flat(Color(UiTokens.COLOR_TEXT, 0.03), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, 2, border_col)
	var sec_disabled := _flat(Color(0, 0, 0, 0), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, 2, Color(UiTokens.COLOR_TEXT_MUTED, 0.2))
	theme.set_type_variation("SecondaryButton", "Button")
	_apply_button(
		theme, "SecondaryButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, UiTokens.COLOR_TEXT_MUTED,
		sec_normal, sec_hover, sec_pressed, sec_disabled
	)

	# --- IconButton – quadratisch, kompakt -----------------------------
	theme.set_type_variation("IconButton", "Button")
	_apply_button(
		theme, "IconButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, UiTokens.COLOR_TEXT_MUTED,
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM),
		_flat(UiTokens.COLOR_SURFACE_ALT.lightened(0.06), UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM),
		_flat(UiTokens.COLOR_SURFACE_ALT.darkened(0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM),
		_flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM)
	)

	# --- DangerButton – zerstörende Bestätigung (Abriss) ----------------
	# Gleiche Dominanz wie der PrimaryButton, aber in der Negativ-Farbe. Nur für
	# den zweiten Schritt einer Bestätigung, nie als erster Kontakt.
	theme.set_type_variation("DangerButton", "Button")
	_apply_button(
		theme, "DangerButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.55),
		_flat(UiTokens.COLOR_NEGATIVE, UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_NEGATIVE.lightened(0.08), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_NEGATIVE.darkened(0.15), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_NEGATIVE.darkened(0.45), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD)
	)

	# --- BuildCard – Gebäude-Karte in der Bau-Leiste (HT-64) ------------
	# Umschalt-Button: der gedrückte Zustand IST die aktive Auswahl und hebt sich
	# über einen Akzent-Rahmen ab (Fläche bleibt ruhig, damit die Karten-Inhalte
	# lesbar bleiben).
	theme.set_type_variation("BuildCard", "Button")
	_apply_button(
		theme, "BuildCard", UiTokens.FONT_SM,
		UiTokens.COLOR_TEXT, UiTokens.COLOR_TEXT_MUTED,
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM, 2, Color(0, 0, 0, 0)),
		_flat(UiTokens.COLOR_SURFACE_ALT.lightened(0.06), UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM, 2, Color(UiTokens.COLOR_TEXT_MUTED, 0.4)),
		_flat(UiTokens.COLOR_SURFACE_ALT.lightened(0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM, 2, UiTokens.COLOR_ACCENT),
		_flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_MD, UiTokens.SPACE_SM, UiTokens.SPACE_SM, 2, Color(0, 0, 0, 0))
	)

	# --- SegmentButton – eine Stufe im Segmented Control (HT-69) --------
	theme.set_type_variation("SegmentButton", "Button")
	_apply_button(
		theme, "SegmentButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, UiTokens.COLOR_TEXT_MUTED,
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_SURFACE_ALT.lightened(0.06), UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_MD)
	)
	# Im gedrückten (= gewählten) Zustand steht der Text auf der Akzentfläche.
	theme.set_color("font_pressed_color", "SegmentButton", UiTokens.COLOR_ON_ACCENT)

	# --- StatChip – kleine, erhöhte Info-Kachel ------------------------
	theme.set_type_variation("StatChip", "PanelContainer")
	theme.set_stylebox(
		"panel", "StatChip",
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_SM)
	)

	# --- HudPanel – schwebende Leiste über der 3D-Welt (HT-62) ---------
	# Leicht durchscheinend, damit der Staat darunter sichtbar bleibt, aber dunkel
	# genug für vollen Textkontrast.
	theme.set_type_variation("HudPanel", "PanelContainer")
	theme.set_stylebox(
		"panel", "HudPanel",
		_flat(Color(UiTokens.COLOR_SURFACE, 0.92), UiTokens.RADIUS_MD, UiTokens.SPACE_MD, UiTokens.SPACE_SM)
	)

	# --- SheetPanel – Panel am Bildschirmrand / Dialogfläche -----------
	theme.set_type_variation("SheetPanel", "PanelContainer")
	theme.set_stylebox(
		"panel", "SheetPanel",
		_flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_LG, UiTokens.SPACE_XL, UiTokens.SPACE_LG)
	)

	# --- CardPanel – Karte innerhalb eines Panels (Skill-Karte) --------
	theme.set_type_variation("CardPanel", "PanelContainer")
	theme.set_stylebox(
		"panel", "CardPanel",
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, 2, Color(0, 0, 0, 0))
	)

	# --- OverlayBackdrop – abdunkelnde Fläche hinter einem Modal -------
	theme.set_type_variation("OverlayBackdrop", "Panel")
	theme.set_stylebox("panel", "OverlayBackdrop", _flat(Color(UiTokens.COLOR_BG, 0.78), 0, 0, 0))

	# --- ScrollContainer / Scrollbars – schlank und zurückgenommen -----
	theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	for bar_type in ["HScrollBar", "VScrollBar"]:
		theme.set_stylebox("scroll", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.05), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("scroll_focus", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.05), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("grabber", bar_type, _flat(Color(UiTokens.COLOR_TEXT_MUTED, 0.45), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("grabber_highlight", bar_type, _flat(Color(UiTokens.COLOR_TEXT_MUTED, 0.7), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("grabber_pressed", bar_type, _flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_PILL, 0, 0))

	# --- HSeparator / VSeparator – feine Trennlinie --------------------
	for sep_type in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = Color(UiTokens.COLOR_TEXT_MUTED, 0.25)
		line.thickness = 1
		line.vertical = sep_type == "VSeparator"
		theme.set_stylebox("separator", sep_type, line)
		theme.set_constant("separation", sep_type, UiTokens.SPACE_SM)

	return theme


## StyleBoxFlat mit einheitlichen Ecken, optionalem Rahmen und getrennten
## horizontalen/vertikalen Innenabständen.
func _flat(bg: Color, radius: int, margin_h: int, margin_v: int, border: int = 0, border_color: Color = Color()) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	if border > 0:
		sb.border_width_left = border
		sb.border_width_top = border
		sb.border_width_right = border
		sb.border_width_bottom = border
		sb.border_color = border_color
		sb.draw_center = bg.a > 0.0
	return sb


## Setzt das komplette Button-Set (vier Zustände + Schrift + leerer Fokus).
func _apply_button(
	theme: Theme, type_name: String, font_size: int,
	font_color: Color, font_disabled_color: Color,
	normal: StyleBox, hover: StyleBox, pressed: StyleBox, disabled: StyleBox
) -> void:
	theme.set_stylebox("normal", type_name, normal)
	theme.set_stylebox("hover", type_name, hover)
	theme.set_stylebox("pressed", type_name, pressed)
	theme.set_stylebox("disabled", type_name, disabled)
	theme.set_stylebox("focus", type_name, StyleBoxEmpty.new())
	theme.set_color("font_color", type_name, font_color)
	theme.set_color("font_hover_color", type_name, font_color)
	theme.set_color("font_pressed_color", type_name, font_color)
	theme.set_color("font_disabled_color", type_name, font_disabled_color)
	# Icons folgen der Schriftfarbe, damit sie zum Button-Text passen.
	theme.set_color("icon_normal_color", type_name, font_color)
	theme.set_color("icon_hover_color", type_name, font_color)
	theme.set_color("icon_pressed_color", type_name, font_color)
	theme.set_color("icon_disabled_color", type_name, font_disabled_color)
	theme.set_font_size("font_size", type_name, font_size)
