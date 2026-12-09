class_name UIStyler
extends RefCounted
## Shared helper for creating vibrant, high-contrast, rounded kid-friendly UI styles.


static func make_panel_style(
	bg_color: Color,
	border_color: Color,
	radius: int = 16,
	border_px: int = 3,
	pad_h: int = 16,
	pad_v: int = 12
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_px)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


static func style_button(
	btn: Button,
	base_color: Color,
	border_color: Color = Color(1.0, 1.0, 1.0, 0.85),
	radius: int = 14,
	border_px: int = 2
) -> void:
	if btn == null:
		return
	var normal := make_panel_style(base_color, border_color, radius, border_px, 14, 9)
	var hover := make_panel_style(base_color.lightened(0.14), Color.WHITE, radius, border_px + 1, 14, 9)
	var pressed := make_panel_style(base_color.darkened(0.15), Color(1.0, 0.9, 0.3), radius, border_px + 1, 14, 9)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", hover)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
