class_name ThrustEngine
extends RefCounted

### ThrustEngine — логический объект одного двигателя (не Node, не добавляется в дерево).
### Получает от ThrustManager команду (power 0..1 + gimbal angle).
### Предоставляет вектор тяги (с учётом ориентации структуры и текущего gimbal)
### и точку приложения (локальную относительно тела).
### Реальное применение силы/импульса — через TiledBody (с учётом layered 4-stage).

var anchor: Vector2i
var resource: StructureResource

var local_pos: Vector2          # точка приложения тяги (обычно nozzle) в локальных координатах тела
var base_facing: Vector2       # unit-вектор направления силы тяги БЕЗ gimbal, с учётом orientation структуры

var max_thrust: float = 5000.0
var max_gimbal_rad: float = deg_to_rad(45.0)

var current_power: float = 0.0    # 0..1, задаётся менеджером
var current_gimbal: float = 0.0   # в радианах, задаётся менеджером

# Для дебага
var last_world_force: Vector2 = Vector2.ZERO
var last_world_pos: Vector2 = Vector2.ZERO

var power_smoothing: float = 0.01     # чем ниже — тем больше инерции (0.2–0.35 хорошо)
var gimbal_smoothing: float = 0.01







func setup_from_placed_structure(anchor: Vector2i, res: StructureResource, ori: int, cd: Dictionary) -> void:
	self.anchor = anchor
	self.resource = res

	max_thrust = cd.get("max_thrust", 5000.0)
	max_gimbal_rad = deg_to_rad( cd.get("max_gimbal_deg", 20.0) )

	 # Центр якорной клетки
	var tile_size = Global.tile_size
	var tile_center = Vector2(anchor) * tile_size + Vector2(tile_size * 0.5, tile_size * 0.5)

	 # Точка приложения вектора тяги — центр структуры двигателя (как просил пользователь).
	 # Используем get_visual_sprite_local_position(0) для offset до центра (unrotated),
	 # затем rotate с помощью get_rotated_local_offset чтобы получить в body-local после ori.
	var center_offset: Vector2 = Vector2.ZERO
	if res.has_method("get_visual_sprite_local_position"):
		center_offset = res.get_visual_sprite_local_position(0)
	var rotated_center: Vector2 = res.get_rotated_local_offset(center_offset, ori) if res.has_method("get_rotated_local_offset") else center_offset
	local_pos = tile_center + rotated_center

	 # Базовое направление тяги (сила на корабль) — используем ТОЧНО тот же поворот,
	 # что и для occupied_cells (через get_rotated_local_offset).
	 # Это гарантирует, что вектор тяги позиционирован правильно относительно ориентации и положения двигателя.
	var default_facing = Vector2(0, -1)  # для ori=0: сила "вверх"
	base_facing = res.get_rotated_local_offset(default_facing, ori) if res.has_method("get_rotated_local_offset") else default_facing
	# +90° CCW (PI/2) как просил пользователь, чтобы вектор был правильно относительно положения двигателя.
	base_facing = base_facing.rotated( PI / 2.0 )

	current_power = 0.0
	current_gimbal = 0.0






"""Менеджер отдаёт команду этому двигателю."""
func command_thrust(power: float, gimbal: float) -> void:
	var target_power = clamp(power, 0.0, 1.0)
	var target_gimbal = clamp(gimbal, -max_gimbal_rad, max_gimbal_rad)

	# При явной команде "выключить" — гасим сразу и полностью
	if target_power == 0.0:
		current_power = 0.0
	else:
		current_power = lerp(current_power, target_power, power_smoothing)

	# То же самое для gimbal'а
	if abs(target_gimbal) < 0.001:
		current_gimbal = 0.0
	else:
		current_gimbal = lerp(current_gimbal, target_gimbal, gimbal_smoothing)






func get_thrust_force_local() -> Vector2:
	var gimbaled = base_facing.rotated(current_gimbal)
	return gimbaled * current_power * max_thrust






func get_thrust_force_world(body: Node) -> Vector2:
	if not body:
		return Vector2.ZERO
	var local_f = get_thrust_force_local()
	# Поворот локального вектора в мировое пространство тела
	var w_f = local_f.rotated(body.rotation)
	last_world_force = w_f
	return w_f






func get_application_point_world(body: Node) -> Vector2:
	if not body:
		return Vector2.ZERO
	var w_pos = body.to_global(local_pos)
	last_world_pos = w_pos
	return w_pos






func get_debug_info() -> Dictionary:
	return {
		"power": current_power,
		"gimbal_deg": rad_to_deg(current_gimbal),
		"max_thrust": max_thrust,
		"local_pos": local_pos,
		"base_facing": base_facing
	}






# API for manager: get the nominal (no gimbal) facing in world space, without manager directly accessing internal base_facing
func get_nominal_world_facing(body: Node) -> Vector2:
	if not body:
		return base_facing
	return base_facing.rotated(body.rotation)






# Manager tells the engine: "I want thrust in this world direction (for contribution to desired force or torque),
# with this power. Engine internally computes the required gimbal (deviation angle) relative to its own base_facing
# and position/orientation, and applies the rotation to its vector. Manager does not touch or rewrite engine vector data.
func set_thrust_for_world_direction(desired_world_dir: Vector2, power: float, body: Node) -> void:
	if not body or desired_world_dir.length() < 0.001 or power <= 0.0:
		command_thrust(0.0, 0.0)
		return
	var my_nominal_w = get_nominal_world_facing(body)
	var delta = my_nominal_w.angle_to(desired_world_dir.normalized())
	var g = clamp(delta, -max_gimbal_rad, max_gimbal_rad)
	command_thrust(power, g)
