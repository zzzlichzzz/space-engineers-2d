### tiled_body_lighting.gd - отдельный скрипт для узла LightingNode, управляющий шейдером освещения ###
extends Node2D

var parent: RigidBody2D
var color_rect: TextureRect
var original_viewport: SubViewport  # changed: переименовано из viewport для ясности
var shadowmap_viewport: SubViewport  # added: новый viewport для генерации shadow map
var tilemap_dup: TileMapLayer
var shadow_rect: ColorRect  # added: ColorRect внутри shadowmap_viewport для рендеринга shadowmap шейдера
var mask_tile_set = preload("res://tile_sets/lighting_mask_tile_set.tres")  # Предполагаем tileset с белым квадратом (64x64) для маски (filled=white, empty=transparent)

func init(p: RigidBody2D) -> void:
	parent = p
	
	# Создаем Viewport для генерации маски
	original_viewport = SubViewport.new()  # changed: переименовано
	original_viewport.transparent_bg = true
	original_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(original_viewport)
	
	# Дублируем TileMap для маски (будем использовать для fg и bg)
	tilemap_dup = TileMapLayer.new()
	# Дублируем TileSet и устанавливаем правильный tile_size, соответствующий effective размеру тайла в мире (учитывая scale)
	var dup_tile_set = mask_tile_set.duplicate()
	#dup_tile_set.tile_size.x = (parent.tile_map.tile_set.tile_size.x * parent.tile_map.scale).round()
	#dup_tile_set.tile_size.y = (parent.tile_map.tile_set.tile_size.y * parent.tile_map.scale).round()
	tilemap_dup.tile_set = dup_tile_set
	original_viewport.add_child(tilemap_dup)  # changed: добавляем в original_viewport
	
	# added: Создаем Viewport для генерации shadow map
	shadowmap_viewport = SubViewport.new()
	shadowmap_viewport.transparent_bg = true
	shadowmap_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(shadowmap_viewport)
	
	# added: ColorRect для рендеринга shadowmap шейдера
	shadow_rect = ColorRect.new()
	shadow_rect.material = ShaderMaterial.new()
	shadow_rect.material.shader = preload("res://resources/tiled_body_shadowmap.gdshader")  # added: preload shadowmap шейдера
	shadowmap_viewport.add_child(shadow_rect)
	
	# Создаем ColorRect для наложения шейдера
	color_rect = TextureRect.new()
	add_child(color_rect)
	#var canvas_material = CanvasItemMaterial.new() 
	#canvas_material.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL # Устанавливаем blend mode для затемнения (multiply)
	var blur_material = ShaderMaterial.new()  # changed: теперь blur_material вместо shader_material
	blur_material.shader = preload("res://resources/tiled_body_shadowmap_blur.gdshader")  # added: preload blur шейдера
	
	#временно отключено для работы с color rect
	color_rect.material = blur_material  # changed: используем blur_material
	color_rect.z_index = 400
	
	update_lighting()

func update_lighting() -> void:
	if not parent or not is_inside_tree(): return
	if parent.is_generating: return # никогда не обновляем, пока тело генерируется
	if not parent.tile_map or not parent.background_tile_map: return
	
	position = parent.tile_map.position
	
	
	# Получаем все уникальные клетки из fg и bg (оба блокируют свет)
	var fg_cells = parent.tile_map.get_used_cells()
	var bg_cells = parent.background_tile_map.get_used_cells()
	var all_cells = fg_cells + bg_cells
	
	for anchor in parent.placed_structures.keys():
		var data = parent.placed_structures[anchor]
		var occ: Array = data.get("occupied", [])
		for c in occ:
			if not all_cells.has(c):
				all_cells.append(c)
	
	var unique_cells = []
	for cell in all_cells:
		if not unique_cells.has(cell):
			unique_cells.append(cell)
	
	if unique_cells.is_empty():
		return
	
	# Вычисляем bounding box
	var min_x = unique_cells[0].x
	var max_x = unique_cells[0].x
	var min_y = unique_cells[0].y
	var max_y = unique_cells[0].y
	for cell in unique_cells:
		min_x = min(min_x, cell.x)
		max_x = max(max_x, cell.x)
		min_y = min(min_y, cell.y)
		max_y = max(max_y, cell.y)
	
	var tiles_width = max_x - min_x + 1
	var tiles_height = max_y - min_y + 1
	var effective_tile_size = parent.tile_map.tile_set.tile_size * parent.tile_map.scale.x
	var rect_size = Vector2(tiles_width, tiles_height) * effective_tile_size
	# Устанавливаем размер и позицию ColorRect

	
	
	
	#print(parent.root.log_string, "tiled_body_lighting: update_lighting: ColorRect (shadow) position set to: ", color_rect_center , " relative to tile_map.position: ", color_rect_center - parent.tile_map.position)
	#print(parent.root.log_string, "tiled_body_lighting: update_lighting: ColorRect (shadow) size set to: ", color_rect.size)
	
	
	
	# Устанавливаем размер Viewport (теперь соответствует пикселям, т.к. tile_size скорректирован)
	#original_viewport.size = Vector2i(rect_size.x, rect_size.y)  # changed: закомментировано старое

	var viewport_size = Vector2i(rect_size.x, rect_size.y);  # changed: используем original_viewport
	original_viewport.size =  viewport_size
	shadowmap_viewport.size = viewport_size
	
	
	color_rect.position = Vector2(min_x, min_y) * effective_tile_size
	color_rect.size = rect_size
	
	
	shadow_rect.position = Vector2.ZERO
	shadow_rect.size = viewport_size
	
	# Очищаем и обновляем дубликат TileMap для маски (смещаем клетки к (0,0))
	tilemap_dup.clear()
	tilemap_dup.position = Vector2(0, 0)
	tilemap_dup.scale = parent.tile_map.scale
	var min_cell = Vector2i(min_x, min_y)
	for cell in unique_cells:
		tilemap_dup.set_cell(cell - min_cell, 0, Vector2i(0, 0))  # Белый тайл для заполненных клеток
	
	# Обновляем рендер Viewport
	original_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE  # changed: original_viewport
	
	
	

	# added: Передаём параметры в shadowmap_material
	shadow_rect.material.set_shader_parameter("mask", original_viewport.get_texture())
	#shadow_rect.material.set_shader_parameter("light_dir", Vector2(1.0, 0.0))  # Пример: свет слева (настраиваемо)  # changed: теперь на shadow_rect
	shadow_rect.material.set_shader_parameter("num_tiles", Vector2(tiles_width, tiles_height))
	shadow_rect.material.set_shader_parameter("max_occlusion_dist", 10.0)
	shadow_rect.material.set_shader_parameter("step_size_tiles", 0.15)
	shadow_rect.material.set_shader_parameter("shadow_strength", 0.5)
	# added: occlusion_gamma и safe_distance, если они используются в shadowmap шейдере (добавьте по аналогии, если нужно)
	#shadow_rect.material.set_shader_parameter("occlusion_gamma", 0.5)
	#shadow_rect.material.set_shader_parameter("safe_distance", 0.01)
	
	# added: Обновляем рендер shadowmap_viewport
	shadowmap_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	
	# added: Устанавливаем texture для color_rect из shadowmap_viewport и параметр blur
	color_rect.texture = shadowmap_viewport.get_texture()
	color_rect.material.set_shader_parameter("blur_size", 16.0)  # было 16 # размер до 1 тайла
	
	# Force immediate update обоих viewport'ов
	original_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	shadowmap_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	
	# Маленькая защита от race condition в одном кадре
	await get_tree().process_frame
	
	
	
###____________________КОНЕЦ СКРИПТА____________________###
