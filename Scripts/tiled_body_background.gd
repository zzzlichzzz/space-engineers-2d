# tiled_body_background.gd
extends RigidBody2D

# Ссылка на главное тело (TiledBody)
var main_body: Node = null

# Накопитель импульсов от ThrustManager (аналогично chain_segment)
var pending_impulse: Vector2 = Vector2.ZERO
var pending_torque_impulse: float = 0.0





func _ready() -> void:
	process_priority = 100





func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	# === ПРИМЕНЕНИЕ ИМПУЛЬСОВ ОТ ТЯГИ (внутри своего RigidBody) ===
	if pending_impulse.length_squared() > 0.0001:
		state.apply_central_impulse(pending_impulse)
		pending_impulse = Vector2.ZERO
	
	if abs(pending_torque_impulse) > 0.001:
		state.apply_torque_impulse(pending_torque_impulse)
		pending_torque_impulse = 0.0
	
	# === Синхронизация с главным телом (если нужно) ===
	if main_body and is_instance_valid(main_body):
		# Можно добавить дополнительные корректировки здесь при необходимости
		pass







func _set_pending_impulse(imp: Vector2, tor: float):
	pending_impulse = imp
	pending_torque_impulse = tor







func _physics_process(_delta: float) -> void:
	# === СИНХРОНИЗАЦИЯ ПОЗИЦИЙ И СКОРОСТЕЙ С РОДИТЕЛЕМ В КОНЦЕ КАДРА ===
	if main_body and is_instance_valid(main_body):
		"""После того как физика применила коллизионные импульсы к каждому слою отдельно,
		мы принудительно выравниваем скорости. Это гарантирует, что импульс от
		столкновения (полученный только fg или только bg) распределяется
		пропорционально массам → оба слоя получают одинаковую delta_velocity
		и одинаковый глобальный вектор направления."""
		linear_velocity = main_body.linear_velocity
		angular_velocity = main_body.angular_velocity

		# Держим фоновое тело жёстко приклеенным к родителю (локальные координаты)
		position = Vector2.ZERO
		rotation = 0.0
