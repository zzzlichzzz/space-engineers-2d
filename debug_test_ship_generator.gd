### TEMPORARY DEBUG SCRIPT: Test ship generator for thrust/engines development
### Creates a randomized "ship" to test ThrustManager / balancer with varied CoM, lever arms, on_line counts, asymmetries.
### Randomizations (for stressing balance_engines far-first, real-measure step, <=0.001 off etc.):
### - random grid size (5..9 for width and height independently -> rectangular possible)
### - seat (captain chair) at approx center of grid, with RANDOM orientation/rotation (0-3)
### - random quantity of engines: pick random subset of unique perimeter border positions (N/E/S/W sides)
### - plus random removal of 0-2 engines after initial placement (asymmetry, different # on sides)
### - engines use correct cardinal orientations (3N/0E/1S/2W), placed protruding outward
###
### IMPORTANT: Fully simulates the construction pipeline (place_blueprint + force phase advance to COMPLETED)
### so that placed_structures, tile_*/background_* phases, health, construction progress, visuals, collisions,
### mass/COM and thrust_manager.rebuild_engines() are all populated exactly as real building would.
###
### Usage: Instantiated by space_scene after player spawn (one-shot, self-frees).
### Can be triggered manually too if needed.
### Each spawn produces different layout -> good for iterative balancer verification.

extends Node

const StructureResource = preload("res://resources/structure_resource.gd")
const TileResource = preload("res://resources/tile_resource.gd")

var _spawned = false
var log_prefix: String = "[DEBUG] "

func _ready():
	# Give the world/player a moment to fully initialize (chunks, camera, Global refs etc.)
	await get_tree().process_frame
	await get_tree().create_timer(0.35).timeout
	if _spawned:
		return
	await _spawn_test_ship()
	queue_free()

func _spawn_test_ship():
	if _spawned:
		return
	_spawned = true

	if Global.root and "log_string" in Global.root:
		log_prefix = Global.root.log_string

	var player = Global.get_player()
	if not player or not is_instance_valid(player):
		print(log_prefix, "DebugTestShipGenerator: player not ready, abort")
		return

	print(log_prefix, "DebugTestShipGenerator: === SPAWNING TEST THRUST SHIP ===")

	# Determine a good parent (same logic as building_placer for new bodies)
	var parent = player.get_parent()
	var gw = null
	if Global.root and Global.root.has_node("game_world_scene"):
		gw = Global.root.get_node("game_world_scene")
	if gw and gw.get("current_sub_scene") != null:
		var sub = gw.current_sub_scene
		if sub:
			parent = sub

	var ship = preload("res://tiled_body_scene.tscn").instantiate()
	ship.name = "DebugTestThrustShip"
	parent.add_child(ship)

	# Spawn near the player/character, with randomization in offset for variety
	var spawn_offset: Vector2 = Vector2(randf_range(300.0, 500.0), randf_range(-150.0, 150.0))
	ship.global_position = player.global_position + spawn_offset
	ship.set_sleeping(false)

	# Build content (async because place_ methods await ensure_ready + internal awaits)
	await _populate_complete_test_ship(ship)

	#print(log_prefix, "DebugTestShipGenerator: Test ship ready at ", ship.global_position,
		#" | randomized grid size + engine count + random chair rotation + random engine deletions | ThrustManager should see engines after rebuild.")

func _populate_complete_test_ship(ship: Node) -> void:
	await ship.ensure_ready()

	# === RANDOMIZED SIZE + CHAIR + ENGINES for balancer testing ===
	var rng := RandomNumberGenerator.new()
	rng.randomize()

	# Random grid size (rectangular ok -> varied CoM/lever distributions)
	var grid_w: int = rng.randi_range(5, 9)
	var grid_h: int = rng.randi_range(5, 9)
	var seat_anchor: Vector2i = Vector2i(grid_w / 2, grid_h / 2)
	var seat_ori: int = rng.randi_range(0, 3)  # random chair/seat rotation -> affects pilot reference if used

	# === BACKGROUND (фон) using iron_wall, random w/h ===
	var bg_res: TileResource = Global.get_tile_resource("iron_wall")
	if bg_res == null:
		print("DebugTestShipGenerator: ERROR - iron_wall TileResource not found!")
		return

	var bg_cells: Array[Vector2i] = []
	for x in range(grid_w):
		for y in range(grid_h):
			bg_cells.append(Vector2i(x, y))

	for cell in bg_cells:
		var success = await ship.place_blueprint(cell, bg_res)
		if not success:
			print("DebugTestShipGenerator: WARNING - place_blueprint failed at bg cell ", cell)

	# Force every background tile to COMPLETED phase (simulates full welder construction without consuming inventory)
	for cell in bg_cells:
		ship.background_tile_phase[cell] = TileResource.Phase.COMPLETED

		var vis: Dictionary = bg_res.get_phase_visual(TileResource.Phase.COMPLETED)
		ship.background_tile_map.set_cell(cell, vis.get("source_id", 0), vis.get("atlas_coords", Vector2i.ZERO))

		ship.background_tile_health[cell] = bg_res.max_health

		# Fill construction progress as if all resources were invested (so any future queries see it complete)
		var progress: Dictionary = {}
		for req in bg_res.build_requirements:
			progress[req.item_name] = req.quantity
		ship.background_tile_construction[cell] = progress
		ship.background_tile_block_names[cell] = bg_res.block_name

	# Trigger all the side effects that real construction does (mass, collisions, lighting, edges)
	await ship.update_body_after_tile_change([], true)

	# === STRUCTURES: seat (random ori) + random qty engines on perimeter + random removals ===
	#var seat_res: StructureResource = Global.get_structure_resource("captain_seat")
	#var engine_res: StructureResource = Global.get_structure_resource("engine_1x2")
	#if seat_res == null or engine_res == null:
		#print("DebugTestShipGenerator: ERROR - captain_seat or engine_1x2 StructureResource missing!")
		#return
#
	## Place captain_seat / chair with random rotation
	#var ok = await ship.place_structure_blueprint(seat_anchor, seat_res, seat_ori)
	#if ok:
		#_force_complete_structure(ship, seat_anchor, seat_res, seat_ori)
#
	## === RANDOM QUANTITY + RANDOM REMOVALS of engines (perimeter sides) ===
	## Build unique perimeter slots (N/E/S/W, corners deduped via seen; corners get the first side's ori)
	#var perimeter_slots: Array[Dictionary] = []
	#var seen_anchors := {}
	## North (y=0, protruding north, ori=3)
	#for x in range(grid_w):
		#var a := Vector2i(x, 0)
		#if not seen_anchors.has(a):
			#perimeter_slots.append( {"anchor": a, "ori": 3} )
			#seen_anchors[a] = true
	## East (x=max, protruding east, ori=0)
	#for y in range(grid_h):
		#var a := Vector2i(grid_w - 1, y)
		#if not seen_anchors.has(a):
			#perimeter_slots.append( {"anchor": a, "ori": 0} )
			#seen_anchors[a] = true
	## South (y=max, protruding south, ori=1)
	#for x in range(grid_w):
		#var a := Vector2i(x, grid_h - 1)
		#if not seen_anchors.has(a):
			#perimeter_slots.append( {"anchor": a, "ori": 1} )
			#seen_anchors[a] = true
	## West (x=0, protruding west, ori=2)
	#for y in range(grid_h):
		#var a := Vector2i(0, y)
		#if not seen_anchors.has(a):
			#perimeter_slots.append( {"anchor": a, "ori": 2} )
			#seen_anchors[a] = true
#
	## Choose random quantity: subset of slots (at least a few, up to all perimeter)
	#var max_possible := perimeter_slots.size()
	#var num_to_place: int = rng.randi_range( max(4, max_possible / 2), max_possible )
#
	## Pick random subset (no replacement)
	#var chosen_engines: Array[Dictionary] = []
	#var slot_indices := []
	#for i in range(max_possible):
		#slot_indices.append(i)
	#for _p in range(num_to_place):
		#if slot_indices.is_empty():
			#break
		#var pick := rng.randi_range(0, slot_indices.size() - 1)
		#var chosen_idx: int = slot_indices[pick]
		#slot_indices.remove_at(pick)
		#chosen_engines.append( perimeter_slots[chosen_idx] )
#
	## Place the randomly chosen engines (skip if somehow on seat anchor)
	#for ed in chosen_engines:
		#var a: Vector2i = ed.anchor
		#var o: int = ed.ori
		#if a == seat_anchor:
			#continue
		#ok = await ship.place_structure_blueprint(a, engine_res, o)
		#if ok:
			#_force_complete_structure(ship, a, engine_res, o)



# === STRUCTURES: seat (random ori) + NEW symmetric engines (2-4 per side, mirrored) ===  # [CHANGED]
	var seat_res: StructureResource = Global.get_structure_resource("captain_seat")
	var engine_res: StructureResource = Global.get_structure_resource("engine_1x2")
	if seat_res == null or engine_res == null:
		print("DebugTestShipGenerator: ERROR - captain_seat or engine_1x2 StructureResource missing!")
		return

	# Place captain_seat / chair with random rotation
	var ok = await ship.place_structure_blueprint(seat_anchor, seat_res, seat_ori)
	if ok:
		_force_complete_structure(ship, seat_anchor, seat_res, seat_ori)

	# === NEW: SYMMETRIC ENGINE PLACEMENT (2-4 per side) ===  # [NEW/CHANGED]
	# Replaces old random asymmetric + removals. Now always symmetric reflection (N<->S, E<->W, L<->R)
	# => predictable CoM at center, net torque ~0 (ideal for testing balance_engines, real-measure, off-by-0.001 etc)
	# Engines spaced with gaps/empty cells between them on each side so player can pass/walk between engines
	# OLD RANDOM LOGIC FULLY COMMENTED OUT (perimeter_slots, random subset, num_removals etc. preserved above in history)
	var num_per_side: int = rng.randi_range(2, 4)  # [CHANGED]
	var max_slots_h: int = grid_w - 2  # [CHANGED]
	var max_slots_v: int = grid_h - 2  # [CHANGED]
	var actual_num: int = num_per_side  # [CHANGED]
	if actual_num < 2:  # [CHANGED]
		actual_num = 2
	var max_allowed: int = min(max_slots_h, max_slots_v)  # [CHANGED]
	if actual_num > max_allowed:  # [CHANGED]
		actual_num = max_allowed

	# Place on all 4 sides using new symmetric helper (gaps via even lerp spacing + mirror safety)  # [CHANGED]
	var engine_sides := ["north", "south", "east", "west"]  # [CHANGED]
	for side in engine_sides:  # [CHANGED]
		var anchors: Array[Vector2i] = _get_symmetric_side_anchors(grid_w, grid_h, side, actual_num)  # [CHANGED]
		var ori: int = 3 if side == "north" else (1 if side == "south" else (0 if side == "east" else 2))  # [CHANGED]
		for a in anchors:  # [CHANGED]
			if a == seat_anchor:
				continue
			ok = await ship.place_structure_blueprint(a, engine_res, ori)
			if ok:
				_force_complete_structure(ship, a, engine_res, ori)




	# === Random removal of several engines (0-2) for extra asymmetry / different side counts ===
	#var num_removals: int = rng.randi_range(0, 2)
	#if num_removals > 0:
		#var engine_anchors_now: Array[Vector2i] = []
		#for anc in ship.placed_structures.keys():
			#var d = ship.placed_structures[anc]
			#if d.get("resource") == engine_res:
				#engine_anchors_now.append(anc)
		#for _r in range(num_removals):
			#if engine_anchors_now.size() <= 2:
				#break  # always leave at least 2 engines
			#var rmi := rng.randi_range(0, engine_anchors_now.size() - 1)
			#var to_rem: Vector2i = engine_anchors_now[rmi]
			#engine_anchors_now.remove_at(rmi)
			#if ship.has_method("remove_structure"):
				#ship.remove_structure(to_rem)
			#print(log_prefix, "DebugTestShipGenerator: randomly removed engine at ", to_rem, " (for asymmetry)")

	# Final mass + thrust registration + rebuild (after possible removals)
	ship.calculate_mass()
	if ship.thrust_manager and ship.thrust_manager.has_method("rebuild_engines"):
		ship.thrust_manager.rebuild_engines()

	ship.late_update_lighting(8)

	# Make sure it stays awake for testing
	ship.set_sleeping(false)
	if ship.background_body:
		ship.background_body.set_sleeping(false)


	# ====================== [DEBUG] ПОЛНАЯ ИЕРАРХИЯ УЗЛОВ СРАЗУ ПОСЛЕ ГЕНЕРАЦИИ ======================
	#print("\n========== [DEBUG GENERATOR] ИЕРАРХИЯ УЗЛОВ ТЕСТОВОГО КОРАБЛЯ ПОСЛЕ СОЗДАНИЯ ==========")
	#_print_node_tree(ship)
	#print("========== [DEBUG GENERATOR] КОНЕЦ ИЕРАРХИИ ==========\n")
	# ===========================================================================================

	# Report actual final randomized config (engines after placement + removals)
	var final_engine_count: int = 0
	if ship.thrust_manager and "engines" in ship.thrust_manager:
		final_engine_count = ship.thrust_manager.engines.size()

	print(log_prefix, "DebugTestShipGenerator: Ship ready. engines=", final_engine_count,
		  " | placed_structures=", ship.placed_structures.size())



func _get_symmetric_side_anchors(grid_w: int, grid_h: int, side: String, num: int) -> Array[Vector2i]:
	"""NEW HELPER: returns list of anchors for one side, symmetrically placed (mirror invariant) with even spacing.
	Spacing creates gaps/empty cells between engines so can pass/walk. Uses lerp + round + safety mirror.
	Excludes corners (starts at 1, ends at *-2) to avoid dedup issues and leave corner passage space."""  # [NEW]
	var anchors: Array[Vector2i] = []
	if num <= 0:
		return anchors
	var is_horiz: bool = side == "north" or side == "south"
	var first: int = 1
	var last: int
	var fixed: int
	var side_len: int
	if is_horiz:
		last = grid_w - 2
		fixed = 0 if side == "north" else grid_h - 1
		side_len = grid_w
	else:
		last = grid_h - 2
		fixed = 0 if side == "west" else grid_w - 1
		side_len = grid_h
	if last < first:
		return anchors  # too small grid
	# Evenly spaced positions from first to last (symmetric by construction + mirror safety)
	var positions: Array[int] = []
	for i in range(num):
		var t: float = 0.0 if num == 1 else float(i) / float(num - 1)
		var p: int = int(round(lerp(float(first), float(last), t)))
		positions.append(p)
	# Safety: force mirror symmetry if rounding made it asymmetric (rare for these sizes)
	for p in positions:
		var mp: int = side_len - 1 - p
		if not positions.has(mp):
			positions.append(mp)
	positions.sort()
	# Build anchors (may slightly exceed num if safety added, but count stays ~correct; ok for test)
	for p in positions:
		if is_horiz:
			anchors.append(Vector2i(p, fixed))
		else:
			anchors.append(Vector2i(fixed, p))
	return anchors






func _force_complete_structure(ship: Node, anchor: Vector2i, res: StructureResource, orientation: int) -> void:
	"""Обновляет визуал до COMPLETED без создания дубликатов (чистим детей контейнера)."""
	var data: Dictionary = ship.placed_structures.get(anchor)
	if data == null:
		print("DebugTestShipGenerator: _force_complete_structure - no data for anchor ", anchor)
		return

	data["phase"] = StructureResource.Phase.COMPLETED
	data["health"] = res.max_health

	var full_progress: Dictionary = {}
	for req in res.build_requirements:
		full_progress[req.item_name] = req.quantity
	data["construction"] = full_progress

	# === Берём существующий контейнер ===
	var container: Node2D = data.get("visual")
	if not container or not is_instance_valid(container):
		container = ship._create_structure_visual(anchor, res, StructureResource.Phase.COMPLETED, orientation)
		data["visual"] = container
		return

	# === Полностью очищаем содержимое контейнера ===
	for child in container.get_children():
		child.queue_free()

	# === Пересоздаём содержимое заново (Sprite + Nozzle/Fire) ===
	var vis = res.get_phase_visual(StructureResource.Phase.COMPLETED)

	var sprite = Sprite2D.new()
	sprite.texture = vis.get("texture") if vis.has("texture") else preload("res://Textures/building_icons/default_blueprint.png")
	sprite.modulate = vis.get("modulate", Color.WHITE)
	sprite.centered = true

	# === Правильный расчёт scale с учётом поворота (как в _create_structure_visual) ===
	var rotated_rel: Array[Vector2i] = []
	for rel in res.occupied_cells:
		rotated_rel.append(res._rotate_vec2i(rel, orientation))

	var min_x := 0
	var min_y := 0
	var max_x := 0
	var max_y := 0
	for c in rotated_rel:
		min_x = min(min_x, c.x)
		min_y = min(min_y, c.y)
		max_x = max(max_x, c.x)
		max_y = max(max_y, c.y)

	var rot_w = (max_x - min_x + 1) * Global.tile_size
	var rot_h = (max_y - min_y + 1) * Global.tile_size
	var tex_size = sprite.texture.get_size() if sprite.texture else Vector2(64, 64)

	if orientation % 2 == 1:
		sprite.scale = Vector2(rot_h / tex_size.x, rot_w / tex_size.y)
	else:
		sprite.scale = Vector2(rot_w / tex_size.x, rot_h / tex_size.y)

	# Позиция спрайта (как в оригинальной функции)
	sprite.position = res.get_visual_sprite_local_position(orientation)

	container.add_child(sprite)
	container.rotation = orientation * PI / 2.0

	# === Для двигателей добавляем Nozzle + Fire ===
	if res.custom_data.get("is_engine", false):
		var nozzle = Sprite2D.new()
		nozzle.name = "Nozzle"
		nozzle.texture = ship.engine_nozzle_texture
		nozzle.centered = true
		nozzle.z_index = -1
		sprite.add_child(nozzle)

		var fire = Sprite2D.new()
		fire.name = "Fire"
		fire.texture = ship.engine_fire_texture
		fire.centered = false
		fire.z_index = -1
		fire.position = Vector2(48, -32)
		nozzle.add_child(fire)

		data["nozzle"] = nozzle
		data["fire"] = fire

	# Пересоздаём коллизию
	var old_col = data.get("collision_shape")
	if old_col and is_instance_valid(old_col):
		old_col.queue_free()

	var new_col = ship._create_structure_collision(anchor, res, StructureResource.Phase.COMPLETED, orientation)
	data["collision_shape"] = new_col

	ship.calculate_mass()
	
	
	var structure_visual_count := 0
	for child in ship.get_children():
		if child.name.begins_with("Structure_"):
			structure_visual_count += 1

	#print(log_prefix, "DebugTestShipGenerator: Structure visuals in ship: ", structure_visual_count,
	#	  " | placed_structures: ", ship.placed_structures.size())



func _print_node_tree(node: Node, indent: int = 0) -> void:
	var prefix: String = "  ".repeat(indent)
	print(prefix + "• " + node.name + "  [" + node.get_class() + "]")
	for child in node.get_children():
		_print_node_tree(child, indent + 1)


###____________________END OF TEMP DEBUG GENERATOR____________________###
