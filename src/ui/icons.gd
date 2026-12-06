class_name Icons
extends RefCounted
## Ein einziger Satz Strich-Symbole (24×24, Strichstärke 1,6, runde Enden).
## Die Symbole sind weiß gezeichnet und werden über die Theme-Farben eingefärbt.

const PATHS := {
	"cursor": "<path d='M5 3l14 7-6 2-2 6z'/>",
	"move": "<path d='M12 3v18M3 12h18M12 3l-3 3M12 3l3 3M12 21l-3-3M12 21l3-3M3 12l3-3M3 12l3 3M21 12l-3-3M21 12l-3 3'/>",
	"eye": "<path d='M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z'/><circle cx='12' cy='12' r='3'/>",
	"eye_off": "<path d='M4 4l16 16M9.5 5.4A9.5 9.5 0 0 1 12 5c6 0 10 7 10 7a17 17 0 0 1-3.2 3.9M6.3 6.8C3.600 8.700 2 12 2 12s4 7 10 7c1.500 0 2.900-.4 4.100-1'/><path d='M10 10a3 3 0 0 0 4 4'/>",
	"ping": "<circle cx='12' cy='12' r='2'/><circle cx='12' cy='12' r='6'/><circle cx='12' cy='12' r='10'/>",
	"wall": "<path d='M3 6h18v12H3zM3 12h18M9 6v6M15 12v6'/>",
	"cliff": "<path d='M3 7h9l2 3 3 1 4 6M5 11v3M9 11v4M13 14v4M17 15v4'/>",
	"door": "<path d='M5 21V4h9v17M3 21h18M14 6l5 1.5V21'/><circle cx='11' cy='13' r='.6'/>",
	"window": "<path d='M4 4h16v16H4zM12 4v16M4 12h16'/>",
	"eraser": "<path d='M4 16l9-10 7 6-7 8H8zM9 11l6 6M3 20h18'/>",
	"bulb": "<path d='M9 18h6M10 21h4M12 3a6 6 0 0 0-4 10.500c.7.700 1 1.500 1 2.500h6c0-1 .3-1.800 1-2.500A6 6 0 0 0 12 3z'/>",
	"flame": "<path d='M12 3c1 4 5 5.500 5 10a5 5 0 0 1-10 0c0-2 1-3 2-4 0 2 1 3 2 3 0-3-1-5 1-9z'/>",
	"user": "<circle cx='12' cy='8' r='4'/><path d='M4 21c0-4 3.600-7 8-7s8 3 8 7'/>",
	"users": "<circle cx='9' cy='8' r='3.500'/><path d='M2 20c0-3.500 3-6 7-6s7 2.500 7 6M16 4.500a3.500 3.500 0 0 1 0 7M18 14.500c2.500.6 4 2.700 4 5.500'/>",
	"skull": "<path d='M5 11a7 7 0 0 1 14 0c0 2.500-1 4-2.500 5v3h-9v-3C6 15 5 13.500 5 11z'/><circle cx='9.500' cy='11' r='1.400'/><circle cx='14.500' cy='11' r='1.400'/><path d='M10.500 19v-2M13.500 19v-2'/>",
	"grid": "<path d='M4 4h16v16H4zM4 9.300h16M4 14.700h16M9.300 4v16M14.700 4v16'/>",
	"fit": "<path d='M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5'/><rect x='8' y='8' width='8' height='8'/>",
	"tv": "<rect x='3' y='5' width='18' height='12' rx='1.500'/><path d='M8 21h8M12 17v4'/>",
	"play": "<path d='M7 4l13 8-13 8z'/>",
	"pause": "<path d='M8 5v14M16 5v14'/>",
	"stop": "<rect x='6' y='6' width='12' height='12' rx='1'/>",
	"moon": "<path d='M20 14.500A8.500 8.500 0 1 1 9.500 4a7 7 0 0 0 10.500 10.500z'/>",
	"sun": "<circle cx='12' cy='12' r='4'/><path d='M12 2v2.500M12 19.500V22M2 12h2.500M19.500 12H22M5 5l1.800 1.800M17.200 17.200L19 19M5 19l1.800-1.800M17.200 6.800L19 5'/>",
	"zoom_in": "<circle cx='10.500' cy='10.500' r='6.500'/><path d='M15.500 15.500L21 21M10.500 7.500v6M7.500 10.500h6'/>",
	"zoom_out": "<circle cx='10.500' cy='10.500' r='6.500'/><path d='M15.500 15.500L21 21M7.500 10.500h6'/>",
	"rotate": "<path d='M20 12a8 8 0 1 1-2.600-5.900M20 4v5h-5'/>",
	"crosshair": "<circle cx='12' cy='12' r='7'/><path d='M12 2v5M12 17v5M2 12h5M17 12h5'/>",
	"ruler": "<path d='M3 16L16 3l5 5L8 21zM7 12l2 2M10 9l2 2M13 6l2 2'/>",
	"cloud": "<path d='M7 18a4 4 0 0 1-.5-8A6 6 0 0 1 18 9.500 4.200 4.200 0 0 1 17.500 18z'/>",
	"rain": "<path d='M7 15a4 4 0 0 1-.5-8A6 6 0 0 1 18 6.500 4.200 4.200 0 0 1 17.500 15M8 18l-1 3M12 18l-1 3M16 18l-1 3'/>",
	"snow": "<path d='M12 2v20M3.300 7l17.400 10M3.300 17L20.700 7M12 6l-2-2M12 6l2-2M12 18l-2 2M12 18l2 2'/>",
	"plus": "<path d='M12 5v14M5 12h14'/>",
	"minus": "<path d='M5 12h14'/>",
	"trash": "<path d='M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6'/>",
	"pencil": "<path d='M4 20l1-4L16 5l3 3L8 19zM14 7l3 3'/>",
	"import": "<path d='M12 3v12M7 10l5 5 5-5M4 19h16'/>",
	"export": "<path d='M12 15V3M7 8l5-5 5 5M4 19h16'/>",
	"folder": "<path d='M3 6h6l2 2h10v11H3z'/>",
	"search": "<circle cx='10.500' cy='10.500' r='6.500'/><path d='M15.500 15.500L21 21'/>",
	"gear": "<circle cx='12' cy='12' r='3'/><path d='M12 2.500l1.500 2.700 3-.6.8 3 2.700 1.400-1.500 2.700 1.500 2.700-2.700 1.400-.8 3-3-.6L12 21.500l-1.500-2.700-3 .6-.8-3L4 15l1.500-2.700L4 9.600l2.700-1.400.8-3 3 .6z'/>",
	"map": "<path d='M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2zM9 4v14M15 6v14'/>",
	"book": "<path d='M4 5a2 2 0 0 1 2-2h14v16H6a2 2 0 0 0-2 2zM4 21V5M8 7h8M8 11h6'/>",
	"dragon": "<path d='M3 18c3 0 4-2 6-2s3 2 5 2 3-1 4-3-1-4-3-5l2-4-4 2-2-4-2 4-3-1 1 4c-2 1-4 3-4 7z'/><circle cx='11' cy='10' r='.6'/>",
	"dice": "<path d='M12 2.500l8.500 5v9l-8.500 5-8.500-5v-9zM3.500 7.500l8.500 5 8.500-5M12 12.500v9'/>",
	"list": "<path d='M8 6h13M8 12h13M8 18h13'/><circle cx='4' cy='6' r='.8'/><circle cx='4' cy='12' r='.8'/><circle cx='4' cy='18' r='.8'/>",
	"sword": "<path d='M19 3l-10 10M19 3h-4L7 11l2 2M19 3v4l-8 8M5 13l6 6M4 20l3-3M7 15l-2 2'/>",
	"heart": "<path d='M12 20s-8-5-8-11a4.500 4.500 0 0 1 8-2.800A4.500 4.500 0 0 1 20 9c0 6-8 11-8 11z'/>",
	"shield": "<path d='M12 3l8 3v5c0 5-3.500 8.500-8 10-4.500-1.500-8-5-8-10V6z'/>",
	"undo": "<path d='M4 9h10a6 6 0 0 1 0 12H9M4 9l4-4M4 9l4 4'/>",
	"redo": "<path d='M20 9H10a6 6 0 0 0 0 12h5M20 9l-4-4M20 9l-4 4'/>",
	"chevron_down": "<path d='M6 9l6 6 6-6'/>",
	"chevron_up": "<path d='M6 15l6-6 6 6'/>",
	"chevron_right": "<path d='M9 6l6 6-6 6'/>",
	"chevron_left": "<path d='M15 6l-6 6 6 6'/>",
	"close": "<path d='M6 6l12 12M18 6L6 18'/>",
	"detach": "<path d='M14 4h6v6M20 4l-8 8M10 6H4v14h14v-6'/>",
	"dock": "<path d='M4 4h16v16H4zM4 9h16M10 15l2 2 2-2M12 17v-6'/>",
	"image": "<rect x='3' y='5' width='18' height='14' rx='1.500'/><circle cx='8.500' cy='10' r='1.500'/><path d='M3 17l5-4 4 3 3-2 6 4'/>",
	"film": "<rect x='3' y='5' width='18' height='14' rx='1.500'/><path d='M7 5v14M17 5v14M3 9.500h4M3 14.500h4M17 9.500h4M17 14.500h4'/>",
	"sound": "<path d='M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6M18.500 6.500a8 8 0 0 1 0 11'/>",
	"mute": "<path d='M4 9v6h4l5 4V5L8 9zM16 9.500l5 5M21 9.500l-5 5'/>",
	"layers": "<path d='M12 3l9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5'/>",
	"flag": "<path d='M5 21V4M5 4h13l-3 4.500 3 4.500H5'/>",
	"calendar": "<rect x='3' y='5' width='18' height='16' rx='1.500'/><path d='M3 10h18M8 3v4M16 3v4'/>",
	"scene": "<rect x='3' y='8' width='18' height='12' rx='1.500'/><path d='M3 8l2-4 4 1-2 3M9 5l4 1-2 2.500M13 6l4 1-1.500 1.500'/>",
	"check": "<path d='M4 12.500l5 5L20 6.500'/>",
	"panels": "<rect x='3' y='4' width='18' height='16' rx='1.500'/><path d='M9 4v16M15 4v16'/>",
	"cube": "<path d='M12 2.500l8.500 5v9l-8.500 5-8.500-5v-9zM3.500 7.500l8.500 5 8.500-5M12 12.500v9'/>",
	"box": "<path d='M4 8l8-4 8 4v9l-8 4-8-4zM4 8l8 4 8-4M12 12v9'/>",
	"lock": "<rect x='5' y='11' width='14' height='10' rx='1.500'/><path d='M8 11V8a4 4 0 0 1 8 0v3'/>",
	"unlock": "<rect x='5' y='11' width='14' height='10' rx='1.500'/><path d='M8 11V8a4 4 0 0 1 7.500-2'/>",
	"copy": "<rect x='8' y='8' width='12' height='12' rx='1.500'/><path d='M16 8V4H4v12h4'/>",
	"next": "<path d='M5 5l9 7-9 7zM18 5v14'/>",
	"prev": "<path d='M19 5l-9 7 9 7zM6 5v14'/>",
	"refresh": "<path d='M20 12a8 8 0 1 1-2.600-5.900M20 4v5h-5'/>",
	"note": "<path d='M5 3h10l4 4v14H5zM15 3v4h4M8 12h8M8 16h6'/>",
	"sparkles": "<path d='M10 4l1.500 4.500L16 10l-4.500 1.500L10 16l-1.500-4.500L4 10l4.500-1.500zM18 14l.8 2.200 2.200.8-2.200.8L18 20l-.8-2.200L15 17l2.200-.8z'/>",
	"home": "<path d='M4 11l8-7 8 7v9h-5v-6H9v6H4z'/>",
	"target": "<circle cx='12' cy='12' r='8'/><circle cx='12' cy='12' r='3'/>",
	"measure": "<path d='M4 20L20 4M4 20v-5M4 20h5M20 4v5M20 4h-5'/>",
	"standby": "<path d='M12 3v8M7 6a8 8 0 1 0 10 0'/>",
	"brush": "<path d='M14 4l6 6-8 8H8l-2-2v-4zM4 21c2 0 4-1 4-3'/>",
	"scroll": "<path d='M6 4h12v14a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2zM4 6a2 2 0 0 1 2-2M9 8h6M9 12h6M9 16h4'/>",
	"wand": "<path d='M4 20L15 9M13 7l4 4M17 3v3M15.500 4.500h3M20 9v2M19 10h2M9 3v2M8 4h2'/>",
	"backpack": "<path d='M7 8a5 5 0 0 1 10 0v12H7zM9 8V5h6v3M7 14h10M10 14v3h4v-3'/>",
	"info": "<circle cx='12' cy='12' r='9'/><path d='M12 11v6'/><circle cx='12' cy='7.800' r='.5'/>",
	"warning": "<path d='M12 3l10 18H2zM12 10v5'/><circle cx='12' cy='18' r='.5'/>",
	"link": "<path d='M10 14a4 4 0 0 0 5.700 0l3-3a4 4 0 0 0-5.700-5.700l-1 1M14 10a4 4 0 0 0-5.700 0l-3 3a4 4 0 0 0 5.700 5.700l1-1'/>",
	"flip": "<path d='M12 3v18M8 7l-5 5 5 5zM16 7l5 5-5 5z'/>",
	"front": "<path d='M4 4h10v10H4z'/><path d='M10 14v6h10V10h-6'/>",
	"speaker": "<path d='M4 9v6h4l5 4V5L8 9zM16 9a4 4 0 0 1 0 6'/>",
	"more": "<circle cx='5' cy='12' r='1.2'/><circle cx='12' cy='12' r='1.2'/><circle cx='19' cy='12' r='1.2'/>",
	"side_left": "<rect x='3' y='4' width='18' height='16' rx='1.500'/><path d='M9 4v16M5.500 8h1M5.500 11h1'/>",
	"side_right": "<rect x='3' y='4' width='18' height='16' rx='1.500'/><path d='M15 4v16M17.500 8h1M17.500 11h1'/>",
	"side_bottom": "<rect x='3' y='4' width='18' height='16' rx='1.500'/><path d='M3 14h18M6 17h3'/>",
	"hand": "<path d='M8 12V5.500a1.500 1.500 0 0 1 3 0V11M11 10V4.500a1.500 1.500 0 0 1 3 0V11M14 11V6a1.500 1.500 0 0 1 3 0v8c0 4-2 7-6 7-3 0-4.500-1.500-6-4l-2-4a1.500 1.500 0 0 1 2.500-1.500L8 14'/>",
}

const SCALE := 2.0

static var _cache: Dictionary = {}


## Liefert das Symbol als Textur (weiß, zum Einfärben über modulate oder Theme-Farben).
static func get_icon(icon_name: String) -> Texture2D:
	if _cache.has(icon_name):
		return _cache[icon_name]
	var body: String = PATHS.get(icon_name, PATHS["info"])
	if not PATHS.has(icon_name):
		push_warning("Unbekanntes Symbol: " + icon_name)
	var svg := "<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24' viewBox='0 0 24 24' fill='none' stroke='#ffffff' stroke-width='1.6' stroke-linecap='round' stroke-linejoin='round'>%s</svg>" % body
	var image := Image.new()
	image.load_svg_from_string(svg, SCALE)
	var texture := ImageTexture.create_from_image(image)
	# Halbe Darstellungsgröße: scharf auf Retina, 24 px logisch.
	texture.set_size_override(Vector2i(24, 24))
	_cache[icon_name] = texture
	return texture


## Symbol als eigenes Control in gewünschter Größe und Farbe (Token-Name).
static func rect(icon_name: String, size := 18.0, color_token := "fg_dim") -> TextureRect:
	var r := TextureRect.new()
	r.texture = get_icon(icon_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.modulate = Look.c(color_token)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
