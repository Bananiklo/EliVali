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
##
## Aufbau des Themes seit dem UI-Rework (iOS-Look):
##  - **Glas** (`_glass`) für alles, was frei über der Welt schwebt: HUD-Chips,
##    Icon-Buttons, Bau-Karten, Benachrichtigungen. Durchscheinend, Haarlinie,
##    weicher Schatten – und deshalb ohne umschließendes Menüband lesbar.
##  - **Deckende Flächen** (`_flat`) nur noch für Sheets und Modals, also für
##    das, was den Blick bewusst auf sich zieht.
##  - **System-Schrift** in zwei Schnitten: normal für Fließtext, halbfett für
##    Titel, Zahlen und Buttons.

const OUT_DIR: String = "res://Data/UI"
const OUT_PATH: String = "res://Data/UI/MainTheme.tres"

## Strichstärke der Haarlinie um Glasflächen.
const HAIRLINE: int = 1

## Halbe Höhe der Regler-Bahn – die Bahn wird also doppelt so dick.
const SLIDER_TRACK_HALF: int = 3

## Kantenlänge der Griff-Textur eines Reglers.
const SLIDER_KNOB_SIZE: int = 22

# Die beiden Schnitte der System-Schrift. Einmal gebaut und überall im Theme
# wiederverwendet, damit die Ressource nicht je Variation neu entsteht.
var _font_regular: SystemFont
var _font_semibold: SystemFont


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
	_font_regular = UiTokens.system_font(UiTokens.FONT_WEIGHT_REGULAR)
	_font_semibold = UiTokens.system_font(UiTokens.FONT_WEIGHT_SEMIBOLD)

	var theme := Theme.new()
	theme.default_font = _font_regular
	theme.default_font_size = UiTokens.FONT_MD

	_build_panels(theme)
	_build_labels(theme)
	_build_buttons(theme)
	_build_progress(theme)
	_build_slider(theme)
	_build_scrolling(theme)
	_build_separators(theme)

	return theme


# --- Flächen ---------------------------------------------------------------

func _build_panels(theme: Theme) -> void:
	# Basis-Panel: deckende Fläche für alles, was kein Sonderfall ist.
	var panel_sb := _flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_LG, UiTokens.SPACE_LG, UiTokens.SPACE_MD)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)
	theme.set_stylebox("panel", "Panel", panel_sb)

	# --- StatChip – Kennzahl-Pille im HUD (HT-62) ----------------------
	# Schwebt seit dem Rework einzeln über der Welt, ohne Leiste drumherum:
	# Glas, Pillenform, Haarlinie, Schatten.
	theme.set_type_variation("StatChip", "PanelContainer")
	theme.set_stylebox(
		"panel", "StatChip",
		_glass(UiTokens.RADIUS_PILL, UiTokens.SPACE_MD, UiTokens.SPACE_SM)
	)

	# --- HudPanel – schwebende Fläche über der 3D-Welt (HT-62/63) ------
	theme.set_type_variation("HudPanel", "PanelContainer")
	theme.set_stylebox(
		"panel", "HudPanel",
		_glass(UiTokens.RADIUS_PILL, UiTokens.SPACE_LG, UiTokens.SPACE_SM)
	)

	# --- GlassPanel – dieselbe Fläche mit eckigeren Ecken --------------
	# Für schwebende Flächen, die mehr als eine Zeile tragen (Benachrichtigungen,
	# Kontextmenü) – eine Pille sähe dort verzerrt aus.
	theme.set_type_variation("GlassPanel", "PanelContainer")
	theme.set_stylebox(
		"panel", "GlassPanel",
		_glass(UiTokens.RADIUS_LG, UiTokens.SPACE_LG, UiTokens.SPACE_MD, UiTokens.COLOR_GLASS_STRONG)
	)

	# --- SheetPanel – Dialogfläche / Sheet am Bildschirmrand -----------
	# Das einzige deckende Element der Spiel-UI: ein Sheet zieht den Blick
	# bewusst auf sich, also darf die Welt darunter verschwinden.
	theme.set_type_variation("SheetPanel", "PanelContainer")
	var sheet := _flat(UiTokens.COLOR_SURFACE, UiTokens.RADIUS_XL, UiTokens.SPACE_XL, UiTokens.SPACE_LG, HAIRLINE, UiTokens.COLOR_HAIRLINE)
	_add_shadow(sheet, 2.0)
	theme.set_stylebox("panel", "SheetPanel", sheet)

	# --- CardPanel – Karte innerhalb eines Sheets (Skill-Karte) --------
	theme.set_type_variation("CardPanel", "PanelContainer")
	theme.set_stylebox(
		"panel", "CardPanel",
		_flat(UiTokens.COLOR_SURFACE_ALT, UiTokens.RADIUS_LG, UiTokens.SPACE_LG, UiTokens.SPACE_MD, HAIRLINE, UiTokens.COLOR_BORDER)
	)

	# --- SegmentTrack – Bahn eines Segmented Control (HT-69) -----------
	# Die vertiefte Schiene, in der die Stufen-Pille läuft; ihr Innenabstand ist
	# genau der Rand, der um die gewählte Stufe stehen bleibt.
	theme.set_type_variation("SegmentTrack", "PanelContainer")
	theme.set_stylebox(
		"panel", "SegmentTrack",
		_flat(Color(UiTokens.COLOR_BG, 0.55), UiTokens.RADIUS_MD, UiTokens.SPACE_XS, UiTokens.SPACE_XS)
	)

	# --- OverlayBackdrop – abdunkelnde Fläche hinter einem Modal -------
	theme.set_type_variation("OverlayBackdrop", "Panel")
	theme.set_stylebox("panel", "OverlayBackdrop", _flat(Color(UiTokens.COLOR_BG, 0.72), 0, 0, 0))


# --- Schrift ---------------------------------------------------------------

func _build_labels(theme: Theme) -> void:
	theme.set_font("font", "Label", _font_regular)
	theme.set_color("font_color", "Label", UiTokens.COLOR_TEXT)
	theme.set_font_size("font_size", "Label", UiTokens.FONT_MD)

	theme.set_type_variation("MutedLabel", "Label")
	theme.set_font("font", "MutedLabel", _font_regular)
	theme.set_color("font_color", "MutedLabel", UiTokens.COLOR_TEXT_MUTED)
	theme.set_font_size("font_size", "MutedLabel", UiTokens.FONT_SM)

	theme.set_type_variation("TitleLabel", "Label")
	theme.set_font("font", "TitleLabel", _font_semibold)
	theme.set_color("font_color", "TitleLabel", UiTokens.COLOR_TEXT)
	theme.set_font_size("font_size", "TitleLabel", UiTokens.FONT_LG)

	# Große Kennzahl im HUD (Geld, Bevölkerung) – die Werte, die den Blick führen.
	# Halbfett, weil eine Zahl in der Mitte einer Glasfläche sonst wegrutscht.
	theme.set_type_variation("ValueLabel", "Label")
	theme.set_font("font", "ValueLabel", _font_semibold)
	theme.set_color("font_color", "ValueLabel", UiTokens.COLOR_TEXT)
	theme.set_font_size("font_size", "ValueLabel", UiTokens.FONT_LG)

	# Hervorgehobene Kleinigkeit (Skill-Effekt, Staatslevel) – sparsam einsetzen.
	theme.set_type_variation("AccentLabel", "Label")
	theme.set_font("font", "AccentLabel", _font_semibold)
	theme.set_color("font_color", "AccentLabel", UiTokens.COLOR_ACCENT)
	theme.set_font_size("font_size", "AccentLabel", UiTokens.FONT_MD)


# --- Buttons ---------------------------------------------------------------

func _build_buttons(theme: Theme) -> void:
	# --- Button (neutrale Basis) – schwebendes Glas ---------------------
	_apply_button(
		theme, "Button", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.35),
		_glass(UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_glass(UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, UiTokens.COLOR_GLASS_STRONG),
		_glass(UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, UiTokens.COLOR_GLASS_STRONG, UiTokens.COLOR_BORDER),
		_glass(UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD, Color(UiTokens.COLOR_GLASS, 0.3), UiTokens.COLOR_BORDER)
	)

	# --- PrimaryButton – die dominante Aktion eines Screens --------------
	# Gefüllte Akzentfläche mit Schatten: auf dem Handy ist das der eine Knopf,
	# den der Daumen sucht.
	# Gesperrt steht helle Schrift auf der abgedunkelten Akzentfläche – die
	# dunkle Akzent-Schrift wäre dort nicht mehr lesbar.
	theme.set_type_variation("PrimaryButton", "Button")
	var primary := _flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD)
	_add_shadow(primary, 0.8)
	_apply_button(
		theme, "PrimaryButton", UiTokens.FONT_MD,
		UiTokens.COLOR_ON_ACCENT, Color(UiTokens.COLOR_TEXT, 0.45),
		primary,
		_flat(UiTokens.COLOR_ACCENT.lightened(0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_ACCENT_PRESSED, UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_TEXT, 0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD)
	)

	# --- SecondaryButton – zurückgenommene Nebenaktion -------------------
	# Kein nackter Umriss mehr, sondern die getönte Fläche, die iOS für die
	# zweite Wahl benutzt: erkennbar, aber ohne mit dem Primary zu konkurrieren.
	theme.set_type_variation("SecondaryButton", "Button")
	_apply_button(
		theme, "SecondaryButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.3),
		_flat(Color(UiTokens.COLOR_TEXT, 0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_TEXT, 0.16), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_TEXT, 0.06), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_TEXT, 0.04), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD)
	)

	# --- IconButton – runder Glas-Knopf ---------------------------------
	# Die Form aus dem iOS-Kontrollzentrum: ein Kreis, ein Symbol, kein Rahmen um
	# eine Gruppe. Deshalb kommt das HUD ohne Aktionsleiste aus.
	theme.set_type_variation("IconButton", "Button")
	_apply_button(
		theme, "IconButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.3),
		_glass(UiTokens.RADIUS_PILL, UiTokens.SPACE_SM, UiTokens.SPACE_SM),
		_glass(UiTokens.RADIUS_PILL, UiTokens.SPACE_SM, UiTokens.SPACE_SM, UiTokens.COLOR_GLASS_STRONG),
		_glass(UiTokens.RADIUS_PILL, UiTokens.SPACE_SM, UiTokens.SPACE_SM, Color(UiTokens.COLOR_ACCENT, 0.85), Color(UiTokens.COLOR_ACCENT, 0.9)),
		_glass(UiTokens.RADIUS_PILL, UiTokens.SPACE_SM, UiTokens.SPACE_SM, Color(UiTokens.COLOR_GLASS, 0.3), UiTokens.COLOR_BORDER)
	)

	# --- DangerButton – zerstörende Bestätigung (Abriss) ----------------
	# Gleiche Dominanz wie der PrimaryButton, aber in der Negativ-Farbe. Nur für
	# den zweiten Schritt einer Bestätigung, nie als erster Kontakt.
	theme.set_type_variation("DangerButton", "Button")
	var danger := _flat(UiTokens.COLOR_NEGATIVE, UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD)
	_add_shadow(danger, 0.8)
	_apply_button(
		theme, "DangerButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.55),
		danger,
		_flat(UiTokens.COLOR_NEGATIVE.lightened(0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(UiTokens.COLOR_NEGATIVE.darkened(0.18), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_NEGATIVE, 0.25), UiTokens.RADIUS_MD, UiTokens.SPACE_XL, UiTokens.SPACE_MD)
	)

	# --- DangerTextButton – zerstörende Aktion als *erster* Schritt -----
	# Auf dem Handy ist eine zerstörende Aktion rote Schrift auf ruhiger Fläche;
	# die volle rote Fläche bleibt der Bestätigung vorbehalten. Sonst schreit
	# schon der Einstieg, wo eigentlich noch nichts passiert.
	theme.set_type_variation("DangerTextButton", "Button")
	_apply_button(
		theme, "DangerTextButton", UiTokens.FONT_MD,
		UiTokens.COLOR_NEGATIVE, Color(UiTokens.COLOR_NEGATIVE, 0.35),
		_flat(Color(UiTokens.COLOR_TEXT, 0.10), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_NEGATIVE, 0.18), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_NEGATIVE, 0.28), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD),
		_flat(Color(UiTokens.COLOR_TEXT, 0.04), UiTokens.RADIUS_MD, UiTokens.SPACE_LG, UiTokens.SPACE_MD)
	)

	# --- BuildCard – Gebäude-Karte in der Bau-Leiste (HT-64) ------------
	# Seit dem Rework schwebt jede Karte einzeln am unteren Rand, ohne Balken
	# dahinter. Der gedrückte Zustand IST die aktive Auswahl: Akzent-Rahmen plus
	# leicht getönte Fläche, damit die Karten-Inhalte lesbar bleiben.
	theme.set_type_variation("BuildCard", "Button")
	_apply_button(
		theme, "BuildCard", UiTokens.FONT_SM,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.35),
		_glass(UiTokens.RADIUS_LG, UiTokens.SPACE_SM, UiTokens.SPACE_SM),
		_glass(UiTokens.RADIUS_LG, UiTokens.SPACE_SM, UiTokens.SPACE_SM, UiTokens.COLOR_GLASS_STRONG),
		_glass(UiTokens.RADIUS_LG, UiTokens.SPACE_SM, UiTokens.SPACE_SM, Color(UiTokens.COLOR_ACCENT, 0.22), UiTokens.COLOR_ACCENT, 2),
		_glass(UiTokens.RADIUS_LG, UiTokens.SPACE_SM, UiTokens.SPACE_SM, Color(UiTokens.COLOR_GLASS, 0.32), UiTokens.COLOR_BORDER)
	)

	# --- SegmentButton – eine Stufe im Segmented Control (HT-69) --------
	# Läuft in der `SegmentTrack`-Schiene: normal unsichtbar, gewählt eine helle
	# Pille. Kein eigener Rahmen – die Schiene fasst die Stufen zusammen.
	theme.set_type_variation("SegmentButton", "Button")
	_apply_button(
		theme, "SegmentButton", UiTokens.FONT_MD,
		UiTokens.COLOR_TEXT, Color(UiTokens.COLOR_TEXT, 0.3),
		_flat(Color(0, 0, 0, 0), UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_SM),
		_flat(Color(UiTokens.COLOR_TEXT, 0.08), UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_SM),
		_flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_SM),
		_flat(Color(0, 0, 0, 0), UiTokens.RADIUS_SM, UiTokens.SPACE_MD, UiTokens.SPACE_SM)
	)
	# Im gedrückten (= gewählten) Zustand steht der Text auf der Akzentfläche.
	theme.set_color("font_pressed_color", "SegmentButton", UiTokens.COLOR_ON_ACCENT)


# --- Fortschrittsbalken ----------------------------------------------------

## Balken für Forschung (HT-142) und Erfolge (HT-146). Vorher standen beide auf
## Godots Default-Stil und fielen als einziges Element aus dem Theme heraus.
func _build_progress(theme: Theme) -> void:
	theme.set_stylebox(
		"background", "ProgressBar",
		_flat(Color(UiTokens.COLOR_TEXT, 0.12), UiTokens.RADIUS_PILL, 0, 0)
	)
	theme.set_stylebox(
		"fill", "ProgressBar",
		_flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_PILL, 0, 0)
	)
	theme.set_font("font", "ProgressBar", _font_semibold)
	theme.set_font_size("font_size", "ProgressBar", UiTokens.FONT_SM)
	theme.set_color("font_color", "ProgressBar", UiTokens.COLOR_TEXT)


# --- Regler (HT-177) --------------------------------------------------------

## Lautstärke-Regler im Pause-Menü. Ohne diesen Block stünde der `HSlider` als
## einziges Element auf Godots Default-Stil – und sein Griff ist dort eine
## graue Editor-Textur, die mit nichts im Spiel zusammenpasst.
##
## Die Bahn ist derselbe gedämpfte Streifen wie der Hintergrund eines
## Fortschrittsbalkens, der zurückgelegte Teil dieselbe Akzentfläche: ein
## Regler ist ein Balken, den man anfassen kann, und soll auch so aussehen.
func _build_slider(theme: Theme) -> void:
	# Die Innenabstände geben die Höhe vor – ein `StyleBoxFlat` ist sonst
	# nulldick, und die Bahn verschwände.
	theme.set_stylebox(
		"slider", "HSlider",
		_flat(Color(UiTokens.COLOR_TEXT, 0.12), UiTokens.RADIUS_PILL, 0, SLIDER_TRACK_HALF)
	)
	theme.set_stylebox(
		"grabber_area", "HSlider",
		_flat(UiTokens.COLOR_ACCENT, UiTokens.RADIUS_PILL, 0, SLIDER_TRACK_HALF)
	)
	theme.set_stylebox(
		"grabber_area_highlight", "HSlider",
		_flat(UiTokens.COLOR_ACCENT.lightened(0.12), UiTokens.RADIUS_PILL, 0, SLIDER_TRACK_HALF)
	)

	# Der Griff ist eine gezeichnete Kreisscheibe statt einer Bilddatei: so
	# bleibt er an den Tokens hängen und das Theme kommt weiter ohne Assets aus.
	theme.set_icon("grabber", "HSlider", _knob(UiTokens.COLOR_TEXT, SLIDER_KNOB_SIZE))
	theme.set_icon("grabber_highlight", "HSlider", _knob(Color.WHITE, SLIDER_KNOB_SIZE))
	theme.set_icon("grabber_disabled", "HSlider", _knob(Color(UiTokens.COLOR_TEXT, 0.3), SLIDER_KNOB_SIZE))
	# Der Griff sitzt mittig auf der Bahn, nicht darunter.
	theme.set_constant("center_grabber", "HSlider", 1)


## Runde Griff-Fläche als Radial-Verlauf: innen deckend, am Rand in einem
## Pixel-Bruchteil auf null – das ergibt einen sauberen Kreis mit weicher Kante,
## ohne dass eine Textur im Repo liegen müsste.
func _knob(color: Color, size: int) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.86, 1.0])
	gradient.colors = PackedColorArray([color, color, Color(color, 0.0)])

	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = size
	texture.height = size
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


# --- Scrollen --------------------------------------------------------------

func _build_scrolling(theme: Theme) -> void:
	theme.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	for bar_type in ["HScrollBar", "VScrollBar"]:
		theme.set_stylebox("scroll", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.04), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("scroll_focus", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.04), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("grabber", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.28), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("grabber_highlight", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.45), UiTokens.RADIUS_PILL, 0, 0))
		theme.set_stylebox("grabber_pressed", bar_type, _flat(Color(UiTokens.COLOR_TEXT, 0.6), UiTokens.RADIUS_PILL, 0, 0))


func _build_separators(theme: Theme) -> void:
	for sep_type in ["HSeparator", "VSeparator"]:
		var line := StyleBoxLine.new()
		line.color = UiTokens.COLOR_BORDER
		line.thickness = 1
		line.vertical = sep_type == "VSeparator"
		theme.set_stylebox("separator", sep_type, line)
		theme.set_constant("separation", sep_type, UiTokens.SPACE_SM)


# --- Bausteine -------------------------------------------------------------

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
	# Godot rundet die Ecken sonst grob – auf großen Radien sichtbar als Ecken
	# statt Kurven.
	sb.corner_detail = 12
	if border > 0:
		sb.border_width_left = border
		sb.border_width_top = border
		sb.border_width_right = border
		sb.border_width_bottom = border
		sb.border_color = border_color
		sb.draw_center = bg.a > 0.0
	return sb


## Schwebende Glasfläche: durchscheinend dunkel, Haarlinie, weicher Schatten.
## Die Form, mit der HUD-Chips, Icon-Buttons und Bau-Karten ohne umgebendes
## Menüband auskommen.
func _glass(
	radius: int, margin_h: int, margin_v: int,
	bg: Color = UiTokens.COLOR_GLASS, border_color: Color = UiTokens.COLOR_HAIRLINE, border: int = HAIRLINE
) -> StyleBoxFlat:
	var sb := _flat(bg, radius, margin_h, margin_v, border, border_color)
	_add_shadow(sb)
	return sb


## Legt den Token-Schatten unter eine Fläche. `scale` staucht oder streckt ihn –
## ein Sheet wirft mehr Schatten als ein Chip.
func _add_shadow(sb: StyleBoxFlat, scale: float = 1.0) -> void:
	sb.shadow_color = UiTokens.COLOR_SHADOW
	sb.shadow_size = int(UiTokens.SHADOW_SIZE * scale)
	sb.shadow_offset = UiTokens.SHADOW_OFFSET * scale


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
	# Buttons stehen immer im halbfetten Schnitt – eine Aktion ist keine
	# Beschriftung.
	theme.set_font("font", type_name, _font_semibold)
	theme.set_font_size("font_size", type_name, font_size)
