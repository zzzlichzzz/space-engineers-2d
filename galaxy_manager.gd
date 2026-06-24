### СКРИПТ galaxy_manager.gd - Управляет глобальной картой галактики и данными регионов
extends Node

@onready var root = Global.root

var regions_data: Dictionary = {}  # Ключ: Vector2 region_key, Значение: Dict с данными региона
var base_seed: int = 0  # Seed мира, синхронизирован с ChunkManager
var gen_radius = 7 # большинство регионов будут пустые так что лучше сразу создавать большую область
var start_region_key = Vector2(0, 0)

var generation_queue: Array = []

var current_generating_region: Vector2 = Vector2.ZERO
var current_data: Dictionary = {}
var current_rng: RandomNumberGenerator = null
var current_chunk_x: int = 0
var current_chunk_y: int = 0
var chunks_per_axis: int = 0
const CHUNK_BATCH_SIZE: int = 2500  # размер батча чанков за кадр

var time_secs: int = 3600 #должно быть 3600 - изменено для тестов

func _ready():
	base_seed = Global.world_seed
	print(root.log_string, "GalaxyManager: Инициализирован с seed: ", base_seed)




func _create_region_rng(region_key: Vector2) -> RandomNumberGenerator:
	var rng = RandomNumberGenerator.new()
	var seed_value = base_seed + int(region_key.x) * 100 + int(region_key.y) * 10000
	rng.seed = hash(seed_value)
	return rng





func _process(delta):
	if Global.is_player_transitioning:
		return
	
	if current_generating_region != Vector2.ZERO:
		
		if not regions_data.has(current_generating_region) or regions_data[current_generating_region]["asteroids_generated"]:
			current_generating_region = Vector2.ZERO
			current_data = {}
			current_rng = null
			current_chunk_x = 0
			current_chunk_y = 0
			chunks_per_axis = 0
			return
		# генерируем батч чанков для текущего региона
		var processed = 0
		
		while processed < CHUNK_BATCH_SIZE and current_chunk_x < chunks_per_axis:
			while processed < CHUNK_BATCH_SIZE and current_chunk_y < chunks_per_axis:
				var chunk_key = Vector2(current_chunk_x, current_chunk_y)
				
				var rx: int = int(current_generating_region.x)
				var ry: int = int(current_generating_region.y)
				var cx: int = current_chunk_x
				var cy: int = current_chunk_y
				# Смешивание с простыми числами (avalanche effect) + финальный hash
				var hash_val: int = base_seed
				hash_val = ((hash_val ^ rx) * 0x9e3779b9) ^ ry
				hash_val = ((hash_val ^ cx) * 0x9e3779b9) ^ cy
				hash_val = hash(hash_val)  # Дополнительный слой рандомизации
				var asteroid_possibility: int = (hash_val % 1000) + 1
				
				if asteroid_possibility <= 2: #  <=2 для 0.2% (2/1000)
					if is_chunk_safe_for_asteroids(chunk_key, current_data):
						var asteroid_count = 1
						current_data["chunk_asteroids"][chunk_key] = asteroid_count
				current_chunk_y += 1
				processed += 1
			
			if current_chunk_y >= chunks_per_axis:
				current_chunk_y = 0
				current_chunk_x += 1
		
		if current_chunk_x >= chunks_per_axis:
			# завершение генерации региона
			
			#_log_region_generated(current_generating_region, current_data)
			#print(root.log_string, "GalaxyManager: Завершена асинхронная генерация региона: ", current_generating_region)
			
			generate_belt_asteroids(current_data, current_generating_region)
			
			current_data["asteroids_generated"] = true
			regions_data[current_generating_region] = current_data
			current_generating_region = Vector2.ZERO
			current_data = {}
			current_rng = null
			current_chunk_x = 0
			current_chunk_y = 0
			chunks_per_axis = 0
			
	
	elif generation_queue.size() > 0:
		var next_key = generation_queue.pop_front()
		# Начинаем генерацию этого региона
		current_generating_region = next_key
		current_data = regions_data[next_key]          # берём уже созданный partial
		current_chunk_x = 0
		current_chunk_y = 0
		chunks_per_axis = int(Global.region_size / Global.chunk_size)
		#print(root.log_string, "GalaxyManager: Начинаем асинхронную генерацию астероидов для региона: ", next_key)






func _calc_star_params(star_size: float, star_type: String) -> Dictionary:
	# CHANGED: Реалистичные диапазоны масс (M☉) и эффективных температур (K) для типов звёзд главной последовательности
	#          На основе астрономических таблиц (OBAFGKM + brown dwarfs)
	#          norm = нормализация размера в пределах типа (0-1)
	var type_mins: Dictionary = {
		"brown":  100000.0,
		"red":    120000.0,
		"orange": 150000.0,
		"yellow": 225000.0,
		"white":  300000.0,
		"blue":   400000.0
	}
	var type_maxs: Dictionary = {
		"brown":  120000.0,
		"red":    150000.0,
		"orange": 225000.0,
		"yellow": 300000.0,
		"white":  400000.0,
		"blue":   1000000.0  # Произвольно большой для гигантов
	}
	var mass_mins: Dictionary = {
		"brown":  0.02,
		"red":    0.10,
		"orange": 0.50,
		"yellow": 0.80,
		"white":  1.50,
		"blue":   8.0
	}
	var mass_maxs: Dictionary = {
		"brown":  0.08,
		"red":    0.50,
		"orange": 0.90,
		"yellow": 1.10,
		"white":  2.50,
		"blue":   40.0
	}
	var temp_mins: Dictionary = {
		"brown":  1000,
		"red":    2500,
		"orange": 3700,
		"yellow": 5200,
		"white":  7500,
		"blue":   12000
	}
	var temp_maxs: Dictionary = {
		"brown":  2500,
		"red":    3800,
		"orange": 5200,
		"yellow": 6000,
		"white":  10000,
		"blue":   35000
	}
	
	var type_min: float = type_mins[star_type]
	var type_max: float = type_maxs[star_type]
	var norm: float = clamp((star_size - type_min) / (type_max - type_min), 0.0, 1.0)
	
	var mass: float = mass_mins[star_type] + norm * (mass_maxs[star_type] - mass_mins[star_type])
	var temp: float = temp_mins[star_type] + norm * (temp_maxs[star_type] - temp_mins[star_type])
	
	return {"mass": mass, "temp": temp}







func _calc_planet_params(planet_class: String, planet_type: String, planet_size: float) -> Dictionary:
	# Реалистичные диапазоны масс для планет на основе класса и типа
	#      Для rocky: в M_Earth (земных массах)
	#      Для gas: в M_Jup (юпитерианских массах, где 1 M_Jup ~ 318 M_Earth)
	#      norm = нормализация размера в пределах класса (0-1), аналогично звёздам
	var rocky_mass_mins := {
		"dwarf":      0.005,     # маленькие астероидоподобные
		"subearth":   0.08,      # меньше Меркурия — Марса
		"earthlike":  0.4,       # Венера ~ Земля ~ 0.8–1.5 M⊕
		"superearth": 1.8,       # 2–10 M⊕
	}
	var rocky_mass_maxs := {
		"dwarf":      0.08,
		"subearth":   0.4,
		"earthlike":  2.0,
		"superearth": 12.0,      # верхняя граница для скалистых
	}
	
	var gas_mass_mins := {
		"mini gas":   0.008,     # супер-мини-Нептуны ~ 2–8 M⊕
		"subgiant":   0.04,      # Нептун ~ Уран ~ 0.05 M_Jup
		"giant":      0.3,       # Сатурн ~ 0.3, Юпитер ~ 1
		"supergiant": 3.0,       # массивные горячие юпитеры и выше
	}
	var gas_mass_maxs := {
		"mini gas":   0.06,
		"subgiant":   0.25,
		"giant":      4.0,
		"supergiant": 13.0,      # граница перехода в коричневые карлики
	}
	
	
	# Диапазоны размеров для нормализации (игровые единицы, но используем для interp массы)
	var size_mins := {}
	var size_maxs := {}
	
	if planet_type == "rocky":
		size_mins = {
			"dwarf":      3.0  * 1000,
			"subearth":   9.0  * 1000,
			"earthlike":  16.0 * 1000,
			"superearth": 26.0 * 1000,
		}
		size_maxs = {
			"dwarf":      8.0  * 1000,
			"subearth":   15.0 * 1000,
			"earthlike":  25.0 * 1000,
			"superearth": 35.0 * 1000,
		}
	else:  # gas
		size_mins = {
			"mini gas":   36.0 * 1000,
			"subgiant":   51.0 * 1000,
			"giant":      66.0 * 1000,
			"supergiant": 81.0 * 1000,
		}
		size_maxs = {
			"mini gas":   50.0 * 1000,
			"subgiant":   65.0 * 1000,
			"giant":      80.0 * 1000,
			"supergiant": 105.0* 1000,
		}
	
	var min_mass: float = 0.0
	var max_mass: float = 0.0
	var min_size: float = 0.0
	var max_size: float = 0.0
	
	if planet_type == "rocky":
		min_mass = rocky_mass_mins.get(planet_class, 0.1)
		max_mass = rocky_mass_maxs.get(planet_class, 10.0)
		min_size = size_mins.get(planet_class, 10000.0)
		max_size = size_maxs.get(planet_class, 30000.0)
	else:
		min_mass = gas_mass_mins.get(planet_class, 0.1)
		max_mass = gas_mass_maxs.get(planet_class, 13.0)
		min_size = size_mins.get(planet_class, 50000.0)
		max_size = size_maxs.get(planet_class, 100000.0)
	
	var norm: float = clamp((planet_size - min_size) / (max_size - min_size), 0.0, 1.0)
	var mass: float = min_mass + norm * (max_mass - min_mass)
	
	return {
		"mass"  : mass,
		# "radius": ...,   # если понадобится в дальнейшем
	}








func _generate_orbitals(rng: RandomNumberGenerator, region_key: Vector2) -> Dictionary:
	var data = {
		"star": null,
		"binary_star": null,
		"planets": [],
		"asteroid_belts": [],
	}
	
	var has_star = rng.randi_range(1, 100) <= 8
	if region_key == start_region_key:
		has_star = true
	
	if not has_star:
		return data
	
	var region_half = Global.region_size / 2.0
	var safe_margin = Global.chunk_size
	var max_orbital = region_half - safe_margin - Global.max_star_diameter
	
	# ─── Генерация главной звезды ───────────────────────────────
	var star_n_chunks = rng.randi_range(100, 500)
	var star_size = star_n_chunks * Global.planetary_chunk_size + rng.randi_range(-500, 500)
	var star_type: String
	
	if star_size < 120_000:    star_type = "brown"
	elif star_size < 150_000:  star_type = "red"
	elif star_size < 225_000:  star_type = "orange"
	elif star_size < 300_000:  star_type = "yellow"
	elif star_size < 400_000:  star_type = "white"
	else:                      star_type = "blue"
	
	var star_params = _calc_star_params(star_size, star_type)
	var star_mass: float = star_params["mass"]
	var star_temp: float = star_params["temp"]
	
	
	data["star"] = {
		"type": star_type,
		"size": star_size,
		"mass": star_mass,
		"temp": star_temp,
		"class": "",  # пустой класс для звёзд
	}
	
	# ─── Планеты и возможная бинарная звезда ─────────────────────

	var prev_radius = star_size / 1.5 # доп. отступ от края звезды
	var total_mass = star_mass
	
	# Бинарная звезда
	var has_binary = rng.randi_range(1, 100) <= 30
	var binary_lum: float = 0.0
	
	if has_binary:
		var binary_n_chunks = int(star_n_chunks * rng.randf_range(0.3, 0.9))
		binary_n_chunks = clamp(binary_n_chunks, 30, star_n_chunks)
		var binary_size = binary_n_chunks * Global.planetary_chunk_size + rng.randi_range(-500, 500)
		binary_size = clamp(binary_size, 100_000.0, star_size)
		
		var binary_type: String
		if binary_size < 120_000:    binary_type = "brown"
		elif binary_size < 150_000:  binary_type = "red"
		elif binary_size < 225_000:  binary_type = "orange"
		elif binary_size < 300_000:  binary_type = "yellow"
		elif binary_size < 400_000:  binary_type = "white"
		else:                        binary_type = "blue"
		
		
		var binary_params = _calc_star_params(binary_size, binary_type)
		var binary_mass: float = binary_params["mass"]
		var binary_temp: float = binary_params["temp"]
		
		var orbital_radius = prev_radius + binary_size / 2 + rng.randf_range(0.1 * Global.AU, 0.3 * Global.AU)
		var a = orbital_radius / Global.AU
		var mu = 4 * PI * PI * star_mass
		var period_in_real_years = 2 * PI * sqrt(pow(a, 3) / mu)
		var orbital_period = period_in_real_years * 14.4 * 36
		
		var orbital_period_earth_days = period_in_real_years * 365.25
		
		data["binary_star"] = {
			"type": binary_type,
			"size": binary_size,
			"mass": binary_mass,
			"temp": binary_temp,
			"class": "",  # пустой класс для звёзд
			"orbital_radius": orbital_radius,
			"orbital_period": orbital_period,
			"initial_angle": rng.randf_range(0, 2 * PI),
			"period_in_real_years": period_in_real_years,
			"orbital_period_earth_days": orbital_period_earth_days
		}
		
		prev_radius = orbital_radius + binary_size / 1.5   # отступ для следующих орбит
		total_mass += binary_mass
	
	
	
	
	# === расчёт светимости для температуры (по закону обратных квадратов) ===
	const SUN_TEMP: float = 5772.0
	const SUN_SIZE: float = 250_000.0
	
	var R_ratio_primary: float = data["star"]["size"] / SUN_SIZE
	var curr_star_temp: float = data["star"]["temp"]
	var primary_lum: float = pow(R_ratio_primary, 2.0) * pow(curr_star_temp / SUN_TEMP, 4.0)
	
	if data["binary_star"] != null:
		var R_ratio_binary: float = data["binary_star"]["size"] / SUN_SIZE
		var bin_temp: float = data["binary_star"]["temp"]
		binary_lum = pow(R_ratio_binary, 2.0) * pow(bin_temp / SUN_TEMP, 4.0)
	
	
	var base = 2.0 + total_mass * 1.8          # у Солнца (~1 M☉) → ~3.8
	var max_planets: int = clamp(randi_range(0, int(base * 2.2)), 0, 10)
	var planet_count: int = rng.randi_range(0, max_planets)
	
	if region_key == start_region_key:
		planet_count = rng.randi_range(5, max_planets) if max_planets >= 5 else 5
	
	
	
	
	
	# Обычные планеты и пояса астероидов
	for i in range(planet_count):
		var is_belt = rng.randi_range(1, 100) <= 10 #  10% шанс на пояс вместо планеты
		var orbital_radius = prev_radius + rng.randf_range(0.05 * Global.AU, 0.15 * Global.AU) + i * rng.randf_range(0.1 * Global.AU, 0.2 * Global.AU)
		var size_for_orbit = null
		
		
		
		if is_belt:
			var thickness = rng.randf_range(0.2 * Global.AU, 0.4 * Global.AU)  # Толщина пояса
			orbital_radius += thickness / 2
			
			data["asteroid_belts"].append({
				"orbital_radius": orbital_radius,
				"thickness": thickness,
				"inner_radius": orbital_radius - thickness / 2,
				"outer_radius": orbital_radius + thickness / 2,
			})
			prev_radius = orbital_radius + thickness / 2
		
		
		
		
		
		else:
			var a = orbital_radius / Global.AU
			var mu = 4 * PI * PI * total_mass
			var period_in_real_years = 2 * PI * sqrt(pow(a, 3) / mu)
			var orbital_period = period_in_real_years * 14.4 * time_secs
			
			# === средняя температура планеты (на основе энергии ~ L / r²) ===
			var r_AU: float = orbital_radius / Global.AU
			var total_lum: float = primary_lum + binary_lum
			var flux_factor: float = total_lum / pow(r_AU, 2.0) # падение энергии по квадрату расстояния
			var t_kelvin: float = 255.0 * pow(flux_factor, 0.25) # (T ∝ F^{1/4}, приблизительно 15 °C при 1 AU для жёлтой 250k)
			var avg_temp: float = t_kelvin - 273
			
			
			
			var is_outer: bool = avg_temp < -100.0
			var gas_prob: float = 0.8 if is_outer else 0.1  # 80% gas за линией, 10% внутри
			var planet_type: String = "gas" if rng.randf() < gas_prob else "rocky"
			
			var planet_class: String = ""
			var planet_n_chunks: int = 0 #размер в планетарныйх чанках 1000х1000px
			var axial_rotation_speed = 0.0
			var planet_hue = 0.0
			
			
			
			
			
			if planet_type == "rocky":
				axial_rotation_speed = rng.randf_range(0.002, 0.01)
				var rocky_classes = ["dwarf", "subearth", "earthlike", "superearth"]
				planet_class = rocky_classes[rng.randi_range(0, rocky_classes.size() - 1)]
				match planet_class:
					"dwarf":         planet_n_chunks = rng.randi_range(3, 8)
					"subearth":      planet_n_chunks = rng.randi_range(9, 15)
					"earthlike":     planet_n_chunks = rng.randi_range(16, 25) # 20 - референс для земли. 
					"superearth":    planet_n_chunks = rng.randi_range(26, 35)

			else:  # gas
				axial_rotation_speed = rng.randf_range(0.005, 0.015)
				planet_hue = rng.randf()
				var gas_classes = ["mini gas", "subgiant", "giant", "supergiant"]
				planet_class = gas_classes[rng.randi_range(0, gas_classes.size() - 1)]
				match planet_class:
					"mini gas":     planet_n_chunks = rng.randi_range(36, 50)
					"subgiant":     planet_n_chunks = rng.randi_range(51, 65)
					"giant":        planet_n_chunks = rng.randi_range(66, 80)
					"supergiant":   planet_n_chunks = rng.randi_range(81, 105)
			
			
			var orbital_period_earth_days = period_in_real_years * 365.25  # в земных днях
			var axial_period_game_hours = (2 * PI / axial_rotation_speed) / 60.0 if axial_rotation_speed > 0 else 0.0  # в игровых часах
			
			
			var planet_size = planet_n_chunks * Global.planetary_chunk_size + rng.randi_range(-500, 500)
			var planet_params = _calc_planet_params(planet_class, planet_type, planet_size)
			var planet_mass: float = planet_params["mass"]
			
			var equator_length: float = planet_size * 2.0 + rng.randi_range(-500, 500) #условность ради генерации 2д карты планеты
			size_for_orbit = planet_size * 2
			
			data["planets"].append({
				"orbital_radius": orbital_radius,
				"orbital_period": orbital_period,
				"initial_angle": rng.randf_range(0, 2 * PI),
				"type": planet_type,
				"has_atmosphere": rng.randi_range(0, 1) == 1,
				"hue": planet_hue,
				"axial_rotation_speed": axial_rotation_speed,
				"avg_temperature": avg_temp,
				"size_n": planet_n_chunks, # данные для генерации карты поверхности, по факту высота карты в планетарных чанках
				"size": planet_size, # действительный размер объекта в космосе
				"equator_length": equator_length,
				"mass": planet_mass,
				"class": planet_class,
				"axial_period_game_hours": axial_period_game_hours,
				"period_in_real_years": period_in_real_years,
				"orbital_period_earth_days": orbital_period_earth_days,
				"moons": []
			})
		
		if not is_belt: # для пояса астероидов значение уже перезаписано
			prev_radius = orbital_radius + size_for_orbit
		
		
	for i in range(data["planets"].size()):
		var planet = data["planets"][i]
		var moons = _generate_moons(rng, planet, data["planets"], i, total_mass, primary_lum + binary_lum)
		planet["moons"] = moons
	
	
	# ───  внешний пояс (типа Койпера/Оорта) в конец, если есть звезда ─────────────────────
	if data["star"]:
		var outer_orbital_radius = prev_radius + rng.randf_range(1.0 * Global.AU, 3.0 * Global.AU)  # Больший отступ перед внешним поясом
		outer_orbital_radius = min(outer_orbital_radius, max_orbital)
		
		var max_possible_thickness = 2 * (max_orbital - outer_orbital_radius)
		var outer_thickness = rng.randf_range(3.0 * Global.AU, 6.0 * Global.AU)  # Гораздо шире
		outer_thickness = min(outer_thickness, max_possible_thickness) if max_possible_thickness > 0 else 0
		outer_orbital_radius += outer_thickness / 2
		
		if outer_thickness > 0:
			data["asteroid_belts"].append({
				"orbital_radius": outer_orbital_radius,
				"thickness": outer_thickness,
				"inner_radius": outer_orbital_radius - outer_thickness / 2,
				"outer_radius": outer_orbital_radius + outer_thickness / 2,
				"type": "outer"  # Тип для внешнего пояса
			})
	
	
	return data








func _generate_moons(rng: RandomNumberGenerator, planet: Dictionary, all_planets: Array, planet_index: int, total_star_mass: float, total_lum: float) -> Array:
	var moons: Array = []
	
	# Определяем максимальное количество спутников на основе массы и типа планеты
	var moon_count: int = 0
	if planet["type"] == "rocky":
		match planet["class"]:
			"dwarf":      moon_count = rng.randi_range(0, 1)
			"subearth":   moon_count = rng.randi_range(0, 1)
			"earthlike":  moon_count = rng.randi_range(0, 2)
			"superearth": moon_count = rng.randi_range(0, 2)
	else:  # gas
		match planet["class"]:
			"mini gas":   moon_count = rng.randi_range(0, 2)
			"subgiant":   moon_count = rng.randi_range(1, 2)
			"giant":      moon_count = rng.randi_range(1, 3)
			"supergiant": moon_count = rng.randi_range(1, 3)
	
	if moon_count == 0:
		return moons
	
	
	
	
	var rocky_classes = ["dwarf", "subearth", "earthlike"]
	var parent_class_idx = rocky_classes.find(planet["class"]) if planet["type"] == "rocky" else -1
	
	if parent_class_idx == -1: # Обработка для "superearth", которая отсутствует в списке для лун
		parent_class_idx = 2
	
	if planet["type"] == "gas":
		parent_class_idx = clamp(parent_class_idx + rng.randi_range(0, 2), 0, rocky_classes.size() - 1)
	
	## Рассчитываем максимальный радиус для орбит спутников (Hill radius approximation)
	## Чтобы избежать пересечения с соседними планетами: ~1/3 расстояния до ближайшего соседа
	#var hill_radius_approx: float = _estimate_hill_radius(planet, total_star_mass)
	#hill_radius_approx *= rng.randf_range(0.6, 0.9) # Игровая подгонка - сжимаем для избежания пересечения с соседями/регионом
	
	
	
	#рассчитываем максимально допустимую орбиту луны
	var min_half_distance: float = 1e10  # Большое значение по умолчанию (не ограничивает, если нет соседей)
	if planet_index > 0:
		var prev_planet = all_planets[planet_index - 1]
		var dist_to_prev = planet["orbital_radius"] - prev_planet["orbital_radius"]
		min_half_distance = min(min_half_distance, dist_to_prev / 2.0)
	if planet_index < all_planets.size() - 1:
		var next_planet = all_planets[planet_index + 1]
		var dist_to_next = next_planet["orbital_radius"] - planet["orbital_radius"]
		min_half_distance = min(min_half_distance, dist_to_next / 2.0)
	
	var max_moon_orbit_radius: float = min_half_distance
	
	
	
	
	var max_allowed_idx: int
	if planet["type"] == "rocky":
		if planet["class"] == "dwarf":
			max_allowed_idx = 0  # Допустим равный класс для dwarf
		else:
			max_allowed_idx = parent_class_idx - 1  # Всегда на 1 класс меньше для не-dwarf rocky
	else:  # gas
		max_allowed_idx = 2
	
	var prev_moon_radius = planet["size"] / 1.5 # небольшой отступ чтоб луна была не слишком близко
	
	
	


	for j in range(moon_count):
		
		var moon_class_idx: int = rng.randi_range(0, max_allowed_idx)
		var moon_class: String = rocky_classes[moon_class_idx]
		
		
		var min_chunks: int = 0
		var max_chunks: int = 0
		match moon_class:
			"dwarf":
				min_chunks = 3
				max_chunks = 8
			"subearth":
				min_chunks = 9
				max_chunks = 15
			"earthlike":
				min_chunks = 16
				max_chunks = 25
		
		# Корректировка max_chunks чтобы moon_n_chunks всегда < planet["size_n"]
		max_chunks = min(max_chunks, planet["size_n"] - 1)
		if max_chunks < min_chunks:
			continue  # Пропускаем луну, если невозможно выбрать меньший размер (редко)
		
		var moon_n_chunks: int = rng.randi_range(min_chunks, max_chunks)
		
		
		var moon_size: float = moon_n_chunks * Global.planetary_chunk_size + rng.randi_range(-500, 500)
		
		var moon_params = _calc_planet_params(moon_class, "rocky", moon_size)
		var moon_mass: float = moon_params["mass"]
		
		var attempted_radius: float = prev_moon_radius + rng.randf_range(2.0, 3.0) * moon_size  + j * rng.randf_range(0.5, 2.0) * moon_size
		if attempted_radius + moon_size / 2.0 + 1000.0 > max_moon_orbit_radius:
			continue
		# Орбитальный радиус спутника (относительно планеты, малый)

		var moon_orbital_radius: float = attempted_radius
		#moon_orbital_radius = min(moon_orbital_radius, hill_radius_approx)
		
		
		
		# Расчет периода (аналогично планетам, но вокруг массы планеты)
		var a: float = moon_orbital_radius / Global.AU
		var mu: float = 4 * PI * PI * planet["mass"]
		var period_in_real_years: float = 2 * PI * sqrt(pow(a, 3) / mu)
		var orbital_period: float = period_in_real_years * 14.4 * time_secs  # В игровых секундах
		var orbital_period_earth_days: float = period_in_real_years * 365.25
		
		# Температура: Почти как у планеты, но с небольшим вариациями (тень планеты и т.д.)
		var avg_temp: float = planet["avg_temperature"] + rng.randf_range(-10.0, 10.0)
		
		var axial_rotation_speed: float = rng.randf_range(0.0015, 0.012)
		var axial_period_game_hours: float = (2 * PI / axial_rotation_speed) / 60.0 if axial_rotation_speed > 0 else 24.0
		
		var equator_length: float = moon_size * 2.0 + rng.randi_range(-500, 500)
		
		moons.append({
			"orbital_radius": moon_orbital_radius,  # Относительно планеты
			"orbital_period": orbital_period,
			"initial_angle": rng.randf_range(0, 2 * PI),
			"type": "rocky",
			"has_atmosphere": rng.randi_range(0, 1) == 1 if moon_class in ["earthlike", "superearth"] else false,
			"axial_rotation_speed": axial_rotation_speed,
			"avg_temperature": avg_temp,
			"size_n": moon_n_chunks,
			"size": moon_size,
			"equator_length": equator_length,
			"mass": moon_mass,
			"class": moon_class,
			"axial_period_game_hours": axial_period_game_hours,
			"period_in_real_years": period_in_real_years,
			"orbital_period_earth_days": orbital_period_earth_days,
		})
		
		prev_moon_radius = moon_orbital_radius + moon_size / 2.0 + rng.randi_range(0.1, 0.5) * moon_size # Отступ для следующего
	
	
	
	return moons







# Вспомогательная функция — оценка радиуса сферы Хилла
func _estimate_hill_radius(planet: Dictionary, total_star_mass: float) -> float:
	const M_EARTH_TO_SUN: float = 0.000003  # ~3e-6 M_Sun
	const M_JUP_TO_SUN: float = 0.000954  # ~1/1047 M_Sun

	var m_planet_sun: float = planet["mass"] * (M_JUP_TO_SUN if planet["type"] == "gas" else M_EARTH_TO_SUN)
	var a: float = planet["orbital_radius"] / Global.AU
	var M_star: float = total_star_mass  # Уже в M_Sun

	# Приближённая формула радиуса Хилла
	var hill: float = a * pow(m_planet_sun / (3 * M_star), 1.0/3.0)
	return hill * Global.AU







# Отдельная функция для генерации астероидов в поясах
func generate_belt_asteroids(data: Dictionary, region_key: Vector2) -> void:
	var chunks_per_axis = int(Global.region_size / Global.chunk_size)
	var chunk_size = Global.chunk_size
	var region_size = Global.region_size
	var rng = _create_region_rng(region_key)  # Используем региональный RNG для reproducibility, но независимо от основного шума
	
	for belt in data["asteroid_belts"]:
		var orbital_radius = belt["orbital_radius"]
		var inner_radius = belt["inner_radius"]
		var outer_radius = belt["outer_radius"]
		var half_thickness = (outer_radius - inner_radius) / 2
		
		for cx in range(chunks_per_axis):
			for cy in range(chunks_per_axis):
				var chunk_key = Vector2(cx, cy)
				var chunk_center = (chunk_key + Vector2(0.5, 0.5)) * chunk_size - (region_size / 2) * Vector2(1, 1)
				var dist_to_star = chunk_center.length()
				
				if dist_to_star >= inner_radius and dist_to_star <= outer_radius:
					# Проверка безопасности is_chunk_safe_for_asteroids не нужна - астероидный шум ложится поверх пояса без проблем
					# Градиент плотности - max_prob в центре, линейно спадает к краям
					var dist_to_orbit = abs(dist_to_star - orbital_radius)
					#var density_factor = 1 - (dist_to_orbit / half_thickness)
					var density_factor = pow(1 - (dist_to_orbit / half_thickness), 2) # Квадратичный спад для более заметного градиента
					density_factor = clamp(density_factor, 0.0, 1.0)
					
					var belt_type = belt.get("type", "inner")
					var base_prob: int = 15 if belt_type == "inner" else 5
					
					# Смешивание с простыми числами (avalanche effect) + финальный hash, аналогично случайным астероидам
					var rx: int = int(region_key.x)
					var ry: int = int(region_key.y)
					var hash_val: int = base_seed
					hash_val = ((hash_val ^ rx) * 0x9e3779b9) ^ ry
					hash_val = ((hash_val ^ cx) * 0x9e3779b9) ^ cy
					hash_val = ((hash_val ^ int(orbital_radius)) * 0x9e3779b9)  # ADDED: Добавляем orbital_radius в микс для уникальности пояса
					hash_val = hash(hash_val)  # Дополнительный слой рандомизации
						
					# Высокая вероятность (например, 50% базовая, умноженная на фактор)
					var belt_possibility: int = (hash_val % 100) + 1
					
					if belt_possibility <= int(base_prob * density_factor):  #  Используем hash_val напрямую для possibility, как в случайных астероидах
						var asteroid_count = 1  #  Можно сделать больше астероидов в поясе, но сейчас они вызывают слишком много лагов при большом количестве
						if data["chunk_asteroids"].has(chunk_key):
							data["chunk_asteroids"][chunk_key] += asteroid_count  #  Добавляем к существующим
						else:
							data["chunk_asteroids"][chunk_key] = asteroid_count






func _generate_factions_and_poi(rng: RandomNumberGenerator) -> Dictionary:
	var data = {
		"factions": [],
		"points_of_interest": [],
	}
	
	# Фракции
	if rng.randi_range(1, 100) <= 10:
		var faction_options = ["pirates", "federation", "aliens", "miners"]
		data["factions"].append(faction_options[rng.randi_range(0, faction_options.size()-1)])
		if rng.randi_range(1, 100) <= 50:
			data["factions"].append(faction_options[rng.randi_range(0, faction_options.size()-1)])
	
	# POI
	var poi_count = rng.randi_range(0, 2) if rng.randi_range(1, 100) <= 20 else 0
	for i in range(poi_count):
		data["points_of_interest"].append({
			"type": ["wreck", "anomaly", "station", "asteroid_field"][rng.randi_range(0, 3)],
			"position": Vector2(
				rng.randf_range(-Global.region_size/2, Global.region_size/2),
				rng.randf_range(-Global.region_size/2, Global.region_size/2)
			)
		})
	
	return data








func generate_region_data(region_key: Vector2, is_sync: bool = false) -> Dictionary:
	# предотвращаем повторную генерацию
	if regions_data.has(region_key):
		return regions_data[region_key]
	
	
	var data = create_partial_data(region_key)
	# Сохраняем partial-данные
	regions_data[region_key] = data
	
	# Астероиды
	chunks_per_axis = int(Global.region_size / Global.chunk_size)  # можно вынести в глобальную переменную, если часто используется
	
	if is_sync:
		generate_asteroids_sync(data, region_key)
		data["asteroids_generated"] = true
		_log_region_generated(region_key, data, true)
		
	else:
		if not generation_queue.has(region_key):
			generation_queue.append(region_key)
	
	return data









func create_partial_data(region_key: Vector2) -> Dictionary:
	var rng = _create_region_rng(region_key)
	
	var data = {
		"star": null,
		"binary_star": null,
		"planets": [],
		"factions": [],
		"points_of_interest": [],
		"chunk_asteroids": {},
		"asteroids_generated": false,
		"asteroid_belts": [],
	}
	
	var star_planets = _generate_orbitals(rng, region_key)
	data["star"]         = star_planets["star"]
	data["binary_star"]  = star_planets["binary_star"]
	data["planets"]      = star_planets["planets"]
	data["asteroid_belts"] = star_planets["asteroid_belts"]
	
	var extra = _generate_factions_and_poi(rng)
	data["factions"]          = extra["factions"]
	data["points_of_interest"] = extra["points_of_interest"]
	data["generation_time"] = Time.get_unix_time_from_system()
	
	return data







func generate_asteroids_sync(data: Dictionary, region_key: Vector2):
	var chunks_per_axis = int(Global.region_size / Global.chunk_size)
	for cx in range(chunks_per_axis):
		for cy in range(chunks_per_axis):
			var chunk_key = Vector2(cx, cy)
			var rx: int = int(region_key.x)
			var ry: int = int(region_key.y)
			var hash_val: int = base_seed
			hash_val = ((hash_val ^ rx) * 0x9e3779b9) ^ ry
			hash_val = ((hash_val ^ cx) * 0x9e3779b9) ^ cy
			hash_val = hash(hash_val)
			var asteroid_possibility: int = (hash_val % 1000) + 1
			
			if asteroid_possibility <= 2: #  <=2 для 0.2% (2/1000)
				#проверка на безопасность чанка перед генерацией
				if is_chunk_safe_for_asteroids(chunk_key, data):
					var asteroid_count = 1
					data["chunk_asteroids"][chunk_key] = asteroid_count
	generate_belt_asteroids(data, region_key)









func get_partial_data(region_key: Vector2) -> Dictionary:
	# Добавлено: Создаём partial данные, если их нет, без запуска генерации астероидов
	if not regions_data.has(region_key):
		regions_data[region_key] = create_partial_data(region_key)
	return regions_data[region_key]






func preload_asteroids_around(center_region: Vector2, radius: int = 1) -> void:
	# Добавлено: Предзагрузка генерации астероидов только для соседних регионов
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			var region_key = center_region + Vector2(x, y)
			# Добавлено: Обеспечиваем наличие partial данных
			var data = get_partial_data(region_key)
			# Добавлено: Добавляем в очередь генерации астероидов, если ещё не сгенерировано
			if not data["asteroids_generated"]:
				if not generation_queue.has(region_key):
					generation_queue.append(region_key)







func preload_regions_around(center_region: Vector2, radius = gen_radius):
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			var region_key = center_region + Vector2(x, y)
			get_partial_data(region_key)  # добавит в очередь если нужно
	
	
	
	# Вывод списка регионов с звёздами, планетами и их глобальными координатами
	#print(root.log_string, "GalaxyManager: preload_regions_around: Список регионов с звёздами:")
	#for region_key in regions_data.keys():
		#var region_data = regions_data[region_key]
		#if region_data["star"] != null:
			#print(root.log_string, " - Регион ", region_key, ": Звезда типа ", region_data["star"]["type"],", планет: ", region_data["planets"].size())
			#for i in range(region_data["planets"].size()):  # Используем range для индекса
				#var planet_data = region_data["planets"][i]
				#var planet_pos = Vector2(cos(planet_data["initial_angle"]), sin(planet_data["initial_angle"])) * planet_data["orbital_radius"]
				#print(root.log_string, "   - Планета ", i, " типа ", planet_data["type"], " в позиции: ", planet_pos)
	
	
	
	
	
# генерация/получение данных региона
func get_region_data(region_key: Vector2, force_sync: bool = false) -> Dictionary:
	
	var data = get_partial_data(region_key)
	
	
	if not data["asteroids_generated"]:
		if force_sync:
			# Закончить синхронно
			if current_generating_region == region_key:
				current_generating_region = Vector2.ZERO
				current_data = {}
				current_rng = null
				current_chunk_x = 0
				current_chunk_y = 0
				chunks_per_axis = 0
				generate_asteroids_sync(data, region_key)
				print(root.log_string, "GalaxyManager: Прервана асинхронная генерация для ", region_key, " → завершена синхронно")
			# Новое: Если в очереди — удаляем и генерируем синхронно
			elif generation_queue.has(region_key):
				generation_queue.erase(region_key)
				generate_asteroids_sync(data, region_key)
				print(root.log_string, "GalaxyManager: Удалён из очереди регион ", region_key, " → сгенерирован синхронно")
			else:
				generate_asteroids_sync(data, region_key)
			data["asteroids_generated"] = true
			#print(root.log_string, "GalaxyManager: Закончена синхронная генерация чанков для региона: ", region_key)
		else:
			if not generation_queue.has(region_key):
				generation_queue.append(region_key)
	
	return data







func is_chunk_safe_for_asteroids(chunk_key: Vector2, data: Dictionary) -> bool:
	var chunk_size = Global.chunk_size
	var region_size = Global.region_size
	# Центр чанка относительно центра региона (звезда в (0,0))
	var chunk_center = (chunk_key + Vector2(0.5, 0.5)) * chunk_size - (region_size / 2) * Vector2(1, 1)
	var dist_to_star = chunk_center.length()
	
	# Маржа безопасности: половина диагонали чанка
	var safe_margin = chunk_size * sqrt(2) / 2
	
	# Проверка главной звезды (фиксированная зона)
	if data["star"]:
		var star_diam = data["star"]["size"]
		var star_grav_r = star_diam * 2  # Как в star_node.gd: radius = size * 2 (size=диаметр)
		if dist_to_star < (star_grav_r + safe_margin) * 2 :
			return false
	
	# Проверка бинарной звезды (кольцевая зона вокруг главной)
	if data["binary_star"]:
		var bin_orb_r = data["binary_star"]["orbital_radius"]
		var bin_diam = data["binary_star"]["size"]
		var bin_grav_r = bin_diam * 2  # Аналогично главной звезде
		if abs(dist_to_star - bin_orb_r) < (bin_grav_r + safe_margin) * 2 :
			return false
	
	# Проверка планет (кольцевые зоны вокруг главной)
	for planet in data["planets"]:
		var pl_orb_r = planet["orbital_radius"]
		var pl_diam = planet["size"]
		var pl_grav_r = pl_diam  # Как в planet_marker_node.gd: radius = size (size=диаметр)
		if abs(dist_to_star - pl_orb_r) < (pl_grav_r + safe_margin) * 2 :
			return false
		for moon in planet.get("moons", []):
			# Центр чанка относительно планеты: но поскольку moon orb around planet, а planet around star - сложнее
			# Упрощенно: добавить маржу вокруг планеты для всех moons (hill_radius_approx, но здесь проверяем dist_to_star ~ pl_orb_r)
			# Для точности: но для астероидов в регионе, moons малы, так что расширяем зону планеты на max_moon_radius
			var max_moon_r: float = 0.0
			if moon.has("orbital_radius"):
				max_moon_r = max(max_moon_r, moon["orbital_radius"] + moon["size"] / 2.0)
			pl_grav_r += max_moon_r
			if abs(dist_to_star - planet["orbital_radius"]) < (pl_grav_r + safe_margin) * 2 :
				return false
	
	return true






func _log_region_generated(region_key: Vector2, data: Dictionary, is_sync: bool = false) -> void:
	var prefix = "синхронно" if is_sync else "асинхронно"
	print(root.log_string, "GalaxyManager: Регион ", region_key, " полностью сгенерирован ", prefix, " → ",
		"звезда: ", "есть" if data["star"] else "нет", ", ",
		"бинарная: ", "есть" if data["binary_star"] else "нет", ", ",
		"планет: ", data["planets"].size(), ", ",
		"поясов: ", data["asteroid_belts"].size(), ", ",
		"чанков с астероидами: ", data["chunk_asteroids"].size()
	)



###____________________КОНЕЦ СКРИПТА____________________###
