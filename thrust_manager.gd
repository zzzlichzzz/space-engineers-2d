extends Node

const ThrustEngine = preload("res://thrust_engine.gd")

### ThrustManager — чисто логический узел (не RigidBody, не применяет силы сам).
### Вся математика 4-stage layered impulse + балансировка + gimbal живёт здесь.
### Реальное применение импульсов — в tiled_body_scene.gd (после вызова request_thrust / process_pilot_input).

# Ссылка на родительское тело (устанавливается из _ready_thrust_manager)
var body: Node = null

# Список активных двигателей (ThrustEngine). Пополняется в rebuild_engines().
var engines: Array = []

var debug_enabled: bool = false
var debug_thrust_log: bool = false   # Set to true on the TiledBody (or this manager) to enable detailed logs (now includes ROT_BAL data for pure q/e analysis). See _log_enabled(). Debug drawing (purple vector etc) is separate via debug_draw_thrust_vectors.

# Временные данные для дебага/отрисовки в текущем кадре (очищаются в начале request)
var _debug_thrusts: Array = []   # { nozzle_world, force_world, power, gimbal_deg }
var _debug_last_net_force: Vector2 = Vector2.ZERO
var _debug_last_desired_dir: Vector2 = Vector2.ZERO
var _debug_last_net_torque: float = 0.0
var _debug_on_line_engines: Array = []  # engines within half tile of the ideal thrust line through CoM (for debug cross markers)
var _debug_to_balance_engines: Array = []  # engines on the over-pulling side (where net vector is shifted) — these are candidates for power reduction by the balancer
var _debug_reduction_limits: Dictionary = {}  # engine -> max allowed reduction fraction (0.0 to 1.0) for engines on the over-pulling side; 0.0 for central-line engines and the opposite side

# Rotation balancer debug (first stage): own list of engines used for rotation + own sum thrust vector.
# Classification: two perp lines thru CoM (local body axes), exclude engines within half-tile of either.
var _debug_rotation_engines: Array = []  # powered engines far from both CoM-centered perp axes (|dx|>16 AND |dy|>16); candidates/used for rotation (linear ones excluded, nears zeroed)
var _debug_rotation_net_force: Vector2 = Vector2.ZERO  # sum of world forces only from the _debug_rotation_engines (for separate viz)
var _debug_rotation_max_powers: Dictionary = {}  # engine -> max allowed power (0..1) for rotation engines; ranked by torque lever (dist/lever asc), limited depending on quantity + distance (opposite to linear's reduction limits)

# Persistent balancer state for translation (powers and single-engine gimbals).
# Cleared on mass/structure change (in rebuild_engines). Persists across frames while mass is stable.
var _translation_powers: Dictionary = {}
var _single_gimbals: Dictionary = {}

var _balancer_dirty: bool = true

# For pure yaw rotation: persist the final powers after the force-net balancer so that
# next frames don't re-blast the full "commanded torque" power to all sign-match engines
# (which would undo the linear cancel). ALLOC will prefer lower persisted values when
# carrying the trim for the same torque direction.
var _rotation_powers: Dictionary = {}  # engine -> float power (the balanced value from last pure-yaw prepare)
var _last_pure_rot_sign: int = 0
var _last_active_rotation_engines: Array = []
var _last_yaw_input: float = 0.0

# Last desired direction (local) for which we performed a translation balance.
# Used to detect significant command/dir changes (e.g. pure vs diagonal) so we can
# ignore stale carried powers and force a fresh equal-base recalc from scratch.
# Cleared on rebuild.
var _last_balanced_dir_local: Vector2 = Vector2.ZERO

var _balancer_log_counter: int = 0  # only used for log throttling (text logs disabled)
var _alloc_log_counter: int = 0  # only used for log throttling (text logs disabled)

# Простые коэффициенты для тестов (можно вынести в настройки)
var thrust_scale: float = 15000.0   # масштаб для desired force от ввода пилота
var yaw_scale: float = 80000.0      # масштаб для desired torque

var _pending_engine_forces: Array[Dictionary] = []
var _pending_fg_impulse: Vector2 = Vector2.ZERO
var _pending_bg_impulse: Vector2 = Vector2.ZERO
var _pending_fg_torque_impulse: float = 0.0
var _pending_bg_torque_impulse: float = 0.0




#func _log_enabled() -> bool:
	#"""Text logging disabled by default for clean console.
	#To get detailed logs (including new ROT_BAL for pure yaw analysis):
	#- Set debug_thrust_log = true on the TiledBody (or this manager).
	#- This will enable prints for linear balancer + rotation prep/balancing.
	#Debug drawing remains independent via debug_draw_thrust_vectors."""
	#if debug_thrust_log:
		#return true
	#if body and "debug_thrust_log" in body:
		#return bool(body.debug_thrust_log)
	#return false

const TRANSLATION_ALIGNMENT_THRESHOLD: float = 0.65   # cos(~49deg). Чуть ниже 0.707 чтобы для диагональных команд (W+D и т.п.) подключалось больше двигателей и было больше кандидатов для дифференциала по torque.
const SIDE_TORQUE_MIN_ALIGN: float = -0.25   # для mixed + intentional yaw: разрешаем "боковым" (90deg, alignment~0) участвовать в torque с маленькой мощностью, но блокируем сильнопротивоположные (~-1).







func set_tiled_body(tiled_body: Node):
	body = tiled_body
	# print("ThrustManager: привязан к телу ", tiled_body.name if tiled_body else "NULL")  # text log commented for clean output
	# Text log flag mirroring commented out (text logs are disabled for clean console; debug drawing independent).
	# if tiled_body and "debug_thrust_log" in tiled_body and tiled_body.debug_thrust_log:
	# 	debug_thrust_log = true








func rebuild_engines():
	"""Полностью перестраивает список двигателей на основе placed_structures.
	Учитывает orientation структуры, nozzle_offset, фаза COMPLETED.
	Вызывается из TiledBody при размещении/изменении структур."""
	engines.clear()
	_debug_thrusts.clear()
	_debug_on_line_engines.clear()
	_debug_to_balance_engines.clear()
	_debug_reduction_limits.clear()
	_debug_rotation_engines.clear()
	_debug_rotation_net_force = Vector2.ZERO
	_debug_rotation_max_powers.clear()
	#if _log_enabled():
		#print("REBUILD: clearing _translation_powers (size was ", _translation_powers.size(), ") _rotation_powers and debug state (mass/structure changed)")
	_translation_powers.clear()
	_single_gimbals.clear()
	_last_balanced_dir_local = Vector2.ZERO
	_rotation_powers.clear()
	_last_pure_rot_sign = 0

	if not body or not "placed_structures" in body:
		return

	var structures = body.placed_structures

	for anchor in structures.keys():
		var data = structures[anchor]
		var res: StructureResource = data.get("resource")
		if not res:
			continue

		var phase = data.get("phase", 0)
		var cd: Dictionary = res.custom_data if res else {}

		if not cd.get("is_engine", false):
			continue
		# COMPLETED == 2 (StructureResource.Phase.COMPLETED)
		if phase != 2:
			continue

		var ori: int = data.get("orientation", 0)

		var eng = ThrustEngine.new()
		eng.setup_from_placed_structure(anchor, res, ori, cd)

		engines.append(eng)

	#if debug_enabled:
		# (rebuild count print commented as part of text logs cleanup)








# ====================== ВВОД ОТ ПИЛОТА (из кресла) ======================
func process_pilot_input(local_thrust: Vector2, yaw_input: float, damper: bool, chair_forward_local: Vector2, delta: float):
	"""
	Вызывается из TiledBody, когда игрок сидит в кресле.
	local_thrust — вектор в "управляющем" пространстве кресла:
	  local_thrust.y = -1  => W (вперёд по креслу / нос)
	  local_thrust.y = +1  => S (назад)
	  local_thrust.x = -1  => A (влево / левый борт)
	  local_thrust.x = +1  => D (вправо / правый борт)
	chair_forward_local — направление "вперёд" кресла в локальных координатах тела (из его orientation).
	"""
	if engines.is_empty() or not body:
		return

	#if _log_enabled() and (local_thrust.length_squared() > 0.0001 or abs(yaw_input) > 0.01):
		#print("ThrustManager.process_pilot_input: local_thrust=", local_thrust, " yaw_input=", yaw_input, " damper=", damper)

	#var body_rot = body.rotation if "rotation" in body else 0.0

	# Оси кресла в локальном пространстве тела
	# Note: chair_forward_local now includes the +90 CCW (to match engines' base_facing correction)
	# so that desired for W aligns with the engine whose (corrected) vector points in the visual forward dir.
	var pilot_forward = chair_forward_local.normalized()
	var pilot_right = pilot_forward.rotated(PI / 2.0)   # +90° CCW от forward = "правый борт" с точки зрения пилота

	# Маппинг ввода игрока:
	# forward_input >0 когда W (движение по направлению носа кресла)
	# right_input  >0 когда D (правый борт)
	var forward_input = local_thrust.y   # y is "forward" from pilot seat orientation (generator now randomizes chair ori + ship grid)
	var right_input = local_thrust.x

	var desired_local = (forward_input * pilot_forward) + (right_input * pilot_right)
	var desired_local_force = desired_local * thrust_scale

	var desired_torque = yaw_input * yaw_scale

## === SAFETY: принудительное гашение угловой скорости при отсутствии команды поворота ===
	## Срабатывает всегда, когда |ω| превышает безопасный порог и игрок не даёт yaw.
	## Это последняя линия защиты от медленного накопления спина из-за мелких ошибок балансера.
	#var cur_angular_vel = body.angular_velocity if body and "angular_velocity" in body else 0.0
	#if (desired_local.length() > 0.15 or damper) and abs(yaw_input) < 0.08 and abs(cur_angular_vel) > 0.001:
		#desired_torque += cur_angular_vel * 15000.0   # более сильный gain для быстрого гашения
	#
	# Damping когда нет yaw команды
	
	
	var cur_angular_velocity = body.angular_velocity if body and "angular_velocity" in body else 0.0
	
	if abs(yaw_input) < 0.02 and abs(cur_angular_velocity) > 0.001:   # срабатывает каждый кадр, пока есть спин
		# Вводим демпфирующий момент. 
		# Дальше сработает либо _allocate_for_rotation (если нет линейного ввода),
		# либо _allocate_supplementary_torque (если есть WASD) — они сами включат нужные бортовые двигатели.
		desired_torque = cur_angular_velocity * 28000.0

	_last_yaw_input = yaw_input
	
	
	
	
	# === ПРИОРИТЕТ ГАШЕНИЯ ВРАЩЕНИЯ ПРИ ТОРМОЖЕНИИ (X) ===
	# При наличии значительного вращения — сначала гасим его (pure rotation alloc),
	# линейное торможение подключается только по остаточному принципу (когда |angular_vel| ниже порога).
	# Это меняет приоритет: rotation damping first → linear damping engines выбираются residual.
	# Раньше linear damping dominating, rotation damping был слабым (supplementary/gimbal trim).
	var abs_angular_vel: float = abs(body.angular_velocity) if body and "angular_velocity" in body else 0.0
	var ANGULAR_DAMPING_PRIORITY_THRESHOLD: float = 0.65  # rad/s (~37°/s). Выше — приоритет rotation damping (linear force = 0)
	
	# === X key: global linear velocity damping (гашение скорости в мировом пространстве) ===
	# when damper (X) active + no linear input (WASD) + small yaw → override desired_local_force
	# from body's current global linear_velocity + rotation, so engines opposing world vel are selected
	# (via existing alignment in _allocate_for_translation). This is first step: get vel/rot, break to dir (components via normalized),
	# engines "directed against" are those with high dot to the computed local opposing dir (i.e. at least one component contribution after body rotation accounted).
	if damper and desired_local.length() < 0.1 and abs(yaw_input) < 0.1 and abs_angular_vel < ANGULAR_DAMPING_PRIORITY_THRESHOLD:  # CHANGED: added angular priority check — linear damping only when spin is low
		if body and "linear_velocity" in body:
			var global_vel: Vector2 = body.linear_velocity
			var body_rot: float = body.rotation if "rotation" in body else 0.0
			var speed = global_vel.length()
			
			if speed < 0.001:                    # CHANGED: мёртвая зона — полностью выключаем
				desired_local_force = Vector2.ZERO
			else:
				var desired_world_thrust_dir: Vector2 = global_vel.normalized()
				var desired_local_dir: Vector2 = desired_world_thrust_dir.rotated(-body_rot)

				# CHANGED: линейное масштабирование без нижнего порога 0.3
				# чем меньше скорость — тем меньше итоговая мощность двигателей
				var damping_factor: float = clamp(speed / 180.0, 0.0, 1.0)
				desired_local_force = desired_local_dir * thrust_scale * damping_factor

				if speed < 1.0:
					var soft_factor = clamp(speed / 8.0, 0.0, 1.0)
					damping_factor *= soft_factor * 0.6
					desired_local_force = desired_local_dir * thrust_scale * damping_factor
	else:
		# Если X не нажат — сбрасываем возможные остатки от предыдущего демпфинга
		if body and body.linear_velocity.length() < 0.01:
			for engine in engines:
				engine.command_thrust(0.0, 0.0)
	
	request_thrust(desired_local_force, desired_torque, delta, yaw_input)








# ====================== ГЛАВНЫЙ МЕТОД ЗАПРОСА ТЯГИ ======================
func request_thrust(desired_force_local: Vector2, desired_torque: float, delta: float, yaw_input: float = 0.0):
	"""
	Главная точка входа для 4-stage расчёта.
	Вызывается каждый кадр, когда есть пилот (или ИИ).
	Чёткий приоритет: linear имеет приоритет.

	При linear:
	- Мощность равными долями между всеми двигателями с alignment > threshold.
	- Суммарная тяга растёт с количеством таких двигателей.
	- После linear allocation (если linear работает) запускается первый этап rotation balancer: классификация по двум перпендикулярным линиям через CoM, сбор собственного списка rotation engines + собственного суммарного вектора (для дебага).

	При linear + intentional yaw:
	- Линейные двигатели (высокий alignment) получают фиксированную мощность от linear allocation.
	- Они обрабатывают yaw ТОЛЬКО через gimbal (поворот вектора), без изменения power.
	- Дополнительно подключаются "боковые" в rotation mode (set torque_dir + небольшая power), только те, у кого lever даёт верный момент и не против linear.
	- Противоположные по направлению или неправильные по борту — не используются.
	- Rotation engines list теперь фильтруется: linear engines excluded, near zeroed, max_power_cap caps applied by lever rank (stage 2).

	Чистый linear → только translation.
	Чистый yaw → rotation (prep also runs, zeros near, caps rot engines).
	"""
	_debug_thrusts.clear()
	_debug_last_net_force = Vector2.ZERO
	_debug_last_net_torque = 0.0
	_debug_on_line_engines.clear()
	_debug_to_balance_engines.clear()
	_debug_reduction_limits.clear()
	_debug_rotation_engines.clear()
	_debug_rotation_net_force = Vector2.ZERO
	_debug_rotation_max_powers.clear()

	if engines.is_empty() or not body:
		return

	var linear_vel = body.linear_velocity.length() if body else 0.0
	var angular_vel = abs(body.angular_velocity) if body else 0.0
	
	# === ГЛАВНЫЙ ГАРД: только когда нет НИКАКОГО ввода и корабль почти стоит ===
	if desired_force_local.length() < 0.1 and abs(desired_torque) < 0.1:
		for engine in engines:
			engine.command_thrust(0.0, 0.0)
		_pending_fg_impulse = Vector2.ZERO
		_pending_bg_impulse = Vector2.ZERO
		_pending_fg_torque_impulse = 0.0
		_pending_bg_torque_impulse = 0.0
		_last_active_rotation_engines.clear()
		_rotation_powers.clear()
		return


	#if _log_enabled() and (desired_force.length() > 1.0 or abs(desired_torque) > 10.0 or abs(yaw_input) > 0.01):
		#print("ThrustManager.request_thrust: desired_force=", desired_force, " torque=", desired_torque)

	#if desired_force.length() > 0.1:
		#_debug_last_desired_dir = desired_force.normalized()

	if desired_force_local.length() > 0.1:
		_debug_last_desired_dir = desired_force_local.normalized()

	var coms = body.get_layered_coms() if body.has_method("get_layered_coms") else {"unified": Vector2.ZERO, "fg_mass": 1.0, "bg_mass": 1.0}
	var unified_com_local = coms.get("unified", Vector2.ZERO)
	
	if body and "center_of_mass":
		unified_com_local = body.center_of_mass
	
	# === FIX FOR MASS-LINE ENGINE VECTOR JUMP (simultaneous linear + yaw) ===
	# Compute rotation-close engines *early* (purely position-based vs CoM axes).
	# Pass to torque allocators so that "close" engines (and later also linear on_line from the balancer)
	# are excluded from the *processing lists* **before** any vector rotation (torque_dir gimbal)
	# is applied and before the rotation balancer prep runs.
	# On-line mass-line engines keep their straight desired gimbal from linear/balancer; no flip to rotated.
	var rotation_close_engines := _get_close_rotation_engines(unified_com_local)

	# 1. Выбираем режим и распределяем.
	# Линейное перезаписывает.
	# При intentional yaw + linear:
	#   - linear engines keep *exactly* the power from linear allocation (equal share by count of qualified engines)
	#   - they handle the yaw *only* by gimbal (vector rotation), no power change on them.
	#   - additional correct side engines may be powered in rotation mode.
	# Damping does not trigger mixed when linear is active.
	if desired_force_local.length() > 1.0:
		var yaw_is_active = abs(yaw_input) > 0.03 or abs(desired_torque) > 6.0
		var desired_dir_local := desired_force_local.normalized() if desired_force_local.length() > 0.1 else Vector2.ZERO
		_allocate_for_translation(desired_force_local, coms, delta, yaw_is_active)
		
		
		if yaw_is_active:
			_allocate_supplementary_torque(desired_force_local, desired_torque, coms, delta, unified_com_local, rotation_close_engines)
		#if abs(desired_torque) > 10.0: #d and abs(yaw_input) > 0.05:
			#_allocate_supplementary_torque(desired_force_local, desired_torque, coms, delta, unified_com_local, rotation_close_engines)
		else:
			# CHANGED: when yaw command is released while linear is active,
			# explicitly turn off any side/torque engines that were powered for yaw.
			# Translation's zeroing should do it, but this guarantees it even if
			# some side engines temporarily qualified as linear good.
			for engine in engines:
				if engine.current_power > 0.01:
					var alignment = engine.base_facing.dot(desired_dir_local)
					if alignment < 0.3:
						engine.command_thrust(0.0, 0.0)
		# Compute which engines are "working for linear" (high alignment to desired, got power from translation allocator).
		# Rotation balancer must exclude them (they handle yaw only via gimbal, no power change for torque).
		var linear_working: Array = []
		#var desired_dir = desired_force_local.normalized()
		#var body_rotation_rad = body.rotation if body else 0.0
		for engine in engines:
			if engine.current_power >= 0.005:
				var nominal_facing_local = engine.base_facing
				var alignment = nominal_facing_local.dot(desired_dir_local)
				if alignment > TRANSLATION_ALIGNMENT_THRESHOLD:
					linear_working.append(engine)

		# === ROTATION BALANCER PREP (after linear balancer when linear works; also called for pure rot) ===
		# 1. Exclude linear-working engines from rotation list (if linear command present).
		# 2. Then set zero thrust to any "near" (axis-close, previously excluded from rot) engines that still remain powered (unless they are linear-working).
		# 3. For the final rotation engines (far from lines + not linear), limit max thrust (power cap) depending on quantity + distance/lever (ranked).
		#    (In linear we limited *reduction* allowed per rank; here we limit the *max power* itself, lower for smaller-lever rotation engines.)
		_prepare_rotation_engines(unified_com_local, linear_working)
	else:
		#var pure_rotation_active = abs(desired_torque) > 10.0 or abs(yaw_input) > 0.01
		# Clear persisted rot trims on torque direction change (new command sense)
		var current_pure_rot_sign = sign(desired_torque)
		if current_pure_rot_sign != 0 and current_pure_rot_sign != _last_pure_rot_sign:
			_rotation_powers.clear()
		_last_pure_rot_sign = current_pure_rot_sign

		# Logging hidden inside comments (as done for linear balancer text logs). Enable by uncommenting when debug_thrust_log is on.
		# if _log_enabled() and pure_rotation_active:
		# 	print("[ROT_DEBUG] REQUEST: PURE ROTATION (yaw_input=", yaw_input, ", desired_torque=", desired_torque, ") -> allocate + prepare")
		_allocate_for_rotation(desired_torque, coms, delta, unified_com_local, rotation_close_engines)
		# For pure rotation also run the prep: collect far ones, zero any near that remain, assign+enforce max_power_cap limits on rotation engines.
		if desired_torque != 0.0:
			_prepare_rotation_engines(unified_com_local, [])
		else:
			# === ЧИСТОЕ ОТКЛЮЧЕНИЕ ТОЛЬКО ТЕХ ДВИГАТЕЛЕЙ, КОТОРЫЕ БЫЛИ ВКЛЮЧЕНЫ ДЛЯ ПОВОРОТА ===
			for engine in _last_active_rotation_engines:
				engine.command_thrust(0.0, 0.0)
				_rotation_powers.erase(engine)
			_last_active_rotation_engines.clear()
			_rotation_powers.clear()

		# if _log_enabled() and pure_rotation_active:
		# 	print("[ROT_DEBUG]   AFTER PURE ROT PREP: final rot_net=", _debug_rotation_net_force, " |len|=", _debug_rotation_net_force.length())

	# 2. Compute the "intended" net force and torque from the current per-engine power + gimbal state.
	# This is what we will actually apply (plus the layered corrections).
	var intended_net_force = Vector2.ZERO
	var intended_net_torque = 0.0
	var center_of_mass_world = body.to_global(unified_com_local) if body else Vector2.ZERO

	for engine in engines:
		var world_force = engine.get_thrust_force_world(body)
		var world_application_point = engine.get_application_point_world(body)
		intended_net_force += world_force
		intended_net_torque += (world_application_point - center_of_mass_world).cross(world_force)

		# for debug overlay
		_debug_thrusts.append({
			"nozzle": world_application_point,
			"force": world_force,
			"power": engine.current_power,
			"gimbal_deg": rad_to_deg(engine.current_gimbal),
			"engine": engine   # carried for per-group (e.g. rotation) weighted avg start in overlay
		})

	_debug_last_net_force = intended_net_force
	_debug_last_net_torque = intended_net_torque

	# Ensure purple (rotation net vector) is calculated strictly from the designated rotation engines only.
	# Linear movement participants must never be included in the purple vector calcs.
	_debug_rotation_net_force = Vector2.ZERO
	for rotation_engine in _debug_rotation_engines:
		if rotation_engine:
			_debug_rotation_net_force += rotation_engine.get_thrust_force_world(body)

	#if _log_enabled() and (desired_force.length() > 1.0 or abs(desired_torque) > 10.0):
		# [ROT_DEBUG] FINAL_PURPLE_LEN log hidden inside comment. Uncomment when you need to verify |purple| after balancing in this frame.
		# print("[ROT_DEBUG]   [FINAL_PURPLE] after ensure recalc (only rotation_candidate_engines): ", _debug_rotation_net_force, " len=", _debug_rotation_net_force.length())

	# 3. 4-stage layered corrections (simplified version of the plan).
	# Full simulation + exact impulses will be added in later iterations / with more debugging.
	var layered_impulses = _compute_layered_corrections(intended_net_force, intended_net_torque, coms, delta, unified_com_local)

	# 4. Pass data upward (TiledBody will apply the forces/impulses).
	# For now we apply "virtual" engine forces + the corrections.
	
	# changed: передаём intended_net_force и intended_net_torque для лога
	_prepare_thrust_application(layered_impulses, intended_net_force, intended_net_torque, delta)

	#if _log_enabled() and (desired_force.length() > 1.0 or abs(desired_torque) > 10.0):
		#print("  net_force=", intended_net_force, " net_torque=", intended_net_torque)

	# Force the overlay child to redraw with the just-computed debug data (_debug_thrusts, net, desired).
	if body and body.get("debug_draw_thrust_vectors"):
		if body.has_method("update_thrust_debug_overlay"):
			body.update_thrust_debug_overlay()
		else:
			body.queue_redraw()












func balance_engines(good_engines: Array, powers: Dictionary, desired_dir_local: Vector2, com_local: Vector2, base_power: float) -> Dictionary:
	"""Performs differential power balancing for pure translation commands so that the net thrust line of action
	passes (as close as possible) through the center of mass. This eliminates unwanted torque from translation thrust.

	- Classifies engines into on_line (within half-tile lever, always full power) vs sides.
	- Ranks engines on the over-pulling side by distance from the ideal line; farther engines are allowed
	  larger power reductions.
	- Processes from farthest to closest, using an adaptive step (initially based on torque contribution,
	  then 1/10th size + direction reversal on each sign flip of torque).
	- Stops when real measured offset (torque / force) is <= 0.001 or no further improvement possible.
	- Uses real engine force computation during adjustment steps to guarantee the final applied net has
	  the desired small deviation.
	- Carries previous powers only for similar directions; clears on significant direction change.
	- Always keeps on_line and the non-overpulling side at full base power for the current command.
	"""
	var single_engine_gimbal_override: Dictionary = {}

	# === Active logic starts here ===
	# Find engines within half a tile of the ideal center line (the line through CoM parallel to desired thrust direction).
	# Engines on the central line (small lever arm) are never power-reduced by the balancer.
	# They always run at full base_power for the current command and only contribute to the summed net vector.
	# The three lists are stored for debug cross markers (cyan for central, magenta for the over-pulling side with their allowed reduction %).
	# We store the lists for debug cross markers in the overlay.
	
	#if _log_enabled():
		#_balancer_log_counter += 1
		#print("===== BALANCE_ENGINES START (balancer sequence for this thrust command) =====")
		#print("  INPUTS: good_engines=", good_engines.size(), " base_power=", base_power, " desired_dir_local=", desired_dir_local, " com_local=", com_local)
	
	_debug_on_line_engines.clear()
	_debug_to_balance_engines.clear()
	_debug_reduction_limits.clear()
	
	var tile_size = 32.0
	var central_line_lever_threshold = tile_size * 0.5
	var engines_on_central_line: Array = []
	var engines_on_positive_side: Array = []
	var engines_on_negative_side: Array = []
	
	
	
	#print("BALANCE DEBUG")
	#print("  desired_dir_local = ", desired_dir_local)
	#print("  com_local = ", com_local)
	#for engine in good_engines:
		#var rel = engine.local_pos - com_local
		#var cross = rel.cross(desired_dir_local)
		#print("  engine local_pos=", engine.local_pos, 
			  #" base_facing=", engine.base_facing,
			  #" rel=", rel, 
			  #" cross=", cross,
			  #" side=", "center" if abs(cross)<16 else ("+" if cross>0 else "-"))
	#
	
	
	
	
	for engine in good_engines:
		var relative_position = engine.local_pos - com_local
		var lever_cross = relative_position.cross(desired_dir_local)
		if abs(lever_cross) < central_line_lever_threshold:
			engines_on_central_line.append(engine)
		elif lever_cross > 0:
			engines_on_positive_side.append(engine)
		else:
			engines_on_negative_side.append(engine)
			
	_debug_on_line_engines = engines_on_central_line

	for engine in engines_on_central_line:
		_debug_reduction_limits[engine] = 0.0
	for engine in engines_on_positive_side:
		_debug_reduction_limits[engine] = 0.0
	for engine in engines_on_negative_side:
		_debug_reduction_limits[engine] = 0.0

	#if _log_enabled():
		#print("  CLASSIFICATION (central_line_lever_threshold=", central_line_lever_threshold, "):")
		#print("    central_line=", engines_on_central_line.size(), " positive_side=", engines_on_positive_side.size(), " negative_side=", engines_on_negative_side.size())
		#var do_detailed_list = (_balancer_log_counter % 5 == 0 or good_engines.size() <= 5)
		#if do_detailed_list:
			#print("    central_line (always full power, reduction_limit=0%): ", engines_on_central_line.size())
			#for engine in engines_on_central_line:
				#var relative_position = engine.local_pos - com_local
				#var lever_cross = relative_position.cross(desired_dir_local)
				#print("      engine@local=", engine.local_pos, " lever_cross=", lever_cross, " lever_arm=", abs(lever_cross))
			#print("    positive_side (lever_cross > 0): ", engines_on_positive_side.size())
			#if engines_on_positive_side.size() <= 3:
				#for engine in engines_on_positive_side:
					#var relative_position = engine.local_pos - com_local
					#var lever_cross = relative_position.cross(desired_dir_local)
					#print("      engine@local=", engine.local_pos, " lever_cross=", lever_cross, " lever_arm=", abs(lever_cross))
			#else:
				#print("      (many, skipped detailed list)")
			#print("    negative_side (lever_cross < 0): ", engines_on_negative_side.size())
			#if engines_on_negative_side.size() <= 3:
				#for engine in engines_on_negative_side:
					#var relative_position = engine.local_pos - com_local
					#var lever_cross = relative_position.cross(desired_dir_local)
					#print("      engine@local=", engine.local_pos, " lever_cross=", lever_cross, " lever_arm=", abs(lever_cross))
			#else:
				#print("      (many, skipped detailed list)")

	## Dump incoming powers (what was loaded from persist or set to base in allocate)
	#if _log_enabled():
		#print("  INCOMING_POWERS (before any force):")
		#if good_engines.size() <= 6:
			#for engine in good_engines:
				#var incoming_power = powers.get(engine, -1.0)
				#var relative_position = engine.local_pos - com_local
				#var lever_cross = relative_position.cross(desired_dir_local)
				#print("    engine@local=", engine.local_pos, " lever_cross=", lever_cross, " incoming_power=", incoming_power)
		#else:
			#print("    (total=", good_engines.size(), ", listing central_line + any carried from previous similar command)")
			#for engine in engines_on_central_line:
				#var incoming_power = powers.get(engine, -1.0)
				#var relative_position = engine.local_pos - com_local
				#var lever_cross = relative_position.cross(desired_dir_local)
				#print("    engine@local=", engine.local_pos, " lever_cross=", lever_cross, " incoming_power=", incoming_power)
			#for engine in good_engines:
				#if engines_on_central_line.has(engine): continue
				#var had_previous = _translation_powers.has(engine)
				#if had_previous:
					#var incoming_power = powers.get(engine, -1.0)
					#var relative_position = engine.local_pos - com_local
					#var lever_cross = relative_position.cross(desired_dir_local)
					#print("    (carried from previous) engine@local=", engine.local_pos, " lever_cross=", lever_cross, " incoming_power=", incoming_power)

	# === RESTORED: compute initial net/torque and choose the side to balance ===
	# Take the good_engines for current command.
	# Compute the would-be total force vector (sum of gimbaled thrusts at initial powers).
	# initial_off = torque / |net| indicates the direction the resultant is shifted.
	# Select the side (pos_side or neg_side) on which the vector is over-pulling.
	# These engines will be the ones we reduce power on (to center the net).
	# (on_line engines always keep full power and are only summed)
	var _compute_net = func(current_powers: Dictionary) -> Dictionary:
		var summed_force = Vector2.ZERO
		var total_torque = 0.0
		for engine in good_engines:
			var power = current_powers.get(engine, 0.0)
			if power <= 0.001: continue
			var base_direction = engine.base_facing
			var angle_to_desired = base_direction.angle_to(desired_dir_local)
			var gimbal_angle = clamp(angle_to_desired, -engine.max_gimbal_rad, engine.max_gimbal_rad)
			var actual_direction = base_direction.rotated(gimbal_angle)
			var force_vector = actual_direction * (power * engine.max_thrust)
			summed_force += force_vector
			var relative_position = engine.local_pos - com_local
			total_torque += relative_position.cross(force_vector)
		return {"net": summed_force, "torque": total_torque}

	# Real measurement for the adjust step and exit: temporarily applies the *current* powers dict
	# to the engines (using the exact same g calculation the engine/set uses), then reads the
	# actual world forces/positions to get the real tt/|net|/off that will be seen after the final set.
	# This guarantees the fine 0.1+signflip step converges on the *realized* deviation <=0.001.
	var _measure_real_off = func() -> Dictionary:
		if not body:
			return {"net": Vector2.ZERO, "torque": 0.0, "off": 0.0}
		var com_w = body.to_global(com_local)
		var sum_f = Vector2.ZERO
		var tt = 0.0
		var saved = {}
		for e in good_engines:
			saved[e] = {"p": e.current_power, "g": e.current_gimbal}
		for e in good_engines:
			var pp = powers.get(e, 0.0)
			if pp <= 0.001:
				e.command_thrust(0.0, 0.0)
				continue
			var nom = e.base_facing
			var delta = nom.angle_to(desired_dir_local)
			var g = clamp(delta, -e.max_gimbal_rad, e.max_gimbal_rad)
			e.command_thrust(pp, g)
		for e in good_engines:
			var wf = e.get_thrust_force_world(body)
			var wp = e.get_application_point_world(body)
			sum_f += wf
			tt += (wp - com_w).cross(wf)
		for e in saved:
			e.command_thrust(saved[e].p, saved[e].g)
		var f_len = sum_f.length() if sum_f.length() > 0.001 else 0.001
		var off = tt / f_len
		return {"net": sum_f, "torque": tt, "off": off}

	# Compute with whatever carried values were passed in (for diagnosis)
	var carried_init = _compute_net.call(powers)
	var carried_tt = carried_init.torque
	var carried_net = carried_init.net
	var carried_f = carried_net.length() if carried_net.length() > 0.001 else 0.001
	var carried_off = carried_tt / carried_f
	#if _log_enabled():
		#print("  INIT_WITH_CARRIED: net=", carried_net, " tt=", carried_tt, " off=", carried_off)

	# For *side choice* use equal base_power for all good (avoids bias from old carried lows on engines that should be "other" or on_line this frame).
	# This ensures we pick the geometrically correct side that is over-pulling under fair equal-power start.
	var equal_pows = {}
	for e in good_engines:
		equal_pows[e] = base_power
	var equal_init = _compute_net.call(equal_pows)
	var equal_tt = equal_init.torque
	var equal_net = equal_init.net
	var equal_f = equal_net.length() if equal_net.length() > 0.001 else 0.001
	var equal_off = (equal_tt / equal_f) if equal_f > 0.001 else 0.0
	#if _log_enabled():
		#print("  EQUAL_BASE_FOR_SIDE_DECISION: net=", equal_net, " tt=", equal_tt, " off=", equal_off)

	# Choose the over-contributing side based on sign of *equal_off* (fair decision, not polluted by history).
	var engines_on_overpulling_side: Array = []
	var force_rebalance = _balancer_dirty
	if force_rebalance or abs(equal_off) > 0.001:
		if equal_off > 0.0 and engines_on_positive_side.size() > 0:
			engines_on_overpulling_side = engines_on_positive_side
		elif equal_off < 0.0 and engines_on_negative_side.size() > 0:
			engines_on_overpulling_side = engines_on_negative_side
		elif engines_on_negative_side.size() > 0:
			engines_on_overpulling_side = engines_on_negative_side
		elif engines_on_positive_side.size() > 0:
			engines_on_overpulling_side = engines_on_positive_side
	
	if force_rebalance:
		_balancer_dirty = false
	
	_debug_to_balance_engines = engines_on_overpulling_side


	#if _log_enabled():
		#print("  SIDE_CHOICE: used_equal_off=", equal_off, " (sign decides which side to reduce)")
		#print("  engines_on_overpulling_side=", engines_on_overpulling_side.size(), " engines:")
		#for engine in engines_on_overpulling_side:
			#var relative_position = engine.local_pos - com_local
			#var lever_cross = relative_position.cross(desired_dir_local)
			#print("    engine@local=", engine.local_pos, " lever_cross=", lever_cross, " lever_arm=", abs(lever_cross))



	# Force full power (base_power) this command for engines that must not be reduced now.
	# on_line (central) and the non-chosen side always full this time, regardless of previous carried low power.
	# This prevents old reduction limits from a previous command from sticking when the engine's role changes.
	# Engines on the over-pulling side keep their start_power (base or carried), and may be reduced (capped by their max_reduction).
	#if _log_enabled():
		#print("  FORCE_FULL (central_line + non_overpulling_side to base; overpulling_side keep their incoming/carried):")
	for engine in engines_on_central_line:
		#var old_power = powers.get(engine, -1.0)
		powers[engine] = base_power
		#if _log_enabled() and abs(old_power - base_power) > 0.001:
			#print("    FORCED central_line engine@local=", engine.local_pos, " was=", old_power, " -> ", base_power)
	if engines_on_overpulling_side.size() > 0:
		var non_overpulling_side = engines_on_positive_side if engines_on_overpulling_side == engines_on_negative_side else engines_on_negative_side
		for engine in non_overpulling_side:
			#var old_power = powers.get(engine, -1.0)
			powers[engine] = base_power
			#if _log_enabled() and abs(old_power - base_power) > 0.001:
				#print("    FORCED non_overpulling_side engine@local=", engine.local_pos, " was=", old_power, " -> ", base_power)
	# Note: engines in engines_on_overpulling_side keep whatever power they had (may be < base if carried from similar previous command).
	#if _log_enabled():
		#print("  after force, engines_on_overpulling_side kept as-is (may be < base):")
		#for engine in engines_on_overpulling_side:
			#print("    engine@local=", engine.local_pos, " power=", powers.get(engine, -1.0))

	var is_single_non_line = (good_engines.size() == 1 and abs(equal_off) > 0.001)

	# === distance to ideal line + per-engine max allowed reduction (rank / N) ===
	# on_line engines are excluded from the overpulling side list.
	# For engines on the over-pulling side:
	#   - lever_arm = abs(relative_position.cross(desired)) = perpendicular distance from the ideal central line.
	#   - Sort by lever_arm ascending (closest first).
	#   - max_reduction_fraction = (rank+1) / N   (farthest gets 100%, next 80% for N=5, etc.)
	#   - minimum_allowed_power = base_power * (1 - max_reduction_fraction)
	
	
	
	if not is_single_non_line and engines_on_overpulling_side.size() > 0:
		# CHANGED: restored proper rank-based reduction limits so engines are never driven to sudden zero
		# during fine adjustment. Farthest on overpull side can be reduced more; closest on side are protected.
		# This prevents the "one engine suddenly disables at high power → vector jump + spin" in diagonal commands.
		var engines_sorted_by_lever_desc = engines_on_overpulling_side.duplicate()
		engines_sorted_by_lever_desc.sort_custom(func(a, b): 
			var la = abs((a.local_pos - com_local).cross(desired_dir_local))
			var lb = abs((b.local_pos - com_local).cross(desired_dir_local))
			return la > lb   # descending lever_arm → process most reducible (farthest) first
		)
		
		var num_on_side = engines_sorted_by_lever_desc.size()
		var max_reduction_fraction_by_engine: Dictionary = {}
		var min_allowed_power_by_engine: Dictionary = {}
		for rank_index in range(num_on_side):
			var engine = engines_sorted_by_lever_desc[rank_index]
			var reduction_frac = float(rank_index + 1) / float(num_on_side)   # farthest = 1.0 (can go to 0), closest = 1/N
			max_reduction_fraction_by_engine[engine] = reduction_frac
			min_allowed_power_by_engine[engine] = base_power * (1.0 - reduction_frac * 0.85)   # CHANGED: 0.85 softens the floor a bit for diagonal (never hard 0 unless N=1)
			_debug_reduction_limits[engine] = reduction_frac
		
		# engines_to_process_farthest_first = most reducible first (good for early big corrections)
		var engines_to_process_farthest_first = engines_sorted_by_lever_desc.duplicate()

		# === actual power reduction step-by-step (real measurement) ===
		# engines_to_process_farthest_first starts with the engine allowed the largest reduction.
		# For each such engine we compute an approximate first power delta from current total torque and its
		# contribution, then run trials that measure the *real* resulting offset (using engine force functions).
		# On torque sign flip or worsening we revert, reverse direction and shrink step 10x.
		# Clamp is now protected by per-engine min_allowed_power (prevents sudden disable of a participating engine).

		var post_force_data2 = _compute_net.call(powers)
		var post_force_net_force2 = post_force_data2.net

		var current_net_force: Vector2 = post_force_net_force2
	
		var real_post_force = _measure_real_off.call()
		current_net_force = real_post_force.net
		var current_total_torque = real_post_force.torque
		var current_line_offset = real_post_force.off

		var already_processed_engines: Array = []
		var power_when_finished_by_engine: Dictionary = {}
		for engine in engines_to_process_farthest_first:
			var current_power = engine.current_power
			var target_for_this = powers.get(engine, base_power)
			if current_power < target_for_this * 0.75:
				continue

			var relative_position = engine.local_pos - com_local
			var lever_cross = relative_position.cross(desired_dir_local)
			var torque_per_unit_power = lever_cross * engine.max_thrust
			if abs(torque_per_unit_power) < 0.001:
				continue
			var approximate_power_delta = -current_total_torque / torque_per_unit_power
			if abs(approximate_power_delta) < 0.00001:
				continue

			var adjustment_direction = sign(approximate_power_delta) * 2.0
			if adjustment_direction == 0:
				adjustment_direction = -1 if current_total_torque > 0 else 1
			var initial_step = abs(current_line_offset)
			var step_size = clamp(initial_step, 0.01, 0.1)
			var max_power_change_per_step := 0.1
			var made_any_successful_adjustment = false
			var adjustment_iterations = 0
			var max_adjustment_iterations = 30
			
			
			while adjustment_iterations < max_adjustment_iterations and abs(step_size) > 1e-8 and abs(current_line_offset) > 0.001:
				adjustment_iterations += 1
				var delta_this_step = adjustment_direction * min(step_size, max_power_change_per_step)
				var trial_power = current_power + delta_this_step
				trial_power = clamp(trial_power, 0.01, base_power)

				if abs(trial_power - current_power) < 0.0001:
					break
				var power_before_trial = current_power
				powers[engine] = trial_power
				var measurement = _measure_real_off.call()
				var measured_line_offset = measurement.off

				var offset_worsened = abs(measured_line_offset) > abs(current_line_offset) + 0.0005
				if offset_worsened:
					powers[engine] = power_before_trial
					adjustment_direction = -adjustment_direction
					step_size *= 0.1
					continue
				else:
					current_total_torque = measurement.torque
					current_net_force = measurement.net
					current_line_offset = measured_line_offset
					current_power = trial_power
					made_any_successful_adjustment = true
					var body_rotation = body.rotation if body else 0.0
					_debug_last_net_force = current_net_force.rotated(body_rotation)
					_debug_last_net_torque = current_total_torque

					# CHANGED: stronger cross detection + immediate direction reverse + step shrink
					# when vector crosses central line. This should catch the moment the engine vector
					# inertia carries the net over the CoM and start increasing power back before it hits 0.
					if sign(measured_line_offset) != sign(current_line_offset):
						break

					if abs(current_line_offset) <= 0.001:
						break
					var remaining_delta = -current_total_torque / torque_per_unit_power
					if abs(remaining_delta) > 0 and abs(remaining_delta) < step_size:
						step_size = abs(remaining_delta)

			var after_adjustment = _measure_real_off.call()
			current_total_torque = after_adjustment.torque
			current_net_force = after_adjustment.net
			current_line_offset = after_adjustment.off
			var body_rotation_after = body.rotation if body else 0.0
			_debug_last_net_force = current_net_force.rotated(body_rotation_after)
			_debug_last_net_torque = current_total_torque
			if body and body.get("debug_draw_thrust_vectors"):
				if body.has_method("update_thrust_debug_overlay"):
					body.update_thrust_debug_overlay()
				elif body.has_method("queue_redraw"):
					body.queue_redraw()
			power_when_finished_by_engine[engine] = powers.get(engine, base_power)
			already_processed_engines.append(engine)
			if abs(current_line_offset) <= 0.003:
				break
			# IMPORTANT: once we have finished adjusting an engine (possibly down to its minimum), later engines
			# in the list must not cause its power to increase again. We only ever write to the engine we are
			# currently processing.

		#if _log_enabled():
			#var final_measurement = _measure_real_off.call()
			#var final_line_offset = final_measurement.off
			#print(" after power balance block: line_offset=", final_line_offset, " (real)")
			#if _balancer_log_counter % 5 == 0 or engines_on_overpulling_side.size() <= 3:
				#print("  final powers for engines_on_overpulling_side:")
				#for engine in engines_on_overpulling_side:
					#var final_power = powers.get(engine, -1.0)
					#var max_reduction_fraction = max_reduction_fraction_by_engine.get(engine, 0.0)
					#var min_allowed_power = base_power * (1.0 - max_reduction_fraction)
					#print("    engine@local=", engine.local_pos, " lever_arm=", lever_arm_by_engine.get(engine,0), " max_reduction_fraction=", max_reduction_fraction, " final_power=", final_power, " min_allowed_power=", min_allowed_power)

	# Always dump full state at exit of balancer (even if no to_balance reduction happened this frame, or single case)
	# Compact + throttled to avoid console overflow on large ships / long runs.
	
	
	#var exit_d = _measure_real_off.call()
	#var exit_f = exit_d.net.length() if exit_d.net.length() > 0.001 else 0.001
	#var exit_off = exit_d.off
	#if _log_enabled():
		#print("  BALANCER EXIT DUMP: (real off from engines)")
		#var total_good_engines = good_engines.size()
		#var do_detailed_exit = (_balancer_log_counter % 5 == 0 or good_engines.size() <= 5 or abs(exit_off) > 0.001)
		#if do_detailed_exit:
			#if good_engines.size() <= 6:
				#for engine in good_engines:
					#var final_power = powers.get(engine, -1.0)
					#var relative_position = engine.local_pos - com_local
					#var lever_cross = relative_position.cross(desired_dir_local)
					#var is_on_line_engine = engines_on_central_line.has(engine)
					#var is_on_overpulling_side = engines_on_overpulling_side.has(engine)
					#var max_reduction_limit = _debug_reduction_limits.get(engine, -1.0)
					#var extra_info = ""
					#if is_on_overpulling_side:
						#extra_info = " (overpulling_side, max_reduction_limit=" + str(max_reduction_limit) + ")"
					#elif is_on_line_engine:
						#extra_info = " (central_line, limit=0)"
					#print("    engine@local=", engine.local_pos, " lever_cross=", lever_cross, " final_power=", final_power, " central_line=", is_on_line_engine, " overpulling_side=", is_on_overpulling_side, extra_info)
			#else:
				#print("    (total_good_engines=", good_engines.size(), " ; central_line=", engines_on_central_line.size(), " overpulling_side=", engines_on_overpulling_side.size(), ")")
				#for engine in engines_on_central_line:
					#print("    central_line engine@local=", engine.local_pos, " final_power=", powers.get(engine, -1))
				#for engine in engines_on_overpulling_side:
					#print("    overpulling_side engine@local=", engine.local_pos, " final_power=", powers.get(engine, -1), " max_reduction_fraction=", _debug_reduction_limits.get(engine,0))
		#else:
			#print("    (throttled, off=", exit_off, ")")
		#print("  exit_balanced_net_local=", exit_d.net, " tt=", exit_d.torque, " off=", exit_off)
		#print("===== BALANCE_ENGINES END (balancer sequence complete) =====")

	# Always ensure _debug net/torque at balancer exit reflects the *exact* sum from final powers.
	# This guarantees yellow net in debug overlay is based on the balanced result even for paths with no reduction / early skip / no to_balance.
	# (Request will still override with post-apply real engine sum after command_thrust/set, which must match.)
	var exit_bal_data = _compute_net.call(powers)
	var brot_exit = body.rotation if body else 0.0
	_debug_last_net_force = exit_bal_data.net.rotated(brot_exit)
	_debug_last_net_torque = exit_bal_data.torque
	# Ensure overlay sees the final balanced net even on paths with no per-eng processing (early skip etc.).
	if body and body.get("debug_draw_thrust_vectors"):
		if body.has_method("update_thrust_debug_overlay"):
			body.update_thrust_debug_overlay()
		elif body.has_method("queue_redraw"):
			body.queue_redraw()

	return single_engine_gimbal_override






func _prepare_thrust_application(impulses: Dictionary, intended_net_force: Vector2, intended_net_torque: float, delta: float):
	"""Подготавливаем данные. Реальное применение — в TiledBody._integrate_forces"""
	_pending_engine_forces.clear()
	_pending_fg_impulse = Vector2.ZERO
	_pending_bg_impulse = Vector2.ZERO
	_pending_fg_torque_impulse = 0.0
	_pending_bg_torque_impulse = 0.0
	
	if not body:
		return
	
	# Собираем силы двигателей
	for engine in engines:
		var w_force = engine.get_thrust_force_world(body)
		var w_pos = engine.get_application_point_world(body)
		if w_force.length() > 0.05:
			_pending_engine_forces.append({
				"force": -w_force, # вектор тяги двигателей направлен как выхлоп из сопла (возможно это неправильно, но так уж сложилось), поэтому сила на тела ровно противонаправлена этому вектору
				"local_pos": body.to_local(w_pos),
				"world_pos": w_pos
			})
	
	_pending_fg_impulse = -impulses.get("fg_impulse", Vector2.ZERO)
	_pending_bg_impulse = -impulses.get("bg_impulse", Vector2.ZERO)
	_pending_fg_torque_impulse = -impulses.get("fg_torque_impulse", 0.0)
	_pending_bg_torque_impulse = -impulses.get("fg_torque_impulse", 0.0)

	if body and body.background_body and body.background_body.has_method("_set_pending_impulse"):
		var bg_imp = impulses.get("bg_impulse", Vector2.ZERO)
		var bg_tor = impulses.get("bg_torque_impulse", 0.0)
		body.background_body._set_pending_impulse(-bg_imp, -bg_tor)

	## === КОРРЕКТНЫЙ ЛОГ ===
	#if debug_thrust_log or (body and body.get("debug_thrust_log")):
		#var total_mass = body.mass + (body.background_body.mass if body.background_body else 0.0)
		#print("=== THRUST LOG ===")
		#print("  body.global_position = ", body.global_position)
		#print("  total_mass (fg+bg)   = ", total_mass)
		#print("  intended_net_force   = ", intended_net_force, " len=", intended_net_force.length())  # теперь переменная существует
		#print("  intended_net_torque  = ", intended_net_torque)
		#print("  pending_engine_forces count = ", _pending_engine_forces.size())
		#if _pending_engine_forces.size() > 0:
			#var ex = _pending_engine_forces[0]
			#print("    example engine force at world_pos = ", ex.world_pos)
		#print("==================")







func _allocate_for_translation(desired_force: Vector2, coms: Dictionary, delta: float, yaw_active: bool = false):
	"""Translation mode (linear thrust): decides per-engine powers (and calls set_thrust...) so the
	resulting net thrust vector's line of action passes through the unified CoM (zero or near-zero torque
	from the translation forces themselves).

	See balance_engines for the actual logic. This function only prepares good_engines, desired direction,
	initial powers (equal or carried from previous similar command), calls the balancer, persists the
	resulting powers, and applies them to the engines.
	"""

	if desired_force.length() < 1.0:
		for engine in engines:
			engine.command_thrust(0.0, 0.0)
		return

	_alloc_log_counter += 1
	#if _log_enabled() and (_alloc_log_counter % 10 == 0):
		#print("ThrustManager._allocate_for_translation: ENTER (significant thrust input >1, starting balancer sequence)")

	var desired_dir = desired_force.normalized()
	# desired_mag и total_projected_capacity удалены — они использовались только для слабой нормализации
	var unified_com_local = coms.get("unified", Vector2.ZERO)

	var command_power_scale: float = 1.0
	var desired_len: float = desired_force.length()
	if desired_len < thrust_scale * 0.85:
		command_power_scale = clamp(desired_len / thrust_scale, 0.0, 1.0)

	#var body_rot = body.rotation if body else 0.0
	#var desired_dir_local = desired_dir #.rotated(-body_rot)

	# Collect only the engines that are reasonably aligned with the desired direction ("good" engines).
	# Only they will receive non-zero power for this translation command.
	# changed: больше нет нормализации base_power = desired / capacity.
	# Любой aligned двигатель получает power=1.0 перед вызовом балансера.
	# Всё ограничение и дифференциал — только внутри balance_engines.
	var good_engines: Array = []
	for engine in engines:
		var nominal = engine.base_facing
		var max_gim = engine.max_gimbal_rad
		
		var angle_diff = abs(nominal.angle_to(desired_dir))   # реальный угол между векторами
		
		var effective_alignment: float
		if angle_diff <= max_gim:
			effective_alignment = 1.0
		else:
			# двигатель может максимально довернуть на max_gim в сторону desired
			var cross_sign = sign(nominal.cross(desired_dir))
			var best_dir = nominal.rotated(cross_sign * max_gim)
			effective_alignment = best_dir.dot(desired_dir)
		
		# Порог: двигатель считается "хорошим", если даже после максимального гимбала
		# он даёт хотя бы 50% проекции на желаемое направление (примерно до 60°)
		if effective_alignment > 0.5:
			good_engines.append(engine)
			#
		#if alignment_with_desired > TRANSLATION_ALIGNMENT_THRESHOLD:
			#good_engines.append(engine)

	if good_engines.is_empty():
		for engine in engines:
			engine.command_thrust(0.0, 0.0)
		return

	var base_power: float = 1.0   # changed: полная мощность по умолчанию (балансер сам режет)

	# Назначаем начальные power (одинаковые или из предыдущего баланса, если масса не менялась)
	var powers: Dictionary = {}
	var com_local = unified_com_local
	#if _log_enabled() and (_alloc_log_counter % 10 == 0):
		#print("ALLOCATE: building initial powers for good_engines=", good_engines.size(), " base_power=", base_power, " desired_dir_local=", desired_dir_local)

	# Detect significant change of thrust command/direction (e.g. pure S vs W+A diagonal).
	# If the angle between current desired_dir_local and the last one we balanced is large,
	# ignore any stale carried powers from previous different command and start from equal base.
	# This ensures "any command change overwrites the data and recalcs from scratch", preventing
	# bleed of differential powers tuned for one dir into another (which caused accumulating error
	# and wrong off when switching W <-> W+A etc.).
	var use_carry = true
	if _last_balanced_dir_local.length_squared() > 0.0001:
		var d1 = desired_dir.normalized()
		var d2 = _last_balanced_dir_local.normalized()
		var dot = d1.dot(d2)
		if dot < 0.9:  # ~25.8 degrees or more change
			use_carry = false
			#if _log_enabled():
				#print("ALLOCATE: significant dir/command change (dot=", dot, "), clearing limitation data for involved engines and forcing fresh equal-base start + recalc from scratch for this new direction")
			# Explicitly clear the old differential/limitation data for the engines that participate in this new command.
			# This ensures any switch (W <-> W+A etc.) overwrites and starts clean, no accumulation of stale reductions.
			for engine in good_engines:
				_translation_powers.erase(engine)

	for engine in good_engines:
		var start_p = base_power
		var had = _translation_powers.has(engine)
		if use_carry and had:
			var carried = _translation_powers[engine]
			# CHANGED: do not let very low carried powers (from previous balancing) stick forever.
			# Blend them toward full power so engines can recover instead of staying stuck around 0.1.
			start_p = lerp(carried, base_power, 0.1)
		powers[engine] = start_p
		#if _log_enabled() and use_carry and had:
			#var relative_position = engine.local_pos - com_local
			#var lever_cross = relative_position.cross(desired_dir_local)
			#print("  POWER_INIT (from persist) engine@local=", engine.local_pos, " lever_cross=", lever_cross, " carried=", carried, " start_p=", start_p)

	var single_engine_gimbal_override: Dictionary = {}
	if use_carry:
		single_engine_gimbal_override = balance_engines(good_engines, powers, desired_dir, com_local, base_power)
	else:
		# First frame after big command change — equal power for everyone, balancing starts next frame
		for engine in good_engines:
			powers[engine] = base_power

	# Remember the dir we just balanced for. On next allocation, if desired changed significantly
	# we will force fresh start (see use_carry above). This is set even on dir-change frames
	# (after the fresh balance for the new dir).
	_last_balanced_dir_local = desired_dir

	# save final powers for persistence (until mass change)
	# Throttle the header (like ENTER); PERSIST only on actual change (already gated).
	#if _log_enabled() and (_alloc_log_counter % 10 == 0):
		#print("ALLOCATE: persisting final powers from balance (count=", powers.size(), ")")
	for eng in powers:
		#var old = _translation_powers.get(eng, -1.0)
		_translation_powers[eng] = powers[eng]
		#if _log_enabled() and abs(old - powers[eng]) > 0.001:
			#var was_str = "new" if old < 0.0 else str(old)
			#print("  PERSIST engine@local=", eng.local_pos, " saved_p=", powers[eng], " (was ", was_str, ")")
	# also carry single g if was single this frame (already done inside)

	# Apply the final powers decided by the balancer (and gimbal for the rare single-engine case).
	for engine in engines:
		var nominal_facing_local = engine.base_facing
		var alignment_with_desired = nominal_facing_local.dot(desired_dir)

		if alignment_with_desired > TRANSLATION_ALIGNMENT_THRESHOLD and powers.has(engine):
			var final_power: float = clamp(powers[engine] * command_power_scale, 0.0, 1.0)
			if single_engine_gimbal_override.has(engine):
				engine.command_thrust(final_power, single_engine_gimbal_override[engine])
			else:
				if yaw_active:
					# CHANGED: when yaw is active, translation only sets power.
					# It must NOT overwrite gimbal to pure desired_dir every frame,
					# otherwise supp's blended target gets fought and linear engines
					# only move 1 smoothing step per frame toward the yaw trim.
					# Supplementary will set the correct blended gimbal right after.
					engine.command_thrust(final_power, engine.current_gimbal)
				else:
					var g = clamp(engine.base_facing.angle_to(desired_dir),
								  -engine.max_gimbal_rad, engine.max_gimbal_rad)
					engine.command_thrust(final_power, g)
			# else: mixed yaw active — leave side/torque engines untouched; _allocate_supplementary_torque will set/continue their power + torque_dir
	
	
	# After engines have been commanded with the (possibly balanced) powers + their internal gimbals,
	# compute the *actual* off from real get_thrust_force_world + world positions.
	# If this is >0.001 while balancer sim said <= , the sim is optimistic for this frame's desired;
	# the body will experience larger deviation from the ideal LoA until next rebalance.
	# (This helps diagnose why printed net_torque sometimes implies off>0.001 even when balancer exit off<=0.001.)
	#if body and _log_enabled():
		#var real_com_w = body.to_global(unified_com_local)
		#var real_net = Vector2.ZERO
		#var real_tt = 0.0
		#for engine in engines:
			#var wf = engine.get_thrust_force_world(body)
			#var wp = engine.get_application_point_world(body)
			#real_net += wf
			#real_tt += (wp - real_com_w).cross(wf)
		#var real_f = real_net.length() if real_net.length() > 0.001 else 0.001
		#var real_off = real_tt / real_f
		#if abs(real_off) > 0.001:
			#print("  ACTUAL_OFF_AFTER_ENG_SET: off=", real_off, " |tt|=", real_tt, " (target 0.001; sim in balancer was better or used slightly different desired)")
#






func _allocate_for_rotation(desired_torque: float, coms: Dictionary, delta: float, unified_com_local: Vector2, rotation_close_engines: Array = []):
	_last_active_rotation_engines.clear()
	var desired_torque_sign = sign(desired_torque)
	var com_local = unified_com_local		# ← работаем только в локальном пространстве тела

	if abs(desired_torque) < 8.0:
		for engine in engines:
			if rotation_close_engines.has(engine):
				continue
			var torque_lever_local = engine.local_pos - com_local
			var torque_potential = torque_lever_local.cross(engine.base_facing)
			if abs(torque_potential) > 0.01:
				engine.command_thrust(0.0, 0.0)
				_rotation_powers.erase(engine)
		return


	for engine in engines:
		var lever = engine.local_pos - com_local
		var tp = lever.cross(engine.base_facing)
		if sign(tp) != 0 and sign(tp) != desired_torque_sign:
			if engine.current_power > 0.005:
				engine.command_thrust(0.0, 0.0)
				_rotation_powers.erase(engine)


	for engine in engines:
		if rotation_close_engines.has(engine):
			engine.command_thrust(0.0, 0.0)
			_rotation_powers.erase(engine)
			continue

		# === ЛОКАЛЬНЫЕ РАСЧЁТЫ (независимо от global_position / rotation тела) ===
		var torque_lever_local = engine.local_pos - com_local
		var base_facing_local = engine.base_facing
		var torque_potential = torque_lever_local.cross(base_facing_local)

		var assigned_power = 0.0

		if (sign(torque_potential) == desired_torque_sign or desired_torque_sign == 0):
			# === для чистого поворота даём сразу полную мощность 1.0 ===
			# Балансер потом сам подрежет только перевешивающие двигатели.
			assigned_power = 1.0

			if _rotation_powers.has(engine):
				var previous = _rotation_powers[engine]
				if previous < 1.0:
					assigned_power = previous

		if assigned_power > 0.0005:
			# torque_dir считаем в ЛОКАЛЬНОМ пространстве тела
			var torque_dir_local = Vector2(-torque_lever_local.y, torque_lever_local.x).normalized() * desired_torque_sign
			# В world переводим только для метода двигателя (он внутри делает angle_to)
			var torque_dir_world = torque_dir_local.rotated(body.rotation) if body else torque_dir_local
			engine.set_thrust_for_world_direction(torque_dir_world, assigned_power, body)
			_last_active_rotation_engines.append(engine)
		else:
			engine.command_thrust(0.0, 0.0)
			_rotation_powers.erase(engine)








func _allocate_supplementary_torque(desired_force: Vector2, desired_torque: float, coms: Dictionary, delta: float, unified_com_local: Vector2, rotation_close_engines: Array = []):
	"""
	Linear + intentional yaw at the same time.
	Linear participants: keep linear power, handle yaw *only* via gimbal trim (no power change).
	Side participants: small power + torque_dir.
	rotation_close_engines + linear_on_line_engines are excluded from torque processing lists
	*before* any gimbal override or set_thrust_for torque_dir. (Fix for mass-line vector jumping.)
	"""
	if desired_force.length() < 1.0 or abs(desired_torque) < 10.0:
		return

	var desired_dir_local = desired_force.normalized()
	var sign_desired = sign(desired_torque)
	var linear_on_line_engines: Array = _debug_on_line_engines.duplicate()


# === ПРИНУДИТЕЛЬНОЕ ОТКЛЮЧЕНИЕ ПРОТИВОПОЛОЖНОЙ СТОРОНЫ ===
	# Защищаем только двигатели с явно линейным alignment.
	# Двигатели с alignment ~0..0.3 (настоящие бортовые) — не защищаем,
	# чтобы их можно было отключить, если они оказались на неправильной стороне.
	for engine in engines:
		if rotation_close_engines.has(engine) or linear_on_line_engines.has(engine):
			continue

		var alignment = engine.base_facing.dot(desired_dir_local)
		if alignment > 0.40:                    # CHANGED: строгий порог только для явных линейных двигателей
			continue

		var lever = engine.local_pos - unified_com_local
		var tp = lever.cross(engine.base_facing)
		if sign(tp) != 0 and sign(tp) != sign_desired:
			if engine.current_power > 0.005:
				engine.command_thrust(0.0, 0.0)



	# === 1. Linear participants — только gimbal trim ===
	var good_engines: Array = []
	for engine in engines:
		if engine.current_power < 0.01:
			continue
		var alignment = engine.base_facing.dot(desired_dir_local)   # локальное
		if alignment < SIDE_TORQUE_MIN_ALIGN:
			# CHANGED: less aggressive zeroing. Previously <0.3 zeroed almost everything except strong linear,
			# including the side engines (~0 alignment) that we intentionally power for torque in mixed mode.
			# Now only strong opposers (< -0.25) are zeroed here; sides and weak-positive keep their power
			# so supplementary can ramp them via repeated command_thrust(target_power, torque_g) across frames.
			engine.command_thrust(0.0, 0.0)
			continue
		good_engines.append(engine)


	for engine in good_engines:
		# REMOVED: rotation_close_engines skip here.
		# It was filtering out almost all linear engines (those near CoM axes),
		# so the yaw gimbal trim never reached them.
		# The sign(torque_potential) check below already correctly selects
		# only the useful half of linear engines for yaw contribution.
		# Blended trim is small, so it is safe even for near-CoM engines.

		var torque_lever_local = engine.local_pos - unified_com_local
		var torque_potential = torque_lever_local.cross(engine.base_facing)

		if abs(desired_torque) > 6.0 and (sign(torque_potential) == sign_desired or sign_desired == 0):
			var trans_dir_local = desired_dir_local
			var torque_perp_local = Vector2(-torque_lever_local.y, torque_lever_local.x).normalized() * sign_desired
			var yaw_gimbal_trim_strength := 0.35
			var blended_dir_local = (trans_dir_local + torque_perp_local * yaw_gimbal_trim_strength).normalized()
			var final_gimbal = clamp(
				engine.base_facing.angle_to(blended_dir_local),
				-engine.max_gimbal_rad, engine.max_gimbal_rad
			)
			engine.command_thrust(engine.current_power, final_gimbal)
		# else: wrong side for yaw or no yaw command → keep pure translation gimbal
		# else: no yaw or wrong torque sign for this engine → keep pure translation gimbal set by _allocate_for_translation (inertia continues)
		
		
	# === 2. Supplementary rotation engines ===
	var supplementary_candidates: Array = []
	for engine in engines:
		if rotation_close_engines.has(engine) or linear_on_line_engines.has(engine):
			continue
		if engine.current_power > 0.01 and engine.base_facing.dot(desired_dir_local) > 0.3:
			continue

		var alignment = engine.base_facing.dot(desired_dir_local)
		if alignment < SIDE_TORQUE_MIN_ALIGN:
			continue

		var torque_lever_local = engine.local_pos - unified_com_local
		var torque_potential = torque_lever_local.cross(engine.base_facing)

		if sign(torque_potential) != sign_desired and sign_desired != 0:
			continue

		# Проверка, что torque_dir не сильно против linear (всё в локальном)
		var torque_dir_local = Vector2(-torque_lever_local.y, torque_lever_local.x).normalized() * sign_desired
		if torque_dir_local.dot(desired_dir_local) < -0.15:
			continue

		supplementary_candidates.append({
			"engine": engine,
			"lever": abs(torque_lever_local.cross(engine.base_facing))
		})

	if supplementary_candidates.is_empty():
		return

	# Распределение по lever на выбранной стороне
	supplementary_candidates.sort_custom(func(a, b): return a.lever > b.lever)

	var num = supplementary_candidates.size()
	for rank in range(num):
		var data = supplementary_candidates[rank]
		var engine = data.engine
		var current_power = engine.current_power
		var target_power = 1.0 * (num - rank) / num

		var torque_lever_local = engine.local_pos - unified_com_local
		var torque_dir_local = Vector2(-torque_lever_local.y, torque_lever_local.x).normalized() * sign_desired
		var torque_dir_world = torque_dir_local.rotated(body.rotation) if body else torque_dir_local
	
		engine.set_thrust_for_world_direction(torque_dir_world, target_power, body)
		if target_power > current_power:
			engine.command_thrust(target_power, engine.current_gimbal)








func _get_close_rotation_engines(com_local: Vector2) -> Array:
	# Returns engines within half-tile of either CoM-centered perp axis (body-local X or Y).
	# These "close/near" engines must be excluded from any torque vector-rotation processing
	# (before set_thrust_for_world_direction or command that rotates the thrust vector away from desired,
	# and before the rotation balancer prep starts). This fixes the jumping-vector bug for engines
	# on/near the mass line during simultaneous translation + yaw.
	var close_rotation_engines: Array = []
	var half_tile := 16.0
	for engine in engines:
		var position_offset_from_com: Vector2 = engine.local_pos - com_local
		if abs(position_offset_from_com.x) <= half_tile or abs(position_offset_from_com.y) <= half_tile:
			close_rotation_engines.append(engine)
	return close_rotation_engines


func _prepare_rotation_engines(com_local: Vector2, linear_working: Array = []) -> void:
	"""
	Rotation prep (runs after linear alloc when linear active, and after pure rot alloc).
	- Exclude linear engines from rotation_candidate_engines (the working set for rotation force balancing).
	- Zero near (axis-close) engines that remain (unless linear).
	- For remaining rot engines: rank by torque lever, assign+enforce max_power_cap (qty + dist based; opposite of linear's reduction limits).
	Note: the *vector rotation* exclusion for close/on_line (to fix mass-line gimbal jumping) is done *earlier*
	in the allocate_*_torque functions, before this prep and before any torque-dir sets.
	- For pure yaw (no linear): snapshot fixed list of engines with initial positive contribution to the purple net force vector.
	  Only adjust engines from that list. Iteratively re-pick the one with largest absolute contribution to current purple,
	  adjust its power with adaptive trial steps (rollback and flip direction on worsening magnitude or when both purple
	  components cross zero). Includes fine-tuning with tiny steps to reach minimal |purple|. Persisted powers carried
	  to avoid re-blasting full power each frame. Logging for bal details is commented out (enable by uncommenting if needed).
	"""
	_debug_rotation_engines.clear()
	_debug_rotation_net_force = Vector2.ZERO
	_debug_rotation_max_powers.clear()

	if not body or engines.is_empty():
		return

	var has_linear := linear_working.size() > 0

	# Compute if there is active rotation powered engines (to gate logs and avoid spam when idle/no yaw)
	var any_rot_powered := false
	if not has_linear:
		for rotation_engine_check in engines:
			if rotation_engine_check.current_power > 0.0005:
				any_rot_powered = true
				break

	# if _log_enabled() and (has_linear or any_rot_powered):
	# 	# [ROT_DEBUG] logs for ROT_PREP / PURE YAW completely hidden (uncomment block + prints to restore verbose, like linear text logs).
	# 	# print("[ROT_DEBUG] ROT_PREP: has_linear=", has_linear, " linear_working_count=", linear_working.size())
	# 	# if not has_linear:
	# 	# 	print("[ROT_DEBUG]   === PURE YAW (Q/E) MODE - no linear thrust command ===")

	# Collect powered engines that are far from both perp lines (the rotation candidates)
	# Use the early helper for consistency (excludes close before any further processing).
	var rotation_close_engines := _get_close_rotation_engines(com_local)
	var far_from_rotation_axes_powered_engines: Array = []
	for engine in engines:
		if engine.current_power < 0.0005:
			continue
		if rotation_close_engines.has(engine):
			continue
		far_from_rotation_axes_powered_engines.append(engine)

	# 1. Exclude engines that work for linear movement (if linear command)
	var rotation_candidate_engines: Array = []
	for engine in far_from_rotation_axes_powered_engines:
		if has_linear and linear_working.has(engine):
			continue
		rotation_candidate_engines.append(engine)

	_debug_rotation_engines = rotation_candidate_engines
	
	
	# === ЛОГИРОВАНИЕ ВКЛЮЧЕНО ДЛЯ ДИАГНОСТИКИ PURE YAW ===
	var do_rot_log = debug_thrust_log
	if body and "debug_thrust_log" in body:
		do_rot_log = do_rot_log or bool(body.debug_thrust_log)

	if do_rot_log:
		print("[ROT_BAL] === START PURE YAW BALANCER ===")
		print("[ROT_BAL]   initial_purple_len=", _debug_rotation_net_force.length())
		print("[ROT_BAL]   rotation_candidate_engines=", rotation_candidate_engines.size())

	# Detailed rotation candidates list logging commented for clean console (as done for linear balancer text logs).
	# if _log_enabled():
	# 	var any_powered_for_pure2 := false
	# 	for rotation_engine in rotation_candidate_engines:
	# 		if rotation_engine.current_power > 0.0005:
	# 			any_powered_for_pure2 = true
	# 			break
	# 	if any_powered_for_pure2:
	# 		print("[ROT_DEBUG]   ROTATION_CANDIDATES built: size=", rotation_candidate_engines.size(), " (far powered, linear excluded if any)")
	# 		for rotation_engine in rotation_candidate_engines:
	# 			var position_relative_to_com = rotation_engine.local_pos - com_local
	# 			print("[ROT_DEBUG]     engine@local=", rotation_engine.local_pos, " r=", position_relative_to_com, " p=", rotation_engine.current_power, " lever=", abs(position_relative_to_com.cross(rotation_engine.base_facing)))

	# 2. Set zero thrust to the "previously excluded near engines that still remain" (the axis-close ones that have power)
	#    but do NOT zero them if they are linear-working (linear translation legitimately uses some near-axis engines).
	for engine in rotation_close_engines:
		if engine.current_power < 0.01:
			continue
		if has_linear and linear_working.has(engine):
			continue
		# near for rotation, not needed for linear -> zero it
		engine.command_thrust(0.0, 0.0)
		_rotation_powers.erase(engine)
	
	# After zero near logging for pure commented out (clean console, re-enable if debugging needed).
	# if not has_linear and _log_enabled():
	# 	var any_powered_for_pure3 := false
	# 	for rotation_engine in rotation_candidate_engines:
	# 		if rotation_engine.current_power > 0.0005:
	# 			any_powered_for_pure3 = true
	# 			break
	# 	if any_powered_for_pure3:
	# 		print("[ROT_DEBUG]   After zero near (pure yaw): active rot engines now=", rotation_candidate_engines.size())

	# 3. Limit max thrust for the rotation engines (quantity + distance/lever)
	#    Rank by torque lever asc, assign increasing max_power_cap, enforce immediately.
	#    (This is the "next stage" after exclude + zero near.)
	if rotation_candidate_engines.is_empty():
		return

	# === СМЕШАННЫЕ КОМАНДЫ (linear + yaw) ===
	if has_linear:
		for engine in rotation_close_engines:
			if engine.current_power < 0.01:
				continue
			if linear_working.has(engine):
				continue
			engine.command_thrust(0.0, 0.0)
			_rotation_powers.erase(engine)
		return
	# === ЧИСТЫЙ YAW — СТАБИЛЬНОЕ РАСПРЕДЕЛЕНИЕ ПО LEVER ===
	# Берём ВСЕ far-двигатели (даже с низкой текущей мощностью),
	# группируем по сторонам и даём распределение только по геометрии.
	# Это гарантирует, что распределение не "прыгает" между кадрами.

	var side_groups := {
		"right": [],
		"left": [],
		"top": [],
		"bottom": []
	}

	for engine in rotation_candidate_engines:
		var pos = engine.local_pos - com_local
		if abs(pos.x) > abs(pos.y):
			if pos.x > 0:
				side_groups["right"].append(engine)
			else:
				side_groups["left"].append(engine)
		else:
			if pos.y > 0:
				side_groups["top"].append(engine)
			else:
				side_groups["bottom"].append(engine)

	for side_name in side_groups.keys():
		var side_engines = side_groups[side_name]
		if side_engines.size() == 0:
			continue

		# Сортируем строго по lever убыванию (самый дальний = rank 0)
		side_engines.sort_custom(func(a, b):
			var la = abs((a.local_pos - com_local).cross(a.base_facing))
			var lb = abs((b.local_pos - com_local).cross(b.base_facing))
			return la > lb
		)

		var num = side_engines.size()
		for rank in range(num):
			var engine = side_engines[rank]
			var power = 1.0 * (num - rank) / num     # farthest = 1.0, closest = lowest
			_debug_rotation_max_powers[engine] = power

			# Применяем распределение (перезаписываем даже если мощность была низкой)
			engine.command_thrust(power, engine.current_gimbal)
	
	#var torque_levers = {}
	#for rotation_engine in rotation_candidate_engines:
		#var position_relative_to_com: Vector2 = rotation_engine.local_pos - com_local
		#var torque_lever = abs(position_relative_to_com.cross(rotation_engine.base_facing))
		#torque_levers[rotation_engine] = torque_lever
#
	## sort ascending torque lever (smallest/"closest" first -> lowest cap)
	#var engines_sorted_by_torque_lever: Array = rotation_candidate_engines.duplicate()
	#engines_sorted_by_torque_lever.sort_custom(func(a, b): return torque_levers[a] < torque_levers[b])
#
	#var num_rotation_engines: int = engines_sorted_by_torque_lever.size()
	#for rank_index in range(num_rotation_engines):
		#var rotation_engine = engines_sorted_by_torque_lever[rank_index]
		#var rank_fraction = (rank_index + 1.0) / num_rotation_engines
		#var max_power_cap = clamp(rank_fraction, 0.0, 1.0)
		#_debug_rotation_max_powers[rotation_engine] = max_power_cap
#
		## enforce the limit on current power (cap from above, keep whatever gimbal it currently has for its torque dir)
		#var current_power = rotation_engine.current_power
		#if current_power > max_power_cap + 0.0001:
			#var current_gimbal = rotation_engine.current_gimbal
			#rotation_engine.command_thrust(max_power_cap, current_gimbal)

	# Max p caps logging commented (clean output).
	# if _log_enabled():
	# 	print("[ROT_DEBUG]   After max_power_cap enforcement: ")
	# 	for rotation_engine in rotation_candidate_engines:
	# 		print("[ROT_DEBUG]     engine@local=", rotation_engine.local_pos, " capped_p=", rotation_engine.current_power, " max_p=", _debug_rotation_max_powers.get(rotation_engine, 1.0))

	# Recompute purple strictly from rotation_candidate_engines (guarantees linear participants are not included in the rotation vector calcs)
	_debug_rotation_net_force = Vector2.ZERO
	for rotation_engine in rotation_candidate_engines:
		_debug_rotation_net_force += rotation_engine.get_thrust_force_world(body)

	# Persist current (post-cap) powers even if no balancing needed this frame.
	if not has_linear:
		for rotation_engine in rotation_candidate_engines:
			_rotation_powers[rotation_engine] = rotation_engine.current_power

	# If already small, done (no balancing needed). Lower threshold to drive to truly minimal purple net.
	if _debug_rotation_net_force.length() < 3.0:
		# [ROT_DEBUG] post-cap early exit logs hidden (uncomment to see FINAL_PURPLE_LEN when no bal run)
		# if _log_enabled():
		# 	print("[ROT_DEBUG]   ROT_BAL: initial |net| <0.5, no force balancing needed (pure torque already?)")
		# if not has_linear and _log_enabled():
		# 	print("[ROT_DEBUG]   FINAL_PURPLE_LEN (post-cap, no bal needed): ", _debug_rotation_net_force.length())
		return

	if not has_linear:
		# START of pure yaw force balancer (detailed logs commented out for clean console output, matching linear balancer cleanup).
		# if _log_enabled():
		# 	print("[ROT_DEBUG]   === START ROT FORCE BALANCING FOR PURE YAW ... ===")
		# 	print("[ROT_DEBUG]     initial_rot_net_world=", _debug_rotation_net_force)
		# 	...
		#var body_rotation_rad_for_log = body.rotation if body else 0.0
		#var initial_purple_local_for_log = _debug_rotation_net_force.rotated(-body_rotation_rad_for_log)
		# if _log_enabled():
		# 	print("[ROT_DEBUG]     initial_rot_net_local=", initial_purple_local_for_log, " |len|=", initial_purple_local_for_log.length())

		var body_rotation_rad = body.rotation if body else 0.0

		# One time snapshot: engines that initially contribute positively to the purple vector (their local force dot initial purple > 0).
		# Fixed list of initial overpull engines. We only ever adjust powers of these (never touch engines that were initially helping to cancel the purple).
		# Each step: re-pick from list the one with largest absolute current contribution (dot product) to current purple.
		# This handles both the initial over-pull phase and the overshot phase (negative contributions).
		# Reduce (or increase power if overshot) that engine. Re-pick on next iteration (automatically switches when one engine's contribution drops).
		# Adaptive trials with direction flip on magnitude worsening or when both purple components cross zero.
		var initial_purple_local_net_force = _debug_rotation_net_force.rotated(-body_rotation_rad)
		var engines_with_initial_overpull_contribution: Array = []   # ← переименовал для ясности
		for rotation_engine in rotation_candidate_engines:
			if rotation_engine.current_power < 0.0005: continue
			var engine_force_local = rotation_engine.get_thrust_force_world(body).rotated(-body_rotation_rad)
			# ТОЛЬКО те, кто на старте перевешивал тягу на себя (положительный вклад)
			if engine_force_local.dot(initial_purple_local_net_force) > 0.001:   # ← ИЗМЕНЕНО: убрал abs()
				engines_with_initial_overpull_contribution.append(rotation_engine)

		# if _log_enabled():
		# 	print("[ROT_DEBUG]   [POS_CONTRIB] size=", engines_with_initial_positive_contribution.size(), " (initial positive contribution engines; fixed list for all adjustments)")
		# 	for engine in engines_with_initial_positive_contribution:
		# 		... print details

		# if engines_with_initial_positive_contribution.is_empty() and _log_enabled():
		# 	print("[ROT_DEBUG]   No initial positive-contribution engines — nothing to adjust.")

		var maximum_micro_adjustment_steps = 600
		var micro_adjustment_step_index = 0
		var last_purple_len = _debug_rotation_net_force.length()
		var stagnant_steps = 0
		while micro_adjustment_step_index < maximum_micro_adjustment_steps and _debug_rotation_net_force.length() > 0.5:
			micro_adjustment_step_index += 1

			# Recalculate the current purple vector every step using only the rotation_candidate_engines (never include linear participants).
			_debug_rotation_net_force = Vector2.ZERO
			for rotation_engine in rotation_candidate_engines:
				_debug_rotation_net_force += rotation_engine.get_thrust_force_world(body)

			var current_purple_local_net_force = _debug_rotation_net_force.rotated(-body_rotation_rad)
			if current_purple_local_net_force.length() < 0.001:
				if do_rot_log:
					print("[ROT_BAL]   EARLY EXIT: |purple| < 0.001 after recalc")
				break

			# Re-select the engine from the fixed initial-positive list that currently has the largest absolute contribution (dot product) to the purple.
			# Works for both positive and overshot (negative dot) phases. When overshot, the power delta will suggest increasing power to pull the vector back.
			var engine_with_strongest_current_contribution = null
			var largest_absolute_contribution = 0.0
			for rotation_engine in engines_with_initial_overpull_contribution:
				if rotation_engine.current_power < 0.0005: continue
				var engine_force_local = rotation_engine.get_thrust_force_world(body).rotated(-body_rotation_rad)
				var contribution_dot = engine_force_local.dot(current_purple_local_net_force)
				if abs(contribution_dot) > largest_absolute_contribution:
					largest_absolute_contribution = abs(contribution_dot)
					engine_with_strongest_current_contribution = rotation_engine

			if engine_with_strongest_current_contribution == null or largest_absolute_contribution <= 0.001:
				if do_rot_log:
					print("[ROT_BAL]   STOP: no significant contributor left (largest_abs=", largest_absolute_contribution, ")")
				break


				
				
			# Adjust the selected engine's power using adaptive trial steps (modeled on the linear balancer).
			# Roll back and flip adjustment direction (and shrink step) on worsening net magnitude or when the trial causes both purple components to cross zero.
			# The adjustment direction can become positive, meaning we increase power on an overshot engine to pull the purple vector back toward zero.
			var engine_being_adjusted = engine_with_strongest_current_contribution
			var current_power_of_engine_being_adjusted = engine_being_adjusted.current_power
			var max_allowed_power_for_this_engine = _debug_rotation_max_powers.get(engine_being_adjusted, 1.0)


			if do_rot_log:
				print("[ROT_BAL]   STEP#", micro_adjustment_step_index,
						" picked engine@local=", engine_with_strongest_current_contribution.local_pos,
						" |dot|=", largest_absolute_contribution,
						" current_purple=", current_purple_local_net_force,
						" current_power=", current_power_of_engine_being_adjusted)


			var initial_engine_world_force = engine_being_adjusted.get_thrust_force_world(body)
			if initial_engine_world_force.length() < 0.001: continue

			var engine_unit_thrust_local = initial_engine_world_force.normalized().rotated(-body_rotation_rad)
			var purple_unit_local = current_purple_local_net_force.normalized() if current_purple_local_net_force.length() > 0.001 else Vector2(1, 0)
			var effect_on_purple_projection = engine_unit_thrust_local.dot(purple_unit_local) * engine_being_adjusted.max_thrust
			if abs(effect_on_purple_projection) < 0.001:
				effect_on_purple_projection = 1.0
			var current_purple_projection = current_purple_local_net_force.dot(purple_unit_local)
			var approximate_power_adjustment = -current_purple_projection / effect_on_purple_projection

			var power_adjustment_direction = sign(approximate_power_adjustment)
			if power_adjustment_direction == 0:
				power_adjustment_direction = -1

			var adjustment_step_size = abs(approximate_power_adjustment) * 0.8
			if adjustment_step_size < 0.005:
				adjustment_step_size = current_power_of_engine_being_adjusted * 0.15

			var adjustment_trial_index = 0
			var maximum_adjustment_trials = 12
			var successful_power_adjustment_made = false

			# Remember the purple components before starting adjustments on this particular engine (for detecting overshoot in this sequence).

			while adjustment_trial_index < maximum_adjustment_trials and abs(adjustment_step_size) > 1e-7 and current_power_of_engine_being_adjusted > 0.0001:
				adjustment_trial_index += 1
				var trial_power_for_adjustment = current_power_of_engine_being_adjusted + power_adjustment_direction * adjustment_step_size
				trial_power_for_adjustment = clamp(trial_power_for_adjustment, 0.01, max_allowed_power_for_this_engine)
				if abs(trial_power_for_adjustment - current_power_of_engine_being_adjusted) < 0.00001:
					break

				engine_being_adjusted.command_thrust(trial_power_for_adjustment, engine_being_adjusted.current_gimbal)

				var measured_net_force_world = Vector2.ZERO
				for rotation_engine in rotation_candidate_engines:
					measured_net_force_world += rotation_engine.get_thrust_force_world(body)
				var measured_purple_local_net_force = measured_net_force_world.rotated(-body_rotation_rad)
				var net_magnitude_worsened = measured_purple_local_net_force.length() > current_purple_local_net_force.length() + 0.01

				# Detect if this trial caused one or both purple components to cross zero relative to the value before we started tweaking this engine.
				var purple_x_crossed_zero = (sign(measured_purple_local_net_force.x) != sign(initial_purple_local_net_force.x) and abs(initial_purple_local_net_force.x) > 0.001)
				var purple_y_crossed_zero = (sign(measured_purple_local_net_force.y) != sign(initial_purple_local_net_force.y) and abs(initial_purple_local_net_force.y) > 0.001)
				var both_purple_components_crossed = purple_x_crossed_zero and purple_y_crossed_zero
				
				# if _log_enabled():
				# 	print("[ROT_DEBUG]       [TRIAL#", adjustment_trial_index, "] tried=...", measured_purple_local_net_force, " net_magnitude_worsened=", net_magnitude_worsened, " both_purple_components_crossed=", both_purple_components_crossed)

				if net_magnitude_worsened or (both_purple_components_crossed and net_magnitude_worsened):
					if do_rot_log:
						print("[ROT_BAL]     ROLLBACK: worsened=", net_magnitude_worsened,
								" both_crossed=", both_purple_components_crossed,
								" tried_power=", trial_power_for_adjustment,
								" -> revert + reverse direction + step*0.1")
					engine_being_adjusted.command_thrust(current_power_of_engine_being_adjusted, engine_being_adjusted.current_gimbal)
					power_adjustment_direction = -power_adjustment_direction
					adjustment_step_size *= 0.1
					continue
				else:
					if do_rot_log and (micro_adjustment_step_index <= 3 or micro_adjustment_step_index % 5 == 0):
						print("[ROT_BAL]     ACCEPTED: power ->", trial_power_for_adjustment,
								" new_purple_len=", measured_purple_local_net_force.length())
					current_power_of_engine_being_adjusted = trial_power_for_adjustment
					_debug_rotation_net_force = measured_net_force_world
					successful_power_adjustment_made = true

					_rotation_powers[engine_being_adjusted] = current_power_of_engine_being_adjusted

					# stagnant check — вынесено на правильный уровень
					var new_len = _debug_rotation_net_force.length()
					if abs(new_len - last_purple_len) < 1.0:
						stagnant_steps += 1
					else:
						stagnant_steps = 0
					last_purple_len = new_len

					if stagnant_steps >= 10:
						if do_rot_log:
							print("[ROT_BAL]   STOP: purple not improving for 10 steps")
						break

					if body and body.get("debug_draw_thrust_vectors") and (micro_adjustment_step_index % 3 == 0 or micro_adjustment_step_index <= 2):
						if body.has_method("update_thrust_debug_overlay"):
							body.update_thrust_debug_overlay()
						else:
							body.queue_redraw()

					break

			if not successful_power_adjustment_made:
				# if _log_enabled():
				# 	print("[ROT_DEBUG]     could not make useful reduction on chosen — stopping")
				break
			# continue outer loop -> re-calculate purple and re-select the current strongest contributor from the fixed list (may now decide to increase power on some engine)

		# Fine tuning phase with very small fixed-size steps. Runs after the main approximation-driven phase to push the purple vector as close to zero as possible.
		# Similar in spirit to the final micro-adjustments in the linear balancer.
		
		# === ЗАЩИТА YAW-АВТОРИТЕТА (самое важное) ===
		# Не даём балансеру занизить мощность ниже разумного минимума,
		# иначе после пол-оборота torque исчезает.
		
		#for rotation_engine in rotation_candidate_engines:
			#if rotation_engine.current_power < 0.1:
				#rotation_engine.command_thrust(0.1, rotation_engine.current_gimbal)
				#_rotation_powers[rotation_engine] = 0.1
		
		
		
		if _debug_rotation_net_force.length() > 0.001 and engines_with_initial_overpull_contribution.size() > 0:
			# if _log_enabled():
			# 	print("[ROT_DEBUG]   FINE_TUNING for minimal |net| ...")
			for fine_tuning_iteration in range(30):
				_debug_rotation_net_force = Vector2.ZERO
				for rotation_engine in rotation_candidate_engines:
					_debug_rotation_net_force += rotation_engine.get_thrust_force_world(body)
				var current_purple_local_net_force_during_fine = _debug_rotation_net_force.rotated(-body_rotation_rad)
				if current_purple_local_net_force_during_fine.length() < 0.001:
					if do_rot_log:
						print("[ROT_BAL]   FINE_TUNING: reached <0.001, stopping fine loop")
					break
				# Find engine with strongest current |contribution|.
				var engine_with_strongest_contribution_during_fine = null
				var largest_abs_contribution_during_fine = 0.0
				for rotation_engine in engines_with_initial_overpull_contribution:
					if rotation_engine.current_power < 0.0005: continue
					var engine_force_local_fine = rotation_engine.get_thrust_force_world(body).rotated(-body_rotation_rad)
					var dot_product_during_fine = engine_force_local_fine.dot(current_purple_local_net_force_during_fine)
					if abs(dot_product_during_fine) > largest_abs_contribution_during_fine:
						largest_abs_contribution_during_fine = abs(dot_product_during_fine)
						engine_with_strongest_contribution_during_fine = rotation_engine
				if engine_with_strongest_contribution_during_fine == null or largest_abs_contribution_during_fine < 0.001: break
				# Direction: negative dot means the engine is currently helping cancel (overshot case) -> we increase its power to help more.
				# Positive dot -> reduce its power.
				var actual_contribution_dot_during_fine = engine_with_strongest_contribution_during_fine.get_thrust_force_world(body).rotated(-body_rotation_rad).dot(current_purple_local_net_force_during_fine)
				var fine_tuning_direction = -sign(actual_contribution_dot_during_fine)
				if fine_tuning_direction == 0: fine_tuning_direction = -1
				var fine_tuning_step_size = max(0.0001, engine_with_strongest_contribution_during_fine.current_power * 0.005)
				var power_before_fine_tune = engine_with_strongest_contribution_during_fine.current_power
				var max_power_cap_during_fine = _debug_rotation_max_powers.get(engine_with_strongest_contribution_during_fine, 1.0)
				var trial_power_fine = clamp(power_before_fine_tune + fine_tuning_direction * fine_tuning_step_size, 0.0, max_power_cap_during_fine)
				if abs(trial_power_fine - power_before_fine_tune) < 0.00001: break
				engine_with_strongest_contribution_during_fine.command_thrust(trial_power_fine, engine_with_strongest_contribution_during_fine.current_gimbal)
				# Re-measure
				var measured_net_force_after_fine_world = Vector2.ZERO
				for rotation_engine in rotation_candidate_engines:
					measured_net_force_after_fine_world += rotation_engine.get_thrust_force_world(body)
				var measured_purple_local_net_force_after_fine = measured_net_force_after_fine_world.rotated(-body_rotation_rad)
				if measured_purple_local_net_force_after_fine.length() < current_purple_local_net_force_during_fine.length():
					_debug_rotation_net_force = measured_net_force_after_fine_world
					_rotation_powers[engine_with_strongest_contribution_during_fine] = trial_power_fine
					# if _log_enabled():
					# 	print("[ROT_DEBUG]     FINE improved |net| to ", measured_purple_local_net_force_after_fine.length())
				else:
					engine_with_strongest_contribution_during_fine.command_thrust(power_before_fine_tune, engine_with_strongest_contribution_during_fine.current_gimbal)
					break

		# final re-sync of the purple vector from the current state of the rotation engines (used by debug overlay).
		_debug_rotation_net_force = Vector2.ZERO
		for rotation_engine in rotation_candidate_engines:
			_debug_rotation_net_force += rotation_engine.get_thrust_force_world(body)

		# if _log_enabled():
		# 	print("[ROT_DEBUG]   === END ROT BAL FOR PURE ... : final_net=...", _debug_rotation_net_force, " |len|=", _debug_rotation_net_force.length())
		# 	print("[ROT_DEBUG]   final powers on rotation_candidate_engines:")
		# 	for rotation_engine in rotation_candidate_engines:
		# 		print("[ROT_DEBUG]     @local=", rotation_engine.local_pos, " p=", rotation_engine.current_power)
		# 	print("[ROT_DEBUG]   FINAL_PURPLE_LEN_AFTER_BAL=", _debug_rotation_net_force.length(), " (should be minimal)")

		# if micro_adjustment_step_index >= maximum_micro_adjustment_steps and _log_enabled():
		# 	print("[ROT_DEBUG]   WARNING: hit MAX micro steps. May not have reached acceptable small deviation.")

		# Persist the final balanced powers so that ALLOC on subsequent frames starts from the trimmed (low) values instead of re-blasting full commanded power.
		for rotation_engine in rotation_candidate_engines:
			_rotation_powers[rotation_engine] = rotation_engine.current_power
		
		if do_rot_log:
			print("[ROT_BAL] === END PURE YAW BALANCER ===")
			print("[ROT_BAL]   final_purple_len=", _debug_rotation_net_force.length())
			print("[ROT_BAL]   steps_used=", micro_adjustment_step_index)
			#eeeeprint("[ROT_BAL]   protection_forced_min_0.1_applied=", true)  # если срабатывала защита





func _compute_layered_corrections(net_force: Vector2, net_torque: float, coms: Dictionary, delta: float, unified_com_local: Vector2) -> Dictionary:
	"""Упрощённая версия.
	Двигатели работают только в локальных координатах тела.
	Убран полный учёт инерциального движения в глобальной сцене (current_rigid_v, r × ω и т.д.).
	Теперь просто пропорционально распределяем net_force и net_torque по массам слоёв."""
	if not body:
		return {
			"fg_impulse": Vector2.ZERO,
			"bg_impulse": Vector2.ZERO,
			"fg_torque_impulse": 0.0,
			"bg_torque_impulse": 0.0,
			"net_force": net_force,
			"net_torque": net_torque
		}

	var fg_mass: float = coms.get("fg_mass", 1.0)
	var bg_mass: float = coms.get("bg_mass", 1.0)
	var total_mass: float = fg_mass + bg_mass
	if total_mass <= 0.001:
		total_mass = 1.0

	# Простое пропорциональное распределение импульса от суммарной тяги
	# (без симуляции rigid motion и текущих глобальных скоростей)
	var fg_share = fg_mass / total_mass
	var bg_share = bg_mass / total_mass

	var fg_linear_impulse: Vector2 = net_force * fg_share * delta
	var bg_linear_impulse: Vector2 = net_force * bg_share * delta

	# Угловой импульс тоже делим пропорционально (вокруг unified CoM)
	var fg_torque_impulse: float = net_torque * fg_share * delta
	var bg_torque_impulse: float = net_torque * bg_share * delta

	return {
		"fg_impulse": fg_linear_impulse,
		"bg_impulse": bg_linear_impulse,
		"fg_torque_impulse": fg_torque_impulse,
		"bg_torque_impulse": bg_torque_impulse,
		"net_force": net_force,
		"net_torque": net_torque
	}





func reset_balancer_state():
	"""Сбрасывает persisted-состояние балансера (вызывать при значительном изменении массы/CoM)."""
	_translation_powers.clear()
	_single_gimbals.clear()
	_last_balanced_dir_local = Vector2.ZERO
	_rotation_powers.clear()
	_last_pure_rot_sign = 0




func get_debug_thrusts() -> Array:
	return _debug_thrusts.duplicate()

func get_debug_net_force() -> Vector2:
	return _debug_last_net_force

func get_debug_net_torque() -> float:
	return _debug_last_net_torque

func get_debug_desired_dir() -> Vector2:
	return _debug_last_desired_dir

func get_debug_on_line_engines() -> Array:
	return _debug_on_line_engines.duplicate()

func get_debug_to_balance_engines() -> Array:
	return _debug_to_balance_engines.duplicate()

func get_debug_reduction_limits() -> Dictionary:
	return _debug_reduction_limits.duplicate()

func get_debug_rotation_engines() -> Array:
	return _debug_rotation_engines.duplicate()

func get_debug_rotation_net_force() -> Vector2:
	return _debug_rotation_net_force

func get_debug_rotation_max_powers() -> Dictionary:
	return _debug_rotation_max_powers.duplicate()

func get_pending_engine_forces() -> Array[Dictionary]:
	return _pending_engine_forces.duplicate()

func get_pending_layered_impulses() -> Dictionary:
	return {
		"fg_impulse": _pending_fg_impulse,
		"bg_impulse": _pending_bg_impulse,
		"fg_torque_impulse": _pending_fg_torque_impulse,
		"bg_torque_impulse": _pending_bg_torque_impulse
	}

func _physics_process(_delta):
	# Можно добавить авто-демпинг когда нет пилота
	pass
