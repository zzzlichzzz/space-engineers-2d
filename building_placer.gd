extends Node2D

# Подгружаем для доступа к StructureResource.Phase (нужно для превью структур)
const StructureResource = preload("res://resources/structure_resource.gd")

var current_blueprint = null  # TileResource | StructureResource
var preview = null  # TileMapLayer (для тайлов) или Node2D (для структур)
var build_mode: bool = false

# === ПОВОРОТ СТРУКТУР ПРИ СТРОИТЕЛЬСТВЕ (Phase 1) ===
# 0 = North (0°), 1 = East (90° CW), 2 = South (180°), 3 = West (270° CW)
var current_structure_orientation: int = 0
const STRUCTURE_ORIENTATION_STEP = 1
const MAX_ATTACH_SNAP_DIST: float = 80.0

var last_snap_pos: Vector2 = Vector2.ZERO
var last_nearest_body: Node = null

var is_dragging_place: bool = false
var last_placed_cell: Vector2i = Vector2i(-9999, -9999)
var eraser_mode: bool = false

#var debug_building_placer: bool = true
var _debug_frame_counter: int = 0

@onready var root = Global.root
@onready var player: Node2D = get_parent()







func _ready():
	z_index = 999
	visible = false
	Global.building_placer = self
	set_process_input(true)
	print(root.log_string, "BuildingPlacer: зарегистрирован в Global")
	#if debug_building_placer:
		#print(root.log_string, "  [DEBUG] BuildingPlacer debug mode is ON. Set debug_building_placer = false to disable.")







func activate_build_mode(blueprint):
	if not blueprint:
		return
	current_blueprint = blueprint
	build_mode = true
	visible = true
	current_structure_orientation = 0  # сбрасываем поворот при выборе нового объекта
	_create_preview()
	# Принудительно позиционируем и обновляем превью сразу (с учётом текущей логики центрирования якорной клетки).
	if preview:
		var mouse_now = get_global_mouse_position()
		if current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null):
			var sz = current_blueprint.size if "size" in current_blueprint else Vector2i(2,1)
			var half_anchor = Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
			preview.global_position = mouse_now - half_anchor
		else:
			preview.global_position = mouse_now
	_update_preview_visual()
	print(root.log_string, "BuildingPlacer: режим строительства активирован → ", blueprint.display_name if "display_name" in blueprint else str(blueprint))

	#if debug_building_placer:
		#var is_struct = blueprint and (blueprint.has_method("get_occupied_cells") or blueprint.get("structure_name") != null)
		#print(root.log_string, "  [DEBUG] activate_build_mode | is_structure=", is_struct, " | has get_phase_visual=", blueprint.has_method("get_phase_visual") if blueprint else false)
		#if is_struct:
			#var pv = blueprint.get_phase_visual(StructureResource.Phase.BLUEPRINT) if blueprint.has_method("get_phase_visual") else {}
			#var tex = pv.get("texture") if pv else null
			#print(root.log_string, "  [DEBUG]   BLUEPRINT phase texture = ", tex)
			#if tex:
				#print(root.log_string, "  [DEBUG]   texture size = ", tex.get_size() if tex else "null")
				#print(root.log_string, "  [DEBUG]   texture resource_path = ", tex.resource_path if tex and "resource_path" in tex else "N/A")






func _create_preview():
	if preview:
		preview.queue_free()
	preview = null
	
	# === ПРЕДЫДУЩАЯ ВЕРСИЯ: всегда TileMapLayer для одного тайла ===
	# preview = TileMapLayer.new()
	# ...
	
	var is_structure = current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null)
	
	print(root.log_string, "  [DEBUG _create_preview] ENTRY - is_structure (duck) = ", is_structure, 
		" | has get_occupied_cells=", current_blueprint.has_method("get_occupied_cells") if current_blueprint else false,
		" | structure_name=", current_blueprint.get("structure_name") if current_blueprint else null)
	
	if is_structure:
		# === СТРУКТУРА (солнечная панель и т.д.) ===
		preview = Node2D.new()
		preview.name = "StructurePreview"
		preview.z_index = 2000
		var sprite = Sprite2D.new()
		
		var phase_vis = current_blueprint.get_phase_visual(StructureResource.Phase.BLUEPRINT)
		var custom_tex = phase_vis.get("texture") if phase_vis else null
		if custom_tex:
			sprite.texture = custom_tex
		else:
			sprite.texture = preload("res://Textures/building_icons/default_blueprint.png")
		
		sprite.modulate = Color(0.25, 0.85, 0.35, 0.7)
		sprite.centered = true
		
		var sz = current_blueprint.size if "size" in current_blueprint else Vector2i(2,1)
		var world_w = sz.x * Global.tile_size
		var world_h = sz.y * Global.tile_size
		
		if sprite.texture:
			var tex_size = sprite.texture.get_size()
			sprite.scale = Vector2(world_w / tex_size.x, world_h / tex_size.y)
		else:
			sprite.scale = Vector2(world_w / 64.0, world_h / 64.0)
		
		preview.add_child(sprite)
		add_child(preview)
		
		sprite.position = Vector2(world_w / 2.0, world_h / 2.0)
		
		# Начальное позиционирование превью структуры — центрируем якорную клетку под курсор (как у тайлов)
		var mouse_now = get_global_mouse_position()
		var half_anchor = Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
		preview.global_position = mouse_now - half_anchor

		#if debug_building_placer:
			#print(root.log_string, "  [DEBUG] _create_preview STRUCTURE")
			#print(root.log_string, "    preview name=", preview.name, " global_pos=", preview.global_position)
			#print(root.log_string, "    sprite.texture=", sprite.texture)
			#if sprite.texture:
				#print(root.log_string, "      texture size=", sprite.texture.get_size())
				#print(root.log_string, "      texture path=", sprite.texture.resource_path if "resource_path" in sprite.texture else "N/A")
			#print(root.log_string, "    sprite.scale=", sprite.scale, " sprite.position(local)=", sprite.position)
			#print(root.log_string, "    sprite.modulate=", sprite.modulate)
			#print(root.log_string, "    world size for structure=", Vector2(world_w, world_h))
			#print(root.log_string, "    preview in tree? ", preview.is_inside_tree())
	else:
		# === ОБЫЧНЫЙ ТАЙЛ ===
		preview = TileMapLayer.new()
		preview.tile_set = preload("res://tile_sets/tile_set_main.tres").duplicate()
		preview.scale = Vector2(0.5, 0.5)
		preview.modulate = Color(0.2, 0.8, 0.2, 0.65)
		preview.z_index = 2000
		add_child(preview)







func _process(_delta):
	if not build_mode or not current_blueprint or not preview:
		return
	
	#if debug_building_placer:
		#var looks_like_structure = current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null
		#if looks_like_structure:
			#print(root.log_string, "  [DEBUG _process TOP] Active with STRUCTURE. preview class=", preview.get_class() if preview else "null", " visible=", preview.visible if preview else false)
	
	# ДЕБАГ: печатаем eraser_mode в _process (раз в ~10 кадров, чтобы не спамить)
	#if Engine.get_process_frames() % 10 == 0:
		#print(root.log_string, "BuildingPlacer [PROCESS every 10f]: eraser_mode = ", eraser_mode, " | build_mode=", build_mode)
	
	
	var mouse_world = get_global_mouse_position()
	var nearest_body = _find_nearest_tiled_body(mouse_world)

	var snap_pos = mouse_world
	var target_rotation = 0.0

	var is_structure = current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null)
	
	if eraser_mode and nearest_body:
		var snapped_to_blueprint: bool = _update_eraser_preview(nearest_body, mouse_world)
		if snapped_to_blueprint:
			if preview:
				preview.global_rotation = nearest_body.rotation
			_update_preview_visual()
			last_snap_pos = preview.global_position if preview else mouse_world
			last_nearest_body = nearest_body
			return  # skip normal grid snapping for eraser
	
	
	if nearest_body and nearest_body.has_method("get_snap_position") and not eraser_mode:
		if is_structure:
			# Для структур даём свободу перемещения по всему телу.
			# Используем прямое проецирование курсора на сетку, без ограничения "только рядом с существующими тайлами".
			var cell = nearest_body.world_to_tile_cell(mouse_world)
			var cell_center_local = nearest_body.tile_map.map_to_local(cell) * nearest_body.tile_map.scale + nearest_body.tile_map.position
			snap_pos = nearest_body.to_global(cell_center_local)
		else:
			snap_pos = nearest_body.get_snap_position(mouse_world)
		
		target_rotation = nearest_body.rotation
	else:
		# Свободное размещение — наследуем поворот игрока
		if player:
			target_rotation = player.rotation

	# Всегда применяем итоговый поворот к превью (тайлы + структуры)
	if preview:
		preview.global_rotation = target_rotation


	if is_structure:
		# Для структур с собственной ориентацией: превью-контейнер ставим в snap_pos (центр якоря).
		# Общий поворот = поворот тела (если на корабле) + выбранная ориентация структуры.
		# sprite.position = base_offset (из get_visual, теперь всегда unrotated),
		# sprite.rotation=0. Это в точности повторяет модель контейнера в TiledBody.
		# При нажатии < > current_structure_orientation меняется — превью крутится вокруг якоря под курсором.
		preview.global_position = snap_pos
		var struct_angle: float = current_structure_orientation * PI / 2.0
		preview.global_rotation = target_rotation + struct_angle
		
		if preview is Node2D:
			var sprite = null
			if preview.get_child_count() > 0:
				sprite = preview.get_child(0)
			if sprite and sprite is Sprite2D:
				var phase_vis = current_blueprint.get_phase_visual(StructureResource.Phase.BLUEPRINT)
				var custom_tex = phase_vis.get("texture") if phase_vis else null
				if custom_tex:
					sprite.texture = custom_tex
				
				sprite.modulate = Color(0.25, 0.85, 0.35, 0.7)
				var sz = current_blueprint.size if "size" in current_blueprint else Vector2i(2,1)
				var w = sz.x * Global.tile_size
				var h = sz.y * Global.tile_size
				
				# Всегда base offset + нулевой rot спрайта. Поворот — на уровне preview-контейнера.
				sprite.position = current_blueprint.get_visual_sprite_local_position(0)
				sprite.rotation = 0.0

				#if debug_building_placer:
					#_debug_frame_counter += 1
					#if _debug_frame_counter % 15 == 0:
						#var sprite_global = sprite.get_global_transform().origin if sprite else Vector2.ZERO
						#print(root.log_string, "  [DEBUG _process] STRUCTURE PREVIEW")
						#print(root.log_string, "    snap_pos=", snap_pos, " preview.global_pos=", preview.global_position)
						#print(root.log_string, "    sprite.texture=", sprite.texture)
						#if sprite.texture:
							#print(root.log_string, "      tex size=", sprite.texture.get_size(), " path=", sprite.texture.resource_path if "resource_path" in sprite.texture else "N/A")
						#print(root.log_string, "    sprite.scale=", sprite.scale, " sprite.local_pos=", sprite.position)
						#print(root.log_string, "    sprite.global_pos≈", sprite_global)
						#print(root.log_string, "    sprite.modulate=", sprite.modulate, " visible=", sprite.visible)
						#print(root.log_string, "    preview.visible=", preview.visible, " in_tree=", preview.is_inside_tree())
	else:
		# Обычный тайл
		preview.global_rotation = target_rotation
		var half_tile = Vector2(16, 16).rotated(target_rotation)
		preview.global_position = snap_pos - half_tile
	
	_update_preview_visual()
	
	last_snap_pos = snap_pos
	last_nearest_body = nearest_body
	
		# Обычное поведение превью + drag
	if is_dragging_place and not _is_mouse_over_blocking_ui():
		pass
	
	#print("BuildingPlacer: preview active, mouse at ", get_global_mouse_position())







func _update_preview_visual():
	if not preview or not current_blueprint:
		return
	
	var is_structure = current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null)
	
	#if debug_building_placer:
		#print(root.log_string, "  [DEBUG _update_preview_visual] is_structure = ", is_structure)
	
	if is_structure:
		# Структуры — обновляем спрайт превью
		if preview is Node2D:
			var sprite = null
			if preview.get_child_count() > 0:
				sprite = preview.get_child(0)
			if sprite and sprite is Sprite2D:
				var phase_vis = current_blueprint.get_phase_visual(StructureResource.Phase.BLUEPRINT)
				var custom_tex = phase_vis.get("texture") if phase_vis else null
				if custom_tex:
					sprite.texture = custom_tex
				sprite.modulate = Color(1.0, 0.3, 0.3, 0.75) if eraser_mode else Color(0.25, 0.85, 0.35, 0.7)
				
				# Для consistency с телом: поворот только на preview (global_rotation), sprite всегда в base offset + rot 0.
				sprite.rotation = 0.0

				#if debug_building_placer:
					#print(root.log_string, "  [DEBUG _update_preview_visual] STRUCTURE")
					#print(root.log_string, "    sprite.texture after update=", sprite.texture)
					#if sprite.texture:
						#print(root.log_string, "      tex size=", sprite.texture.get_size())
					#print(root.log_string, "    sprite.position=", sprite.position, " scale=", sprite.scale)
			#else:
				#if debug_building_placer:
					#print(root.log_string, "  [DEBUG _update_preview_visual] STRUCTURE — SPRITE NOT FOUND! child_count=", preview.get_child_count())
		return
	
	# Обычные тайлы
	if preview is TileMapLayer and current_blueprint.has_method("get_phase_visual"):
		preview.clear()
		var visual = current_blueprint.get_phase_visual(0)
		if visual.has("source_id") and visual.has("atlas_coords"):
			preview.set_cell(Vector2i(0, 0), visual["source_id"], visual["atlas_coords"])
			preview.modulate = Color(1.0, 0.3, 0.3, 0.75) if eraser_mode else Color(0.2, 0.8, 0.2, 0.65)






#func _update_eraser_preview(nearest_body: Node, mouse_world: Vector2) -> bool:
	#"""Отдельная функция ластика: красное превью + прилипание к ближайшему СУЩЕСТВУЮЩЕМУ месту.
	#Приоритет: чертеж (BLUEPRINT) → любой занятый тайл/структура.
	#Никогда не прилипает к пустым клеткам рядом с телом."""
	#if not preview or not nearest_body:
		#return false
#
	#var closest_world_pos: Vector2 = Vector2.ZERO
	#
	#var min_dist := INF
	#var found_any := false
#
	## 1. Приоритет — чертежи (BLUEPRINT структуры)
	#var structs = nearest_body.get("placed_structures") if nearest_body.get("placed_structures") != null else {}
	#var closest_anchor: Vector2i = Vector2i(-9999, -9999)
	#for anchor in structs.keys():
		#var data = structs[anchor]
		#if data.get("phase") == StructureResource.Phase.BLUEPRINT:
			#var world_pos = nearest_body.to_global(Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size*0.5, Global.tile_size*0.5))
			#var d = world_pos.distance_to(mouse_world)
			#if d < min_dist:
				#min_dist = d
				#closest_world_pos = world_pos
				#found_any = true
	#
	#if closest_anchor != Vector2i(-9999, -9999):
		## используем _get_cell_center_local для корректного центра якоря
		#var anchor_center_local = nearest_body._get_cell_center_local(closest_anchor) if nearest_body.has_method("_get_cell_center_local") else (Vector2(closest_anchor) + Vector2(0.5, 0.5)) * Global.tile_size
		#var world_pos = nearest_body.to_global(anchor_center_local)
#
		#if preview is Node2D:
			#preview.global_position = world_pos
		#else:
			#var half_tile = Vector2(16, 16).rotated(nearest_body.rotation)
			#preview.global_position = world_pos - half_tile
	#
	### 2. Если чертежей нет — ищем ближайший занятый тайл или любую структуру
	##if not found_any:
		### Foreground tiles
		##for cell in nearest_body.tile_map.get_used_cells():
			##var cell_local = nearest_body._get_cell_center_local(cell) if nearest_body.has_method("_get_cell_center_local") else (Vector2(cell) + Vector2(0.5, 0.5)) * Global.tile_size
			##var world_pos = nearest_body.to_global(cell_local)
			##var d = world_pos.distance_to(mouse_world)
			##if d < min_dist:
				##min_dist = d
				##closest_world_pos = world_pos
				##found_any = true
##
		### Background tiles
		##for cell in nearest_body.background_tile_map.get_used_cells():
			##var cell_local = nearest_body._get_cell_center_local(cell) if nearest_body.has_method("_get_cell_center_local") else (Vector2(cell) + Vector2(0.5, 0.5)) * Global.tile_size
			##var world_pos = nearest_body.to_global(cell_local)
			##var d = world_pos.distance_to(mouse_world)
			##if d < min_dist:
				##min_dist = d
				##closest_world_pos = world_pos
				##found_any = true
##
		### Any structures
		##for anchor in structs.keys():
			##var data = structs[anchor]
			##var res = data.get("resource")
			##if not res: continue
			##var ori: int = data.get("orientation", 0)
			##var tile_center = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
			##var base_off: Vector2 = res.get_visual_sprite_local_position(0) if res.has_method("get_visual_sprite_local_position") else Vector2.ZERO
			##var rotated_off: Vector2 = res.get_rotated_local_offset(base_off, ori) if res.has_method("get_rotated_local_offset") else base_off
			##var world_pos = nearest_body.to_global(tile_center + rotated_off)
			##var d = world_pos.distance_to(mouse_world)
			##if d < min_dist:
				##min_dist = d
				##closest_world_pos = world_pos
				##found_any = true
##
	##if found_any:
		### правильное позиционирование превью в зависимости от его типа
		### (TileMapLayer для обычных тайлов требует смещения на half_tile, как в основном коде)
		##if preview is TileMapLayer:
			##var half_tile = Vector2(16, 16).rotated(nearest_body.rotation)
			##preview.global_position = closest_world_pos - half_tile
		##else:
			##preview.global_position = closest_world_pos
#
		#preview.global_rotation = nearest_body.rotation
		#return true
	##else:
		##return false
		##print(root.log_string, "BuildingPlacer [ERASER]: no blueprint found nearby")
	#return false





func _update_eraser_preview(nearest_body: Node, mouse_world: Vector2) -> bool:
	"""Отдельная функция ластика: прилипает к чертежам (структуры Phase.BLUEPRINT + тайлы в blueprint/constructing).
	Приоритет: структуры-чертежи → незаконченные тайлы."""
	if not preview or not nearest_body:
		return false

	var min_dist := INF
	var best_pos: Vector2 = Vector2.ZERO
	var found := false

	# 1. Структуры в состоянии чертежа (приоритет)
	var structs = nearest_body.get("placed_structures") if nearest_body.get("placed_structures") != null else {}
	for anchor in structs.keys():
		var data = structs[anchor]
		if data.get("phase") == StructureResource.Phase.BLUEPRINT:
			var world_pos = nearest_body.to_global(Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5))
			var d = world_pos.distance_to(mouse_world)
			if d < min_dist:
				min_dist = d
				best_pos = world_pos
				found = true

	# 2. Тайлы в blueprint / constructing фазе
	for cell in nearest_body.tile_map.get_used_cells():
		var phase = nearest_body.tile_phase.get(cell, TileResource.Phase.COMPLETED)
		if phase == TileResource.Phase.BLUEPRINT:
			var cell_local = nearest_body._get_cell_center_local(cell) if nearest_body.has_method("_get_cell_center_local") else (Vector2(cell) + Vector2(0.5, 0.5)) * Global.tile_size
			var world_pos = nearest_body.to_global(cell_local)
			var d = world_pos.distance_to(mouse_world)
			if d < min_dist:
				min_dist = d
				best_pos = world_pos
				found = true

	for cell in nearest_body.background_tile_map.get_used_cells():
		var phase = nearest_body.background_tile_phase.get(cell, TileResource.Phase.COMPLETED)
		if phase == TileResource.Phase.BLUEPRINT:
			var cell_local = nearest_body._get_cell_center_local(cell) if nearest_body.has_method("_get_cell_center_local") else (Vector2(cell) + Vector2(0.5, 0.5)) * Global.tile_size
			var world_pos = nearest_body.to_global(cell_local)
			var d = world_pos.distance_to(mouse_world)
			if d < min_dist:
				min_dist = d
				best_pos = world_pos
				found = true
	
	
	if found:
		# правильное позиционирование превью в зависимости от его типа
		# (TileMapLayer для обычных тайлов требует смещения на half_tile, как в основном коде)
		if preview is TileMapLayer:
			var half_tile = Vector2(16, 16).rotated(nearest_body.rotation)
			preview.global_position = best_pos - half_tile
		else:
			preview.global_position = best_pos

		preview.global_rotation = nearest_body.rotation
		return true

	return false






func _find_nearest_tiled_body(pos: Vector2) -> Node:
	var bodies = get_tree().get_nodes_in_group("rigid_bodies")
	var closest = null
	var min_dist = INF
	for body in bodies:
		if not is_instance_valid(body) or not body.has_method("get_snap_position"):
			continue
		
		
		var min_d: float = INF
		
		# 1. Проверяем foreground + background тайлы (используем существующий _get_cell_center_local)
		var fg_cells = body.tile_map.get_used_cells() if body.has_node("TileMapLayer") else []
		for cell in fg_cells:
			var cell_local = body._get_cell_center_local(cell) if body.has_method("_get_cell_center_local") else (Vector2(cell) + Vector2(0.5, 0.5)) * Global.tile_size
			var cell_world = body.to_global(cell_local)
			var dd = cell_world.distance_to(pos)
			if dd < min_d:
				min_d = dd
		
		var bg_cells = body.background_tile_map.get_used_cells() if body.has_node("BackgroundBody/BackgroundTileMapLayer") else []
		for cell in bg_cells:
			var cell_local = body._get_cell_center_local(cell) if body.has_method("_get_cell_center_local") else (Vector2(cell) + Vector2(0.5, 0.5)) * Global.tile_size
			var cell_world = body.to_global(cell_local)
			var dd = cell_world.distance_to(pos)
			if dd < min_d:
				min_d = dd
			
			
		# 2. Проверяем структуры (их визуальные центры с учётом orientation)
		var structs = body.get("placed_structures") if body.get("placed_structures") != null else {}
		for anchor in structs.keys():
			var data = structs[anchor]
			var res = data.get("resource")
			if not res:
				continue
			var ori: int = data.get("orientation", 0)
			var tile_center = Vector2(anchor) * Global.tile_size + Vector2(Global.tile_size * 0.5, Global.tile_size * 0.5)
			var base_off: Vector2 = res.get_visual_sprite_local_position(0) if res.has_method("get_visual_sprite_local_position") else Vector2.ZERO
			var rotated_off: Vector2 = res.get_rotated_local_offset(base_off, ori) if res.has_method("get_rotated_local_offset") else base_off
			var struct_world = body.to_global(tile_center + rotated_off)
			var dd = struct_world.distance_to(pos)
			if dd < min_d:
				min_d = dd
		
		# Если на теле вообще ничего нет (пустой body) — используем расстояние до origin как fallback
		if min_d == INF:
			min_d = body.global_position.distance_to(pos)
		
		var dist_to_player = player.global_position.distance_to(body.global_position) if player else 999999
		
		if min_d < min_dist and min_d < MAX_ATTACH_SNAP_DIST and dist_to_player < 1200.0:
			min_dist = min_d
			closest = body
	
	return closest







func _input(event):
	if not build_mode:
		return
	
	if Global.ui_manager and Global.ui_manager.is_paused:	# ДОБАВЛЕНО: полное отключение при открытой паузе
		return
	
	if _is_mouse_over_blocking_ui():
		return
	
	
	# === РЕЖИМ ЛАСТИКА (Ctrl) ===
	var was_eraser = eraser_mode
	eraser_mode = Input.is_action_pressed("building_mode_eraser")
	
	if eraser_mode != was_eraser:
		print(root.log_string, "BuildingPlacer [INPUT]: eraser_mode = ", eraser_mode)
	
	
	
	# === ПОВОРОТ СТРУКТУР (< и >) ===
	if event is InputEventKey and event.pressed:
		var is_structure = current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null)
		if is_structure and current_blueprint.is_rotatable:
			if Input.is_action_pressed("build_rotate_ccw"):
				current_structure_orientation = (current_structure_orientation - STRUCTURE_ORIENTATION_STEP + 4) % 4
				get_viewport().set_input_as_handled()
				return
			elif Input.is_action_pressed("build_rotate_cw"):
				current_structure_orientation = (current_structure_orientation + STRUCTURE_ORIENTATION_STEP) % 4
				get_viewport().set_input_as_handled()
				return
	
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_place_blueprint()
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_build_mode()







func _is_mouse_over_blocking_ui() -> bool:
	if Global.ui_manager and Global.ui_manager.is_paused:
		return true

	var mouse_pos = get_viewport().get_mouse_position()
	var h = Global.ui_manager.hud if Global.ui_manager else null
	if not h: return false

	var uis = []
	if h.inventory_ui and h.inventory_ui.visible: uis.append(h.inventory_ui)
	if h.crafting_ui and h.crafting_ui.visible: uis.append(h.crafting_ui)
	if h.map_ui and h.map_ui.visible: uis.append(h.map_ui)
	if h.building_ui and h.building_ui.visible: uis.append(h.building_ui)
	if h.quick_access_scene and h.quick_access_scene.visible: uis.append(h.quick_access_scene)

	for ui_root in uis:
		if _is_control_or_child_under_mouse(ui_root, mouse_pos):
			return true

	return false






func _is_control_or_child_under_mouse(node: Node, mouse_pos: Vector2) -> bool:
	if node is Control and node.visible:
		if node.get_global_rect().has_point(mouse_pos):
			return true
	for child in node.get_children():
		if _is_control_or_child_under_mouse(child, mouse_pos):
			return true
	return false






func _would_disconnect_background_blueprints(body: Node, cell_to_remove: Vector2i) -> bool:
	"""Возвращает true, если удаление этого фонового тайла разорвёт связность всего тела.
	Учитываются ВСЕ существующие фоновые тайлы (готовые + чертежи)."""
	var bg_cells: Array[Vector2i] = body.background_tile_map.get_used_cells()

	# Временно исключаем удаляемый тайл
	bg_cells = bg_cells.filter(func(c): return c != cell_to_remove)

	if bg_cells.size() <= 1:
		return false

	var visited: Dictionary = {}
	_flood_fill_background_blueprint(body, bg_cells[0], bg_cells, visited)

	return visited.size() < bg_cells.size()







func _flood_fill_background_blueprint(body: Node, start: Vector2i, all_cells: Array[Vector2i], visited: Dictionary):
	var to_visit: Array[Vector2i] = [start]
	visited[start] = true

	while to_visit.size() > 0:
		var current = to_visit.pop_front()
		for offset in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var neighbor = current + offset
			if neighbor in all_cells and not visited.has(neighbor):
				visited[neighbor] = true
				to_visit.append(neighbor)





func _place_blueprint():
	if not current_blueprint or not preview:
		return
	
	if eraser_mode:
		if last_nearest_body:
			_erase_blueprint(last_nearest_body, last_snap_pos)
		return
	
	var place_world_pos = last_snap_pos
	var nearest = last_nearest_body
	
	var is_structure = current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null)
	var placed_on_existing = false
	
	if nearest:
		var cell = nearest.world_to_tile_cell(place_world_pos)
		
		if is_structure:
			# === СТРУКТУРА ===
			var proposed_occupied = []
			if current_blueprint.is_rotatable:
				proposed_occupied = current_blueprint.get_occupied_cells_rotated(cell, current_structure_orientation)
			else:
				proposed_occupied = current_blueprint.get_occupied_cells(cell)
			
			var can_place = true
			for c in proposed_occupied:
				if nearest._is_main_layer_occupied(c):
					can_place = false
					break
			
			if can_place and not nearest._is_valid_connected_for_structure(cell, proposed_occupied):
				can_place = false
			
			if can_place:
				await nearest.place_structure_blueprint(cell, current_blueprint, current_structure_orientation)
				placed_on_existing = true
			else:
				print(root.log_string, "BuildingPlacer: не удалось пристроить структуру к существующему телу")
		
		else:
			# === ОБЫЧНЫЙ ТАЙЛ ===
			var target_is_background = nearest.background_tile_map.get_cell_source_id(cell) == -1
			
			if not target_is_background:
				if nearest._get_structure_at_cell(cell):
					print(root.log_string, "BuildingPlacer: нельзя поставить тайл на основном слое поверх структуры")
					return
			
			# === КЛЮЧЕВОЕ ИСПРАВЛЕНИЕ ===
			var cell_center_local = nearest.tile_map.map_to_local(cell) * nearest.tile_map.scale + nearest.tile_map.position
			var cell_center_world = nearest.to_global(cell_center_local)
			var dist_to_cell = place_world_pos.distance_to(cell_center_world)
			
			if dist_to_cell > (MAX_ATTACH_SNAP_DIST):
				print(root.log_string, "BuildingPlacer: курсор далеко от тела (", int(dist_to_cell), "px) — создаём новое тело")
			else:
				nearest.place_blueprint(cell, current_blueprint)
				nearest.update_collisions([cell])
				placed_on_existing = true
	
	# Fallback — создаём новое тело
	if not placed_on_existing:
		_create_new_floating_body()





func _erase_blueprint(body: Node, world_pos: Vector2):
	"""Удаляет чертеж (структуру или тайл в Phase.BLUEPRINT), к которому прилип ластик."""
	if not body or not is_instance_valid(body):
		return

	var cell: Vector2i = body.world_to_tile_cell(world_pos) if body.has_method("world_to_tile_cell") else Vector2i.ZERO

	# 1. Пробуем структуру-чертеж
	var structure_data = body._get_structure_at_cell(cell) if body.has_method("_get_structure_at_cell") else null
	if structure_data:
		var phase = structure_data.get("phase", StructureResource.Phase.COMPLETED)
		if phase == StructureResource.Phase.BLUEPRINT:
			var anchor: Vector2i = structure_data.get("anchor", cell)
			body.remove_structure(anchor)
			print(root.log_string, "BuildingPlacer [ERASER]: удалена структура-чертеж ", anchor)
			return

	# 2. Пробуем тайл-чертеж (foreground)
	var tile_phase = body.tile_phase.get(cell, TileResource.Phase.COMPLETED)
	if tile_phase == TileResource.Phase.BLUEPRINT:
		body.tile_map.set_cell(cell, -1)
		body.tile_phase.erase(cell)
		body.tile_block_names.erase(cell)
		body.tile_health.erase(cell)
		body.tile_construction.erase(cell)
		body.apply_edge_tiles()
		body.update_body_after_tile_change([cell])
		print(root.log_string, "BuildingPlacer [ERASER]: удалён тайл-чертеж ", cell)
		return

	# 3. Пробуем тайл-чертеж (background)
	var bg_phase = body.background_tile_phase.get(cell, TileResource.Phase.COMPLETED)
	if bg_phase == TileResource.Phase.BLUEPRINT:
		if _would_disconnect_background_blueprints(body, cell):
			print(root.log_string, "BuildingPlacer [ERASER]: нельзя удалить — тело разделится на части")
			return
		body.background_tile_map.set_cell(cell, -1)
		body.background_tile_phase.erase(cell)
		body.background_tile_block_names.erase(cell)
		body.background_tile_health.erase(cell)
		body.background_tile_construction.erase(cell)
		body.apply_background_edge_tiles()
		body.update_body_after_tile_change([cell])
		print(root.log_string, "BuildingPlacer [ERASER]: удалён фоновый тайл-чертеж ", cell)
		return

	print(root.log_string, "BuildingPlacer [ERASER]: ничего не найдено для удаления в ", cell)






func _create_new_floating_body():
	"""Создаёт новое независимое тело (когда snap не сработал или размещение на существующем теле невозможно)."""
	var new_body = preload("res://tiled_body_scene.tscn").instantiate()
	new_body.need_generate = false
	new_body.is_restored = false
	
	var game_world = Global.root.get_node_or_null("game_world_scene")
	var target_parent = game_world.current_sub_scene if game_world and game_world.current_sub_scene else get_tree().current_scene
	
	target_parent.add_child(new_body)
	print(root.log_string, "BuildingPlacer: создано НОВОЕ СВОБОДНОЕ тело (snap не сработал / размещение на существующем невозможно)")
	
	await new_body.ensure_ready()
	var cell = Vector2i(0, 0)
	
	var is_structure = current_blueprint and (current_blueprint.has_method("get_occupied_cells") or current_blueprint.get("structure_name") != null)
	
	if is_structure:
		await new_body.place_structure_blueprint(cell, current_blueprint, current_structure_orientation)
	else:
		await new_body.place_blueprint(cell, current_blueprint)
		await new_body.update_collisions([cell])
	
	# Корректируем позицию нового тела под превью
	var tile_size = Global.tile_size
	var cell_center_local = (Vector2(cell) + Vector2(0.5, 0.5)) * tile_size
	var current_cell_center_world = new_body.to_global(cell_center_local)
	new_body.position += last_snap_pos - current_cell_center_world
	
	# Применяем текущий поворот игрока (или тела, на котором он стоит)
	if player and is_instance_valid(player):
		new_body.rotation = player.rotation
	
	if not new_body.proximity_area:
		new_body.create_proximity_area()
	
	if new_body.proximity_area and player:
		if new_body.proximity_area.overlaps_body(player):
			new_body._on_proximity_entered(player)






#func _can_afford(inv: Node, blueprint: TileResource) -> bool:
	#for req in blueprint.build_requirements:
		#var needed = req.get("quantity", 0)
		#var has = 0
		#for item in inv.items:
			#if item and item.name == req.get("item_name"):
				#has += item.quantity
		#if has < needed:
			#return false
	#return true






#func _consume_requirements(inv: Node, blueprint: TileResource):
	#for req in blueprint.build_requirements:
		#var needed = req.get("quantity", 0)
		#inv.remove_item_by_name(req.get("item_name"), needed)






func _cancel_build_mode():
	build_mode = false
	current_blueprint = null
	current_structure_orientation = 0
	if preview:
		preview.queue_free()
		preview = null
	visible = false
	
	###____________________КОНЕЦ СКРИПТА____________________###
