class_name UITextureFactory
extends Object
## ============================================================================
## AAA PROCEDURAL TEXTURE FACTORY (Runtime-Generated, Full-Resolution & Cached)
## CLASS: UITextureFactory (static util, class_name — глобально доступен)
## ENGINE VERSION: Godot 4.x (GDScript 2.0 Strong Typing)
## ============================================================================
## Программная генерация «кованых» текстур HUD в стиле Assassin's Creed:
## кованое железо, шлифованная сталь, старое гравированное золото,
## запёкшаяся кровь. Генерация идёт через Image (2048x2048 RGBA8).
##
## ПРОИЗВОДИТЕЛЬНОСТЬ (Full Quality без фризов на старте):
## 1. Фоновые шумовые слои генерируются через FastNoiseLite.get_image() —
##    быстрая C++-реализация, без медленных per-pixel вызовов шума из GDScript.
## 2. Диск-кэш: готовые PNG сохраняются в user://ui_textures/*.png. Первый
##    запуск генерирует текстуры (~5-15 с), все последующие — мгновенная
##    загрузка из файла в ПОЛНОМ разрешении 2048x2048.
## 3. Память-кэш: static Dictionary — повторные запросы без диска/генерации.

const SIZE := 2048
const CACHE_DIR := "user://ui_textures"

static var _cache: Dictionary = {}


# ------------------------------------------------------------------ ПУБЛИЧНЫЙ API

## Кованое поцарапанное железо: тёмно-серый базовый цвет (0.12..0.16),
## вертикальные/горизонтальные царапины, пятна ржавчины, AO к краям.
static func iron_dark() -> Texture2D:
	return _resolve("iron_dark", _gen_iron_dark)


## Шлифованная сталь: светлый серый (0.55..0.75), мягкие горизонтальные
## блики-полосы, мелкий шум, слабые тёмные фаски по краям.
static func steel_bright() -> Texture2D:
	return _resolve("steel_bright", _gen_steel_image)


## Старая гравированная сталь в виде РАМЫ (прозрачный центр): используется
## как texture_over у полос, чтобы не перекрывать кровяной fill.
static func steel_frame() -> Texture2D:
	return _resolve("steel_frame", _gen_steel_frame)


## Старое гравированное золото: тёплый жёлто-золотой (0.75,0.6,0.2), тёмные
## изогнутые гравировки, зелёная патина, яркие пятна блеска.
static func gold_antique() -> Texture2D:
	return _resolve("gold_antique", _gen_gold_antique)


## Густая запёкшаяся кровь: тёмно-бордовый фон, пятна темнее/светлее,
## вязкие разводы-смазы, редкие ярко-алые капли.
static func blood_sludge() -> Texture2D:
	return _resolve("blood_sludge", _gen_blood_sludge)


## Кровавая виньетка для экрана смерти: тёмно-красные подтёки/брызги у краёв,
## полностью прозрачный центр. Управляется через modulate.a у узла.
static func blood_vignette() -> Texture2D:
	return _resolve("blood_vignette", _gen_blood_vignette)


## Плоская заливка одного цвета (для белого/красного слоёв босс-бара).
static func flat_color(color: Color) -> Texture2D:
	var key := "flat_" + color.to_html(false)
	if _cache.has(key):
		return _cache[key] as Texture2D
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(color)
	var tex := ImageTexture.create_from_image(img)
	_cache[key] = tex
	return tex


# ------------------------------------------------------------------ КЭШ-КОНВЕЙЕР

## Единая точка получения текстуры: память -> диск (PNG) -> генерация + запись.
static func _resolve(key: String, gen: Callable) -> Texture2D:
	if _cache.has(key):
		return _cache[key] as Texture2D
	var path := CACHE_DIR + "/" + key + ".png"
	if FileAccess.file_exists(path):
		var img := Image.new()
		var err := img.load(path)
		if err == OK:
			var tex := ImageTexture.create_from_image(img)
			_cache[key] = tex
			return tex
	var image := gen.call() as Image
	if image != null:
		DirAccess.make_dir_recursive_absolute(CACHE_DIR)
		image.save_png(path)
		var tex2 := ImageTexture.create_from_image(image)
		_cache[key] = tex2
		return tex2
	return null


# ------------------------------------------------------------------ ГЕНЕРАТОРЫ

static func _gen_iron_dark() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var base_n := _make_noise(101, 0.012, 3)
	var nimg := base_n.get_image(SIZE, SIZE, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777

	# Базовое кованое железо (0.12..0.16) + рельеф из C++-шума + AO к краям.
	for y in range(SIZE):
		var ey := minf(float(y), float(SIZE - 1 - y)) / float(SIZE)
		for x in range(SIZE):
			var n := nimg.get_pixel(x, y).r
			var v := clampf(0.14 + n * 0.05 - 0.025, 0.115, 0.17)
			var ex := minf(float(x), float(SIZE - 1 - x)) / float(SIZE)
			var ao := 0.55 + 0.45 * minf(ex, ey)
			img.set_pixel(x, y, Color(v * 1.02 * ao, v * ao, v * 1.04 * ao, 1.0))

	# Царапины: преимущественно вертикальные, реже горизонтальные — светлее базы.
	for i in range(220):
		var vertical: bool = rng.randf() < 0.62
		var x := rng.randi_range(16, SIZE - 17)
		var y := rng.randi_range(16, SIZE - 17)
		var length := rng.randi_range(60, 420)
		var width := rng.randi_range(1, 2)
		var bright := rng.randf_range(0.22, 0.5)
		var x2 := x if vertical else x + (rng.randi_range(0, 1) * 2 - 1) * length
		var y2 := y + length if vertical else y
		var scratch_col := Color(0.42 + bright * 0.5, 0.4 + bright * 0.5, 0.43 + bright * 0.5, 1.0)
		_draw_line(img, x, y, x2, y2, scratch_col, width, rng.randf_range(0.25, 0.4))

	# Пятна ржавчины: тёплые коричневые (0.35, 0.2, 0.08) с альфой до 0.3.
	for i in range(52):
		var cx := rng.randi_range(0, SIZE - 1)
		var cy := rng.randi_range(0, SIZE - 1)
		var rad := rng.randi_range(48, 180)
		_draw_blob(img, cx, cy, rad, Color(0.35, 0.2, 0.08, 1.0), rng.randf_range(0.15, 0.3), 2.2)

	return img


## Общий билдер шлифованной стали (используется и для лезвия, и для рамы).
static func _gen_steel_image() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var base_n := _make_noise(303, 0.009, 3)
	var nimg := base_n.get_image(SIZE, SIZE, false)

	for y in range(SIZE):
		var ey := minf(float(y), float(SIZE - 1 - y)) / float(SIZE)
		for x in range(SIZE):
			var n := nimg.get_pixel(x, y).r
			var band := 0.5 + 0.5 * sin(float(y) * 0.008 + n * 6.0)
			var v := lerpf(0.6, 0.74, band) + (n - 0.5) * 0.07
			var ex := minf(float(x), float(SIZE - 1 - x)) / float(SIZE)
			var bevel := minf(ex, ey)
			var mul := 0.86 + 0.14 * bevel
			img.set_pixel(x, y, Color(v * mul, v * 1.005 * mul, v * 1.03 * mul, 1.0))

	# Мягкие горизонтальные полировочные блики.
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in range(34):
		var by := rng.randi_range(0, SIZE - 1)
		var length := rng.randi_range(160, 820)
		var bx := rng.randi_range(0, SIZE - 1 - length)
		var bwidth := rng.randi_range(1, 3)
		var bv := rng.randf_range(0.78, 0.92)
		_draw_line(img, bx, by, bx + length, by, Color(bv, bv, bv * 1.02, 1.0), bwidth, 0.22)
	return img


## Рама: сталь по краям (фаска), прозрачный центр, заклёпки на рёбрах.
static func _gen_steel_frame() -> Image:
	var img := _gen_steel_image()
	var inset := 48
	for y in range(inset, SIZE - inset):
		for x in range(inset, SIZE - inset):
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 910
	# Заклёпки-скрепы по периметру рамы.
	for i in range(10):
		var side := rng.randi_range(0, 3)
		var rx := 0
		var ry := 0
		match side:
			0:
				rx = rng.randi_range(80, SIZE - 80)
				ry = rng.randi_range(60, 90)
			1:
				rx = rng.randi_range(80, SIZE - 80)
				ry = rng.randi_range(SIZE - 90, SIZE - 60)
			2:
				rx = rng.randi_range(60, 90)
				ry = rng.randi_range(80, SIZE - 80)
			_:
				rx = rng.randi_range(SIZE - 90, SIZE - 60)
				ry = rng.randi_range(80, SIZE - 80)
		_draw_blob(img, rx, ry, 16, Color(0.82, 0.84, 0.9, 1.0), 0.95, 1.4)
	return img


static func _gen_gold_antique() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var base_n := _make_noise(505, 0.01, 3)
	var nimg := base_n.get_image(SIZE, SIZE, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 606

	# Тёплый жёлто-золотой базовый тон с неровностями литья.
	for y in range(SIZE):
		for x in range(SIZE):
			var n := nimg.get_pixel(x, y).r
			var r := clampf(0.75 + n * 0.09 - 0.045, 0.7, 0.82)
			var g := clampf(0.6 + n * 0.07 - 0.035, 0.56, 0.66)
			var b := clampf(0.2 + n * 0.04 - 0.02, 0.18, 0.24)
			img.set_pixel(x, y, Color(r, g, b, 1.0))

	# Тёмные изогнутые гравировки (тонкие линии с пересечениями).
	for i in range(64):
		var gx := rng.randi_range(0, SIZE - 1)
		var gy := rng.randi_range(0, SIZE - 1)
		var steps := rng.randi_range(200, 500)
		_draw_curve(img, rng, gx, gy, steps, Color(0.32, 0.26, 0.1, 1.0), 1, rng.randf_range(0.4, 0.55))

	# Пятна патины: зеленовато-тёмные (0.15, 0.3, 0.15) с альфой 0.25.
	for i in range(34):
		var px := rng.randi_range(0, SIZE - 1)
		var py := rng.randi_range(0, SIZE - 1)
		var rad := rng.randi_range(60, 220)
		_draw_blob(img, px, py, rad, Color(0.15, 0.3, 0.15, 1.0), 0.25, 2.4)

	# Блеск: несколько ярких пятен с мягким затуханием.
	for i in range(10):
		var sx := rng.randi_range(160, SIZE - 161)
		var sy := rng.randi_range(160, SIZE - 161)
		var rad := rng.randi_range(80, 180)
		_draw_blob(img, sx, sy, rad, Color(0.98, 0.92, 0.62, 1.0), rng.randf_range(0.3, 0.5), 1.8)

	return img


static func _gen_blood_sludge() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var base_n := _make_noise(707, 0.02, 3)
	var nimg := base_n.get_image(SIZE, SIZE, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 909

	# Тёмно-бордовый фон (0.35,0.02,0.03..0.5,0.05,0.06).
	for y in range(SIZE):
		for x in range(SIZE):
			var n := nimg.get_pixel(x, y).r
			var t := clampf(n, 0.0, 1.0)
			var r := lerpf(0.35, 0.5, t)
			var g := lerpf(0.02, 0.05, t)
			var b := lerpf(0.03, 0.06, t)
			img.set_pixel(x, y, Color(clampf(r, 0.3, 0.58), g, b, 1.0))

	# Крупные пятна темнее/светлее.
	for i in range(80):
		var bx := rng.randi_range(0, SIZE - 1)
		var by := rng.randi_range(0, SIZE - 1)
		var rad := rng.randi_range(40, 160)
		var darker: bool = rng.randf() < 0.55
		var spot := Color(0.22, 0.01, 0.02, 1.0) if darker else Color(0.55, 0.05, 0.07, 1.0)
		_draw_blob(img, bx, by, rad, spot, rng.randf_range(0.3, 0.5), 1.8)

	# Вязкие разводы-смазы (изогнутые кривые).
	for i in range(30):
		var cx := rng.randi_range(0, SIZE - 1)
		var cy := rng.randi_range(0, SIZE - 1)
		var steps := rng.randi_range(180, 440)
		_draw_curve(img, rng, cx, cy, steps, Color(0.25, 0.01, 0.02, 1.0), rng.randi_range(3, 7), rng.randf_range(0.3, 0.5))

	# Редкие ярко-алые капли (0.8, 0.05, 0.04).
	for i in range(16):
		var dx := rng.randi_range(0, SIZE - 1)
		var dy := rng.randi_range(0, SIZE - 1)
		var rad := rng.randi_range(16, 52)
		_draw_blob(img, dx, dy, rad, Color(0.8, 0.05, 0.04, 1.0), 0.85, 1.5)

	return img


static func _gen_blood_vignette() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var n := _make_noise(111, 0.02, 3)
	var nimg := n.get_image(SIZE, SIZE, false)
	var half := float(SIZE) * 0.5

	# Радиальный градиент: прозрачный центр, кровь нарастает к краям.
	for y in range(SIZE):
		var dy := (float(y) - half) / half
		for x in range(SIZE):
			var dx := (float(x) - half) / half
			var dist := sqrt(dx * dx + dy * dy)
			var edge := clampf((dist - 0.62) / 0.38, 0.0, 1.0)
			var noise_v := nimg.get_pixel(x, y).r
			var r := lerpf(0.28, 0.62, noise_v)
			var a := edge * lerpf(0.35, 0.9, noise_v)
			img.set_pixel(x, y, Color(r, 0.02, 0.035, a))

	var rng := RandomNumberGenerator.new()
	rng.seed = 222
	# Подтёки от краёв (смазанные вертикальные разводы).
	for i in range(26):
		var sx := rng.randi_range(0, SIZE - 1)
		var from_top: bool = rng.randf() < 0.6
		var length := rng.randi_range(160, 520)
		var width := rng.randi_range(7, 20)
		var col := Color(rng.randf_range(0.25, 0.5), 0.02, 0.03, 1.0)
		_draw_streak(img, rng, sx, 0 if from_top else SIZE - 1, length, width, col, rng.randf_range(0.25, 0.5), from_top)

	# Брызги у краёв.
	for i in range(48):
		var side := rng.randi_range(0, 3)
		var bx := 0
		var by := 0
		var band := SIZE / 9
		match side:
			0:
				bx = rng.randi_range(0, SIZE - 1)
				by = rng.randi_range(0, band)
			1:
				bx = rng.randi_range(0, SIZE - 1)
				by = rng.randi_range(SIZE - band, SIZE - 1)
			2:
				bx = rng.randi_range(0, band)
				by = rng.randi_range(0, SIZE - 1)
			_:
				bx = rng.randi_range(SIZE - band, SIZE - 1)
				by = rng.randi_range(0, SIZE - 1)
		var rad := rng.randi_range(20, 96)
		_draw_blob(img, bx, by, rad, Color(rng.randf_range(0.3, 0.55), 0.02, 0.03, 1.0), rng.randf_range(0.3, 0.55), 1.6)

	return img


# ------------------------------------------------------------------ ПРИМИТИВЫ

static func _make_noise(seed: int, freq: float, octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = freq
	noise.fractal_octaves = octaves
	return noise


static func _blend_px(img: Image, x: int, y: int, color: Color, alpha: float) -> void:
	if x < 0 or y < 0 or x >= SIZE or y >= SIZE:
		return
	var c := img.get_pixel(x, y)
	img.set_pixel(x, y, c.lerp(color, clampf(alpha, 0.0, 1.0)))


static func _draw_point(img: Image, x: int, y: int, color: Color, width: int, opacity: float) -> void:
	for dy in range(-width, width + 1):
		for dx in range(-width, width + 1):
			_blend_px(img, x + dx, y + dy, color, opacity)


static func _draw_line(img: Image, x0: int, y0: int, x1: int, y1: int, color: Color, width: int, opacity: float) -> void:
	var steps := maxi(absi(x1 - x0), absi(y1 - y0))
	if steps <= 0:
		_draw_point(img, x0, y0, color, width, opacity)
		return
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var px := int(round(lerpf(float(x0), float(x1), t)))
		var py := int(round(lerpf(float(y0), float(y1), t)))
		_draw_point(img, px, py, color, width, opacity)


## Изогнутая линия случайным блужданием (гравировки, вязкие разводы).
static func _draw_curve(img: Image, rng: RandomNumberGenerator, start_x: int, start_y: int, steps: int, color: Color, width: int, opacity: float) -> void:
	var px := start_x
	var py := start_y
	var ang := rng.randf_range(0.0, TAU)
	for i in range(steps):
		ang += rng.randf_range(-0.5, 0.5)
		px = clampi(px + int(round(cos(ang) * 2.0)), 0, SIZE - 1)
		py = clampi(py + int(round(sin(ang) * 2.0)), 0, SIZE - 1)
		_draw_point(img, px, py, color, width, opacity)


## Мягкое пятно (ржавчина, патина, блеск, капли) с затуханием к краю.
static func _draw_blob(img: Image, cx: int, cy: int, radius: int, color: Color, opacity: float, softness: float) -> void:
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var d := sqrt(float(dx * dx + dy * dy))
			if d > float(radius):
				continue
			var fall := 1.0 - d / float(radius)
			_blend_px(img, cx + dx, cy + dy, color, opacity * pow(fall, softness))


## Вертикальный подтёк (от верхнего или нижнего края) с лёгким смещением.
static func _draw_streak(img: Image, rng: RandomNumberGenerator, x: int, start_y: int, length: int, width: int, color: Color, opacity: float, downward: bool) -> void:
	var px := x
	var y := start_y
	var dir := 1 if downward else -1
	for i in range(length):
		if i % 8 == 0:
			px = clampi(px + rng.randi_range(-3, 3), 0, SIZE - 1)
		_draw_blob(img, px, y, width, color, opacity, 1.8)
		y += dir
		if y < 0 or y >= SIZE:
			break